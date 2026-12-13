import Foundation
import Testing

@testable import TDJCore

@Test(arguments: [DeckID.a, .b, .c, .d])
func beatLockAdvancesLessThanOneBeatAtTheCommandFrame(deck: DeckID) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 256000), sampleRate: 8000)
    let peer: DeckID = deck == .a ? .b : .a
    let reference = try core.load(
        asset, deck: peer, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000))
    let target = try core.load(
        asset, deck: deck, grid: BeatGrid(bpm: 100, anchorFrame: 0, sampleRate: 8000), sourceFrame: 19_200)
    try core.play(deck: peer, generation: reference)
    _ = core.renderOffline(frames: 3999)
    let before = try #require(core.snapshot())
    let targets = SourceControl.play(deck, target).preparationTargets(snapshot: before, deck: deck, frames: asset.frames)
    #expect(targets.contains { abs($0.position - 23_998.8) < 0.001 })
    try core.play(deck: deck, generation: target)
    core.processControlsWhileIdle()
    let live = try #require(core.snapshot())
    #expect(live[deck].phase == .playing)
    #expect(live[deck].lastStartOutputFrame == 3999)
    #expect(abs(live[deck].sourceFrame - 23_998.8) < 0.001)
    #expect(live[peer].sourceFrame == before[peer].sourceFrame)
    #expect(live.masterBeat == before.masterBeat)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test(arguments: [4000, 9000])
func beatLockQueuesTheDownbeatAtOrBeyondOneBeat(referenceFrames: Int) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 256000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let a = try core.load(asset, deck: .a, grid: grid)
    let b = try core.load(asset, deck: .b, grid: grid)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: referenceFrames)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.b.phase == .queued)
    #expect(core.snapshot()?.b.sourceFrame == 0)
    _ = core.renderOffline(frames: 16_000 - referenceFrames)
    #expect(core.snapshot()?.b.phase == .queued)
    _ = core.renderOffline(frames: 1)
    let live = try #require(core.snapshot())
    #expect(live.b.phase == .playing)
    #expect(live.b.lastStartOutputFrame == 16_000)
    #expect(abs(live.b.sourceFrame - 1) < 0.001)
}

@Test func beatLockWaitsForTheNextSampleAtAFractionalBoundary() throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 256000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let a = try core.load(asset, deck: .a, grid: grid, sourceFrame: 0.75)
    let b = try core.load(asset, deck: .b, grid: grid)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 4000)
    try core.play(deck: .b, generation: b)

    // The reference reaches its downbeat between output frames 15,999 and 16,000.
    _ = core.renderOffline(frames: 12000)
    #expect(core.snapshot()?.b.phase == .queued)
    _ = core.renderOffline(frames: 1)
    #expect(core.snapshot()?.b.phase == .playing)
    #expect(core.snapshot()?.b.lastStartOutputFrame == 16000)
}

@Test(arguments: [8_150, 11_900, 12_100])
func beatLockStartsAnArmedLoopOnlyAtAPlayableFrame(referenceFrame: Int) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 64_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let loop = 8_000.0..<12_000.0
    let reference = Double(referenceFrame)
    let selected = referenceFrame == 8_150 ? loop.lowerBound : 11_980.5
    let entry = referenceFrame == 8_150 ? reference : selected
    let a = try core.load(asset, deck: .a, grid: grid)
    let b = try core.reserveLoad(asset, deck: .b, grid: grid, sourceFrame: selected, keylock: true, loop: loop)
    try core.submitPreparedLoad(generation: b)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: referenceFrame)

    let parked = try #require(core.snapshot())
    try #require(parked.a.sourceFrame == reference)
    try #require(parked.b.sourceFrame == selected && parked.b.loopEnabled)
    let targets = SourceControl.play(.b, b).preparationTargets(snapshot: parked, deck: .b, frames: asset.frames)
    #expect(targets.contains { $0.position == entry })
    #expect(targets.allSatisfy { loop.contains($0.position) })

    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    let playing = try #require(core.snapshot())
    #expect(playing.b.phase == .playing && playing.b.sourceFrame == entry)
    #expect(playing.b.lastStartOutputFrame == UInt64(referenceFrame))
    #expect(playing.b.synced && playing.b.loopStart == loop.lowerBound && playing.b.loopEnd == loop.upperBound)

    _ = core.renderOffline(frames: 256)
    let after = try #require(core.snapshot())
    let position = loop.lowerBound + (entry + 256 - loop.lowerBound)
        .truncatingRemainder(dividingBy: loop.upperBound - loop.lowerBound)
    #expect(after.a.phase == .playing && after.a.sourceFrame == reference + 256)
    #expect(after.b.sourceFrame == position)
}

