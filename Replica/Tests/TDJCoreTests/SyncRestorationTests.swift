import Foundation
import Testing

@testable import TDJCore

private enum LoopedReferenceStart: CaseIterable {
    case immediate, queued, cancelled
}

@Test(arguments: [(DeckID.a, false), (.a, true), (.b, false), (.b, true)], LoopedReferenceStart.allCases)
private func syncedPlayUsesTheSharedClockDuringALoop(layout: (DeckID, Bool), start: LoopedReferenceStart) throws {
    let (reference, flux) = layout
    let queue = start != .immediate
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 128_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let leader = try core.reserveLoad(asset, deck: reference, grid: grid, sourceFrame: 10_000,
                                      synced: true, loop: 8_000..<12_000, fluxEnabled: flux)
    try core.submitPreparedLoad(generation: leader)
    try core.play(deck: reference, generation: leader)
    let follower = reference.opposite
    let parked = queue ? 3_800.0 : 1_000.0
    let generation = try core.load(asset, deck: follower, grid: grid, sourceFrame: parked, synced: true)
    _ = core.renderOffline(frames: 8_000)
    let before = try #require(core.snapshot())
    try #require(before.masterBeat == 4.5 && before[reference].sourceFrame == 10_000)
    let play = SourceControl.play(follower, generation)
    let prepared = play.preparationTargets(snapshot: before, deck: follower, frames: asset.frames)
    let expectedSource = queue ? 4_000.0 : 2_000.0
    #expect(prepared.contains { $0.position == expectedSource })
    try core.submit(play)
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(after[follower].sourceFrame == expectedSource)
    #expect(after[follower].phase == (queue ? .queued : .playing))
    #expect(after[follower].targetBeat == (queue ? 5 : nil))
    #expect(after[reference].sourceFrame == before[reference].sourceFrame)
    #expect(after[reference].continuingFrame == before[reference].continuingFrame)
    if queue {
        _ = core.renderOffline(frames: 2_000)
        try #require(core.snapshot()?[follower].phase == .queued)
    }
    if start == .cancelled {
        try core.submit(.play(follower, generation, cancelQueued: true))
        _ = core.renderOffline(frames: 128)
        let cancelled = try #require(core.snapshot())
        #expect(cancelled[follower].phase == .paused)
        #expect(cancelled[follower].sourceFrame == parked && cancelled[follower].targetBeat == nil)
    } else if start == .queued {
        _ = core.renderOffline(frames: 1)
        let started = try #require(core.snapshot())
        #expect(started[follower].phase == .playing)
        #expect(started[follower].lastStartOutputFrame == before.outputFrame + 2_000)
        #expect(started[follower].sourceFrame == expectedSource + 1)
    }
}

@Test(arguments: [(DeckID.a, false), (.a, true), (.b, false), (.b, true)], [64, 128])
func syncedPlayFromALoopKeepsTheReferenceAudibleThroughLateCancellation(
    layout: (DeckID, Bool), block: Int
) throws {
    let (reference, flux) = layout
    let rate = 44_100.0
    let beatFrames = 22_050
    let wait = beatFrames / 2
    let parked = Double(beatFrames) * 0.95
    let follower = reference.opposite
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let referencePCM = Array(repeating: [0.125, 0] as [Float], count: 120_000).flatMap { $0 }
    let incomingPCM = Array(repeating: [0, 0.125] as [Float], count: 120_000).flatMap { $0 }
    let referenceAsset = try PCMAsset(interleavedStereo: referencePCM, sampleRate: rate)
    let incomingAsset = try PCMAsset(interleavedStereo: incomingPCM, sampleRate: rate)

    for cancel in [true, false] {
        let core = try SampleTransport(sampleRate: rate)
        core.setBeatLockEnabled(true)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: reference)
        let leader = try core.reserveLoad(
            referenceAsset, deck: reference, grid: grid, sourceFrame: 2.5 * Double(beatFrames),
            synced: true, loop: Double(2 * beatFrames)..<Double(3 * beatFrames), fluxEnabled: flux)
        try core.submitPreparedLoad(generation: leader)
        let incoming = try core.load(incomingAsset, deck: follower, grid: grid, sourceFrame: parked, synced: true)
        try core.play(deck: reference, generation: leader)
        _ = core.renderBusesOffline(frames: 2 * beatFrames)
        let before = try #require(core.snapshot())
        try #require(before.masterBeat == 4.5)
        try core.play(deck: follower, generation: incoming)
        core.processControlsWhileIdle()
        try #require(core.snapshot()?[follower].targetBeat == 5)
        for offset in stride(from: 0, to: wait, by: block) {
            let segment = core.renderBusesOffline(frames: min(block, wait - offset))
            #expect(segment.left.allSatisfy { $0 > 0 } && segment.right.allSatisfy { $0 == 0 })
            #expect(segment.cueLeft.allSatisfy { $0 > 0 } && segment.cueRight.allSatisfy { $0 == 0 })
        }
        if cancel { try core.play(deck: follower, generation: incoming) }
        let output = core.renderBusesOffline(frames: 256)
        let after = try #require(core.snapshot())
        #expect(output.left.allSatisfy { $0 > 0 })
        #expect(output.cueLeft.allSatisfy { $0 > 0 } && output.cueRight.allSatisfy { $0 == 0 })
        if cancel {
            #expect(after[follower].phase == .paused && after[follower].sourceFrame == parked)
            #expect(output.right.allSatisfy { $0 == 0 })
        } else {
            #expect(after[follower].lastStartOutputFrame == before.outputFrame + UInt64(wait))
            #expect(output.right.firstIndex { $0 > 0 } == 1)
        }
    }
}

