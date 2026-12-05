import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@Test func recommendationMasterSignalIgnoresCueOnlyOrSilentDecks() {
    func onMaster(_ phase: PlaybackPhase = .playing, touching: Bool = false, advanced: Bool = true,
                  peak: Double = 0.4, volume: Double = 1, cross: Double = 0.5, master: Double = 1,
                  assignment: CrossfaderAssignment? = .left) -> Bool {
        PerformanceRecommendationHistory.isOnMaster(
            phase: phase, touching: touching, forwardRender: advanced, peak: peak, volume: volume,
            assignment: assignment, crossfader: cross, master: master)
    }
    #expect(onMaster())
    #expect(onMaster(cross: 1, assignment: .through))
    #expect(!onMaster(.queued))
    #expect(!onMaster(.ready))
    #expect(!onMaster(.paused))
    #expect(!onMaster(touching: true))
    #expect(!onMaster(advanced: false))
    #expect(!onMaster(peak: 0))
    #expect(!onMaster(volume: 0))
    #expect(!onMaster(cross: 1))
    #expect(!onMaster(cross: 0, assignment: .right))
    #expect(!onMaster(master: 0))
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
    func mix(_ frame: UInt64, crossfader: Double = 0.5, playing: Bool = true) -> Bool {
        history.observeMix(starts: playing ? (0, 0) : nil, outputFrame: frame, sampleRate: 100, crossfader: crossfader)
    }
    #expect(!mix(0))
    #expect(!mix(1_900))
    #expect(!mix(2_000, crossfader: 0.75))
    #expect(!mix(2_300, crossfader: 1))
    #expect(!mix(2_400))
    #expect(!mix(2_450, playing: false))
    #expect(!mix(2_500))
    #expect(!mix(4_499))
    #expect(mix(4_500))
    #expect(!mix(4_600))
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
