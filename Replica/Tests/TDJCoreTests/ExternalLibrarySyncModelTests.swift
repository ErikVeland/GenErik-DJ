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

@Test func externalLibraryMemoryMarksKeepLegacySnapshotsReadable() throws {
    let bytes = Data(
        #"{"beatGrid":{"unknown":{}},"cues":{"unknown":{}},"identity":{"libraryID":"rk","nativeID":"1"},"key":{"unknown":{}},"mediaIdentity":{"unknown":{}}}"#
            .utf8)
    var track = try JSONDecoder().decode(ExternalLibraryTrackSnapshot.self, from: bytes)
    #expect(track.memoryMarks == .unknown)
    #expect(try JSONEncoder.sorted.encode(track) == bytes)
    let cue = PerformanceCue(frame: 12_000, kind: .cue, sectionName: "First")
    track.memoryMarks = .value([cue, cue, .init(frame: 48_000, loopEnd: 96_000, kind: .loop)])
    #expect(
        try JSONDecoder().decode(ExternalLibraryTrackSnapshot.self, from: JSONEncoder.sorted.encode(track)) == track)
    var fields = ExternalLibraryWriteFields()
    #expect(fields.isEmpty)
    fields.memoryMarks = .cleared
    #expect(!fields.isEmpty)
    #expect(
        try JSONDecoder().decode(ExternalLibraryWriteFields.self, from: JSONEncoder.sorted.encode(fields)) == fields)
}

@Test func externalBeatGridReadsAndReencodesTheLegacyFixedState() throws {
    let fixed = try BeatGrid(bpm: 123, anchorFrame: 12_000, sampleRate: 48_000, downbeatOffset: 2)
    let original = try JSONEncoder.sorted.encode(ExternalFieldState<BeatGrid>.value(fixed))
    let state = try JSONDecoder().decode(ExternalFieldState<ExternalLibraryBeatGrid>.self, from: original)

    #expect(state == .value(ExternalLibraryBeatGrid(fixed: fixed)))
    #expect(try JSONEncoder.sorted.encode(state) == original)
}

@Test func externalBeatGridRoundTripsAdaptiveAnchorsAndRejectsAnInvalidMap() throws {
    let map = BeatGridMap(
        anchors: [.init(beat: 0, frame: 12_000), .init(beat: 4, frame: 108_000), .init(beat: 8, frame: 198_000)],
        sampleRate: 48_000, downbeatOffset: 2)
    let value = try ExternalLibraryBeatGrid(adaptive: map, frameCount: 200_000)
    let state = ExternalFieldState<ExternalLibraryBeatGrid>.value(value)
    let bytes = try JSONEncoder.sorted.encode(state)

    #expect(value.timing == .adaptive(map))
    #expect(try JSONDecoder().decode(ExternalFieldState<ExternalLibraryBeatGrid>.self, from: bytes) == state)
    #expect(throws: CoreError.invalidGrid) {
        _ = try ExternalLibraryBeatGrid(adaptive: map, frameCount: 198_000)
    }
    let invalid = Data(
        #"{"adaptive":{"sampleRate":48000,"downbeatOffset":0,"anchors":[{"beat":0,"frame":0},{"beat":0,"frame":48000}]}}"#
            .utf8)
    #expect(throws: CoreError.invalidGrid) {
        _ = try JSONDecoder().decode(ExternalLibraryBeatGrid.self, from: invalid)
    }
}