@Test(arguments: [true, false])
func syncedGridEditAppliesDownbeatAtTheRenderBoundary(paired: Bool) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 128_000), sampleRate: 8000)
    let original = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000, downbeatOffset: paired ? 0 : 3)
    let first = try core.load(asset, deck: .a, grid: original, sourceFrame: 20_000, synced: true)
    try core.submit(.play(.a, first))
    core.processControlsWhileIdle()
    if paired {
        let second = try core.load(asset, deck: .b, grid: original, sourceFrame: 36_000, synced: true)
        try core.submit(.play(.b, second))
    }
    _ = core.renderOffline(frames: 400)
    let before = try #require(core.snapshot())
    #expect(before.a.phase == .playing)
    if paired { #expect(before.b.phase == .playing) }
    var changed = original
    try changed.selectDownbeat(paired ? 1 : 0)
    let edit = SourceControl.grid(changed, .a, first, edit: .phase)
    let planned = try #require(edit.preparationTargets(snapshot: before, deck: .a, frames: 64_000).first)
    let expectedPosition: Double = paired ? 24_400 : 20_400
    #expect(abs(planned.position - expectedPosition) < 0.000001)
    try core.submit(edit)
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(abs(after.a.sourceFrame - planned.position) < 0.000001)
    #expect(after.a.grid == changed && after.a.synced && after.a.phase == .playing)
    #expect(after.a.lastStartOutputFrame == before.a.lastStartOutputFrame)
    #expect(abs(after.masterBeat - (before.masterBeat + (paired ? 0 : 3))) < 0.000001)
    #expect(after.outputFrame == before.outputFrame)
    #expect(after.b.sourceFrame == before.b.sourceFrame && after.b.speed == before.b.speed)
    #expect(after.b.phase == before.b.phase && after.b.synced == before.b.synced)
    #expect(after.b.grid == before.b.grid && after.b.lastStartOutputFrame == before.b.lastStartOutputFrame)
    _ = core.renderOffline(frames: 128)
    #expect(abs((try #require(core.snapshot()).a.sourceFrame) - (expectedPosition + 128)) < 0.000001)
}

@Test(arguments: [BeatGridEdit.phase, .tempoFit])
func soloSyncedGridEditDistinguishesPhaseFromTempoFit(kind: BeatGridEdit) throws {
    let core = try SampleTransport(sampleRate: 8000)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 128_000), sampleRate: 8000)
    let original = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let deck = try core.load(asset, deck: .a, grid: original, sourceFrame: 20_000, synced: true)
    try core.submit(.play(.a, deck))
    _ = core.renderOffline(frames: 400)
    let before = try #require(core.snapshot())
    let changed = try BeatGrid(bpm: 120, anchorFrame: 12_000, sampleRate: 8000)
    let edit = SourceControl.grid(changed, .a, deck, edit: kind)
    let target = try #require(edit.preparationTargets(snapshot: before, deck: .a, frames: 64_000).first)
    #expect(abs(target.position - (kind == .phase ? 20_400 : 16_400)) < 0.000001)
    try core.submit(edit)
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(abs(after.a.sourceFrame - target.position) < 0.000001)
    #expect(abs(after.masterBeat - (before.masterBeat + (kind == .phase ? 1 : 0))) < 0.000001)
}

private enum TapGridCompanion: CaseIterable {
    case parked, independent, synced
}

