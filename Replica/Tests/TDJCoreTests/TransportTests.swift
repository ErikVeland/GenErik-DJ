import CTDJTransport
import Foundation
import Testing

@testable import TDJCore

private func stereoAsset(rate: Double = 48000, frames: Int = 480000, left: Float, right: Float) throws -> PCMAsset {
    var samples = [Float](repeating: 0, count: frames * 2)
    for i in 0..<frames {
        samples[2 * i] = left
        samples[2 * i + 1] = right
    }
    return try PCMAsset(interleavedStereo: samples, sampleRate: rate)
}

private func pair(rate: Double = 48000, bSource: Double = 0) throws -> (SampleTransport, UInt64, UInt64) {
    let core = try SampleTransport(sampleRate: rate)
    let a = try core.load(
        stereoAsset(left: 0.2, right: 0), deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000))
    let b = try core.load(
        stereoAsset(left: 0, right: 0.2), deck: .b, grid: BeatGrid(bpm: 128, anchorFrame: 0, sampleRate: 48000),
        sourceFrame: bSource)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    return (core, a, b)
}

private func expectStartSettlesWithoutOvershoot(_ core: SampleTransport) {
    let ramp = core.renderOffline(frames: 95).right
    #expect(ramp.first! > 0)
    #expect(ramp.allSatisfy { $0 > 0 && $0 <= 0.1 })
    #expect(zip(ramp, ramp.dropFirst()).allSatisfy { $0 <= $1 })
    #expect(ramp.last == 0.1)
}

@Test func deckPhaseMatchesThePublishedSnapshotOnExtraDecks() throws {
    let core = try SampleTransport()
    func checkPhases(_ phase: PlaybackPhase) throws {
        let snapshot = try #require(core.snapshot())
        #expect(core.deckPhase(.c) == phase)
        for deck in DeckID.allCases {
            #expect(core.deckPhase(deck) == snapshot[deck].phase)
        }
    }
    try checkPhases(.empty)

    try core.prepareExtraDecks()
    let asset = try stereoAsset(frames: 4096, left: 0.2, right: 0)
    let generation = try core.load(asset, deck: .c, grid: nil, synced: false)
    try #require(core.processControlsWhileIdle())
    try checkPhases(.ready)

    try core.play(deck: .c, generation: generation)
    _ = core.renderOffline(frames: 512)
    try checkPhases(.playing)
    try core.play(deck: .c, generation: generation)
    _ = core.renderOffline(frames: 512)
    try checkPhases(.paused)
    try core.play(deck: .c, generation: generation)
    _ = core.renderOffline(frames: 8192)
    try checkPhases(.ended)
}

@Test func halfSpeedSavedLoopLiftUsesTheWrappedReadReport() throws {
    let rate = 44_100.0
    let loop = 44_100.0..<66_150.0
    let cue = 88_200.0
    let core = try SampleTransport(sampleRate: rate)
    try core.setMasterBPM(60)
    let asset = try stereoAsset(rate: rate, frames: 220_500, left: 0.2, right: 0)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let generation = try core.reserveLoad(asset, deck: .a, grid: grid, loop: loop, fluxEnabled: true)
    try core.submitPreparedLoad(generation: generation)
    let peer = try stereoAsset(rate: rate, frames: 220_500, left: 0, right: 0.0625)
    let reference = try core.load(peer, deck: .b, grid: BeatGrid(bpm: 60, anchorFrame: 0, sampleRate: rate))
    try core.play(deck: .b, generation: reference)
    _ = core.renderOffline(frames: 87_688)
    try core.submit(.cueRecall(.a, generation, frame: cue, loopEnd: nil, quantum: 1, preview: true))
    for _ in 0..<709 {
        _ = core.renderOffline(frames: 64)
    }
    try core.submit(.promoteHotcue(.a, generation, frame: cue, quantum: 1))
    core.processControlsWhileIdle()

    let before = try #require(core.snapshot())
    try #require(before.a.sourceFrame == loop.upperBound - 0.5)
    let release = SourceControl.releasePromotedHotcue(
        .a, generation, loopStart: loop.lowerBound, loopEnd: loop.upperBound)
    let firstRead = tdj_prepared_hotcue_preroll(loop.lowerBound, rate, 0.5, false)
    let targets = release.preparationTargets(snapshot: before, deck: .a, frames: UInt64(asset.frames))
    #expect(targets.contains { $0.loopEnd == 0 && $0.position == firstRead })

    try core.submit(release)
    core.processControlsWhileIdle()
    let scheduled = try #require(core.snapshot()?.a)
    #expect(scheduled.jumpPending && scheduled.pendingLoopPosition == loop.lowerBound)
    #expect(scheduled.pendingJumpBeat == 4)
}

@Test(arguments: [64, 128, 256])
func freezePadDragMatchesArchivedStereoEnvelope(block: Int) throws {
    let rate = 44100.0
    let core = try SampleTransport(sampleRate: rate)
    let asset = try stereoAsset(rate: rate, frames: 160_000, left: 0.2, right: 0.05)
    let generation = try core.load(asset, deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate))
    core.processControlsWhileIdle()
    try core.submit(.cueRecall(.a, generation, frame: 132_300, loopEnd: nil, quantum: 0, preview: true))
    let pad = core.renderOffline(frames: 512)
    let leftLevel = try #require(pad.left.last)
    let rightLevel = try #require(pad.right.last)
    try #require(leftLevel > 0 && rightLevel > 0)

    try core.submit(.performance(.touch, .a, generation, value: SourceControl.beginPadPreviewDragValue,
                                 end: 0, enabled: false, quantum: 0))
    let drag = core.renderOffline(frames: block)
    // The archive uses constant PCM tags across the pad and scratch source windows.
    let archiveMinimum: [Int: Float] = [64: 115_167, 128: 107_406, 256: 91_793]
    let expected = try #require(archiveMinimum[block]) / 123_452
    #expect(abs(try #require(drag.left.min()) / leftLevel - expected) < 0.006)
    #expect(abs(try #require(drag.right.min()) / rightLevel - expected) < 0.006)
    _ = core.renderOffline(frames: 512 - block)

    try core.submit(.performance(.touch, .a, generation, value: SourceControl.restartPadPreviewValue,
                                 end: 0, enabled: false, quantum: 0))
    core.processControlsWhileIdle()
    let scheduled = try #require(core.snapshot())
    try #require(scheduled.a.jumpPending)
    let frames = Int(((scheduled.a.pendingJumpBeat - scheduled.masterBeat) * rate * 60 / scheduled.masterBPM).rounded())
    try #require(frames > 255)
    let lift = core.renderOffline(frames: frames + 1)
    #expect(lift.left.allSatisfy { $0 > 0 } && lift.right.allSatisfy { $0 > 0 })
    #expect(abs(lift.left[frames - 128] / leftLevel - 255.0 / 256.0) < 0.0015)
    #expect(abs(lift.right[frames - 128] / rightLevel - 255.0 / 256.0) < 0.0015)
    #expect(abs(lift.left[frames] / leftLevel - 1) < 0.001)
    #expect(abs(lift.right[frames] / rightLevel - 1) < 0.001)
}

