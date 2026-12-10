import Foundation
import Testing

@testable import TDJCore

@Test func externalFieldStateDistinguishesUnknownClearAndValue() {
    let unknown: ExternalFieldState<String> = .unknown
    let cleared: ExternalFieldState<String> = .cleared
    let value: ExternalFieldState<String> = .value("8A")

    #expect(unknown != cleared)
    #expect(cleared != value)
    #expect(value == .value("8A"))
}

@Test func externalTrackIdentityIncludesLibraryAndNativeID() {
    let original = ExternalTrackIdentity(libraryID: "rekordbox:main", nativeID: "track-42")

    #expect(original == ExternalTrackIdentity(libraryID: "rekordbox:main", nativeID: "track-42"))
    #expect(original != ExternalTrackIdentity(libraryID: "rekordbox:backup", nativeID: "track-42"))
    #expect(original != ExternalTrackIdentity(libraryID: "rekordbox:main", nativeID: "track-43"))
}

@Test func externalLibrarySnapshotRetainsDuplicateTrackIdentities() {
    let identity = ExternalTrackIdentity(libraryID: "rekordbox:main", nativeID: "track-42")
    let track = ExternalLibraryTrackSnapshot(identity: identity)
    let snapshot = ExternalLibrarySnapshot(
        kind: .rekordbox, libraryID: "rekordbox:main", sourceRevision: "revision-1",
        tracks: [track, track], playlists: [])

    #expect(snapshot.tracks.count == 2)
    #expect(snapshot.tracks.map(\.identity) == [identity, identity])
}