@Test(arguments: [(DeckID.a, false), (.a, true), (.b, false), (.b, true)], TapGridCompanion.allCases)
private func tappedGridKeepsSoloAudioOrUsesThePairedTempoPath(
    layout: (DeckID, Bool), companion: TapGridCompanion
) throws {
    let (deck, loop) = layout
    let core = try SampleTransport(sampleRate: 8_000)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 128_000), sampleRate: 8_000)
    let original = try BeatGrid(bpm: 96, anchorFrame: 0, sampleRate: 8_000)
    let reference = try BeatGrid(bpm: 128, anchorFrame: 500, sampleRate: 8_000)
    let changed = try BeatGrid(bpm: 120, anchorFrame: 250, sampleRate: 8_000)
    try core.setMasterBPM(128)
    let edited = try core.reserveLoad(
        asset, deck: deck, grid: original, sourceFrame: 20_000, keylock: true,
        loop: loop ? 16_000..<36_000 : nil, fluxEnabled: loop)
    try core.submitPreparedLoad(generation: edited)
    let other = try core.load(
        asset, deck: deck.opposite, grid: reference, sourceFrame: 16_500, synced: companion != .independent)
    core.setBeatLockEnabled(false)
    try core.play(deck: deck, generation: edited)
    if companion != .parked { try core.play(deck: deck.opposite, generation: other) }
    _ = core.renderOffline(frames: 512)
    let before = try #require(core.snapshot())
    try #require(before[deck].phase == .playing)
    #expect(before[deck.opposite].phase == (companion == .parked ? .ready : .playing))
    let edit = SourceControl.grid(changed, deck, edited, edit: .beatFixTempo)
    let target = try #require(edit.preparationTargets(snapshot: before, deck: deck, frames: asset.frames).first)
    try core.submit(edit)
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    let current = after[deck]
    #expect(current.grid == changed && current.keylock && current.loopEnabled == loop && current.fluxEnabled == loop)
    #expect(abs(after.masterBeat - before.masterBeat) < 1e-9)
    #expect(current.loopStart == before[deck].loopStart && current.loopEnd == before[deck].loopEnd)
    #expect(abs(current.sourceFrame - target.position) < 1e-8)
    #expect(abs(current.speed - target.speed) < 1e-8)
    let priorOther = before[deck.opposite]
    let nextOther = after[deck.opposite]
    #expect(nextOther.grid == priorOther.grid && nextOther.sourceFrame == priorOther.sourceFrame)
    if companion == .synced {
        #expect(after.masterBPM == 128 && current.speed == 128.0 / 120)
        #expect(nextOther.speed == priorOther.speed)
        #expect(current.sourceFrame != before[deck].sourceFrame)
    } else {
        #expect(after.masterBPM == 160 && current.speed == before[deck].speed)
        #expect(current.sourceFrame == before[deck].sourceFrame && current.continuingFrame == before[deck].continuingFrame)
        #expect(nextOther.speed == (companion == .parked ? 160.0 / 128 : priorOther.speed))
    }
    _ = core.renderOffline(frames: 128)
    let rendered = try #require(core.snapshot())
    #expect(abs(rendered[deck].sourceFrame - (current.sourceFrame + 128 * current.speed)) < 1e-7)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test @MainActor func tappedGridPreservesThePreparedStreamAndKeyLock() async throws {
    let rate = 44_100.0
    let core = try SampleTransport(sampleRate: rate)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm")
    defer { try? FileManager.default.removeItem(at: url) }
    let pcm = [Float](repeating: 0.1, count: 2 * 220_500)
    try pcm.withUnsafeBytes { try Data($0).write(to: url) }
    let asset = try PCMAsset(streamedFile: url, frames: UInt64(pcm.count / 2), sampleRate: rate, outputSampleRate: rate)
    let original = try BeatGrid(bpm: 96, anchorFrame: 0, sampleRate: rate)
    let changed = try BeatGrid(bpm: 120, anchorFrame: 400, sampleRate: rate)
    let source = 65_536.0
    let loop = 60_000.0..<148_200
    try core.setMasterBPM(128)
    let generation = try core.reserveLoad(asset, deck: .a, grid: original, sourceFrame: source, keylock: true,
                                          loop: loop, fluxEnabled: true)
    func prepare(_ targets: [PCMSourceTarget]) async throws -> UInt64 {
        let deadline = ContinuousClock.now + .seconds(5)
        return try await asset.prepareSources(targets, generation: generation) {
            if ContinuousClock.now >= deadline { throw TransportError.sourceCold }
        }
    }
    let loadTicket = try await prepare([.init(position: source, speed: 128.0 / 96, loopStart: loop.lowerBound,
                                               loopEnd: loop.upperBound, continuingPosition: source,
                                               keylock: true, reserveContinuing: true)])
    try core.submitPreparedLoad(generation: generation, preparationTicket: loadTicket)
    try core.play(deck: .a, generation: generation)
    for _ in 0..<16 { _ = core.renderOffline(frames: 128) }
    let before = try #require(core.snapshot())
    try #require(before.a.phase == .playing && before.a.keylock && before.a.loopEnabled)
    let command = SourceControl.grid(changed, .a, generation, edit: .beatFixTempo)
    let targets = command.preparationTargets(snapshot: before, deck: .a, frames: asset.frames)
    let ticket = try await prepare(targets)
    let id = try core.submit(command, preparations: [.init(asset: asset, deck: .a, generation: generation, ticket: ticket)])
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(core.acknowledgements().contains { $0.commandID == id && $0.error == nil })
    #expect(after.masterBPM == 160 && after.a.grid == changed && after.a.keylock)
    #expect(after.a.sourceFrame == before.a.sourceFrame && after.a.speed == before.a.speed)
    #expect(after.a.continuingFrame == before.a.continuingFrame)
    for _ in 0..<16 { _ = core.renderOffline(frames: 128) }
    #expect(!core.streamingSummary().continuityFailed)
}

@Test func tappedGridKeepsTheSharedClockAndAnAlreadyQueuedLaunch() throws {
    let core = try SampleTransport(sampleRate: 8_000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 128_000), sampleRate: 8_000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8_000)
    let a = try core.load(asset, deck: .a, grid: grid)
    let b = try core.load(asset, deck: .b, grid: grid)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 4_000)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    try #require(before.b.phase == .queued)
    let changed = try BeatGrid(bpm: 150, anchorFrame: 0, sampleRate: 8_000)
    try core.submit(.grid(changed, .a, a, edit: .beatFixTempo))
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(after.masterBPM == before.masterBPM && after.masterBeat == before.masterBeat)
    #expect(after.a.grid == changed)
    #expect(after.b.phase == .queued && after.b.targetBeat == before.b.targetBeat && after.b.sourceFrame == before.b.sourceFrame)
    _ = core.renderOffline(frames: 12_001)
    #expect(core.snapshot()?.b.lastStartOutputFrame == 16_000)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

private enum MasterGridChange: CaseIterable {
    case phase, downbeat, tempo
}

