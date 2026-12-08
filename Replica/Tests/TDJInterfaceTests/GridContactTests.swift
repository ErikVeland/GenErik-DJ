import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@MainActor private func prepareMagneticContact(
    model: ReplicaModel, track: Track, events: [Double] = []
) async throws -> BeatGrid {
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.cancelMagneticGridPreparation(deck: .a)
    let load = try #require(model.loadIdentity(.a))
    let records = events.map { ["seconds": $0, "weight": 1.0] }
    let data = try JSONEncoder().encode(["events": records])
    let prepared = try JSONDecoder().decode(PreparedMagneticGridEvents.self, from: data)
    model.preparedMagneticGridEvents[.a] = (load, prepared)
    return try #require(model.grid(.a))
}

@MainActor private func releaseMagneticDrag(model: ReplicaModel, grid: BeatGrid) {
    model.toggleGridEditing(deck: .a)
    model.viewport[.a] = grid.anchorFrame
    let session = WaveformGestureSession()
    let start = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    let end = SurfacePoint(id: 1, x: 0.55, y: 0.5)
    let span = grid.framesPerBeat * 4
    session.handle(.init(phase: .began, points: [start], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .moved, points: [end], ending: []), model: model, deck: .a, span: span)
    #expect(model.gridGestureDraft[.a] != nil)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    session.handle(.init(phase: .ended, points: [end], ending: [1]), model: model, deck: .a, span: span)
}

@Test @MainActor func largeGridDragCommitsThePreparedEventFit() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track, events: [4.04, 4.41, 5.05, 5.4])
    model.jump(12_000, deck: .a, quantized: false)
    let originalFrame = model.playback.core.snapshot()?.a.sourceFrame
    releaseMagneticDrag(model: model, grid: grid)
    #expect(model.gridGestureDraft[.a] != nil)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    model.toggleGridEditing(deck: .a)
    await model.flushWrites()
    let fitted = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(fitted.bpm == 122.44902801513672)
    let barsFromArchiveAnchor = fitted.beat(atFrame: 5292) / 4
    #expect(abs(barsFromArchiveAnchor - barsFromArchiveAnchor.rounded()) < 0.0000001)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == originalFrame)
    #expect(model.library.track(id: track.id)?.grid == fitted)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func lateMagneticFitDoesNotOverwriteADownbeatOrReload(reload: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    let load = model.loadIdentity(.a)
    releaseMagneticDrag(model: model, grid: grid)
    let delayed = try #require(model.pendingMagneticGridFits[.a]?.task)
    var expected = grid
    if reload {
        model.load(trackID: track.id, deck: .a)
    } else {
        try expected.selectDownbeat(2)
        model.selectDownbeat(deck: .a, beat: 2)
    }
    await delayed.value
    await model.flushWrites()
    #expect((load != model.loadIdentity(.a)) == reload)
    #expect(model.gridGestureDraft[.a] == nil)
    #expect(model.playback.core.snapshot()?.a.grid == expected)
    #expect(model.library.track(id: track.id)?.grid == expected)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func magneticPinchKeepsTheSurvivingContactWhenFitFinishes(settleFirst: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    model.toggleGridEditing(deck: .a)
    model.viewport[.a] = grid.anchorFrame
    let session = WaveformGestureSession()
    let span = grid.framesPerBeat * 4
    func point(_ id: Int, _ x: Double) -> SurfacePoint { .init(id: id, x: x, y: 0.5) }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a, span: span)
    }
    send(.began, [point(1, 0.25), point(2, 0.75)])
    send(.moved, [point(1, 0.225), point(2, 0.775)])
    let preview = try #require(model.gridGestureDraft[.a])
    send(.ended, [point(1, 0.225), point(2, 0.775)], ending: [2])
    let first = try #require(model.pendingMagneticGridFits[.a])
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    if settleFirst { await first.task.value }
    let expectedBPM = settleFirst ? try #require(model.grid(.a)?.bpm) : preview.bpm
    send(.moved, [point(1, 0.25)])
    #expect(abs((model.gridGestureDraft[.a]?.bpm ?? 0) - expectedBPM) < 0.001)
    send(.ended, [point(1, 0.25)], ending: [1])
    if !settleFirst {
        #expect(model.pendingMagneticGridFits[.a]?.request != first.request)
        #expect(first.task.isCancelled)
        #expect(model.playback.core.snapshot()?.a.grid == grid)
    }
    await model.flushWrites()
    #expect(abs((model.playback.core.snapshot()?.a.grid?.bpm ?? 0) - expectedBPM) < 0.001)
    #expect(model.gridGestureDraft[.a] == nil)
    await model.finishForShutdown()
}

