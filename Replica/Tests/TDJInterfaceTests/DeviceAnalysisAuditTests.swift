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
