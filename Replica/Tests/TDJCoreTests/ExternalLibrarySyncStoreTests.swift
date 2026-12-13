import Foundation
import Testing

@testable import TDJCore

@Test func externalLibrarySyncStoreReloadsCommonStateAndRetainsClears() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try ExternalLibrarySyncStore(root: root)
    let adaptive = try ExternalLibraryBeatGrid(
        adaptive: .init(anchors: [.init(beat: 0, frame: 0), .init(beat: 1, frame: 24_000)], sampleRate: 48_000))
    let track = ExternalLibraryTrackSnapshot(
        identity: .init(libraryID: "library", nativeID: "track-1"),
        mediaIdentity: .value("media-1"), key: .cleared, beatGrid: .value(adaptive))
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
    #expect(reloaded.commonSnapshot.tracks.first?.beatGrid == .value(adaptive))
    #expect(reloaded.trackLinks.isEmpty)
    let url = try #require(FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).first)
    let legacyObject = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    #expect(legacyObject["trackLinks"] == nil)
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

@Test func externalLibrarySyncStoreDoesNotReplaceANewerCheckpoint() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let firstStore = try ExternalLibrarySyncStore(root: root)
    let secondStore = try ExternalLibrarySyncStore(root: root)
    let common = ExternalLibrarySnapshot(
        kind: .rekordbox, libraryID: "rk:cas", sourceRevision: "common", tracks: [], playlists: [])
    func state(_ revision: String) -> ExternalLibrarySyncState {
        .init(
            kind: common.kind, libraryID: common.libraryID, commonSnapshot: common, localRevision: revision,
            externalRevision: common.sourceRevision)
    }
    let first = state("first")
    let newer = state("newer")
    try firstStore.save(first)
    try secondStore.save(newer, replacing: first)
    #expect(throws: ExternalLibrarySyncStoreError.staleState) {
        try firstStore.save(state("older proposal"), replacing: first)
    }
    #expect(try firstStore.load(kind: common.kind, libraryID: common.libraryID) == newer)
}

@Test func externalLibrarySyncStoreKeepsReviewedLinksScopedAndUnambiguous() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try ExternalLibrarySyncStore(root: root)
    let libraryID = "rk:links"
    let common = ExternalLibrarySnapshot(
        kind: .rekordbox, libraryID: libraryID, sourceRevision: "r1", tracks: [], playlists: [])
    let mediaRevision = ExternalLibraryRevision(data: Data("external audio".utf8))
    let localSHA = ExternalLibraryRevision(data: Data("local audio".utf8)).digest
    func link(
        _ nativeID: String, localID: String, location: String, library: String? = nil, contentSHA: String? = nil
    ) -> ExternalLibraryTrackLink {
        .init(
            identity: .init(libraryID: library ?? libraryID, nativeID: nativeID), trackID: localID,
            contentSHA256: contentSHA ?? localSHA, externalLocation: location, externalMediaRevision: mediaRevision)
    }
    func state(_ links: [ExternalLibraryTrackLink]) -> ExternalLibrarySyncState {
        .init(
            kind: .rekordbox, libraryID: libraryID, commonSnapshot: common, localRevision: "l1",
            externalRevision: "r1", trackLinks: links)
    }
    let first = link("101", localID: "local-one", location: "/Music/One.wav")
    let accepted = state([first, link("202", localID: "local-two", location: "/Music/Two.wav")])
    try store.save(accepted)
    let reopened = try ExternalLibrarySyncStore(root: root)
    #expect(try reopened.load(kind: .rekordbox, libraryID: libraryID) == accepted)
    #expect(try reopened.load(kind: .traktorPro, libraryID: libraryID) == nil)
    #expect(try reopened.load(kind: .rekordbox, libraryID: "rk:other") == nil)

    let invalidLinks = [
        link("101", localID: "local-two", location: "/Music/Two.wav"),
        link("202", localID: "local-one", location: "/Music/Two.wav"),
        link("202", localID: "local-two", location: "/Music/One.wav"),
        link("202", localID: "local-two", location: "/Music/Two.wav", library: "rk:other"),
        link("202", localID: "local-two", location: "/Music/Two.wav", contentSHA: "invalid"),
        link("202", localID: "local-two", location: ""),
    ]
    for invalid in invalidLinks {
        #expect(throws: ExternalLibrarySyncStoreError.invalidState) { try store.save(state([first, invalid])) }
        #expect(try reopened.load(kind: .rekordbox, libraryID: libraryID) == accepted)
    }
}
