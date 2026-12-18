import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@Test @MainActor func gestureFilterReleaseLockCancellationAndRestart() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.filterTouch(x: 0.75, y: 0.2, deck: .a)
    #expect(model.playbackSnapshot?.a.mixer.filterEnabled == true)
    model.releaseFilter(deck: .a)
    #expect(model.playbackSnapshot?.a.mixer.filterEnabled == false)
    model.filterLocked.insert(.a)
    model.filterTouch(x: 0.2, y: 0.3, deck: .a)
    model.releaseFilter(deck: .a)
    #expect(model.playbackSnapshot?.a.mixer.filterEnabled == true)
    model.releaseFilter(deck: .a, cancelled: true)
    #expect(model.playbackSnapshot?.a.mixer.filterEnabled == false)
    await model.flushPreferenceWrites()
    let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    #expect(abs((restarted.playbackSnapshot?.a.mixer.filterY ?? 0) - 0.7) < 0.000001)
    #expect(restarted.playbackSnapshot?.b.mixer.filterY == 0)
}

@Test @MainActor func gestureTwoFingerLoopCancellationAndFreezeRelease() async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.importFiles([base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")])
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    model.viewport[.a] = 96000
    let session = WaveformGestureSession()
    let p = SurfacePoint(id: 1, x: 0.25, y: 0.5)
    let q = SurfacePoint(id: 2, x: 0.75, y: 0.5)
    session.handle(.init(phase: .began, points: [p], ending: []), model: model, deck: .a, span: 96000)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    session.handle(.init(phase: .began, points: [p, q], ending: []), model: model, deck: .a, span: 96000)
    #expect(model.playbackSnapshot?.a.loopEnabled == true)
    session.handle(.init(phase: .cancelled, points: [p, q], ending: [1, 2]), model: model, deck: .a, span: 96000)
    #expect(model.playbackSnapshot?.a.loopEnabled == false)
    model.frozen.insert(.a)
    model.performance.slicerQuantize = false
    session.handle(.init(phase: .began, points: [p], ending: []), model: model, deck: .a, span: 96000)
    #expect(model.playbackSnapshot?.a.touchActive == true)
    session.handle(.init(phase: .began, points: [p, q], ending: []), model: model, deck: .a, span: 96000)
    #expect(model.playbackSnapshot?.a.touchActive == true)
    session.handle(.init(phase: .ended, points: [p, q], ending: [2]), model: model, deck: .a, span: 96000)
    #expect(model.playbackSnapshot?.a.touchActive == true)
    session.handle(.init(phase: .ended, points: [p], ending: [1]), model: model, deck: .a, span: 96000)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.phase == .paused)
    session.handle(.init(phase: .began, points: [p], ending: []), model: model, deck: .a, span: 96000)
    #expect(model.playbackSnapshot?.a.touchActive == true)
    model.toggleFreeze(deck: .a)
    let afterModeChange = model.playbackSnapshot?.a.sourceFrame
    session.handle(
        .init(phase: .moved, points: [.init(id: 1, x: 0.5, y: 0.5)], ending: []), model: model, deck: .a, span: 96000)
    session.handle(.init(phase: .ended, points: [p], ending: [1]), model: model, deck: .a, span: 96000)
    #expect(model.playbackSnapshot?.a.sourceFrame == afterModeChange)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.phase == .paused)
    model.frozen.remove(.a)
    model.viewport[.a] = 96000
    session.handle(.init(phase: .began, points: [p], ending: []), model: model, deck: .a, span: 96000)
    let moved = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    session.handle(.init(phase: .moved, points: [moved], ending: []), model: model, deck: .a, span: 96000)
    session.handle(.init(phase: .ended, points: [moved], ending: [1]), model: model, deck: .a, span: 96000)
    // The drag moves the waveform by a quarter of the visible span.
    #expect(model.playbackSnapshot?.a.sourceFrame == 72000)
    #expect(model.playbackSnapshot?.a.phase == .paused)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    let emptySlot = try #require((0..<8).first { model.performance.cues[track.id]?[$0] == nil })
    model.cue(slot: emptySlot, deck: .a)
    #expect(model.performance.cues[track.id]?[emptySlot] != nil)
    await model.flushPerformanceWrites()
    let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    #expect(restarted.performance.cues[track.id]?[emptySlot] == model.performance.cues[track.id]?[emptySlot])
    model.setLoop(start: 72000, end: 120000, deck: .a)
    model.jump(96000, deck: .a, quantized: false)
    model.performance.cues[track.id, default: [:]][1] = .init(frame: 72000, loopEnd: 120000)
    model.cue(slot: 1, deck: .a)
    #expect(model.playbackSnapshot?.a.sourceFrame == 72000)
    #expect(model.playbackSnapshot?.a.phase == .playing)
}

