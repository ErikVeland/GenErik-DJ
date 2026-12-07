import Foundation
import Testing

@testable import TDJCore

private func sharedTrack(_ number: Int, savedDeep: Bool = false) throws -> Track {
    let source = MusicLibrarySource(platform: .iosMusic, persistentID: String(number))
    var analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture",
        contentSHA256: String(repeating: String(number), count: 64), sampleRate: 44100,
        frameCount: 441000, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1,
        key: .init(tonic: 0, mode: .major), keyConfidence: 1, chroma: [], timbre: [])
    if savedDeep { analysis.deepBeatAnalysis = sharedDeep(analysis) }
    var track = try Track(title: "Song", mediaFilename: "\(number).caf", analysis: analysis)
    track.musicLibrarySources = [source]
    return track
}

private func sharedDeep(_ analysis: AudioAnalysis) -> DeepBeatAnalysis {
    .init(audio: .init(analysis), profile: .current, coveredFrames: analysis.frameCount,
        windowCount: 1, candidate: nil)
}

@Test func sharedCatalogueTargetsOnlyDownloadedPlaylistSongsWithMissingDeepAnalysis() throws {
    let tracks = try (1...6).map { try sharedTrack($0, savedDeep: $0 == 5) }
    let items = tracks.enumerated().map { index, track in
        MusicLibraryItem(source: track.musicLibrarySources![0], title: track.title, artist: "",
            assetURL: URL(fileURLWithPath: "/fixture.caf"), availability: index == 2 ? .notDownloaded : .available)
    }
    let catalog = MusicLibraryCatalog(items: items,
        playlists: [.init(id: "set", name: "Set", itemIDs: [0, 1, 2, 4, 5, 0].map { items[$0].id })])
    let targets = SharedAnalysisCatalogue.targets(
        tracks: tracks, catalog: catalog, excluding: [tracks[5].id],
        checked: [SharedAnalysisCatalogue.recordName(for: tracks[1].analysis)])
    #expect(targets.values.flatMap { $0 }.map(\.id) == [tracks[0].id])
}

@Test func sharedCatalogueValidatesExactAudioAndBoundsIncomingData() throws {
    let track = try sharedTrack(1)
    let candidate = sharedDeep(track.analysis)
    let data = try JSONEncoder().encode(candidate)
    #expect(SharedAnalysisCatalogue.decode(data, matching: track) == candidate)
    #expect(SharedAnalysisCatalogue.decode(data, matching: try sharedTrack(2)) == nil)
    #expect(SharedAnalysisCatalogue.decode(Data(repeating: 0, count: 65537), matching: track) == nil)
    #expect(SharedAnalysisCatalogue.recordName(for: track.analysis)
        == "deep-v1-" + AnalysisAudioIdentity(track.analysis).key)
}

@Test func sharedCatalogueOnlyAddsMissingEvidenceAndRetainsManualPreparation() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    var target = try sharedTrack(1)
    target.preparation.gridWasEditedByUser = true
    target.preparation.correctedKey = .init(tonic: 4, mode: .minor)
    let existing = try sharedTrack(2, savedDeep: true)
    let protected = try sharedTrack(3)
    let differentAudio = try sharedTrack(4)
    var baseline = LibrarySnapshot()
    baseline.tracks = [target, existing, protected, differentAudio]
    try store.save(baseline)
    let service = try LibraryService(store: store)
    var newer = sharedDeep(existing.analysis)
    newer.completedAt = Date(timeIntervalSinceReferenceDate: 2000)

    let saved = try await service.adoptDeepAnalyses([
        target.id: sharedDeep(target.analysis),
        existing.id: newer,
        protected.id: sharedDeep(protected.analysis),
        differentAudio.id: sharedDeep(target.analysis),
    ], protectedTracks: [protected.id], onlyMissing: true)

    #expect(saved.revision == baseline.revision + 1)
    #expect(saved.track(id: target.id)?.analysis.deepBeatAnalysis == sharedDeep(target.analysis))
    #expect(saved.track(id: target.id)?.preparation == target.preparation)
    #expect(saved.track(id: existing.id) == existing)
    #expect(saved.track(id: protected.id) == protected)
    #expect(saved.track(id: differentAudio.id) == differentAudio)
    #expect(try store.load().revision == saved.revision)
}

