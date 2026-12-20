import Foundation
import Testing

@testable import TDJCore

/// Replay saved payloads against local copies. Do not read media or contact CloudKit.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_POOL_AUDIT_FIXTURE"] != nil))
func sharedCatalogueReplay() throws {
    let path = try #require(ProcessInfo.processInfo.environment["TDJ_POOL_AUDIT_FIXTURE"])
    let root = URL(fileURLWithPath: path)
    func read<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: Data(contentsOf: root.appendingPathComponent(name)))
    }
    let tracks = try read("library.json", as: LibrarySnapshot.self).tracks
    let catalog = try read("catalog.json", as: MusicLibraryCatalog.self)
    let issues = try read("stored.json", as: [String: [String]].self)
    let available = Set(try FileManager.default.contentsOfDirectory(atPath: path))
    var start = 0, pages = 0, rhythm = 0, structures = 0, cues = 0, entries = 0, combined = 0
    let allDownloads = ProcessInfo.processInfo.environment["TDJ_POOL_ALL_DOWNLOADS"] == "1"
    let sources = allDownloads ? Set(catalog.items.lazy.filter(\.isOnDevice).map(\.id))
                               : Set(catalog.playlists.flatMap(\.itemIDs))
    var accepted = Set<String>()
    var pendingPreparation = 0, pendingBars = 0, missingGrid = 0, missingKey = 0, changedGrid = 0
    var timingReady = 0
    repeat {
        let page = SharedAnalysisCatalogue.page(tracks: tracks, catalog: catalog, excluding: [], start: start,
                                                includeOtherDownloads: allDownloads) {
            issues[$0.id]?.contains("structureOrCues") == false ? .current : .missing
        }
        try #require(page.nextIndex == 0 || page.nextIndex > start)
        try #require(page.names.count <= SharedAnalysisCatalogue.batchSize)
        var replies: [String: Data] = [:]
        var updated = [String: Track]()
        for name in page.names where available.contains(name + ".payload") {
            let data = try Data(contentsOf: root.appendingPathComponent(name + ".payload"))
            replies[name] = data
            for track in page.rhythm[name] ?? [] {
                let deep = try #require(SharedAnalysisCatalogue.decode(data, matching: track))
                let revised = try track.adoptingDeepAnalysis(deep)
                try #require(revised.analysis.deepBeatAnalysis == deep)
                try #require(deep.coveredFrames == track.analysis.frameCount)
                if track.preparation.gridLocked || track.preparation.gridIsManual {
                    try #require(revised.grid == track.grid)
                }
                // A complete rhythm record can still leave the deck waiting for a bar analysis.
                if revised.needsFullPreparationAnalysis { pendingPreparation += 1 }
                if revised.needsAutomaticBarAnalysis { pendingBars += 1 }
                if revised.grid == nil { missingGrid += 1 }
                if revised.key == nil { missingKey += 1 }
                if revised.grid != track.grid { changedGrid += 1 }
                if !revised.needsFullPreparationAnalysis && revised.grid != nil && revised.key != nil {
                    timingReady += 1
                }
                updated[track.id] = revised
                accepted.insert(name + ".payload")
                rhythm += 1
            }
        }
        for candidate in page.structures {
            let track = updated[candidate.id] ?? candidate
            guard SharedTrackArrangement.lookupNames(for: track.analysis).contains(where: { replies[$0] != nil })
            else { continue }
            let result = try #require(SharedTrackArrangement.resolve(replies, for: track))
            structures += 1
            let slots = SectionCueAllocator.allocate(sections: result.arrangement.sections, existing: [:], alreadyPrepared: false)
            if slots.values.contains(where: { $0.category != .grid && $0.fits(before: Double(track.analysis.frameCount)) }) {
                cues += 1
                if updated[candidate.id] != nil { combined += 1 }
            }
            entries += track.musicLibrarySources?.filter { sources.contains($0.id) }.count ?? 0
        }
        start = page.nextIndex
        pages += 1
    } while start != 0
    print("Pool replay pages=\(pages) rhythm=\(rhythm) structures=\(structures) cues=\(cues) entries=\(entries) combined=\(combined)")
    print("After rhythm adoption tracks=\(rhythm) pendingPreparation=\(pendingPreparation) pendingBars=\(pendingBars) "
        + "missingGrid=\(missingGrid) missingKey=\(missingKey) changedGrid=\(changedGrid) "
        + "preparedWithGridAndKey=\(timingReady)")
    let supplied = available.filter { $0.hasPrefix("deep-v1-") && $0.hasSuffix(".payload") }
    print("Distinct rhythm records applied=\(accepted.count) supplied=\(supplied.count) allDownloads=\(allDownloads)")
    if allDownloads { #expect(accepted == supplied) }
    #expect(structures > 0)
}