@Test @MainActor func gesturePersistenceCoalescesOffMainActorAndKeepsNewestSnapshot() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    for index in 0..<500 {
        model.performance.cues["test-track", default: [:]][0] = .init(frame: Double(index))
        model.savePerformance()
    }
    await model.flushPerformanceWrites()
    let saved = try PerformancePreparation.load(from: root.appendingPathComponent("performance.json"))
    #expect(saved.cues["test-track"]?[0]?.frame == 499)
}

@Test @MainActor func effectSelectionPersistsWithoutAnXYGesture() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    var effect = EffectControl()
    effect.kind = 4
    effect.x = 0.3
    effect.y = 0.8
    effect.enabled = true
    effect.locked = true
    model.setEffect(effect, slot: 2, deck: .b, persist: true)
    await model.flushPerformanceWrites()
    let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let restored = try #require(restarted.effects[.b]?[2])
    #expect(restored.kind == 4)
    #expect(restored.x == 0.3 && restored.y == 0.8)
    #expect(!restored.enabled && !restored.locked)
}

@Test @MainActor func effectPadsRetainIndependentContactsAndReleaseOwnership() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let first = SurfacePoint(id: 1, x: 0.2, y: 0.3)
    let second = SurfacePoint(id: 2, x: 0.8, y: 0.6)
    model.effectTouch(.init(phase: .began, points: [first], ending: []), slot: 0, deck: .a)
    model.effectTouch(.init(phase: .began, points: [second], ending: []), slot: 1, deck: .a)
    model.effectTouch(.init(phase: .began, points: [first], ending: []), slot: 0, deck: .b)
    model.effectTouch(.init(phase: .ended, points: [first], ending: [1]), slot: 0, deck: .a)
    #expect(model.effects[.a]?[0]?.enabled == false)
    #expect(model.effects[.a]?[1]?.enabled == true)
    #expect(model.effects[.b]?[0]?.enabled == true)
    #expect(model.effects[.a]?[1]?.x == 0.8)
    #expect(model.effects[.a]?[1]?.y == 0.4)
    var locked = try #require(model.effects[.a]?[1])
    locked.locked = true
    model.setEffect(locked, slot: 1, deck: .a)
    model.effectTouch(.init(phase: .ended, points: [second], ending: [2]), slot: 1, deck: .a)
    #expect(model.effects[.a]?[1]?.enabled == true)
    model.effectTouch(.init(phase: .cancelled, points: [second], ending: [2]), slot: 1, deck: .a)
    #expect(model.effects[.a]?[1]?.enabled == true)
    #expect(model.effects[.b]?[0]?.enabled == true)
    await model.flushPerformanceWrites()
}