@Test(arguments: [0.8, 1.25], [512, 3584])
func freezePadVarispeedKeepsTheArchivedSourceAndOutputClocks(speed: Double, dragFrames: Int) throws {
    let rate = 44100.0
    let core = try SampleTransport(sampleRate: rate)
    let asset = try stereoAsset(rate: rate, frames: 160_000, left: 0.2, right: 0.05)
    let generation = try core.load(
        asset, deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate), synced: false)
    core.processControlsWhileIdle()
    try core.setFreeRate(speed, deck: .a, generation: generation)
    // Align the admitted pad at the same source position as the archive replay.
    let pad = tdj_prepared_hotcue_preroll(132_300, rate, speed, false) + 255 * speed
    try core.submit(.cueRecall(.a, generation, frame: pad, loopEnd: nil, quantum: 0, preview: true))
    _ = core.renderOffline(frames: 512)
    #expect(try #require(core.snapshot()?.a.speed) == speed)
    try core.submit(.performance(.touch, .a, generation, value: SourceControl.beginPadPreviewDragValue,
                                 end: 0, enabled: false, quantum: 0))
    core.processControlsWhileIdle()
    let scratch = try #require(core.snapshot())
    #expect(scratch.a.sourceFrame == (speed == 0.8 ? 132_341 : 132_799))
    let dragging = core.renderOffline(frames: dragFrames)
    #expect(dragging.left.allSatisfy { $0 > 0 } && dragging.right.allSatisfy { $0 > 0 })

    try core.submit(.performance(.touch, .a, generation, value: SourceControl.restartPadPreviewValue,
                                 end: 0, enabled: false, quantum: 0))
    core.processControlsWhileIdle()
    let scheduled = try #require(core.snapshot())
    try #require(scheduled.a.jumpPending)
    let deadline = Int((scheduled.a.pendingJumpBeat * rate / 2).rounded())
    #expect(deadline == (dragFrames == 512 ? 1534 : 4602))
    let firstRead: Double
    if speed == 0.8 {
        firstRead = dragFrames == 512 ? 132_838 : 135_293
    } else {
        firstRead = dragFrames == 512 ? 133_872 : 137_705
    }
    #expect(scheduled.a.pendingJumpFrame == firstRead + floor(255 / speed))
    let replaced = core.renderOffline(frames: deadline - 512 - dragFrames + 1)
    #expect(replaced.left.allSatisfy { $0 > 0 } && replaced.right.allSatisfy { $0 > 0 })
    let after = try #require(core.snapshot()?.a)
    #expect(!after.jumpPending && after.touchActive)
    #expect(abs(after.sourceFrame - (firstRead + 256 * speed)) < 0.000001)
}

@Test(arguments: [0.8, 1.25], [512, 3584])
func freezePadKeyLockKeepsTheArchivedScratchAndReturnClocks(speed: Double, dragFrames: Int) throws {
    let rate = 44100.0
    let core = try SampleTransport(sampleRate: rate)
    let asset = try stereoAsset(rate: rate, frames: 160_000, left: 0.2, right: 0.05)
    let generation = try core.load(
        asset, deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate),
        synced: false, keylock: true)
    core.processControlsWhileIdle()
    try core.setFreeRate(speed, deck: .a, generation: generation)
    // Start the admitted pad on the same stretched-cache frame as the archive.
    let pad = tdj_prepared_hotcue_preroll(132_300, rate, speed, true) + 255 * Double(Float(speed))
    try core.submit(.cueRecall(.a, generation, frame: pad, loopEnd: nil, quantum: 0, preview: true))
    for _ in 0..<8 { _ = core.renderOffline(frames: 64) }

    try core.submit(.performance(.touch, .a, generation, value: SourceControl.beginPadPreviewDragValue,
                                 end: 0, enabled: false, quantum: 0))
    core.processControlsWhileIdle()
    let scratch = try #require(core.snapshot()?.a)
    #expect(scratch.sourceFrame == (speed == 0.8 ? 132_406 : 132_750))
    #expect(scratch.keylock && scratch.touchActive)
    for _ in 0..<(dragFrames / 64) {
        let audio = core.renderOffline(frames: 64)
        #expect(audio.left.allSatisfy { $0 > 0 } && audio.right.allSatisfy { $0 > 0 })
    }

    try core.submit(.performance(.touch, .a, generation, value: SourceControl.restartPadPreviewValue,
                                 end: 0, enabled: false, quantum: 0))
    core.processControlsWhileIdle()
    let scheduled = try #require(core.snapshot())
    #expect(scheduled.a.jumpPending)
    let deadline = Int((scheduled.a.pendingJumpBeat * rate / 2).rounded())
    #expect(deadline == (dragFrames == 512 ? 1534 : 4602))
    let cacheFrame: Double
    if speed == 0.8 {
        cacheFrame = dragFrames == 512 ? 166_208 : 169_275
    } else {
        cacheFrame = dragFrames == 512 ? 107_018 : 110_084
    }
    var frames = deadline + 1 - (512 + dragFrames)
    while frames > 0 {
        let count = min(64, frames)
        let audio = core.renderOffline(frames: count)
        #expect(audio.left.allSatisfy { $0 > 0 } && audio.right.allSatisfy { $0 > 0 })
        frames -= count
    }
    let continued = try #require(core.snapshot()?.a)
    #expect(!continued.jumpPending && continued.touchActive && continued.keylock)
    #expect(abs(continued.sourceFrame - (cacheFrame + 256) * Double(Float(speed))) < 0.001)
}

@Test func legacyQueuedPlayIsSilentUntilTheSelectedBeatPhase() throws {
    let selectedFrame = 1234.5
    let playPressedAt = 36_000
    // At 128 BPM and 48 kHz, one beat spans 22,500 source frames.
    // The matching phase falls between output frames 97,316 and 97,317.
    let entryBeat = 4 + selectedFrame / 22_500
    let entryFrame: UInt64 = 97_317
    let (core, a, b) = try pair(bSource: selectedFrame)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: playPressedAt)
    #expect(core.snapshot()?.masterBeat == 1.5)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    let queued = try #require(core.snapshot()?.b)
    #expect(queued.phase == .queued)
    #expect(core.deckPhase(.b) == queued.phase)
    #expect(abs(try #require(queued.targetBeat) - entryBeat) < 1e-12)
    #expect(queued.sourceFrame == selectedFrame)
    #expect(try #require(queued.leadInSourceFrame) < selectedFrame)

    let waiting = core.renderOffline(frames: Int(entryFrame) - playPressedAt)
    #expect(waiting.right.allSatisfy { $0 == 0 })
    #expect(core.snapshot()?.outputFrame == entryFrame)
    #expect(core.snapshot()?.b.phase == .queued)
    #expect(core.snapshot()?.b.sourceFrame == selectedFrame)
    let started = core.renderOffline(frames: 1)
    #expect(started.right[0] == 0)
    #expect(core.snapshot()?.b.phase == .playing)
    #expect(core.snapshot()?.b.lastStartOutputFrame == entryFrame)
    #expect(core.snapshot()?.b.sourceFrame == selectedFrame + 0.9375)
    expectStartSettlesWithoutOvershoot(core)
}

