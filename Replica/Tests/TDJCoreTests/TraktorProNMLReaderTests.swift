import Foundation
import Testing

@testable import TDJCore

private let proTrackPreparation = """
    <TEMPO BPM="129"/>
    <MUSICAL_KEY VALUE="14"/>
    <CUE_V2 TYPE="4" START="125.5" LEN="0" HOTCUE="-1"><GRID BPM="123.45"/></CUE_V2>
    <CUE_V2 TYPE="0" START="250" LEN="0" HOTCUE="0" NAME="Intro"/>
    <CUE_V2 TYPE="5" START="4000" LEN="1250" HOTCUE="7" NAME="Loop"/>
    <CUE_V2 TYPE="5" START="2000" LEN="500" HOTCUE="-1" DISPL_ORDER="8" NAME="Memory loop"/>
    <CUE_V2 TYPE="0" START="2000" LEN="0" HOTCUE="-1" DISPL_ORDER="5" NAME="Memory cue"/>
    <VENDOR_DATA FLAG="retain"><OTHER>Store untouched</OTHER></VENDOR_DATA>
    """

private func proNML(_ entries: [String], version: String = "20", program: String = "Traktor Pro 4") -> Data {
    Data(
        """
        <NML VERSION="\(version)"><HEAD PROGRAM="\(program)"/>
          <COLLECTION ENTRIES="\(entries.count)">\(entries.joined())</COLLECTION>
          <PLAYLISTS><NODE TYPE="FOLDER" NAME="$ROOT"/></PLAYLISTS>
        </NML>
        """.utf8)
}

private func proEntry(directory: String = "/:Collection/:", audioID: String = "opaque-audio-a", contents: String = "")
    -> String
{
    """
    <ENTRY TITLE="Demo &amp; Track" AUDIO_ID="\(audioID)">
      <LOCATION VOLUME="Fixture" DIR="\(directory)" FILE="track.wav" VOLUMEID="volume-info"/>
      \(contents)
    </ENTRY>
    """
}

private struct TraktorProReaderFixture {
    let document: TraktorProNMLDocument
    let mediaRevision = ExternalLibraryRevision(data: Data("reviewed audio".utf8))
    let state: ExternalLibrarySyncState
    let library: LibrarySnapshot

    init(_ preparation: String = proTrackPreparation) throws {
        let document = try TraktorProNMLDocument.read(proNML([proEntry(contents: preparation)]))
        self.document = document
        let record = try #require(document.records.first)
        let nativeID = try #require(record.nativeID)
        let local = try Track(
            title: "Demo track", mediaFilename: "track.wav",
            analysis: .init(
                implementation: "fixture", configurationID: "fixture", contentSHA256: mediaRevision.digest,
                sampleRate: 48_000, frameCount: 480_000, channelCount: 2, waveformFramesPerBin: 512, waveform: [],
                bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: []))
        var library = LibrarySnapshot()
        library.tracks = [local]
        self.library = library
        let base = ExternalLibrarySnapshot(
            kind: .traktorPro, libraryID: "tp:fixture", sourceRevision: "base", tracks: [], playlists: [])
        state = .init(
            kind: base.kind, libraryID: base.libraryID, commonSnapshot: base, localRevision: "local",
            externalRevision: base.sourceRevision,
            trackLinks: [
                .init(
                    identity: .init(libraryID: base.libraryID, nativeID: nativeID), trackID: local.id,
                    contentSHA256: mediaRevision.digest, externalLocation: record.locationKey,
                    externalMediaRevision: mediaRevision)
            ])
    }

    func reader(completeMarks: Bool = false, verifyMedia: Bool = true) throws -> TraktorProNMLReader {
        try .init(
            state: state, library: library, completeHotCueExport: completeMarks,
            completeMemoryMarkExport: completeMarks
        ) { location in
            verifyMedia && location == document.records.first?.locationKey ? mediaRevision : nil
        }
    }
}

