import CloudKit
import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

@Test func repeatedAnalysisKeepsTheSavedArrangementForTheSameAudio() throws {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { root.deleteLastPathComponent() }
    let url = root.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-b-120-pickup.wav")
    func analyse() throws -> Track {
        try Track(title: "Pickup", mediaFilename: url.lastPathComponent, analysis: AudioAnalyzer.analyze(url: url))
    }
    let first = try analyse()
    let grid = try #require(first.grid)
    #expect(abs(grid.bpm - 120) < 0.25)
    #expect(abs(grid.anchorFrame - 11025) <= 441)
    print("Pickup grid bpm=\(grid.bpm) frame=\(grid.anchorFrame) bar=\(grid.downbeatOffset)")
    let end = Double(first.analysis.frameCount)
    let published = SharedTrackArrangement(analysis: first.analysis, arrangement: .init(
        sections: [.init(start: 0, end: end, role: .intro)], landmarks: [], musicalEnd: end, rhythmicEnd: nil))
    let replies = [published.recordName: try published.encoded()]
    let match = try #require(SharedTrackArrangement.resolve(replies, for: first))
    let cache = ArrangementCache(
        version: MusicalStructureAnalyzer.version, content: first.analysis.contentSHA256,
        configuration: first.analysis.configurationID, context: .init(track: first),
        arrangement: match.arrangement, automaticCues: [:])
    let saved = try JSONDecoder().decode(ArrangementCache.self, from: JSONEncoder().encode(cache))
    #expect(saved.isCurrent(for: first.analysis, context: .init(track: first)))
    for _ in 0..<2 {
        let next = try analyse()
        #expect(SharedAnalysisCatalogue.recordName(for: next.analysis)
            == SharedAnalysisCatalogue.recordName(for: first.analysis))
        #expect(SharedTrackArrangement.resolve(replies, for: next)?.recordName == published.recordName)
        #expect(next.grid == grid)
        #expect(next.analysis.gridResidualMilliseconds == first.analysis.gridResidualMilliseconds)
        let current = saved.isCurrent(for: next.analysis, context: .init(track: next))
        #expect(current)
    }
}

@Test @MainActor func automaticSharingDefersLoadedTracksAndPreservesLocalCues() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture",
        contentSHA256: String(repeating: "a", count: 64), sampleRate: 44100, frameCount: 441000,
        channelCount: 2, waveformFramesPerBin: 441, waveform: [], bpm: 120, beatAnchorFrame: 0,
        tempoConfidence: 1, key: .init(tonic: 0, mode: .major), keyConfidence: 1, chroma: [], timbre: [])
    var track = try Track(title: "Shared", mediaFilename: "shared.wav", analysis: analysis)
    track.preparation.gridWasEditedByUser = true
    track.preparation.correctedKey = .init(tonic: 4, mode: .minor)
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    var performance = PerformancePreparation()
    performance.cues[track.id] = [2: .init(frame: 1000)]
    performance.traktorCueHistory = [track.id: .init(protectedEmptySlots: [0, 1])]
    try performance.save(to: root.appendingPathComponent("performance.json"))
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    var remote = track
    remote.analysis.deepBeatAnalysis = .init(
        audio: .init(analysis), profile: .current,
        coveredFrames: analysis.frameCount, windowCount: 1, candidate: nil)
    let vault = try CloudPreparationVault(root: root.appendingPathComponent("account"))
    let revision = try vault.retain(.analysisOnly(track: remote, arrangement: nil))
    let transfer = CloudPreparationSync.Result(root: vault.root, revisions: [revision], message: "Downloaded")
    model.loaded[.a] = track.id
    try await model.adoptAutomaticCloudResults(transfer)
    #expect(model.library.track(id: track.id)?.analysis.deepBeatAnalysis == nil)
    #expect(!model.automaticCloudRead.contains(revision.id))
    model.loaded.removeAll()
    model.nativeMusic.activeTrackID = track.id
    try await model.adoptAutomaticCloudResults(transfer)
    #expect(model.library.track(id: track.id)?.analysis.deepBeatAnalysis == nil)
    model.nativeMusic.activeTrackID = nil
    try await model.adoptAutomaticCloudResults(transfer)
    var expected = remote.analysis.deepBeatAnalysis
    expected?.completedAt = revision.savedAt
    #expect(model.library.track(id: track.id)?.analysis.deepBeatAnalysis == expected)
    #expect(model.library.track(id: track.id)?.preparation == track.preparation)
    #expect(model.performance.cues == performance.cues)
    #expect(model.performance.traktorCueHistory == performance.traktorCueHistory)
    let savedRevision = model.library.revision
    try await model.adoptAutomaticCloudResults(transfer)
    #expect(model.library.revision == savedRevision)
    #expect(try store.load().tracks[0].analysis.deepBeatAnalysis != nil)
    #expect(try CloudPreparationVault(root: root.appendingPathComponent("RecoveryVersions")).list().count == 1)
    await model.finishForShutdown()
}

@Test @MainActor func automaticSharingAdoptsSectionsForThePlaybackGridAndKeepsCorrections() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture",
        contentSHA256: String(repeating: "a", count: 64), sampleRate: 44100, frameCount: 441000,
        channelCount: 2, waveformFramesPerBin: 441, waveform: [], bpm: 120, beatAnchorFrame: 0,
        tempoConfidence: 1, key: .init(tonic: 0, mode: .major), keyConfidence: 1, chroma: [], timbre: [])
    let track = try Track(title: "Shared", mediaFilename: "shared.wav", analysis: analysis)
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let previous = ArrangementCache(
        version: MusicalStructureAnalyzer.version - 1,
        content: analysis.contentSHA256, configuration: analysis.configurationID,
        context: .init(track: track),
        arrangement: .init(
            sections: [.init(start: 0, end: 441000, name: "User intro", locked: true)],
            landmarks: [], musicalEnd: 441000, rhythmicEnd: nil))
    try previous.write(to: model.arrangementURL(track.id))
    var deep = DeepBeatAnalysis(
        audio: .init(analysis), profile: .current,
        coveredFrames: analysis.frameCount, windowCount: 1,
        candidate: .init(.init(bpm: 120, firstBar: 0, beatAgreement: 0.99, barAgreement: 0.99, residualMilliseconds: 5))
    )
    deep.completedAt = Date(timeIntervalSinceReferenceDate: 1000)
    let remote = try track.adoptingDeepAnalysis(deep)
    let incoming = ArrangementCache(
        version: MusicalStructureAnalyzer.version,
        content: analysis.contentSHA256, configuration: analysis.configurationID,
        context: previous.context,
        arrangement: .init(
            sections: [.init(start: 0, end: 441000, name: "Detected section")],
            landmarks: [], musicalEnd: 441000, rhythmicEnd: nil),
        automaticCues: [:], rhythmProfile: nil)
    let vault = try CloudPreparationVault(root: root.appendingPathComponent("account"))
    let revision = try vault.retain(.analysisOnly(track: remote, arrangement: JSONEncoder().encode(incoming)))
    try await model.adoptAutomaticCloudResults(.init(root: vault.root, revisions: [revision], message: "Downloaded"))
    let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: model.arrangementURL(track.id)))
    #expect(saved.rhythmProfile == nil)
    #expect(saved.version == MusicalStructureAnalyzer.version)
    #expect(saved.arrangement.sections[0].name == "User intro")
    #expect(saved.arrangement.sections[0].locked)
    #expect(model.library.track(id: track.id)?.analysis.deepBeatAnalysis == deep)
    #expect(model.library.track(id: track.id)?.analysis.acceptedDeepBeatAnalysis == nil)
    #expect(model.performance.cues[track.id] == nil)
    await model.finishForShutdown()
}