@Test func sharedCatalogueContributionContainsOnlyValidatedAnalysis() throws {
    var track = try sharedTrack(1, savedDeep: true)
    track.preparation.correctedKey = .init(tonic: 4, mode: .minor)
    track.analysis.deepBeatAnalysis?.completedAt = Date()
    let payload = try #require(SharedAnalysisCatalogue.contribution(for: track))
    let decoded = try #require(SharedAnalysisCatalogue.decode(payload, matching: track))
    #expect(decoded.completedAt == nil)
    let fields = try #require(JSONSerialization.jsonObject(with: payload) as? [String: Any])
    #expect(fields["preparation"] == nil)
    #expect(fields["title"] == nil)
    #expect(fields["musicLibrarySources"] == nil)
    #expect(SharedAnalysisCatalogue.contribution(for: try sharedTrack(2)) == nil)
}

@Test func sharedCataloguePublisherValidatesAndReencodesContributions() throws {
    let track = try sharedTrack(1, savedDeep: true)
    let payload = try #require(SharedAnalysisCatalogue.contribution(for: track))
    var fields = try #require(JSONSerialization.jsonObject(with: payload) as? [String: Any])
    fields["title"] = "Untrusted extra field"
    let validated = try SharedAnalysisCatalogue.validatedContribution(
        JSONSerialization.data(withJSONObject: fields))
    #expect(validated.name == SharedAnalysisCatalogue.recordName(for: track.analysis))
    #expect(SharedAnalysisCatalogue.decode(validated.payload, matching: track) == track.analysis.deepBeatAnalysis)
    let publicFields = try #require(JSONSerialization.jsonObject(with: validated.payload) as? [String: Any])
    #expect(publicFields["title"] == nil)
    fields["coveredFrames"] = 0
    #expect(throws: (any Error).self) {
        try SharedAnalysisCatalogue.validatedContribution(JSONSerialization.data(withJSONObject: fields))
    }
}

@Test func sharedArrangementRoundTripsWithAnIndependentAudioKey() throws {
    let track = try sharedTrack(1, savedDeep: true)
    let arrangement = TrackArrangement(
        sections: [.init(start: 0, end: 441000, role: .intro, name: "Rhythmic intro")],
        landmarks: [.init(frame: 0, name: "Suggested mix-in", kind: .mixIn)], musicalEnd: 441000,
        rhythmicEnd: 400000)
    let data = try SharedTrackArrangement(analysis: track.analysis, arrangement: arrangement).encoded()
    let decoded = try SharedTrackArrangement.decode(data)
    #expect(decoded.matches(track))
    #expect(!decoded.matches(try sharedTrack(2, savedDeep: true)))
    #expect(decoded.arrangement == arrangement)
    #expect(decoded.recordName.hasPrefix("structure-v"))
    #expect(decoded.recordName != SharedAnalysisCatalogue.recordName(for: track.analysis))
}

@Test func sharedArrangementRejectsManualAndInvalidSections() throws {
    let track = try sharedTrack(1, savedDeep: true)
    let arrangements = [
        TrackArrangement(sections: [.init(start: 0, end: 441000, name: "SECTION A")],
            landmarks: [], musicalEnd: 441000, rhythmicEnd: nil),
        TrackArrangement(sections: [.init(start: 0, end: 441001, role: .intro)],
            landmarks: [], musicalEnd: 441000, rhythmicEnd: nil),
        TrackArrangement(sections: [.init(start: 0, end: 441000, role: .intro, name: "Private label")],
            landmarks: [], musicalEnd: 441000, rhythmicEnd: nil),
        TrackArrangement(sections: [.init(start: 0, end: 441000, role: .intro, locked: true)],
            landmarks: [], musicalEnd: 441000, rhythmicEnd: nil),
        TrackArrangement(sections: [.init(start: 0, end: 441000, role: .intro)],
            landmarks: [.init(frame: 1, name: "Private landmark")], musicalEnd: 441000, rhythmicEnd: nil),
    ]
    for arrangement in arrangements {
        #expect(throws: (any Error).self) {
            try SharedTrackArrangement(analysis: track.analysis, arrangement: arrangement).encoded()
        }
    }
}
