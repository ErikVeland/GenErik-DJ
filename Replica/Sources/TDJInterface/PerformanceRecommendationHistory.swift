import Foundation
import TDJCore

struct PerformanceRecommendationHistory: Sendable, Codable {
    static let filename = "performance-recommendations.json"
    var startedAt: Date?
    var identities: Set<String> = []

    static func restore(_ data: Data?, for startedAt: Date?) -> Self {
        guard let startedAt, let data,
            let saved = try? JSONDecoder().decode(Self.self, from: data), saved.startedAt == startedAt
        else { return .init(startedAt: startedAt) }
        return saved
    }

    static func isOnMaster(_ state: DeckPlaybackSnapshot, after boundary: UInt64) -> Bool {
        state.phase == .playing && !state.touchActive
            && (state.lastMasterAudioFrame ?? 0) > max(boundary, state.lastStartOutputFrame)
    }
}

struct IPadRecommendationHistory {
    static let filename = "ipad-recommendation-pairs.json"
    private static let retainedMixes = 250

    struct Mix: Codable, Sendable {
        let first: Set<String>
        let second: Set<String>
    }

    private struct Load {
        let generation: UInt64
        let identities: Set<String>
        let loadedAt: Date
        var reachedMaster = false
    }

    private struct MixProgress {
        let startA: UInt64
        let startB: UInt64
        let initialCentredFrames: UInt64
    }

    private var loads: [DeckID: Load] = [:]
    private var progress: MixProgress?
    private var learnedThisLoad = false
    private(set) var mixes: [Mix] = []
    private(set) var recentLoads: [String: Date] = [:]

    mutating func restore(_ saved: [Mix]) {
        mixes = Array((saved + mixes).suffix(Self.retainedMixes))
    }

    func partner(for seed: Set<String>) -> Set<String> {
        for mix in mixes.reversed() {
            if !seed.isDisjoint(with: mix.first) { return mix.second }
            if !seed.isDisjoint(with: mix.second) { return mix.first }
        }
        return []
    }

    mutating func observeLoad(
        _ deck: DeckID, generation: UInt64?, identities: @autoclosure () -> Set<String>, now: @autoclosure () -> Date
    ) -> Bool {
        let previous = loads[deck]
        guard previous?.generation != generation else { return false }
        let time = now()
        loads[deck] = generation.map { Load(generation: $0, identities: identities(), loadedAt: time) }
        if deck == .a || deck == .b {
            progress = nil
            learnedThisLoad = false
        }
        let cutoff = time.addingTimeInterval(-BrowserRecommendations.recentPlayWindow)
        guard let previous, previous.reachedMaster, previous.loadedAt > cutoff else { return false }
        recentLoads = recentLoads.filter { $0.value > cutoff }
        for id in previous.identities {
            recentLoads[id] = max(recentLoads[id] ?? previous.loadedAt, previous.loadedAt)
        }
        return true
    }

    func needsMasterCheck(_ deck: DeckID, generation: UInt64) -> Bool {
        guard let load = loads[deck], load.generation == generation else { return false }
        return !load.reachedMaster
    }

    mutating func markHeard(_ deck: DeckID, generation: UInt64) {
        if needsMasterCheck(deck, generation: generation) { loads[deck]?.reachedMaster = true }
    }

    mutating func endPerformance() {
        recentLoads.removeAll()
        for deck in DeckID.allCases { loads[deck]?.reachedMaster = false }
        progress = nil
    }

    mutating func observeMix(
        starts: (UInt64, UInt64)?, centredPairedFrames: UInt64, sampleRate: Double
    ) -> Bool {
        guard let starts, !learnedThisLoad else {
            progress = nil
            return false
        }
        guard let previous = progress, previous.startA == starts.0, previous.startB == starts.1,
            previous.initialCentredFrames <= centredPairedFrames
        else {
            progress = .init(startA: starts.0, startB: starts.1, initialCentredFrames: centredPairedFrames)
            return false
        }
        let overlap = centredPairedFrames - previous.initialCentredFrames
        guard sampleRate.isFinite, sampleRate > 0, Double(overlap) >= 20 * sampleRate,
            let first = loads[.a]?.identities, let second = loads[.b]?.identities,
            !first.isEmpty, !second.isEmpty, first.isDisjoint(with: second)
        else { return false }
        mixes.append(.init(first: first, second: second))
        if mixes.count > Self.retainedMixes { mixes.removeFirst() }
        learnedThisLoad = true
        return true
    }
}