@Test @MainActor func sharedCatalogueHonoursDownloadConsentWithoutAnyPlaylists() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture", contentSHA256: String(repeating: "a", count: 64),
        sampleRate: 44100, frameCount: 441000, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "outside"),
                                title: "Download", artist: "", assetURL: root, availability: .available)
    var track = try Track(title: item.title, mediaFilename: "song.wav", analysis: analysis)
    track.musicLibrarySources = [item.source]
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.musicLibraryCatalog = .init(items: [item], playlists: [])
    let name = SharedAnalysisCatalogue.recordName(for: analysis)
    let deep = DeepBeatAnalysis(audio: .init(analysis), profile: .current, coveredFrames: analysis.frameCount,
                                windowCount: 1, candidate: nil)
    let data = try JSONEncoder().encode(deep)
    let cursor = root.appendingPathComponent(".shared-analysis-downloads-offset-v1.json")
    let original = root.appendingPathComponent(".shared-analysis-offset-v1.json")
    try Data("17".utf8).write(to: original)
    var include = false
    try await model.checkSharedAnalysisCatalogue(includeOtherDownloads: { include }, enabled: { true }) { _ in
        Issue.record("The playlist setting requested a track outside every playlist.")
        return [:]
    }
    let cancelled = Task { @MainActor in
        try await model.checkSharedAnalysisCatalogue(includeOtherDownloads: { true }, enabled: { true }) { _ in
            withUnsafeCurrentTask { $0?.cancel() }
            return [name: data]
        }
    }
    do {
        try await cancelled.value
        Issue.record("The catalogue accepted a reply after cancellation.")
    } catch is CancellationError {}
    #expect(model.sharedAnalysisRetryAt == .distantPast)
    include = true
    try await model.checkSharedAnalysisCatalogue(includeOtherDownloads: { include }, enabled: { true }) { names in
        #expect(names.contains(name))
        include = false
        return [name: data]
    }
    #expect(!include && !FileManager.default.fileExists(atPath: cursor.path))
    #expect(try store.load().tracks[0].analysis.deepBeatAnalysis == nil)
    try await model.checkSharedAnalysisCatalogue(includeOtherDownloads: { true }, enabled: { true }) { names in
        #expect(names.contains(name))
        return [name: data]
    }
    #expect(try store.load().tracks[0].analysis.deepBeatAnalysis == deep)
    #expect(try Data(contentsOf: original) == Data("17".utf8))
    #expect(try Data(contentsOf: cursor) == Data("0".utf8))
    await model.finishForShutdown()
}

@Test @MainActor func sharedCatalogueUpgradesOlderRhythmAndKeepsAResultSavedDuringLookup() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let current = DeepAnalysisProfile.current
    let older = DeepAnalysisProfile(
        generation: current.generation - 1, model: current.model, weightsSHA256: current.weightsSHA256,
        conversion: current.conversion, preprocessing: current.preprocessing, decisionPolicy: current.decisionPolicy - 1,
        upgradeBenefit: "Fixture")
    func result(for analysis: AudioAnalysis, profile: DeepAnalysisProfile = .current) -> DeepBeatAnalysis {
        .init(audio: .init(analysis), profile: profile, coveredFrames: analysis.frameCount, windowCount: 1, candidate: nil)
    }
    let items = (1...3).map { number in
        MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: String(number)), title: "Track \(number)",
            artist: "", assetURL: root, availability: .available)
    }
    var library = LibrarySnapshot()
    library.tracks = try items.enumerated().map { index, item in
        var analysis = AudioAnalysis(
            implementation: "fixture", configurationID: "fixture", contentSHA256: String(format: "%064x", index + 1),
            sampleRate: 44100, frameCount: 441000, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
            bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        analysis.deepBeatAnalysis = result(for: analysis, profile: index < 2 ? older : current)
        var track = try Track(title: item.title, mediaFilename: "\(index).wav", analysis: analysis)
        track.musicLibrarySources = [item.source]
        track.preparation.gridLocked = true
        track.preparation.correctedKey = .init(tonic: 4, mode: .minor)
        return track
    }
    let target = library.tracks[0], concurrent = library.tracks[1], upToDate = library.tracks[2]
    let targetName = SharedAnalysisCatalogue.recordName(for: target.analysis)
    let concurrentName = SharedAnalysisCatalogue.recordName(for: concurrent.analysis)
    let currentName = SharedAnalysisCatalogue.recordName(for: upToDate.analysis)
    try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.musicLibraryCatalog = .init(items: items, playlists: [.init(id: "set", name: "Set", itemIDs: items.map(\.id))])
    let cues = [3: PerformanceCue(frame: 22050, sectionName: "Manual")]
    model.performance.cues[target.id] = cues

    let newResult = result(for: target.analysis)
    var localResult = result(for: concurrent.analysis)
    localResult.completedAt = Date(timeIntervalSinceReferenceDate: 2000)
    var remoteResult = localResult
    remoteResult.completedAt = Date(timeIntervalSinceReferenceDate: 3000)
    try await model.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
        #expect(names.contains(targetName) && names.contains(concurrentName) && !names.contains(currentName))
        let service = try await model.service
        model.adoptLibrary(try await service.adoptDeepAnalysis(localResult, trackID: concurrent.id))
        return [targetName: try JSONEncoder().encode(newResult), concurrentName: try JSONEncoder().encode(remoteResult)]
    }
    let reopened = try store.load(includeWaveforms: false)
    let upgraded = try #require(reopened.track(id: target.id))
    #expect(upgraded.analysis.deepBeatAnalysis == newResult)
    #expect(upgraded.preparation == target.preparation && model.performance.cues[target.id] == cues)
    #expect(reopened.track(id: concurrent.id)?.analysis.deepBeatAnalysis == localResult)
    #expect(reopened.track(id: upToDate.id) == upToDate)
    await model.finishForShutdown()
}

