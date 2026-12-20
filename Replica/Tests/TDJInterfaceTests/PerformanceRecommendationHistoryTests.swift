import Foundation
import TDJCore
import Testing

@testable import TDJInterface

#if os(macOS)
    @Test(arguments: [false, true]) @MainActor
    func ipadRecommendationReplayRestoresPairsOnlyForTabletHistory(tablet: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let item = MusicLibraryItem(
            source: .init(platform: .iosMusic, persistentID: "42"), title: "First", artist: "",
            assetURL: nil, availability: .available)
        let entry = LibraryBrowserEntry(nativeItem: item)
        let pair = IPadRecommendationHistory.Mix(first: [entry.id], second: ["partner"])
        let url = root.appendingPathComponent(IPadRecommendationHistory.filename)
        let data = try JSONEncoder().encode([pair])
        try data.write(to: url)
        let playback = try PlaybackController(offline: true)
        let model = if tablet {
            try ReplicaModel(root: root, playback: playback, musicLibraryProvider: nil, usesIPadRecommendationHistory: true)
        } else {
            try ReplicaModel(root: root, playback: playback)
        }
        await model.flushPreferenceWrites()
        #expect(model.usesIPadRecommendationHistory == tablet)
        #expect(model.iPadRecommendationPartner(for: entry) == (tablet ? ["partner"] : []))
        #expect(model.iPadRecommendationRevision == (tablet ? 1 : 0))
        await model.finishForShutdown()
        #expect(try Data(contentsOf: url) == data)
    }
#endif

@Test func recommendationMasterSignalSurvivesIdleDrainsAndIgnoresHeadphoneCue() throws {
    let core = try SampleTransport()
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.2, count: 24_000), sampleRate: 48_000)
    let a = try core.load(asset, deck: .a, grid: nil, synced: false)
    let b = try core.load(asset, deck: .b, grid: nil, synced: false)
    try core.setMixer(.crossfader, value: 0)
    try core.setMixer(.cue, value: 1, deck: .b)
    _ = core.renderOffline(frames: 512)
    try core.play(deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    let audible = core.renderBusesOffline(frames: 512)
    #expect(audible.cueLeft.contains { $0 > 0.01 })
    core.processControlsWhileIdle()
    let left = try #require(core.snapshot())
    #expect(PerformanceRecommendationHistory.isOnMaster(left.a, after: 0))
    #expect(!PerformanceRecommendationHistory.isOnMaster(left.b, after: 0))
    #expect(left.centredPairedFrames == 0)

    try core.setMixer(.crossfader, value: 0.5)
    core.processControlsWhileIdle()
    let beforeRender = try #require(core.snapshot())
    #expect(!PerformanceRecommendationHistory.isOnMaster(beforeRender.b, after: 0))
    _ = core.renderOffline(frames: 512)
    let centred = try #require(core.snapshot())
    #expect(PerformanceRecommendationHistory.isOnMaster(centred.b, after: left.outputFrame))
    let baseline = try #require(centred.centredPairedFrames)
    _ = core.renderOffline(frames: 1_024)
    #expect(core.snapshot()?.centredPairedFrames == baseline + 1_024)

    try core.setMixer(.crossfader, value: 0.25)
    _ = core.renderOffline(frames: 512)
    let atBoundary = try #require(core.snapshot()?.centredPairedFrames)
    _ = core.renderOffline(frames: 1_024)
    #expect(core.snapshot()?.centredPairedFrames == atBoundary)

    try core.setMixer(.master, value: 0)
    _ = core.renderOffline(frames: 512)
    let silentBoundary = try #require(core.snapshot()?.outputFrame)
    _ = core.renderOffline(frames: 1_024)
    let silent = try #require(core.snapshot())
    #expect(!PerformanceRecommendationHistory.isOnMaster(silent.a, after: silentBoundary))
    #expect(!PerformanceRecommendationHistory.isOnMaster(silent.b, after: silentBoundary))
}

@Test func recommendationHistoryResumesOnlyTheSamePerformance() throws {
    let start = Date(timeIntervalSince1970: 1_000)
    let old = PerformanceRecommendationHistory(startedAt: start, identities: ["first"])
    let data = try JSONEncoder().encode(old)
    #expect(PerformanceRecommendationHistory.restore(data, for: start).identities == ["first"])
    #expect(PerformanceRecommendationHistory.restore(data, for: nil).identities.isEmpty)
    #expect(PerformanceRecommendationHistory.restore(data, for: start.addingTimeInterval(1)).identities.isEmpty)
}

