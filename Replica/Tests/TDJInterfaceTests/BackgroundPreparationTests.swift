import AVFoundation
import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

@MainActor private final class ClockMusicLibrary: LocalMusicLibraryProviding {
    let snapshot: MusicLibraryCatalog
    var preparations = 0
    var directPlayback = false
    var beforePreparation: ((MusicLibraryItem) async throws -> Void)?
    init(_ items: [MusicLibraryItem]) { snapshot = .init(items: items, playlists: []) }
    func catalog() async throws -> MusicLibraryCatalog { snapshot }
    func prepare(_ item: MusicLibraryItem, in directory: URL) async throws -> PreparedMusicLibraryAudio {
        preparations += 1
        try await beforePreparation?(item)
        return .init(url: try #require(item.assetURL), metadata: .init(item: item))
    }
    func playbackSource(_ item: MusicLibraryItem) async throws -> PreparedMusicLibraryAudio? {
        guard directPlayback else { return nil }
        return .init(url: try #require(item.assetURL), metadata: .init(item: item))
    }
}

@Test @MainActor func expiringBackgroundAnalysisDoesNotRestartUntilForeground() async throws {
    let item = clockItem("expiry", duration: 16)
    let provider = ClockMusicLibrary([item])
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let (started, signal) = AsyncStream<Void>.makeStream()
    provider.beforePreparation = { _ in
        signal.yield(())
        try await Task.sleep(for: .seconds(30))
    }

    model.setLibraryAnalysisBackgrounded(true)
    let granted = model.beginBackgroundLibraryAnalysis { _, _ in }
    let id = try #require(granted)
    let work = Task {
        defer { signal.finish() }
        return await model.runBackgroundLibraryAnalysis(id)
    }
    for await _ in started { break }
    model.endBackgroundLibraryAnalysis(id)
    #expect(await work.value == false)
    await model.flushNativeMusicAnalysis()
    #expect(provider.preparations == 1)
    #expect(model.preparedTrack(for: item) == nil)
    let interrupted = try #require(model.nativeMusic.measurements.first)
    #expect(interrupted.outcome == "cancelled")
    #expect(interrupted.cancellationResponseSeconds != nil)
    #expect(
        !FileManager.default.fileExists(atPath: workspace.appendingPathComponent("analysis-measurements.jsonl").path))

    var resumedReads = [NativeMusicAnalysisQueue.Pass]()
    provider.beforePreparation = { [weak model] _ in
        resumedReads.append(try #require(model?.nativeMusic.activePass))
    }
    model.setLibraryAnalysisBackgrounded(false)
    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    let expected: [NativeMusicAnalysisQueue.Pass] = AnalysisExecution.supportsAcceleration
        ? [.matching, .deep, .structure] : [.matching, .structure]
    #expect(resumedReads == expected)
    #expect(provider.preparations == 1 + expected.count)
    #expect(model.preparedTrack(for: item) != nil)
    let measurements = try measuredAttempts(workspace)
    #expect(measurements.first?.attemptID == interrupted.attemptID)
    #expect(measurements.first?.outcome == "cancelled")
    await model.finishForShutdown()
}

private func clockFixture() -> URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
}

private func measuredAttempts(_ workspace: URL) throws -> [AnalysisMeasurement.Record] {
    let text = try String(contentsOf: workspace.appendingPathComponent("analysis-measurements.jsonl"), encoding: .utf8)
    return try text.split(separator: "\n").map {
        try JSONDecoder().decode(AnalysisMeasurement.Record.self, from: Data($0.utf8))
    }
}

@Test @MainActor func measurementLogWaitsForDeckPreparation() async throws {
    let (model, workspace) = try preparationModel([])
    defer { try? FileManager.default.removeItem(at: workspace) }
    let record = AnalysisMeasurement(runID: "run", jobID: "track", pass: "matching", duration: 60)
        .finish(outcome: "success")
    model.nativeMusic.measurements = [record]
    model.preparingPlayback.insert(.a)
    await model.flushLibraryMeasurements(force: true)
    #expect(model.nativeMusic.measurements.count == 1)
    #expect(
        !FileManager.default.fileExists(atPath: workspace.appendingPathComponent("analysis-measurements.jsonl").path))
    model.preparingPlayback.remove(.a)
    await model.flushLibraryMeasurements(force: true)
    #expect(model.nativeMusic.measurements.isEmpty)
    #expect(try measuredAttempts(workspace).first?.attemptID == record.attemptID)
    await model.finishForShutdown()
}
private func clockItem(_ id: String, duration: Double) -> MusicLibraryItem {
    .init(
        source: .init(platform: .iosMusic, persistentID: id), title: "Clock \(id)", artist: "Fixture",
        duration: duration, assetURL: clockFixture(), availability: .available)
}

@Test(arguments: [false, true]) @MainActor
func idleMatchingRestoresUnavailableNativeWaveforms(damaged: Bool) async throws {
    let item = clockItem("repair", duration: 16)
    let files = FileManager.default
    let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let opening = clockFixture().deletingLastPathComponent().appendingPathComponent("clock-b-120.wav")
    var track = try Track(title: item.title, mediaFilename: "opening.native",
                          analysis: AudioAnalyzer.waveformOnly(url: opening))
    track.nativePlaybackIdentity = track.id
    track.nativeLibraryOnly = true
    track.musicLibrarySources = [item.source]
    track.analysis = try AudioAnalyzer.waveformOnly(url: clockFixture())
    track.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 12, sampleRate: track.analysis.sampleRate)
    track.preparation.gridLocked = true
    track.preparation.correctedKey = .init(tonic: 5, mode: .minor)
    try #require(!track.needsCurrentLibraryAnalysis && track.id != track.analysis.contentSHA256)
    var snapshot = LibrarySnapshot()
    snapshot.tracks = [track]
    let original = try #require(try store.save(snapshot).tracks.first)
    let cache = try #require(original.analysis.waveformReference)
    let wave = store.waveformDirectory.appendingPathComponent(cache)
    var damagedBytes: Data?
    if damaged {
        // Keep a validated arrangement reply as the catalogue reader does when recovery needs the waveform.
        let reply = SharedTrackArrangement(analysis: track.analysis, arrangement: .init(
            sections: [.init(start: 0, end: Double(track.analysis.frameCount), role: .intro, name: "Rhythmic intro")],
            landmarks: [], musicalEnd: Double(track.analysis.frameCount), rhythmicEnd: nil))
        let name = SharedTrackArrangement.recordName(for: track.analysis)
        let result = try #require(SharedTrackArrangement.resolve([name: try reply.encoded()], for: original))
        try PendingSharedArrangement(root: root, track: original).retain(result)
        var bytes = try Data(contentsOf: wave)
        bytes[bytes.startIndex + 40] ^= 1
        try bytes.write(to: wave)
        damagedBytes = bytes
    } else {
        try files.removeItem(at: wave)
    }
    enum Step { case cancelled, repair, reopen }
    for step in [Step.cancelled, .repair, .reopen] {
        let provider = ClockMusicLibrary([item])
        let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true),
                                     musicLibraryProvider: provider, automaticTraktorSources: [])
        var matchingReads = 0
        provider.beforePreparation = { [weak model] _ in
            guard model?.analysisProgress?.title.hasSuffix(NativeMusicAnalysisQueue.Pass.matching.title) == true
            else { throw MusicLibraryError.missingAudio }
            matchingReads += 1
            if step == .cancelled { model?.beginNativeMusicShutdown() }
        }
        await model.openNativeMusicLibrary()
        await model.flushNativeMusicAnalysis()
        await model.finishForShutdown()
        #expect(matchingReads == (step == .reopen ? 0 : 1))
        let saved = try #require(try store.load(includeWaveforms: false).track(id: track.id))
        #expect(saved.preparation == original.preparation)
        #expect(saved.musicLibrarySources == original.musicLibrarySources)
        if step == .cancelled {
            if let damagedBytes { #expect(try Data(contentsOf: wave) == damagedBytes) }
            else { #expect(!files.fileExists(atPath: wave.path)) }
            continue
        }
        #expect(try store.hydrate(saved).analysis.waveform == track.analysis.waveform)
    }
}