@Test func launchesDoNotDependOnAudioBlockSize() throws {
    for block in [1, 127, 256, 511, 1024, 4096] {
        let (core, a, b) = try pair()
        try core.play(deck: .a, generation: a)
        _ = core.renderOffline(frames: 36000)
        try core.play(deck: .b, generation: b)
        var rendered = 0
        while rendered < 61000 {
            let size = min(block, 61000 - rendered)
            let result = core.renderOffline(frames: size)
            for (i, sample) in result.right.enumerated() {
                let outputFrame = 36000 + rendered + i
                #expect((sample == 0) == (outputFrame <= 96000))
                if outputFrame >= 96096 { #expect(sample == 0.1) }
            }
            rendered += size
        }
        #expect(core.snapshot()?.b.lastStartOutputFrame == 96000)
    }
}

@Test func queuedPlayCancellationCannotStartADeckThatAlreadyStopped() throws {
    let (core, a, b) = try pair(bSource: 1234.5)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 36_000)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    _ = core.renderOffline(frames: 97_317 - 36_000)
    try #require(core.snapshot()?.b.phase == .queued)
    for _ in 0..<127 { try core.setMixer(.master, value: 1) }
    #expect(throws: TransportError.queueFull) { try core.setMixer(.master, value: 1) }
    for _ in 0..<2 { try core.submit(.play(.b, b, cancelQueued: true)) }
    let audio = core.renderOffline(frames: 128)
    let after = try #require(core.snapshot())
    #expect(after.a.phase == .playing && audio.left.contains { $0 != 0 })
    #expect(after.b.phase == .paused && after.b.sourceFrame == 1234.5)
    #expect(after.b.targetBeat == nil && audio.right.allSatisfy { $0 == 0 })
}

@Test(arguments: [(64, 44_100.0, false), (128, 44_100.0, false), (512, 44_100.0, false),
                  (128, 48_000.0, false), (128, 44_100.0, true)],
      [(false, false), (true, false), (false, true), (true, true)]) @MainActor
func ordinaryStopFadesTheContinuingVoiceAndKeepsTheCue(scenario: (Int, Double, Bool), settings: (Bool, Bool)) async throws {
    let (block, rate, loopActive) = scenario
    let (streamed, keylock) = settings
    let frames = 48_000
    let speed = 1.25
    let fadeLength = Int((256 * rate / 44_100).rounded())
    let loop: Range<Double>? = loopActive ? 0..<5190 : nil
    let pcm: [Float] = (0..<frames).flatMap { frame in [0, 0.075 + Float((frame * 7) % 257) / 2048] }
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: path) }
    if streamed { try pcm.withUnsafeBytes { try Data($0).write(to: path) } }

    let peer = try stereoAsset(rate: rate, frames: frames, left: 0.2, right: 0)
    func makeTransport() async throws -> (SampleTransport, UInt64) {
        let core = try SampleTransport(sampleRate: rate)
        let a = try core.load(peer, deck: .a, grid: nil)
        let source = try streamed ? PCMAsset(streamedFile: path, frames: UInt64(frames), sampleRate: rate,
                                             outputSampleRate: rate)
            : PCMAsset(interleavedStereo: pcm, sampleRate: rate)
        let b = try core.reserveLoad(source, deck: .b, grid: nil, synced: false, keylock: keylock, loop: loop)
        let target = PCMSourceTarget(position: 0, speed: speed, loopEnd: loop?.upperBound ?? 0, keylock: keylock)
        let ticket = try await source.prepareSource(target, generation: b)
        try core.submitPreparedLoad(generation: b, preparationTicket: ticket)
        try core.setFreeRate(speed, deck: .b, generation: b)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .a)
        try core.play(deck: .a, generation: a)
        try core.play(deck: .b, generation: b)
        for _ in 0..<8 { _ = core.renderOffline(frames: 512) }
        try #require(core.snapshot()?.b.phase == .playing)
        _ = core.acknowledgements()
        return (core, b)
    }

    let (actual, deck) = try await makeTransport()
    let (control, _) = try await makeTransport()
    let before = try #require(actual.snapshot())
    try actual.play(deck: .b, generation: deck)
    // Prepared overlap can differ slightly from a fresh stretch block at 48 kHz.
    let tolerance: Float = keylock && rate == 48_000 ? 0.00005 : 0.000001
    for start in stride(from: 0, to: 512, by: block) {
        let stopped = actual.renderBusesOffline(frames: block)
        let playing = control.renderBusesOffline(frames: block)
        #expect(stopped.cueLeft == playing.cueLeft && stopped.cueRight == playing.cueRight)
        let error = zip(stopped.right, playing.right).enumerated().map { i, samples in
            abs(samples.0 - samples.1 * Float(max(0, fadeLength - 1 - start - i)) / Float(fadeLength))
        }.max() ?? 0
        #expect(error < tolerance)
    }
    let after = try #require(actual.snapshot())
    #expect(after.b.phase == .paused && after.b.sourceFrame == before.b.sourceFrame)
    #expect(after.b.loopEnabled == loopActive && after.b.loopEnd == (loop?.upperBound ?? 0))
    #expect(after.a.phase == .playing && after.a.sourceFrame == before.a.sourceFrame + 512)
    #expect(!actual.streamingSummary().continuityFailed)
}

enum SavedLoopLiftWindow {
    case settled, loopOut, fasterKeyLock, slowerKeyLock, fasterKeyLockAtLoopOut, slowerKeyLockAtLoopOut
}

