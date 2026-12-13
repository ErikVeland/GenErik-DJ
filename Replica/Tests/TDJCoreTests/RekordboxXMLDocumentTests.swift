import Foundation
import Testing

@testable import TDJCore

@Suite struct RekordboxXMLDocumentTests {
    private static let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <DJ_PLAYLISTS Version="1.0.0">
          <PRODUCT Name="rekordbox" Version="6.6.2"/>
          <COLLECTION Entries="2">
            <TRACK TrackID="101" Location="file://localhost/Music/One%20%2B%20caf%C3%A9%25.wav" SampleRate="48000" AverageBpm="120.00" Tonality="Am" FutureAttribute="retain">
              <TEMPO Inizio="0.125" Bpm="120.00" Metro="4/4" Battito="1"/>
              <TEMPO Inizio="16,125" Bpm="126.00" Metro="4/4" Battito="3"/>
              <POSITION_MARK Name="Cue &amp; label" Type="0" Start="1.125" Num="0"/>
              <POSITION_MARK Name="Hot loop" Type="4" Start="2.125" End="4.125" Num="7"/>
              <POSITION_MARK Name="Memory one" Type="0" Start="6.125" Num="-1"/>
              <POSITION_MARK Name="Memory two" Type="0" Start="6.125" Num="-1"/>
              <POSITION_MARK Name="Memory loop" Type="4" Start="8.125" End="10.125" Num="-1"/>
              <FUTURE_OPTION/>
            </TRACK>
            <TRACK TrackID="202" Location="file:///Music/Two.wav"/>
          </COLLECTION>
          <PLAYLISTS>
            <NODE Type="0" Name="ROOT" Count="1">
              <NODE Type="0" Name="Set/One" Count="2">
                <NODE Type="1" Name="By ID" KeyType="0" Entries="3">
                  <TRACK Key="202"/><TRACK Key="101"/><TRACK Key="202"/>
                </NODE>
                <NODE Type="1" Name="By path" KeyType="1" Entries="1">
                  <TRACK Key="file:///Music/One%20+%20cafe%CC%81%25.wav"/>
                </NODE>
              </NODE>
            </NODE>
          </PLAYLISTS>
        </DJ_PLAYLISTS>
        """

    @Test func readsExactSourceAndKeepsAllVendorRecords() throws {
        let bytes = Data(Self.xml.utf8)
        let document = try RekordboxXMLDocument.read(bytes)

        #expect(document.source == bytes)
        #expect(document.productVersion == "6.6.2")
        #expect(document.tracks.map(\.id) == [101, 202])
        let track = try #require(document.tracks.first)
        #expect(track.location == "/Music/One + café%.wav")
        #expect(track.attributes["FutureAttribute"] == "retain")
        #expect(track.attributes["Tonality"] == "Am")
        #expect(track.tempo.map(\.start) == [0.125, 16.125])
        #expect(track.tempo.map(\.bpm) == [120, 126])
        #expect(track.tempo.map(\.beat) == [1, 3])
        #expect(track.marks.map(\.slot) == [0, 7, -1, -1, -1])
        #expect(track.marks.map(\.name) == ["Cue & label", "Hot loop", "Memory one", "Memory two", "Memory loop"])
        #expect(track.marks.map(\.end) == [nil, 4.125, nil, nil, 10.125])
        #expect(document.tracks[1].attributes["Tonality"] == nil)
        #expect(document.tracks[1].tempo.isEmpty)
        #expect(document.playlists.map(\.path) == [["Set/One", "By ID"], ["Set/One", "By path"]])
        #expect(
            document.playlists.map(\.trackLocations) == [
                ["/Music/Two.wav", track.location, "/Music/Two.wav"], [track.location],
            ])
    }

    @Test(arguments: [
        ("TrackID=\"202\"", "TrackID=\"0101\""),
        ("file:///Music/Two.wav", "file:///Music/One%20+%20cafe%CC%81%25.wav"),
        ("<TRACK Key=\"202\"/>", "<TRACK Key=\"999\"/>"),
        ("End=\"4.125\"", "End=\"2.125\""),
        ("Num=\"7\"", "Num=\"0\""),
        ("Battito=\"3\"", "Battito=\"5\""),
        ("Name=\"ROOT\" Count=\"1\"", "Name=\"ROOT\" Count=\"2\""),
        ("</PLAYLISTS>", "</PLAYLISTS><PLAYLISTS/>"),
        ("\n<DJ_PLAYLISTS", "\n<!DOCTYPE DJ_PLAYLISTS>\n<DJ_PLAYLISTS"),
        ("UTF-8", "ISO-8859-1"),
        ("file:///Music/Two.wav", "file://other-host/Music/Two.wav"),
        ("file:///Music/Two.wav", "file:///Music/Two%ZZ.wav"),
    ])
    func rejectsAmbiguousOrMalformedEvidence(original: String, invalid: String) {
        let bytes = Data(Self.xml.replacingOccurrences(of: original, with: invalid).utf8)
        #expect(throws: RekordboxXMLReadError.self) { try RekordboxXMLDocument.read(bytes) }
    }

    @Test func onlyNeedsAnIDWhenTheDocumentUsesIDReferences() throws {
        let xml = Self.xml
            .replacingOccurrences(of: "TrackID=\"101\" ", with: "")
            .replacingOccurrences(of: "Key=\"101\"", with: "Key=\"202\"")
        let document = try RekordboxXMLDocument.read(Data(xml.utf8))
        #expect(document.tracks.first?.id == nil)
        #expect(document.playlists.last?.trackLocations == ["/Music/One + café%.wav"])
    }

    @Test func alsoBoundsUnknownElements() {
        let nested = String(repeating: "<FUTURE>", count: 32) + String(repeating: "</FUTURE>", count: 32)
        let bytes = Data(Self.xml.replacingOccurrences(of: "<FUTURE_OPTION/>", with: nested).utf8)
        #expect(throws: RekordboxXMLReadError.limitExceeded) { try RekordboxXMLDocument.read(bytes) }
    }
}