@Test(arguments: [6, 8]) @MainActor
func sharedCatalogueRecoversCurrentRhythmSectionsAfterAnInterruptedSave(version: Int) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    var analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture", contentSHA256: String(repeating: "a", count: 64),
        sampleRate: 44100, frameCount: 441000, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    analysis.deepBeatAnalysis = .init(audio: .init(analysis), profile: .current,
                                     coveredFrames: analysis.frameCount, windowCount: 1, candidate: nil)
    var track = try Track(title: "Prepared", mediaFilename: "prepared.caf", analysis: analysis)
    track.preparation.gridLocked = true
    track.preparation.correctedKey = .init(tonic: 4, mode: .minor)
    let source = MusicLibrarySource(platform: .iosMusic, persistentID: "7")
    track.musicLibrarySources = [source]
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let item = MusicLibraryItem(source: source, title: track.title, artist: "", assetURL: root, availability: .available)
    let catalog = MusicLibraryCatalog(items: [item], playlists: [.init(id: "set", name: "Set", itemIDs: [item.id])])
    let arrangement = TrackArrangement(sections: [
        .init(start: 0, end: 88200, role: .intro, name: "Rhythmic intro"),
        .init(start: 88200, end: Double(analysis.frameCount), role: .verse),
    ], landmarks: [], musicalEnd: Double(analysis.frameCount), rhythmicEnd: nil)
    let shared = SharedTrackArrangement(analysis: analysis, arrangement: arrangement)
    let currentPayloads = [shared.recordName: try shared.encoded()]
    var legacy = try #require(JSONSerialization.jsonObject(with: shared.encoded()) as? [String: Any])
    legacy["version"] = 6
    let savedName = SharedTrackArrangement.lookupNames(for: analysis)[version == 6 ? 1 : 0]
    let payloads = version == 6 ? [savedName: try JSONSerialization.data(withJSONObject: legacy)] : currentPayloads
    let pending = PendingSharedArrangement(root: root, track: track)
    let cursor = root.appendingPathComponent(".shared-analysis-offset-v1.json")

    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.musicLibraryCatalog = catalog
    let cue = PerformanceCue(frame: 22050, sectionName: "Manual")
    model.performance.cues[track.id] = [3: cue]
    let file = model.arrangementURL(track.id)
    try await model.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: {
        // A deck load starts after the verified reply reaches disk and before the section save.
        if pending.hasSavedReply { model.preparingPlayback.insert(.b) }
        return true
    }) { names in
        #expect(names.contains(savedName))
        #expect(!names.contains(SharedAnalysisCatalogue.recordName(for: analysis)))
        return payloads
    }
    #expect(model.preparingPlayback.contains(.b))
    model.preparingPlayback.remove(.b)
    await model.finishForShutdown()
    #expect(!FileManager.default.fileExists(atPath: cursor.path))
    #expect(!FileManager.default.fileExists(atPath: file.path))
    try #require(pending.hasSavedReply)

    let retry = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    retry.musicLibraryCatalog = catalog
    retry.preparingPlayback.insert(.b)
    try await retry.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { _ in
        Issue.record("The catalogue requested a page during a deck load.")
        return [:]
    }
    #expect(!FileManager.default.fileExists(atPath: file.path) && pending.hasSavedReply)
    retry.preparingPlayback.remove(.b)
    var upgraded = false
    try await retry.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
        try #require(version == 6)
        #expect(names == [shared.recordName])
        let recovered = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file))
        #expect(recovered.migratedFromVersion == 6)
        #expect(recovered.automaticCues?.isEmpty == false)
        upgraded = true
        return currentPayloads
    }
    let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file))
    let expected = try #require(SharedTrackArrangement.resolve(currentPayloads, for: track))
    #expect(saved.arrangement == expected.arrangement && saved.automaticCues?.isEmpty == false)
    #expect(upgraded == (version == 6) && saved.migratedFromVersion == nil)
    #expect(retry.library.track(id: track.id)?.preparation == track.preparation)
    #expect(retry.library.track(id: track.id)?.analysis.deepBeatAnalysis == analysis.deepBeatAnalysis)
    #expect(retry.performance.cues[track.id]?[3] == cue)
    #expect(!pending.hasSavedReply)
    #expect(try Data(contentsOf: cursor) == Data("0".utf8))
    await retry.finishForShutdown()
}

private enum DeckSectionCache: CaseIterable {
    case missing, current, older, provisional
}

@Test(arguments: [6, 8], DeckSectionCache.allCases) @MainActor
private func deckReopensSavedSharedSectionsDuringPeerPlayback(version: Int, existing: DeckSectionCache) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture", contentSHA256: String(repeating: "a", count: 64),
        sampleRate: 44100, frameCount: 441000, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    var track = try Track(title: "Prepared", mediaFilename: "prepared.caf", analysis: analysis)
    track.preparation.gridLocked = true
    track.preparation.correctedKey = .init(tonic: 4, mode: .minor)
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let shared = SharedTrackArrangement(analysis: analysis, arrangement: .init(sections: [
        .init(start: 0, end: 88200, role: .intro),
        .init(start: 88200, end: 441000, role: .verse),
    ], landmarks: [], musicalEnd: 441000, rhythmicEnd: nil))
    var fields = try #require(JSONSerialization.jsonObject(with: shared.encoded()) as? [String: Any])
    fields["version"] = version
    let data = try JSONSerialization.data(withJSONObject: fields)
    let name = try #require(SharedTrackArrangement.lookupNames(for: analysis).first { $0.hasPrefix("structure-v\(version)-") })
    let reply = try #require(SharedTrackArrangement.resolve([name: data], for: track))
    let pending = PendingSharedArrangement(root: root, track: track)
    try pending.retain(reply)
    let directory = root.appendingPathComponent(".shared-analysis-pending")
    let original = try #require(FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)

    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), automaticTraktorSources: [])
    let core = model.playback.core
    let peer = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 65536), sampleRate: 44100)
    let generation = try core.load(peer, deck: .b, grid: nil, synced: false)
    try core.play(deck: .b, generation: generation)
    _ = core.renderOffline(frames: 512)
    model.refreshPlayback()
    try #require(core.snapshot()?.b.phase == .playing)
    model.loaded[.a] = track.id
    let manualCue = PerformanceCue(frame: 22050, sectionName: "Manual")
    model.performance.cues[track.id] = [3: manualCue]
    let arrangementSource = try #require(track.arrangementSource)
    let cacheURL = model.arrangementURL(track.id)

    let expected: TrackArrangement
    switch existing {
    case .current:
        expected = .init(sections: [.init(start: 0, end: 441000, role: .intro, name: "My section", locked: true)],
                         landmarks: [], musicalEnd: 441000, rhythmicEnd: nil)
        let cache = ArrangementCache(
            version: MusicalStructureAnalyzer.version, content: analysis.contentSHA256,
            configuration: analysis.configurationID, context: .init(track: track), arrangement: expected,
            automaticCues: [:])
        try cache.write(to: cacheURL)
    case .older, .provisional:
        let marker = ArrangementLandmark(frame: 22050, name: "Manual landmark", kind: .vocal, state: .accepted, locked: true)
        let older = TrackArrangement(sections: [.init(start: 0, end: 441000, role: .unknown)],
                                     landmarks: [marker], musicalEnd: 441000, rhythmicEnd: nil)
        if existing == .older {
            let cache = ArrangementCache(content: analysis.contentSHA256,
                                         configuration: "older", arrangement: older)
            try cache.write(to: cacheURL)
        } else {
            model.arrangements[arrangementSource] = older
            model.arrangementVersions[arrangementSource] = 1
        }
        await model.prepareArrangement(deck: .a, useSavedSharedReply: { false })
        #expect(model.arrangements[track] == older)
        var corrected = reply.arrangement
        corrected.landmarks.append(marker)
        expected = corrected
    case .missing:
        expected = reply.arrangement
        await model.prepareArrangement(deck: .a, useSavedSharedReply: { false })
        #expect(model.arrangements[track] == nil)

        var different = try #require(fields["audio"] as? [String: Any])
        different["sha256"] = String(repeating: "b", count: 64)
        fields["audio"] = different
        try JSONSerialization.data(withJSONObject: fields).write(to: original)
        await model.prepareArrangement(deck: .a, useSavedSharedReply: { true })
        #expect(model.arrangements[track] == nil)
        try data.write(to: original)
    }

    let cacheBytes = try? Data(contentsOf: cacheURL)
    #expect(await model.hasCurrentLibraryArrangement(track) == (existing == .current))
    await model.prepareArrangement(deck: .a, useSavedSharedReply: { true })
    #expect(model.arrangements[track] == expected)
    #expect(model.arrangementVersions[arrangementSource] == MusicalStructureAnalyzer.version)
    let cues = try #require(model.performance.cues[track.id])
    #expect(cues[3] == manualCue)
    if existing != .current { #expect(cues.values.contains { $0.frame == 88200 }) }
    #expect(model.library.track(id: track.id)?.preparation == track.preparation)
    #expect((try? Data(contentsOf: cacheURL)) == cacheBytes)
    #expect(try Data(contentsOf: original) == data)
    #expect(model.nativeMusic.loads.isEmpty && model.arrangementTasks.isEmpty)
    #expect(core.snapshot()?.a.phase == .empty && core.snapshot()?.b.phase == .playing)
    await model.finishForShutdown()
}