@Test(arguments: [64, 96, 128], [
    (false, false, SavedLoopLiftWindow.settled), (false, true, .settled),
    (true, false, .settled), (true, true, .settled),
    (false, false, .loopOut), (true, true, .loopOut),
    (false, true, .fasterKeyLock), (true, false, .fasterKeyLock),
    (false, false, .slowerKeyLock), (true, true, .slowerKeyLock),
    (false, true, .fasterKeyLockAtLoopOut), (true, false, .fasterKeyLockAtLoopOut),
    (false, false, .slowerKeyLockAtLoopOut), (true, true, .slowerKeyLockAtLoopOut),
]) @MainActor
func savedLoopPreviewLiftFadesTheContinuingVoice(
    block: Int, settings: (streamed: Bool, flux: Bool, window: SavedLoopLiftWindow)
) async throws {
    let (streamed, flux, window) = settings
    let speed: Double = switch window {
    case .fasterKeyLock, .fasterKeyLockAtLoopOut: 1.25
    case .slowerKeyLock, .slowerKeyLockAtLoopOut: 0.8
    case .settled, .loopOut: 1
    }
    let keyLock = speed != 1
    let crossesLoopOut = [.loopOut, .fasterKeyLockAtLoopOut, .slowerKeyLockAtLoopOut].contains(window)
    let rate = 44_100.0
    let frames = 100_000
    let cue = 44_200.5
    let loopEnd = cue + 22_050
    let bounds = 44_100.0..<66_150.0
    let pcm: [Float] = (0..<frames).flatMap { frame in [0, Float(frame) * 104 / Float(1 << 24)] }
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    if streamed { try pcm.withUnsafeBytes { try Data($0).write(to: file) } }
    let peer = try stereoAsset(rate: rate, frames: frames, left: 0.2, right: 0)

    func playingPeer() throws -> SampleTransport {
        let core = try SampleTransport(sampleRate: rate)
        let a = try core.load(peer, deck: .a, grid: nil, synced: false)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .a)
        try core.play(deck: .a, generation: a)
        return core
    }

    func playingPreview() async throws -> (SampleTransport, UInt64) {
        let core = try playingPeer()
        let source = try streamed ? PCMAsset(streamedFile: file, frames: UInt64(frames), sampleRate: rate,
                                             outputSampleRate: rate)
            : PCMAsset(interleavedStereo: pcm, sampleRate: rate)
        let b = try core.reserveLoad(source, deck: .b, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate),
                                     sourceFrame: bounds.lowerBound, synced: false, keylock: keyLock, fluxEnabled: flux)
        let load = try await source.prepareSource(.init(position: bounds.lowerBound, speed: 1, keylock: keyLock),
                                                  generation: b)
        try core.submitPreparedLoad(generation: b, preparationTicket: load)
        if keyLock { try core.setFreeRate(speed, deck: .b, generation: b) }
        let target = PCMSourceTarget(position: bounds.lowerBound, speed: speed, loopStart: bounds.lowerBound,
                                     loopEnd: bounds.upperBound, keylock: keyLock)
        let preview = try await source.prepareSource(target, generation: b)
        try core.submit(.cueRecall(.b, b, frame: cue, loopEnd: loopEnd, quantum: 0, preview: true),
                        preparations: preview == 0 ? [] : [.init(asset: source, deck: .b, generation: b, ticket: preview)])
        let warmBlocks = crossesLoopOut
            ? (Int((bounds.upperBound - bounds.lowerBound) / speed) - 1) / block
            : ((keyLock ? 4096 : 512) + block - 1) / block
        for _ in 0..<warmBlocks { _ = core.renderBusesOffline(frames: block) }
        let state = try #require(core.snapshot()?.b)
        try #require(state.phase == .playing && state.touchActive && !state.touchWasPlaying)
        try #require(state.loopStart == bounds.lowerBound && state.loopEnd == bounds.upperBound)
        return (core, b)
    }

    let (actual, generation) = try await playingPreview()
    let (control, _) = try await playingPreview()
    let before = try #require(actual.snapshot())
    let peerOnly = try playingPeer()
    for _ in 0..<(Int(before.outputFrame) / block) { _ = peerOnly.renderBusesOffline(frames: block) }
    #expect(before.b.keylock == keyLock && before.b.speed == speed)
    if crossesLoopOut {
        try #require(before.b.sourceFrame < bounds.upperBound && bounds.upperBound - before.b.sourceFrame < 255 * speed)
    }
    try actual.submit(.parkSlicingHotcue(.b, generation, frame: cue, loopEnd: loopEnd))
    var peakError: Float = 0
    var audibleFrames = 0
    for start in stride(from: 0, to: 384, by: block) {
        let released = actual.renderBusesOffline(frames: block)
        let held = control.renderBusesOffline(frames: block)
        let peer = peerOnly.renderBusesOffline(frames: block)
        #expect(released.cueLeft == held.cueLeft && released.cueLeft == peer.cueLeft)
        #expect(released.cueRight == held.cueRight && released.cueRight == peer.cueRight)
        for index in released.right.indices {
            let gain = Float(max(0, 255 - start - index)) / 256
            let expectedLeft = peer.left[index] + (held.left[index] - peer.left[index]) * gain
            let expectedRight = held.right[index] * gain
            peakError = max(peakError, abs(released.left[index] - expectedLeft), abs(released.right[index] - expectedRight))
            if released.right[index] != 0 { audibleFrames += 1 }
        }
    }
    #expect(audibleFrames == 255)
    // Held playback can generate another stretch block at the seam.
    let tolerance: Float = keyLock && crossesLoopOut ? 0.00001 : 0.000001
    #expect(peakError < tolerance, "Measured peak fade error: \(peakError)")
    let after = try #require(actual.snapshot())
    #expect(after.b.phase == .paused && !after.b.touchActive && after.b.sourceFrame == cue)
    #expect(after.b.loopEnabled && after.b.loopStart == bounds.lowerBound && after.b.loopEnd == bounds.upperBound)
    #expect(after.b.fluxEnabled == flux && after.a.sourceFrame == before.a.sourceFrame + 384)
    #expect(!actual.streamingSummary().continuityFailed)
}

enum GridResetAudioCase: CaseIterable {
    case resident, streamed, loopIn, streamedNearLoopIn
    case residentLate, streamedLate
    case residentPhase, streamedPhase
    case residentKeylock, streamedKeylock
    case residentScheduledKeylock, streamedScheduledKeylock
    case residentShortKeylock, streamedShortKeylock, streamedShortReadyLate
    case streamedMissedKeylock
}

