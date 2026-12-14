import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@Test(arguments: [false, true]) @MainActor
func playWaitsForTheColdLoopWithoutInterruptingThePeer(cancel: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = model.playback
    let core = playback.core
    model.load(trackID: track.id, deck: .a)
    model.load(trackID: track.id, deck: .b)
    await model.playbackLoads?.value
    model.setSync(false, deck: .a)
    model.setSync(false, deck: .b)
    model.pressPlay(deck: .a, vinylStop: false)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    let before = try #require(core.snapshot())
    try #require(before.a.phase == .playing && before.b.phase == .ready)

    let loopStart = 88_200.0
    let loopEnd = 132_300.0
    let rejections = core.streamingSummary().rejectedColdCommands
    model.setLoop(start: loopStart, end: loopEnd, deck: .b)
    try #require(core.streamingSummary().rejectedColdCommands == rejections + 1)
    try #require(playback.preparingSourceDecks.contains(.b))

    model.pressPlay(deck: .b, vinylStop: false)
    #expect(model.playWhenReady.contains(.b))
    #expect(core.snapshot()?.b.phase == .ready)
    if cancel {
        model.pressPlay(deck: .b, vinylStop: false)
        #expect(!model.playWhenReady.contains(.b))
    }
    let duringPreparation = core.renderBusesOffline(frames: 512)
    #expect(duringPreparation.left.contains { $0 != 0 })
    await playback.flushSourcePreparations()
    model.refreshPlayback()

    let after = try #require(core.snapshot())
    #expect(after.a.phase == .playing)
    #expect(abs(after.a.sourceFrame - before.a.sourceFrame - 512 * track.analysis.sampleRate / core.sampleRate) < 0.001)
    #expect(after.b.loopEnabled && after.b.loopStart == loopStart && after.b.loopEnd == loopEnd)
    #expect(after.b.sourceFrame == loopStart)
    #expect(cancel ? !after.b.phase.active : after.b.phase == .playing)
    #expect(!model.playWhenReady.contains(.b))
    #expect(!core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}

@Test(arguments: [(false, false), (false, true), (true, false), (true, true)], [false, true]) @MainActor
func keyLockPressSurvivesTwoDeckMixerPressure(initial: (enabled: Bool, streamed: Bool), pressAgain: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = model.playback
    let core = playback.core
    let rate = track.analysis.sampleRate
    let masterFrames = 88_200
    let masterSamples = (0..<masterFrames).flatMap { frame in
        let sample = Float(0.2 * sin(2 * .pi * 440 * Double(frame) / rate))
        return [sample, sample]
    }
    let master: PCMAsset
    if initial.streamed {
        let file = root.appendingPathComponent("key-lock-test.pcm")
        try masterSamples.withUnsafeBytes { try Data($0).write(to: file) }
        master = try PCMAsset(streamedFile: file, frames: UInt64(masterFrames), sampleRate: rate,
                              outputSampleRate: core.sampleRate)
    } else {
        master = try PCMAsset(interleavedStereo: masterSamples, sampleRate: rate)
    }
    let peer = try PCMAsset(
        interleavedStereo: Array(repeating: [Float(0), -0.25], count: 88_200).flatMap { $0 },
        sampleRate: rate)
    try await playback.load(track: track, store: model.store, deck: .a, preparedAsset: master, synced: true,
                            recalledKeylock: initial.enabled)
    try playback.setKeylock(initial.enabled, deck: .a)
    let peerID = try core.load(peer, deck: .b, grid: nil, synced: false, keylock: false)
    try core.play(deck: .b, generation: peerID)
    playback.setBeatLockEnabled(false)
    try playback.setMasterBPM(150)
    await playback.flushSourcePreparations()
    try playback.play(.a)
    await playback.flushSourcePreparations()
    try core.setMixer(.crossfader, value: 0)
    try core.setMixer(.cueBlend, value: 0)
    try core.setMixer(.cue, value: 1, deck: .b)
    _ = core.renderBusesOffline(frames: 4096)
    let settled = core.renderBusesOffline(frames: 128)
    model.refreshPlayback()
    let before = try #require(core.snapshot())
    try #require(before.a.phase == .playing && before.a.speed == 1.25 && before.a.keylock == initial.enabled)
    try #require(settled.cueRight.allSatisfy { $0 < 0 } && settled.cueLeft.allSatisfy { $0 == 0 })

    for _ in 0..<(pressAgain ? 2 : 1) {
        for _ in 0..<127 { try core.setMixer(.high, value: 1) }
        #expect(throws: TransportError.queueFull) { try core.setMixer(.high, value: 1) }
        #expect(throws: Never.self) { try playback.toggleKeylock(deck: .a) }
        core.processControlsWhileIdle()
        #expect(core.snapshot()?.a.keylock == initial.enabled)
    }
    let enabled = pressAgain ? initial.enabled : !initial.enabled
    #expect(playback.requestedKeylock(.a) == enabled)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.controlDisplay[.a].keylock == enabled)
    for _ in 0..<4 {
        let block = core.renderBusesOffline(frames: 128)
        #expect(block.cueLeft == settled.cueLeft && block.cueRight == settled.cueRight)
        #expect(block.left.allSatisfy(\.isFinite) && block.left.contains { abs($0) > 0.02 })
    }
    let after = try #require(core.snapshot())
    #expect(after.a.keylock == enabled && after.a.synced)
    #expect(abs(after.a.sourceFrame - before.a.sourceFrame - 512 * rate / core.sampleRate * 1.25) < 0.00001)
    #expect(abs(after.b.sourceFrame - before.b.sourceFrame - 512 * rate / core.sampleRate) < 0.00001)
    #expect(!core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}

@Test(arguments: ["volume", "master"]) @MainActor
func reliableControlMixerReturnSurvivesQueuePressure(parameterName: String) throws {
    let controller = try PlaybackController(offline: true)
    defer { controller.stopAudio() }
    let core = controller.core
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.4, count: 48000 * 8), sampleRate: 48000)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    let parameter: MixerParameter = parameterName == "volume" ? .volume : .master
    try controller.setMixer(parameter, value: 0)
    _ = core.renderOffline(frames: 512)
    for _ in 0..<127 { try core.setMixer(.high, value: 1) }
    try controller.setMixer(parameter, value: 1)
    for _ in 0..<3 {
        _ = core.renderOffline(frames: 512)
        controller.maintainControlState()
    }
    let audio = core.renderOffline(frames: 512)
    let state = try #require(core.snapshot())
    #expect(state.a.phase == .playing)
    #expect((parameter == .volume ? state.a.mixer.volume : state.masterGain) == 1)
    #expect(audio.left.suffix(256).contains { abs($0) > 0.01 })
}