@Test func traktorProNMLReaderMapsVerifiedNumericKeyFixedGridCuesAndSavedLoops() throws {
    let fixture = try TraktorProReaderFixture()
    let result = try fixture.reader(completeMarks: true).read(fixture.document.source)
    #expect(result.kind == .traktorPro)
    #expect(result.sourceRevision == ExternalLibraryRevision(data: fixture.document.source).digest)
    let record = try #require(fixture.document.records.first)
    let track = try #require(result.tracks.first)
    #expect(record.raw.attributes["TITLE"] == "Demo & Track")
    #expect(record.raw.children.last?.children.first?.text == "Store untouched")
    #expect(track.identity.nativeID == record.nativeID)
    #expect(track.mediaIdentity == .value(fixture.mediaRevision.digest))
    #expect(track.key == .value(.init(tonic: 2, mode: .minor)))
    let fixed = try BeatGrid(bpm: 123.45, anchorFrame: 6_024, sampleRate: 48_000)
    #expect(track.beatGrid == .value(.init(fixed: fixed)))
    #expect(
        track.cues
            == .value([
                0: .init(frame: 12_000, kind: .cue, sectionName: "Intro"),
                7: .init(frame: 192_000, loopEnd: 252_000, kind: .loop, sectionName: "Loop"),
            ]))
    #expect(
        track.memoryMarks
            == .value([
                .init(frame: 96_000, kind: .cue, sectionName: "Memory cue"),
                .init(frame: 96_000, loopEnd: 120_000, kind: .loop, sectionName: "Memory loop"),
            ]))
}

@Test func traktorProNMLReaderMapsFlexibleGridAtExactNativeMarkers() throws {
    let fixture = try TraktorProReaderFixture(
        """
        <CUE_V2 TYPE="4" START="3450.000000" LEN="0" HOTCUE="-1"><GRID BPM="90.000000"/></CUE_V2>
        <CUE_V2 TYPE="4" START="250.000000" LEN="0" HOTCUE="-1"><GRID BPM="119.999992"/></CUE_V2>
        <CUE_V2 TYPE="4" START="2250.000000" LEN="0" HOTCUE="-1"><GRID BPM="150.000000"/></CUE_V2>
        """)
    let track = try #require(fixture.reader().read(fixture.document).tracks.first)
    guard case .value(let grid) = track.beatGrid, case .adaptive(let timing) = grid.timing else {
        Issue.record("Expected an adaptive beat grid")
        return
    }
    #expect(
        Array(timing.anchors.prefix(3)) == [
            .init(beat: 0, frame: 12_000), .init(beat: 4, frame: 108_000), .init(beat: 7, frame: 165_600),
        ])
    #expect(timing.downbeatOffset == 0)
    #expect(timing.frame(atBeat: 8) == 197_600)
    #expect(timing.bpm(atFrame: 0) == 120)
    #expect(timing.bpm(atFrame: 108_000) == 150)
    #expect(timing.bpm(atFrame: 250_000) == 90)
}

@Test(arguments: [
    #"START="250" LEN="0"><GRID BPM="150"/>"#,
    #"START="2250.1" LEN="0"><GRID BPM="150"/>"#,
    #"START="2250" LEN="0">"#,
    #"START="2250" LEN="100"><GRID BPM="150"/>"#,
    #"START="2250" LEN="0"><GRID BPM="150" PHASE="2"/>"#,
    #"START="10000" LEN="0"><GRID BPM="150"/>"#,
]) func traktorProNMLReaderLeavesUnverifiedFlexibleGridUnknown(_ marker: String) throws {
    let fixture = try TraktorProReaderFixture(
        """
        <CUE_V2 TYPE="4" START="250" LEN="0" HOTCUE="-1"><GRID BPM="120"/></CUE_V2>
        <CUE_V2 TYPE="4" HOTCUE="-1" \(marker)</CUE_V2>
        """)
    #expect(try fixture.reader().read(fixture.document).tracks.first?.beatGrid == .unknown)
}

