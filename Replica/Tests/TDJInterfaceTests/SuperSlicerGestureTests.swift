import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

private func slicerFixtureAudio(_ filename: String) -> URL {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    return base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures").appendingPathComponent(filename)
}

@MainActor private func superSlicerFixture() async throws -> (ReplicaModel, URL) {
    let (model, root, track) = try await loadPlayheadFixture()
    for deck in DeckID.allCases { model.load(trackID: track.id, deck: deck) }
    await model.flushWrites()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 64000
    model.viewport[.b] = 64000
    model.performance.slicerQuantize = false
    return (model, root)
}

@Test func superSlicerPrimaryFamilyOrderAndVerticalLabels() {
    #expect(SuperSlicerFamily.allCases == [.loopStutter, .turntablism, .pitch])
    #expect((0..<3).map { SuperSlicerFamily.turntablism.label(row: $0) } == ["Brake", "Scratch", "Reverse"])
    #expect((0..<3).map { SuperSlicerFamily.pitch.label(row: $0) } == ["Pitch Up", "Slice", "Pitch Down"])
    #expect((0..<3).map { SuperSlicerFamily.loopStutter.label(row: $0) } == ["⅓", "½", "Slice"])
    #expect(SuperSlicerFamily.turntablism.action(at: 1.0 / 3) == .scratch)
    #expect(SuperSlicerFamily.turntablism.action(at: 2.0 / 3) == .reverse)
    #expect(SuperSlicerFamily.pitch.action(at: 1.0 / 3) == .slice)
    #expect(SuperSlicerFamily.pitch.action(at: 2.0 / 3) == .pitchDown)
}

@Test func superSlicerPitchRateFollowsTheRowAndStaysFixedWithinIt() {
    let pitch = SuperSlicerFamily.pitch
    for position in [0.0, 0.16, (1.0 / 3.0).nextDown] {
        #expect(pitch.action(at: position).rate(at: position) == 5468.0 / 4096)
    }
    #expect(pitch.action(at: 0.5) == .slice)
    for position in [2.0 / 3.0, 0.83, 1.0] {
        #expect(pitch.action(at: position).rate(at: position) == 3072.0 / 4096)
    }
}

@Test(arguments: [false, true]) @MainActor
func systemWaveformCancellationKeepsTheSurvivingSliceContact(streamed: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streamed, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 64_000
    model.performance.slicerQuantize = false
    model.selectSuperSlicerFamily(.pitch, deck: .a)
    let first = SurfacePoint(id: 1, x: 0.4, y: 0.1)
    let other = SurfacePoint(id: 2, x: 0.6, y: 0.9)
    let session = WaveformGestureSession()
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a, span: 64_000)
    }
    send(.began, [first])
    send(.began, [first, other])
    await model.flushTransportRequests()
    try #require(model.playbackSnapshot?.a.performanceRate == 5468.0 / 4096)
    WaveformTouch.systemCancellation.deliver(ownsContact: true) {
        send(.cancelled, [first, other], ending: [1, 2])
    } release: {
        send(.ended, [first, other], ending: [1])
    }
    await model.flushTransportRequests()
    #expect(model.playbackSnapshot?.a.touchActive == true)
    #expect(model.playbackSnapshot?.a.performanceRate == 3072.0 / 4096)
    #expect(model.superSlicerRows[.a] == 2)
    send(.ended, [other], ending: [2])
    await model.flushTransportRequests()
    #expect(model.playbackSnapshot?.a.touchActive == false)
    await model.finishForShutdown()
}