@Test @MainActor func magneticGridPreparationYieldsWithoutHoldingDeckReadiness() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let gate = model.playback.core.performanceWorkGate
    gate.setProtected(true)
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    #expect(model.playbackSnapshot?.a.phase == .ready)
    #expect(!model.preparingTrack.contains(.a))
    #expect(model.preparedMagneticGridEvents[.a] == nil)
    let task = try #require(model.magneticGridPreparation[.a]?.task)
    gate.setProtected(false)
    await task.value
    #expect(model.preparedMagneticGridEvents[.a]?.load == model.loadIdentity(.a))
    await model.finishForShutdown()
}

@Test @MainActor func extraGridContactCannotCommitAnUnrelatedPhaseShift() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let grid = try #require(model.grid(.a))
    model.editing.insert(.a)
    model.viewport[.a] = 96000
    let session = WaveformGestureSession()
    let first = SurfacePoint(id: 1, x: 0.25, y: 0.5)
    let moved = SurfacePoint(id: 1, x: 0.3, y: 0.5)
    let second = SurfacePoint(id: 2, x: 0.75, y: 0.5)
    session.handle(.init(phase: .began, points: [first], ending: []), model: model, deck: .a, span: 96000)
    session.handle(.init(phase: .moved, points: [moved], ending: []), model: model, deck: .a, span: 96000)
    #expect(model.gridGestureDraft[.a] != nil)
    session.handle(.init(phase: .began, points: [moved, second], ending: []), model: model, deck: .a, span: 96000)
    session.handle(.init(phase: .moved, points: [moved, second], ending: []), model: model, deck: .a, span: 96000)
    session.handle(.init(phase: .ended, points: [moved, second], ending: [1, 2]), model: model, deck: .a, span: 96000)
    await model.flushWrites()
    #expect(model.gridGestureDraft[.a] == nil)
    #expect(model.grid(.a) == grid)
    #expect(model.viewport[.a] == 96000)
    model.editing.remove(.a)
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 100)
    model.refreshPlayback()
    let playing = try #require(model.playbackSnapshot?.a)
    model.previewing.insert(.a)
    model.viewport[.a] = 150000
    model.returnToPlayhead(deck: .a)
    #expect(!model.previewing.contains(.a))
    #expect(model.viewport[.a] == playing.sourceFrame)
    #expect(model.playbackSnapshot?.a.sourceFrame == playing.sourceFrame)
    #expect(model.playbackSnapshot?.a.phase == playing.phase)
    model.frozen.insert(.a)
    model.viewport[.a] = 0
    model.performance.slicerQuantize = false
    let slices = WaveformGestureSession()
    let span = track.analysis.sampleRate * 8
    let blank = SurfacePoint(id: 2, x: 0.05, y: 0.5)
    let valid = SurfacePoint(id: 1, x: 0.75, y: 0.5)
    slices.handle(.init(phase: .began, points: [blank], ending: []), model: model, deck: .a, span: span)
    slices.handle(.init(phase: .ended, points: [blank], ending: [2]), model: model, deck: .a, span: span)
    #expect(model.playbackSnapshot?.a.sourceFrame == playing.sourceFrame)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    slices.handle(.init(phase: .began, points: [valid], ending: []), model: model, deck: .a, span: span)
    let heldFrame = model.playbackSnapshot?.a.sourceFrame
    #expect(model.playbackSnapshot?.a.touchActive == true)
    slices.handle(.init(phase: .began, points: [valid, blank], ending: []), model: model, deck: .a, span: span)
    #expect(model.playbackSnapshot?.a.sourceFrame == heldFrame)
    slices.handle(.init(phase: .ended, points: [valid, blank], ending: [1]), model: model, deck: .a, span: span)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    slices.handle(.init(phase: .ended, points: [blank], ending: [2]), model: model, deck: .a, span: span)
    #expect(model.playbackSnapshot?.a.sourceFrame == heldFrame)
    await model.finishForShutdown()
}