@Test func traktorProNMLReaderUsesExactLocationsAndRejectsAmbiguousOrUnsupportedDocuments() throws {
    let first = proEntry(directory: "/:Club/:From A/:")
    let second = proEntry(directory: "/:Club/:From B/:")
    let original = proNML([first, second])
    let document = try TraktorProNMLDocument.read(original)
    #expect(document.source == original)
    #expect(document.summary.version == "20" && document.summary.entryCount == 2)
    #expect(Set(document.records.compactMap(\.nativeID)).count == 2)
    #expect(Set(document.records.map(\.locationKey)).count == 2)
    #expect(throws: TraktorProNMLReadError.ambiguousLocation) {
        try TraktorProNMLDocument.read(
            proNML([first, first.replacingOccurrences(of: "opaque-audio-a", with: "new-id")]))
    }
    #expect(throws: TraktorProNMLReadError.unsupportedCollection) {
        try TraktorProNMLDocument.read(proNML([first], version: "17", program: "Traktor DJ"))
    }
    let ambiguousHeader = String(decoding: original, as: UTF8.self).replacingOccurrences(
        of: "<HEAD PROGRAM=\"Traktor Pro 4\"/>", with: "<HEAD PROGRAM=\"Other\"/><HEAD PROGRAM=\"Traktor Pro 4\"/>")
    #expect(throws: TraktorProNMLReadError.unsupportedCollection) {
        try TraktorProNMLDocument.read(Data(ambiguousHeader.utf8))
    }
    #expect(throws: CoreError.self) { try TraktorPreparationCatalog.read(original) }
}

@Test func traktorProNMLReaderKeepsASlottedGridOutOfHotCueEdits() throws {
    let preparation = proTrackPreparation.replacingOccurrences(
        of: "HOTCUE=\"-1\"><GRID", with: "HOTCUE=\"5\"><GRID")
    let fixture = try TraktorProReaderFixture(preparation)
    let result = try fixture.reader(completeMarks: true).read(fixture.document)
    let track = try #require(result.tracks.first)
    #expect(track.cues == .unknown)
    #expect(track.beatGrid != .unknown)
    #expect(track.memoryMarks != .unknown)
}

private let proPlaylistID = "0123456789abcdef0123456789abcdef"
private let otherProPlaylistID = "abcdef0123456789abcdef0123456789"
private let proTrackPrimaryKey = "Fixture/:Collection/:track.wav"

private func proMembership(_ kind: String, key: String = proTrackPrimaryKey) -> String {
    """
    <ENTRY><PRIMARYKEY TYPE="\(kind)" KEY="\(key)"/></ENTRY>
    """
}

private func proPlaylist(
    _ id: String = proPlaylistID, name: String = "Set", entries: [String], statedCount: Int? = nil
) -> String {
    """
    <NODE TYPE="PLAYLIST" NAME="\(name)"><PLAYLIST UUID="\(id)" TYPE="LIST" ENTRIES="\(statedCount ?? entries.count)">
    \(entries.joined())
    </PLAYLIST></NODE>
    """
}

private func proFolder(_ name: String, _ children: [String]) -> String {
    """
    <NODE TYPE="FOLDER" NAME="\(name)"><SUBNODES COUNT="\(children.count)">\(children.joined())</SUBNODES></NODE>
    """
}

private func proNMLWithPlaylists(_ children: [String], tracks: [String] = [proEntry(contents: proTrackPreparation)])
    -> Data
{
    let original = String(decoding: proNML(tracks), as: UTF8.self)
    return Data(
        original.replacingOccurrences(
            of: #"<PLAYLISTS><NODE TYPE="FOLDER" NAME="$ROOT"/></PLAYLISTS>"#,
            with: "<PLAYLISTS>\(proFolder("$ROOT", children))</PLAYLISTS>"
        ).utf8)
}

