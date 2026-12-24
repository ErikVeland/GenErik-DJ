import Foundation
import Testing
import zlib

@testable import TDJCore

private func sharedTrack(_ number: Int, savedDeep: Bool = false) throws -> Track {
    let source = MusicLibrarySource(platform: .iosMusic, persistentID: String(number))
    var analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture",
        contentSHA256: String(format: "%064x", number), sampleRate: 44100,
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

@Test func sharedCatalogueAddsOnlyAvailableDownloadsWithConsent() throws {
    let tracks = try (1...6).map { try sharedTrack($0) }
    let availability: [MusicLibraryItem.Availability] = [.available, .available, .notDownloaded, .protected, .available]
    let items = availability.enumerated().map { index, value in
        MusicLibraryItem(source: tracks[index].musicLibrarySources![0], title: "Same title", artist: "",
            assetURL: URL(fileURLWithPath: "/fixture.caf"), availability: value)
    }
    let catalog = MusicLibraryCatalog(items: items,
        playlists: [.init(id: "set", name: "Set", itemIDs: [items[0].id])])
    let initial = SharedAnalysisCatalogue.page(tracks: tracks, catalog: catalog, excluding: [], start: 0) { _ in .missing }
    #expect(initial.structures.map(\.id) == [tracks[0].id])
    let all = SharedAnalysisCatalogue.page(tracks: tracks, catalog: catalog, excluding: [tracks[4].id], start: 0,
                                           includeOtherDownloads: true) { _ in .missing }
    let wanted = tracks.prefix(2).map(\.id)
    #expect(all.structures.map(\.id) == wanted)
    #expect(Set(all.rhythm.values.flatMap { $0.map(\.id) }) == Set(wanted))
    #expect(all.names.count <= SharedAnalysisCatalogue.batchSize)
}

@Test func sharedCatalogueKeepsTheLocalCopyWhenAnUnavailableRowComesFirst() throws {
    let track = try sharedTrack(1)
    let source = try #require(track.musicLibrarySources?.first)
    let remote = MusicLibraryItem(
        source: source, title: "Remote", artist: "", assetURL: nil, availability: .notDownloaded)
    let local = MusicLibraryItem(
        source: source, title: "Local", artist: "", assetURL: URL(fileURLWithPath: "/fixture.caf"),
        availability: .available)
    let other = MusicLibraryItem(
        source: .init(platform: .macMusic, persistentID: source.persistentID), title: "Other", artist: "",
        assetURL: nil, availability: .protected)
    let catalog = MusicLibraryCatalog(
        items: [remote, local, other],
        playlists: [.init(id: "set", name: "Set", itemIDs: [other.id, remote.id, local.id])])
    let reopened = try JSONDecoder().decode(MusicLibraryCatalog.self, from: JSONEncoder().encode(catalog))
    for value in [catalog, reopened] {
        #expect(value.firstItem(matching: [source]) == remote)
        #expect(value.songs(playlistID: "set") == [local])
        #expect(!value.containsDownload(other.source))
        for includeOtherDownloads in [false, true] {
            let page = SharedAnalysisCatalogue.page(
                tracks: [track], catalog: value, excluding: [], start: 0,
                includeOtherDownloads: includeOtherDownloads
            ) { _ in .current }
            #expect(page.names == [SharedAnalysisCatalogue.recordName(for: track.analysis)])
        }
    }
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

@Test func sharedCatalogueSaveKeepsTheFullLibraryFormatAndChecksBetweenTracks() throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    var library = LibrarySnapshot()
    library.schemaVersion = 2
    library.revision = 37
    library.tracks = try (1...6).map { try sharedTrack($0, savedDeep: $0.isMultiple(of: 2)) }
    library.events = [.init(sessionID: UUID(), kind: .load, timestamp: Date(), fromTrackID: nil,
                            toTrackID: library.tracks[0].id)]
    for calibration in [nil, syntheticCalibration()] {
        library.calibration = calibration
        let encoded = try library.encodeForSharedAnalysis(using: encoder, check: {})
        #expect(try encoded == encoder.encode(library))
        #expect(try JSONDecoder().decode(LibrarySnapshot.self, from: encoded) == library)
    }
    var checks = 0
    #expect(throws: CancellationError.self) {
        _ = try library.encodeForSharedAnalysis(using: encoder) {
            checks += 1
            if checks == 4 { throw CancellationError() }
        }
    }
    #expect(checks == 4)
}