@Test @MainActor func gridPinchFitsBeatSpacingAtTheFingerMidpointOnRelease() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.cancelMagneticGridPreparation(deck: .a)
    model.setSync(false, deck: .a)
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    let original = try #require(model.playback.core.snapshot().map(\.a))
    #expect(original.phase == .playing && !original.synced)
    let grid = try #require(model.grid(.a))
    model.editing.insert(.a)
    model.viewport[.a] = 96000
    let session = WaveformGestureSession()
    var span = 96000.0
    var zooms: [Double] = []
    func point(_ id: Int, _ x: Double) -> SurfacePoint { .init(id: id, x: x, y: 0.5) }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], _ ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a, span: span) {
            span = $0
            zooms.append($0)
        }
    }
    send(.began, [point(1, 0.25)])
    send(.moved, [point(1, 0.3)])
    #expect(model.gridGestureDraft[.a] != nil)
    send(.began, [point(1, 0.3), point(2, 0.75)])
    send(.moved, [point(2, 0.75), point(1, 0.3)])
    #expect(zooms.isEmpty && model.gridGestureDraft[.a] == nil && model.viewport[.a] == 96000)
    send(.moved, [point(2, 0.825), point(1, 0.225)])
    #expect(abs(span - 72000) < 0.000001)
    #expect(abs((model.viewport[.a] ?? 0) - 96600) < 0.000001)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    #expect(abs((model.gridInspectionTiming(.a)?.fixed.bpm ?? 0) - grid.bpm * 4 / 3) < 0.000001)
    let count = zooms.count
    send(.ended, [point(1, 0.225), point(2, 0.825)], [2])
    let released = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(released.bpm > grid.bpm)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == original.sourceFrame)
    send(.ended, [point(1, 0.225)], [1])
    #expect(zooms.count == count && model.playback.core.snapshot()?.a.grid == released)
    // A third contact ends zoom ownership until every contact has lifted.
    send(.began, [point(3, 0.25), point(4, 0.75)])
    send(.began, [point(3, 0.25), point(4, 0.75), point(5, 0.5)])
    send(.ended, [point(3, 0.25), point(4, 0.75), point(5, 0.5)], [5])
    send(.moved, [point(3, 0.1), point(4, 0.9)])
    send(.ended, [point(3, 0.1), point(4, 0.9)], [3, 4])
    #expect(zooms.count == count)
    send(.began, [point(6, 0.25), point(7, 0.75)])
    send(.moved, [point(6, 0.1), point(7, 0.9)])
    #expect(span < 72000)
    send(.cancelled, [point(6, 0.1), point(7, 0.9)], [6, 7])
    #expect(abs(span - 72000) < 0.000001 && model.grid(.a) == released)
    send(.began, [point(8, 0.25), point(9, 0.75)])
    let beforeModeChange = zooms.count
    model.editing.remove(.a)
    send(.moved, [point(8, 0.1), point(9, 0.9)])
    send(.ended, [point(8, 0.1), point(9, 0.9)], [8, 9])
    #expect(zooms.count == beforeModeChange)

    // A view left wider than the track can still receive a stationary pinch.
    model.editing.insert(.a)
    span = Double(track.analysis.frameCount) + 1000
    let stationary = [point(10, 0.25), point(11, 0.75)]
    send(.began, stationary)
    send(.ended, stationary, [10, 11])
    #expect(zooms.count == beforeModeChange)
    await model.flushWrites()
    #expect(model.grid(.a) == released)
    #expect(model.library.track(id: track.id)?.grid == released)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == original.sourceFrame)
    await model.finishForShutdown()
}