private func proPlaylistLinks(_ fixture: TraktorProReaderFixture, _ ids: [String]) -> ExternalLibrarySyncState {
    let state = fixture.state
    let playlists = ids.map {
        ExternalLibraryPlaylistSnapshot(identity: .init(libraryID: state.libraryID, nativeID: $0), name: "Set")
    }
    let common = ExternalLibrarySnapshot(
        kind: state.kind, libraryID: state.libraryID, sourceRevision: state.externalRevision, tracks: [],
        playlists: playlists)
    return .init(
        kind: state.kind, libraryID: state.libraryID, commonSnapshot: common, localRevision: state.localRevision,
        externalRevision: state.externalRevision, trackLinks: state.trackLinks,
        collectionLinks: .init(playlists: playlists.map { .init(identity: $0.identity, localID: UUID()) }, folders: []))
}

@Test func traktorProNMLPlaylistOrderKeepsRepeatedTrackIDsAndIdentityAcrossAMove() throws {
    let fixture = try TraktorProReaderFixture()
    let member = proMembership("TRACK")
    let before = proNMLWithPlaylists([
        proFolder("Archive", [proPlaylist(proPlaylistID.uppercased(), entries: [member, member])]),
        proPlaylist(otherProPlaylistID, entries: []),
    ])
    let after = proNMLWithPlaylists([
        proPlaylist(proPlaylistID, name: "Current set", entries: [member, member]),
        proPlaylist(otherProPlaylistID, entries: []),
    ])
    let state = proPlaylistLinks(fixture, [proPlaylistID, otherProPlaylistID])
    let reader = try TraktorProNMLReader(state: state, library: fixture.library) { _ in fixture.mediaRevision }
    let beforeDocument = try TraktorProNMLDocument.read(before, includePlaylists: true)
    #expect(beforeDocument.playlists?.map(\.folderPath) == [["Archive"], []])
    #expect(beforeDocument.source == before)
    #expect(try TraktorProNMLDocument.read(before).playlists == nil)
    let previous = try reader.read(beforeDocument)
    let current = try reader.read(after)
    let nativeID = try #require(fixture.document.records.first?.nativeID)
    #expect(previous.playlists.map(\.identity) == current.playlists.map(\.identity))
    #expect(current.playlists.map(\.name) == ["Current set", "Set"])
    #expect(previous.playlists.map(\.orderedTrackIDs) == [.value([nativeID, nativeID]), .value([])])
    #expect(current.playlists.map(\.orderedTrackIDs) == previous.playlists.map(\.orderedTrackIDs))
    #expect(previous.playlists.map(\.parentFolderID) == [.unknown, .cleared])
    #expect(current.playlists.map(\.parentFolderID) == [.cleared, .cleared])
}