@Test(.timeLimit(.minutes(2)), arguments: [false, true], [false, true]) @MainActor
func superSlicerEffectsReleaseAtTheFluxSelectedPlayhead(looping: Bool, flux: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    let rate = track.analysis.sampleRate
    let start = 3 * rate
    let end = 5 * rate
    model.performance.slicerQuantize = false
    for (family, action, y) in [
        (SuperSlicerFamily.turntablism, SuperSlicerAction.scratch, 0.5),
        (.turntablism, .brake, 0.32), (.turntablism, .reverse, 0.9),
        (.pitch, .pitchUp, 0.1), (.pitch, .pitchDown, 0.9),
    ] {
        if model.playbackSnapshot?.a.loopEnabled == true {
            model.perform(.loop, deck: .a, enabled: false)
            await model.playback.flushSourcePreparations()
        }
        try model.playback.dropWaveform(at: 8 * rate + 1234.5, snap: false, deck: .a)
        await model.playback.flushSourcePreparations()
        model.refreshPlayback()
        model.perform(.flux, deck: .a, enabled: flux)
        if looping {
            model.setLoop(start: start, end: end, deck: .a)
            await model.playback.flushSourcePreparations()
            model.refreshPlayback()
        }
        model.selectSuperSlicerFamily(family, deck: .a)
        model.viewport[.a] = (start + end) / 2
        let before = try #require(model.playbackSnapshot?.a)
        #expect(before.loopEnabled == looping)
        if looping { #expect((start..<end).contains(before.sourceFrame)) }

        let session = WaveformGestureSession()
        var point = SurfacePoint(id: 1, x: 0.68, y: y)
        func send(_ phase: SurfaceEvent.Phase) {
            session.handle(
                .init(phase: phase, points: [point], ending: phase == .ended ? [1] : []),
                model: model, deck: .a, span: end - start)
        }
        send(.began)
        await model.playback.flushSourcePreparations()
        model.refreshPlayback()
        var active = try #require(model.playbackSnapshot?.a)
        #expect(active.touchActive && active.touchWasPlaying, "Touch failed for \(action)")
        if action == .scratch {
            #expect(active.performanceRate == 0)
            point.x -= 0.015
            send(.moved)
            await model.playback.flushSourcePreparations()
            model.refreshPlayback()
            active = try #require(model.playbackSnapshot?.a)
            #expect(active.performanceRate < 0)
        } else if action == .brake {
            #expect(active.performanceRate == 0)
        } else if action == .reverse {
            #expect(active.performanceRate == -1)
            #expect(active.sourceFrame == active.touchEnd - 1)
        } else {
            let expectedRate = action == .pitchUp ? 5468.0 / 4096 : 3072.0 / 4096
            #expect(active.performanceRate == expectedRate)
        }

        _ = model.playback.core.renderOffline(frames: 2048)
        model.refreshPlayback()
        let held = try #require(model.playbackSnapshot?.a)
        if action == .brake { #expect(held.sourceFrame == active.sourceFrame) }
        if action == .reverse { #expect(held.sourceFrame < active.sourceFrame) }
        let expectedParent = start + (before.sourceFrame - start + 2048 * rate / 48000)
            .truncatingRemainder(dividingBy: end - start)
        let expected = flux ? (looping ? expectedParent : held.continuingFrame) : held.sourceFrame

        send(.ended)
        await model.playback.flushSourcePreparations()
        model.refreshPlayback()
        let released = try #require(model.playbackSnapshot?.a)
        #expect(released.phase == .playing && released.synced && !released.touchActive &&
            released.loopEnabled == looping && released.performanceRate == 1)
        #expect(abs(released.sourceFrame - expected) < 0.0001, "Wrong release for \(action)")
        let audio = model.playback.core.renderOffline(frames: 512)
        #expect(audio.left.allSatisfy(\.isFinite) && audio.right.allSatisfy(\.isFinite))
        #expect(model.playback.core.snapshot()?.a.sourceFrame != released.sourceFrame)
    }
    #expect(model.playback.sourcePreparationFailures == 0)
    #expect(!model.playback.core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}

@Test @MainActor func superSlicerChangingToScratchKeepsTheContinuingPlayhead() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    try model.playback.dropWaveform(at: 8 * track.analysis.sampleRate + 1234.5, snap: false, deck: .a)
    model.perform(.flux, deck: .a, enabled: true)
    model.selectSuperSlicerFamily(.turntablism, deck: .a)
    model.performance.slicerQuantize = false
    model.viewport[.a] = 64000
    let session = WaveformGestureSession()
    let brake = SurfacePoint(id: 1, x: 0.4, y: 0.2)
    let scratch = SurfacePoint(id: 1, x: 0.4, y: 0.5)
    session.handle(.init(phase: .began, points: [brake], ending: []), model: model, deck: .a, span: 64000)
    _ = model.playback.core.renderOffline(frames: 2048)
    model.refreshPlayback()
    let held = try #require(model.playbackSnapshot?.a)
    #expect(held.touchActive && held.touchWasPlaying)
    session.handle(.init(phase: .moved, points: [scratch], ending: []), model: model, deck: .a, span: 64000)
    let changed = try #require(model.playbackSnapshot?.a)
    #expect(changed.touchActive && changed.touchWasPlaying && changed.performanceRate == 0)
    #expect(changed.sourceFrame == 57600)
    #expect(changed.continuingFrame == held.continuingFrame)
    session.handle(.init(phase: .ended, points: [scratch], ending: [1]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.sourceFrame == held.continuingFrame)
    await model.finishForShutdown()
}

@Test @MainActor func superSlicerRegionsDriveCompoundActionsAndRelease() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let rows: [(SuperSlicerFamily, Double, Double, Double, Double)] = [
        (.turntablism, 0.1, 2.0 / 3, 56000, 64000), (.turntablism, 0.5, 0, 57600, 0),
        (.turntablism, 0.9, -1, 63999, 64000), (.pitch, 0.1, 5468.0 / 4096, 56000, 64000), (.pitch, 0.5, 1, 56000, 64000),
        (.pitch, 0.9, 3072.0 / 4096, 56000, 64000), (.loopStutter, 0.1, 1, 56000, 56000 + 8000.0 / 3),
        (.loopStutter, 0.5, 1, 56000, 60000), (.loopStutter, 0.9, 1, 56000, 64000),
    ]
    for (family, y, rate, frame, end) in rows {
        model.selectSuperSlicerFamily(family, deck: .a)
        let session = WaveformGestureSession()
        let point = SurfacePoint(id: 1, x: 0.4, y: y)
        session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a, span: 64000)
        let active = try #require(model.playbackSnapshot?.a)
        #expect(active.touchActive)
        #expect(abs(active.performanceRate - rate) < 0.000001)
        #expect(active.sourceFrame == frame)
        #expect(active.touchEnd == end)
        session.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a, span: 64000)
        #expect(model.playbackSnapshot?.a.touchActive == false)
        #expect(model.playbackSnapshot?.a.performanceRate == 1)
        #expect(model.playbackSnapshot?.a.phase == .paused)
    }
    await model.finishForShutdown()
}

