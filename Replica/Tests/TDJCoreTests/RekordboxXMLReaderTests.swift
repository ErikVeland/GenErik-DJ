import Foundation
import Testing

@testable import TDJCore

@Suite struct RekordboxXMLReaderTests {
    private static let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <DJ_PLAYLISTS Version="1.0.0">
          <PRODUCT Name="rekordbox" Version="6.6.2"/>
          <COLLECTION Entries="2">
            <TRACK TrackID="101" Location="file://localhost/Music/One.wav" SampleRate="44100" Tonality="Am">
              <TEMPO Inizio="0.125" Bpm="120" Metro="4/4" Battito="2"/>
              <TEMPO Inizio="16.126" Bpm="126" Metro="4/4" Battito="2"/>
              <POSITION_MARK Name="Start" Type="0" Start="1.125" Num="0"/>
              <POSITION_MARK Name="Loop" Type="4" Start="8.125" End="10.125" Num="7"/>
              <POSITION_MARK Name="Memory cue" Type="0" Start="12.125" Num="-1"/>
              <POSITION_MARK Name="Memory cue" Type="0" Start="12.125" Num="-1"/>
              <POSITION_MARK Name="Memory loop" Type="4" Start="12.125" End="14.125" Num="-1"/>
            </TRACK>
            <TRACK TrackID="202" Location="file:///Music/Two.wav" AverageBpm="128">
              <TEMPO Inizio="0.500" Bpm="128" Metro="4/4" Battito="4"/>
            </TRACK>
          </COLLECTION>
          <PLAYLISTS>
            <NODE Type="0" Name="ROOT" Count="1">
              <NODE Type="0" Name="Set/One" Count="1">
                <NODE Type="1" Name="Tonight" KeyType="0" Entries="3">
                  <TRACK Key="202"/><TRACK Key="101"/><TRACK Key="202"/>
                </NODE>
              </NODE>
            </NODE>
          </PLAYLISTS>
        </DJ_PLAYLISTS>
        """

    private static func reader(
        completeHotCues: Bool = false, completeMemoryMarks: Bool = false,
        frameCount: Int64 = 1_536_000, linkedPlaylists: Bool = false
    ) -> RekordboxXMLReader {
        .init(
            libraryID: "rk:test", keyNotation: .musical,
            mediaLink: { id, path in
                if id == 101, path == "/Music/One.wav" {
                    return .init(
                        identity: "audio-one", sampleRate: 48_000, frameCount: frameCount,
                        completeHotCueExport: completeHotCues, completeMemoryMarkExport: completeMemoryMarks)
                }
                if id == 202, path == "/Music/Two.wav" {
                    return .init(identity: "audio-two", sampleRate: 44_100, frameCount: 1_411_200)
                }
                return nil
            },
            playlistID: { path in linkedPlaylists && path == ["Set/One", "Tonight"] ? "playlist-id" : nil },
            folderID: { path in linkedPlaylists && path == ["Set/One"] ? "folder-id" : nil })
    }

    @Test func reportsVerifiedMemoryMarksInOrderWithDuplicates() throws {
        let xml = Data(Self.xml.utf8)
        let unknown = try Self.reader().read(xml)
        #expect(unknown.tracks.first?.memoryMarks == .unknown)
        let snapshot = try Self.reader(completeMemoryMarks: true).read(xml)
        let cue = PerformanceCue(frame: 582_000, kind: .cue, sectionName: "Memory cue")
        let loop = PerformanceCue(frame: 582_000, loopEnd: 678_000, kind: .loop, sectionName: "Memory loop")
        #expect(snapshot.tracks.first?.memoryMarks == .value([cue, cue, loop]))
        #expect(snapshot.tracks.first?.cues == .unknown)

        let partial = try Self.reader(completeMemoryMarks: true, frameCount: 650_000).read(xml)
        #expect(partial.tracks.first?.memoryMarks == .unknown)
        let noMarks = Self.xml.split(separator: "\n")
            .filter { !$0.contains("Num=\"-1\"") }
            .joined(separator: "\n")
        let omitted = try Self.reader(completeMemoryMarks: true).read(Data(noMarks.utf8))
        #expect(omitted.tracks.first?.memoryMarks == .unknown)
    }

    @Test func mapsLinkedRecordsWithoutFlatteningTheTempoChange() throws {
        let bytes = Data(Self.xml.utf8)
        let snapshot = try Self.reader(completeHotCues: true, linkedPlaylists: true).read(bytes)
        #expect(snapshot.kind == .rekordbox)
        #expect(snapshot.sourceRevision == ExternalLibraryRevision(data: bytes).digest)
        let first = try #require(snapshot.tracks.first)
        #expect(first.identity == .init(libraryID: "rk:test", nativeID: "101"))
        #expect(first.mediaIdentity == .value("audio-one"))
        #expect(first.key == .value(.init(tonic: 9, mode: .minor)))
        guard case .value(let grid) = first.beatGrid, case .adaptive(let map) = grid.timing else {
            Issue.record("Expected the linked adaptive grid.")
            return
        }
        #expect(map.sampleRate == 48_000)
        #expect(map.downbeatOffset == 3)
        #expect(map.anchors.count == 3)
        #expect(map.anchors[0] == .init(beat: 0, frame: 6_000))
        #expect(map.anchors[1].beat == 32)
        #expect(abs(map.anchors[1].frame - 774_048) < 0.000001)
        #expect(abs(map.bpm(atFrame: 800_000) - 126) < 0.000001)
        #expect(
            first.cues
                == .value([
                    0: .init(frame: 54_000, kind: .cue, sectionName: "Start"),
                    7: .init(frame: 390_000, loopEnd: 486_000, kind: .loop, sectionName: "Loop"),
                ]))
        let second = snapshot.tracks[1]
        #expect(second.key == .unknown && second.cues == .unknown)
        #expect(
            second.beatGrid
                == .value(
                    .init(
                        fixed: try BeatGrid(
                            bpm: 128, anchorFrame: 22_050, sampleRate: 44_100, downbeatOffset: 1))))
        let playlist = try #require(snapshot.playlists.first)
        #expect(playlist.identity.nativeID == "playlist-id")
        #expect(playlist.parentFolderID == .value("folder-id"))
        #expect(playlist.orderedTrackIDs == .value(["202", "101", "202"]))
    }

    @Test func leavesUnlinkedAndUnobservedFieldsUnknown() throws {
        let reader = RekordboxXMLReader(libraryID: "rk:test", keyNotation: nil, mediaLink: { _, _ in nil })
        let bytes = Data(Self.xml.utf8)
        let unlinked = try reader.read(bytes)
        #expect(unlinked.playlists.isEmpty)
        #expect(unlinked.tracks.allSatisfy { $0.mediaIdentity == .unknown && $0.key == .unknown })
        #expect(unlinked.tracks.allSatisfy { $0.beatGrid == .unknown && $0.cues == .unknown })
        let linked = try Self.reader().read(bytes)
        #expect(linked.tracks.first?.cues == .unknown)
    }

    @Test func reopeningALinkRequiresTheSameRecordLocationAndAudioOnBothSides() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryID = "rk:test"
        let externalMedia = ExternalLibraryRevision(data: Data("vendor audio".utf8))
        let changedMedia = ExternalLibraryRevision(data: Data("replacement audio".utf8))
        let localSHA = ExternalLibraryRevision(data: Data("local audio".utf8)).digest
        func analysis(_ audioSHA: String) -> AudioAnalysis {
            .init(
                implementation: "fixture", configurationID: "fixture", contentSHA256: audioSHA,
                sampleRate: 48_000, frameCount: 1_536_000, channelCount: 2, waveformFramesPerBin: 512,
                waveform: [], bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0,
                chroma: [], timbre: [])
        }
        let track = try Track(title: "One", mediaFilename: "one.wav", analysis: analysis(localSHA))
        var library = LibrarySnapshot()
        library.tracks = [track]
        let common = ExternalLibrarySnapshot(
            kind: .rekordbox, libraryID: libraryID, sourceRevision: "r1", tracks: [], playlists: [])
        let state = ExternalLibrarySyncState(
            kind: .rekordbox, libraryID: libraryID, commonSnapshot: common, localRevision: "l1", externalRevision: "r1",
            trackLinks: [
                .init(
                    identity: .init(libraryID: libraryID, nativeID: "101"), trackID: track.id,
                    contentSHA256: localSHA, externalLocation: "/Music/One.wav", externalMediaRevision: externalMedia)
            ])
        try ExternalLibrarySyncStore(root: root).save(state)
        let saved = try ExternalLibrarySyncStore(root: root).load(kind: .rekordbox, libraryID: libraryID)
        let loaded = try #require(saved)
        let reader = try RekordboxXMLReader(state: loaded, library: library, keyNotation: .musical) { _ in externalMedia
        }
        let accepted = try reader.read(Data(Self.xml.utf8))
        #expect(accepted.tracks[0].mediaIdentity == .value(localSHA))
        #expect(accepted.tracks[0].beatGrid != .unknown)
        #expect(accepted.tracks[0].cues == .unknown && accepted.tracks[0].memoryMarks == .unknown)
        #expect(accepted.tracks[1].mediaIdentity == .unknown)

        let completeReader = try RekordboxXMLReader(
            state: loaded, library: library, keyNotation: nil, completeHotCueExport: true,
            completeMemoryMarkExport: true
        ) { _ in externalMedia }
        let complete = try completeReader.read(Data(Self.xml.utf8))
        #expect(complete.tracks[0].cues != .unknown && complete.tracks[0].memoryMarks != .unknown)
        let local = try ExternalLibraryLocalCueSync(state: loaded)
            .capture(library: library, performance: PerformancePreparation())
        #expect(local.tracks.map(\.identity) == [complete.tracks[0].identity])
        #expect(local.tracks[0].mediaIdentity == complete.tracks[0].mediaIdentity)

        for version in [
            Self.xml.replacingOccurrences(of: "/Music/One.wav", with: "/Music/Replacement.wav"),
            Self.xml.replacingOccurrences(of: "TrackID=\"101\"", with: "TrackID=\"303\"")
                .replacingOccurrences(of: "Key=\"101\"", with: "Key=\"303\""),
        ] {
            let rejected = try reader.read(Data(version.utf8))
            #expect(rejected.tracks[0].mediaIdentity == .unknown)
            #expect(rejected.tracks[0].beatGrid == .unknown)
        }
        let bytes = Data(Self.xml.utf8)
        for revision in [nil, changedMedia] {
            let unverified = try RekordboxXMLReader(state: loaded, library: library, keyNotation: nil) { _ in revision }
            #expect(try unverified.read(bytes).tracks[0].mediaIdentity == .unknown)
        }
        library.tracks[0].analysis = analysis(changedMedia.digest)
        let changedLocal = try RekordboxXMLReader(state: loaded, library: library, keyNotation: nil) { _ in
            externalMedia
        }
        #expect(try changedLocal.read(bytes).tracks[0].mediaIdentity == .unknown)
    }

    @Test(arguments: [
        #"Inizio="16.125" Bpm="126" Metro="4/4" Battito="3""#,
        #"Inizio="16.220" Bpm="126" Metro="4/4" Battito="2""#,
        #"Inizio="16.126" Bpm="126" Metro="3/4" Battito="2""#,
    ])
    func leavesUnrepresentableGridsUnknown(secondTempo: String) throws {
        let xml = Self.xml.replacingOccurrences(
            of: #"Inizio="16.126" Bpm="126" Metro="4/4" Battito="2""#, with: secondTempo)
        let snapshot = try Self.reader().read(Data(xml.utf8))
        #expect(snapshot.tracks.first?.beatGrid == .unknown)
        #expect(snapshot.tracks.first?.key == .value(.init(tonic: 9, mode: .minor)))
    }

    @Test func neverReportsAPartialCueMapOrPlaylistOrder() throws {
        let nearEOF = try Self.reader(completeHotCues: true, frameCount: 450_000).read(Data(Self.xml.utf8))
        #expect(nearEOF.tracks.first?.cues == .unknown)
        #expect(nearEOF.tracks.first?.beatGrid == .unknown)
        let withLocationReference = Self.xml.replacingOccurrences(of: "TrackID=\"202\" ", with: "")
            .replacingOccurrences(of: "KeyType=\"0\"", with: "KeyType=\"1\"")
            .replacingOccurrences(of: "Key=\"202\"", with: "Key=\"file:///Music/Two.wav\"")
            .replacingOccurrences(of: "Key=\"101\"", with: "Key=\"file:///Music/One.wav\"")
        let incomplete = try Self.reader(linkedPlaylists: true).read(Data(withLocationReference.utf8))
        #expect(incomplete.tracks.map(\.identity.nativeID) == ["101"])
        #expect(incomplete.playlists.first?.orderedTrackIDs == .unknown)
    }
}
