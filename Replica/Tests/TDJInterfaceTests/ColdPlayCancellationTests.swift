import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

@MainActor private struct ColdPlayRig {
    let actual: PlaybackController
    let reference: PlaybackController
    let root: URL
}

@MainActor private func coldPlayRig(keylock: Bool, referenceLoop: Bool = true) async throws -> ColdPlayRig {
    var project = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { project.deleteLastPathComponent() }
    let source = project.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var complete = false
    defer { if !complete { try? FileManager.default.removeItem(at: root) } }
    let store = try WorkspaceStore(root: root)
    try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent("source.wav"))
    let analysis = AudioAnalysis(
        implementation: "cold-play-test", configurationID: "cold-play-test",
        contentSHA256: try AudioAnalyzer.sha256(url: source), sampleRate: 44100, frameCount: 705600, channelCount: 2,
        waveformFramesPerBin: 441, waveform: [], bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil,
        keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Cold Play", mediaFilename: "source.wav", analysis: analysis)
    let actual = try PlaybackController(offline: true, streamingPlayback: true)
    let reference = try PlaybackController(offline: true)
    let rig = ColdPlayRig(actual: actual, reference: reference, root: root)
    for controller in [actual, reference] {
        try await controller.load(track: track, store: store, deck: .a)
        try await controller.load(track: track, store: store, deck: .b)
        try controller.setKeylock(keylock, deck: .a)
        try controller.setKeylock(keylock, deck: .b)
        try controller.setSync(false, deck: .b)
        if referenceLoop { try controller.perform(.loop, deck: .a, value: 0, end: 44100) }
        try controller.perform(.jump, deck: .b, value: Double(analysis.frameCount - 128))
        await controller.flushSourcePreparations()
        try controller.play(.b)
        await controller.flushSourcePreparations()
    }
    compareColdPlayAudio(rig, frames: 1024)
    for controller in [actual, reference] { try #require(controller.core.snapshot()?.b.phase == .ended) }
    let generation = try #require(actual.generations[.b])
    let asset = try #require(actual.core.asset(generation: generation))
    let ticket = try await asset.prepareSources(
        [.init(position: Double(analysis.frameCount - 128))], generation: generation,
        whileWaiting: { _ = actual.core.processControlsWhileIdle() })
    asset.releaseSourcePreparation(ticket)
    for controller in [actual, reference] {
        try controller.setSync(true, deck: .b)
        try controller.play(.a)
        await controller.flushSourcePreparations()
    }
    compareColdPlayAudio(rig, frames: 512)
    try #require(actual.core.snapshot()?.a.phase == .playing)
    try #require(actual.core.snapshot()?.b.phase == .ended)
    complete = true
    return rig
}

@MainActor private func compareColdPlayAudio(_ rig: ColdPlayRig, frames: Int) {
    let actual = rig.actual.core.renderBusesOffline(frames: frames)
    let reference = rig.reference.core.renderBusesOffline(frames: frames)
    #expect(actual.left == reference.left)
    #expect(actual.right == reference.right)
    #expect(actual.cueLeft == reference.cueLeft && actual.cueRight == reference.cueRight)
    let state = rig.actual.core.snapshot()
    let expected = rig.reference.core.snapshot()
    #expect(state?.a == expected?.a)
    #expect(state?.outputFrame == expected?.outputFrame)
    #expect(state?.masterBeat == expected?.masterBeat)
    #expect(state?.masterBPM == expected?.masterBPM)
}

@MainActor private func cancelColdPlay(afterRetry: Bool, keylock: Bool) async throws {
    let rig = try await coldPlayRig(keylock: keylock)
    defer {
        rig.actual.stopAudio()
        rig.reference.stopAudio()
        try? FileManager.default.removeItem(at: rig.root)
    }
    // Compare like-for-like meters after zero-frame control processing.
    _ = rig.actual.core.processControlsWhileIdle()
    _ = rig.reference.core.processControlsWhileIdle()
    let before = try #require(rig.actual.core.snapshot())
    #expect(before.a == rig.reference.core.snapshot()?.a)
    let coldBefore = rig.actual.core.streamingSummary().rejectedColdCommands
    let requestsBefore = rig.actual.sourcePreparationRequests
    try rig.actual.play(.b)
    _ = rig.actual.snapshotAndMessages()
    try #require(rig.actual.core.streamingSummary().rejectedColdCommands == coldBefore + 1)
    try #require(rig.actual.sourcePreparationRequests == requestsBefore + 1)
    try #require(rig.actual.preparingSourceDecks.contains(.b))
    try #require(rig.actual.core.snapshot()?.b.phase == .ended)
    if afterRetry {
        await rig.actual.flushSourcePreparations()
        let queued = try #require(rig.actual.core.snapshot())
        try #require(queued.b.phase == .queued && queued.b.targetBeat != nil)
        #expect(queued.outputFrame == before.outputFrame && queued.masterBeat == before.masterBeat)
    }
    try rig.actual.play(.b)
    #expect(!rig.actual.preparingSourceDecks.contains(.b))
    await rig.actual.flushSourcePreparations()
    let cancelled = try #require(rig.actual.core.snapshot())
    #expect(cancelled.b.phase != .playing && cancelled.b.phase != .queued)
    #expect(cancelled.b.targetBeat == nil)
    #expect(cancelled.a == before.a)
    #expect(cancelled.outputFrame == before.outputFrame)
    #expect(cancelled.masterBeat == before.masterBeat)
    // Cross two bar boundaries while late tasks can run between render batches.
    for _ in 0..<400 {
        await Task.yield()
        compareColdPlayAudio(rig, frames: 512)
        _ = rig.actual.snapshotAndMessages()
        #expect(rig.actual.core.snapshot()?.b.phase != .playing)
        #expect(rig.actual.core.snapshot()?.b.phase != .queued)
    }
    #expect(try #require(rig.actual.core.snapshot()).masterBeat > before.masterBeat + 8)
    #expect(rig.actual.core.snapshot()?.b.lastStartOutputFrame == cancelled.b.lastStartOutputFrame)
    #expect(rig.actual.sourcePreparationFailures == 0 && rig.actual.rejectedCommandCount == 0)
    #expect(!rig.actual.core.streamingSummary().continuityFailed)
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
func secondPlayCancelsColdRestartBeforePreparationTaskRuns(_ keylock: Bool) async throws {
    try await cancelColdPlay(afterRetry: false, keylock: keylock)
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
func secondPlayCancelsColdRestartAfterRetryQueuesBeforeBarStart(_ keylock: Bool) async throws {
    try await cancelColdPlay(afterRetry: true, keylock: keylock)
}

@Test(.timeLimit(.minutes(1)), arguments: [(false, false), (false, true), (true, false), (true, true)],
      [(1.5, 3.75), (1.5, 5.25), (0.5, 1.75)])
@MainActor func coldSyncedPlayKeepsItsEntryAcrossTheDeadline(
    settings: (referenceLoop: Bool, keylock: Bool), timing: (pressBeat: Double, releaseBeat: Double)
) async throws {
    let rig = try await coldPlayRig(keylock: settings.keylock, referenceLoop: settings.referenceLoop)
    defer {
        rig.actual.stopAudio()
        rig.reference.stopAudio()
        try? FileManager.default.removeItem(at: rig.root)
    }
    for controller in [rig.actual, rig.reference] {
        controller.setBeatLockEnabled(true)
        try controller.setMixer(.cueBlend, value: 0)
        try controller.setMixer(.cue, value: 1, deck: .a)
    }
    func render(_ frames: Int) {
        for offset in stride(from: 0, to: frames, by: 512) {
            compareColdPlayAudio(rig, frames: min(512, frames - offset))
        }
    }
    let clock = try #require(rig.actual.core.snapshot())
    let outputFramesPerBeat = 60 * clock.sampleRate / clock.masterBPM
    render(Int(((timing.pressBeat - clock.masterBeat) * outputFramesPerBeat).rounded()))
    let press = try #require(rig.actual.core.snapshot())
    try #require(abs(press.masterBeat - timing.pressBeat) < 1 / outputFramesPerBeat)
    try #require(press.a.loopEnabled == settings.referenceLoop && press.a.synced && press.b.phase == .ended)
    try rig.reference.play(.b)
    let warmPlan = try #require(rig.reference.core.snapshot()?.b)
    let deadline = warmPlan.targetBeat ?? press.masterBeat
    #expect(warmPlan.phase == (timing.pressBeat < 1 ? .playing : .queued))
    try rig.reference.play(.b)
    let coldBefore = rig.actual.core.streamingSummary().rejectedColdCommands
    try rig.actual.play(.b)
    _ = rig.actual.snapshotAndMessages()
    try #require(rig.actual.core.streamingSummary().rejectedColdCommands == coldBefore + 1)
    render(Int(((timing.releaseBeat - press.masterBeat) * outputFramesPerBeat).rounded()))
    let ready = try #require(rig.actual.core.snapshot())
    try #require(ready.b.phase == .ended)
    let expected = warmPlan.sourceFrame + max(0, ready.masterBeat - deadline) * 22_050
    await rig.actual.flushSourcePreparations()
    let started = try #require(rig.actual.core.snapshot())
    #expect(abs(started.b.sourceFrame - expected) < 1e-7)
    if ready.masterBeat < deadline {
        #expect(started.b.phase == .queued && started.b.targetBeat == deadline)
        let untilStart = Int(ceil((deadline - started.masterBeat) * outputFramesPerBeat - 1e-9))
        render(untilStart)
        _ = rig.actual.core.renderBusesOffline(frames: 1)
        #expect(rig.actual.core.snapshot()?.b.lastStartOutputFrame == started.outputFrame + UInt64(untilStart))
    } else {
        #expect(started.b.phase == .playing)
        #expect(started.b.targetBeat == nil && started.b.lastStartOutputFrame == started.outputFrame)
        if warmPlan.phase == .queued {
            try rig.reference.play(.b)
            let replanned = try #require(rig.reference.core.snapshot()?.b)
            #expect(replanned.phase == .queued && replanned.targetBeat.map { $0 > deadline } == true)
        }
    }
    #expect(rig.actual.sourcePreparationFailures == 0 && rig.actual.rejectedCommandCount == 0)
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true], [0, 1]) @MainActor
func queuedPlayCancelsAtTheBeatWhenTheCommandQueueIsFull(streamed: Bool, framesBeforeBeat: Int) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streamed, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    for deck in DeckID.primary {
        model.load(trackID: track.id, deck: deck)
        await model.playbackLoads?.value
    }
    let playback = model.playback
    let core = playback.core
    model.beatLockEnabled = true
    try playback.setMixer(.cueBlend, value: 0)
    try playback.setMixer(.cue, value: 0, deck: .a)
    try playback.setMixer(.cue, value: 1, deck: .b)
    model.pressPlay(deck: .a, vinylStop: false)
    await playback.flushSourcePreparations()
    for _ in 0..<66 { _ = core.renderOffline(frames: 500) }
    let cue = 42_350.25
    model.jump(cue, deck: .b, quantized: false)
    await playback.flushSourcePreparations()
    model.pressPlay(deck: .b, vinylStop: false)
    await playback.flushSourcePreparations()
    let queued = try #require(core.snapshot())
    let target = try #require(queued.b.targetBeat)
    let untilBeat = Int(ceil((target - queued.masterBeat) * 60 * queued.sampleRate / queued.masterBPM - 1e-6))
    var remaining = untilBeat - framesBeforeBeat
    try #require(remaining >= 0)
    while remaining > 0 {
        let block = min(remaining, 512)
        _ = core.renderOffline(frames: block)
        remaining -= block
    }
    let before = try #require(core.snapshot())
    try #require(before.a.phase == .playing && before.b.phase == .queued)
    try #require(before.b.sourceFrame != cue)
    var queuedControls = 0
    for _ in 0..<512 {
        do {
            try core.setMixer(.master, value: before.masterGain)
            queuedControls += 1
        } catch TransportError.queueFull { break }
    }
    try #require(queuedControls == 127)
    try playback.play(.b)
    let rendered = core.renderBusesOffline(frames: 128)
    let after = try #require(core.snapshot())
    #expect(rendered.cueLeft.allSatisfy { $0 == 0 } && rendered.cueRight.allSatisfy { $0 == 0 })
    #expect(after.b.phase == .paused && after.b.sourceFrame == cue && after.b.targetBeat == nil)
    #expect(after.b.lastStartOutputFrame == before.b.lastStartOutputFrame)
    #expect(after.a.phase == .playing && after.a.sourceFrame > before.a.sourceFrame)
    await model.finishForShutdown()
}