@Test @MainActor func twoFingerLoopDismissalWaitsForBothReleasesAndCancelsSafely() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.importFiles([
        URL(fileURLWithPath: FileManager.default.currentDirectoryPath).deletingLastPathComponent()
            .appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    ])
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    model.viewport[.a] = 96000
    let p = SurfacePoint(id: 1, x: 0.25, y: 0.2)
    let q = SurfacePoint(id: 2, x: 0.75, y: 0.2)
    let downP = SurfacePoint(id: 1, x: 0.25, y: 0.8)
    let downQ = SurfacePoint(id: 2, x: 0.75, y: 0.8)
    for cancel in [true, false] {
        model.setLoop(start: 72000, end: 120000, deck: .a)
        let session = WaveformGestureSession()
        session.handle(.init(phase: .began, points: [p, q], ending: []), model: model, deck: .a, span: 96000)
        session.handle(.init(phase: .moved, points: [downP, downQ], ending: []), model: model, deck: .a, span: 96000)
        #expect(model.playbackSnapshot?.a.loopEnabled == true)
        if cancel {
            session.handle(
                .init(phase: .cancelled, points: [downP, downQ], ending: [1, 2]), model: model, deck: .a, span: 96000)
            #expect(model.playbackSnapshot?.a.loopEnabled == true)
            #expect(model.playbackSnapshot?.a.loopStart == 72000)
        } else {
            session.handle(
                .init(phase: .ended, points: [downP, downQ], ending: [1]), model: model, deck: .a, span: 96000)
            #expect(model.playbackSnapshot?.a.loopEnabled == true)
            session.handle(.init(phase: .ended, points: [downQ], ending: [2]), model: model, deck: .a, span: 96000)
            #expect(model.playbackSnapshot?.a.loopEnabled == false)
        }
    }
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
func dismissingAStreamedLoopHonoursSyncAndFlux(flux: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    let start = track.analysis.sampleRate * 2
    try model.playback.dropWaveform(at: start + 1234.5, snap: false, deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    model.perform(.flux, deck: .a, enabled: flux)
    model.setLoop(start: start, end: start + 5500, deck: .a)
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 16000)
    model.refreshPlayback()
    let before = try #require(model.playbackSnapshot?.a)
    #expect(before.phase == .playing && before.synced && before.loopEnabled)
    #expect(before.sourceFrame != before.continuingFrame)
    var expected = before.continuingFrame

    let loop = WaveformGestureSession()
    let p = SurfacePoint(id: 1, x: 0.25, y: 0.2)
    let q = SurfacePoint(id: 2, x: 0.75, y: 0.2)
    let loweredP = SurfacePoint(id: 1, x: p.x, y: 0.8)
    let loweredQ = SurfacePoint(id: 2, x: q.x, y: 0.8)
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        loop.handle(.init(phase: phase, points: points, ending: ending),
            model: model, deck: .a, span: track.analysis.sampleRate * 2)
    }
    send(.began, [p, q])
    send(.moved, [loweredP, loweredQ])
    send(.ended, [loweredP, loweredQ], ending: [1])
    #expect(model.playbackSnapshot?.a.loopEnabled == true)
    #expect(model.playbackSnapshot?.a.sourceFrame == before.sourceFrame)
    send(.ended, [loweredQ], ending: [2])
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    if !flux {
        let waiting = try #require(model.playbackSnapshot)
        #expect(waiting.a.loopEnabled && waiting.a.pendingJumpIsLoop)
        #expect(waiting.a.pendingJumpBeat == ceil(waiting.masterBeat))
        let outputRate = model.playback.core.sampleRate
        let wait = Int(ceil((waiting.a.pendingJumpBeat - waiting.masterBeat) * outputRate * 60 / waiting.masterBPM))
        _ = model.playback.core.renderOffline(frames: wait + 512)
        model.refreshPlayback()
        expected = waiting.a.pendingJumpFrame + 512 * waiting.a.speed * track.analysis.sampleRate / outputRate
    }
    let released = try #require(model.playbackSnapshot?.a)
    #expect(released.phase == .playing && released.synced && !released.loopEnabled)
    #expect(abs(released.sourceFrame - expected) <= (flux ? 0 : released.speed))
    #expect(abs(released.continuingFrame - expected) <= (flux ? 0 : released.speed))
    var hasSignal = false
    for _ in 0..<48 {
        let output = model.playback.core.renderOffline(frames: 512)
        #expect(output.left.allSatisfy(\.isFinite) && output.right.allSatisfy(\.isFinite))
        hasSignal = hasSignal || output.left.contains { abs($0) > 0.01 }
    }
    #expect(hasSignal)
    #expect(!model.playback.core.streamingSummary().continuityFailed)
    #expect(model.playback.sourcePreparationFailures == 0)
    await model.finishForShutdown()
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true], [false, true]) @MainActor
func freezeSliceReleaseUsesTheSelectedTimeline(looping: Bool, flux: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    let rate = track.analysis.sampleRate
    let beat = try #require(model.grid(.a)?.framesPerBeat)
    let start = 3 * rate
    let end = start + 4 * beat
    try model.playback.dropWaveform(at: 8 * rate + 1234.5, snap: false, deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    model.perform(.flux, deck: .a, enabled: flux)
    if looping {
        model.setLoop(start: start, end: end, deck: .a)
        await model.playback.flushSourcePreparations()
    }
    model.toggleFreeze(deck: .a)
    model.performance.slicerQuantize = false
    model.viewport[.a] = (start + end) / 2
    let before = try #require(model.playbackSnapshot?.a)
    #expect(before.phase == .playing && before.synced && before.loopEnabled == looping)

    let session = WaveformGestureSession()
    let left = SurfacePoint(id: 1, x: 0.4, y: 0.1)
    let right = SurfacePoint(id: 2, x: 0.8, y: 0.1)
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending),
            model: model, deck: .a, span: end - start, superSlicerEnabled: false)
    }
    send(.began, [left])
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 4096)
    send(.began, [left, right])
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 4096)
    send(.ended, [left, right], ending: [1])
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let held = try #require(model.playbackSnapshot?.a)
    let independentLoopFrame = start + (before.sourceFrame - start + 8192 * rate / 48000)
        .truncatingRemainder(dividingBy: end - start)
    #expect(held.touchActive && held.touchWasPlaying)
    #expect(model.superSlicerRows[.a] == nil)
    let rightEntry = start + beat * 3
    let expectedHeld = looping ? rightEntry : rightEntry + 4096 * rate / 48000
    #expect(abs(held.sourceFrame - expectedHeld) < 0.0001)
    let expected = flux ? (looping ? independentLoopFrame : held.continuingFrame) : held.sourceFrame
    #expect(!flux || abs(expected - held.sourceFrame) > 1)
    send(.ended, [right], ending: [2])
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let released = try #require(model.playbackSnapshot?.a)
    #expect(!released.touchActive && released.phase == .playing && released.synced)
    #expect(released.loopEnabled == looping)
    #expect(abs(released.sourceFrame - expected) < 0.0001)
    #expect(released.continuingFrame == (looping ? held.continuingFrame : released.sourceFrame))
    #expect(model.frozen.contains(.a))
    let rendered = model.playback.core.renderOffline(frames: 2048)
    #expect(rendered.left.allSatisfy(\.isFinite) && rendered.right.allSatisfy(\.isFinite))
    #expect(!model.playback.core.streamingSummary().continuityFailed)
    #expect(model.playback.sourcePreparationFailures == 0)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func twoFingerLoopRetainsTouchUpWhileMixing(releaseSecondFirst: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    model.load(trackID: track.id, deck: .b)
    await model.playbackLoads?.value
    let beat = try #require(model.grid(.a)?.framesPerBeat)
    let start = 4 * beat
    model.setLoop(start: start, end: start + 2 * beat, deck: .a)
    model.setSync(false, deck: .b)
    model.pressPlay(deck: .a, vinylStop: false)
    model.pressPlay(deck: .b, vinylStop: false)
    await model.flushTransportRequests()

    let loop = WaveformGestureSession()
    let eq = FaderGestureSession()
    let crossfader = CrossfaderGestureSession()
    let eqTouch = SurfacePoint(id: 4, x: 0.5, y: 0.25)
    func waveform(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        loop.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a, span: 4 * beat)
    }
    func equalizer(_ phase: SurfaceEvent.Phase, y: Double, ending: Set<Int> = []) {
        var point = eqTouch
        point.y = y
        eq.handle(
            .init(phase: phase, points: [point], ending: ending), value: model.playbackSnapshot?.b.mixer.low ?? 1,
            range: 0...2, reset: 1, axis: .vertical
        ) { model.setMixer(.low, value: $0, deck: .b) }
    }
    func fade(_ phase: SurfaceEvent.Phase, y: Double, ending: Set<Int> = []) {
        let point = SurfacePoint(id: 5, x: 0.5, y: y)
        crossfader.handle(
            .init(phase: phase, points: [point], ending: ending), height: 100, inset: 10
        ) { model.setMixer(.crossfader, value: $0) }
    }
    func expectLoop(_ lower: Double, beats: Double) throws {
        let a = try #require(model.playbackSnapshot?.a)
        #expect(a.loopEnabled)
        #expect(abs(a.loopStart - lower) < 0.001)
        #expect(abs(a.loopEnd - a.loopStart - beats * beat) < 0.001)
        #expect(!a.touchActive)
    }

    let p = SurfacePoint(id: 1, x: 0.25, y: 0.5)
    let q = SurfacePoint(id: 2, x: 0.75, y: 0.5)
    let extra = SurfacePoint(id: 3, x: 0.1, y: 0.95)
    equalizer(.began, y: 0.25)
    waveform(.began, [p])
    waveform(.began, [p, q])
    let shiftedP = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    let shiftedQ = SurfacePoint(id: 2, x: 1, y: 0.5)
    waveform(.moved, [shiftedP, shiftedQ])
    try expectLoop(start + beat, beats: 2)
    equalizer(.moved, y: 0.75)
    #expect(model.playbackSnapshot?.b.mixer.low == 0.5)
    fade(.began, y: 0.5)
    fade(.moved, y: 0.42)
    fade(.moved, y: 0.66)
    waveform(.began, [shiftedP, shiftedQ, extra])
    try expectLoop(start + beat, beats: 2)

    let expandedP = SurfacePoint(id: 1, x: 0.25, y: 0.5)
    let expandedQ = SurfacePoint(id: 2, x: 1.25, y: 0.5)
    let lifted = releaseSecondFirst ? expandedQ : expandedP
    var remaining = releaseSecondFirst ? expandedP : expandedQ
    if releaseSecondFirst { fade(.ended, y: 0.66, ending: [5]) }
    waveform(.ended, [expandedP, expandedQ, extra], ending: [lifted.id])
    try expectLoop(start + beat, beats: 4)

    remaining.x = 0.55
    waveform(.moved, [remaining, extra])
    waveform(.ended, [remaining, extra], ending: [remaining.id])
    waveform(.cancelled, [extra], ending: [extra.id])
    equalizer(.ended, y: 0.75, ending: [eqTouch.id])
    if !releaseSecondFirst { fade(.ended, y: 0.66, ending: [5]) }
    try expectLoop(start + beat, beats: 4)
    #expect(model.playbackSnapshot?.a.mixer.low == 1)
    #expect(model.playbackSnapshot?.b.mixer.low == 0.5)

    let before = try #require(model.playback.core.snapshot())
    #expect(abs(before.crossfader - 0.7) < 0.000001)
    let output = model.playback.core.renderOffline(frames: 2048)
    let after = try #require(model.playback.core.snapshot())
    #expect(after.a.phase == .playing && after.b.phase == .playing)
    #expect(after.a.sourceFrame > before.a.sourceFrame && after.b.sourceFrame > before.b.sourceFrame)
    #expect(output.left.allSatisfy(\.isFinite) && output.right.allSatisfy(\.isFinite))
    #expect(output.left.contains { abs($0) > 0.01 })
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func movingTwoFingerLoopStopsAtTrackEdgeWithoutResizing(towardEnd: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let beat = try #require(model.grid(.a)?.framesPerBeat)
    let frameCount = Double(track.analysis.frameCount)
    let start = towardEnd ? frameCount - 3.5 * beat : 1.5 * beat
    model.setLoop(start: start, end: start + 2 * beat, deck: .a)
    let loop = WaveformGestureSession()
    let p = SurfacePoint(id: 1, x: 0.25, y: 0.5)
    let q = SurfacePoint(id: 2, x: 0.75, y: 0.5)
    let distance = towardEnd ? 0.5 : -0.5
    loop.handle(.init(phase: .began, points: [p, q], ending: []), model: model, deck: .a, span: 4 * beat)
    loop.handle(.init(phase: .moved, points: [
        .init(id: 1, x: p.x + distance, y: p.y), .init(id: 2, x: q.x + distance, y: q.y)
    ], ending: []), model: model, deck: .a, span: 4 * beat)
    let state = try #require(model.playbackSnapshot?.a)
    let expected = start + (towardEnd ? beat : -beat)
    #expect(abs(state.loopStart - expected) < 0.001)
    #expect(abs(state.loopEnd - state.loopStart - 2 * beat) < 0.001)
    loop.handle(.init(phase: .cancelled, points: [p, q], ending: [1, 2]), model: model, deck: .a, span: 4 * beat)
    #expect(model.playbackSnapshot?.a.loopStart == start)
    #expect(model.playbackSnapshot?.a.loopEnd == start + 2 * beat)
    await model.finishForShutdown()
}