@Test(arguments: [6, 8], [false, true]) @MainActor
func sharedCatalogueRepairsEmptySectionsAndKeepsManualEdits(version: Int, empty: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    var analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture", contentSHA256: String(repeating: "a", count: 64),
        sampleRate: 44100, frameCount: 441000, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    analysis.deepBeatAnalysis = .init(audio: .init(analysis), profile: .current,
                                      coveredFrames: analysis.frameCount, windowCount: 1, candidate: nil)
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "7"),
                                title: "Song", artist: "", assetURL: root, availability: .available)
    var track = try Track(title: item.title, mediaFilename: "song.wav", analysis: analysis)
    track.musicLibrarySources = [item.source]
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.musicLibraryCatalog = .init(items: [item], playlists: [.init(id: "set", name: "Set", itemIDs: [item.id])])
    let file = model.arrangementURL(track.id)
    let mark = ArrangementLandmark(frame: 22050, name: "Manual", state: .accepted, locked: true)
    let manual = ArrangementSection(start: 0, end: 441000, name: "My section", locked: true)
    let sections = empty ? [] : [manual]
    let cache = ArrangementCache(
        version: MusicalStructureAnalyzer.version, content: analysis.contentSHA256,
        configuration: analysis.configurationID, context: .init(track: track),
        arrangement: .init(sections: sections, landmarks: [mark], musicalEnd: 441000, rhythmicEnd: nil),
        automaticCues: SectionCueAllocator.allocate(sections: sections, existing: [:], alreadyPrepared: false))
    try cache.write(to: file)
    let original = try Data(contentsOf: file)
    #expect(await model.hasCurrentLibraryArrangement(track) == !empty)
    let output = root.appendingPathComponent("audit")
    try await DeviceAnalysisAudit.run(root: root, catalog: .init(items: [], playlists: []), output: output)
    let issues = try JSONDecoder().decode([String: [String]].self,
        from: Data(contentsOf: output.appendingPathComponent("stored.json")))
    #expect(issues[track.id]?.contains("structureOrCues") == empty)

    let incoming = SharedTrackArrangement(analysis: analysis, arrangement: .init(
        sections: [.init(start: 0, end: 176400, role: .intro), .init(start: 176400, end: 441000, role: .verse)],
        landmarks: [], musicalEnd: 441000, rhythmicEnd: nil))
    let names = SharedTrackArrangement.lookupNames(for: analysis)
    var requested = Set<String>()
    try await model.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { keys in
        requested = Set(keys)
        var fields = try #require(JSONSerialization.jsonObject(with: incoming.encoded()) as? [String: Any])
        fields["version"] = version
        return [names[version == 6 ? 1 : 0]: try JSONSerialization.data(withJSONObject: fields)]
    }
    await model.finishForShutdown()
    #expect(requested == (empty ? Set(names) : []))
    let bytes = try Data(contentsOf: file)
    if !empty { #expect(bytes == original) }
    let saved = try JSONDecoder().decode(ArrangementCache.self, from: bytes)
    #expect(saved.arrangement.landmarks == [mark])
    #expect(saved.arrangement.sections == (empty ? incoming.arrangement.sections : [manual]))
    #expect(saved.migratedFromVersion == (empty && version == 6 ? 6 : nil))
    if empty { #expect(saved.automaticCues?[1]?.frame == 176400) }
}

private enum SavedOpening {
    case original, missing, truncated, differentAudio
}

private enum RecoveryWaveform {
    case none, missing, damaged
}

@Test(arguments: [6, 8], [false, true]) @MainActor
func sharedCatalogueRestoresAnOpeningAfterRhythmArrivesLater(version: Int, earlierApp: Bool) async throws {
    try await checkLateRhythm(version: version, saved: earlierApp ? .missing : .original)
}

@Test(arguments: [6, 8], [false, true]) @MainActor
func sharedCatalogueRequestsAnotherOpeningWhenTheSavedReplyIsInvalid(version: Int, differentAudio: Bool) async throws {
    try await checkLateRhythm(version: version, saved: differentAudio ? .differentAudio : .truncated)
}

@Test(arguments: [6, 8], [false, true]) @MainActor
func sharedCatalogueRetriesAnOpeningAfterWaveformRepair(version: Int, earlierApp: Bool) async throws {
    try await checkLateRhythm(version: version, saved: earlierApp ? .missing : .original, waveform: .missing)
}

@Test(arguments: [6, 8]) @MainActor
func sharedCatalogueDefersADamagedWaveformUntilRepair(version: Int) async throws {
    try await checkLateRhythm(version: version, saved: .original, waveform: .damaged, offline: true)
}

@Test(arguments: [6, 8], [false, true]) @MainActor
func sharedCatalogueUsesTheSavedOpeningWhenOffline(version: Int, earlierApp: Bool) async throws {
    try await checkLateRhythm(version: version, saved: earlierApp ? .missing : .original, waveform: .missing, offline: true)
}

@Test(arguments: [6, 8], [false, true]) @MainActor
func sharedCatalogueRetainsAnOpeningUntilOlderRhythmUpgrades(version: Int, earlierApp: Bool) async throws {
    try await checkLateRhythm(version: version, saved: earlierApp ? .missing : .original, olderRhythm: true)
}

@Test(arguments: [6, 8]) @MainActor
func sharedCatalogueRecoversAnUpgradedOpeningAfterWaveformRepair(version: Int) async throws {
    try await checkLateRhythm(version: version, saved: .original, waveform: .damaged, offline: true, olderRhythm: true)
}

@Test(arguments: [6, 8]) @MainActor
func libraryRecoversAnUpgradedOpeningWithoutOpeningAudio(version: Int) async throws {
    try await checkLateRhythm(version: version, saved: .original, waveform: .damaged,
                              olderRhythm: true, libraryRecovery: true)
}

@Test(arguments: [6, 8], [false, true]) @MainActor
func sharedCatalogueRecoversSectionsAfterTheDeckWriteFails(version: Int, offline: Bool) async throws {
    try await checkSharedWriteFailure(version: version, offline: offline, partial: false)
}

@Test(arguments: [6, 8], [false, true]) @MainActor
func sharedCatalogueKeepsTheServiceDelayWhenAWriteFails(version: Int, offline: Bool) async throws {
    try await checkSharedWriteFailure(version: version, offline: offline, partial: true)
}

private enum SharedWriteReply: CaseIterable {
    case downloaded, retained, mixed, mixedPartial

    var requestsReadySections: Bool { self == .mixed || self == .mixedPartial }
}

@Test(arguments: SharedWriteReply.allCases) @MainActor
private func sharedCatalogueKeepsSectionsWhenRhythmCannotSave(delivery: SharedWriteReply) async throws {
    let retained = delivery != .downloaded
    let files = FileManager.default
    let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    var tracks: [Track] = []
    var items: [MusicLibraryItem] = []
    var sections: [String: Data] = [:]
    var rhythms: [String: Data] = [:]
    for (index, hash) in ["a", "b", "c"].enumerated() {
        let analysis = AudioAnalysis(
            implementation: "fixture", configurationID: "fixture", contentSHA256: String(repeating: hash, count: 64),
            sampleRate: 44100, frameCount: 441000, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
            bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: .init(tonic: 0, mode: .major),
            keyConfidence: 1, chroma: [], timbre: [])
        let source = MusicLibrarySource(platform: .iosMusic, persistentID: "\(index)")
        var track = try Track(title: "Recording \(index)", mediaFilename: "\(index).wav", analysis: analysis)
        track.musicLibrarySources = [source]
        let rhythm = DeepBeatAnalysis(audio: .init(analysis), profile: .current,
            coveredFrames: analysis.frameCount, windowCount: 1, candidate: nil)
        if index == 0 {
            rhythms[SharedAnalysisCatalogue.recordName(for: analysis)] = try JSONEncoder().encode(rhythm)
        } else if index == 1 {
            track = try track.adoptingDeepAnalysis(rhythm)
        }
        let reply = SharedTrackArrangement(analysis: analysis, arrangement: .init(
            sections: [.init(start: 0, end: 176400, role: .intro), .init(start: 176400, end: 441000, role: .verse)],
            landmarks: [], musicalEnd: 441000, rhythmicEnd: nil))
        sections[reply.recordName] = try reply.encoded()
        if retained, index != 1 || !delivery.requestsReadySections {
            let resolved = try #require(SharedTrackArrangement.resolve(sections, for: track))
            try PendingSharedArrangement(root: root, track: track).retain(resolved)
        }
        tracks.append(track)
        items.append(.init(source: source, title: track.title, artist: "", assetURL: root, availability: .available))
    }
    let pendingRhythm = PendingSharedRhythm(root: root)
    if retained {
        for (name, data) in rhythms { try pendingRhythm.retain(data, named: name) }
    }
    var library = LibrarySnapshot()
    library.tracks = tracks
    _ = try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), automaticTraktorSources: [])
    model.musicLibraryCatalog = .init(items: items, playlists: [.init(id: "set", name: "Set", itemIDs: items.map(\.id))])
    let backup = root.appendingPathComponent("original-workspace.json")
    try files.moveItem(at: store.libraryURL, to: backup)
    try files.createDirectory(at: store.libraryURL, withIntermediateDirectories: false)
    let dependent = try #require(tracks.first)
    let ready = try #require(tracks.dropFirst().first)
    let noRhythmReply = try #require(tracks.last)
    let readyName = SharedTrackArrangement.recordName(for: ready.analysis)
    var lookedUpReadySections = false
    let start = Date()
    do {
        try await model.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
            if delivery.requestsReadySections {
                #expect(Set(names) == Set(SharedTrackArrangement.lookupNames(for: ready.analysis)))
                lookedUpReadySections = true
                let replies = [readyName: try #require(sections[readyName])]
                if delivery == .mixedPartial {
                    let delayed = try #require(names.first { $0 != readyName })
                    return try sharedCatalogueTestReplies(for: names, payloads: replies, delaying: delayed)
                }
                return replies
            }
            #expect(!retained)
            return rhythms.merging(sections) { first, _ in first }.filter { names.contains($0.key) }
        }
        Issue.record("The library write did not report the blocked path.")
    } catch let error as CocoaError {
        #expect(error.filePath == store.libraryURL.path)
    }
    #expect(lookedUpReadySections == delivery.requestsReadySections)
    let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: model.arrangementURL(ready.id)))
    #expect(saved.isCurrent(for: ready.analysis, context: .init(track: ready)))
    #expect(saved.automaticCues?.isEmpty == false)
    #expect(!files.fileExists(atPath: model.arrangementURL(dependent.id).path))
    #expect(PendingSharedArrangement(root: root, track: dependent).hasSavedReply)
    #expect(!PendingSharedArrangement(root: root, track: ready).hasSavedReply)
    if !retained {
        let independent = try JSONDecoder().decode(
            ArrangementCache.self, from: Data(contentsOf: model.arrangementURL(noRhythmReply.id)))
        #expect(independent.isCurrent(for: noRhythmReply.analysis, context: .init(track: noRhythmReply)))
        #expect(independent.automaticCues?.isEmpty == false)
    }
    for (name, data) in rhythms { #expect(pendingRhythm.read(name) == data) }
    #expect(!files.fileExists(atPath: root.appendingPathComponent(".shared-analysis-offset-v1.json").path))
    let delay: TimeInterval = delivery == .mixedPartial ? 601 : 300
    #expect(model.sharedAnalysisRetryAt >= start.addingTimeInterval(delay))
    try files.removeItem(at: store.libraryURL)
    try files.moveItem(at: backup, to: store.libraryURL)
    await model.finishForShutdown()
}