@Test func sharedCatalogueRetryKeepsLoadHistoryAndTheManualGrid() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    var track = try sharedTrack(1)
    track.preparation.gridIsManual = true
    track.preparation.grid = try BeatGrid(bpm: 123, anchorFrame: 456, sampleRate: 44100)
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let service = try LibraryService(store: store)
    let event = PerformanceEvent(sessionID: UUID(), kind: .load, timestamp: Date(), fromTrackID: nil, toTrackID: track.id)
    let recorded = try await service.record(event)
    let libraryBytes = try Data(contentsOf: store.libraryURL)
    let gate = PerformanceWorkGate()
    let matches = [track.id: sharedDeep(track.analysis)]
    gate.setProtected(true)
    await #expect(throws: CancellationError.self) {
        _ = try await service.adoptDeepAnalyses(matches, onlyMissing: true, workGate: gate)
    }
    #expect(try store.load(includeWaveforms: false) == recorded)
    gate.setProtected(false)
    let saved = try await service.adoptDeepAnalyses(matches, onlyMissing: true, workGate: gate)
    #expect(saved.revision == recorded.revision + 1)
    #expect(saved.events == [event])
    #expect(saved.track(id: track.id)?.analysis.deepBeatAnalysis == matches[track.id])
    #expect(saved.track(id: track.id)?.grid == track.grid)
    #expect(try Data(contentsOf: store.libraryURL) == libraryBytes)
    #expect(try store.load(includeWaveforms: false) == saved)
    let retry = try await service.adoptDeepAnalyses(matches, onlyMissing: true, workGate: gate)
    #expect(retry == saved)
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true])
func localDeepSaveKeepsRegistrationAndRechecksPlayback(playbackStarts: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let track = try sharedTrack(1)
    let next = try sharedTrack(2)
    var initial = LibrarySnapshot()
    initial.tracks = [track]
    try store.save(initial)
    let service = try LibraryService(store: store)
    let result = sharedDeep(track.analysis)
    let gate = PerformanceWorkGate()
    let unaffected = try await service.adoptDeepAnalysis(result, trackID: track.id, protectedTracks: [track.id], workGate: gate)
    #expect(unaffected.track(id: track.id)?.analysis.deepBeatAnalysis == nil)

    let attempts = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let writer = Task {
        defer { attempts.continuation.finish() }
        return try await service.adoptDeepAnalysis(result, trackID: track.id, workGate: gate, prepare: { encode in
            let prepared = try await encode()
            attempts.continuation.yield(())
            var gate = release.stream.makeAsyncIterator()
            _ = await gate.next()
            return prepared
        })
    }
    defer { release.continuation.finish() }
    var prepared = attempts.stream.makeAsyncIterator()
    try #require(await prepared.next() != nil)
    var edited = track.preparation
    edited.grid = try BeatGrid(bpm: 123, anchorFrame: 456, sampleRate: track.analysis.sampleRate)
    edited.gridIsManual = true
    edited.correctedKey = .init(tonic: 4, mode: .minor)
    _ = try await service.updatePreparation(trackID: track.id, preparation: edited)
    let updatedLibraryFile = try Data(contentsOf: store.libraryURL)
    let item = MusicLibraryItem(source: try #require(next.musicLibrarySources?.first),
        title: next.title, artist: next.artist, assetURL: nil, availability: .available)
    let registration = try await service.registerNativeSelection(
        analysis: next.analysis, metadata: .init(item: item), audioFingerprint: next.analysis.contentSHA256)
    let registered = try #require(registration.snapshot.track(for: item.source))
    let event = PerformanceEvent(sessionID: UUID(), kind: .load, timestamp: Date(), fromTrackID: track.id, toTrackID: registered.id)
    let recorded = try await service.record(event)

    if playbackStarts { gate.setProtected(true) }
    release.continuation.finish()
    let completed: LibrarySnapshot
    if playbackStarts {
        await #expect(throws: CancellationError.self) { try await writer.value }
        #expect(try store.load(includeWaveforms: false) == recorded)
        #expect(recorded.track(id: track.id)?.analysis.deepBeatAnalysis == nil)
        gate.setProtected(false)
        completed = try await service.adoptDeepAnalysis(result, trackID: track.id, workGate: gate)
    } else {
        completed = try await writer.value
        try #require(await prepared.next() != nil)
    }

    #expect(await prepared.next() == nil)
    #expect(completed.revision == recorded.revision + 1)
    #expect(try Data(contentsOf: store.libraryURL) == updatedLibraryFile)
    let reopened = try store.load(includeWaveforms: false)
    #expect(reopened == completed)
    #expect(reopened.events == [event])
    #expect(reopened.track(for: item.source) == registered)
    #expect(reopened.track(id: track.id)?.preparation == edited)
    #expect(reopened.track(id: track.id)?.analysis.deepBeatAnalysis == result)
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

@Test func sharedCatalogueAdvancesAcrossMissingResultsAndBoundsEachPage() throws {
    var tracks = try (1...41).map { try sharedTrack($0, savedDeep: $0.isMultiple(of: 2)) }
    tracks[2].nativeSourceNeedsAnalysis = true
    let items = tracks.enumerated().map { index, track in
        MusicLibraryItem(source: track.musicLibrarySources![0], title: track.title, artist: "",
            assetURL: URL(fileURLWithPath: "/fixture.caf"), availability: index == 3 ? .notDownloaded : .available)
    }
    let catalog = MusicLibraryCatalog(items: items,
        playlists: [.init(id: "set", name: "Set", itemIDs: Array(items.dropFirst().map(\.id)))])
    func page(_ index: Int) -> SharedAnalysisCatalogue.Page {
        SharedAnalysisCatalogue.page(tracks: tracks, catalog: catalog, excluding: [tracks[1].id], start: index) {
            $0.id == tracks[5].id ? .current : .missing
        }
    }
    var next = 0
    var structures: [String] = []
    var rhythm = Set<String>()
    repeat {
        let current = page(next)
        #expect(current.names.count <= 16)
        #expect(current.names == page(next).names)
        structures += current.structures.map(\.id)
        rhythm.formUnion(current.rhythm.values.flatMap { $0.map(\.id) })
        try #require(current.nextIndex == 0 || current.nextIndex > next)
        next = current.nextIndex
    } while next != 0
    #expect(structures == tracks.dropFirst(4).filter { $0.id != tracks[5].id }.map(\.id))
    #expect(rhythm == Set(tracks.dropFirst(4).filter { $0.analysis.deepBeatAnalysis == nil }.map(\.id)))
    #expect(page(-1).names == page(0).names)
    #expect(page(100).names == page(0).names)
}

@Test func sharedArrangementReadsPublishedV6OnlyForExactAutomaticResults() throws {
    let track = try sharedTrack(1)
    let names = SharedTrackArrangement.lookupNames(for: track.analysis)
    try #require(names.count == 2)
    let current = TrackArrangement(
        sections: [.init(start: 0, end: 441000, role: .intro, name: "Rhythmic intro")],
        landmarks: [], musicalEnd: 441000, rhythmicEnd: nil)
    let data = try SharedTrackArrangement(analysis: track.analysis, arrangement: current).encoded()
    func legacy(_ arrangement: TrackArrangement) throws -> Data {
        let record = SharedTrackArrangement(analysis: track.analysis, arrangement: arrangement)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        json["version"] = 6
        return try JSONSerialization.data(withJSONObject: json)
    }
    var previous = current
    previous.sections[0].name = "Opening hook"
    let older = try legacy(previous)
    #expect(throws: (any Error).self) { try SharedTrackArrangement.decode(older) }
    #expect(SharedTrackArrangement.resolve([names[1]: older], for: track)?.arrangement.sections.first?.name == "Opening hook")
    #expect(SharedTrackArrangement.resolve([names[0]: data, names[1]: older], for: track)?.arrangement.sections.first?.name
        == "Rhythmic intro")
    #expect(SharedTrackArrangement.resolve([names[0]: older], for: track) == nil)
    let other = try sharedTrack(2)
    let wrongName = SharedTrackArrangement.lookupNames(for: other.analysis)[1]
    #expect(SharedTrackArrangement.resolve([wrongName: older], for: other) == nil)
    previous.sections[0].locked = true
    let locked = try legacy(previous)
    #expect(SharedTrackArrangement.resolve([names[1]: locked], for: track) == nil)
    #expect(SharedTrackArrangement.resolve([names[1]: Data(repeating: 0, count: 65537)], for: track) == nil)
}

