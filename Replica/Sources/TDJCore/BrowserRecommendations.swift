import Foundation

/// Detail-pane recommendations: songs near the selected tempo with a compatible key.
/// Works on browser entries, so collection and first-minute values count before full preparation.
public enum BrowserRecommendations {
    public struct Match: Sendable, Identifiable {
        public let entry: LibraryBrowserEntry
        public let tempoCompatible: Bool
        public let keyCompatible: Bool
        public var id: String { entry.id }
    }
    /// Same Open Key number, or a neighbour number in the same mode, or the relative key.
    public static func keysCompatible(_ a: MusicalKey, _ b: MusicalKey) -> Bool {
        let na = openKeyNumber(a)
        let nb = openKeyNumber(b)
        if na == nb { return true }
        guard a.mode == b.mode else { return false }
        let distance = abs(na - nb)
        return distance == 1 || distance == 11
    }
    static func openKeyNumber(_ key: MusicalKey) -> Int {
        let relativeMajor = key.mode == .major ? key.tonic : (key.tonic + 3) % 12
        return (relativeMajor * 7) % 12 + 1
    }
    /// Tempo within the tolerance, also at half or double time.
    public static func temposCompatible(_ a: Double, _ b: Double, tolerance: Double = 0.06) -> Bool {
        guard a > 0, b > 0, a.isFinite, b.isFinite else { return false }
        return [b, b * 2, b / 2].contains { abs($0 - a) / a <= tolerance }
    }
    public static func excludes(_ entry: LibraryBrowserEntry, identities: Set<String>) -> Bool {
        if identities.isEmpty { return false }
        if identities.contains(entry.id) || identities.contains(entry.membershipID) { return true }
        if let native = entry.nativeItem, identities.contains(native.id) { return true }
        if let track = entry.track {
            if identities.contains(track.id) { return true }
            if track.musicLibrarySources?.contains(where: { identities.contains($0.id) }) == true { return true }
        }
        return false
    }

    package static let recentPlayWindow: TimeInterval = 30 * 60
    package static let newDownloadWindow: TimeInterval = 7 * 86_400

    package static func identities(of entry: LibraryBrowserEntry) -> [String] {
        var identities = [entry.id, entry.membershipID]
        if let id = entry.nativeItem?.id { identities.append(id) }
        if let track = entry.track {
            identities.append(track.id)
            identities.append(contentsOf: track.musicLibrarySources?.map(\.id) ?? [])
        }
        return identities
    }

    package static func iPadMatches(
        for selected: LibraryBrowserEntry, in entries: [LibraryBrowserEntry], excluding loaded: Set<String>,
        partner: Set<String>, recentLoads: [String: Date], deviceAdditions: [String: Date] = [:], now: Date, limit: Int = 12
    ) -> [Match] {
        let skip = loaded.union(identities(of: selected))
        let tempo = selected.bpm.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        var scores: [(match: Match, score: Double)] = []
        for entry in entries {
            if Task.isCancelled { return [] }
            let ids = identities(of: entry)
            guard skip.isDisjoint(with: ids) else { continue }
            let key = selected.key.flatMap { reference in entry.key.map { (reference, $0) } }
            let keyOK = key.map { keysCompatible($0.0, $0.1) } ?? false
            var tempoScore = 0.0
            var tempoOK = false
            if let tempo {
                guard let bpm = entry.bpm, bpm.isFinite, bpm > 0 else { continue }
                let distance = abs(bpm - tempo)
                guard entries.count < 1_000 || distance < 15 else { continue }
                tempoScore = 1.5 * (5 - distance)
                tempoOK = distance < 3
            } else if !keyOK {
                continue
            }
            let loadedAt = recentLoads.isEmpty ? nil : ids.compactMap { recentLoads[$0] }.max()
            let recentPenalty = loadedAt.map {
                let age = max(0, now.timeIntervalSince($0))
                return 100 * max(0, 1 - age / recentPlayWindow)
            } ?? 0
            let pairBonus = partner.isDisjoint(with: ids) ? 0.0 : 10.0
            let harmonicScore = key.map { iPadKeyScore($0.0, $0.1) } ?? 0
            let downloadedAt = deviceAdditions.isEmpty ? nil : ids.compactMap { deviceAdditions[$0] }.max()
            let downloadBonus = downloadedAt.map {
                let age = max(0, now.timeIntervalSince($0))
                return 4 * max(0, 1 - age / newDownloadWindow)
            } ?? 0
            scores.append((Match(entry: entry, tempoCompatible: tempoOK, keyCompatible: keyOK),
                           tempoScore + harmonicScore + pairBonus + downloadBonus - recentPenalty))
        }
        return scores.sorted { $0.score > $1.score }.prefix(limit).map(\.match)
    }

    private static func iPadKeyScore(_ reference: MusicalKey, _ candidate: MusicalKey) -> Double {
        if reference == candidate { return 6 }
        let distance = abs(openKeyNumber(reference) - openKeyNumber(candidate))
        if distance == 0 { return 5 }
        if distance == 1 { return reference.mode == candidate.mode ? 4 : 3 }
        return -2
    }

    /// Tempo within ±6 % (half and double time allowed), ranked compatible key first. A seed without
    /// a tempo falls back to key matches. Loaded tracks and the seed itself are excluded.
    public static func matches(
        for selected: LibraryBrowserEntry, in entries: [LibraryBrowserEntry], excluding excluded: Set<String> = [],
        limit: Int = 12
    ) -> [Match] {
        var results: [(Match, Double)] = []
        let skip = excluded.union([selected.id]).union(selected.track.map { [$0.id] } ?? []).union(
            selected.nativeItem.map { [$0.id] } ?? [])
        for entry in entries where !excludes(entry, identities: skip) {
            let keyOK = selected.key.flatMap { a in entry.key.map { keysCompatible(a, $0) } } ?? false
            if let bpm = selected.bpm {
                guard let other = entry.bpm, temposCompatible(bpm, other) else { continue }
                let distance = min(abs(other - bpm), abs(other * 2 - bpm), abs(other / 2 - bpm)) / bpm
                results.append(
                    (Match(entry: entry, tempoCompatible: true, keyCompatible: keyOK), distance + (keyOK ? 0 : 1)))
            } else if keyOK {
                results.append((Match(entry: entry, tempoCompatible: false, keyCompatible: true), 0))
            }
            if results.count > limit * 40 { break }
        }
        return results.sorted { $0.1 < $1.1 }.prefix(limit).map(\.0)
    }
}