@Test(arguments: [64, 128, 256], GridResetAudioCase.allCases)
@MainActor func s4GridResetMixesAlignmentBeforeTheBeat(block: Int, audioCase: GridResetAudioCase) async throws {
    let rate = block == 128 ? 48_000.0 : 44_100.0
    let scheduledKeylock = audioCase == .residentScheduledKeylock || audioCase == .streamedScheduledKeylock
    let shortKeylock = [.residentShortKeylock, .streamedShortKeylock, .streamedShortReadyLate].contains(audioCase)
    let missedWarming = audioCase == .streamedMissedKeylock
    let keylock = scheduledKeylock || shortKeylock || missedWarming ||
        audioCase == .residentKeylock || audioCase == .streamedKeylock
    let masterBPM = keylock ? 128.0 : 120
    let speed = masterBPM / 120
    let framesPerBeat = rate * 60 / masterBPM
    let sourceFramesPerBeat = rate / 2
    let phaseProbe = audioCase == .residentPhase || audioCase == .streamedPhase
    let streamed = [.streamed, .streamedNearLoopIn, .streamedLate, .streamedPhase,
                    .streamedKeylock, .streamedScheduledKeylock, .streamedMissedKeylock,
                    .streamedShortKeylock, .streamedShortReadyLate].contains(audioCase)
    let seam = audioCase == .loopIn || audioCase == .streamedNearLoopIn
    let late = (keylock && !scheduledKeylock && !missedWarming) || phaseProbe || audioCase == .residentLate ||
        audioCase == .streamedLate
    let loopStart = seam ? 65_536.0 : 4_000
    let loop = loopStart..<(loopStart + 4 * sourceFramesPerBeat)
    let destination = 65_536 + (audioCase == .streamedNearLoopIn ? Int((16 * framesPerBeat / 4096).rounded()) : 0)
    let sourceFrame = seam ? 74_000.0 : 8_000
    let phaseSlope: Float = 1 / 16_384
    let tagWidth = keylock ? 8_000 : 2_000
    let metrics = keylock ? try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true) : nil
    let core = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    var pcm = [Float](repeating: 0, count: 176_400 * 2)
    for frame in 0..<(pcm.count / 2) {
        if seam && ((Int(loopStart) - 1_024)..<Int(loopStart)).contains(frame) {
            pcm[frame * 2 + 1] = 0.25
        } else if seam && ((Int(loop.upperBound) - 1_024)..<Int(loop.upperBound)).contains(frame) {
            pcm[frame * 2 + 1] = 0.375
        } else if ((seam ? Int(loopStart) : destination - tagWidth)..<(destination + tagWidth)).contains(frame) {
            pcm[frame * 2 + 1] = phaseProbe ? 0.125 + Float(frame - destination) * phaseSlope : 0.125
        } else {
            pcm[frame * 2] = 0.125
        }
    }
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm")
    defer { if streamed { try? FileManager.default.removeItem(at: url) } }
    let asset: PCMAsset
    if streamed {
        try pcm.withUnsafeBytes { try Data($0).write(to: url) }
        asset = try PCMAsset(streamedFile: url, frames: UInt64(pcm.count / 2), sampleRate: rate, outputSampleRate: rate)
    } else {
        asset = try PCMAsset(interleavedStereo: pcm, sampleRate: rate)
    }
    let a = try core.reserveLoad(asset, deck: .a, grid: grid, sourceFrame: sourceFrame, synced: false,
                                 keylock: keylock, loop: streamed || seam ? loop : nil)
    func prepare(_ targets: [PCMSourceTarget]) async throws -> UInt64 {
        let deadline = ContinuousClock.now + .seconds(5)
        return try await asset.prepareSources(targets, generation: a) {
            if ContinuousClock.now >= deadline { throw TransportError.sourceCold }
        }
    }
    let loadTicket = streamed
        ? try await prepare([.init(position: sourceFrame, loopStart: loop.lowerBound, loopEnd: loop.upperBound,
                                   keylock: keylock)]) : 0
    try core.submitPreparedLoad(generation: a, preparationTicket: loadTicket)
    let reference = try BeatGrid(bpm: masterBPM, anchorFrame: 0, sampleRate: rate)
    let b = try core.load(stereoAsset(rate: rate, left: 0.0625, right: 0), deck: .b, grid: reference)
    try core.setMasterBPM(masterBPM)
    for (deck, generation) in [(DeckID.a, a), (.b, b)] {
        try core.setSync(false, deck: deck, generation: generation)
        try core.setKeylock(keylock && deck == .a, deck: deck, generation: generation)
        try core.play(deck: deck, generation: generation)
    }
    _ = core.renderOffline(frames: block)
    try core.setSync(true, deck: .a, generation: a)
    try core.setSync(true, deck: .b, generation: b)
    _ = core.renderOffline(frames: block)
    let clock = try #require(core.snapshot())
    try #require(clock.a.phase == .playing && clock.b.phase == .playing)
    let lead = shortKeylock ? (block == 64 ? 5 : block == 128 ? 40 : 121)
        : keylock || block == 64 ? 0 : block == 128 ? 40 : 121
    let commandBeat = ceil(clock.masterBeat) + (late ? -Double(lead) / framesPerBeat : 1 / 4096.0)
    var framesToCommand = Int(((commandBeat - clock.masterBeat) * framesPerBeat).rounded())
    var outgoingBeforeCommand: Float?
    while framesToCommand > 0 {
        let frames = min(block, framesToCommand)
        outgoingBeforeCommand = core.renderOffline(frames: frames).left.last
        framesToCommand -= frames
    }
    let before = try #require(core.snapshot())
    if keylock { try #require(before.a.keylock && abs(before.a.speed - speed) < 0.000001) }
    let warmPrimes = metrics?.summary().keylockPrimeProbe?.events ?? []
    if keylock { try #require(warmPrimes.contains { $0.deck == 0 && $0.sourceFrame < Double(destination) }) }
    let deadlineBeat = ceil((before.masterBeat * 4096).rounded() / 4096)
    let alignment = try BeatGrid(bpm: 120, anchorFrame: Double(destination) - deadlineBeat * sourceFramesPerBeat,
                                 sampleRate: rate)
    let reset = SourceControl.grid(alignment, .a, a, edit: .reset)
    let targets = reset.preparationTargets(snapshot: before, deck: .a, frames: asset.frames)
    #expect(targets.count == 2 && targets.last?.gridResetPreroll == true)
    if streamed && seam {
        var target = try #require(targets.last).native
        var request = tdj_stream_request()
        try #require(tdj_asset_plan_minimum(asset.pointer, &target, 1, a, &request) == TDJ_STREAM_READY.rawValue)
        withUnsafeBytes(of: request.ranges) { bytes in
            let ranges = bytes.bindMemory(to: tdj_stream_range.self).prefix(Int(request.count))
            let preLoopFrame = UInt64(loop.lowerBound) - 1
            let loopTailFrame = UInt64(loop.upperBound) - 1
            #expect(ranges.contains { $0.first <= preLoopFrame && preLoopFrame < $0.end })
            #expect(!ranges.contains { $0.first <= loopTailFrame && loopTailFrame < $0.end })
        }
    }
    let command: UInt64
    if streamed {
        let ticket = try await prepare(targets)
        command = try core.submit(reset, preparations: [.init(asset: asset, deck: .a, generation: a, ticket: ticket)])
    } else {
        command = try core.submit(reset)
    }
    core.processControlsWhileIdle()
    let accepted = try #require(core.snapshot())
    try #require(accepted.a.jumpPending && accepted.a.pendingJumpBeat == deadlineBeat)
    try #require(abs(accepted.a.pendingJumpFrame - Double(destination)) < 0.000001)
    let untilBeat = Int(((deadlineBeat - before.masterBeat) * framesPerBeat).rounded())
    if late { try #require(untilBeat == lead) }

    var left: [Float] = []
    var right: [Float] = []
    func render(upTo frame: Int) {
        while right.count < frame {
            let frames = min(block, frame - right.count)
            let began = metrics?.begin()
            let callback = core.renderOffline(frames: frames)
            if let metrics, let began {
                metrics.end(began: began, frames: UInt32(frames), sampleTime: Double(right.count), validTime: true)
            }
            left += callback.left
            right += callback.right
        }
    }
    let fadeDelay = audioCase == .streamedShortReadyLate ? min(16, lead / 2) : 0
    render(upTo: fadeDelay)
    if scheduledKeylock || shortKeylock {
        #expect(core.prepareScheduledGridReset(.a, commandID: command + 1) == nil)
        let warming = try #require(core.prepareScheduledGridReset(.a, commandID: command))
        try #require(await warming.value)
    }
    render(upTo: untilBeat)
    if missedWarming { #expect(core.prepareScheduledGridReset(.a, commandID: command) == nil) }
    let boundary = try #require(core.snapshot())
    #expect(boundary.a.jumpPending)
    #expect(abs(boundary.a.sourceFrame - Double(destination)) > 2000)
    let framesAfterBeat = phaseProbe ? 1025 : 512
    render(upTo: untilBeat + framesAfterBeat)
    let incomingLevel = try #require(right.last)
    let referenceLevel = try #require(left.last)
    let originalLeft = phaseProbe || keylock ? outgoingBeforeCommand : left.first
    let outgoingLevel = late && !phaseProbe && !keylock ? incomingLevel : try #require(originalLeft) - referenceLevel
    try #require(incomingLevel > 0 && outgoingLevel > 0)
    let fade = Int((255 * rate / 44_100).rounded()) + 1
    let preFadeLimit = keylock ? incomingLevel * 0.0001 : 0
    if phaseProbe {
        let mixerGain = outgoingLevel / 0.125
        var phaseOffsets = [16, 64, 128, 256, 512, 1024]
        if untilBeat > 1 { phaseOffsets.insert(-untilBeat / 2, at: 0) }
        for offset in phaseOffsets {
            let frame = untilBeat + offset
            let fadeGain = min(1, Float(frame) / Float(fade))
            let sourceSample = right[frame] / (mixerGain * fadeGain)
            let sourceOffset = (sourceSample - 0.125) / phaseSlope
            #expect(abs(sourceOffset - Float(offset)) < 0.04)
        }
    } else if late {
        let tolerance: Float = keylock ? 0.025 : 0.002
        #expect((right.prefix(fadeDelay).map(abs).max() ?? 0) <= preFadeLimit)
        var ages = [0, 1, 16, fade / 4, fade / 2, 3 * fade / 4, fade - 1, fade]
        if shortKeylock { ages += [untilBeat - fadeDelay - 1, untilBeat - fadeDelay, untilBeat - fadeDelay + 1] }
        for age in ages {
            let frame = fadeDelay + age
            let incoming = right[frame] / incomingLevel
            let outgoing = (left[frame] - referenceLevel) / outgoingLevel
            #expect(abs(incoming - Float(age) / Float(fade)) < tolerance)
            #expect(abs(outgoing - Float(max(0, fade - 1 - age)) / Float(fade)) < tolerance)
        }
    } else if missedWarming {
        #expect((right.prefix(untilBeat).map(abs).max() ?? 0) <= preFadeLimit)
    } else {
        let preFadePeak = right.prefix(untilBeat - fade + 2).map(abs).max() ?? 0
        #expect(preFadePeak <= preFadeLimit)
        let offsets = seam ? [-3 * fade / 4, -fade / 2, -fade / 4, -16] : [2 - fade, -3 * fade / 4, -fade / 2, -fade / 4, -1]
        for offset in offsets {
            let incomingGain = right[untilBeat + offset] / incomingLevel
            let outgoingGain = (left[untilBeat + offset] - referenceLevel) / outgoingLevel
            let tag: Float = seam && Double(destination + offset) < loopStart ? 2 : 1
            let tolerance: Float = keylock ? 0.025 : 0.002
            #expect(abs(incomingGain - tag * Float(fade - 1 + offset) / Float(fade)) < tolerance)
            #expect(abs(outgoingGain - Float(-offset) / Float(fade)) < tolerance)
        }
    }
    let continued = try #require(core.snapshot())
    #expect(!continued.a.jumpPending && continued.a.phase == .playing && continued.b.phase == .playing)
    #expect(continued.a.loopEnabled == (streamed || seam))
    #expect(continued.a.keylock == keylock)
    #expect(abs(continued.a.sourceFrame - Double(destination) - Double(framesAfterBeat) * speed) < 0.000001)
    #expect(abs(continued.b.sourceFrame - before.b.sourceFrame - Double(untilBeat + framesAfterBeat)) < 0.000001)
    #expect(!core.streamingSummary().continuityFailed)
    if let metrics {
        let probe = try #require(metrics.summary().keylockPrimeProbe)
        let resetPrimes = probe.events.dropFirst(warmPrimes.count)
        if scheduledKeylock || shortKeylock {
            #expect(resetPrimes.isEmpty)
        } else {
            try #require(resetPrimes.count == 1)
            let prime = try #require(resetPrimes.first)
            #expect(prime.deck == 0)
            #expect(abs(prime.sourceFrame - Double(destination)) < 0.000001)
        }
    }
}

@Test func aTempoChangeKeepsPhaseAndRetimesTheMusicalTarget() throws {
    let (core, a, b) = try pair()
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 36000)
    try core.play(deck: .b, generation: b)
    _ = core.renderOffline(frames: 24000)
    let beat = core.snapshot()?.masterBeat
    try core.setMasterBPM(128)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.masterBeat == beat)
    #expect(core.snapshot()?.b.targetBeat == 4)
    #expect(core.snapshot()?.a.speed == 128.0 / 120)
    #expect(core.renderOffline(frames: 33750).right.allSatisfy { $0 == 0 })
    #expect(core.renderOffline(frames: 1).right[0] == 0)
    #expect(core.snapshot()?.b.lastStartOutputFrame == 93750)
    expectStartSettlesWithoutOvershoot(core)
}

@Test func pickupAndDownbeatDoNotGetRelabelledAsSourceZero() throws {
    let core = try SampleTransport()
    let a = try core.load(
        stereoAsset(left: 0.2, right: 0), deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 12000, sampleRate: 48000))
    let b = try core.load(
        stereoAsset(left: 0, right: 0.2), deck: .b, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000))
    try core.play(deck: .a, generation: a)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.masterBeat == -0.5)
    try core.play(deck: .b, generation: b)
    #expect(core.renderOffline(frames: 12000).right.allSatisfy { $0 == 0 })
    _ = core.renderOffline(frames: 1)
    #expect(core.snapshot()?.b.lastStartOutputFrame == 12000)
}