@MainActor private func checkSharedWriteFailure(version: Int, offline: Bool, partial: Bool) async throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture", contentSHA256: String(repeating: "a", count: 64),
        sampleRate: 44100, frameCount: 441000, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: .init(tonic: 0, mode: .major),
        keyConfidence: 1, chroma: [], timbre: [])
    var track = try Track(title: "Song", mediaFilename: "song.wav", analysis: analysis)
    let source = MusicLibrarySource(platform: .iosMusic, persistentID: "7")
    track.musicLibrarySources = [source]
    let item = MusicLibraryItem(source: source, title: track.title, artist: "", assetURL: root, availability: .available)
    let catalog = MusicLibraryCatalog(items: [item], playlists: [.init(id: "set", name: "Set", itemIDs: [item.id])])
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let deep = DeepBeatAnalysis(audio: .init(analysis), profile: .current,
        coveredFrames: analysis.frameCount, windowCount: 1, candidate: nil)
    let rhythm = SharedAnalysisCatalogue.recordName(for: analysis)
    let original = SharedTrackArrangement(analysis: analysis, arrangement: .init(
        sections: [.init(start: 0, end: 176400, role: .intro, name: "Rhythmic intro"),
                   .init(start: 176400, end: 441000, role: .verse)],
        landmarks: [], musicalEnd: 441000, rhythmicEnd: nil))
    let name = SharedTrackArrangement.lookupNames(for: analysis)[version == 6 ? 1 : 0]
    var fields = try #require(JSONSerialization.jsonObject(with: original.encoded()) as? [String: Any])
    fields["version"] = version
    let sections = try JSONSerialization.data(withJSONObject: fields)
    let first = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    first.musicLibraryCatalog = catalog
    let file = first.arrangementURL(track.id)
    let cursor = root.appendingPathComponent(".shared-analysis-offset-v1.json")
    let pending = root.appendingPathComponent(".shared-analysis-pending")
    try files.createDirectory(at: file, withIntermediateDirectories: true)
    let started = Date()
    do {
        try await first.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
            #expect(names.contains(name) && names.contains(rhythm))
            let replies = [name: sections, rhythm: try JSONEncoder().encode(deep)]
            guard partial else { return replies }
            let delayed = try #require(names.first { replies[$0] == nil })
            return try sharedCatalogueTestReplies(for: names, payloads: replies, delaying: delayed)
        }
        Issue.record("The deck write did not report the blocked path.")
    } catch let error as CocoaError {
        #expect(error.filePath == file.path)
    }
    let delay: TimeInterval = partial ? 601 : 300
    #expect(first.sharedAnalysisRetryAt >= started.addingTimeInterval(delay))
    #expect(first.sharedAnalysisRetryAt <= Date().addingTimeInterval(delay))
    try await first.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { _ in
        Issue.record("The catalogue retried the page before the delay ended.")
        return [:]
    }
    #expect(!files.fileExists(atPath: cursor.path))
    await first.finishForShutdown()
    let saved = try #require(try store.load().track(id: track.id))
    #expect(saved.analysis.deepBeatAnalysis == deep)
    try files.removeItem(at: file)
    let next = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    next.musicLibraryCatalog = catalog
    var lookedForUpgrade = false
    try await next.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
        try #require(version == 6)
        #expect(names == [original.recordName])
        let early = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file))
        #expect(early.migratedFromVersion == 6 && early.automaticCues?.isEmpty == false)
        lookedForUpgrade = true
        if offline { throw URLError(.notConnectedToInternet) }
        return [:]
    }
    #expect(lookedForUpgrade == (version == 6))
    #expect(files.fileExists(atPath: cursor.path) == (version == 8 || !offline))
    await next.finishForShutdown()
    try #require(files.fileExists(atPath: file.path))
    let restored = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file))
    let direct = try #require(SharedTrackArrangement.resolve([name: sections], for: saved))
    #expect(restored.arrangement == direct.arrangement)
    #expect(restored.migratedFromVersion == (version == 6 ? 6 : nil))
    #expect(restored.automaticCues?[1]?.frame == 176400)
    #expect(try files.contentsOfDirectory(atPath: pending.path).isEmpty)
}

@Test(arguments: [6, 8], [false, true]) @MainActor
func sharedCatalogueRestoresInterruptedSectionsBeforeRhythm(version: Int, offline: Bool) async throws {
    try await checkLateRhythm(version: version, saved: .original, offline: offline, interrupted: true)
}