@Test(arguments: MasterGridChange.allCases, [false, true])
private func masterGridEditLeavesTheOtherPlayingTrackOnItsClock(change: MasterGridChange, keylock: Bool) throws {
    let (core, a, b) = try syncRestorationRig()
    let (reference, _, referenceB) = try syncRestorationRig()
    for (transport, generation) in [(core, b), (reference, referenceB)] {
        try transport.setKeylock(keylock, deck: .b, generation: generation)
        try transport.perform(.jump, deck: .b, generation: generation, value: 20_000)
        try transport.perform(.flux, deck: .b, generation: generation)
        try transport.perform(.loop, deck: .b, generation: generation, value: 20_000, end: 23_750)
        _ = transport.renderOffline(frames: 768)
        #expect(transport.acknowledgements().allSatisfy { $0.error == nil })
    }
    let before = try #require(core.snapshot())
    #expect(before.a.phase == .playing && before.a.synced)
    #expect(before.b.phase == .playing && before.b.synced && before.b.keylock == keylock)
    #expect(before.b.loopEnabled && before.b.fluxEnabled)
    #expect(before.masterBPM == 120 && before.b.speed == 120.0 / 128)

    var grid = try #require(before.a.grid)
    let edit: BeatGridEdit
    switch change {
    case .phase:
        grid = try BeatGrid(bpm: grid.bpm, anchorFrame: 1_800, sampleRate: grid.sampleRate)
        edit = .phase
    case .downbeat:
        try grid.selectDownbeat(1)
        edit = .phase
    case .tempo:
        try grid.setBPM(140)
        edit = .tempoFit
    }
    try core.submit(.grid(grid, .a, a, edit: edit))
    core.processControlsWhileIdle()
    reference.processControlsWhileIdle()

    let after = try #require(core.snapshot())
    #expect(core.acknowledgements().last?.error == nil)
    #expect(after.a.grid == grid && after.a.sourceFrame != before.a.sourceFrame)
    #expect(after.b == (try #require(reference.snapshot())).b)
    #expect(after.masterBeat == before.masterBeat && after.masterBPM == before.masterBPM)
    #expect(after.outputFrame == before.outputFrame)

    var wrapped = false
    var lastPosition = after.b.sourceFrame
    for _ in 0..<16 {
        let actual = core.renderOffline(frames: 512)
        let expected = reference.renderOffline(frames: 512)
        #expect(actual.right == expected.right)
        #expect(actual.right.contains { abs($0) > 0.01 })
        let state = try #require(core.snapshot())
        let referenceState = try #require(reference.snapshot())
        #expect(state.b == referenceState.b)
        #expect(state.masterBPM == referenceState.masterBPM && state.masterBeat == referenceState.masterBeat)
        wrapped = wrapped || state.b.sourceFrame < lastPosition
        lastPosition = state.b.sourceFrame
    }
    #expect(wrapped)
}

@Test(arguments: [-800.0, -400, -399, 600, 3599, 3600, 3601, 8150], [false, true])
func syncedGridEditKeepsAudioAndWaveformInPhaseAtLoopEdges(offset: Double, keylock: Bool) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let samples = (0..<64_000).flatMap { frame in
        let value: Float = frame < 20_000 ? -0.2 : 0.2
        return [value, value]
    }
    let asset = try PCMAsset(interleavedStereo: samples, sampleRate: 8000)
    let original = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let generation = try core.load(asset, deck: .a, grid: original, sourceFrame: 20_000, synced: true, keylock: keylock)
    try core.perform(.flux, deck: .a, generation: generation)
    try core.perform(.loop, deck: .a, generation: generation, value: 20_000, end: 24_000)
    try core.submit(.play(.a, generation))
    _ = core.renderOffline(frames: 400)
    let before = try #require(core.snapshot())
    #expect(before.a.sourceFrame == 20_400)
    let changed = try BeatGrid(bpm: 120, anchorFrame: offset, sampleRate: 8000)
    let command = SourceControl.grid(changed, .a, generation, edit: .phase)
    let planned = try #require(command.preparationTargets(snapshot: before, deck: .a, frames: asset.frames).first)
    let candidate = 20_400 + offset
    let expected = candidate < 24_000 ? candidate : 20_000 + (candidate - 24_000).truncatingRemainder(dividingBy: 4000)
    #expect(abs(planned.position - expected) < 0.000001)
    try core.submit(command)
    core.processControlsWhileIdle()
    let moved = try #require(core.snapshot())
    #expect(abs(moved.a.sourceFrame - expected) < 0.000001)
    #expect(moved.a.loopEnabled && moved.a.synced && moved.a.fluxEnabled && moved.a.keylock == keylock)
    #expect(moved.a.loopStart == 20_000 && moved.a.loopEnd == 24_000)
    #expect(abs(moved.a.continuingFrame - candidate) < 0.000001 && moved.masterBeat == before.masterBeat)
    let waveform = try #require(core.waveformPosition(deck: .a, generation: generation))
    #expect(abs(waveform.frame - (expected < 20_000 ? expected + 4000 : expected)) < 0.000001)
    #expect(waveform.frame == moved.a.waveformFrame)
    if expected < 20_000 {
        let leadIn = core.renderOffline(frames: 128)
        #expect((leadIn.left.last ?? 0) < -0.05)
        let entered = core.renderOffline(frames: 384)
        #expect((entered.left.last ?? 0) > 0.05)
        #expect(abs((try #require(core.snapshot())).a.sourceFrame - 20_112) < 0.000001)
    }
}

