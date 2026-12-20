import Foundation
import Testing
@testable import TDJCore
@testable import TDJInterface

@Test func auditDeviceAnalysisCopy() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "10"),
        title: "Track", artist: "Artist", album: "", assetURL: URL(string: "ipod-library://item/item.mp3?id=10"),
        availability: .available)
    let names = ["H&D 00 Floor Run", "FNAF 00 Floor Run", "FNAF Priority Requests", "Other"]
    let catalog = MusicLibraryCatalog(items: [item], playlists: names.map {
        MusicLibraryPlaylist(id: $0, name: $0, itemIDs: [item.id])
    })
    #expect(DeviceAnalysisAudit.crateMembers(catalog)[item.id] == Array(names.prefix(3)))
    let output = root.appendingPathComponent("audit")
    let offline = MusicLibraryItem(source: item.source, title: item.title, artist: item.artist,
        album: "", assetURL: nil, availability: .notDownloaded)
    try await DeviceAnalysisAudit.run(root: root, catalog: .init(items: [offline], playlists: []), output: output)
    let data = try Data(contentsOf: output.appendingPathComponent("catalog.json"))
    let rows = try #require(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    #expect(rows.first?["issues"] as? [String] == ["unregistered", "offlineUnavailable"])
    #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("library.json").path))
}

private enum AuditCueCase: CaseIterable {
    case gridOnly, freeSlot, deleted, protectedSlots, manual
}

@Test(arguments: AuditCueCase.allCases) @MainActor
private func auditMatchesInstalledSectionCues(_ scenario: AuditCueCase) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture", contentSHA256: String(repeating: "e", count: 64),
        sampleRate: 44100, frameCount: 441000, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Opening", mediaFilename: "opening.wav", analysis: analysis)
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let sections: [ArrangementSection] = scenario == .gridOnly
        ? [.init(start: 0, end: 441000, role: .intro)]
        : [.init(start: 0, end: 176400, role: .intro), .init(start: 176400, end: 441000, role: .verse)]
    let suggestions = SectionCueAllocator.allocate(sections: sections, existing: [:], alreadyPrepared: false)
    try #require(!suggestions.isEmpty)
    let cache = ArrangementCache(
        version: MusicalStructureAnalyzer.version, content: analysis.contentSHA256,
        configuration: analysis.configurationID, context: .init(track: track),
        arrangement: .init(sections: sections, landmarks: [], musicalEnd: 441000, rhythmicEnd: nil),
        automaticCues: suggestions)
    try cache.write(to: CloudPreparationVault.arrangementURL(root: root, trackID: track.id))

    var performance = PerformancePreparation()
    if scenario == .deleted || scenario == .manual { performance.sectionCueTracks = [track.id] }
    if scenario == .manual { performance.cues[track.id] = [3: .init(frame: 22050)] }
    if scenario == .protectedSlots {
        performance.traktorCueHistory = [track.id: .init(protectedEmptySlots: Set(0..<8))]
    }
    let url = root.appendingPathComponent("performance.json")
    try performance.save(to: url)
    let before = try Data(contentsOf: url)
    let output = root.appendingPathComponent("audit")
    try await DeviceAnalysisAudit.run(root: root, catalog: .init(items: [], playlists: []), output: output)
    #expect(try Data(contentsOf: url) == before)
    let issues = try JSONDecoder().decode([String: [String]].self,
        from: Data(contentsOf: output.appendingPathComponent("stored.json")))
    let flags = try #require(issues[track.id])
    #expect(!flags.contains("structureOrCues"))

    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.loaded[.a] = track.id
    model.synchronizeGridCue(trackID: track.id, grid: try #require(track.grid))
    await model.prepareArrangement(deck: .a)
    let installed = try #require(model.performance.cues[track.id])
    let playable = installed.values.filter { $0.category != .grid && $0.fits(before: Double(analysis.frameCount)) }
    #expect(playable.count == (scenario == .freeSlot || scenario == .manual ? 1 : 0))
    #expect(flags.contains("noActionableCue") == playable.isEmpty)
    await model.finishForShutdown()
}