@MainActor private func checkLateRhythm(
    version: Int, saved: SavedOpening, waveform: RecoveryWaveform = .none, offline: Bool = false,
    interrupted: Bool = false, olderRhythm: Bool = false, libraryRecovery: Bool = false
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "Beat This small0 fitted grid", configurationID: "fixture",
        contentSHA256: String(repeating: "b", count: 64), sampleRate: 44100, frameCount: 441000,
        channelCount: 2, waveformFramesPerBin: 441,
        waveform: waveform == .none ? [] : Array(repeating: .init(minimum: -1, maximum: 1, rms: 0.5), count: 1000),
        bpm: 120, beatAnchorFrame: 0,
        tempoConfidence: 1, key: .init(tonic: 0, mode: .major), keyConfidence: 1, chroma: [], timbre: [])
    var track = try Track(title: "Opening", mediaFilename: "opening.wav", analysis: analysis)
    if olderRhythm {
        let profile = DeepAnalysisProfile.current
        let older = DeepAnalysisProfile(
            generation: profile.generation - 1, model: profile.model, weightsSHA256: profile.weightsSHA256,
            conversion: profile.conversion, preprocessing: profile.preprocessing, decisionPolicy: profile.decisionPolicy - 1,
            upgradeBenefit: "Fixture")
        track.analysis.deepBeatAnalysis = .init(audio: .init(analysis), profile: older,
            coveredFrames: analysis.frameCount, windowCount: 1, candidate: nil)
    }
    let source = MusicLibrarySource(platform: .iosMusic, persistentID: "7")
    track.musicLibrarySources = [source]
    let item = MusicLibraryItem(source: source, title: track.title, artist: "", assetURL: root, availability: .available)
    let catalog = MusicLibraryCatalog(items: [item], playlists: [.init(id: "set", name: "Set", itemIDs: [item.id])])
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)

    let original = SharedTrackArrangement(analysis: analysis, arrangement: .init(
        sections: [
            .init(start: 0, end: 33075, role: .intro, name: "Rhythmic intro"),
            .init(start: 33075, end: 441000, role: .verse),
        ], landmarks: [], musicalEnd: 441000, rhythmicEnd: nil))
    var fields = try #require(JSONSerialization.jsonObject(with: original.encoded()) as? [String: Any])
    fields["version"] = version
    let name = SharedTrackArrangement.lookupNames(for: analysis)[version == 6 ? 1 : 0]
    let sections = [name: try JSONSerialization.data(withJSONObject: fields)]
    let first = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    first.musicLibraryCatalog = catalog
    try await first.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
        #expect(names.contains(name))
        return sections
    }
    let file = first.arrangementURL(track.id)
    let initial = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file))
    #expect(initial.arrangement.sections.count == 1)
    await first.finishForShutdown()
    let pending = root.appendingPathComponent(".shared-analysis-pending")
    let originals = (try? FileManager.default.contentsOfDirectory(at: pending, includingPropertiesForKeys: nil)) ?? []
    try #require(originals.count == 1)
    let sourceFile = try #require(originals.first)
    #expect(try Data(contentsOf: sourceFile) == sections[name])
    switch saved {
    case .original: break
    case .missing: try FileManager.default.removeItem(at: sourceFile)
    case .truncated: try Data(contentsOf: sourceFile).prefix(12).write(to: sourceFile)
    case .differentAudio:
        var copy = fields
        var other = try #require(fields["audio"] as? [String: Any])
        other["sha256"] = String(repeating: "c", count: 64)
        copy["audio"] = other
        try JSONSerialization.data(withJSONObject: copy).write(to: sourceFile)
    }

    let deep = DeepBeatAnalysis(audio: .init(analysis), profile: .current,
        coveredFrames: analysis.frameCount, windowCount: 1,
        candidate: .init(.init(bpm: 120.001, firstBar: 1.01, beatAgreement: 1, barAgreement: 0.69,
                              residualMilliseconds: 5, openingPhaseCorrected: true)))
    let rhythm = SharedAnalysisCatalogue.recordName(for: analysis)
    let wave = store.waveformDirectory.appendingPathComponent(WaveformStorage.filename(analysis))
    let backup = root.appendingPathComponent("saved.tdjwave")
    let cursor = root.appendingPathComponent(".shared-analysis-offset-v1.json")
    if interrupted {
        // Recreate a stop after the original reply reached disk and before the deck cache and page position did.
        try FileManager.default.removeItem(at: file)
        try FileManager.default.removeItem(at: cursor)
        let source = try #require(FileManager.default.contentsOfDirectory(
            at: pending, includingPropertiesForKeys: nil).first)
        let originalBytes = try Data(contentsOf: source)
        let recovery = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
        recovery.musicLibraryCatalog = catalog
        var enabled = true
        func retry() async throws {
            recovery.sharedAnalysisRetryAt = .distantPast
            try await recovery.checkSharedAnalysisCatalogue(
                includeOtherDownloads: { false }, enabled: { enabled }
            ) { names in
                #expect(names.contains(rhythm) && names.contains(name))
                if offline { throw URLError(.notConnectedToInternet) }
                return [:]
            }
        }
        var other = try #require(fields["audio"] as? [String: Any])
        other["sha256"] = String(repeating: "c", count: 64)
        fields["audio"] = other
        try JSONSerialization.data(withJSONObject: fields).write(to: source)
        try await retry()
        #expect(!FileManager.default.fileExists(atPath: file.path))
        try originalBytes.write(to: source)
        try? FileManager.default.removeItem(at: cursor)
        for playing in [true, false] {
            recovery.sharedAnalysisRetryAt = .distantPast
            try await recovery.checkSharedAnalysisCatalogue(
                includeOtherDownloads: { false }, enabled: { enabled }
            ) { _ in
                if playing { recovery.preparingPlayback.insert(.b) } else { enabled = false }
                throw URLError(.notConnectedToInternet)
            }
            #expect(!FileManager.default.fileExists(atPath: file.path))
            #expect(!FileManager.default.fileExists(atPath: cursor.path))
            recovery.preparingPlayback.remove(.b)
            enabled = true
        }
        let start = Date()
        try await retry()
        #expect(FileManager.default.fileExists(atPath: cursor.path) == !offline)
        if offline { #expect(recovery.sharedAnalysisRetryAt >= start.addingTimeInterval(300)) }
        #expect(try Data(contentsOf: source) == originalBytes)
        #expect(recovery.library.track(id: track.id)?.analysis.deepBeatAnalysis == nil)
        await recovery.finishForShutdown()
        try #require(FileManager.default.fileExists(atPath: file.path))
        let restored = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file))
        #expect(restored.arrangement == initial.arrangement)
        #expect(restored.automaticCues == initial.automaticCues)
        #expect(restored.migratedFromVersion == initial.migratedFromVersion)
    }
    var damaged: Data?
    if waveform != .none {
        try FileManager.default.moveItem(at: wave, to: backup)
        try FileManager.default.removeItem(at: cursor)
        if waveform == .damaged {
            var data = try Data(contentsOf: backup)
            data[data.startIndex + 40] ^= 1
            try data.write(to: wave)
            damaged = data
        }
    }
    let second = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    second.musicLibraryCatalog = catalog
    try await second.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
        #expect(names.contains(rhythm) && names.contains(name) == (saved != .original))
        var replies = [rhythm: try JSONEncoder().encode(deep)]
        if names.contains(name) { replies[name] = sections[name] }
        return replies
    }
    await second.finishForShutdown()
    if waveform != .none {
        #expect(try Data(contentsOf: cursor) == Data("0".utf8))
        let beforeRepair = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file))
        #expect(beforeRepair.arrangement == initial.arrangement)
        #expect(beforeRepair.automaticCues == initial.automaticCues)
        #expect(try FileManager.default.contentsOfDirectory(atPath: pending.path).count == 1)
        let stored = try #require(try store.load(includeWaveforms: false).track(id: track.id))
        #expect(stored.analysis.deepBeatAnalysis == deep)
        if let damaged { #expect(try Data(contentsOf: wave) == damaged) }
        let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
        restarted.musicLibraryCatalog = catalog
        if offline {
            try FileManager.default.removeItem(at: cursor)
            var enabled = true
            for loadDeck in [true, false] {
                try await restarted.checkSharedAnalysisCatalogue(
                    includeOtherDownloads: { false }, enabled: { enabled }
                ) { _ in
                    if loadDeck { restarted.preparingPlayback.insert(.b) } else { enabled = false }
                    throw URLError(.notConnectedToInternet)
                }
                #expect(loadDeck ? restarted.preparingPlayback.contains(.b) : !enabled)
                #expect(try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file)).arrangement
                    == initial.arrangement)
                #expect(try FileManager.default.contentsOfDirectory(atPath: pending.path).count == 1)
                #expect(!FileManager.default.fileExists(atPath: cursor.path))
                restarted.preparingPlayback.remove(.b)
                restarted.sharedAnalysisRetryAt = .distantPast
                enabled = true
            }
        }
        try Data(contentsOf: backup).write(to: wave, options: .atomic)
        if libraryRecovery {
            try await checkPendingLibraryRecovery(model: restarted, track: stored, cursor: cursor)
        } else {
            let retryStart = Date()
            var lookedForUpgrade = false
            try await restarted.checkSharedAnalysisCatalogue(
                includeOtherDownloads: { false }, enabled: { true }
            ) { names in
                try #require(version == 6)
                #expect(names == [SharedTrackArrangement.recordName(for: analysis)])
                let early = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file))
                #expect(early.migratedFromVersion == 6 && early.automaticCues?.isEmpty == false)
                lookedForUpgrade = true
                if offline { throw URLError(.notConnectedToInternet) }
                return [:]
            }
            #expect(lookedForUpgrade == (version == 6))
            if offline && version == 6 {
                #expect(restarted.sharedAnalysisRetryAt >= retryStart.addingTimeInterval(300))
                #expect(!FileManager.default.fileExists(atPath: cursor.path))
                #expect(try FileManager.default.contentsOfDirectory(atPath: pending.path).isEmpty)
                restarted.sharedAnalysisRetryAt = .distantPast
                try await restarted.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { _ in
                    return [:]
                }
                #expect(try Data(contentsOf: cursor) == Data("0".utf8))
            }
        }
        await restarted.finishForShutdown()
        let vault = try CloudPreparationVault(root: root.appendingPathComponent("RecoveryVersions"))
        let revisions = try vault.list()
        #expect(revisions.count == 1)
        let revision = try #require(revisions.first)
        let recovered = try vault.read(revision.id)
        #expect(try recovered.waveformData == Data(contentsOf: wave))
        let old = try #require(recovered.arrangement)
        #expect(try JSONDecoder().decode(ArrangementCache.self, from: old).arrangement == initial.arrangement)
    }
    let final = try #require(try store.load().track(id: track.id))
    try #require(final.grid?.downbeatOffset == 2)
    let direct = try #require(SharedTrackArrangement.resolve(sections, for: final))
    let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file))
    #expect(saved.isUsable(for: final.analysis, context: .init(track: final)))
    #expect(saved.migratedFromVersion == (version == 6 ? 6 : nil))
    #expect(saved.arrangement == direct.arrangement)
    #expect(saved.arrangement.sections.count == 2)
    #expect(saved.automaticCues?[1]?.frame == 44100)
    #expect(try FileManager.default.contentsOfDirectory(atPath: pending.path).isEmpty)
}

