import Foundation
import Testing

@testable import TDJCore

@Test func externalLibrarySyncStoreReloadsCommonStateAndRetainsClears() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try ExternalLibrarySyncStore(root: root)
    let track = ExternalLibraryTrackSnapshot(
        identity: .init(libraryID: "library", nativeID: "track-1"),
        mediaIdentity: .value("media-1"), key: .cleared)
    let common = ExternalLibrarySnapshot(
        kind: .rekordbox, libraryID: "library", sourceRevision: "external-r1", tracks: [track], playlists: [])
    let state = ExternalLibrarySyncState(
        kind: .rekordbox, libraryID: "library", commonSnapshot: common,
        localRevision: "local-r1", externalRevision: "external-r1")

    try store.save(state)
    let loaded = try store.load(kind: .rekordbox, libraryID: "library")
    let reloaded = try #require(loaded)

    #expect(reloaded == state)
    #expect(reloaded.commonSnapshot.tracks.first?.key == .cleared)
}

@Test func externalLibrarySyncStoreUsesStableLibraryScopedLocation() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try ExternalLibrarySyncStore(root: root)
    let snapshot = ExternalLibrarySnapshot(
        kind: .serato, libraryID: "../unsafe/library", sourceRevision: "r1", tracks: [], playlists: [])
    let state = ExternalLibrarySyncState(
        kind: .serato, libraryID: snapshot.libraryID, commonSnapshot: snapshot,
        localRevision: "l1", externalRevision: "r1")

    try store.save(state)

    #expect(try store.load(kind: .serato, libraryID: snapshot.libraryID) == state)
    #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).count == 1)
}