@Test @MainActor func gridEditsTakeEffectBeforeDoneWithoutSeeking() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.jump(12_000, deck: .a, quantized: false)
    let before = try #require(model.playback.core.snapshot()?.a)
    let grid = try #require(before.grid)
    model.toggleGridEditing(deck: .a)
    let session = WaveformGestureSession()
    let began = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    let moved = SurfacePoint(id: 1, x: 0.515625, y: 0.5)
    session.handle(.init(phase: .began, points: [began], ending: []), model: model, deck: .a, span: 64_000)
    session.handle(.init(phase: .moved, points: [moved], ending: []), model: model, deck: .a, span: 64_000)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    session.handle(.init(phase: .ended, points: [moved], ending: [1]), model: model, deck: .a, span: 64_000)
    let shifted = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(shifted.anchorFrame == grid.anchorFrame - 1000)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == before.sourceFrame)
    let downbeat = (grid.downbeatOffset + 1) % 4
    model.chooseGridDownbeat(beat: downbeat + 4, deck: .a)
    #expect(model.playback.core.snapshot()?.a.grid?.downbeatOffset == downbeat)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == before.sourceFrame)
    #expect(model.editing.contains(.a))
    await model.flushWrites()
    model.toggleGridEditing(deck: .a)
    #expect(model.library.track(id: track.id)?.grid?.anchorFrame == shifted.anchorFrame)
    #expect(model.library.track(id: track.id)?.grid?.downbeatOffset == downbeat)
    await model.finishForShutdown()
}

@Test func gridZoomUsesTheExistingStripeScaleBounds() {
    #expect(WaveformZoom.frames(1, sampleRate: 48000, frameCount: 240 * 48000) == 48_000)
    #expect(WaveformZoom.frames(999 * 48000, sampleRate: 48000, frameCount: 240 * 48000) == 240 * 48_000)
    #expect(WaveformZoom.frames(96_000, sampleRate: 44100, frameCount: 705_600) == 96_000)
    #expect(WaveformZoom.frames(1, sampleRate: 48000, frameCount: 24000) == 24_000)
}

@Test @MainActor func deckZoomResetsOnSameTrackReloadAndKeepsTheOtherDecksZoom() async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let fixtures = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.importFiles(["clock-a-120.wav", "clock-b-128.wav"].map { fixtures.appendingPathComponent($0) })
    let tracks = model.library.tracks.sorted { ($0.bpm ?? 0) < ($1.bpm ?? 0) }
    let a = try #require(tracks.first)
    let b = try #require(tracks.last)
    try #require(a.bpm != b.bpm)
    model.load(trackID: a.id, deck: .a)
    model.load(trackID: b.id, deck: .b)
    await model.flushWrites()

    #expect(model.waveformZoomSeconds(deck: .a) == 2.5)
    #expect(model.waveformZoomSeconds(deck: .b) == 2.5)
    let original = try #require(model.loadIdentity(.a))
    model.setWaveformZoomSeconds(4, deck: .a, loadID: original)
    model.setWaveformZoomSeconds(6, deck: .b, loadID: model.loadIdentity(.b))
    #expect(model.waveformZoomSeconds(deck: .a) == 4)

    model.load(trackID: a.id, deck: .a)
    #expect(model.waveformZoomSeconds(deck: .a) == 2.5)
    await model.flushWrites()
    #expect(model.loaded[.a] == a.id)
    #expect(model.loadIdentity(.a) != original)
    model.setWaveformZoomSeconds(4, deck: .a, loadID: original)
    #expect(model.waveformZoomSeconds(deck: .a) == 2.5)
    #expect(model.waveformZoomSeconds(deck: .b) == 6)
    await model.finishForShutdown()
}