@MainActor private func checkPendingLibraryRecovery(model: ReplicaModel, track: Track, cursor: URL) async throws {
    let position = try Data(contentsOf: cursor)
    let retry = Date().addingTimeInterval(300)
    model.sharedAnalysisRetryAt = retry
    model.libraryAnalysisOwner = UUID()
    model.nativeMusic.activeTrackID = track.id
    defer {
        model.libraryAnalysisOwner = nil
        model.nativeMusic.activeTrackID = nil
    }
    let file = model.arrangementURL(track.id)
    let old = try Data(contentsOf: file)
    let pending = PendingSharedArrangement(root: model.store.root, track: track)
    #expect(try await model.prepareLibraryArrangement(track: track, source: nil, useSavedSharedReply: { false }) == nil)
    model.preparingPlayback.insert(.b)
    #expect(try await model.prepareLibraryArrangement(track: track, source: nil, useSavedSharedReply: { true }) == nil)
    model.preparingPlayback.remove(.b)
    #expect(try Data(contentsOf: file) == old && pending.hasSavedReply)
    let recovered = try await model.prepareLibraryArrangement(track: track, source: nil, useSavedSharedReply: { true })
    try #require(recovered != nil)
    #expect(try Data(contentsOf: cursor) == position)
    #expect(model.sharedAnalysisRetryAt == retry && !pending.hasSavedReply)
}

func sharedCatalogueTestReplies(
    for names: [String], payloads replies: [String: Data], delaying delayed: String
) throws -> [String: Data] {
    let missing = NSError(domain: CKErrorDomain, code: CKError.Code.unknownItem.rawValue)
    let busy = NSError(domain: CKErrorDomain, code: CKError.Code.requestRateLimited.rawValue,
                       userInfo: [CKErrorRetryAfterKey: 601.0])
    var records: [String: Result<Data?, Error>] = [:]
    for name in names {
        if name == delayed { records[name] = .failure(busy) }
        else if let data = replies[name] { records[name] = .success(data) }
        else { records[name] = .failure(missing) }
    }
    let error = NSError(domain: CKErrorDomain, code: CKError.Code.partialFailure.rawValue,
                        userInfo: [CKPartialErrorsByItemIDKey: [CKRecord.ID(recordName: delayed): busy]])
    return try SharedAnalysisCloud.payloads(for: names, replies: records, result: .failure(error))
}

@Test func sharedCatalogueKeepsOnlyExplicitMatchesDuringTemporaryFailures() throws {
    let data = Data([1, 2])
    let missing = NSError(domain: CKErrorDomain, code: CKError.Code.unknownItem.rawValue)
    let busy = NSError(domain: CKErrorDomain, code: CKError.Code.serviceUnavailable.rawValue,
                       userInfo: [CKErrorRetryAfterKey: 900.0])
    let error = NSError(domain: CKErrorDomain, code: CKError.Code.partialFailure.rawValue, userInfo: [
        CKPartialErrorsByItemIDKey: [CKRecord.ID(recordName: "missing"): missing, CKRecord.ID(recordName: "busy"): busy]
    ])
    let replies: [String: Result<Data?, Error>] = ["saved": .success(data), "other": .success(data)]
    for names in [["saved", "missing", "busy"], ["busy", "missing", "saved"]] {
        do {
            _ = try SharedAnalysisCloud.payloads(for: names, replies: replies, result: .failure(error))
            Issue.record("The app treated an incomplete page as complete.")
        } catch let page as SharedAnalysisCloud.IncompletePage {
            #expect(page.payloads == ["saved": data])
            #expect(page.retryAfter == 900)
        }
    }
    for code in [CKError.Code.operationCancelled, .permissionFailure, .notAuthenticated] {
        let failure = NSError(domain: CKErrorDomain, code: code.rawValue)
        var mixed = replies
        mixed["stop"] = .failure(failure)
        do {
            _ = try SharedAnalysisCloud.payloads(for: ["saved", "busy", "stop"], replies: mixed, result: .failure(error))
            Issue.record("The app ignored a failed record.")
        } catch let failure as CKError {
            #expect(failure.code == code)
        }
    }
    let absent = NSError(domain: CKErrorDomain, code: CKError.Code.partialFailure.rawValue, userInfo: [
        CKPartialErrorsByItemIDKey: [CKRecord.ID(recordName: "missing"): missing]
    ])
    let confirmed = try SharedAnalysisCloud.payloads(
        for: ["saved", "missing"], replies: replies, result: .failure(absent))
    #expect(confirmed == ["saved": data])
    #expect(throws: CKError.self) {
        try SharedAnalysisCloud.payloads(for: ["saved", "unknown"], replies: replies, result: .failure(absent))
    }
}