@Test @MainActor func movingTwoFingerLoopKeepsItsBeatLengthAcrossFlexGridTempoChanges() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let rate = track.analysis.sampleRate
    let map = BeatGridMap(anchors: [
        .init(beat: 0, frame: 0),
        .init(beat: 8, frame: rate * 4),
        .init(beat: 16, frame: rate * 10),
    ], sampleRate: rate)
    model.library.tracks[0].analysis.adaptiveCandidate = map
    model.selectGridMode(.adaptive, deck: .a)
    await model.flushWrites()
    #expect(model.timing(.a)?.adaptive == map)
    model.setLoop(start: map.frame(atBeat: 6), end: map.frame(atBeat: 8), deck: .a)

    let loop = WaveformGestureSession()
    let p = SurfacePoint(id: 1, x: 0.25, y: 0.5)
    let q = SurfacePoint(id: 2, x: 0.75, y: 0.5)
    loop.handle(.init(phase: .began, points: [p, q], ending: []), model: model, deck: .a, span: 4 * rate)
    loop.handle(.init(phase: .ended, points: [
        .init(id: 1, x: 0.5, y: p.y), .init(id: 2, x: 1.0, y: q.y)
    ], ending: [1, 2]), model: model, deck: .a, span: 4 * rate)
    let state = try #require(model.playbackSnapshot?.a)
    #expect(state.loopEnabled)
    #expect(state.loopStart == map.frame(atBeat: 8))
    #expect(state.loopEnd == map.frame(atBeat: 10))
    await model.finishForShutdown()
}