private struct GridFluxExitCase: Sendable {
    let bpm: Double
    let anchor: Double
    let oldDownbeat: Int
    let entryOffset: Double?
    let continuing: Double
    let release: Double
}

@Test(arguments: [
    GridFluxExitCase(bpm: 120, anchor: 800, oldDownbeat: 0, entryOffset: nil, continuing: 21_200, release: 21_800),
    GridFluxExitCase(bpm: 180, anchor: 0, oldDownbeat: 0, entryOffset: nil, continuing: 13_600, release: 14_000),
    GridFluxExitCase(bpm: 120, anchor: 0, oldDownbeat: 3, entryOffset: nil, continuing: 24_400, release: 25_000),
    GridFluxExitCase(bpm: 120, anchor: 800, oldDownbeat: 0, entryOffset: 20, continuing: 21_220, release: 21_800),
    GridFluxExitCase(bpm: 120, anchor: 800, oldDownbeat: 0, entryOffset: 60, continuing: 21_260, release: 21_860),
])
private func syncedGridEditRestoresFluxAtTheEditedBeat(test: GridFluxExitCase) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(test.entryOffset == nil)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.2, count: 128_000), sampleRate: 8000)
    let original = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000, downbeatOffset: test.oldDownbeat)
    if test.entryOffset != nil {
        let reference = try core.load(asset, deck: .b, grid: original, synced: true)
        try core.submit(.play(.b, reference))
        core.processControlsWhileIdle()
    }
    let generation = try core.load(
        asset, deck: .a, grid: original, sourceFrame: 20_000 + (test.entryOffset ?? 0), synced: true)
    try core.perform(.flux, deck: .a, generation: generation)
    try core.perform(.loop, deck: .a, generation: generation, value: 20_000, end: 24_000)
    try core.submit(.play(.a, generation))
    _ = core.renderOffline(frames: 400)

    let before = try #require(core.snapshot())
    let grid = try BeatGrid(bpm: test.bpm, anchorFrame: test.anchor, sampleRate: 8000)
    let edit = SourceControl.grid(grid, .a, generation, edit: test.bpm == 120 ? .phase : .tempoFit)
    let preparedEdit = try #require(edit.preparationTargets(snapshot: before, deck: .a, frames: asset.frames).first)
    #expect(preparedEdit.reserveContinuing)
    #expect(abs(preparedEdit.continuingPosition - test.continuing) < 0.000001)
    try core.submit(edit)
    core.processControlsWhileIdle()
    let edited = try #require(core.snapshot())
    #expect(abs(edited.a.continuingFrame - test.continuing) < 0.000001)
    #expect(edited.a.loopEnabled && edited.a.fluxEnabled && edited.a.synced)

    _ = core.renderOffline(frames: 600)
    let beforeExit = try #require(core.snapshot())
    let release = SourceControl.performance(.loop, .a, generation, value: 0, end: 0, enabled: false, quantum: 0)
    let preparedExit = try #require(release.preparationTargets(snapshot: beforeExit, deck: .a, frames: asset.frames).first)
    #expect(abs(preparedExit.position - test.release) < 0.000001)
    try core.submit(release)
    core.processControlsWhileIdle()
    let exited = try #require(core.snapshot())
    #expect(abs(exited.a.sourceFrame - test.release) < 0.000001)
    #expect(exited.a.phase == .playing && exited.a.synced && exited.a.fluxEnabled && !exited.a.loopEnabled)
    #expect(exited.b.sourceFrame == beforeExit.b.sourceFrame && exited.masterBeat == beforeExit.masterBeat)
}

private func syncRestorationRig(
    startSecond: Bool = true, secondCue: Double = 0
) throws -> (SampleTransport, UInt64, UInt64) {
    let core = try SampleTransport(sampleRate: 8000)
    var left = [Float](repeating: 0, count: 128000)
    var right = left
    for i in 0..<64000 {
        left[i * 2] = Float(sin(Double(i) * 0.013)) * 0.2
        right[i * 2 + 1] = Float(cos(Double(i) * 0.017)) * 0.2
    }
    let a = try core.load(
        PCMAsset(interleavedStereo: left, sampleRate: 8000), deck: .a,
        grid: BeatGrid(bpm: 120, anchorFrame: 1000, sampleRate: 8000))
    let b = try core.load(
        PCMAsset(interleavedStereo: right, sampleRate: 8000), deck: .b,
        grid: BeatGrid(bpm: 128, anchorFrame: 500, sampleRate: 8000, downbeatOffset: 1), sourceFrame: secondCue)
    core.processControlsWhileIdle()
    try core.play(deck: .a, generation: a)
    core.processControlsWhileIdle()
    if startSecond {
        try core.play(deck: .b, generation: b)
        _ = core.renderOffline(frames: 1001)
        _ = core.acknowledgements()
        #expect(core.snapshot()?.b.phase == .playing)
    }
    return (core, a, b)
}

@Test func syncedSecondDeckStartsOnBeatWithAnOffsetGrid() throws {
    let (core, _, b) = try syncRestorationRig(startSecond: false)
    core.setBeatLockEnabled(true)
    try core.submit(.play(.b, b))
    core.processControlsWhileIdle()
    let started = try #require(core.snapshot())
    #expect(started.b.phase == .playing)
    #expect(started.b.lastStartOutputFrame == 0)
    #expect(started.b.sourceFrame == 3312.5)
    #expect(started.b.synced && !started.syncNeedsAlignment(.b))
    #expect(abs(try #require(started.syncPhaseError(.b))) < 0.001)
}