@Test func traktorProNMLPlaylistLeavesIncompleteOrAmbiguousOrderUnknown() throws {
    let fixture = try TraktorProReaderFixture()
    let member = proMembership("TRACK")
    let stem = proMembership("STEM")
    let missing = proMembership("TRACK", key: "Fixture/:Collection/:absent.wav")
    let mixed = proNMLWithPlaylists([
        proPlaylist(entries: [member, stem, missing]),
        proPlaylist(otherProPlaylistID, entries: [member], statedCount: 2),
    ])
    let document = try TraktorProNMLDocument.read(mixed, includePlaylists: true)
    #expect(document.playlists?.first?.members?.map(\.kind) == ["TRACK", "STEM", "TRACK"])
    #expect(document.playlists?.last?.members == nil)
    let state = proPlaylistLinks(fixture, [proPlaylistID, otherProPlaylistID])
    let reader = try TraktorProNMLReader(state: state, library: fixture.library) { _ in fixture.mediaRevision }
    #expect(try reader.read(document).playlists.map(\.orderedTrackIDs) == [.unknown, .unknown])

    let collision = proEntry(audioID: "replacement", contents: proTrackPreparation).replacingOccurrences(
        of: #"VOLUME="Fixture" DIR="/:Collection/:""#,
        with: #"VOLUME="Fixture/" DIR=":Collection/:""#)
    let ambiguous = proNMLWithPlaylists([proPlaylist(entries: [member])], tracks: [proEntry(), collision])
    #expect(try reader.read(ambiguous).playlists.map(\.orderedTrackIDs) == [.unknown])
    let unlinked = try TraktorProNMLReader(state: fixture.state, library: fixture.library) { _ in fixture.mediaRevision
    }
    #expect(try unlinked.read(document).playlists.isEmpty)
}

@Test func traktorProNMLPlaylistRejectsDuplicateIdentityAndKeepsLargeOrder() throws {
    let duplicate = proNMLWithPlaylists([
        proPlaylist(entries: []), proFolder("Archive", [proPlaylist(proPlaylistID.uppercased(), entries: [])]),
    ])
    #expect(throws: TraktorProPlaylistReadError.ambiguousIdentity) {
        try TraktorProNMLDocument.read(duplicate, includePlaylists: true)
    }
    #expect(try TraktorProNMLDocument.read(duplicate).summary.entryCount == 1)
    let members = Array(repeating: proMembership("TRACK"), count: 600)
    let large = proNMLWithPlaylists([proPlaylist(entries: members)])
    #expect(try TraktorProNMLDocument.read(large, includePlaylists: true).playlists?.first?.members?.count == 600)
}

@Test func traktorProNMLReaderLeavesUnverifiedOrAmbiguousPreparationUnknown() throws {
    let fixture = try TraktorProReaderFixture()
    let initial = try fixture.reader().read(fixture.document.source)
    #expect(initial.tracks.first?.cues == .unknown)
    #expect(initial.tracks.first?.memoryMarks == .unknown)

    let unverified = try fixture.reader(completeMarks: true, verifyMedia: false).read(fixture.document.source)
    #expect(unverified.tracks.first?.mediaIdentity == .unknown)
    #expect(unverified.tracks.first?.key == .unknown && unverified.tracks.first?.beatGrid == .unknown)
    #expect(unverified.tracks.first?.cues == .unknown && unverified.tracks.first?.memoryMarks == .unknown)

    let reader = try fixture.reader(completeMarks: true)
    let complete = try reader.read(fixture.document.source)
    let withoutMarks = try reader.read(proNML([proEntry()]))
    #expect(withoutMarks.tracks.first?.cues == .unknown && withoutMarks.tracks.first?.memoryMarks == .unknown)
    let replacement = try reader.read(proNML([proEntry(audioID: "replacement", contents: proTrackPreparation)]))
    #expect(replacement.tracks.first?.identity != initial.tracks.first?.identity)
    #expect(replacement.tracks.first?.mediaIdentity == .unknown)
    let moved = try reader.read(proNML([proEntry(directory: "/:Moved/:", contents: proTrackPreparation)]))
    #expect(moved.tracks.first?.identity != initial.tracks.first?.identity)
    #expect(moved.tracks.first?.mediaIdentity == .unknown)

    let additional = """
        <CUE_V2 TYPE="4" START="1500" LEN="0" HOTCUE="-1"><GRID BPM="125"/></CUE_V2>
        <CUE_V2 TYPE="5" START="1000" LEN="10000" HOTCUE="7"/>
        """
    let ambiguous = try TraktorProNMLDocument.read(proNML([proEntry(contents: proTrackPreparation + additional)]))
    let snapshot = try reader.read(ambiguous)
    #expect(snapshot.tracks.first?.beatGrid == .unknown)
    #expect(snapshot.tracks.first?.cues == .unknown)
    #expect(snapshot.tracks.first?.memoryMarks == complete.tracks.first?.memoryMarks)
    #expect(ambiguous.records.first?.raw.children.filter { $0.children.contains { $0.name == "GRID" } }.count == 2)
}