@Test(arguments: [28.0, 29, 71, 72]) @MainActor
func iPadCrossfaderFirstTouchArmsOnlyWithinTwentyTwoPointsOfTheThumb(y: Double) {
    let session = CrossfaderGestureSession()
    var position = 0.5
    var commands = [Double]()
    func send(_ phase: SurfaceEvent.Phase, y: Double) {
        session.handle(
            .init(phase: phase, points: [.init(id: 1, x: 0.5, y: y / 100)], ending: phase == .ended ? [1] : []),
            height: 100, inset: 1, current: position, time: 0
        ) {
            position = $0
            commands.append($0)
        }
    }
    send(.began, y: y)
    #expect(commands.isEmpty)
    send(.moved, y: y + 5)
    send(.ended, y: 90)
    if abs(50 - y) < 22 {
        #expect(commands.count == 1)
        #expect(abs(position - (0.5 + 5.0 / 98)) < 0.000001)
    } else {
        #expect(commands.isEmpty)
        #expect(position == 0.5)
    }
}

@Test(arguments: [0.244, 0.245, 0.246], [21.0, 22]) @MainActor
func iPadCrossfaderCloseRecontactUsesTheArchiveTimeAndDistance(seconds: Double, distance: Double) {
    let session = CrossfaderGestureSession()
    var position = 0.5
    var commands = [Double]()
    func send(_ phase: SurfaceEvent.Phase, id: Int, y: Double, time: TimeInterval) {
        session.handle(
            .init(phase: phase, points: [.init(id: id, x: 0.5, y: y / 200)], ending: phase == .ended ? [id] : []),
            height: 200, inset: 0, current: position, time: time
        ) {
            position = $0
            commands.append($0)
        }
    }
    send(.began, id: 1, y: 165, time: 0)
    send(.ended, id: 1, y: 20, time: 0.1)
    send(.began, id: 2, y: 165 - distance, time: seconds)
    if seconds < 0.245 && distance < 22 {
        let expected = 0.5 + 0.7 * ((165 - distance) / 200 - 0.6) / 0.4
        #expect(commands.count == 1)
        #expect(abs(position - expected) < 0.000001)
    } else {
        #expect(commands.isEmpty)
        #expect(position == 0.5)
    }
}