@Test func unsyncedPlaybackAndPauseUseIndependentSourcePositions() throws {
    let (core, a, b) = try pair()
    try core.setSync(false, deck: .b, generation: b)
    try core.play(deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    try core.setMasterBPM(132)
    _ = core.renderOffline(frames: 48000)
    #expect(abs(try #require(core.snapshot()?.a.sourceFrame) - 52800) < 0.001)
    #expect(core.snapshot()?.b.sourceFrame == 48000)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    let position = core.snapshot()?.b.sourceFrame
    _ = core.renderOffline(frames: 1000)
    #expect(core.snapshot()?.b.phase == .paused)
    #expect(core.snapshot()?.b.sourceFrame == position)
}

@Test func queuedMutationsStayGatedWhileTheOtherDeckCanPause() throws {
    let (core, a, b) = try pair()
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 36000)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    try core.seek(frame: 10, deck: .b, generation: b)
    try core.setSync(false, deck: .b, generation: b)
    try core.play(deck: .a, generation: a)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().map(\.error) == [.unresolved, .unresolved, nil])
    #expect(core.snapshot()?.a.phase == .paused)
    #expect(core.snapshot()?.b.phase == .queued)
    #expect(core.snapshot()?.b.targetBeat == 4)
    #expect(core.snapshot()?.b.sourceFrame == 0)
    let beat = core.snapshot()?.masterBeat
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(core.snapshot()?.a.phase == .paused)
    #expect(core.snapshot()?.b.phase == .paused)
    #expect(core.snapshot()?.b.targetBeat == nil)
    #expect(core.snapshot()?.b.sourceFrame == 0)
    #expect(core.snapshot()?.masterBeat == beat)
}