@Test func beatLockQueuesASelectedBeatAheadOfTheReferenceAndCancelsBackToTheExactDrop() throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 256000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let a = try core.load(asset, deck: .a, grid: grid)
    let b = try core.load(asset, deck: .b, grid: grid, sourceFrame: 5000)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 2000)
    let before = try #require(core.snapshot())
    let targets = SourceControl.play(.b, b).preparationTargets(snapshot: before, deck: .b, frames: asset.frames)
    #expect(targets.contains { abs($0.position - 4000) < 0.001 })
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.b.phase == .queued)
    #expect(core.snapshot()?.b.sourceFrame == 4000)

    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.b.phase == .paused)
    #expect(core.snapshot()?.b.sourceFrame == 5000)
    try core.play(deck: .b, generation: b)
    _ = core.renderOffline(frames: 2001)
    let live = try #require(core.snapshot())
    #expect(live.b.phase == .playing)
    #expect(live.b.lastStartOutputFrame == 4000)
    #expect(abs(live.b.sourceFrame - 4001) < 0.001)
    try core.play(deck: .b, generation: b)
    _ = core.renderOffline(frames: 999)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    let restarted = try #require(core.snapshot())
    #expect(restarted.b.phase == .playing)
    #expect(restarted.b.lastStartOutputFrame == 5000)
    #expect(abs(restarted.b.sourceFrame - 5000) < 0.001)
}

@Test(arguments: [64, 128, 512], [4800, 5000])
func queuedDoublePlayKeepsTheIncomingDeckSilentPastItsOriginalDeadline(
    callbackFrames: Int, cueTicks: Int
) throws {
    let rate = 44_100.0
    let framesPerBeat = 22_050
    let cue = Double(cueTicks) * Double(framesPerBeat) / 4096
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let reference = try PCMAsset(
        interleavedStereo: Array(repeating: [Float(0.25), 0], count: 44_100).flatMap { $0 }, sampleRate: rate)
    let incoming = try PCMAsset(
        interleavedStereo: Array(repeating: [Float(0), 0.25], count: 44_100).flatMap { $0 }, sampleRate: rate)
    let waitFrames = framesPerBeat / 2
    for blocks in [0, 1, 4, (waitFrames - 512) / callbackFrames] {
        let core = try SampleTransport(sampleRate: rate)
        core.setBeatLockEnabled(true)
        let a = try core.load(reference, deck: .a, grid: grid)
        let b = try core.load(incoming, deck: .b, grid: grid, sourceFrame: cue)
        try core.play(deck: .a, generation: a)
        _ = core.renderOffline(frames: waitFrames)
        try core.play(deck: .b, generation: b)
        core.processControlsWhileIdle()
        let queued = try #require(core.snapshot())
        try #require(queued.b.phase == .queued)
        #expect(queued.b.sourceFrame == Double(framesPerBeat))
        #expect(queued.b.targetBeat == 1)
        for _ in 0..<blocks {
            let output = core.renderOffline(frames: callbackFrames)
            #expect(output.right.allSatisfy { $0 == 0 })
        }
        try core.play(deck: .b, generation: b)
        core.processControlsWhileIdle()
        let after = try #require(core.snapshot())
        #expect(after.b.phase == .paused)
        #expect(after.b.sourceFrame == cue)
        #expect(after.b.targetBeat == nil)
        let output = core.renderOffline(frames: waitFrames - blocks * callbackFrames + callbackFrames * 3)
        #expect(output.left.allSatisfy { $0 > 0 })
        #expect(output.right.allSatisfy { $0 == 0 })
        #expect(core.snapshot()?.b.sourceFrame == cue)
    }
}