@Test @MainActor func crossfaderRetainsEachContactTravelAndUsesTheLastSurvivor() {
    let session = CrossfaderGestureSession()
    let first = SurfacePoint(id: 1, x: 0.5, y: 0.35)
    let other = SurfacePoint(id: 2, x: 0.5, y: 0.9)
    var values: [Double] = []
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], height: Double, ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), height: height, inset: 10) {
            values.append($0)
        }
    }
    send(.began, [first], height: 100)
    send(.began, [first, other], height: 200)
    var lifted = first
    lifted.y = 0.75
    send(.ended, [lifted, other], height: 200, ending: [1])
    let moved = SurfacePoint(id: other.id, x: 0.5, y: 0.75)
    send(.moved, [moved], height: 300)
    send(.ended, [other], height: 200, ending: [2])
    let expected = [1.0, 1.0, 1 - 30.0 / 180.0]
    #expect(values.count == expected.count && zip(values, expected).allSatisfy { abs($0 - $1) < 0.000001 })

    send(.began, [other], height: 200)
    send(.cancelled, [other], height: 200, ending: [2])
    #expect(values.count == expected.count)
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
func twoFingerLoopReturnOrCancelSupersedesAColdMove(cancelled: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let beat = try #require(model.grid(.a)?.framesPerBeat)
    model.setLoop(start: 0, end: 2 * beat, deck: .a)
    await model.playback.flushSourcePreparations()
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()

    let loop = WaveformGestureSession()
    let p = SurfacePoint(id: 1, x: 0.25, y: 0.5)
    let q = SurfacePoint(id: 2, x: 0.75, y: 0.5)
    let span = 24 * track.analysis.sampleRate
    loop.handle(.init(phase: .began, points: [p, q], ending: []), model: model, deck: .a, span: span)
    loop.handle(.init(phase: .moved, points: [
        .init(id: 1, x: 0.75, y: p.y), .init(id: 2, x: 1.25, y: q.y)
    ], ending: []), model: model, deck: .a, span: span)
    #expect(model.playback.preparingSourceDecks.contains(.a))
    #expect(model.playbackSnapshot?.a.loopStart == 0)

    loop.handle(.init(phase: cancelled ? .cancelled : .ended, points: [p, q], ending: [1, 2]),
        model: model, deck: .a, span: span)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.loopEnabled == true)
    #expect(model.playbackSnapshot?.a.loopStart == 0)
    #expect(model.playbackSnapshot?.a.loopEnd == 2 * beat)
    #expect(model.playbackSnapshot?.a.phase == .playing)
    #expect(!model.playback.core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}

@Test @MainActor func temporaryFaderRestoresWhenBothContactsLiftTogether() {
    for cancellation in [false, true] {
        let session = FaderGestureSession()
        let p = SurfacePoint(id: 1, x: 0.2, y: 0.5)
        let q = SurfacePoint(id: 2, x: 0.9, y: 0.5)
        var value = 0.5
        func send(_ event: SurfaceEvent) {
            session.handle(event, value: value, range: 0...1, reset: 0.5) { value = $0 }
        }
        send(.init(phase: .began, points: [p], ending: []))
        #expect(value == 0.2)
        send(.init(phase: .began, points: [p, q], ending: []))
        #expect(value == 0.9)
        send(.init(phase: cancellation ? .cancelled : .ended, points: [p, q], ending: [1, 2]))
        #expect(value == 0.2)
        send(.init(phase: .began, points: [.init(id: 3, x: 0.5, y: 0.5)], ending: []))
        #expect(value == 0.5)
    }
}