@Test func ipadRecommendationMixRequiresSustainedCentredPlayback() throws {
    var history = IPadRecommendationHistory()
    let now = Date(timeIntervalSince1970: 1_000)
    _ = history.observeLoad(.a, generation: 1, identities: ["seed"], now: now)
    _ = history.observeLoad(.b, generation: 2, identities: ["partner"], now: now)
    func mix(_ centredFrames: UInt64, playing: Bool = true) -> Bool {
        history.observeMix(starts: playing ? (0, 0) : nil, centredPairedFrames: centredFrames, sampleRate: 100)
    }
    #expect(!mix(0))
    #expect(!mix(1_900))
    #expect(!mix(1_900))
    #expect(!mix(1_900, playing: false))
    #expect(!mix(1_900))
    #expect(!mix(3_899))
    #expect(mix(3_900))
    #expect(!mix(4_000))
    let saved = try JSONDecoder().decode([IPadRecommendationHistory.Mix].self, from: JSONEncoder().encode(history.mixes))
    var restored = IPadRecommendationHistory()
    restored.restore(saved)
    #expect(restored.partner(for: ["seed"]) == ["partner"])
    #expect(restored.partner(for: ["partner"]) == ["seed"])
}

@Test func ipadRecommendationRecencyRequiresMasterAndUsesLoadTime() {
    var history = IPadRecommendationHistory()
    let load = Date(timeIntervalSince1970: 1_000)
    let startedPreview = history.observeLoad(.b, generation: 1, identities: ["preview"], now: load)
    let replacedPreview = history.observeLoad(.b, generation: 2, identities: ["mixed", "native"], now: load)
    #expect(!startedPreview)
    #expect(!replacedPreview)
    history.markHeard(.b, generation: 2)
    let replacedMixed = history.observeLoad(.b, generation: 3, identities: ["next"], now: load.addingTimeInterval(60))
    #expect(replacedMixed)
    #expect(history.recentLoads == ["mixed": load, "native": load])
    history.endPerformance()
    #expect(history.recentLoads.isEmpty)
}

@Test func ipadRecommendationMixRestoresBothPairsAndPrefersTheNewestPartner() throws {
    var history = IPadRecommendationHistory()
    let loadTime = Date(timeIntervalSince1970: 1_000)
    let sampleRate = 48_000.0
    let requiredFrames: UInt64 = 960_000
    _ = history.observeLoad(.a, generation: 1, identities: ["seed"], now: loadTime)
    _ = history.observeLoad(.b, generation: 2, identities: ["first"], now: loadTime)

    func observe(_ starts: (UInt64, UInt64)?, _ frames: UInt64) -> Bool {
        history.observeMix(starts: starts, centredPairedFrames: frames, sampleRate: sampleRate)
    }

    #expect(!observe((0, 0), 0))
    #expect(!observe((0, 0), requiredFrames - 1))
    #expect(observe((0, 0), requiredFrames))
    #expect(history.partner(for: ["seed"]) == ["first"])

    _ = history.observeLoad(.b, generation: 3, identities: ["replacement"], now: loadTime.addingTimeInterval(21))
    #expect(!observe((0, 1), requiredFrames))
    #expect(!observe(nil, requiredFrames + 100))
    #expect(!observe((0, 2), requiredFrames + 100))
    #expect(!observe((0, 2), 2 * requiredFrames + 99))
    #expect(observe((0, 2), 2 * requiredFrames + 100))

    let saved = try JSONEncoder().encode(history.mixes)
    var restored = IPadRecommendationHistory()
    restored.restore(try JSONDecoder().decode([IPadRecommendationHistory.Mix].self, from: saved))
    #expect(restored.mixes.count == 2)
    #expect(restored.partner(for: ["seed"]) == ["replacement"])
    #expect(restored.partner(for: ["replacement"]) == ["seed"])
    #expect(restored.partner(for: ["first"]) == ["seed"])
}

@Test func offlineFidelityHistoryTimerOverlap() {
    var history = IPadRecommendationHistory()
    let now = Date(timeIntervalSince1970: 1_000)
    _ = history.observeLoad(.a, generation: 1, identities: ["101"], now: now)
    _ = history.observeLoad(.b, generation: 2, identities: ["202"], now: now)
    let rate = 44_100.0
    let framesPerTick: UInt64 = 1_470
    let initial = history.observeMix(starts: (0, 0), centredPairedFrames: 0, sampleRate: rate)
    #expect(!initial)
    for tick in 1..<600 {
        let learned = history.observeMix(starts: (0, 0), centredPairedFrames: UInt64(tick) * framesPerTick,
                                         sampleRate: rate)
        #expect(!learned)
    }
    let learnedAtTwentySeconds = history.observeMix(starts: (0, 0), centredPairedFrames: 600 * framesPerTick,
                                                       sampleRate: rate)
    #expect(learnedAtTwentySeconds)
    #expect(history.partner(for: ["101"]) == ["202"])
    #expect(history.partner(for: ["202"]) == ["101"])
}