@Test func queuedStartAllowsOnlyNeutralPerformanceRateRestoration() throws {
    let (core, a, b) = try pair()
    try core.perform(.rate, deck: .b, generation: b, value: 1.04)
    core.processControlsWhileIdle()
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 36000)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    let queued = try #require(core.snapshot()?.b)
    #expect(queued.phase == .queued && queued.performanceRate == 1.04)
    _ = core.acknowledgements()
    try core.perform(.rate, deck: .b, generation: b, value: 0.96)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().map(\.error) == [.unresolved])
    #expect(core.snapshot()?.b.performanceRate == 1.04)
    try core.perform(.rate, deck: .b, generation: b, value: 1)
    core.processControlsWhileIdle()
    let restored = try #require(core.snapshot()?.b)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(restored.phase == .queued && restored.targetBeat == queued.targetBeat)
    #expect(restored.synced && restored.performanceRate == 1)
    _ = core.renderOffline(frames: 60001)
    let started = try #require(core.snapshot())
    #expect(started.b.phase == .playing && started.b.performanceRate == 1 && started.b.synced)
    #expect(abs(try #require(started.syncPhaseError(.b))) < 0.001)
}

@Test func stalePlayCannotStartAReplacementTrackAndRetiredAssetsRelease() throws {
    let core = try SampleTransport()
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000)
    var asset: PCMAsset? = try stereoAsset(left: 0.2, right: 0)
    weak var weakAsset = asset
    let old = try core.load(try #require(asset), deck: .a, grid: grid)
    asset = nil
    #expect(weakAsset != nil)
    let new = try core.load(stereoAsset(left: 0, right: 0.2), deck: .a, grid: grid)
    try core.play(deck: .a, generation: old)
    core.processControlsWhileIdle()
    let acknowledgements = core.acknowledgements()
    #expect(acknowledgements.last?.error == .stale)
    #expect(weakAsset == nil)
    #expect(core.snapshot()?.a.generation == new)
    #expect(core.snapshot()?.a.phase == .ready)
}

@Test func sampleRatesAndEndOfFileStayWithinSourceBounds() throws {
    for rate in [44100.0, 48000, 96000] {
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.load(
            stereoAsset(rate: 44100, frames: 4410, left: 0.2, right: 0), deck: .a,
            grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44100))
        try core.play(deck: .a, generation: generation)
        _ = core.renderOffline(frames: Int(rate))
        #expect(core.snapshot()?.a.phase == .ended)
        #expect(core.snapshot()?.a.sourceFrame == 4410)
        #expect(core.snapshot()?.clockRunning == false)
    }
}

@Test func queueBackpressureIsReportedAndPanicClearsPendingAudio() throws {
    let (core, a, b) = try pair()
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 100)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    try core.stopAll()
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.phase == .paused)
    #expect(core.snapshot()?.b.phase == .paused)
    let stopped = core.renderOffline(frames: 100).left
    #expect(stopped.allSatisfy { $0 >= 0 && $0 <= 0.1 })
    #expect(stopped.suffix(4).allSatisfy { $0 == 0 })
    var full = false
    for _ in 0..<200 {
        do { try core.setMasterBPM(120) } catch {
            #expect(error as? TransportError == .queueFull)
            full = true
            break
        }
    }
    #expect(full)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    #expect(core.snapshot()?.masterBPM == 120)
}

@Test func strictNextBoundaryIsAnExplicitDevelopmentRule() throws {
    for (request, target) in [(95999, 96000), (96000, 192000), (96001, 192000)] {
        let (core, a, b) = try pair()
        try core.play(deck: .a, generation: a)
        _ = core.renderOffline(frames: request)
        try core.play(deck: .b, generation: b)
        _ = core.renderOffline(frames: target - request + 1)
        #expect(core.snapshot()?.b.lastStartOutputFrame == UInt64(target))
    }
}

@Test func repeatedTempoEpochsKeepAnIntegralLaunchAtItsExactSample() throws {
    let (core, a, b) = try pair()
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 24000)
    try core.play(deck: .b, generation: b)
    var remaining = 72000
    while remaining > 0 {
        try core.setMasterBPM(120)
        let count = min(127, remaining)
        _ = core.renderOffline(frames: count)
        remaining -= count
        _ = core.acknowledgements()
    }
    #expect(core.snapshot()?.masterBeat == 4)
    #expect(core.snapshot()?.b.phase == .queued)
    _ = core.renderOffline(frames: 1)
    #expect(core.snapshot()?.b.lastStartOutputFrame == 96000)
}

@Test func aFractionalBarCrossingBetweenBuffersStartsOnTheNextBufferFirstSample() throws {
    let (core, a, b) = try pair()
    try core.setMasterBPM(128)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 89852)
    try core.setMasterBPM(149)
    try core.play(deck: .b, generation: b)
    // The bar crosses after the final sample, before the next buffer.
    let waiting = core.renderOffline(frames: 128)
    #expect(waiting.right.allSatisfy { $0 == 0 })
    #expect(try #require(core.snapshot()?.masterBeat) > 4)
    #expect(core.snapshot()?.b.phase == .queued)
    #expect(core.snapshot()?.b.sourceFrame == 0)
    let started = core.renderOffline(frames: 1)
    #expect(started.right[0] == 0)
    #expect(core.snapshot()?.b.phase == .playing)
    #expect(core.snapshot()?.b.lastStartOutputFrame == 89980)
    #expect(core.snapshot()?.b.sourceFrame == 149.0 / 128)
    expectStartSettlesWithoutOvershoot(core)
}