@Test(arguments: [false, true], [false, true])
func stoppedSyncedDeckUsesTheEditedReferenceOnItsNextPlay(downbeat: Bool, beatLock: Bool) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(false)
    let referenceAudio = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 128_000), sampleRate: 8000)
    let followerAudio = try PCMAsset(interleavedStereo: .init(repeating: 0.2, count: 128_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let a = try core.load(referenceAudio, deck: .a, grid: grid, sourceFrame: 16_000, synced: true)
    let b = try core.load(followerAudio, deck: .b, grid: grid, sourceFrame: 16_500, synced: true)
    try core.submit(.play(.a, a))
    _ = core.renderOffline(frames: 1000)
    if downbeat {
        try core.submit(.play(.b, b))
        core.processControlsWhileIdle()
        try core.submit(.play(.b, b))
        core.processControlsWhileIdle()
    }
    core.setBeatLockEnabled(beatLock)
    let referenceFrame = downbeat ? 24_500.0 : 21_300.0
    try core.submit(.dropWaveform(at: referenceFrame, snap: false, deck: .a, generation: a))
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    #expect(before.masterBeat == 4.25)
    #expect(before.a.sourceFrame == referenceFrame && before.a.synced)
    #expect(before.b.phase == (downbeat ? .paused : .ready) && before.b.sourceFrame == 16_500)

    let changed = try BeatGrid(bpm: 120, anchorFrame: downbeat ? 0 : 800, sampleRate: 8000,
                               downbeatOffset: downbeat ? 1 : 0)
    let edit = SourceControl.grid(changed, .a, a, edit: .phase)
    let planned = try #require(edit.preparationTargets(snapshot: before, deck: .a, frames: referenceAudio.frames).first)
    #expect(planned.position == referenceFrame)
    try core.submit(edit)
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(after.a.grid == changed && after.masterBPM == before.masterBPM)
    #expect(after.a.sourceFrame == referenceFrame && after.masterBeat == 5.125)
    #expect(after.b.phase == before.b.phase && after.b.sourceFrame == before.b.sourceFrame)
    #expect(after.b.grid == before.b.grid && after.b.synced)

    let play = SourceControl.play(.b, b)
    let targets = play.preparationTargets(snapshot: after, deck: .b, frames: followerAudio.frames)
    if beatLock { #expect(targets.contains { $0.position == 16_000 }) }
    try core.submit(play)
    core.processControlsWhileIdle()
    if beatLock {
        #expect(core.snapshot()?.b.phase == .queued)
        #expect(core.snapshot()?.b.sourceFrame == 16_000)
        try core.submit(play)
        core.processControlsWhileIdle()
        #expect(core.snapshot()?.b.phase == .paused)
        #expect(core.snapshot()?.b.sourceFrame == 16_500)
        try core.submit(play)
        _ = core.renderOffline(frames: 11_500)
        #expect(core.snapshot()?.b.phase == .queued)
        _ = core.renderOffline(frames: 1)
        #expect(core.snapshot()?.b.lastStartOutputFrame == 12_500)
        #expect(core.snapshot()?.b.sourceFrame == 16_001)
    } else {
        #expect(core.snapshot()?.b.lastStartOutputFrame == 1000)
        #expect(core.snapshot()?.b.sourceFrame == 16_500)
    }
    #expect(core.snapshot()?.b.phase == .playing)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test func stoppedSyncedDeckUsesTheExistingClockAfterATempoFit() throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let reference = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 128_000), sampleRate: 8000)
    let follower = try PCMAsset(interleavedStereo: .init(repeating: 0.2, count: 128_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let a = try core.load(reference, deck: .a, grid: grid, sourceFrame: 16_000, synced: true)
    let b = try core.load(follower, deck: .b, grid: grid, sourceFrame: 16_500, synced: true, keylock: true)
    try core.submit(.play(.a, a))
    _ = core.renderOffline(frames: 1000)
    let fitted = try BeatGrid(bpm: 150, anchorFrame: 0, sampleRate: 8000)
    try core.submit(.grid(fitted, .a, a, edit: .tempoFit))
    core.processControlsWhileIdle()
    let updated = try #require(core.snapshot())
    #expect(updated.a.grid == fitted && updated.a.speed == 0.8)
    #expect(updated.masterBPM == 120 && updated.masterBeat == 4.25)
    #expect(updated.b.phase == .ready && updated.b.sourceFrame == 16_500 && updated.b.grid == grid)
    try core.submit(.play(.b, b))
    core.processControlsWhileIdle()
    let started = try #require(core.snapshot())
    #expect(started.b.phase == .playing && started.b.lastStartOutputFrame == 1000)
    #expect(started.b.sourceFrame == 17_000 && started.b.speed == 1 && started.b.keylock)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test(arguments: [false, true], [false, true])
func sameTrackGridEditKeepsTheCueAndUpdatesItsNextPlay(downbeat: Bool, keylock: Bool) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 128_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let a = try core.load(asset, deck: .a, grid: grid, sourceFrame: 20_000, synced: true, keylock: keylock)
    let b = try core.load(asset, deck: .b, grid: grid, sourceFrame: 16_500, synced: true, keylock: keylock)
    try core.submit(.play(.a, a))
    _ = core.renderOffline(frames: 500)

    let changed = try BeatGrid(bpm: 120, anchorFrame: downbeat ? 0 : 800, sampleRate: 8000,
                               downbeatOffset: downbeat ? 1 : 0)
    try core.submit(.grid(changed, .a, a, edit: .phase, peers: [.b: b]))
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(after.a.sourceFrame == 20_500 && after.masterBPM == 120)
    #expect(abs(after.masterBeat - (downbeat ? 8.125 : 8.925)) < 1e-9)
    #expect(after.a.grid == changed && after.b.grid == changed)
    #expect(after.b.phase == .ready && after.b.sourceFrame == 16_500)

    let play = SourceControl.play(.b, b)
    let startFrame = downbeat ? 16_000.0 : 16_800.0
    let outputFrame = downbeat ? 12_000 : 12_800
    try core.submit(play)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.b.phase == .queued)
    #expect(core.snapshot()?.b.sourceFrame == startFrame)
    try core.submit(play)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.b.phase == .paused && core.snapshot()?.b.sourceFrame == 16_500)
    try core.submit(play)
    _ = core.renderOffline(frames: outputFrame - 500)
    #expect(core.snapshot()?.b.phase == .queued)
    _ = core.renderOffline(frames: 1)
    #expect(core.snapshot()?.b.lastStartOutputFrame == UInt64(outputFrame))
    #expect(core.snapshot()?.b.sourceFrame == startFrame + 1)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test func sameTrackGridEditKeepsAnExistingQueueAndItsCancellationCue() throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 128_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let a = try core.load(asset, deck: .a, grid: grid, sourceFrame: 20_000, synced: true)
    let b = try core.load(asset, deck: .b, grid: grid, sourceFrame: 16_500, synced: true)
    try core.submit(.play(.a, a))
    _ = core.renderOffline(frames: 500)
    try core.submit(.play(.b, b))
    core.processControlsWhileIdle()
    let queued = try #require(core.snapshot())
    try #require(queued.b.phase == .queued)

    let changed = try BeatGrid(bpm: 120, anchorFrame: 800, sampleRate: 8000)
    try core.submit(.grid(changed, .a, a, edit: .phase, peers: [.b: b]))
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(after.masterBeat == queued.masterBeat)
    #expect(after.b.grid == changed && after.b.phase == .queued)
    #expect(after.b.sourceFrame == queued.b.sourceFrame && after.b.targetBeat == queued.b.targetBeat)

    try core.submit(.play(.b, b))
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.b.sourceFrame == 16_500 && core.snapshot()?.b.phase == .paused)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test func sameTrackGridEditRejectsAReplacedPeerWithoutChangingEitherGrid() throws {
    let core = try SampleTransport(sampleRate: 8000)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 128_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let a = try core.load(asset, deck: .a, grid: grid, synced: true)
    let b = try core.load(asset, deck: .b, grid: grid, synced: true)
    core.processControlsWhileIdle()
    let changed = try BeatGrid(bpm: 150, anchorFrame: 0, sampleRate: 8000)
    let replacementGrid = try BeatGrid(bpm: 130, anchorFrame: 0, sampleRate: 8000)
    let replacement = try core.load(asset, deck: .b, grid: replacementGrid, synced: true)
    let id = try core.submit(.grid(changed, .a, a, edit: .tempoFit, peers: [.b: b]))
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot())
    #expect(core.acknowledgements().first { $0.commandID == id }?.error == .stale)
    #expect(after.a.grid == grid)
    #expect(after.b.generation == replacement && after.b.grid == replacementGrid)
}

@Test(arguments: [90.0, 120.0])
func beatLockKeepsTheSelectionWhenTheReferenceEndsBeforeTheQueuedBeat(referenceBPM: Double) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(true)
    let framesPerBeat = 60 * 8000 / referenceBPM
    let peerAsset = try PCMAsset(
        interleavedStereo: .init(repeating: 0.1, count: 2 * Int(3.75 * framesPerBeat)), sampleRate: 8000)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 256000), sampleRate: 8000)
    let peerGrid = try BeatGrid(bpm: referenceBPM, anchorFrame: 0, sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let a = try core.load(peerAsset, deck: .a, grid: peerGrid, synced: false)
    let b = try core.load(asset, deck: .b, grid: grid)
    try core.submit(.tempo(120))
    try core.play(deck: .a, generation: a)
    let playFrame = Int(2.5 * framesPerBeat)
    _ = core.renderOffline(frames: playFrame)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.b.phase == .playing)
    #expect(core.snapshot()?.b.sourceFrame == 0)
    #expect(core.snapshot()?.b.lastStartOutputFrame == UInt64(playFrame))
}