@Test @MainActor func superSlicerScratchFollowsMovementWithoutRestartingTheCursor() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.selectSuperSlicerFamily(.turntablism, deck: .a)
    let other = try #require(model.playbackSnapshot?.b)
    let session = WaveformGestureSession()
    func send(_ phase: SurfaceEvent.Phase, _ x: Double) {
        let point = SurfacePoint(id: 1, x: x, y: 0.5)
        session.handle(
            .init(phase: phase, points: [point], ending: phase == .ended ? [1] : []), model: model, deck: .a,
            span: 64000)
    }
    send(.began, 0.4)
    #expect(model.playbackSnapshot?.a.performanceRate == 0)
    try await Task.sleep(for: .milliseconds(20))
    send(.moved, 0.400001)
    let slow = try #require(model.playbackSnapshot?.a.performanceRate)
    #expect(slow > 0 && slow < 0.01)
    send(.moved, 0.6)
    #expect(model.playbackSnapshot?.a.performanceRate == 4)
    _ = model.playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    let forward = try #require(model.playbackSnapshot?.a.sourceFrame)
    send(.moved, 0.3)
    #expect(model.playbackSnapshot?.a.performanceRate == -4)
    #expect(model.playbackSnapshot?.a.sourceFrame == forward)
    _ = model.playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    let backward = try #require(model.playbackSnapshot?.a.sourceFrame)
    #expect(backward < forward)
    send(.moved, 0.3)
    #expect(model.playbackSnapshot?.a.performanceRate == 0)
    _ = model.playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.sourceFrame == backward)
    #expect(model.playbackSnapshot?.b == other)
    send(.ended, 0.3)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.performanceRate == 1)
    #expect(model.playbackSnapshot?.a.phase == .paused)
    await model.finishForShutdown()
}