private func largeSharedArrangement() -> TrackArrangement {
    let sections = (0..<360).map { index in
        ArrangementSection(start: Double(index * 1200), end: Double((index + 1) * 1200), role: .instrumental)
    }
    let landmarks = (0..<80).map { index in
        ArrangementLandmark(frame: Double(index * 4800), name: "Vocal entry", kind: .vocal)
    }
    return TrackArrangement(sections: sections, landmarks: landmarks, musicalEnd: 441000, rhythmicEnd: nil)
}

@Test func sharedArrangementFitsLongMixWithoutRemovingEvidence() throws {
    let track = try sharedTrack(1, savedDeep: true)
    let original = largeSharedArrangement()
    let large = SharedTrackArrangement(analysis: track.analysis, arrangement: original)
    let plain = try JSONEncoder().encode(large)
    #expect(plain.count > SharedAnalysisCatalogue.maximumBytes)
    #expect(throws: (any Error).self) { try SharedTrackArrangement.decode(plain) }
    let data = try large.encoded()
    #expect(data.count <= SharedAnalysisCatalogue.maximumBytes)
    let result = try SharedTrackArrangement.decode(data)
    #expect(result.audio == large.audio)
    #expect(result.recordName == large.recordName)
    #expect(result.arrangement == original)
    let accepted = SharedTrackArrangement.resolve([large.recordName: data], for: track)
    #expect(accepted?.version == large.version)
    let other = try sharedTrack(2)
    let wrong = SharedTrackArrangement.recordName(for: other.analysis)
    #expect(SharedTrackArrangement.resolve([wrong: data], for: other) == nil)
    var short = original
    short.sections = Array(short.sections.prefix(2))
    short.landmarks = []
    let small = SharedTrackArrangement(analysis: track.analysis, arrangement: short)
    #expect(try small.encoded() == JSONEncoder.sorted.encode(small))
}