@Test @MainActor func libraryChecksShortTracksFirstAndSavesMatchingBeforeStructure() async throws {
    let short = clockItem("short", duration: 16)
    let unknown = clockItem("unknown", duration: 0)
    let provider = ClockMusicLibrary([unknown, short])
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let includesDeep = AnalysisExecution.supportsAcceleration
    let passCount = includesDeep ? 3 : 2
    var reads: [String] = []
    var readPasses: [NativeMusicAnalysisQueue.Pass] = []
    provider.beforePreparation = { item in
        let pass = try #require(model.nativeMusic.activePass)
        reads.append(item.id)
        readPasses.append(pass)
        if reads.count == 2 {
            #expect(item.id == unknown.id)
            #expect(model.analysisProgress?.done == 1)
            #expect(model.analysisProgress?.total == 2)
            #expect(model.analysisProgress?.text == "Pass 1 of \(passCount) · Analysing beats and key 1 of 2")
            let track = try #require(model.preparedTrack(for: short))
            #expect(abs((track.bpm ?? 0) - 120) < 0.5)
            #expect(!FileManager.default.fileExists(atPath: model.arrangementURL(track.id).path))
        }
        if pass == .structure {
            #expect(model.analysisProgress?.done == 0)
            #expect(model.analysisProgress?.text == "Pass \(passCount) of \(passCount) · Analysing structure and cues 0 of 2")
            #expect(model.preparedTrack(for: unknown) != nil)
        }
    }

    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    #expect(reads == [short.id, unknown.id, short.id] + (includesDeep ? [short.id] : []))
    let expectedPasses: [NativeMusicAnalysisQueue.Pass] = includesDeep
        ? [.matching, .matching, .deep, .structure] : [.matching, .matching, .structure]
    #expect(readPasses == expectedPasses)
    let log = try String(contentsOf: workspace.appendingPathComponent("analysis.log"), encoding: .utf8)
    #expect(
        log.contains(
            "Pass 1 summary 2 of 2 · resumed 0, Traktor both 0, grid only 0, key only 0, saved GenErik 0, fresh analysis 2, failed 0"
        ))
    let track = try #require(model.preparedTrack(for: short))
    let cache = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: model.arrangementURL(track.id)))
    #expect(cache.automaticCues != nil)
    if let progress = model.analysisProgress { #expect(progress.done == 2 && progress.total == 2) }
    provider.beforePreparation = nil
    await model.finishForShutdown()
}
@MainActor private func preparationModel(_ items: [MusicLibraryItem], sources: [URL] = []) throws -> (ReplicaModel, URL)
{
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: ClockMusicLibrary(items),
        automaticTraktorSources: sources)
    return (model, workspace)
}

@Test @MainActor func shortLibraryFinishesStructureBeforeMixes() async throws {
    let short = clockItem("short-before-mix", duration: 16)
    let mix = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "long-mix"), title: "Long mix", artist: "Fixture",
        duration: 1141, assetURL: clockFixture().deletingLastPathComponent().appendingPathComponent("clock-b-128.wav"),
        availability: .available)
    let provider = ClockMusicLibrary([mix, short])
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    var reads: [String] = []
    provider.beforePreparation = { item in
        reads.append(item.id)
        #expect(model.analysisProgress?.total == 1)
        if item.id == mix.id {
            let prepared = try #require(model.preparedTrack(for: short))
            let cache = try JSONDecoder().decode(
                ArrangementCache.self, from: Data(contentsOf: model.arrangementURL(prepared.id)))
            #expect(cache.automaticCues != nil)
            #expect(model.analysisProgress?.title.hasPrefix("Mixes over 19 min · Pass ") == true)
        }
    }
    let passes = AnalysisExecution.supportsAcceleration ? ["matching", "deep", "structure"] : ["matching", "structure"]
    let expectedJobs = Array(repeating: short.id, count: passes.count) + Array(repeating: mix.id, count: passes.count)
    let expectedPasses = passes + passes
    var progress: [Int] = []
    let granted = model.beginBackgroundLibraryAnalysis { done, total in
        if total > 0 {
            #expect(total == expectedJobs.count)
            progress.append(done)
        }
    }
    let id = try #require(granted)
    #expect(await model.runBackgroundLibraryAnalysis(id))
    #expect(reads == expectedJobs)
    #expect(progress == Array(0...expectedJobs.count))
    let attempts = try measuredAttempts(workspace)
    #expect(attempts.map(\.jobID) == expectedJobs)
    #expect(attempts.map(\.pass) == expectedPasses)
    if let result = model.analysisProgress { #expect(result.done == 2 && result.total == 2) }
    provider.beforePreparation = nil
    model.endBackgroundLibraryAnalysis(id)
    await model.finishForShutdown()
    let previousReads = provider.preparations
    let reopened = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    await reopened.openNativeMusicLibrary()
    await reopened.flushNativeMusicAnalysis()
    #expect(provider.preparations == previousReads)
    #expect(!reopened.libraryAnalysisNeedsWork)
    await reopened.finishForShutdown()
}

@Test @MainActor func analyserStartsWhenTheLibraryOpensAndGivesBPMs() async throws {
    let item = clockItem("4660", duration: NativeAnalysisPlan.mixThresholdSeconds + 1)
    let (model, workspace) = try preparationModel([item])
    defer { try? FileManager.default.removeItem(at: workspace) }
    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    let track = try #require(model.preparedTrack(for: item))
    #expect(abs((track.bpm ?? 0) - 120) < 0.5)
    let cacheURL = model.arrangementURL(track.id)
    let saved = try Data(contentsOf: cacheURL)
    let cache = try JSONDecoder().decode(ArrangementCache.self, from: saved)
    #expect(cache.version == MusicalStructureAnalyzer.version)
    let cues = try #require(cache.automaticCues)
    if track.automaticBarGrid == nil || track.key == nil || track.keyDecision.needsReview || cues.isEmpty {
        #expect(model.analysisProgress?.message?.contains("need review") == true)
    } else {
        #expect(model.analysisProgress == nil)
    }
    let log = try String(contentsOf: workspace.appendingPathComponent("analysis.log"), encoding: .utf8)
    #expect(log.contains("Analysis queue: 1 songs"))
    let measured = try measuredAttempts(workspace)
    let matching = try #require(measured.first { $0.pass == "matching" })
    #expect(matching.source == "fresh")
    #expect(matching.sourceHashComputed)
    #expect(matching.contentSHA256 == track.analysis.contentSHA256)
    #expect(matching.stageCalls["sourceHash"] == 1)
    #expect(matching.stageCalls["decodeAndFeatures"] == 1)
    #expect(matching.stageCalls["dspRhythm"] == 1)
    #expect(matching.stageCalls["keyFinalization"] == 1)
    #expect(try #require(matching.stageCalls["beatThisInference"]) > 0)
    #expect(try #require(matching.counters["libraryBytesWritten"]) > 0)
    #expect(measured.last?.pass == "structure")
    #expect(measured.last?.stageCalls["pass2Total"] == 1)
    await model.finishForShutdown()

    let provider = ClockMusicLibrary([item])
    provider.directPlayback = true
    let reopened = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    await reopened.openNativeMusicLibrary()
    await reopened.flushNativeMusicAnalysis()
    #expect(provider.preparations == 0)
    let reuseLog = try String(contentsOf: workspace.appendingPathComponent("analysis.log"), encoding: .utf8)
    #expect(
        reuseLog.contains(
            "Pass 1 summary 1 of 1 · resumed 0, Traktor both 0, grid only 0, key only 0, "
                + "saved GenErik 1, fresh analysis 0, failed 0"
        ))
    let reused = try measuredAttempts(workspace).filter { $0.attemptID != matching.attemptID && $0.pass == "matching" }
    #expect(reused.count == 1)
    #expect(reused.first?.cacheHits == ["savedMatching"])
    #expect(reused.first?.sourceHashComputed == false)
    #expect(reused.first?.stageCalls["sourceHash"] == nil)
    reopened.performance.cues[track.id] = [0: .init(frame: 42)]
    reopened.loadNativeMusic(item, deck: .a)
    await reopened.flushWrites()
    await reopened.flushDeckAnalysis()
    await reopened.magneticGridPreparation[.a]?.task.value
    await reopened.prepareArrangement(deck: .a)
    #expect(reopened.track(.a)?.nativeSourceNeedsAnalysis != true)
    #expect(reopened.arrangements[track] == cache.arrangement)
    #expect(reopened.performance.cues[track.id]?[0]?.frame == 42)
    #expect(try Data(contentsOf: cacheURL) == saved)
    #expect(provider.preparations == 0)
    #expect(reopened.preparedMagneticGridEvents[.a] == nil)
    let load = try #require(reopened.loadIdentity(.a))
    reopened.toggleGridEditing(deck: .a)
    await reopened.magneticGridPreparation[.a]?.task.value
    #expect(provider.preparations == 1)
    #expect(reopened.preparedMagneticGridEvents[.a]?.load == load)

    reopened.toggleGridEditing(deck: .a)
    reopened.loadNativeMusic(item, deck: .a)
    await reopened.flushWrites()
    await reopened.magneticGridPreparation[.a]?.task.value
    let nextLoad = try #require(reopened.loadIdentity(.a))
    #expect(nextLoad != load)
    #expect(provider.preparations == 1)
    #expect(reopened.preparedMagneticGridEvents[.a]?.load == nextLoad)
    await reopened.finishForShutdown()
}