@Test func cancellingAnAlignedEntryRetainsTheOriginalCuePosition() throws {
    let cue = 345.25
    let (core, _, b) = try syncRestorationRig(startSecond: false, secondCue: cue)
    core.setBeatLockEnabled(true)
    _ = core.renderOffline(frames: 7_000)
    try core.submit(.play(.b, b))
    core.processControlsWhileIdle()
    let queued = try #require(core.snapshot())
    #expect(queued.b.phase == .queued)
    #expect(queued.b.sourceFrame == 500)
    #expect(queued.masterBeat == 1.5)
    #expect(queued.b.targetBeat == 3)
    try core.submit(.play(.b, b))
    core.processControlsWhileIdle()
    let cancelled = try #require(core.snapshot())
    #expect(cancelled.b.sourceFrame == cue)
    #expect(cancelled.b.phase == .paused)
    #expect(cancelled.a.phase == .playing)
    let afterTarget = core.renderOffline(frames: 16_000)
    #expect(afterTarget.right.allSatisfy { $0 == 0 })
    #expect(core.snapshot()?.b.sourceFrame == cue)
}

@Test func nearestSyncCoordinatesRespectFileAndLoopBounds() throws {
    let grid = try BeatGrid(bpm: 120, anchorFrame: 1000, sampleRate: 8000, downbeatOffset: 3)
    #expect(grid.nearestPhaseAlignedFrame(to: 10600, masterBeat: 1.25, within: 0..<18000) == 10000)
    #expect(grid.nearestPhaseAlignedFrame(to: 9500, masterBeat: 1.25, within: 0..<18000) == 10000)
    #expect(grid.nearestPhaseAlignedFrame(to: 12000, masterBeat: 1.25, within: 0..<18000) == 14000)
    #expect(grid.nearestPhaseAlignedFrame(to: -1000, masterBeat: 1.25, within: 0..<18000) == 2000)
    #expect(grid.nearestPhaseAlignedFrame(to: 17999, masterBeat: 1.25, within: 0..<18000) == 14000)
    #expect(grid.nearestPhaseAlignedFrame(to: 10100, masterBeat: 1.25, within: 9000..<11000) == 10000)
    #expect(grid.nearestPhaseAlignedFrame(to: 11500, masterBeat: 1.25, within: 11000..<12000) == nil)
    #expect(grid.nearestPhaseAlignedFrame(to: .nan, masterBeat: 1.25, within: 0..<18000) == nil)
    #expect(grid.nearestPhaseAlignedFrame(to: 10000, masterBeat: .infinity, within: 0..<18000) == nil)
    let fractional = try BeatGrid(bpm: 120, anchorFrame: 123.5, sampleRate: 8000)
    #expect(fractional.nearestPhaseAlignedFrame(to: 8000, masterBeat: -0.25, within: 0..<16000) == 7123.5)
}

@Test(arguments: [-0.25, 0.25]) func syncRestorationIsImmediateAndUsesTheSmallestJump(_ offset: Double) throws {
    let (core, _, b) = try syncRestorationRig()
    let (reference, _, referenceB) = try syncRestorationRig()
    let initial = try #require(core.snapshot())
    let grid = try #require(initial.b.grid)
    let aligned = try #require(
        grid.nearestPhaseAlignedFrame(to: 20000, masterBeat: initial.masterBeat, within: 0..<64000))
    let displaced = aligned + offset * grid.framesPerBeat
    try core.setSync(false, deck: .b, generation: b)
    try reference.setSync(false, deck: .b, generation: referenceB)
    try core.perform(.jump, deck: .b, generation: b, value: displaced)
    try reference.perform(.jump, deck: .b, generation: referenceB, value: displaced)
    core.processControlsWhileIdle()
    reference.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    #expect(!before.b.synced)
    #expect(abs(try #require(before.syncPhaseError(.b))) > 0.1)
    _ = try core.submit(.restoreSync(.b, b))
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(abs(after.b.sourceFrame - aligned) < 0.000001)
    #expect((after.b.sourceFrame < before.b.sourceFrame) == (offset > 0))
    #expect(after.b.synced && !after.syncNeedsAlignment(.b))
    #expect(abs(try #require(after.syncPhaseError(.b))) < 0.000000001)
    #expect(after.masterBeat == before.masterBeat && after.outputFrame == before.outputFrame)
    #expect(after.a == before.a && after.b.lastStartOutputFrame == before.b.lastStartOutputFrame)
    for _ in 0..<8 {
        let actual = core.renderOffline(frames: 512)
        let expected = reference.renderOffline(frames: 512)
        #expect(actual.left == expected.left)
    }
    #expect(abs(try #require(core.snapshot()?.syncPhaseError(.b))) < 0.000000001)
}