@Test(arguments: [false, true]) @MainActor
func sharedCatalogueResumesOnlyAfterAnIdlePageCommits(partial: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    var library = LibrarySnapshot()
    var items = [MusicLibraryItem]()
    for index in 1...8 {
        let analysis = AudioAnalysis(
            implementation: "fixture", configurationID: "fixture",
            contentSHA256: String(format: "%064x", index), sampleRate: 44100, frameCount: 441000,
            channelCount: 2, waveformFramesPerBin: 441, waveform: [], bpm: 120, beatAnchorFrame: 0,
            tempoConfidence: 1, key: .init(tonic: 0, mode: .major), keyConfidence: 1, chroma: [], timbre: [])
        var track = try Track(title: "Song", mediaFilename: "\(index).wav", analysis: analysis)
        let source = MusicLibrarySource(platform: .iosMusic, persistentID: String(index))
        track.musicLibrarySources = [source]
        items.append(.init(source: source, title: "Song", artist: "", assetURL: root, availability: .available))
        library.tracks.append(track)
    }
    try store.save(library)
    let catalog = MusicLibraryCatalog(items: items, playlists: [.init(id: "set", name: "Set", itemIDs: items.map(\.id))])
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.musicLibraryCatalog = catalog
    let first = library.tracks[0]
    let deep = DeepBeatAnalysis(audio: .init(first.analysis), profile: .current,
        coveredFrames: first.analysis.frameCount, windowCount: 1, candidate: nil)
    let rhythm = SharedAnalysisCatalogue.recordName(for: first.analysis)
    let value = SharedTrackArrangement(analysis: first.analysis, arrangement: .init(
        sections: [.init(start: 0, end: 176400, role: .intro, name: "Rhythmic intro"),
                   .init(start: 176400, end: 441000, role: .verse)],
        landmarks: [], musicalEnd: 441000, rhythmicEnd: nil))
    var fields = try #require(JSONSerialization.jsonObject(with: value.encoded()) as? [String: Any])
    fields["version"] = 6
    let legacy = SharedTrackArrangement.lookupNames(for: first.analysis)[1]
    let replies = [rhythm: try JSONEncoder().encode(deep), legacy: try JSONSerialization.data(withJSONObject: fields)]
    let delayed = SharedAnalysisCatalogue.recordName(for: library.tracks[1].analysis)
    let cursor = root.appendingPathComponent(".shared-analysis-offset-v1.json")
    func lookup(_ names: [String]) throws -> [String: Data] {
        guard partial else { return replies }
        return try sharedCatalogueTestReplies(for: names, payloads: replies, delaying: delayed)
    }
    try await model.checkSharedAnalysisCatalogue(enabled: { false }) { _ in
        Issue.record("The catalogue fetched records without consent.")
        return [:]
    }
    var requested = Set<String>()
    try await model.checkSharedAnalysisCatalogue(enabled: { true }) { names in
        requested = Set(names)
        model.preparingPlayback.insert(.b)
        return try lookup(names)
    }
    #expect(requested.contains(rhythm) && requested.contains(legacy))
    #expect(model.library.tracks[0].analysis.deepBeatAnalysis == nil)
    #expect(!FileManager.default.fileExists(atPath: model.arrangementURL(first.id).path))
    model.preparingPlayback.remove(.b)
    model.sharedAnalysisRetryAt = .distantPast
    let started = Date()
    try await model.checkSharedAnalysisCatalogue(enabled: { true }) { names in
        #expect(Set(names) == requested)
        return try lookup(names)
    }
    #expect(try store.load().tracks[0].analysis.deepBeatAnalysis == deep)
    if partial {
        #expect(!FileManager.default.fileExists(atPath: cursor.path))
        #expect(model.sharedAnalysisRetryAt >= started.addingTimeInterval(601))
        #expect(model.library.tracks[1].analysis.deepBeatAnalysis == nil)
        model.sharedAnalysisRetryAt = .distantPast
        try await model.checkSharedAnalysisCatalogue(enabled: { true }) { names in
            #expect(names.contains(delayed))
            #expect(!names.contains(rhythm) && !names.contains(legacy))
            return [:]
        }
    }
    let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: model.arrangementURL(first.id)))
    let adopted = model.library.tracks[0]
    #expect(!saved.isCurrent(for: adopted.analysis, context: .init(track: adopted)))
    let savedBytes = try Data(contentsOf: model.arrangementURL(first.id))
    #expect(OfflineArrangementPreparation.saved(savedBytes, matching: adopted) == nil)
    #expect(saved.automaticCues?[0]?.frame == 0)
    #expect(saved.automaticCues?[1]?.frame == 176400)
    #expect(saved.migratedFromVersion == 6)
    let audit = root.appendingPathComponent("audit")
    try await DeviceAnalysisAudit.run(root: root, catalog: .init(items: [], playlists: []), output: audit)
    let flags = try JSONDecoder().decode([String: [String]].self,
        from: Data(contentsOf: audit.appendingPathComponent("stored.json")))
    #expect(flags[first.id]?.contains("migratedStructureV6") == true)
    #expect(flags[first.id]?.contains("noActionableCue") == false)
    await model.finishForShutdown()
    let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    restarted.musicLibraryCatalog = catalog
    var remaining = Set<String>()
    try await restarted.checkSharedAnalysisCatalogue(enabled: { true }) { names in
        remaining = Set(names)
        return [:]
    }
    #expect(!remaining.isEmpty && remaining.isDisjoint(with: requested))
    #expect(remaining.contains(SharedAnalysisCatalogue.recordName(for: library.tracks[7].analysis)))
    #expect(restarted.sharedAnalysisRetryAt > Date())
    restarted.loaded[.a] = first.id
    restarted.synchronizeGridCue(trackID: first.id, grid: try #require(adopted.grid))
    await restarted.prepareArrangement(deck: .a)
    #expect(restarted.performance.cues[first.id]?[0]?.category == .grid)
    #expect(restarted.performance.cues[first.id]?[1]?.frame == 176400)
    var edit = try #require(restarted.arrangements[first])
    edit.sections[0].name = "My intro"
    edit.sections[0].locked = true
    #expect(restarted.updateArrangement(edit, deck: .a))
    await restarted.flushPreferenceWrites()
    let edited = try JSONDecoder().decode(
        ArrangementCache.self, from: Data(contentsOf: restarted.arrangementURL(first.id)))
    #expect(edited.migratedFromVersion == 6)
    restarted.loaded[.a] = nil
    restarted.sharedAnalysisRetryAt = .distantPast
    var askedForUpgrade = false
    try await restarted.checkSharedAnalysisCatalogue(enabled: { true }) { names in
        askedForUpgrade = names.contains(value.recordName)
        #expect(names.contains(value.recordName) && !names.contains(legacy))
        return [value.recordName: try value.encoded()]
    }
    let current = try JSONDecoder().decode(
        ArrangementCache.self, from: Data(contentsOf: restarted.arrangementURL(first.id)))
    #expect(askedForUpgrade)
    #expect(current.migratedFromVersion == nil)
    #expect(current.arrangement.sections[0].locked && current.arrangement.sections[0].name == "My intro")
    #expect(current.isCurrent(for: adopted.analysis, context: .init(track: adopted)))
    #expect(restarted.arrangements[first] == nil)
    restarted.loaded[.a] = first.id
    await restarted.prepareArrangement(deck: .a)
    #expect(restarted.arrangements[first] == current.arrangement)
    await restarted.finishForShutdown()
}