@Test @MainActor func staleTemporaryExportsAreRemovedBeforeAnalysis() async throws {
    let (model, workspace) = try preparationModel([])
    defer { try? FileManager.default.removeItem(at: workspace) }
    let stale = workspace.appendingPathComponent(".native-source-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: true)
    try Data(count: 64).write(to: stale.appendingPathComponent("left.caf"))
    await model.removeStaleNativeSources()
    #expect(!FileManager.default.fileExists(atPath: stale.path))
}

private func collectionXML(bpm: Int, persistentHex: String) -> Data {
    Data(
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <NML VERSION="17"><HEAD PROGRAM="Traktor DJ"/><COLLECTION ENTRIES="1">
        <ENTRY UUID="e" TITLE="Clock" ARTIST="Fixture"><ITUNES PERSISTENT_ID="\(persistentHex)" PLAYTIME="16000"/>
        <MUSICAL_KEY VALUE="21"/><TEMPO BPM="\(bpm)"/><CUE_V2 HOTCUE="-1" START="0" TYPE="4"/></ENTRY></COLLECTION></NML>
        """.utf8)
}

@Test @MainActor func collectionImportsAtLaunchAndGivesEverySongItsTempoAndKey() async throws {
    let inbox = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".nml")
    defer { try? FileManager.default.removeItem(at: inbox) }
    try collectionXML(bpm: 127, persistentHex: "0000000000001234").write(to: inbox)
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: String(0x1234)), title: "Clock", artist: "Fixture",
        duration: 16, assetURL: nil, availability: .notDownloaded)
    let (model, workspace) = try preparationModel([item], sources: [inbox])
    defer { try? FileManager.default.removeItem(at: workspace) }
    // The launch sequence: open the Music library and refresh preparation.
    await model.refreshMusicLibrary()
    await model.refreshTraktorPreparation()
    #expect(model.traktorPreparationRecords == 1)
    #expect(model.browserHints[item.id]?.bpm == 127)
    #expect(model.browserHints[item.id]?.key != nil)
}

enum TraktorReuseFixture: CaseIterable, Sendable {
    case newMatch, savedBoth, savedGridOnly, savedKeyOnly
}

@Test(arguments: TraktorReuseFixture.allCases) @MainActor
func firstPassReusesValidatedTraktorPreparation(fixture: TraktorReuseFixture) async throws {
    let prepared = fixture != .newMatch
    let inbox = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".nml")
    defer { try? FileManager.default.removeItem(at: inbox) }
    let xml = String(decoding: collectionXML(bpm: 127, persistentHex: "0000000000001234"), as: UTF8.self)
    let collection = xml.replacingOccurrences(
        of: "</ENTRY>", with: #"<CUE_V2 HOTCUE="2" TYPE="5" START="1250" LEN="1250"/></ENTRY>"#)
    try Data(collection.utf8).write(to: inbox)
    let item = clockItem(String(0x1234), duration: 16)
    let provider = ClockMusicLibrary([item])
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider,
        automaticTraktorSources: [inbox])
    await model.refreshTraktorPreparation()
    if prepared {
        model.adoptLibrary(
            try await model.service.analyzeNativeMusic(
                url: clockFixture(), musicLibrary: .init(item: item), quickLoad: true))
    }
    if fixture == .savedGridOnly || fixture == .savedKeyOnly {
        let track = try #require(model.preparedTrack(for: item))
        var preparation = track.preparation
        if fixture == .savedGridOnly {
            preparation.correctedKey = .init(tonic: 0, mode: .major)
        } else {
            preparation.grid = try BeatGrid(bpm: 126, anchorFrame: 0, sampleRate: track.analysis.sampleRate)
            preparation.gridWasEditedByUser = true
        }
        model.adoptLibrary(try await model.service.updatePreparation(trackID: track.id, preparation: preparation))
    }
    let importedLoop = PerformanceCue(frame: 55_125, loopEnd: 110_250, kind: .loop)
    let savedLoop = PerformanceCue(frame: 88_200.5, loopEnd: 132_300.5, kind: .loop)
    let initial = model.preparedTrack(for: item)
    if let initial {
        model.performance.cues[initial.id] = [2: savedLoop]
        await model.flushPerformanceWrites()
    }
    var afterMatching: Track?
    var passTitles: [String] = []
    provider.beforePreparation = { _ in
        let title = model.analysisProgress?.title ?? ""
        passTitles.append(title)
        if title.hasSuffix(NativeMusicAnalysisQueue.Pass.deep.title) {
            afterMatching = model.preparedTrack(for: item)
        }
        if title.hasSuffix(NativeMusicAnalysisQueue.Pass.structure.title) { throw MusicLibraryError.missingAudio }
    }
    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    let track = try #require(model.preparedTrack(for: item))
    let matched = try #require(afterMatching)
    if let initial {
        #expect(matched.analysis == initial.analysis)
        #expect(matched.preparation == initial.preparation)
        let savedPerformance = try PerformancePreparation.loadExisting(
            from: workspace.appendingPathComponent("performance.json"))
        #expect(savedPerformance.cues[track.id]?[2] == savedLoop)
        #expect(model.performance.cues[track.id]?[2] == savedLoop)
    }
    let imported = try #require(matched.traktorPreparation)
    #expect(imported.normalized.grid?.bpm == 127)
    #expect(imported.normalized.key != nil)
    #expect(imported.normalized.cues[2] == importedLoop)
    #expect(track.traktorPreparation == imported)
    #expect(track.preparation == matched.preparation)
    #expect(track.analysis.musicalAnalysisDeferred == true)
    #expect(!track.needsCurrentLibraryAnalysis)
    let laterPasses = ["Pass 2 of 3 · Deep beat and downbeat analysis", "Pass 3 of 3 · Analysing structure and cues"]
    #expect(passTitles == (prepared ? laterPasses : ["Pass 1 of 3 · Analysing beats and key"] + laterPasses))
    let deep = try #require(track.analysis.deepBeatAnalysis)
    try deep.validate(matching: matched.analysis)
    var baseAnalysis = track.analysis
    baseAnalysis.deepBeatAnalysis = matched.analysis.deepBeatAnalysis
    #expect(baseAnalysis == matched.analysis)

    var changed = track
    changed.nativeSourceNeedsAnalysis = true
    #expect(changed.needsCurrentLibraryAnalysis)
    var missing = track
    missing.traktorPreparation = nil
    missing.preparation = Preparation()
    #expect(missing.needsCurrentLibraryAnalysis)

    let log = try String(contentsOf: workspace.appendingPathComponent("analysis.log"), encoding: .utf8)
    let (both, gridOnly, keyOnly, source) =
        switch fixture {
        case .newMatch, .savedBoth: (1, 0, 0, "traktor")
        case .savedGridOnly: (0, 1, 0, "traktorGrid")
        case .savedKeyOnly: (0, 0, 1, "traktorKey")
        }
    #expect(
        log.contains(
            "Pass 1 summary 1 of 1 · resumed 0, Traktor both \(both), grid only \(gridOnly), key only \(keyOnly), "
                + "saved GenErik 0, fresh analysis 0, failed 0"))
    let measurements = try measuredAttempts(workspace)
    let matching = try #require(measurements.first { $0.pass == "matching" })
    #expect(matching.source == source)
    #expect(matching.sourceHashComputed == !prepared)
    #expect(matching.cacheHits.contains("savedMatching") == prepared)
    #expect(matching.stageCalls["decodeWaveform"] == (prepared ? nil : 1))
    #expect(matching.stageCalls["beatThisInference"] == nil)
    #expect(measurements.first { $0.pass == "deep" }?.outcome == "success")
    #expect(measurements.first { $0.pass == "structure" }?.outcome == "failed")
    provider.beforePreparation = nil
    await model.finishForShutdown()
}

@Test @MainActor func linkedCollectionIsImportedAgainWhenItChanges() async throws {
    let linked = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".nml")
    defer { try? FileManager.default.removeItem(at: linked) }
    try collectionXML(bpm: 121, persistentHex: "0000000000005678").write(to: linked)
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: String(0x5678)), title: "Clock", artist: "Fixture",
        duration: 16, assetURL: nil, availability: .notDownloaded)
    let (model, workspace) = try preparationModel([item])
    defer { try? FileManager.default.removeItem(at: workspace) }
    await model.refreshMusicLibrary()
    await model.importTraktorPreparation(linked)
    #expect(model.browserHints[item.id]?.bpm == 121)
    try collectionXML(bpm: 125, persistentHex: "0000000000005678").write(to: linked)
    await model.refreshTraktorPreparation(force: true)
    #expect(model.browserHints[item.id]?.bpm == 125)
}

@Test(arguments: DeckID.allCases, [false, true]) @MainActor
func deckSelectionCompletesDeferredAnalysisWithoutOpeningTheLibrary(deck: DeckID, preprepared: Bool) async throws {
    let item = clockItem("deck-priority", duration: NativeAnalysisPlan.mixThresholdSeconds + 1)
    let (model, workspace) = try preparationModel([item])
    defer { try? FileManager.default.removeItem(at: workspace) }
    await model.refreshMusicLibrary()
    if preprepared {
        model.adoptLibrary(
            try await model.service.analyzeNativeMusic(
                url: clockFixture(), musicLibrary: .init(item: item), quickLoad: true))
        #expect(model.preparedTrack(for: item)?.analysis.musicalAnalysisDeferred == true)
    }
    model.loadNativeMusic(item, deck: deck)
    await model.flushWrites()
    await model.flushDeckAnalysis()
    let track = try #require(model.track(deck))
    #expect(track.analysis.musicalAnalysisDeferred != true)
    #expect(abs((track.bpm ?? 0) - 120) < 0.5)
    #expect(track.grid != nil)
    #expect(model.preparedTrack(for: item)?.analysis.musicalAnalysisDeferred != true)
    #expect(!model.preparingPlayback.contains(deck))
    await model.finishForShutdown()
}

enum SavedAnalysisSource: CaseIterable, Sendable { case managed, native, musicWithMissingCopy }

@Test(arguments: SavedAnalysisSource.allCases) @MainActor
func launchReanalysesSavedTracksAndResumesWithoutRepeatingCompletedWork(source: SavedAnalysisSource) async throws {
    let item = clockItem("refresh", duration: 16)
    let provider = ClockMusicLibrary(source == .managed ? [] : [item])
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let store = try WorkspaceStore(root: workspace)
    var legacy = AudioAnalysis(
        implementation: "Fixture",
        configurationID:
            "independent-dsp-0.4.0-meter-context-supported-pulse-phase-adaptive-candidate-multiband-consensus-tuned-hpcp-library-refresh-1-60.0-200.0",
        contentSHA256: try AudioAnalyzer.sha256(url: clockFixture()), sampleRate: 44100, frameCount: 705600,
        channelCount: 2, waveformFramesPerBin: 512, waveform: [], bpm: 126, beatAnchorFrame: 0,
        tempoConfidence: 1, key: .init(tonic: 0, mode: .major), keyConfidence: 1, chroma: [], timbre: [])
    legacy.barAnalysisVersion = BarStartAnalysis.version
    var track = try Track(title: item.title, artist: item.artist, mediaFilename: "clock.wav", analysis: legacy)
    let manualGrid = try BeatGrid(bpm: 126, anchorFrame: 480, sampleRate: 44100, downbeatOffset: 2)
    let manualKey = MusicalKey(tonic: 5, mode: .minor)
    track.preparation.grid = manualGrid
    track.preparation.gridIsManual = true
    track.preparation.correctedKey = manualKey
    if source == .managed {
        try FileManager.default.copyItem(
            at: clockFixture(), to: store.mediaDirectory.appendingPathComponent(track.mediaFilename))
    } else {
        track.musicLibrarySources = [item.source]
        if source == .native { track.nativeLibraryOnly = true }
    }
    var library = LibrarySnapshot()
    library.tracks = [track]
    _ = try store.save(library)

    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let locked = ArrangementSection(start: 0, end: 192000, role: .verse, name: "Locked verse", locked: true)
    let old = ArrangementCache(
        version: MusicalStructureAnalyzer.version, content: legacy.contentSHA256, configuration: legacy.configurationID,
        context: .init(track: track),
        arrangement: .init(sections: [locked], landmarks: [], musicalEnd: Double(legacy.frameCount), rhythmicEnd: nil),
        automaticCues: [:])
    try old.write(to: model.arrangementURL(track.id))
    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    let refreshed = try #require(model.library.track(id: track.id))
    #expect(refreshed.analysis.configurationID == AnalysisConfiguration().id)
    #expect(refreshed.grid == manualGrid)
    #expect(refreshed.key == manualKey)
    let cacheURL = model.arrangementURL(track.id)
    let saved = try Data(contentsOf: cacheURL)
    let cache = try JSONDecoder().decode(ArrangementCache.self, from: saved)
    #expect(cache.configuration == AnalysisConfiguration().id)
    #expect(cache.arrangement.sections.contains(locked))
    #expect(cache.automaticCues?.values.contains { $0.sectionName == locked.label } == true)
    await model.finishForShutdown()

    let reopened = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let previousReads = provider.preparations
    let previousRevision = reopened.library.revision
    await reopened.openNativeMusicLibrary()
    await reopened.flushNativeMusicAnalysis()
    #expect(provider.preparations == previousReads)
    #expect(reopened.library.revision == previousRevision)
    #expect(try Data(contentsOf: cacheURL) == saved)
    await reopened.finishForShutdown()
}

@Test @MainActor func backgroundTransitionRequiresSystemAnalysisTime() async throws {
    let item = clockItem("suspended", duration: 16)
    let (model, workspace) = try preparationModel([item])
    defer { try? FileManager.default.removeItem(at: workspace) }
    model.setLibraryAnalysisBackgrounded(true)
    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    #expect(model.preparedTrack(for: item) == nil)
    #expect(model.libraryAnalysisNeedsWork)

    var checked = 0
    let granted = model.beginBackgroundLibraryAnalysis { done, _ in checked = done }
    let id = try #require(granted)
    #expect(model.beginBackgroundLibraryAnalysis { _, _ in } == nil)
    #expect(await model.runBackgroundLibraryAnalysis(id))
    #expect(checked == 2)
    #expect(model.preparedTrack(for: item) != nil)
    #expect(!model.libraryAnalysisNeedsWork)
    model.endBackgroundLibraryAnalysis(id)
    #expect(await model.runBackgroundLibraryAnalysis(id) == false)
    await model.finishForShutdown()
}

@Test @MainActor func foregroundNeuralAnalysisRestartsOnBackgroundTransition() async throws {
    let provider = ClockMusicLibrary([clockItem("compute-transition", duration: 16)])
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let (started, signal) = AsyncStream<Bool>.makeStream()
    provider.beforePreparation = { _ in
        signal.yield(AnalysisExecution.foregroundLibrary)
        try await Task.sleep(for: .seconds(30))
    }
    await model.openNativeMusicLibrary()
    var iterator = started.makeAsyncIterator()
    #expect(await iterator.next() == true)
    let granted = model.beginBackgroundLibraryAnalysis { _, _ in }
    let id = try #require(granted)
    model.setLibraryAnalysisBackgrounded(true)
    #expect(await iterator.next() == false)
    model.endBackgroundLibraryAnalysis(id)
    await model.flushNativeMusicAnalysis()
    #expect(provider.preparations == 2)
    #expect(model.nativeMusic.measurements.allSatisfy { $0.outcome == "cancelled" })
    await model.finishForShutdown()
}

@Test @MainActor func libraryMatchingFinishesOnBatteryAndStructureResumesOnPower() async throws {
    let item = clockItem("power-policy", duration: 16)
    let provider = ClockMusicLibrary([item])
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    var reads: [NativeMusicAnalysisQueue.Pass] = []
    provider.beforePreparation = { [weak model] _ in reads.append(try #require(model?.nativeMusic.activePass)) }
    model.updateLibraryAnalysisConditions(.init(externalPower: false, thermalState: .nominal))
    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    let track = try #require(model.preparedTrack(for: item))
    #expect(!FileManager.default.fileExists(atPath: model.arrangementURL(track.id).path))
    #expect(model.libraryAnalysisNeedsWork)
    #expect(model.nativeMusic.finishedAnalysis == nil)
    #expect(model.analysisProgress?.message == "Connect power to continue detailed analysis.")
    #expect(provider.preparations == 1)
    model.startNativeMusicAnalysis()
    await model.flushNativeMusicAnalysis()
    #expect(provider.preparations == 1)
    model.updateLibraryAnalysisConditions(.init(externalPower: true, thermalState: .nominal))
    await model.flushNativeMusicAnalysis()
    let expected: [NativeMusicAnalysisQueue.Pass] = AnalysisExecution.supportsAcceleration
        ? [.matching, .deep, .structure] : [.matching, .structure]
    #expect(reads == expected)
    #expect(FileManager.default.fileExists(atPath: model.arrangementURL(track.id).path))
    #expect(!model.libraryAnalysisNeedsWork)
    #expect(model.preparedTrack(for: item)?.bpm == track.bpm)
    await model.finishForShutdown()
}

#if os(macOS)
private struct SavedMusicWaveformExportFixture: Decodable {
    let workspace: URL
    let trackID: String
    let source: URL
    let crossedSource: URL
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_SAVED_WAVEFORM_EXPORT_FIXTURE"] != nil))
@MainActor func libraryMatchingRepairsWaveformFromExactMusicExport() async throws {
    let fixturePath = try #require(ProcessInfo.processInfo.environment["TDJ_SAVED_WAVEFORM_EXPORT_FIXTURE"])
    let fixture = try JSONDecoder().decode(SavedMusicWaveformExportFixture.self,
        from: Data(contentsOf: URL(fileURLWithPath: fixturePath)))
    let archive = try WorkspaceStore(root: fixture.workspace)
    let original = try #require(try archive.load().track(id: fixture.trackID))
    let originalWaveform = try archive.hydrate(original).analysis.waveform
    try #require(!originalWaveform.isEmpty && original.analysis.deepBeatAnalysis != nil)
    try #require(!original.needsCurrentLibraryAnalysis)

    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let store = try WorkspaceStore(root: workspace)
    var track = original
    track.analysis = track.analysis.replacingWaveform([])
    track.analysis.waveformReference = nil
    var snapshot = LibrarySnapshot()
    snapshot.tracks = [track]
    let saved = try store.save(snapshot)
    let cue = PerformanceCue(frame: 1_024, loopEnd: 2_048)
    var performance = PerformancePreparation()
    performance.cues[track.id] = [0: cue]
    let performanceURL = workspace.appendingPathComponent("performance.json")
    try JSONEncoder().encode(performance).write(to: performanceURL)

    let source = try #require(track.musicLibrarySources?.first)
    let item = MusicLibraryItem(source: source, title: track.title, artist: track.artist,
                                duration: track.analysis.duration, assetURL: fixture.source, availability: .available)
    let crossed = MusicLibraryItem(source: source, title: track.title, artist: track.artist,
                                   duration: track.analysis.duration, assetURL: fixture.crossedSource, availability: .available)
    let provider = ClockMusicLibrary([item])
    let model = try ReplicaModel(root: workspace, playback: PlaybackController(offline: true),
                                 musicLibraryProvider: provider, automaticTraktorSources: [])
    model.updateLibraryAnalysisConditions(.init(externalPower: false, thermalState: .nominal))
    model.musicLibraryCatalog = provider.snapshot

    let mismatch = CoreError.invalidAudio("Waveform source differs from the analysed audio.")
    await #expect(throws: mismatch) {
        try await AnalysisWorker.shared.rebuildWaveform(url: fixture.source, matching: track.analysis)
    }
    await #expect(throws: mismatch) { try await model.prepareLibraryWaveform(track, item: crossed) }
    #expect(try store.load().revision == saved.revision)
    if FileManager.default.fileExists(atPath: store.waveformDirectory.path) {
        #expect(try FileManager.default.contentsOfDirectory(atPath: store.waveformDirectory.path).isEmpty)
    }

    model.nativeMusic.wanted = true
    model.startNativeMusicAnalysis(useSavedSharedReply: { false })
    await model.flushNativeMusicAnalysis()
    let rebuilt = try #require(model.preparedTrack(for: item))
    #expect(try store.hydrate(rebuilt).analysis.waveform == originalWaveform)
    #expect(rebuilt.preparation == original.preparation)
    #expect(rebuilt.analysis.deepBeatAnalysis == original.analysis.deepBeatAnalysis)
    #expect(model.performance.cues[track.id] == [0: cue])
    #expect(provider.preparations == 2)
    _ = try await model.prepareLibraryWaveform(rebuilt, item: item)
    #expect(provider.preparations == 2)
    #expect(try FileManager.default.contentsOfDirectory(atPath: workspace.path).allSatisfy { !$0.hasPrefix(".native-source-") })
    await model.finishForShutdown()

    let reopened = try #require(try store.load().track(id: track.id))
    #expect(try store.hydrate(reopened).analysis.waveform == originalWaveform)
    let savedPerformance = try JSONDecoder().decode(PerformancePreparation.self, from: Data(contentsOf: performanceURL))
    #expect(savedPerformance.cues[track.id] == [0: cue])
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_SAVED_STRUCTURE_EXPORT_FIXTURE"] != nil))
@MainActor func libraryPreparesSectionsFromExactMusicExport() async throws {
    let fixturePath = try #require(ProcessInfo.processInfo.environment["TDJ_SAVED_STRUCTURE_EXPORT_FIXTURE"])
    let fixture = try JSONDecoder().decode(SavedMusicWaveformExportFixture.self,
        from: Data(contentsOf: URL(fileURLWithPath: fixturePath)))
    let archive = try WorkspaceStore(root: fixture.workspace)
    let track = try #require(try archive.load().track(id: fixture.trackID))
    try #require(!track.analysis.waveform.isEmpty && track.analysis.deepBeatAnalysis != nil)
    try #require(!track.needsCurrentLibraryAnalysis)
    let source = try #require(track.musicLibrarySources?.first)

    for (url, isExact) in [(fixture.crossedSource, false), (fixture.source, true)] {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try WorkspaceStore(root: root)
        var snapshot = LibrarySnapshot()
        snapshot.tracks = [track]
        let baseline = try store.save(snapshot)
        let cue = PerformanceCue(frame: 1_024, loopEnd: 2_048)
        var performance = PerformancePreparation()
        performance.cues[track.id] = [0: cue]
        let performanceURL = root.appendingPathComponent("performance.json")
        try JSONEncoder().encode(performance).write(to: performanceURL)

        let item = MusicLibraryItem(source: source, title: track.title, artist: track.artist,
                                    duration: track.analysis.duration, assetURL: url, availability: .available)
        let provider = ClockMusicLibrary([item])
        let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true),
                                     musicLibraryProvider: provider, automaticTraktorSources: [])
        model.updateLibraryAnalysisConditions(.init(externalPower: true, thermalState: .nominal))
        model.musicLibraryCatalog = provider.snapshot
        model.nativeMusic.wanted = true
        model.startNativeMusicAnalysis(useSavedSharedReply: { false })
        await model.flushNativeMusicAnalysis()

        #expect(provider.preparations == 1)
        #expect(try store.load(includeWaveforms: false) == baseline)
        #expect(model.performance.cues[track.id] == [0: cue])
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).allSatisfy { !$0.hasPrefix(".native-source-") })
        let cache = await model.currentLibraryArrangement(track)
        #expect(FileManager.default.fileExists(atPath: model.arrangementURL(track.id).path) == isExact)
        await model.finishForShutdown()

        if isExact {
            let saved = try #require(cache)
            #expect(!saved.arrangement.sections.isEmpty)
            #expect(saved.arrangement.isValid(fileEnd: Double(track.analysis.frameCount)))
            let cues = try #require(saved.automaticCues)
            #expect(!cues.isEmpty)
            #expect(cues.values.allSatisfy { $0.fits(before: Double(track.analysis.frameCount)) })
            let offline = ClockMusicLibrary([])
            let reopened = try ReplicaModel(root: root, playback: PlaybackController(offline: true),
                                            musicLibraryProvider: offline, automaticTraktorSources: [])
            let reopenedCache = try #require(await reopened.currentLibraryArrangement(track))
            #expect(reopenedCache.arrangement == saved.arrangement)
            #expect(reopenedCache.automaticCues == cues)
            #expect(reopened.performance.cues[track.id] == [0: cue])
            #expect(offline.preparations == 0)
            print("Exact Music export restored sections=\(saved.arrangement.sections.count) cues=\(cues.count)")
            await reopened.finishForShutdown()
        } else {
            #expect(cache == nil)
        }
    }
}
#endif

@Test(arguments: [false, true], [false, true]) @MainActor
func libraryRecoversSavedArrangementOnBattery(hot: Bool, globalAnalysisEnabled: Bool) async throws {
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let item = clockItem("battery-arrangement", duration: 16)
    var analysis = try AudioAnalyzer.waveformOnly(url: clockFixture())
    analysis.deepBeatAnalysis = .init(audio: .init(analysis), profile: .current, coveredFrames: analysis.frameCount,
                                      windowCount: 1, candidate: nil)
    var track = try Track(title: item.title, mediaFilename: "clock.native", analysis: analysis)
    track.nativeLibraryOnly = true
    track.musicLibrarySources = [item.source]
    track.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 12, sampleRate: analysis.sampleRate)
    track.preparation.gridLocked = true
    track.preparation.correctedKey = .init(tonic: 5, mode: .minor)
    let end = Double(analysis.frameCount)
    let reply = SharedTrackArrangement(analysis: analysis, arrangement: .init(
        sections: [.init(start: 0, end: end, role: .intro)], landmarks: [], musicalEnd: end, rhythmicEnd: nil))
    let resolved = try #require(SharedTrackArrangement.resolve([reply.recordName: try reply.encoded()], for: track))
    try await checkSavedArrangementOnBattery(workspace: workspace, track: track, item: item, reply: resolved,
                                              hot: hot, globalAnalysisEnabled: globalAnalysisEnabled)
}

#if os(macOS)
    @Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_BATTERY_ARRANGEMENT_FIXTURE"] != nil),
          arguments: [false, true])
    @MainActor func libraryRecoversPrivateSavedArrangementOnBattery(recoverRhythm: Bool) async throws {
        let fixture = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["TDJ_BATTERY_ARRANGEMENT_FIXTURE"]))
        let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: workspace) }
        let archive = try JSONDecoder().decode(LibrarySnapshot.self, from: Data(contentsOf: fixture.appendingPathComponent("library.json")))
        try #require(archive.tracks.indices.contains(98))
        var track = archive.tracks[98]
        let rhythm = fixture.appendingPathComponent(SharedAnalysisCatalogue.recordName(for: track.analysis) + ".payload")
        let rhythmReply = try Data(contentsOf: rhythm)
        let verifiedRhythm = try #require(SharedAnalysisCatalogue.decode(rhythmReply, matching: track))
        track.analysis.deepBeatAnalysis = recoverRhythm ? nil : verifiedRhythm
        if recoverRhythm {
            track.preparation.grid = try #require(track.grid)
            track.preparation.gridLocked = true
            track.preparation.correctedKey = track.key
        }
        let names = SharedTrackArrangement.lookupNames(for: track.analysis)
        var replies: [String: Data] = [:]
        for name in names {
            replies[name] = try? Data(contentsOf: fixture.appendingPathComponent(name + ".payload"))
        }
        let reply = try #require(SharedTrackArrangement.resolve(replies, for: track))
        let store = try WorkspaceStore(root: workspace)
        let waveform = try #require(track.analysis.waveformReference)
        try FileManager.default.createDirectory(at: store.waveformDirectory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: fixture.appendingPathComponent("RepairedWaveforms").appendingPathComponent(waveform),
                                         to: store.waveformDirectory.appendingPathComponent(waveform))
        let item = MusicLibraryItem(source: try #require(track.musicLibrarySources?.first), title: track.title,
                                    artist: track.artist, duration: track.analysis.duration, assetURL: workspace,
                                    availability: .available)
        try await checkSavedArrangementOnBattery(workspace: workspace, track: track, item: item, reply: reply,
                                                  hot: false, globalAnalysisEnabled: true,
                                                  retainedRhythm: recoverRhythm ? rhythmReply : nil)
    }
#endif

@MainActor private func checkSavedArrangementOnBattery(
    workspace: URL, track: Track, item: MusicLibraryItem, reply: SharedTrackArrangement.Resolution,
    hot: Bool, globalAnalysisEnabled: Bool, retainedRhythm: Data? = nil
) async throws {
    let store = try WorkspaceStore(root: workspace)
    var snapshot = LibrarySnapshot()
    snapshot.tracks = [track]
    let original = try #require(try store.save(snapshot).tracks.first)
    #expect(!original.needsCurrentLibraryAnalysis)
    let pending = PendingSharedArrangement(root: workspace, track: original)
    try pending.retain(reply)
    let rhythm = PendingSharedRhythm(root: workspace)
    let rhythmName = SharedAnalysisCatalogue.recordName(for: original.analysis)
    if let retainedRhythm { try rhythm.retain(retainedRhythm, named: rhythmName) }
    let provider = ClockMusicLibrary([item])
    provider.beforePreparation = { _ in throw MusicLibraryError.missingAudio }
    let model = try ReplicaModel(root: workspace, playback: PlaybackController(offline: true),
                                 musicLibraryProvider: provider, automaticTraktorSources: [])
    model.updateLibraryAnalysisConditions(.init(externalPower: false, thermalState: hot ? .serious : .nominal))
    model.musicLibraryCatalog = provider.snapshot
    let retryAt = Date().addingTimeInterval(300)
    if retainedRhythm != nil { model.sharedAnalysisRetryAt = retryAt }
    model.nativeMusic.wanted = true
    model.startNativeMusicAnalysis(useSavedSharedReply: { globalAnalysisEnabled })
    await model.flushNativeMusicAnalysis()
    #expect(provider.preparations == 0)
    let reopened = try #require(try store.load(includeWaveforms: false).track(id: track.id))
    if let retainedRhythm {
        let expected = try #require(SharedAnalysisCatalogue.decode(retainedRhythm, matching: original))
        let restored = reopened.analysis.deepBeatAnalysis == expected
        let waveform = try store.hydrate(reopened).analysis.waveform
        let previousWaveform = try store.hydrate(original).analysis.waveform
        print("Idle library rhythm restored=\(restored) prepares=\(provider.preparations) "
            + "frames=\(reopened.analysis.deepBeatAnalysis?.coveredFrames ?? 0) bins=\(waveform.count)")
        #expect(restored && rhythm.read(rhythmName) == nil)
        #expect(!waveform.isEmpty && waveform == previousWaveform)
        #expect(model.sharedAnalysisRetryAt == retryAt)
    }
    let url = model.arrangementURL(track.id)
    if hot || !globalAnalysisEnabled {
        #expect(!FileManager.default.fileExists(atPath: url.path) && pending.hasSavedReply)
        #expect(model.libraryAnalysisNeedsWork)
    } else {
        try #require(FileManager.default.fileExists(atPath: url.path))
        let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: url))
        #expect(saved.arrangement == reply.arrangement && saved.automaticCues?.isEmpty == false)
        #expect(!pending.hasSavedReply && !model.libraryAnalysisNeedsWork)
        #expect(try measuredAttempts(workspace).contains { $0.pass == "structure" && $0.source == "savedSharedArrangement" })
    }
    #expect(reopened.preparation == original.preparation)
    await model.finishForShutdown()
}

@Test(arguments: [6, 8], [false, true]) @MainActor
func libraryUpgradesMigratedArrangementFromSavedReplyOnPower(version: Int, sharedEnabled: Bool) async throws {
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let item = clockItem("saved-arrangement-upgrade", duration: 16)
    var analysis = try AudioAnalyzer.waveformOnly(url: clockFixture())
    analysis.deepBeatAnalysis = .init(audio: .init(analysis), profile: .current, coveredFrames: analysis.frameCount,
                                      windowCount: 1, candidate: nil)
    var track = try Track(title: item.title, mediaFilename: "clock.native", analysis: analysis)
    track.nativeLibraryOnly = true
    track.musicLibrarySources = [item.source]
    track.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: analysis.sampleRate)
    track.preparation.gridLocked = true
    track.preparation.correctedKey = .init(tonic: 5, mode: .minor)

    let end = Double(analysis.frameCount)
    let old = SharedTrackArrangement(analysis: analysis, arrangement: .init(
        sections: [.init(start: 0, end: end, role: .intro)], landmarks: [], musicalEnd: end, rhythmicEnd: nil))
    var fields = try #require(JSONSerialization.jsonObject(with: old.encoded()) as? [String: Any])
    fields["version"] = 6
    let names = SharedTrackArrangement.lookupNames(for: analysis)
    let migrated = try #require(SharedTrackArrangement.resolve(
        [names[1]: try JSONSerialization.data(withJSONObject: fields)], for: track))
    let new = SharedTrackArrangement(analysis: analysis, arrangement: .init(sections: [
        .init(start: 0, end: end / 2, role: .intro),
        .init(start: end / 2, end: end, role: .chorus),
    ], landmarks: [], musicalEnd: end, rhythmicEnd: nil))
    let current = try #require(SharedTrackArrangement.resolve([new.recordName: try new.encoded()], for: track))
    _ = try await checkMigratedLibraryArrangementUpgrade(
        workspace: workspace, track: track, item: item, migrated: migrated,
        reply: version == 6 ? migrated : current, sharedEnabled: sharedEnabled)
}

@MainActor private func checkMigratedLibraryArrangementUpgrade(
    workspace: URL, track: Track, item: MusicLibraryItem, migrated: SharedTrackArrangement.Resolution,
    reply: SharedTrackArrangement.Resolution, sharedEnabled: Bool = true
) async throws -> ArrangementCache {
    let store = try WorkspaceStore(root: workspace)
    var snapshot = LibrarySnapshot()
    snapshot.tracks = [track]
    let original = try #require(try store.save(snapshot).tracks.first)
    let pending = PendingSharedArrangement(root: workspace, track: original)
    var old = pending.cache(for: migrated)
    let mark = ArrangementLandmark(frame: 22050, name: "Manual landmark", state: .accepted, locked: true)
    old.arrangement.landmarks.append(mark)
    old.automaticCues = SectionCueAllocator.allocate(sections: old.arrangement.sections, existing: [:], alreadyPrepared: false)
    let url = CloudPreparationVault.arrangementURL(root: workspace, trackID: track.id)
    try old.write(to: url)
    let previous = try Data(contentsOf: url)
    let reference = try #require(original.analysis.waveformReference)
    let waveform = store.waveformDirectory.appendingPathComponent(reference)
    let previousWaveform = try Data(contentsOf: waveform)
    try pending.retain(reply)

    let provider = ClockMusicLibrary([item])
    provider.beforePreparation = { _ in throw MusicLibraryError.missingAudio }
    let model = try ReplicaModel(root: workspace, playback: PlaybackController(offline: true),
                                 musicLibraryProvider: provider, automaticTraktorSources: [])
    let cue = PerformanceCue(frame: 44100, sectionName: "Manual cue")
    model.performance.cues[track.id] = [3: cue]
    model.updateLibraryAnalysisConditions(.init(externalPower: true, thermalState: .nominal))
    model.musicLibraryCatalog = provider.snapshot
    model.nativeMusic.wanted = true
    model.startNativeMusicAnalysis(useSavedSharedReply: { sharedEnabled })
    await model.flushNativeMusicAnalysis()
    await model.finishForShutdown()

    let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: url))
    if sharedEnabled && reply.version == MusicalStructureAnalyzer.version {
        #expect(provider.preparations == 0)
        #expect(saved.isCurrent(for: original.analysis, context: .init(track: original)))
        var expected = reply.arrangement
        expected.retainCorrections(from: old.arrangement)
        #expect(saved.arrangement == expected)
        #expect(saved.automaticCues?.isEmpty == false && !pending.hasSavedReply)
        #expect(try measuredAttempts(workspace).contains { $0.pass == "structure" && $0.source == "savedSharedArrangement" })
        let vault = try CloudPreparationVault(root: workspace.appendingPathComponent("RecoveryVersions"))
        let revision = try #require(try vault.list().first)
        #expect(try vault.read(revision.id).arrangement == previous)
    } else {
        #expect(provider.preparations == 1)
        #expect(try Data(contentsOf: url) == previous && pending.hasSavedReply)
    }
    #expect(try Data(contentsOf: waveform) == previousWaveform)
    #expect(try store.load(includeWaveforms: false).track(id: track.id)?.preparation == original.preparation)
    #expect(model.performance.cues[track.id]?[3] == cue)
    return saved
}

@Test @MainActor func libraryRetriesStructureWhenItsSourceCancelsWithoutCancellingTheTask() async throws {
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let item = clockItem("cancelled-source", duration: 16)
    var analysis = try AudioAnalyzer.waveformOnly(url: clockFixture())
    analysis.deepBeatAnalysis = .init(audio: .init(analysis), profile: .current, coveredFrames: analysis.frameCount,
                                      windowCount: 1, candidate: nil)
    var track = try Track(title: item.title, mediaFilename: "clock.native", analysis: analysis)
    track.nativeLibraryOnly = true
    track.musicLibrarySources = [item.source]
    track.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: analysis.sampleRate)
    track.preparation.gridLocked = true
    track.preparation.correctedKey = .init(tonic: 5, mode: .minor)
    let end = Double(analysis.frameCount)
    let shared = SharedTrackArrangement(analysis: analysis, arrangement: .init(sections: [
        .init(start: 0, end: end / 2, role: .intro),
        .init(start: end / 2, end: end, role: .chorus),
    ], landmarks: [], musicalEnd: end, rhythmicEnd: nil))
    let reply = try #require(SharedTrackArrangement.resolve([shared.recordName: try shared.encoded()], for: track))
    _ = try await checkLibraryStructureRetry(workspace: workspace, track: track, item: item, reply: reply)
}

@MainActor private func checkLibraryStructureRetry(
    workspace: URL, track: Track, item: MusicLibraryItem, reply: SharedTrackArrangement.Resolution
) async throws -> ArrangementCache {
    let store = try WorkspaceStore(root: workspace)
    var snapshot = LibrarySnapshot()
    snapshot.tracks = [track]
    let original = try #require(try store.save(snapshot).tracks.first)
    let provider = ClockMusicLibrary([item])
    let model = try ReplicaModel(root: workspace, playback: PlaybackController(offline: true),
                                 musicLibraryProvider: provider, automaticTraktorSources: [])
    let cue = PerformanceCue(frame: 22050, sectionName: "Manual cue")
    model.performance.cues[track.id] = [3: cue]
    provider.beforePreparation = { [weak model] _ in
        #expect(model?.nativeMusic.activePass == .structure)
        #expect(!Task.isCancelled)
        throw CancellationError()
    }
    model.updateLibraryAnalysisConditions(.init(externalPower: true, thermalState: .nominal))
    model.musicLibraryCatalog = provider.snapshot
    model.nativeMusic.wanted = true
    model.startNativeMusicAnalysis(useSavedSharedReply: { true })
    await model.flushNativeMusicAnalysis()

    let before = try measuredAttempts(workspace)
    #expect(before.last?.pass == "structure" && before.last?.outcome == "cancelled")
    #expect(provider.preparations == 1 && model.libraryAnalysisNeedsWork)
    #expect(model.nativeMusic.completedAnalysisJobs[.structure]?.isEmpty != false)
    let file = model.arrangementURL(track.id)
    #expect(!FileManager.default.fileExists(atPath: file.path))

    let pending = PendingSharedArrangement(root: workspace, track: original)
    try pending.retain(reply)
    model.startNativeMusicAnalysis(useSavedSharedReply: { true })
    await model.flushNativeMusicAnalysis()
    await model.finishForShutdown()

    let after = try measuredAttempts(workspace)
    #expect(after.count == before.count + 1)
    #expect(Array(after.prefix(before.count)).map(\.attemptID) == before.map(\.attemptID))
    #expect(after.last?.pass == "structure" && after.last?.source == "savedSharedArrangement")
    #expect(after.last?.outcome == "success")
    #expect(provider.preparations == 1 && !pending.hasSavedReply && !model.libraryAnalysisNeedsWork)
    try #require(FileManager.default.fileExists(atPath: file.path))
    let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: file))
    #expect(saved.arrangement == reply.arrangement && saved.automaticCues?.isEmpty == false)
    #expect(try store.load(includeWaveforms: false).track(id: track.id)?.preparation == original.preparation)
    #expect(model.performance.cues[track.id]?[3] == cue)
    return saved
}

@Test(arguments: [false, true]) @MainActor
func structureCancelsForPowerOrHeatAndResumesWithoutRepeatingMatching(heat: Bool) async throws {
    let item = clockItem("structure-interruption", duration: 16)
    let provider = ClockMusicLibrary([item])
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let (started, signal) = AsyncStream<Void>.makeStream()
    var reads: [NativeMusicAnalysisQueue.Pass] = []
    provider.beforePreparation = { [weak model] _ in
        let pass = try #require(model?.nativeMusic.activePass)
        reads.append(pass)
        if pass == .structure {
            signal.yield(())
            try await Task.sleep(for: .seconds(30))
        }
    }
    await model.openNativeMusicLibrary()
    var iterator = started.makeAsyncIterator()
    _ = await iterator.next()
    model.updateLibraryAnalysisConditions(.init(externalPower: heat, thermalState: heat ? .serious : .nominal))
    await model.flushNativeMusicAnalysis()
    let track = try #require(model.preparedTrack(for: item))
    let interrupted: [NativeMusicAnalysisQueue.Pass] = AnalysisExecution.supportsAcceleration
        ? [.matching, .deep, .structure] : [.matching, .structure]
    #expect(reads == interrupted)
    #expect(!FileManager.default.fileExists(atPath: model.arrangementURL(track.id).path))
    #expect(model.libraryAnalysisNeedsWork)
    #expect(model.nativeMusic.measurements.contains { $0.pass == "structure" && $0.outcome == "cancelled" })
    provider.beforePreparation = { [weak model] _ in reads.append(try #require(model?.nativeMusic.activePass)) }
    model.updateLibraryAnalysisConditions(.init(externalPower: true, thermalState: .fair))
    await model.flushNativeMusicAnalysis()
    #expect(reads == interrupted + [.structure])
    #expect(FileManager.default.fileExists(atPath: model.arrangementURL(track.id).path))
    #expect(!model.libraryAnalysisNeedsWork)
    await model.finishForShutdown()
}

@Test func detailedAnalysisRequiresPowerAndSuitableThermalState() {
    #expect(LibraryAnalysisConditions(externalPower: false, thermalState: .nominal).pauseMessage != nil)
    #expect(LibraryAnalysisConditions(externalPower: true, thermalState: .nominal).pauseMessage == nil)
    #expect(LibraryAnalysisConditions(externalPower: true, thermalState: .fair).pauseMessage == nil)
    #expect(LibraryAnalysisConditions(externalPower: true, thermalState: .serious).pauseMessage != nil)
    #expect(LibraryAnalysisConditions(externalPower: true, thermalState: .critical).pauseMessage != nil)
}

@Test @MainActor func waitingStructureAllowsNewMatchingAndRetainsSourceFailures() async throws {
    let first = clockItem("waiting-first", duration: 16)
    let broken = clockItem("unavailable", duration: 8)
    let added = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "waiting-new"), title: "New track", artist: "Fixture",
        duration: 16, assetURL: clockFixture().deletingLastPathComponent().appendingPathComponent("clock-b-128.wav"),
        availability: .available)
    let provider = ClockMusicLibrary([first])
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    model.updateLibraryAnalysisConditions(.init(externalPower: false, thermalState: .nominal))
    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    #expect(provider.preparations == 1)
    provider.beforePreparation = { item in
        if item.id == broken.id { throw MusicLibraryError.missingAudio }
    }
    model.musicLibraryCatalog = .init(items: [first, broken, added], playlists: [])
    model.startNativeMusicAnalysis()
    await model.flushNativeMusicAnalysis()
    let firstTrack = try #require(model.preparedTrack(for: first))
    let newTrack = try #require(model.preparedTrack(for: added))
    #expect(model.preparedTrack(for: broken) == nil)
    #expect(provider.preparations == 3)
    #expect(!FileManager.default.fileExists(atPath: model.arrangementURL(firstTrack.id).path))
    #expect(!FileManager.default.fileExists(atPath: model.arrangementURL(newTrack.id).path))
    #expect(model.libraryAnalysisNeedsWork)
    let attempts = try measuredAttempts(workspace)
    #expect(attempts.contains { $0.jobID == broken.id && $0.pass == "matching" && $0.outcome == "failed" })
    model.startNativeMusicAnalysis()
    await model.flushNativeMusicAnalysis()
    #expect(provider.preparations == 3)
    await model.finishForShutdown()
}

@Test(arguments: [true, false]) @MainActor
func sharedArrangementRetainsCorrectionsOnlyForTheSameAudio(sameAudio: Bool) async throws {
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: workspace) }
    let store = try WorkspaceStore(root: workspace)
    let analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture",
        contentSHA256: String(repeating: "a", count: 64), sampleRate: 44100, frameCount: 441000,
        channelCount: 2, waveformFramesPerBin: 512, waveform: [], bpm: 120, beatAnchorFrame: 0,
        tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    var track = try Track(title: "Song", mediaFilename: "fixture.caf", analysis: analysis)
    track.preparation.gridIsManual = true
    track.preparation.grid = try BeatGrid(bpm: 123, anchorFrame: 321, sampleRate: analysis.sampleRate)
    track.preparation.correctedKey = .init(tonic: 2, mode: .minor)
    var snapshot = LibrarySnapshot()
    snapshot.tracks = [track]
    try store.save(snapshot)
    let model = try ReplicaModel(root: workspace, playback: PlaybackController(offline: true))
    let manualCue = PerformanceCue(frame: 88_200, kind: .cue)
    model.performance.cues[track.id] = [7: manualCue]
    await model.flushPerformanceWrites()
    let section = ArrangementSection(start: 0, end: 441000, role: .verse, name: "Saved section", locked: true)
    let old = ArrangementCache(
        version: MusicalStructureAnalyzer.version - 1,
        content: sameAudio ? analysis.contentSHA256 : String(repeating: "b", count: 64), configuration: "fixture",
        arrangement: .init(sections: [section], landmarks: [], musicalEnd: 441000, rhythmicEnd: nil))
    try old.write(to: model.arrangementURL(track.id))
    let previousBytes = try Data(contentsOf: model.arrangementURL(track.id))

    let incoming = ArrangementCache(
        version: MusicalStructureAnalyzer.version, content: analysis.contentSHA256, configuration: "fixture",
        context: .init(track: track),
        arrangement: .init(sections: [.init(start: 0, end: 441000, role: .intro)], landmarks: [],
            musicalEnd: 441000, rhythmicEnd: nil))
    let adopted = try #require(try await model.saveSharedArrangement(incoming, track: track))

    let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: model.arrangementURL(track.id)))
    let expectedSection = try #require(sameAudio ? section : incoming.arrangement.sections.first)
    #expect(saved.arrangement.sections == [expectedSection])
    #expect(saved.automaticCues?[0]?.sectionName == expectedSection.label)
    #expect(saved.arrangement == adopted.arrangement)
    #expect(model.library.track(id: track.id)?.preparation == track.preparation)
    #expect(model.performance.cues[track.id] == [7: manualCue])
    let persisted = try PerformancePreparation.load(from: workspace.appendingPathComponent("performance.json"))
    #expect(persisted.cues[track.id] == [7: manualCue])
    let history = try CloudPreparationVault(root: workspace.appendingPathComponent("RecoveryVersions"))
    if sameAudio {
        let revision = try #require(try history.list().first)
        #expect(try history.read(revision.id).arrangement == previousBytes)
    } else {
        #expect(try history.list().isEmpty)
        let retained = CloudPreparationVault.arrangementURL(
            root: history.root, trackID: CloudPreparationVault.digest(previousBytes))
        #expect(try Data(contentsOf: retained) == previousBytes)
    }
    let repeated = try #require(try await model.saveSharedArrangement(incoming, track: track))
    #expect(repeated.arrangement == saved.arrangement)
    await model.finishForShutdown()
}