@Test func syncRestorationKeepsLoopAndFluxContinuation() throws {
    let (core, _, b) = try syncRestorationRig()
    try core.perform(.flux, deck: .b, generation: b)
    try core.perform(.loop, deck: .b, generation: b, value: 18000, end: 22000)
    core.processControlsWhileIdle()
    let initial = try #require(core.snapshot())
    let grid = try #require(initial.b.grid)
    let aligned = try #require(
        grid.nearestPhaseAlignedFrame(to: 20000, masterBeat: initial.masterBeat, within: 18000..<22000))
    try core.perform(.jump, deck: .b, generation: b, value: aligned + grid.framesPerBeat * 0.25)
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    _ = try core.submit(.restoreSync(.b, b))
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(abs(after.b.sourceFrame - aligned) < 0.000001)
    #expect(after.b.loopEnabled && after.b.fluxEnabled)
    #expect(after.b.loopStart == before.b.loopStart && after.b.loopEnd == before.b.loopEnd)
    #expect(after.b.continuingFrame == before.b.continuingFrame)
    #expect(after.a == before.a && after.masterBeat == before.masterBeat)
}

@Test func syncRestorationRejectsStaleActionsAndInadmissibleLoopsWithoutMutation() throws {
    let (core, _, b) = try syncRestorationRig()
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    _ = try core.submit(.restoreSync(.b, b + 1))
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().last?.error == .stale)
    #expect(core.snapshot() == before)
    try core.perform(.loop, deck: .b, generation: b, value: 20000, end: 20100)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    let loop = try #require(core.snapshot())
    _ = try core.submit(.restoreSync(.b, b))
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().last?.error == .syncUnavailable)
    #expect(core.snapshot() == loop)
}

@Test func syncRestorationDoesNotTakeOwnershipFromAHeldWaveform() throws {
    let (core, _, b) = try syncRestorationRig()
    try core.perform(.touch, deck: .b, generation: b, value: 12000)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    let held = try #require(core.snapshot())
    #expect(held.b.touchActive)
    _ = try core.submit(.restoreSync(.b, b))
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().last?.error == .activePerformance)
    #expect(core.snapshot() == held)
}

@Test func syncRestorationUsesTheCurrentNativeGridAndCanEnableTempoMatching() throws {
    let (core, _, b) = try syncRestorationRig()
    try core.setSync(false, deck: .b, generation: b)
    try core.setMasterBPM(140)
    let changed = try BeatGrid(bpm: 130, anchorFrame: 763.25, sampleRate: 8000, downbeatOffset: 2)
    try core.updateGrid(changed, deck: .b, generation: b)
    try core.perform(.jump, deck: .b, generation: b, value: 19500)
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    #expect(before.b.grid == changed && !before.b.synced)
    let aligned = try #require(
        changed.nearestPhaseAlignedFrame(to: before.b.sourceFrame, masterBeat: before.masterBeat, within: 0..<64000))
    let planned = SourceControl.restoreSync(.b, b).preparationTargets(snapshot: before, deck: .b, frames: 64000)
    #expect(planned.first?.position == aligned)
    _ = try core.submit(.restoreSync(.b, b))
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(after.b.synced && abs(after.b.speed - 140.0 / 130) < 0.000000001)
    #expect(abs(after.b.sourceFrame - aligned) < 0.000001)
    #expect(after.masterBeat == before.masterBeat && after.a == before.a)
}

@Test(arguments: [false, true])
func liveBarSyncRequiresThePlayingPeerToShareSync(peerSynced: Bool) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(false)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 128_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let target = try core.load(asset, deck: .a, grid: grid, synced: false)
    let peer = try core.load(asset, deck: .b, grid: grid, synced: false)
    try core.setMasterBPM(120)
    try core.play(deck: .a, generation: target)
    try core.play(deck: .b, generation: peer)
    _ = core.renderOffline(frames: 16_000)
    try core.perform(.jump, deck: .a, generation: target, value: 9_600)
    try core.perform(.jump, deck: .b, generation: peer, value: 10_800)
    try core.setSync(peerSynced, deck: .b, generation: peer)
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    let targetPosition = peerSynced ? 10_800.0 : 9_600.0
    let restore = SourceControl.restoreSync(.a, target, bar: true)
    let prepared = try #require(restore.preparationTargets(snapshot: before, deck: .a, frames: 64_000).first)
    #expect(abs(prepared.position - targetPosition) < 0.000001)
    try core.submit(restore)
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(after.a.synced && abs(after.a.sourceFrame - targetPosition) < 0.000001)
    #expect(!after.syncButtonNeedsAlignment(.a))
    #expect(after.b == before.b)
    #expect(abs(after.masterBeat - (peerSynced ? before.masterBeat : 6.4)) < 1e-9)
    let audio = core.renderBusesOffline(frames: 128)
    #expect(audio.left.allSatisfy { $0 > 0 } && audio.right.allSatisfy { $0 > 0 })
}