@Test func sharedArrangementPreservesDenseMarkerIDsWithinTheRecordLimit() throws {
    let track = try sharedTrack(1)
    var sections: [ArrangementSection] = []
    var markers: [ArrangementLandmark] = []
    for i in 0..<960 {
        let frame = Double(i * 450)
        sections.append(.init(start: frame, end: frame + 450, role: .verse))
        markers.append(.init(frame: frame, name: "Vocal entry", kind: .vocal))
    }
    let original = TrackArrangement(sections: sections, landmarks: markers, musicalEnd: 441000, rhythmicEnd: nil)
    let value = SharedTrackArrangement(analysis: track.analysis, arrangement: original)
    let bytes = try value.encoded()
    try #require(bytes.count <= SharedAnalysisCatalogue.maximumBytes)
    let result = try SharedTrackArrangement.decode(bytes)
    #expect(result.audio == value.audio && result.recordName == value.recordName)
    #expect(result.arrangement == original)
    #expect(try result.encoded() == bytes)
    let fields = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    var body = try #require(fields["arrangement"] as? [String: Any])
    let size = try #require(body["uuidBytes"] as? Int)
    #expect(size == 16 * (sections.count + markers.count))
    for invalid in [0, -16, 1, size - 16, size + 16, Int.max, Int.min] {
        body["uuidBytes"] = invalid
        var record = fields
        record["arrangement"] = body
        let bad = try JSONSerialization.data(withJSONObject: record)
        #expect(throws: (any Error).self) { try SharedTrackArrangement.decode(bad) }
        #expect(SharedTrackArrangement.resolve([value.recordName: bad], for: track) == nil)
    }
    var duplicate = original
    duplicate.landmarks[1].id = duplicate.landmarks[0].id
    #expect(throws: (any Error).self) {
        try SharedTrackArrangement(analysis: track.analysis, arrangement: duplicate).encoded()
    }
    let foreign = try sharedTrack(2)
    let wrong = SharedTrackArrangement.recordName(for: foreign.analysis)
    #expect(SharedTrackArrangement.resolve([wrong: bytes], for: foreign) == nil)
}