@Test @MainActor func beatFixCentersDownbeatWithoutSeekingAndRetainsInspection() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.jump(12_000, deck: .a, quantized: false)
    let before = try #require(model.playbackSnapshot?.a.sourceFrame)
    let timing = try #require(model.timing(.a))
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    let playing = try #require(model.playbackSnapshot?.a)
    #expect(playing.phase == .playing)
    let target = try #require(timing.nearestDownbeatFrame(
        to: playing.sourceFrame, within: 0..<Double(track.analysis.frameCount)))
    model.toggleGridEditing(deck: .a)
    #expect(model.viewport[.a] == target)
    #expect(model.playbackSnapshot?.a.sourceFrame == playing.sourceFrame)
    for _ in 0..<3 {
        _ = model.playback.core.renderOffline(frames: 512)
        model.refreshPlayback()
        #expect(model.viewport[.a] == target)
    }
    #expect(model.playbackSnapshot?.a.sourceFrame != before)
    model.viewport[.a] = 9876
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(model.viewport[.a] == 9876)
    let beforeDone = try #require(model.playbackSnapshot?.a)
    #expect(beforeDone.phase == .playing)
    model.toggleGridEditing(deck: .a)
    #expect(model.playbackSnapshot?.a.phase == .playing)
    #expect(model.playbackSnapshot?.a.sourceFrame == beforeDone.sourceFrame)
    #expect(model.viewport[.a] == beforeDone.sourceFrame)
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.phase == .playing)
    #expect(model.viewport[.a] == model.playbackSnapshot?.a.sourceFrame)
    await model.finishForShutdown()
}

@Test func gridInspectionPinsCurrentViewportWhenNoBeatOneCanBeFound() throws {
    let noGrid = GridInspectionViewport.start(current: 5000, playhead: 6000, timing: nil, frameCount: 99_000)
    #expect(noGrid.previous == 5000 && noGrid.center == 5000)
    let fixed = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000, downbeatOffset: 1)
    let short = GridInspectionViewport.start(
        current: .nan, playhead: 4000, timing: BeatTiming(fixed: fixed), frameCount: 20_000)
    #expect(short.previous == 4000 && short.center == 4000)
    let missing = GridInspectionViewport.start(current: nil, playhead: .infinity, timing: nil, frameCount: 0)
    #expect(missing.previous == 0 && missing.center == 0)
}

@Test func gridDragKeepsPhaseMovementAfterReachingFileStart() throws {
    let grid = try BeatGrid(bpm: 120, anchorFrame: 1200, sampleRate: 8000)
    let drag = GridDrag(grid: grid, viewportFrame: 1200, framesPerPoint: 8000)
    let atStart = try drag.inspectionPreview(translationPoints: 0.15, lastFrame: 32_000)
    let earlier = try drag.inspectionPreview(translationPoints: 0.30, lastFrame: 32_000)
    #expect(atStart.viewportFrame == 0 && earlier.viewportFrame == 0)
    #expect(atStart.grid.anchorFrame == 0)
    #expect(earlier.grid.anchorFrame == -1200)
    #expect(earlier.grid.frame(atBeat: 1) == 2800)
}

@Test func shiftedFlexDraftDerivesInFileEndpointsAndRetainsUnevenSpacing() throws {
    let map = BeatGridMap(
        anchors: [
            .init(beat: 0, frame: 1100), .init(beat: 2, frame: 8700),
            .init(beat: 4, frame: 17200), .init(beat: 8, frame: 33100)
        ], sampleRate: 8000)
    let shifted = try map.transforming(tempoFactor: 1, frameOffset: -2000, frameCount: 34_000)
    #expect(shifted.anchors.first?.frame == 0)
    #expect(shifted.frame(atBeat: 2) == map.frame(atBeat: 2) - 2000)
    #expect(shifted.frame(atBeat: 4) - shifted.frame(atBeat: 2)
        == map.frame(atBeat: 4) - map.frame(atBeat: 2))
    #expect(map.anchors.first?.frame == 1100)
}