@Test(arguments: [false, true], [(false, 4000.0), (true, 4000.0), (false, 2000.0), (true, 2000.0)])
func liveSyncTakesTheClockInsideAnOrdinaryLoop(flux: Bool, caseInput: (Bool, Double)) throws {
    let (keylock, loopLength) = caseInput
    let rate = 8000.0
    let core = try SampleTransport(sampleRate: rate)
    core.setBeatLockEnabled(false)
    try core.setMasterBPM(96)
    try core.setMixer(.crossfader, value: 0)
    try core.setMixer(.cueBlend, value: 0)
    try core.setMixer(.cue, value: 1, deck: .b)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let samples: [Float] = (0..<128_000).map { $0.isMultiple(of: 2) ? 0.2 : 0 }
    let asset = try PCMAsset(interleavedStereo: samples, sampleRate: rate)
    let cue = try PCMAsset(
        interleavedStereo: samples.reversed().map { -$0 }, sampleRate: rate)
    let bounds = 8000..<8000 + loopLength
    let selected = try core.reserveLoad(asset, deck: .a, grid: grid, sourceFrame: bounds.upperBound - 200,
                                        synced: false, keylock: keylock, loop: bounds, fluxEnabled: flux)
    try core.submitPreparedLoad(generation: selected)
    let peer = try core.load(cue, deck: .b, grid: grid, synced: false)
    try core.play(deck: .a, generation: selected)
    try core.play(deck: .b, generation: peer)
    for _ in 0..<6 { _ = core.renderBusesOffline(frames: 128) }
    let before = try #require(core.snapshot())
    try #require(before.a.loopEnabled && before.a.continuingFrame > before.a.loopEnd)
    let restore = SourceControl.restoreSync(.a, selected, bar: true)
    let prepared = try #require(restore.preparationTargets(snapshot: before, deck: .a, frames: asset.frames).first)
    #expect(prepared.position == before.a.sourceFrame && prepared.speed == 1)
    try core.submit(restore)
    core.processControlsWhileIdle()
    let accepted = try #require(core.snapshot())
    #expect(accepted.masterBPM == 120 && accepted.a.speed == 1 && accepted.a.synced)
    #expect(accepted.a.sourceFrame == before.a.sourceFrame && accepted.a.continuingFrame == before.a.continuingFrame)
    #expect(accepted.a.loopEnabled && accepted.a.fluxEnabled == flux && accepted.a.keylock == keylock)
    #expect(accepted.a.loopStart == before.a.loopStart && accepted.a.loopEnd == before.a.loopEnd)
    let phaseFrame = flux ? before.a.continuingFrame : before.a.sourceFrame
    let phaseError = grid.beat(atFrame: phaseFrame) - accepted.masterBeat
    #expect(abs(phaseError.remainder(dividingBy: 4)) < 1e-9)
    #expect(!accepted.syncButtonNeedsAlignment(.a))
    let span = 4096
    var observedWrap = false
    var previous = accepted.a.sourceFrame
    for _ in 0..<(span / 128) {
        let audio = core.renderBusesOffline(frames: 128)
        #expect(audio.left.allSatisfy { $0 > 0.01 } && audio.right.allSatisfy { $0 == 0 })
        #expect(audio.cueRight.allSatisfy { $0 < -0.01 } && audio.cueLeft.allSatisfy { $0 == 0 })
        let state = try #require(core.snapshot())
        observedWrap = observedWrap || state.a.sourceFrame < previous
        previous = state.a.sourceFrame
    }
    let inLoop = try #require(core.snapshot())
    #expect(observedWrap && inLoop.b.sourceFrame == before.b.sourceFrame + Double(span))
    #expect(inLoop.a.continuingFrame == before.a.continuingFrame + Double(span))
    if flux { #expect(!inLoop.syncButtonNeedsAlignment(.a)) }
    try core.perform(.loop, deck: .a, generation: selected, enabled: false)
    core.processControlsWhileIdle()
    let exited = try #require(core.snapshot())
    #expect(!exited.a.loopEnabled && exited.a.synced && exited.a.fluxEnabled == flux)
    let exitFrame = flux ? inLoop.a.continuingFrame : inLoop.a.sourceFrame
    #expect(abs(exited.a.sourceFrame - exitFrame) < 1e-7)
}

@Test func liveSyncKeepsAnAlreadyQueuedPlayDeadlineAndCue() throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(false)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 128_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    try core.setMasterBPM(96)
    let selected = try core.load(asset, deck: .a, grid: grid, synced: false)
    let cue = 4200.0
    let follower = try core.load(asset, deck: .b, grid: grid, sourceFrame: cue, synced: true)
    try core.play(deck: .a, generation: selected)
    _ = core.renderOffline(frames: 20_000)
    try core.perform(.jump, deck: .a, generation: selected, value: 9600)
    core.processControlsWhileIdle()
    core.setBeatLockEnabled(true)
    try core.submit(.play(.b, follower))
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    try #require(before.b.phase == .queued)
    try core.submit(.restoreSync(.a, selected, bar: true))
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(after.a.synced)
    #expect(after.masterBPM == before.masterBPM && after.masterBeat == before.masterBeat)
    #expect(after.b == before.b)
    try core.submit(.play(.b, follower))
    core.processControlsWhileIdle()
    let cancelled = try #require(core.snapshot())
    #expect(cancelled.b.phase == .paused && cancelled.b.sourceFrame == cue)
}

@Test func syncSnapshotDecodesWithoutTheNewGridMetadata() throws {
    let (core, _, _) = try syncRestorationRig()
    let original = try #require(core.snapshot())
    var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
    json.removeValue(forKey: "liveSyncClockDecks")
    for key in ["a", "b"] {
        var deck = try #require(json[key] as? [String: Any])
        deck.removeValue(forKey: "grid")
        json[key] = deck
    }
    let decoded = try JSONDecoder().decode(PlaybackSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(decoded.a.grid == nil && decoded.b.grid == nil)
    #expect(decoded.a.sourceFrame == original.a.sourceFrame && decoded.masterBeat == original.masterBeat)
    #expect(decoded.syncPhaseError(.a) == nil)
}