@Test(arguments: [false, true]) @MainActor
func reliableControlWaveformReleaseSurvivesQueuePressure(streaming: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.pressPlay(deck: .a, vinylStop: false)
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    model.performance.waveformScratchAudio = false
    model.performance.snapPlayingWaveform = false
    let session = WaveformGestureSession()
    let span = track.analysis.sampleRate * 2
    func send(_ phase: SurfaceEvent.Phase, _ x: Double) {
        session.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)],
                             ending: phase == .ended ? [1] : []), model: model, deck: .a, span: span)
    }
    send(.began, 0.5)
    send(.moved, 0.48)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    try #require(model.playbackSnapshot?.a.touchActive == true)
    let selected = try #require(model.viewport[.a])
    for _ in 0..<127 { try model.playback.core.setMixer(.high, value: 1) }
    send(.ended, 0.48)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let released = try #require(model.playbackSnapshot?.a)
    #expect(!released.touchActive && released.synced)
    #expect(released.sourceFrame == selected)
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(try #require(model.playbackSnapshot?.a.sourceFrame) > released.sourceFrame)
    await model.finishForShutdown()
}

@Test @MainActor func reliableControlRetriesIndependentMixerLanesAndEffectOff() throws {
    let controller = try PlaybackController(offline: true)
    let reference = try PlaybackController(offline: true)
    defer { controller.stopAudio(); reference.stopAudio() }
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.4, count: 48000 * 8), sampleRate: 48000)
    let effect = PerformanceEffect.gater.rawValue
    for playback in [controller, reference] {
        let generation = try playback.core.load(asset, deck: .a, grid: nil)
        try playback.core.play(deck: .a, generation: generation)
        try playback.setEffect(effect, slot: 0, x: 0, y: 1, enabled: true, deck: .a)
        _ = playback.core.renderOffline(frames: 512)
        playback.maintainControlState()
    }
    for _ in 0..<127 { try controller.core.setMixer(.high, value: 1) }
    try controller.setMixer(.filterEnabled, value: 1)
    try controller.setEffect(effect, slot: 0, x: 0, y: 0.3, enabled: true, deck: .a)
    try controller.setMixer(.volume, value: 0.8)
    try controller.setMixer(.filterEnabled, value: 0)
    try controller.setEffect(effect, slot: 0, x: 0, y: 1, enabled: false, deck: .a)
    try reference.setMixer(.volume, value: 0.8)
    try reference.setEffect(effect, slot: 0, x: 0, y: 1, enabled: false, deck: .a)
    controller.maintainControlState()
    let audio = controller.core.renderOffline(frames: 1024)
    let expected = reference.core.renderOffline(frames: 1024)
    #expect(audio.left == expected.left && audio.right == expected.right)
    #expect(controller.core.snapshot()?.a.mixer.filterEnabled == false)
    #expect(controller.core.snapshot()?.a.mixer.volume == 0.8)
}