@Test(arguments: [false, true], [false, true]) @MainActor
func systemWaveformCancellationCompletesOnlyTheInterruptedLoopContacts(streamed: Bool, endsBoth: Bool)
    async throws
{
    let (model, root, _) = try await loadPlayheadFixture(streaming: streamed, prepared: true, outputRate: 44_100)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: try #require(model.library.tracks.first?.id), deck: .a)
    await model.playbackLoads?.value
    let core = model.playback.core
    let peerControl = try SampleTransport(sampleRate: 44_100)
    let peer = try PCMAsset(interleavedStereo: (0..<4096).flatMap { _ in [Float(0.125), -0.25] }, sampleRate: 44_100)
    let b = try core.load(peer, deck: .b, grid: nil, synced: false)
    try core.play(deck: .b, generation: b)
    let referenceB = try peerControl.load(peer, deck: .b, grid: nil, synced: false)
    try peerControl.play(deck: .b, generation: referenceB)
    model.setMixer(.cueBlend, value: 0)
    model.setMixer(.cue, value: 0, deck: .a)
    model.setMixer(.cue, value: 1, deck: .b)
    try peerControl.setMixer(.cueBlend, value: 0)
    try peerControl.setMixer(.cue, value: 1, deck: .b)
    let beat = try #require(model.grid(.a)?.framesPerBeat)
    let start = 4 * beat
    model.setLoop(start: start, end: start + 2 * beat, deck: .a)
    await model.playback.flushSourcePreparations()
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    _ = core.renderBusesOffline(frames: 512)
    _ = peerControl.renderBusesOffline(frames: 512)
    model.refreshPlayback()
    try #require(model.playbackSnapshot?.a.phase == .playing)

    let waveform = WaveformGestureSession()
    let fader = CrossfaderGestureSession()
    let faderStart = SurfacePoint(id: 3, x: 0.5, y: 0.5)
    let faderMove = SurfacePoint(id: 3, x: 0.5, y: 0.8)
    func sendFader(_ phase: SurfaceEvent.Phase, _ point: SurfacePoint) {
        fader.handle(.init(phase: phase, points: [point], ending: []), height: 100, inset: 0) {
            model.setMixer(.crossfader, value: $0)
        }
    }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        waveform.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a, span: 4 * beat)
    }
    let down = [SurfacePoint(id: 1, x: 0.25, y: 0.5), SurfacePoint(id: 2, x: 0.75, y: 0.5)]
    let moved = down.map { SurfacePoint(id: $0.id, x: $0.x + 0.25, y: $0.y) }
    sendFader(.began, faderStart)
    send(.began, down)
    send(.moved, moved)
    await model.playback.flushSourcePreparations()
    try #require(core.snapshot()?.a.loopStart == start + beat)

    let ending: Set<Int> = endsBoth ? [1, 2] : [1]
    let before = try #require(core.snapshot())
    var delivered: Set<Int> = []
    WaveformTouch.systemCancellation.deliver(ownsContact: true) {
        send(.cancelled, moved, ending: [1, 2])
    } release: {
        delivered = ending
        send(.ended, moved, ending: ending)
    }
    #expect(delivered == ending)
    if !endsBoth { send(.ended, [moved[1]], ending: [2]) }
    sendFader(.moved, faderMove)
    await model.playback.flushSourcePreparations()
    let state = try #require(core.snapshot())
    #expect(state.a.loopStart == start + beat && state.a.loopEnd == start + 3 * beat)
    #expect(state.a.phase == .playing && state.b.sourceFrame == before.b.sourceFrame)
    #expect(abs(state.crossfader - 0.8) < 0.000001)
    let audio = core.renderBusesOffline(frames: 128)
    let cueControl = peerControl.renderBusesOffline(frames: 128)
    #expect(cueControl.cueLeft.contains { $0 > 0 } && cueControl.cueRight.contains { $0 < 0 })
    #expect(audio.cueLeft == cueControl.cueLeft && audio.cueRight == cueControl.cueRight)
    #expect(core.snapshot()?.b.sourceFrame == before.b.sourceFrame + 128)
    #expect(!core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}

@Test @MainActor func tempoWheelWrapCentreRecontactAndExtraContactsDoNotJump() {
    let session = TempoWheelGestureSession()
    var bpm = 120.0
    func point(_ degrees: Double, id: Int = 1) -> SurfacePoint {
        let radians = degrees * .pi / 180
        return .init(id: id, x: 0.5 + cos(radians) * 0.4, y: 0.5 + sin(radians) * 0.4)
    }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), width: 168, height: 168, bpm: bpm) {
            bpm = $0
        }
    }
    send(.began, [point(179)])
    send(.moved, [point(-179)])
    #expect(abs(bpm - 120.2) < 0.000001)
    send(.moved, [.init(id: 1, x: 0.5, y: 0.5)])
    send(.moved, [point(0)])
    #expect(abs(bpm - 120.2) < 0.000001)
    send(.began, [point(0), point(90, id: 2)])
    send(.moved, [point(0), point(-90, id: 2)])
    #expect(abs(bpm - 120.2) < 0.000001)
    send(.cancelled, [], ending: [1, 2])
    send(.began, [point(90, id: 3)])
    #expect(abs(bpm - 120.2) < 0.000001)
    send(.moved, [point(100, id: 3)])
    #expect(abs(bpm - 121.2) < 0.000001)
}