@Test func beatLockOffStartsImmediatelyAndKeepsTempoMatch() throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(false)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 256000), sampleRate: 8000)
    let a = try core.load(asset, deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000))
    let b = try core.load(asset, deck: .b, grid: BeatGrid(bpm: 100, anchorFrame: 200, sampleRate: 8000))
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 1933)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    let state = try #require(core.snapshot())
    #expect(state.b.phase == .playing)
    #expect(state.b.synced)
    #expect(state.b.sourceFrame == 0)
    #expect(abs(state.b.speed - 1.2) < 0.0001)
}

@Test func beatLockPreferenceKeepsExplicitOffAndDefaultsOldFilesToOn() throws {
    let decoder = JSONDecoder()
    let old = try decoder.decode(MixerPreferences.self, from: Data(
        #"{"filterResonanceA":0,"filterResonanceB":0}"#.utf8))
    #expect((old.beatLock ?? true) == true)
    var changed = old
    changed.beatLock = false
    let saved = try decoder.decode(MixerPreferences.self, from: JSONEncoder().encode(changed))
    #expect(saved.beatLock == false)
}

@Test(arguments: [true, false])
func flexGridPairsWithThePlayingDeckAndRelaxesWhenAlone(beatLock: Bool) throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(beatLock)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 256000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let map = BeatGridMap(
        anchors: [
            .init(beat: 0, frame: 0), .init(beat: 2, frame: 7900),
            .init(beat: 4, frame: 16100), .init(beat: 8, frame: 31700),
            .init(beat: 24, frame: 95800)
        ],
        sampleRate: 8000)
    let flex = try core.load(asset, deck: .c, grid: grid, adaptiveMap: map)
    let fixed = try core.load(asset, deck: .b, grid: grid)
    try core.play(deck: .c, generation: flex)
    _ = core.renderOffline(frames: 1933)
    let solo = try #require(core.snapshot())
    #expect(solo[.c].grooveSync == .solo)
    try core.play(deck: .b, generation: fixed)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?[.b].phase == .playing)
    _ = core.renderOffline(frames: 20000)
    let paired = try #require(core.snapshot())
    #expect(paired[.b].phase == .playing)
    #expect(paired[.c].grooveSync != .solo)
    #expect(paired[.c].adaptiveMap == map)
    #expect(paired[.c].sourceFrame > solo[.c].sourceFrame)
    #expect(abs(paired[.c].speed - 1) <= 0.061)
    try core.play(deck: .b, generation: fixed)
    core.processControlsWhileIdle()
    let paused = try #require(core.snapshot())
    #expect(paused[.c].sourceFrame == paired[.c].sourceFrame)
    _ = core.renderOffline(frames: 8000)
    let relaxed = try #require(core.snapshot())
    #expect(relaxed[.c].grooveSync == .solo)
    #expect(abs(relaxed[.c].speed - 1) < 0.001)
    #expect(relaxed[.c].adaptiveMap == map)
    try core.play(deck: .b, generation: fixed)
    _ = core.renderOffline(frames: 8000)
    #expect(core.snapshot()?[.c].grooveSync != .solo)
}