@Test(arguments: [false, true]) @MainActor
func queuedHandoffSurvivesPressureAndCanBeCancelled(cancel: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.load(trackID: track.id, deck: .b)
    await model.playbackLoads?.value
    let controller = model.playback
    let core = controller.core
    try controller.play(.a)
    _ = core.renderOffline(frames: 30_000)
    controller.maintainControlState()
    for _ in 0..<127 { try core.setMixer(.high, value: 1) }
    try controller.play(.b)
    if cancel { try controller.play(.b) }
    await controller.flushSourcePreparations()
    let state = try #require(core.snapshot())
    #expect(state.a.phase == .playing)
    #expect(state.b.phase == (cancel ? .ready : .queued))
    #expect(state.b.synced)
    if !cancel {
        let beat = try #require(state.b.targetBeat)
        let frames = Int(ceil((beat - state.masterBeat) * 60 * state.sampleRate / state.masterBPM))
        _ = core.renderOffline(frames: frames + 512)
        #expect(core.snapshot()?.b.phase == .playing)
    }
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [64, 128]) @MainActor
func ordinaryStopReachesTheFirstCallbackWithFullMixerQueue(streamed: Bool, block: Int) async throws {
    let rate = 44100.0
    let (model, root, track) = try await loadPlayheadFixture(prepared: true, outputRate: rate)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let actual = model.playback
    let control = try PlaybackController(offline: true, sampleRate: rate)
    defer { actual.stopAudio(); control.stopAudio() }
    let count = 24_000
    let signal: [Float] = (0..<count).flatMap { frame in [0, 0.1 + Float((7 * frame) % 257) / 2048] }
    let url = root.appendingPathComponent("stop.pcm")
    if streamed { try signal.withUnsafeBytes { try Data($0).write(to: url) } }

    for playback in [actual, control] {
        let core = playback.core
        let peer = try PCMAsset(
            interleavedStereo: Array(repeating: [Float(0.2), 0], count: count).flatMap { $0 }, sampleRate: rate)
        let source = try streamed ? PCMAsset(
            streamedFile: url, frames: UInt64(count), sampleRate: rate, outputSampleRate: rate)
            : PCMAsset(interleavedStereo: signal, sampleRate: rate)
        let peerID = try core.load(peer, deck: .a, grid: nil, synced: false)
        try await playback.load(track: track, store: store, deck: .b, preparedAsset: source, synced: false)
        try core.play(deck: .a, generation: peerID)
        try playback.play(.b)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .a)
        for _ in 0..<8 { _ = core.renderBusesOffline(frames: 128) }
        playback.maintainControlState()
    }
    let core = actual.core
    let before = try #require(core.snapshot())
    try #require(before.a.phase == .playing && before.b.phase == .playing)
    for _ in 0..<127 { try core.setMixer(.high, value: 1) }
    #expect(throws: TransportError.queueFull) { try core.setMixer(.high, value: 1) }
    try actual.play(.b)
    try control.play(.b)
    var tail: [Float] = []
    for _ in 0..<(384 / block) {
        let underPressure = core.renderBusesOffline(frames: block)
        let onTime = control.core.renderBusesOffline(frames: block)
        #expect(underPressure.left == onTime.left && underPressure.cueLeft == onTime.cueLeft)
        #expect(underPressure.cueRight == onTime.cueRight)
        #expect(underPressure.right == onTime.right)
        tail.append(contentsOf: underPressure.right)
    }
    let after = try #require(core.snapshot())
    #expect(after.b.phase == .paused && after.b.sourceFrame == before.b.sourceFrame)
    #expect(after.a.phase == .playing && after.a.sourceFrame == before.a.sourceFrame + 384)
    #expect(tail.prefix(255).allSatisfy { $0 > 0 } && tail.dropFirst(255).allSatisfy { $0 == 0 })
    #expect(!core.streamingSummary().continuityFailed)
}
