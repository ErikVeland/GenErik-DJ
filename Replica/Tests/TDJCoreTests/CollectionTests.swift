import Foundation
import Testing

@testable import TDJCore

@Test func collectionPlaylistsRetainOrderAvoidDuplicatesAndSurviveRestart() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    var collection = CollectionPlaylists()
    try collection.add(trackIDs: ["b", "a", "b"], name: "  Opening set  ")
    let id = try #require(collection.playlists.first?.id)
    try collection.add(trackIDs: ["a", "c"], to: id)
    try collection.save(to: url)
    let restored = try CollectionPlaylists.load(from: url)
    #expect(restored.playlists.first?.name == "Opening set")
    #expect(restored.playlists.first?.trackIDs == ["b", "a", "c"])
    #expect(restored == collection)
    #expect(throws: CoreError.self) { try collection.add(trackIDs: [], name: "   ") }
    #expect(collection == restored)
    try Data("broken".utf8).write(to: url)
    #expect(throws: (any Error).self) { try CollectionPlaylists.load(from: url) }
    #expect(try String(contentsOf: url, encoding: .utf8) == "broken")
}

@Test func collectionPlaylistsKeepReviewedOrderAndFolderIdentityAfterRestart() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    var collection = CollectionPlaylists()
    let root = try collection.addFolder(named: "  Live  ")
    let child = try collection.addFolder(named: "After hours", parentFolderID: root)
    try collection.add(trackIDs: ["a", "b"], name: "Opening")
    try collection.add(trackIDs: ["c"], name: "Control")
    let reviewed = collection.playlists[0]
    let control = collection.playlists[1]

    try collection.applyReviewedPlaylist(reviewed, trackIDs: ["b", "a", "b"], parentFolderID: child)
    #expect(throws: CoreError.staleContext) {
        try collection.applyReviewedPlaylist(reviewed, trackIDs: [], parentFolderID: nil)
    }
    try collection.add(trackIDs: ["b", "d", "d"], to: reviewed.id)
    try collection.save(to: url)
    var restored = try CollectionPlaylists.load(from: url)
    #expect(restored == collection)
    #expect(restored.playlists[0].id == reviewed.id)
    #expect(restored.playlists[0].name == "Opening")
    #expect(restored.playlists[0].trackIDs == ["b", "a", "b", "d"])
    #expect(restored.playlists[0].parentFolderID == child && restored.playlists[1] == control)

    let current = restored.playlists[0]
    #expect(throws: CoreError.self) {
        try restored.applyReviewedPlaylist(current, trackIDs: ["a"], parentFolderID: UUID())
    }
    #expect(restored == collection)
    try restored.applyReviewedPlaylist(current, trackIDs: [], parentFolderID: nil)
    #expect(restored.playlists[0].id == current.id && restored.playlists[0].parentFolderID == nil)
    #expect(restored.playlists[0].trackIDs.isEmpty)
}

@Test func collectionPlaylistsLoadLegacyRootListsAndRejectFolderCycles() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let playlist = UUID()
    let first = UUID()
    let second = UUID()
    let legacy = """
        {"playlists":[{"id":"\(playlist)","name":"Original","trackIDs":["a"]}]}
        """
    try Data(legacy.utf8).write(to: url)
    let restored = try CollectionPlaylists.load(from: url)
    #expect(restored.playlists.first?.id == playlist)
    #expect(restored.playlists.first?.parentFolderID == nil && restored.folders.isEmpty)

    let cycle = """
        {"playlists":[],"folders":[
          {"id":"\(first)","name":"One","parentFolderID":"\(second)"},
          {"id":"\(second)","name":"Two","parentFolderID":"\(first)"}
        ]}
        """
    try Data(cycle.utf8).write(to: url)
    #expect(throws: CoreError.self) { try CollectionPlaylists.load(from: url) }
    #expect(try String(contentsOf: url, encoding: .utf8) == cycle)
}