@Test func sharedArrangementRejectsInvalidCompressedRecords() throws {
    let track = try sharedTrack(1)
    let large = SharedTrackArrangement(analysis: track.analysis, arrangement: largeSharedArrangement())
    let data = try large.encoded()
    let fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let body = try #require(fields["arrangement"] as? [String: Any])
    let count = try #require(body["bytes"] as? Int)
    let text = try #require(body["zlibV1"] as? String)
    let stream = try #require(Data(base64Encoded: text))

    func reject(_ bytes: Data, _ size: Int, outer: [String: Any]? = nil) throws {
        var record = outer ?? fields
        record["arrangement"] = ["bytes": size, "zlibV1": bytes.base64EncodedString()]
        let invalid = try JSONSerialization.data(withJSONObject: record)
        try #require(invalid.count <= SharedAnalysisCatalogue.maximumBytes)
        #expect(throws: (any Error).self) { try SharedTrackArrangement.decode(invalid) }
        #expect(SharedTrackArrangement.resolve([large.recordName: invalid], for: track) == nil)
    }
    try reject(stream, -1)
    try reject(stream, count - 1)
    try reject(stream, count + 1)
    try reject(stream, Int.max)
    try reject(Data(), count)
    try reject(stream.dropLast(), count)
    try reject(stream + Data([0]), count)
    var wrong = fields
    wrong["version"] = 6
    try reject(stream, count, outer: wrong)
    var audio = try #require(fields["audio"] as? [String: Any])
    audio["frameCount"] = 441001
    wrong = fields
    wrong["audio"] = audio
    try reject(stream, count, outer: wrong)

    var manual = large.arrangement
    manual.sections[0].locked = true
    let edited = SharedTrackArrangement(analysis: track.analysis, arrangement: manual)
    #expect(throws: (any Error).self) { try edited.encoded() }
    let raw = try JSONEncoder.sorted.encode(edited)
    var length = compressBound(uLong(raw.count))
    var compressed = Data(count: Int(length))
    let status = compressed.withUnsafeMutableBytes { output in
        raw.withUnsafeBytes { input in
            compress2(output.bindMemory(to: Bytef.self).baseAddress, &length,
                input.bindMemory(to: Bytef.self).baseAddress, uLong(raw.count), Z_BEST_COMPRESSION)
        }
    }
    try #require(status == Z_OK)
    try reject(compressed.prefix(Int(length)), raw.count)
}