@Test func flexGridUsesBoundsBesideAnIndependentDeckWithoutChangingItsTempo() throws {
    let core = try SampleTransport(sampleRate: 8000)
    core.setBeatLockEnabled(false)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 256000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let map = BeatGridMap(
        anchors: [.init(beat: 0, frame: 0), .init(beat: 8, frame: 31600), .init(beat: 24, frame: 96400)],
        sampleRate: 8000)
    let flex = try core.load(asset, deck: .d, grid: grid, adaptiveMap: map)
    let independent = try core.load(
        asset, deck: .a, grid: BeatGrid(bpm: 90, anchorFrame: 0, sampleRate: 8000), synced: false)
    try core.play(deck: .d, generation: flex)
    _ = core.renderOffline(frames: 1900)
    try core.play(deck: .a, generation: independent)
    _ = core.renderOffline(frames: 12000)
    let mixed = try #require(core.snapshot())
    #expect(mixed.masterBPM == 120)
    #expect(mixed.a.speed == 1)
    #expect(mixed.a.sourceFrame == 12000)
    #expect(mixed[.d].grooveSync != .solo)
    #expect(abs(mixed[.d].speed - 1) <= 0.061)
    try core.setSync(false, deck: .d, generation: flex)
    _ = core.renderOffline(frames: 300)
    let independentFlex = try #require(core.snapshot())
    #expect(!independentFlex[.d].synced)
    #expect(independentFlex[.d].speed == mixed[.d].speed)
}