@Test func earlyPlayPrefersBarButFallsBackToBeatWhenReferenceEnds() throws {
    // 120 BPM: beat 2 begins at output frame 24,000, beat 3 at 48,000.
    for referenceLength in [60000, 240000] {
        let core = try SampleTransport()
        let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000)
        let a = try core.load(stereoAsset(frames: referenceLength, left: 0.2, right: 0), deck: .a, grid: grid)
        let b = try core.load(stereoAsset(left: 0, right: 0.2), deck: .b, grid: grid)
        try core.play(deck: .a, generation: a)
        _ = core.renderOffline(frames: 25000)
        try core.play(deck: .b, generation: b)
        core.processControlsWhileIdle()
        let start: UInt64 = referenceLength == 60000 ? 48000 : 96000
        #expect(core.snapshot()?.b.targetBeat == Double(start) / 24000)
        let waiting = core.renderOffline(frames: Int(start) - 25000)
        #expect(waiting.right.allSatisfy { $0 == 0 })
        #expect(core.snapshot()?.b.sourceFrame == 0)
        let started = core.renderOffline(frames: 1)
        #expect(started.right[0] == 0)
        #expect(core.snapshot()?.b.lastStartOutputFrame == start)
        expectStartSettlesWithoutOvershoot(core)
    }
}

@Test func rejectedLoadRetirementReleasesOnlyItsOwnAssetGeneration() throws {
    let core = try SampleTransport()
    let original = try stereoAsset(left: 0.2, right: 0)
    let generation = try core.load(original, deck: .a, grid: nil)
    try core.play(deck: .a, generation: generation)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    var rejected: PCMAsset? = try stereoAsset(left: 0, right: 0.2)
    weak var released = rejected
    let rejectedGeneration = try core.load(try #require(rejected), deck: .a, grid: nil)
    rejected = nil
    #expect(released != nil)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().last?.error == .protectedDeck)
    #expect(core.asset(generation: rejectedGeneration) == nil && released == nil)
    #expect(core.asset(generation: generation) === original)
    #expect(core.snapshot()?.a.generation == generation && core.snapshot()?.a.phase == .playing)
    let sharedRejected = try core.load(original, deck: .a, grid: nil)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    #expect(core.asset(generation: sharedRejected) == nil)
    #expect(core.asset(generation: generation) === original)
}

@Test func streamingMemoryBudgetIsFixedWithFourAssetReplacementHeadroom() {
    #expect(PCMStreamingLimits.assetPCMBytes == 32 * 1024 * 1024)
    #expect(PCMStreamingLimits.globalPCMBytes == 128 * 1024 * 1024)
    #expect(PCMStreamingLimits.globalPCMBytes / PCMStreamingLimits.assetPCMBytes == 4)
}

@Test func syncedDeckPlaysWhenOtherDeckIsUnsynced() throws {
    let (core, a, b) = try pair()
    try core.setSync(false, deck: .a, generation: a)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 1024)
    _ = core.acknowledgements()
    try core.play(deck: .b, generation: b)
    let audio = core.renderOffline(frames: 1024)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(core.snapshot()?.b.phase == .playing)
    #expect(audio.right.contains { abs($0) > 0.01 })
}

@Test func playRestartsEndedTrackFromBeginning() throws {
    let core = try SampleTransport(sampleRate: 8000)
    let asset = try stereoAsset(rate: 8000, frames: 2000, left: 0.2, right: 0.2)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 2001)
    #expect(core.snapshot()?.a.phase == .ended)
    _ = core.acknowledgements()
    try core.play(deck: .a, generation: generation)
    let audio = core.renderOffline(frames: 200)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(core.snapshot()?.a.phase == .playing)
    #expect(core.snapshot()?.a.sourceFrame == 200)
    #expect(audio.left.contains { abs($0) > 0.01 })
}

@Test func queuedDeckStartsAfterReferenceDeckPauses() throws {
    let (core, a, b) = try pair()
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 36000)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    try core.play(deck: .a, generation: a)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.phase == .paused)
    #expect(core.snapshot()?.b.phase == .queued)
    #expect(core.snapshot()?.clockRunning == true)
    _ = core.renderOffline(frames: 60001)
    #expect(core.snapshot()?.b.phase == .playing)
    #expect(core.snapshot()?.b.lastStartOutputFrame == 96000)
}

@Test func crossfaderAssignmentRoutesAndUnlinksWithoutChangingCue() throws {
    let core = try SampleTransport(sampleRate: 48_000)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 96_000), sampleRate: 48_000)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.setMixer(.cue, value: 1, deck: .a)
    try core.setMixer(.crossfader, value: 1, deck: .a)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 1024)
    let muted = core.renderBusesOffline(frames: 256)
    #expect(abs(muted.left.last ?? 1) < 0.0001)
    #expect(abs(muted.cueLeft.last ?? 0) > 0.001)
    try core.setMixer(.crossfaderAssignment, value: Double(CrossfaderAssignment.right.rawValue), deck: .a)
    _ = core.renderOffline(frames: 1024)
    #expect(abs(core.renderOffline(frames: 256).left.last ?? 0) > 0.001)
    #expect(core.snapshot()?.a.mixer.crossfaderAssignment == .right)
    try core.setMixer(.crossfaderAssignment, value: Double(CrossfaderAssignment.through.rawValue), deck: .a)
    try core.setMixer(.crossfader, value: 0, deck: .a)
    _ = core.renderOffline(frames: 1024)
    #expect(abs(core.renderOffline(frames: 256).left.last ?? 0) > 0.001)
    #expect(core.snapshot()?.a.mixer.cue == true)
}


@Test(arguments: [false, true]) func syncOffRestoresOriginalTempoWithoutSeeking(playing: Bool) throws {
    let (core, a, b) = try pair()
    try core.setMasterBPM(120)
    if playing {
        try core.play(deck: .b, generation: b)
        _ = core.renderOffline(frames: 1_024)
    }
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    #expect(before.b.synced)
    #expect(abs(before.b.speed - 120.0 / 128.0) < 0.0001)
    _ = core.acknowledgements()
    try core.setSync(false, deck: .b, generation: b)
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(!after.b.synced)
    #expect(after.b.speed == 1)
    #expect(after.b.freeRate == 1)
    #expect(after.b.sourceBPM == 128)
    #expect(after.b.sourceFrame == before.b.sourceFrame)
    #expect(after.b.phase == before.b.phase)
    #expect(after.a.generation == a)
    #expect(after.masterBPM == before.masterBPM)
}
