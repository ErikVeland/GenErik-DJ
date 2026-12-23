import Foundation
import TDJCore
import Testing

@testable import TDJInterface

private final class CancellableStemSeparator: LiveVocalSeparating, @unchecked Sendable {
    private let lock = NSLock()
    private var entered = false
    private var cancelled = false
    var didEnter: Bool { lock.withLock { entered } }
    var didCancel: Bool { lock.withLock { cancelled } }

    func vocals(in input: [Float]) throws -> [Float] {
        lock.withLock { entered = true }
        while !Task.isCancelled {
            Thread.sleep(forTimeInterval: 0.001)
        }
        lock.withLock { cancelled = true }
        return .init(repeating: 0.1, count: 2 * SpleeterVocalMask.outputFrames)
    }
}

private struct PreparedStemSeparator: LiveVocalSeparating {
    func vocals(in input: [Float]) throws -> [Float] {
        .init(repeating: 0.1, count: 2 * SpleeterVocalMask.outputFrames)
    }
}

@MainActor private final class LiveStemTestPlayback: LiveStemPlayback {
    let core: SampleTransport
    var callbackSummary: AudioCallbackSummary? { nil }
    init() throws { core = try SampleTransport(sampleRate: 44_100) }
}

@MainActor private func liveStemPlayback() throws -> LiveStemTestPlayback {
    let playback = try LiveStemTestPlayback()
    for deck in DeckID.primary {
        let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.2, count: 44_100 * 2), sampleRate: 44_100)
        let generation = try playback.core.load(asset, deck: deck, grid: nil, synced: false, keylock: false)
        try playback.core.play(deck: deck, generation: generation)
    }
    _ = playback.core.renderOffline(frames: 512)
    return playback
}