@Test @MainActor func superSlicerScratchContactHandoverStartsAtRest() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.selectSuperSlicerFamily(.turntablism, deck: .a)
    let session = WaveformGestureSession()
    let first = SurfacePoint(id: 1, x: 0.4, y: 0.5)
    let moved = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    let second = SurfacePoint(id: 2, x: 0.7, y: 0.5)
    session.handle(.init(phase: .began, points: [first], ending: []), model: model, deck: .a, span: 64000)
    session.handle(.init(phase: .moved, points: [moved], ending: []), model: model, deck: .a, span: 64000)
    let firstRate = try #require(model.playbackSnapshot?.a.performanceRate)
    #expect(firstRate > 0)
    session.handle(.init(phase: .began, points: [moved, second], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.performanceRate == firstRate)
    let secondMoved = SurfacePoint(id: 2, x: 0.7, y: 0.6)
    let movement = try #require(SurfaceEvent.owned(phase: .moved, points: [moved, secondMoved], changed: [2]))
    session.handle(movement, model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.performanceRate == firstRate)
    session.handle(.init(phase: .ended, points: [moved, secondMoved], ending: [1]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.performanceRate == 0)
    #expect(model.playbackSnapshot?.a.sourceFrame == 76800)
    let reverse = SurfacePoint(id: 2, x: 0.7, y: 0.9)
    session.handle(.init(phase: .moved, points: [reverse], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.performanceRate == -1)
    session.handle(.init(phase: .moved, points: [secondMoved], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.performanceRate == 0)
    session.handle(.init(phase: .cancelled, points: [secondMoved], ending: [2]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.performanceRate == 1)
    await model.finishForShutdown()
}

@Test @MainActor func superSlicerBrakeReachesAndHoldsAStopInsideItsRegion() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.selectSuperSlicerFamily(.turntablism, deck: .a)
    let session = WaveformGestureSession()
    for (index, y) in [0.0, 0.15, 0.3, 0.32].enumerated() {
        let point = SurfacePoint(id: 1, x: 0.4, y: y)
        session.handle(
            .init(phase: index == 0 ? .began : .moved, points: [point], ending: []), model: model, deck: .a, span: 64000
        )
        if index == 0 { #expect(model.playbackSnapshot?.a.performanceRate == 1) }
        if index == 1 { #expect(model.playbackSnapshot?.a.performanceRate == 0.5) }
        if index >= 2 {
            #expect(model.playbackSnapshot?.a.performanceRate == 0)
            let position = try #require(model.playbackSnapshot?.a.sourceFrame)
            _ = model.playback.core.renderOffline(frames: 512)
            model.refreshPlayback()
            #expect(model.playbackSnapshot?.a.sourceFrame == position)
        }
    }
    let point = SurfacePoint(id: 1, x: 0.4, y: 0.32)
    session.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == false && model.playbackSnapshot?.a.performanceRate == 1)
    await model.finishForShutdown()
}

@Test @MainActor func superSlicerReverseSpansBothContactsInReverseOrder() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.selectSuperSlicerFamily(.turntablism, deck: .a)
    let session = WaveformGestureSession()
    let reverse = SurfacePoint(id: 1, x: 0.4, y: 0.9)
    let brake = SurfacePoint(id: 2, x: 0.6, y: 0.3)
    session.handle(.init(phase: .began, points: [reverse], ending: []), model: model, deck: .a, span: 64000)
    session.handle(.init(phase: .began, points: [reverse, brake], ending: []), model: model, deck: .a, span: 64000)
    let held = try #require(model.playbackSnapshot?.a)
    #expect(held.performanceRate == -1 && held.touchStart == 56000 && held.touchEnd == 72000)
    #expect(held.sourceFrame == 71999 && model.superSlicerRows[.a] == 2)
    _ = model.playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    #expect(try #require(model.playbackSnapshot?.a.sourceFrame) < held.sourceFrame)
    session.handle(.init(phase: .ended, points: [reverse, brake], ending: [1]), model: model, deck: .a, span: 64000)
    let remaining = try #require(model.playbackSnapshot?.a)
    #expect(remaining.touchActive && remaining.performanceRate == 0 && remaining.touchStart == 64000)
    session.handle(.init(phase: .ended, points: [brake], ending: [2]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    await model.finishForShutdown()
}

@Test @MainActor func superSlicerSameSliceActionTransitionAndSurvivingContact() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.selectSuperSlicerFamily(.pitch, deck: .a)
    let session = WaveformGestureSession()
    let up = SurfacePoint(id: 1, x: 0.4, y: 0.1)
    let slice = SurfacePoint(id: 1, x: 0.4, y: 0.5)
    session.handle(.init(phase: .began, points: [up], ending: []), model: model, deck: .a, span: 64000)
    _ = model.playback.core.renderOffline(frames: 64)
    model.refreshPlayback()
    let position = try #require(model.playbackSnapshot?.a.sourceFrame)
    session.handle(.init(phase: .moved, points: [slice], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.performanceRate == 1)
    #expect(model.playbackSnapshot?.a.sourceFrame == position)
    let down = SurfacePoint(id: 2, x: 0.6, y: 0.9)
    session.handle(.init(phase: .began, points: [slice, down], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.performanceRate == 1)
    #expect(model.playbackSnapshot?.a.touchStart == 56000)
    #expect(model.playbackSnapshot?.a.touchEnd == 72000)
    #expect(model.superSlicerRows[.a] == 1)
    let secondUp = SurfacePoint(id: 2, x: 0.6, y: 0.1)
    session.handle(.init(phase: .moved, points: [slice, secondUp], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.performanceRate == 1)
    session.handle(.init(phase: .moved, points: [up, down], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.performanceRate == 5468.0 / 4096)
    #expect(model.playbackSnapshot?.a.touchStart == 56000 && model.playbackSnapshot?.a.touchEnd == 72000)
    session.handle(.init(phase: .ended, points: [up, down], ending: [1]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == true && model.playbackSnapshot?.a.performanceRate == 3072.0 / 4096)
    #expect(model.playbackSnapshot?.a.touchStart == 64000 && model.playbackSnapshot?.a.touchEnd == 72000)
    session.handle(.init(phase: .cancelled, points: [down], ending: [2]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.performanceRate == 1)
    await model.finishForShutdown()
}

@Test @MainActor func superSlicerFamilyChangeCancelsHoldAndKeepsDecksIndependent() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.selectSuperSlicerFamily(.pitch, deck: .a)
    model.selectSuperSlicerFamily(.turntablism, deck: .b)
    let a = WaveformGestureSession()
    let b = WaveformGestureSession()
    let up = SurfacePoint(id: 1, x: 0.4, y: 0.1)
    let reverse = SurfacePoint(id: 1, x: 0.4, y: 0.9)
    a.handle(.init(phase: .began, points: [up], ending: []), model: model, deck: .a, span: 64000)
    b.handle(.init(phase: .began, points: [reverse], ending: []), model: model, deck: .b, span: 64000)
    #expect(model.playbackSnapshot?.b.performanceRate == -1)
    model.selectSuperSlicerFamily(.turntablism, deck: .a)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.b.touchActive == true)
    #expect(model.playbackSnapshot?.b.performanceRate == -1)
    a.handle(.init(phase: .moved, points: [reverse], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    a.handle(.init(phase: .ended, points: [reverse], ending: [1]), model: model, deck: .a, span: 64000)
    a.handle(.init(phase: .began, points: [reverse], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.performanceRate == -1)
    a.handle(.init(phase: .ended, points: [reverse], ending: [1]), model: model, deck: .a, span: 64000)
    b.handle(.init(phase: .ended, points: [reverse], ending: [1]), model: model, deck: .b, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.b.touchActive == false)
    await model.finishForShutdown()
}

@Test @MainActor func superSlicerBlankContactNeverReplacesValidHeldRegion() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.selectSuperSlicerFamily(.pitch, deck: .a)
    model.viewport[.a] = 0
    let session = WaveformGestureSession()
    let valid = SurfacePoint(id: 1, x: 0.7, y: 0.1)
    let blank = SurfacePoint(id: 2, x: 0.01, y: 0.9)
    session.handle(.init(phase: .began, points: [valid], ending: []), model: model, deck: .a, span: 64000)
    let position = model.playbackSnapshot?.a.sourceFrame
    let rate = model.playbackSnapshot?.a.performanceRate
    session.handle(.init(phase: .began, points: [valid, blank], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.sourceFrame == position)
    #expect(model.playbackSnapshot?.a.performanceRate == rate)
    session.handle(.init(phase: .ended, points: [valid, blank], ending: [1]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    session.handle(.init(phase: .ended, points: [blank], ending: [2]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.sourceFrame == position)
    #expect(model.playbackSnapshot?.a.performanceRate == 1)
    await model.finishForShutdown()
}

@Test(.timeLimit(.minutes(2)), arguments: [false, true], [false, true]) @MainActor
func loopStutterRowsWrapAndReleaseOnTheSelectedTimeline(looping: Bool, flux: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    let rate = track.analysis.sampleRate
    let start = 3 * rate
    let end = 5 * rate
    let slice = (end - start) / 8
    let sliceStart = start + 4 * slice
    let framesPerBuffer = 2048
    let buffersPerHold = 8
    let step = Double(framesPerBuffer * buffersPerHold) * rate / model.playback.core.sampleRate
    model.toggleFreeze(deck: .a)
    model.performance.slicerQuantize = false

    for (row, y, length) in [(0, 0.1, slice / 3), (1, 0.5, slice / 2), (2, 0.9, slice)] {
        if model.playbackSnapshot?.a.loopEnabled == true {
            model.perform(.loop, deck: .a, enabled: false)
            await model.playback.flushSourcePreparations()
        }
        try model.playback.dropWaveform(at: 8 * rate + 1234.5, snap: false, deck: .a)
        await model.playback.flushSourcePreparations()
        model.refreshPlayback()
        model.perform(.flux, deck: .a, enabled: flux)
        if looping {
            model.setLoop(start: start, end: end, deck: .a)
            await model.playback.flushSourcePreparations()
            model.refreshPlayback()
        }
        model.viewport[.a] = (start + end) / 2
        let before = try #require(model.playbackSnapshot?.a)
        #expect(before.phase == .playing && before.synced && before.loopEnabled == looping)

        let session = WaveformGestureSession()
        let point = SurfacePoint(id: 1, x: 0.54, y: y)
        session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a, span: end - start)
        #expect(model.superSlicerRows[.a] == row)
        await model.playback.flushSourcePreparations()
        model.refreshPlayback()
        let active = try #require(model.playbackSnapshot?.a)
        #expect(active.touchActive && active.sourceFrame == sliceStart && active.performanceRate == 1)
        #expect(abs(active.touchEnd - sliceStart - length) < 0.0001)

        var peak: Float = 0
        for _ in 0..<buffersPerHold {
            let output = model.playback.core.renderOffline(frames: framesPerBuffer)
            peak = max(peak, output.left.map(abs).max() ?? 0)
        }
        model.refreshPlayback()
        let held = try #require(model.playbackSnapshot?.a)
        let expectedHeld = sliceStart + step.truncatingRemainder(dividingBy: length)
        #expect(peak > 0.0001)
        #expect(abs(held.sourceFrame - expectedHeld) < 0.0001, "Held \(held.sourceFrame), expected \(expectedHeld)")
        let parent = start + (before.sourceFrame - start + step).truncatingRemainder(dividingBy: end - start)
        let expected = flux ? (looping ? parent : held.continuingFrame) : held.sourceFrame

        session.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a, span: end - start)
        #expect(model.superSlicerRows[.a] == nil)
        await model.playback.flushSourcePreparations()
        model.refreshPlayback()
        let released = try #require(model.playbackSnapshot?.a)
        #expect(released.phase == .playing && released.synced && !released.touchActive && released.loopEnabled == looping)
        #expect(abs(released.sourceFrame - expected) < 0.0001, "Released \(released.sourceFrame), expected \(expected)")
    }
    #expect(model.playback.sourcePreparationFailures == 0)
    #expect(!model.playback.core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}

@Test @MainActor func loopStutterChangesLengthWithoutRetriggeringInsideOneRow() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.selectSuperSlicerFamily(.loopStutter, deck: .a)
    let session = WaveformGestureSession()
    let third = SurfacePoint(id: 1, x: 0.4, y: 0.1)
    session.handle(.init(phase: .began, points: [third], ending: []), model: model, deck: .a, span: 64000)
    let thirdEnd = 56000 + 8000.0 / 3
    #expect(model.playbackSnapshot?.a.touchEnd == thirdEnd)
    for (y, end) in [(0.2, thirdEnd), (0.5, 60000.0), (0.6, 60000.0), (0.9, 64000.0)] {
        let previousEnd = model.playbackSnapshot?.a.touchEnd
        _ = model.playback.core.renderOffline(frames: 128)
        model.refreshPlayback()
        let advanced = try #require(model.playbackSnapshot?.a.sourceFrame)
        let point = SurfacePoint(id: 1, x: 0.4, y: y)
        session.handle(.init(phase: .moved, points: [point], ending: []), model: model, deck: .a, span: 64000)
        let state = try #require(model.playbackSnapshot?.a)
        #expect(state.touchStart == 56000 && state.touchEnd == end && state.performanceRate == 1)
        #expect(state.sourceFrame == (previousEnd == end ? advanced : 56000))
    }
    let last = SurfacePoint(id: 1, x: 0.4, y: 0.9)
    session.handle(.init(phase: .ended, points: [last], ending: [1]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.performanceRate == 1)
    await model.finishForShutdown()
}

@Test @MainActor func loopStutterOldestContactControlsTheLengthUntilItLifts() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.selectSuperSlicerFamily(.loopStutter, deck: .a)
    let other = try #require(model.playbackSnapshot?.b)
    let session = WaveformGestureSession()
    let third = SurfacePoint(id: 1, x: 0.4, y: 0.1)
    let full = SurfacePoint(id: 2, x: 0.4, y: 0.9)
    session.handle(.init(phase: .began, points: [third], ending: []), model: model, deck: .a, span: 64000)
    session.handle(.init(phase: .began, points: [third, full], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchEnd == 56000 + 8000.0 / 3)
    #expect(model.superSlicerRows[.a] == 0)
    session.handle(.init(phase: .ended, points: [third, full], ending: [2]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == true && model.playbackSnapshot?.a.touchEnd == 56000 + 8000.0 / 3)
    #expect(model.superSlicerRows[.a] == 0)
    session.handle(.init(phase: .began, points: [third, full], ending: []), model: model, deck: .a, span: 64000)
    session.handle(.init(phase: .ended, points: [third, full], ending: [1]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == true && model.playbackSnapshot?.a.touchEnd == 64000)
    #expect(model.superSlicerRows[.a] == 2)
    #expect(model.playbackSnapshot?.b == other)
    session.handle(.init(phase: .cancelled, points: [full], ending: [2]), model: model, deck: .a, span: 64000)
    #expect(model.superSlicerRows[.a] == nil)
    #expect(model.playbackSnapshot?.a.touchActive == false && model.playbackSnapshot?.a.performanceRate == 1)
    await model.finishForShutdown()
}

@Test @MainActor func loopStutterClipsPlayableLengthsAndKeepsOneFrameMinimum() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.selectSuperSlicerFamily(.loopStutter, deck: .a)
    let frameCount = Double(try #require(model.track(.a)).analysis.frameCount)
    let framesPerBeat = try #require(model.grid(.a)?.framesPerBeat)
    for (center, x, baseStart, baseEnd) in [
        (4500.0, 0.4, 0.0, 4500.0), (frameCount - 1000, 0.5, frameCount - 1000, frameCount),
        (frameCount - 1, 0.5, frameCount - 1, frameCount),
    ] {
        for (y, fraction) in [(0.1, 1.0 / 3), (0.5, 0.5), (0.9, 1.0)] {
            model.viewport[.a] = center
            let session = WaveformGestureSession()
            let point = SurfacePoint(id: 1, x: x, y: y)
            session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a, span: 64000)
            let state = try #require(model.playbackSnapshot?.a)
            #expect(state.touchActive && state.touchStart == baseStart)
            var expected = min(baseEnd, baseStart + max(1, (baseEnd - baseStart) * fraction))
            if baseStart == frameCount - 1000 {
                // The final column has 186 ticks. A third expands from 62 to 124 ticks.
                expected = y == 0.1 ? baseStart + 124 * framesPerBeat / 4096 : frameCount
            }
            #expect(abs(state.touchEnd - expected) < 0.000001)
            #expect(state.touchEnd - state.touchStart >= 1 && state.touchEnd <= frameCount)
            session.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a, span: 64000)
        }
    }
    await model.finishForShutdown()
}

@Test @MainActor func loopStutterRowChangeRetainsSlicerQuantizeAndCancelsPendingEntry() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.performance.slicerQuantize = true
    model.performance.quantize = 4
    model.selectSuperSlicerFamily(.loopStutter, deck: .a)
    let session = WaveformGestureSession()
    let third = SurfacePoint(id: 1, x: 0.4, y: 0.1)
    let half = SurfacePoint(id: 1, x: 0.4, y: 0.5)
    session.handle(.init(phase: .began, points: [third], ending: []), model: model, deck: .a, span: 64000)
    let boundary = try #require(model.playbackSnapshot?.masterBeat)
    session.handle(.init(phase: .moved, points: [half], ending: []), model: model, deck: .a, span: 64000)
    let pending = try #require(model.playbackSnapshot?.a)
    #expect(pending.jumpPending && pending.pendingTouchEnd == 60000 && pending.pendingTouchRate == 1)
    #expect(pending.pendingJumpBeat == boundary)
    session.handle(.init(phase: .ended, points: [half], ending: [1]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == false && model.playbackSnapshot?.a.jumpPending == false)
    _ = model.playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.touchActive == false)
    await model.finishForShutdown()
}

@Test(arguments: [SuperSlicerFamily.loopStutter, .turntablism]) @MainActor
func superSlicerFluxReleaseKeepsOtherDeckSamplesAndClockExact(_ family: SuperSlicerFamily) async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let initial = try #require(model.playbackSnapshot)
    let asset = try #require(model.playback.core.asset(generation: initial.b.generation))
    let track = try #require(model.track(.b))
    let reference = try SampleTransport(sampleRate: model.playback.core.sampleRate)
    let generation = try reference.load(
        asset, deck: .b, grid: track.grid, synced: initial.b.synced, keylock: initial.b.keylock)
    #expect(reference.processControlsWhileIdle())
    model.setMixer(.crossfader, value: 1)
    model.setMixer(.volume, value: 0, deck: .a)
    try reference.setMixer(.crossfader, value: 1)
    try model.playback.play(.b)
    try model.playback.setSync(false, deck: .a)
    try model.playback.play(.a)
    await model.playback.flushSourcePreparations()
    try reference.play(deck: .b, generation: generation)
    #expect(reference.processControlsWhileIdle())
    _ = model.playback.core.renderOffline(frames: 512)
    _ = reference.renderOffline(frames: 512)
    model.refreshPlayback()
    model.selectSuperSlicerFamily(family, deck: .a)
    model.perform(.flux, deck: .a, enabled: true)
    let session = WaveformGestureSession()
    let rows = family == .turntablism ? [0.5, 0.5, 0.9, 0.3] : [0.1, 0.5, 0.9, 0.2]
    for (index, y) in rows.enumerated() {
        let point = SurfacePoint(id: 1, x: index == 1 ? 0.41 : 0.4, y: y)
        session.handle(
            .init(phase: index == 0 ? .began : .moved, points: [point], ending: []), model: model, deck: .a, span: 64000
        )
        for _ in 0..<4 {
            let actual = model.playback.core.renderOffline(frames: 256)
            let expected = reference.renderOffline(frames: 256)
            #expect(actual.left == expected.left && actual.right == expected.right)
            #expect(model.playback.core.snapshot()?.masterBeat == reference.snapshot()?.masterBeat)
            #expect(model.playback.core.snapshot()?.b.sourceFrame == reference.snapshot()?.b.sourceFrame)
        }
        model.refreshPlayback()
    }
    let held = try #require(model.playbackSnapshot?.a)
    #expect(held.touchActive && held.touchWasPlaying)
    let continuing = held.continuingFrame
    let point = SurfacePoint(id: 1, x: 0.4, y: 0.2)
    session.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.sourceFrame == continuing)
    #expect(model.playbackSnapshot?.a.touchActive == false && model.playbackSnapshot?.a.performanceRate == 1)
    let actual = model.playback.core.renderOffline(frames: 512)
    let expected = reference.renderOffline(frames: 512)
    #expect(actual.left == expected.left && actual.right == expected.right)
    await model.finishForShutdown()
}

@Test @MainActor func loopStutterContextChangesDoNotReuseTheHeldContact() async throws {
    let (model, root) = try await superSlicerFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let point = SurfacePoint(id: 1, x: 0.4, y: 0.9)
    for change in 0..<3 {
        if model.editing.contains(.a) { model.toggleGridEditing(deck: .a) }
        model.selectSuperSlicerFamily(.loopStutter, deck: .a)
        let session = WaveformGestureSession()
        session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a, span: 64000)
        #expect(model.playbackSnapshot?.a.touchActive == true && model.playbackSnapshot?.a.touchEnd == 64000)
        switch change {
        case 0: model.selectSuperSlicerFamily(.pitch, deck: .a)
        case 1: model.toggleGridEditing(deck: .a)
        default: model.toggleFreeze(deck: .a)
        }
        session.handle(.init(phase: .moved, points: [point], ending: []), model: model, deck: .a, span: 64000)
        #expect(model.playbackSnapshot?.a.touchActive == false)
        session.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a, span: 64000)
    }
    if model.editing.contains(.a) { model.toggleGridEditing(deck: .a) }
    model.selectSuperSlicerFamily(.loopStutter, deck: .a)
    let held = WaveformGestureSession()
    held.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a, span: 64000)
    let oldID = model.loaded[.a]
    model.stopAudio()
    let source = slicerFixtureAudio("clock-b-128.wav")
    var analysis = try await AnalysisWorker.shared.waveformOnly(url: source)
    analysis.musicalAnalysisDeferred = false
    let replacement = try Track(title: "Replacement", mediaFilename: "replacement-clock.wav", analysis: analysis)
    try FileManager.default.copyItem(at: source, to: model.store.mediaDirectory.appendingPathComponent(replacement.mediaFilename))
    #expect(replacement.id != oldID)
    model.library.tracks.append(replacement)
    model.load(trackID: replacement.id, deck: .a)
    await model.flushWrites()
    let newGeneration = try #require(model.playbackSnapshot?.a.generation)
    held.handle(.init(phase: .moved, points: [point], ending: []), model: model, deck: .a, span: 64000)
    #expect(model.loaded[.a] == replacement.id && model.playbackSnapshot?.a.generation == newGeneration)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    held.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a, span: 64000)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    await model.finishForShutdown()
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true], [SuperSlicerFamily.loopStutter, .pitch]) @MainActor
func fixedRateSlicerColdRowsKeepAudioUntilReadyAndCancelSafely(_ cancel: Bool, family: SuperSlicerFamily) async throws {
    let source = slicerFixtureAudio("clock-a-120.wav")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = try WorkspaceStore(root: root)
    try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent("source.wav"))
    let analysis = AudioAnalysis(
        implementation: "slice-cold-fixture", configurationID: "fixture",
        contentSHA256: try AudioAnalyzer.sha256(url: source), sampleRate: 44100, frameCount: 705600, channelCount: 2,
        waveformFramesPerBin: 441, waveform: [], bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil,
        keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Slice cold fixture", mediaFilename: "source.wav", analysis: analysis)
    let streamed = try PlaybackController(offline: true, streamingPlayback: true)
    let reference = try PlaybackController(offline: true)
    defer {
        streamed.stopAudio()
        reference.stopAudio()
        try? FileManager.default.removeItem(at: root)
    }
    try await streamed.load(track: track, store: store, deck: .a)
    try await reference.load(track: track, store: store, deck: .a)
    try streamed.setMasterBPM(180)
    try reference.setMasterBPM(180)
    try streamed.play(.a)
    try reference.play(.a)
    for _ in 0..<32 {
        _ = streamed.core.renderOffline(frames: 512)
        _ = reference.core.renderOffline(frames: 512)
    }
    let model = try ReplicaModel(root: root, playback: streamed)
    model.library.tracks = [track]
    model.loaded[.a] = track.id
    model.frozen.insert(.a)
    model.superSlicerFamilies[.a] = family
    model.viewport[.a] = 12 * 44100
    model.performance.slicerQuantize = false
    model.refreshPlayback()
    let session = WaveformGestureSession()
    let first = SurfacePoint(id: 1, x: 0.55, y: family == .pitch ? 0.1 : 0.5)
    let second = SurfacePoint(id: 1, x: 0.55, y: family == .pitch ? 0.9 : 0.1)
    session.handle(.init(phase: .began, points: [first], ending: []), model: model, deck: .a, span: 8 * 44100)
    #expect(streamed.preparingSourceDecks.contains(.a) && model.playbackSnapshot?.a.touchActive == false)
    let continuing = streamed.core.renderOffline(frames: 512)
    let expected = reference.core.renderOffline(frames: 512)
    #expect(continuing.left == expected.left && continuing.right == expected.right)
    session.handle(.init(phase: .moved, points: [second], ending: []), model: model, deck: .a, span: 8 * 44100)
    let requests = streamed.sourcePreparationRequests
    for offset in 0..<24 {
        let move = SurfacePoint(id: 1, x: second.x, y: second.y + Double(offset) / 1000)
        session.handle(.init(phase: .moved, points: [move], ending: []), model: model, deck: .a, span: 8 * 44100)
    }
    #expect(streamed.sourcePreparationRequests == requests)
    if cancel {
        session.handle(.init(phase: .ended, points: [second], ending: [1]), model: model, deck: .a, span: 8 * 44100)
    }
    await streamed.flushSourcePreparations()
    model.refreshPlayback()
    if cancel {
        #expect(model.playbackSnapshot?.a.touchActive == false)
    } else {
        #expect(model.playbackSnapshot?.a.touchActive == true)
        let start = 12.0 * 44100
        let end = start + (family == .pitch ? 44100 : 44100.0 / 3)
        let rate = family == .pitch ? 3072.0 / 4096 : 1
        #expect(model.playbackSnapshot?.a.touchStart == start)
        #expect(model.playbackSnapshot?.a.touchEnd == end)
        #expect(model.playbackSnapshot?.a.performanceRate == rate)
        try reference.perform(.touch, deck: .a, value: start, end: end, touchRate: rate)
    }
    for _ in 0..<32 {
        let actual = streamed.core.renderOffline(frames: 256)
        let expected = reference.core.renderOffline(frames: 256)
        #expect(actual.left == expected.left && actual.right == expected.right)
        try await Task.sleep(for: .milliseconds(1))
    }
    #expect(streamed.sourcePreparationFailures == 0 && !streamed.core.streamingSummary().continuityFailed)
    if !cancel {
        session.handle(.init(phase: .ended, points: [second], ending: [1]), model: model, deck: .a, span: 8 * 44100)
    }
    await model.finishForShutdown()
}
