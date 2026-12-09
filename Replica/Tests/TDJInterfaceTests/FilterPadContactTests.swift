import Foundation
import Observation
import TDJCore
import Testing

@testable import TDJInterface

private final class FilterContactChanges: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func changed() {
        lock.lock()
        count += 1
        lock.unlock()
    }
    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

@Test @MainActor func filterContactSweepsKeepBookkeepingPrivateAndMarkerLive() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let contact = FilterPadContactState()
    let bookkeeping = FilterContactChanges()
    let marker = FilterContactChanges()
    withObservationTracking {
        _ = contact.isTouching
    } onChange: {
        bookkeeping.changed()
    }
    let first = SurfaceEvent(phase: .began, points: [.init(id: 1, x: 0.2, y: 0.8)], ending: [])
    let firstX = contact.update(first)
    model.filterTouch(x: 0.2, y: 0.8, deck: .a, updateX: firstX)
    model.setMixer(.filterX, value: 0.7, deck: .a)
    model.filterTouch(x: 0.6, y: 0.4, deck: .b)
    let other = model.playbackSnapshot?.b.mixer
    withObservationTracking {
        _ = model.controlDisplay[.a].mixer.filterY
    } onChange: {
        marker.changed()
    }
    for step in 0..<1000 {
        let y = Double(step) / 1000
        let event = SurfaceEvent(phase: .moved, points: [.init(id: 1, x: 0.2, y: y)], ending: [])
        let updateX = contact.update(event)
        #expect(!updateX)
        model.filterTouch(x: 0.2, y: y, deck: .a, updateX: updateX)
    }
    #expect(contact.isTouching && bookkeeping.value == 0 && marker.value == 1)
    #expect(model.playbackSnapshot?.a.mixer.filterX == 0.7)
    #expect(abs((model.playbackSnapshot?.a.mixer.filterY ?? 0) - 0.001) < 0.000001)
    #expect(model.playbackSnapshot?.a.mixer.filterEnabled == true)
    #expect(model.playbackSnapshot?.b.mixer == other)
    let release = SurfaceEvent(phase: .ended, points: [.init(id: 1, x: 0.2, y: 0.999)], ending: [1])
    #expect(!contact.update(release) && !contact.isTouching)
    model.releaseFilter(deck: .a)
    #expect(model.playbackSnapshot?.a.mixer.filterEnabled == false)
    #expect(contact.update(first))
    model.filterTouch(x: 0.2, y: 0.8, deck: .a, updateX: true)
    #expect(abs((model.playbackSnapshot?.a.mixer.filterX ?? 0) + 0.6) < 0.000001)
    await model.finishForShutdown()
}

@Test @MainActor func filterContactCancellationAndResetStartANewAxisSession() {
    let contact = FilterPadContactState()
    let held = SurfaceEvent(phase: .began, points: [.init(id: 7, x: 0.3, y: 0.4)], ending: [])
    #expect(contact.update(held) && contact.isTouching)
    #expect(!contact.update(.init(phase: .moved, points: [.init(id: 7, x: 0.3, y: 0.7)], ending: [])))
    #expect(!contact.update(.init(phase: .cancelled, points: [], ending: [])) && !contact.isTouching)
    #expect(contact.update(held) && contact.isTouching)
    contact.reset()
    #expect(!contact.isTouching)
    #expect(contact.update(held) && contact.isTouching)
}

@Test @MainActor func filterFollowsTheNewestContactAndReturnsToTheSurvivor() {
    let state = FilterPadContactState()
    let older = SurfacePoint(id: 1, x: 0.25, y: 0.75)
    let newer = SurfacePoint(id: 2, x: 0.75, y: 0.25)
    #expect(state.update(.init(phase: .began, points: [older], ending: [])))
    #expect(state.update(.init(phase: .began, points: [older, newer], ending: [])))
    #expect(state.point == newer)

    let moved = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    #expect(!state.update(.init(phase: .moved, points: [moved, newer], ending: [])))
    #expect(state.point == newer)
    #expect(state.update(.init(phase: .ended, points: [moved, newer], ending: [2])))
    #expect(state.isTouching)
    #expect(state.point == moved)
    #expect(!state.update(.init(phase: .ended, points: [moved], ending: [1])))
    #expect(!state.isTouching)
}

@Test(arguments: [1, 2], [false, true]) @MainActor
func systemFilterCancellationReleasesOnlyAffectedContacts(lifted: Int, locked: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let state = FilterPadContactState()
    if locked { model.filterLocked = [.a] }
    model.filterTouch(x: 0.625, y: 0.375, deck: .b)
    let peer = try #require(model.playbackSnapshot?.b.mixer)

    let older = SurfacePoint(id: 1, x: 0.125, y: 0.75)
    let newer = SurfacePoint(id: 2, x: 0.75, y: 0.25)
    let moved = SurfacePoint(id: 1, x: 0.375, y: 0.625)
    state.handle(.init(phase: .began, points: [older], ending: []), model: model, deck: .a)
    state.handle(.init(phase: .began, points: [older, newer], ending: []), model: model, deck: .a)
    state.handle(.init(phase: .moved, points: [moved, newer], ending: []), model: model, deck: .a)

    func cancel(_ ids: Set<Int>, points: [SurfacePoint]) {
        FilterPadContactState.systemCancellation.deliver(ownsContact: points.contains { ids.contains($0.id) }) {
            state.handle(.init(phase: .cancelled, points: points, ending: Set(points.map(\.id))), model: model, deck: .a)
        } release: {
            state.handle(.init(phase: .ended, points: points, ending: ids), model: model, deck: .a)
        }
    }

    cancel([9], points: [moved, newer])
    #expect(state.point == newer)
    cancel([lifted], points: [moved, newer])
    let survivor = lifted == older.id ? newer : moved
    let handoff = try #require(model.playback.core.snapshot()?.a.mixer)
    #expect(state.point == survivor)
    #expect(handoff.filterEnabled)
    #expect(handoff.filterX == survivor.x * 2 - 1)
    #expect(handoff.filterY == 1 - survivor.y)

    model.setMixer(.filterX, value: 0.875, deck: .a)
    let verticalMove = SurfacePoint(id: survivor.id, x: survivor.x, y: 0.5)
    state.handle(.init(phase: .moved, points: [verticalMove], ending: []), model: model, deck: .a)
    cancel([survivor.id], points: [.init(id: survivor.id, x: 0.25, y: 0.125)])
    let released = try #require(model.playback.core.snapshot()?.a.mixer)
    #expect(state.point == nil)
    #expect(released.filterEnabled == locked)
    #expect(released.filterX == 0.875)
    #expect(released.filterY == 0.5)
    #expect(model.playbackSnapshot?.b.mixer == peer)
    await model.finishForShutdown()
}