@Test @MainActor func liveStemsRemainInactiveUntilEnabled() throws {
    let playback = try liveStemPlayback()
    let separator = CancellableStemSeparator()
    let experiment = LiveStemExperiment(makeSeparator: { separator })
    experiment.select(.vocal, deck: .a, playback: playback)
    #expect(!experiment.isEnabled)
    #expect(!experiment.isSeparating)
    #expect(experiment.deck == nil)
    #expect(!separator.didEnter)
    #expect(!experiment.canSelect(.vocal, deck: .a))
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
func liveStemsPrepareWithOnlyOneLoadedDeck(playing: Bool) async throws {
    let playback = try LiveStemTestPlayback()
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.2, count: 44_100 * 2), sampleRate: 44_100)
    let generation = try playback.core.load(asset, deck: .a, grid: nil, synced: false, keylock: false)
    if playing { try playback.core.play(deck: .a, generation: generation) }
    _ = playback.core.renderOffline(frames: 512)
    let before = try #require(playback.core.snapshot())
    #expect(before.b.phase == .empty)
    let experiment = LiveStemExperiment(makeSeparator: { PreparedStemSeparator() })
    experiment.setEnabled(true, playback: playback)
    experiment.select(.vocal, deck: .a, playback: playback)
    for _ in 0..<1000 {
        if !experiment.isSeparating { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(experiment.end > experiment.first)
    #expect(experiment.mode == .vocal)
    #expect(experiment.isCovered(in: playback.core.snapshot()))
    let after = try #require(playback.core.snapshot())
    #expect(after.a.generation == generation && after.a.phase == before.a.phase)
    #expect(after.a.sourceFrame == before.a.sourceFrame)
    #expect(after.b.phase == .empty)
}

@Test(.timeLimit(.minutes(1)), arguments: [true, false]) @MainActor
func liveStemsCancelPreparationAndPreservePlayback(disableSetting: Bool) async throws {
    let playback = try liveStemPlayback()
    let separator = CancellableStemSeparator()
    let experiment = LiveStemExperiment(makeSeparator: { separator })
    experiment.setEnabled(true, playback: playback)
    experiment.select(.vocal, deck: .a, playback: playback)
    for _ in 0..<1000 {
        if separator.didEnter { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(separator.didEnter)
    let before = try #require(playback.core.snapshot())
    if disableSetting {
        experiment.setEnabled(false, playback: playback)
    } else {
        experiment.select(.mix, deck: .a, playback: playback)
    }
    #expect(experiment.mode == .mix)
    #expect(experiment.isStopping)
    #expect(!experiment.canSelect(.vocal, deck: .a))
    for _ in 0..<1000 {
        if !experiment.isSeparating { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(separator.didCancel)
    #expect(!experiment.isSeparating)
    #expect(!experiment.isStopping)
    #expect(experiment.end == 0)
    #expect(experiment.canSelect(.vocal, deck: .a) == !disableSetting)
    let output = playback.core.renderOffline(frames: 512)
    #expect(output.left.allSatisfy { $0.isFinite && $0 > 0 })
    let after = try #require(playback.core.snapshot())
    #expect(after.a.sourceFrame == before.a.sourceFrame + 512)
    #expect(after.b.sourceFrame == before.b.sourceFrame + 512)
    #expect(after.a.phase == .playing && after.b.phase == .playing)
}

@Test(.timeLimit(.minutes(1))) @MainActor func liveStemsCanUsePreparedAudioWithoutRestartingTheWorker() async throws {
    let playback = try liveStemPlayback()
    let experiment = LiveStemExperiment(makeSeparator: { PreparedStemSeparator() })
    experiment.setEnabled(true, playback: playback)
    experiment.select(.vocal, deck: .a, playback: playback)
    for _ in 0..<1000 {
        if !experiment.isSeparating { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(!experiment.isSeparating)
    try #require(experiment.end > experiment.first)
    let preparedEnd = experiment.end
    experiment.select(.mix, deck: .a, playback: playback)
    #expect(experiment.canSelect(.vocal, deck: .a))
    experiment.select(.instrumental, deck: .a, playback: playback)
    #expect(experiment.mode == .instrumental)
    #expect(!experiment.isSeparating)
    #expect(experiment.end == preparedEnd)
    #expect(experiment.isCovered(in: playback.core.snapshot()))
    #expect(!experiment.canSelect(.vocal, deck: .b))
    experiment.setEnabled(false, playback: playback)
    #expect(experiment.mode == .mix)
    #expect(!experiment.canSelect(.vocal, deck: .a))
    experiment.setEnabled(true, playback: playback)
    #expect(experiment.canSelect(.vocal, deck: .a))
    #expect(!experiment.isSeparating)
}

@Test(.timeLimit(.minutes(1))) @MainActor func liveStemWorkerStopsWhenTheExperimentIsReleased() async throws {
    let playback = try liveStemPlayback()
    let separator = CancellableStemSeparator()
    var experiment: LiveStemExperiment? = LiveStemExperiment(makeSeparator: { separator })
    weak var released = experiment
    experiment?.setEnabled(true, playback: playback)
    experiment?.select(.vocal, deck: .a, playback: playback)
    for _ in 0..<1000 {
        if separator.didEnter { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(separator.didEnter)
    experiment = nil
    #expect(released == nil)
    for _ in 0..<1000 {
        if separator.didCancel { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(separator.didCancel)
}

@Test func liveStemExperimentLoadsAndRunsBundledSpleeter() throws {
    let separator = try SpleeterVocalMask()
    var input = [Float](repeating: 0, count: 2 * SpleeterVocalMask.inputFrames)
    for frame in 0..<SpleeterVocalMask.inputFrames {
        input[2 * frame] = 0.2 * sin(Float(frame) * 0.07)
        input[2 * frame + 1] = 0.3 * sin(Float(frame) * 0.13)
    }
    let vocals = try separator.vocals(in: input)
    #expect(vocals.count == 2 * SpleeterVocalMask.outputFrames)
    #expect(vocals.allSatisfy { $0.isFinite })
    #expect(vocals.contains { abs($0) > 0.00001 })
}

@Test func liveStemExperimentPreservesBothDecksAndFallsBack() throws {
    let core = try SampleTransport(sampleRate: 44_100, outputGain: 1)
    let a = try PCMAsset(interleavedStereo: .init(repeating: 0.4, count: 44_100 * 2), sampleRate: 44_100)
    let b = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 44_100 * 2), sampleRate: 44_100)
    let genA = try core.load(a, deck: .a, grid: nil, synced: false, keylock: false)
    let genB = try core.load(b, deck: .b, grid: nil, synced: false, keylock: false)
    try core.play(deck: .a, generation: genA)
    try core.play(deck: .b, generation: genB)
    let original = try #require(core.renderOffline(frames: 512).left.last)

    #expect(core.publishLiveVocal(deck: .a, generation: genA, first: 0, capacity: 8192,
                                 samples: UnsafeBufferPointer(start: nil, count: 0)))
    core.setLiveVocalMode(1, deck: .a)
    let waiting = try #require(core.renderOffline(frames: 512).left.last)
    #expect(abs(waiting - original) < 0.001)

    let vocal = [Float](repeating: 0.1, count: 8192 * 2)
    #expect(vocal.withUnsafeBufferPointer { core.appendLiveVocal(deck: .a, generation: genA, first: 0, samples: $0) })
    let frame = try #require(core.snapshot()).a.sourceFrame
    let isolated = try #require(core.renderOffline(frames: 512).left.last)
    #expect(abs(isolated / original - 0.4) < 0.01)
    #expect(try #require(core.snapshot()).a.sourceFrame == frame + 512)
    #expect(try #require(core.snapshot()).b.sourceFrame == frame + 512)

    core.setLiveVocalMode(2, deck: .a)
    let instrumental = try #require(core.renderOffline(frames: 512).left.last)
    #expect(abs(instrumental / original - 0.8) < 0.01)
    _ = core.renderOffline(frames: 4096)
    let fallback = try #require(core.renderOffline(frames: 512).left.last)
    #expect(abs(fallback - original) < 0.001)
}


@Test(.timeLimit(.minutes(1))) @MainActor
func liveStemSessionsCanPrepareBothDecksAndReplaceARecording() async throws {
    let playback = try LiveStemTestPlayback()
    let source = try PCMAsset(interleavedStereo: .init(repeating: 0.2, count: 44_100 * 2), sampleRate: 44_100)
    let oldA = try playback.core.load(source, deck: .a, grid: nil, synced: false, keylock: false)
    let genB = try playback.core.load(source, deck: .b, grid: nil, synced: false, keylock: false)
    _ = playback.core.renderOffline(frames: 512)
    let a = LiveStemExperiment(makeSeparator: { PreparedStemSeparator() })
    let b = LiveStemExperiment(makeSeparator: { PreparedStemSeparator() })
    a.setEnabled(true, playback: playback)
    b.setEnabled(true, playback: playback)
    a.select(.vocal, deck: .a, playback: playback)
    b.select(.instrumental, deck: .b, playback: playback)
    for _ in 0..<1000 {
        if !a.isSeparating && !b.isSeparating { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(a.isCovered(in: playback.core.snapshot()) && b.isCovered(in: playback.core.snapshot()))
    #expect(a.mode == .vocal && b.mode == .instrumental)
    let replacement = try PCMAsset(interleavedStereo: .init(repeating: 0.3, count: 44_100 * 2), sampleRate: 44_100)
    let newA = try playback.core.load(replacement, deck: .a, grid: nil, synced: false, keylock: false)
    _ = playback.core.renderOffline(frames: 512)
    let snapshot = try #require(playback.core.snapshot())
    a.reconcile(snapshot, playback: playback)
    #expect(a.mode == .mix && !a.isCovered(in: snapshot))
    a.select(.instrumental, deck: .a, playback: playback)
    for _ in 0..<1000 {
        if !a.isSeparating { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(a.isCovered(in: playback.core.snapshot()))
    #expect(a.generation == newA && newA != oldA && b.generation == genB)
    #expect(b.isCovered(in: playback.core.snapshot()) && b.mode == .instrumental)
}

@Test(.timeLimit(.minutes(1))) @MainActor
func liveStemWindowRollsBeyondItsBoundedCapacity() async throws {
    let playback = try LiveStemTestPlayback()
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.2, count: 44_100 * 10), sampleRate: 44_100)
    let generation = try playback.core.load(asset, deck: .a, grid: nil, synced: false, keylock: false)
    _ = playback.core.renderOffline(frames: 512)
    let limit: UInt64 = 44_100
    let experiment = LiveStemExperiment(makeSeparator: { PreparedStemSeparator() }, windowFrames: limit)
    experiment.setEnabled(true, playback: playback)
    experiment.select(.vocal, deck: .a, playback: playback)
    for _ in 0..<1000 {
        if experiment.end >= limit { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(experiment.first == 0 && experiment.end == limit)
    try playback.core.seek(frame: 44_100 * 4, deck: .a, generation: generation)
    _ = playback.core.renderOffline(frames: 512)
    for _ in 0..<1000 {
        if experiment.first > limit && experiment.isCovered(in: playback.core.snapshot()) { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(experiment.first > limit && experiment.end - experiment.first <= limit)
    #expect(experiment.isCovered(in: playback.core.snapshot()) && experiment.mode == .vocal)
    experiment.setEnabled(false, playback: playback)
    await experiment.waitForWorker()
}

@Test func independentNativeStemWindowsRejectStaleAppendsAndRetainPeerOutput() throws {
    let core = try SampleTransport(sampleRate: 44_100, outputGain: 1)
    let a = try PCMAsset(interleavedStereo: .init(repeating: 0.4, count: 44_100 * 4), sampleRate: 44_100)
    let b = try PCMAsset(interleavedStereo: .init(repeating: 0.2, count: 44_100 * 4), sampleRate: 44_100)
    let genA = try core.load(a, deck: .a, grid: nil, synced: false, keylock: false)
    let genB = try core.load(b, deck: .b, grid: nil, synced: false, keylock: false)
    try core.play(deck: .a, generation: genA)
    try core.play(deck: .b, generation: genB)
    let original = try #require(core.renderOffline(frames: 512).left.last)
    let vocalsA = [Float](repeating: 0.1, count: 32768 * 2)
    let vocalsB = [Float](repeating: 0.05, count: 32768 * 2)
    #expect(vocalsA.withUnsafeBufferPointer {
        core.publishLiveVocal(deck: .a, generation: genA, first: 0, capacity: 32768, samples: $0)
    })
    #expect(vocalsB.withUnsafeBufferPointer {
        core.publishLiveVocal(deck: .b, generation: genB, first: 0, capacity: 32768, samples: $0)
    })
    core.setLiveVocalMode(1, deck: .a)
    core.setLiveVocalMode(1, deck: .b)
    let both = try #require(core.renderOffline(frames: 1024).left.last)
    #expect(abs(both / original - 0.25) < 0.015)
    let start: UInt64 = 512
    #expect(vocalsA.withUnsafeBufferPointer {
        core.publishLiveVocal(deck: .a, generation: genA, first: start, capacity: 32768, samples: $0)
    })
    #expect(!vocalsA.withUnsafeBufferPointer {
        core.appendLiveVocal(deck: .a, generation: genA, first: 0, samples: $0)
    })
    #expect(!vocalsA.withUnsafeBufferPointer {
        core.appendLiveVocal(deck: .a, generation: genA + 1, first: start, samples: $0)
    })
    let replacement = try #require(core.renderOffline(frames: 1024).left.last)
    #expect(abs(replacement - both) < 0.005)
    core.setLiveVocalMode(0, deck: .a)
    let peerOnlySplit = try #require(core.renderOffline(frames: 1024).left.last)
    #expect(abs(peerOnlySplit / original - 0.75) < 0.015)
}


@Test(.timeLimit(.minutes(1))) func replacingLiveStemWindowsDuringRenderKeepsPeerSampleExact() async throws {
    let core = try SampleTransport(sampleRate: 44_100, outputGain: 1)
    let reference = try SampleTransport(sampleRate: 44_100, outputGain: 1)
    var aSamples = [Float](repeating: 0, count: 44_100 * 8)
    var bSamples = aSamples
    for i in stride(from: 0, to: aSamples.count, by: 2) {
        aSamples[i] = 0.2
        bSamples[i + 1] = 0.15
    }
    let a = try PCMAsset(interleavedStereo: aSamples, sampleRate: 44_100)
    let b = try PCMAsset(interleavedStereo: bSamples, sampleRate: 44_100)
    let genA = try core.load(a, deck: .a, grid: nil, synced: false, keylock: false)
    let genB = try core.load(b, deck: .b, grid: nil, synced: false, keylock: false)
    let refA = try reference.load(a, deck: .a, grid: nil, synced: false, keylock: false)
    let refB = try reference.load(b, deck: .b, grid: nil, synced: false, keylock: false)
    try core.play(deck: .a, generation: genA)
    try core.play(deck: .b, generation: genB)
    try reference.play(deck: .a, generation: refA)
    try reference.play(deck: .b, generation: refB)
    _ = core.renderOffline(frames: 512)
    _ = reference.renderOffline(frames: 512)
    core.setLiveVocalMode(1, deck: .a)
    let writer = Task.detached {
        var vocal = [Float](repeating: 0, count: 65_536 * 2)
        for i in stride(from: 0, to: vocal.count, by: 2) { vocal[i] = 0.05 }
        for i in 0..<128 {
            let first = UInt64(i % 2)
            let ok = vocal.withUnsafeBufferPointer {
                core.publishLiveVocal(deck: .a, generation: genA, first: first, capacity: 65_536, samples: $0)
            }
            if !ok { return false }
            await Task.yield()
        }
        return true
    }
    var matches = true
    for _ in 0..<128 {
        let actual = core.renderOffline(frames: 256)
        let expected = reference.renderOffline(frames: 256)
        matches = matches && actual.right == expected.right && actual.left.allSatisfy { $0.isFinite }
        await Task.yield()
    }
    #expect(await writer.value)
    #expect(matches)
}
