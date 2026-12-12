import Foundation
import TDJCore
import Testing

@testable import TDJInterface

private struct LoaderReferenceCase: Codable {
    let start: Double
    let end: Double
    let travel: Double
    let edge: Double?
    var deck: String?
}

@Test func offlineFidelityLoader() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let input = environment["GENERIK_FIDELITY_LOADER_INPUT"],
        let output = environment["GENERIK_FIDELITY_LOADER_OUTPUT"] else { return }
    let inputs = try JSONDecoder().decode([LoaderReferenceCase].self, from: Data(contentsOf: URL(fileURLWithPath: input)))
    let actual = inputs.map { input in
        let height = 128.0
        let start = SurfacePoint(id: 1, x: 0.5, y: 0.5 + input.start / height)
        let end = SurfacePoint(id: 1, x: 0.5, y: 0.5 + input.end / height)
        var loader = LoadSliderGestureSession()
        _ = loader.handle(.init(phase: .began, points: [start], ending: []),
                          height: height, maximumTravel: input.travel, edgeTapThreshold: input.edge,
                          requiresKnobContact: true)
        let deck = loader.handle(.init(phase: .ended, points: [end], ending: [end.id]),
                                 height: height, maximumTravel: input.travel, edgeTapThreshold: input.edge,
                                 requiresKnobContact: true)
        var result = input
        result.deck = deck.map { $0 == .a ? "a" : "b" }
        return result
    }
    try JSONEncoder().encode(actual).write(to: URL(fileURLWithPath: output), options: .atomic)
}

private struct RecommendationCatalogue: Decodable {
    struct Track: Decodable {
        let id: Int
        let bpm: Double?
        let key: Int?
        let duration: Double?

        var entry: LibraryBrowserEntry {
            let identifier = String(id)
            let musicalKey = key.map { MusicalKey(tonic: $0 % 12, mode: $0 < 12 ? .major : .minor) }
            return LibraryBrowserEntry(
                nativeItem: .init(source: .init(platform: .iosMusic, persistentID: identifier), title: identifier,
                                  artist: "", duration: duration ?? 200,
                                  assetURL: URL(string: "ipod-library://item/\(identifier)"), availability: .available),
                hint: .init(bpm: bpm, key: musicalKey, isMix: false))
        }
    }

    struct Scenario: Decodable {
        let name: String
        let recent: [String: Double]?
        let partner: Int?
        let loaded: [Int]?
        let tempo: Double?
    }

    let seed: Track
    let tracks: [Track]
    let scenarios: [Scenario]
}

private struct RecommendationReplay: Encodable {
    struct Match: Encodable {
        let id: Int
        let tempoCompatible: Bool
        let keyCompatible: Bool
    }

    let scenario: String
    let result: [Match]
}

@Test func offlineFidelityRecommendations() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let input = environment["GENERIK_FIDELITY_RECOMMENDATIONS_INPUT"],
        let output = environment["GENERIK_FIDELITY_RECOMMENDATIONS_OUTPUT"] else { return }
    let catalogue = try JSONDecoder().decode(
        RecommendationCatalogue.self, from: Data(contentsOf: URL(fileURLWithPath: input)))
    let tracks = [catalogue.seed] + catalogue.tracks
    let entries = tracks.map(\.entry)
    let entryID = Dictionary(uniqueKeysWithValues: zip(tracks, entries).map { ($0.id, $1.id) })
    let trackID = Dictionary(uniqueKeysWithValues: entryID.map { ($0.value, $0.key) })
    let now = Date(timeIntervalSince1970: 100_000)
    let encoder = JSONEncoder()
    let rows = try catalogue.scenarios.map { state in
        let recentLoads: [String: Date] = Dictionary(uniqueKeysWithValues: (state.recent ?? [:]).compactMap { record in
            guard let number = Int(record.key), let id = entryID[number] else { return nil }
            return (id, now.addingTimeInterval(-record.value))
        })
        let matches = BrowserRecommendations.iPadMatches(
            for: catalogue.seed.entry, in: entries, loaded: Set((state.loaded ?? []).compactMap { entryID[$0] }),
            partner: Set(state.partner.flatMap { entryID[$0] }.map { [$0] } ?? []), recentLoads: recentLoads,
            now: now, mediaDirectory: FileManager.default.temporaryDirectory, nativeCatalogIsCurrent: true,
            performanceTempo: state.tempo, limit: entries.count)
        #expect(matches.count >= 10)
        let result = try matches.map { match in
            try RecommendationReplay.Match(id: #require(trackID[match.id]), tempoCompatible: match.tempoCompatible,
                                           keyCompatible: match.keyCompatible)
        }
        return try String(decoding: encoder.encode(RecommendationReplay(scenario: state.name, result: result)), as: UTF8.self)
    }
    try (rows.joined(separator: "\n") + "\n").write(to: URL(fileURLWithPath: output), atomically: true, encoding: .utf8)
}