@Test(.timeLimit(.minutes(1))) @MainActor
func syncedLoopButtonPreparesAStreamedExitWhileTheLoopPlays() async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true, prepared: true, outputRate: 44100)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    let grid = try #require(model.grid(.a))
    let lower = grid.frame(atBeat: 2)
    let upper = grid.frame(atBeat: 3)
    try model.playback.dropWaveform(at: lower, snap: false, deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    model.setLoop(start: lower, end: upper, deck: .a)
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 6000)
    model.refreshPlayback()
    let before = try #require(model.playbackSnapshot)
    try #require(before.a.phase == .playing && before.a.synced && before.a.loopEnabled && !before.a.fluxEnabled)
    model.toggleLoopFromButton(deck: .a, syncedExit: true)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let waiting = try #require(model.playbackSnapshot)
    let landing = waiting.a.pendingJumpFrame
    #expect(waiting.a.loopEnabled && waiting.a.pendingJumpIsLoop)
    #expect(waiting.a.sourceFrame == before.a.sourceFrame)
    #expect(waiting.a.pendingJumpBeat == ceil(before.masterBeat))
    #expect(landing == upper || landing == lower)
    let wait = Int(ceil((waiting.a.pendingJumpBeat - waiting.masterBeat) * 44100 * 60 / waiting.masterBPM))
    let output = model.playback.core.renderOffline(frames: wait + 512)
    model.refreshPlayback()
    let after = try #require(model.playbackSnapshot?.a)
    #expect(!after.loopEnabled && !after.jumpPending && after.phase == .playing && after.synced)
    #expect(abs(after.sourceFrame - landing - 512 * after.speed) <= after.speed)
    #expect(output.left.contains { abs($0) > 0.01 } && output.left.allSatisfy(\.isFinite))
    #expect(model.playback.sourcePreparationFailures == 0)
    #expect(!model.playback.core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}

@Test(arguments: [1, 2], [(0.04, 0.00), (0.106, 16.0), (0.110, 0.0), (0.04, 17.0)])
@MainActor func waveformLoopTapQueuesOnlyOnTheFirstEligibleLift(
    lifted: Int, input: (hold: Double, travel: Double)
) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true, outputRate: 44100)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    let grid = try #require(model.grid(.a))
    let start = grid.frame(atBeat: 2)
    let end = grid.frame(atBeat: 2.5)
    model.setLoop(start: start, end: end, deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 4096)
    model.refreshPlayback()
    let before = try #require(model.playbackSnapshot)
    try #require(before.a.loopEnabled && before.a.phase == .playing && before.a.synced && !before.a.fluxEnabled)

    let gesture = WaveformGestureSession()
    let p = SurfacePoint(id: 1, x: 0.3, y: 0.3)
    let q = SurfacePoint(id: 2, x: 0.7, y: 0.3)
    let foreign = SurfacePoint(id: 3, x: 0.9, y: 0.3)
    let width = 800.0
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], at time: Double, ending: Set<Int> = []) {
        gesture.handle(.init(phase: phase, points: points, ending: ending, referenceWidth: width,
            timestamp: time), model: model, deck: .a, span: 44_100)
    }
    send(.began, [p], at: 10)
    send(.began, [p, q], at: 10.02)
    let moved = [p, q].map { SurfacePoint(id: $0.id, x: $0.x + input.travel / width, y: $0.y) }
    send(.moved, moved, at: 10.025)
    send(.ended, moved + [foreign], at: 10.03, ending: [3])
    #expect(model.playbackSnapshot?.a.jumpPending == false)
    send(.ended, moved, at: 10.02 + input.hold, ending: [lifted])
    await model.flushTransportRequests()
    let first = try #require(model.playbackSnapshot)
    let tap = input.hold <= 0.108 && input.travel <= 16
    #expect(first.a.jumpPending == tap && first.a.loopEnabled)
    #expect(first.a.sourceFrame == before.a.sourceFrame)
    if tap { #expect(first.a.pendingJumpBeat == ceil(before.masterBeat)) }
    let survivor = try #require(moved.first { $0.id != lifted })
    send(.ended, [survivor], at: 10.04 + input.hold, ending: [survivor.id])
    await model.flushTransportRequests()
    let second = try #require(model.playbackSnapshot)
    #expect(second.a.jumpPending == tap && second.a.pendingJumpBeat == first.a.pendingJumpBeat)
    await model.finishForShutdown()
}
