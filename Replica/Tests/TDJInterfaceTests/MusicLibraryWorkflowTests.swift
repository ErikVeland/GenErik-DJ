import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@MainActor private final class FixtureMusicLibrary: LocalMusicLibraryProviding {
    var allowsCachedCatalog: Bool { error != .permissionDenied }
    var reads = 0
    var preparations: [String] = []
    var error: MusicLibraryError?
    var holdCatalog = false
    var catalogGate: CheckedContinuation<Void, Never>?
    var snapshot: MusicLibraryCatalog
    init(_ items: [MusicLibraryItem]) { snapshot = .init(items: items, playlists: []) }
    func catalog() async throws -> MusicLibraryCatalog {
        reads += 1
        if holdCatalog { await withCheckedContinuation { catalogGate = $0 } }
        if let error { throw error }
        return snapshot
    }
    func prepare(_ item: MusicLibraryItem, in directory: URL) async throws -> PreparedMusicLibraryAudio {
        preparations.append(item.id)
        return .init(url: try #require(item.assetURL), metadata: .init(item: item))
    }
}

@MainActor private func musicWorkflow() throws -> (ReplicaModel, FixtureMusicLibrary, URL) {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { root.deleteLastPathComponent() }
    let source = root.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let items: [MusicLibraryItem] = [
        .init(
            source: .init(platform: .iosMusic, persistentID: "bad"), title: "Missing file", artist: "",
            assetURL: source.deletingLastPathComponent().appendingPathComponent("missing.wav"), availability: .available
        ),
        .init(
            source: .init(platform: .iosMusic, persistentID: "local"), title: "Synced song",
            artist: "Library performer", genre: "House", assetURL: source, availability: .available),
        .init(
            source: .init(platform: .iosMusic, persistentID: "cloud"), title: "Not downloaded", artist: "",
            assetURL: nil, availability: .notDownloaded),
        .init(
            source: .init(platform: .iosMusic, persistentID: "protected"), title: "Protected song", artist: "",
            assetURL: source, availability: .protected),
    ]
    let provider = FixtureMusicLibrary(items)
    let workspace = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    return (model, provider, workspace)
}

@Test @MainActor func musicLibraryAccessIsExplicitAndDeniedRefreshDoesNotExposeOldCatalog() async throws {
    let (model, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    #expect(provider.reads == 0)
    await model.refreshMusicLibrary()
    #expect(provider.reads == 1)
    #expect(model.musicLibraryCatalog?.items.count == 4)
    provider.error = .permissionDenied
    await model.refreshMusicLibrary()
    #expect(model.musicLibraryCatalog == nil)
    #expect(model.musicLibraryError == MusicLibraryError.permissionDenied.localizedDescription)
    #expect(model.library.tracks.isEmpty)
}

@Test @MainActor func closingLibraryDuringRefreshRetainsOneOwnedRead() async throws {
    let (model, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    provider.holdCatalog = true
    let first = Task { await model.refreshMusicLibrary() }
    while provider.catalogGate == nil { await Task.yield() }
    first.cancel()
    let reopened = Task { await model.refreshMusicLibrary() }
    await Task.yield()
    #expect(model.musicLibraryRefreshing)
    #expect(provider.reads == 1)
    provider.catalogGate?.resume()
    provider.catalogGate = nil
    await first.value
    await reopened.value
    #expect(provider.reads == 1)
    #expect(!model.musicLibraryRefreshing)
    #expect(model.musicLibraryCatalog?.items.count == 4)
    #expect(model.musicLibraryCatalogVersion == 1)
}

@Test @MainActor func relaunchShowsCachedSongsBeforeFreshAvailabilityReturns() async throws {
    let (first, _, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    await first.refreshMusicLibrary()

    let refreshed = FixtureMusicLibrary([])
    refreshed.holdCatalog = true
    let reopened = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: refreshed,
        deferWorkspaceLoad: true)
    let refresh = Task { await reopened.refreshMusicLibrary() }
    while refreshed.catalogGate == nil { await Task.yield() }
    #expect(reopened.musicLibraryRefreshing)
    #expect(!reopened.workspaceReady)
    #expect(reopened.musicLibraryCatalog?.songs().map(\.title) == ["Missing file", "Synced song"])
    refreshed.catalogGate?.resume()
    await refresh.value
    #expect(reopened.workspaceReady)
    #expect(reopened.musicLibraryCatalog?.songs().isEmpty == true)
}

@Test @MainActor func deferredWorkspaceRejectsInvalidSavedLibraryWithoutReplacingIt() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let invalidLibrary = Data("Invalid library".utf8)
    try invalidLibrary.write(to: store.libraryURL)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), deferWorkspaceLoad: true)

    #expect(!model.workspaceReady)
    #expect(await model.prepareWorkspaceForUse() == false)
    #expect(!model.workspaceReady)
    #expect(try Data(contentsOf: store.libraryURL) == invalidLibrary)
}

@Test @MainActor func relaunchDoesNotShowCachedSongsWithoutMusicPermission() async throws {
    let (first, _, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    await first.refreshMusicLibrary()

    let denied = FixtureMusicLibrary([])
    denied.error = .permissionDenied
    denied.holdCatalog = true
    let reopened = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: denied)
    let refresh = Task { await reopened.refreshMusicLibrary() }
    while denied.catalogGate == nil { await Task.yield() }
    #expect(reopened.musicLibraryCatalog == nil)
    denied.catalogGate?.resume()
    await refresh.value
    #expect(reopened.musicLibraryError == MusicLibraryError.permissionDenied.localizedDescription)
}

@Test @MainActor func musicLibraryBatchContinuesAfterFailureAndPreparedSongReachesDeck() async throws {
    let (model, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    await model.refreshMusicLibrary()
    let catalog = try #require(model.musicLibraryCatalog)
    await model.importMusicLibraryItems(Set(catalog.items.map(\.id)))
    #expect(provider.preparations.count == 2)
    #expect(model.musicLibraryFailures.count == 3)
    #expect(!model.importing)
    #expect(model.library.tracks.count == 1)
    let item = catalog.items[1]
    let track = try #require(model.preparedTrack(for: item))
    #expect(track.title == "Synced song")
    #expect(track.artist == "Library performer")
    #expect(track.genre == "House")
    #expect(track.bpm != nil)
    #expect(model.library.events.isEmpty)
    await model.importMusicLibraryItems([item.id])
    #expect(provider.preparations.count == 2)
    #expect(model.library.tracks.count == 1)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    let audio = model.playback.core.renderOffline(frames: 48000)
    #expect(audio.left.contains { $0 != 0 })
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    let restored = try model.store.load()
    #expect(restored.tracks[0].musicLibrarySources == [item.source])
    #expect(
        try FileManager.default.contentsOfDirectory(atPath: root.path).allSatisfy { !$0.hasPrefix(".music-import-") })
    model.stopAudio()
}

@MainActor private final class SuspendedMusicLibrary: LocalMusicLibraryProviding {
    let started = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let item: MusicLibraryItem
    init(url: URL) {
        item = .init(
            source: .init(platform: .iosMusic, persistentID: "waiting"), title: "Waiting song", artist: "",
            assetURL: url, availability: .available)
    }
    func catalog() async throws -> MusicLibraryCatalog { .init(items: [item], playlists: []) }
    func prepare(_ item: MusicLibraryItem, in directory: URL) async throws -> PreparedMusicLibraryAudio {
        started.continuation.yield(())
        for await _ in release.stream { break }
        try Task.checkCancellation()
        return .init(url: try #require(item.assetURL), metadata: .init(item: item))
    }
}

@Test @MainActor func backgroundMusicPreparationDoesNotHoldTransportControls() async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let provider = SuspendedMusicLibrary(url: source)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    await model.importFiles([source])
    let id = try #require(model.library.tracks.first?.id)
    model.load(trackID: id, deck: .a)
    await model.flushWrites()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    await model.refreshMusicLibrary()
    model.startMusicLibraryImport([provider.item.id])
    var iterator = provider.started.stream.makeAsyncIterator()
    _ = await iterator.next()
    #expect(model.importing && model.musicLibraryPreparing)
    model.showLibrary()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    #expect(model.playbackSnapshot?.a.phase == .paused)
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    #expect(model.playbackSnapshot?.a.phase == .playing)
    model.cancelMusicLibraryImport()
    await model.flushMusicLibraryImport()
    #expect(!model.importing && !model.musicLibraryPreparing)
    #expect(model.loaded[.a] == id)
    #expect(model.playbackSnapshot?.a.phase == .playing)
    await model.finishForShutdown()
}

@Test @MainActor func ownedMusicBatchFinishesAndCoalescesRepeatedStarts() async throws {
    let (model, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    await model.refreshMusicLibrary()
    let item = try #require(model.musicLibraryCatalog?.items.first { $0.source.persistentID == "local" })
    model.startMusicLibraryImport([item.id])
    model.startMusicLibraryImport([item.id])
    #expect(model.musicLibraryPreparing)
    await model.flushMusicLibraryImport()
    #expect(provider.preparations == [item.id])
    #expect(model.preparedTrack(for: item) != nil)
    #expect(!model.importing && !model.musicLibraryPreparing)
    model.startMusicLibraryImport([item.id])
    await model.flushMusicLibraryImport()
    #expect(provider.preparations == [item.id])
}

@Test @MainActor func shutdownCancelsOwnedMusicPreparation() async throws {
    let provider = SuspendedMusicLibrary(url: URL(fileURLWithPath: "/unused.wav"))
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    await model.refreshMusicLibrary()
    model.startMusicLibraryImport([provider.item.id])
    var iterator = provider.started.stream.makeAsyncIterator()
    _ = await iterator.next()
    await model.finishForShutdown()
    #expect(!model.importing && !model.musicLibraryPreparing)
    #expect(model.library.tracks.isEmpty)
}

@Test @MainActor func automaticNativeLibraryAnalysisKeepsOriginalAudioInPlace() async throws {
    let (model, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    #expect(model.musicLibraryCatalog?.items.count == 4)
    #expect(provider.preparations.count == 2)
    let track = try #require(model.preparedTrack(for: provider.snapshot.items[1]))
    #expect(track.nativeLibraryOnly == true)
    #expect(
        !FileManager.default.fileExists(
            atPath: model.store.mediaDirectory.appendingPathComponent(track.mediaFilename).path))
    #expect(model.musicLibraryFailures[provider.snapshot.items[0].id] != nil)
    #expect(model.analysisProgress?.total == 2)
    #expect(model.analysisProgress?.message?.contains("need review") == true)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func nativeAnalysedSongLoadsFromTheMusicFileWithoutAnImportedCopy(savedID: Bool) async throws {
    let (model, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    let item = provider.snapshot.items[1]
    let track = try #require(model.preparedTrack(for: item))
    if savedID {
        try #require(track.nativeLibraryOnly == true)
        model.load(trackID: track.id, deck: .a)
    } else {
        model.loadNativeMusic(item, deck: .a)
    }
    #expect(model.pendingNativeSelection[.a]?.id == item.id)
    await model.flushWrites()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    let audio = model.playback.core.renderOffline(frames: 48000)
    #expect(audio.left.contains { $0 != 0 })
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    let generation = model.playback.core.snapshot()?.a.generation
    model.load(trackID: track.id, deck: .a)
    #expect(model.pendingNativeSelection[.a] == nil)
    #expect(model.playback.core.snapshot()?.a.generation == generation)
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    #expect(
        !FileManager.default.fileExists(
            atPath: model.store.mediaDirectory.appendingPathComponent(track.mediaFilename).path))
    await model.finishForShutdown()
}

@Test @MainActor func loadingAnUnanalysedSongPrioritisesItOverTheBackgroundQueue() async throws {
    let (model, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    await model.openNativeMusicLibrary()
    let item = provider.snapshot.items[1]
    model.loadNativeMusic(item, deck: .a)
    await model.flushWrites()
    #expect(model.preparedTrack(for: item) != nil)
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    #expect(model.playback.core.renderOffline(frames: 48000).left.contains { $0 != 0 })
    await model.finishForShutdown()
}

@Test @MainActor func musicChangesDuringCatalogReadTriggerOneFreshRead() async throws {
    let (model, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    provider.holdCatalog = true
    let first = Task { await model.refreshMusicLibrary() }
    while provider.catalogGate == nil { await Task.yield() }
    model.musicLibraryDidChange()
    model.musicLibraryDidChange()
    provider.holdCatalog = false
    provider.catalogGate?.resume()
    await first.value
    let deadline = ContinuousClock.now + .seconds(5)
    while model.musicLibraryCatalogVersion < 2, ContinuousClock.now < deadline { await Task.yield() }
    #expect(model.musicLibraryCatalogVersion == 2)
    #expect(provider.reads == 2)
}

@Test @MainActor func catalogRefreshKeepsNewLoadsAvailableAndDefersCleanupUntilPerformanceEnds() async throws {
    let (model, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    let peer = provider.snapshot.items[1]
    let fixtures = try #require(peer.assetURL).deletingLastPathComponent()
    let ageing = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "retired"), title: "Previous download", artist: "",
        assetURL: fixtures.appendingPathComponent("clock-b-120.wav"), availability: .available)
    let newcomer = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "new"), title: "New download", artist: "",
        assetURL: fixtures.appendingPathComponent("clock-b-128.wav"), availability: .available)
    let analysis = try AudioAnalyzer.waveformOnly(url: try #require(ageing.assetURL))
    let snapshot = try await model.service.registerNativePlayback(analysis: analysis, metadata: .init(item: ageing))
    model.adoptLibrary(snapshot)
    let saved = try #require(model.preparedTrack(for: ageing))

    provider.snapshot = .init(items: [peer, ageing], playlists: [])
    await model.refreshMusicLibrary()
    model.loadNativeMusic(peer, deck: .b)
    await model.flushWrites()
    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 512)
    let before = try #require(model.playback.core.snapshot()?.b)
    try #require(before.phase == .playing && model.playback.core.performanceWorkGate.isProtected)

    provider.snapshot = .init(items: [peer, newcomer], playlists: [])
    await model.refreshMusicLibrary()
    #expect(model.musicLibraryCatalog?.items.map(\.id) == [peer.id, newcomer.id])
    #expect(model.musicLibraryAvailabilityCurrent)
    #expect(model.preparedTrack(for: ageing) == saved)
    let archive = root.appendingPathComponent("UnavailableTracks")
    #expect(!FileManager.default.fileExists(atPath: archive.path))

    model.loadNativeMusic(newcomer, deck: .a)
    await model.flushWrites()
    #expect(model.preparedTrack(for: newcomer)?.id == model.track(.a)?.id)
    #expect(model.track(.a)?.title == newcomer.title)
    #expect(model.playback.core.snapshot()?.b.generation == before.generation)
    #expect(model.playback.core.snapshot()?.b.phase == .playing)

    model.stopAudio()
    try #require(model.canEndPerformance)
    model.endPerformance()
    let deadline = ContinuousClock.now + .seconds(5)
    while model.preparedTrack(for: ageing) != nil, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
    try #require(model.preparedTrack(for: ageing) == nil)
    #expect(model.preparedTrack(for: newcomer) != nil)
    #expect(provider.reads == 3)
    let archived = try #require(FileManager.default.contentsOfDirectory(at: archive, includingPropertiesForKeys: nil).first)
    let records = try JSONDecoder().decode([Track].self, from: Data(contentsOf: archived))
    #expect(records.map(\.id) == [saved.id])
    #expect(records.first?.preparation == saved.preparation)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func nativeDeckRecallLoadsFromCachedCatalogueWhileRefreshWaits(hasCachedEvents: Bool) async throws {
    let (first, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    await first.refreshMusicLibrary()
    let item = provider.snapshot.items[1]
    first.loadNativeMusic(item, deck: .a)
    await first.flushWrites()
    let track = try #require(first.track(.a))
    await first.finishForShutdown()

    let directory = root.appendingPathComponent("MagneticGridEvents", isDirectory: true)
    let cache = directory.appendingPathComponent(track.analysis.contentSHA256 + "-v1.json")
    if FileManager.default.fileExists(atPath: cache.path) { try FileManager.default.removeItem(at: cache) }
    if hasCachedEvents {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(["events": [["seconds": 0.35, "weight": 1.0]]]).write(to: cache)
    }

    let held = FixtureMusicLibrary(provider.snapshot.items)
    held.holdCatalog = true
    let reopened = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: held, deferWorkspaceLoad: true)
    #expect(reopened.pendingDeckRecall[.a]?.title == item.title)
    let refresh = Task { await reopened.refreshMusicLibrary() }
    while held.catalogGate == nil { await Task.yield() }
    #expect(await reopened.prepareWorkspaceForUse())
    reopened.startDeckRecall(visibleDecks: DeckID.primary)
    await reopened.flushWrites()
    await reopened.magneticGridPreparation[.a]?.task.value
    #expect(reopened.musicLibraryRefreshing)
    #expect(held.preparations == [item.id])
    #expect(reopened.track(.a)?.id == track.id)
    let recalled = try #require(reopened.playback.core.snapshot()?.a)
    #expect(recalled.phase == .ready)
    #expect((reopened.preparedMagneticGridEvents[.a] != nil) == hasCachedEvents)
    #expect(FileManager.default.fileExists(atPath: cache.path) == hasCachedEvents)

    reopened.toggleGridEditing(deck: .a)
    await reopened.magneticGridPreparation[.a]?.task.value
    #expect(held.preparations == Array(repeating: item.id, count: hasCachedEvents ? 1 : 2))
    #expect(reopened.preparedMagneticGridEvents[.a]?.load == reopened.loadIdentity(.a))
    #expect(reopened.playback.core.snapshot()?.a.generation == recalled.generation)

    held.catalogGate?.resume()
    await refresh.value
    await reopened.finishForShutdown()
}

@Test @MainActor func libraryCoverageIncludesUnregisteredDownloadsAndExcludesCloudOnly() async throws {
    let (model, provider, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    let item = provider.snapshot.items[1]
    let analysis = try AudioAnalyzer.analyze(url: try #require(item.assetURL))
    var track = try Track(title: item.title, artist: item.artist, mediaFilename: "fixture.wav", analysis: analysis)
    track.musicLibrarySources = [item.source]
    let coverage = LibraryAnalysisCoverage([track], catalog: provider.snapshot)
    #expect(coverage.catalogueKnown)
    #expect(coverage.analysed == 1)
    #expect(coverage.missing == 1)
    #expect(coverage.deep == 0)
    let onlyRegistered = LibraryAnalysisCoverage([track], catalog: nil)
    #expect(!onlyRegistered.catalogueKnown && onlyRegistered.analysed == 1 && onlyRegistered.missing == 0)
    track.analysis.musicalAnalysisDeferred = true
    let deferred = LibraryAnalysisCoverage([track], catalog: provider.snapshot)
    #expect(deferred.analysed == 0 && deferred.missing == 2)
    await model.finishForShutdown()
}

@Test @MainActor func libraryResumeRequiresExplicitEndPerformanceConfirmation() async throws {
    let (model, _, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    model.nativeMusic.wanted = true
    model.storeAccess.beginPerformance()
    #expect(model.storeAccess.hasActivePerformance)
    #expect(model.requestLibraryAnalysisResume() == .needsEndConfirmation)
    #expect(model.storeAccess.hasActivePerformance)
    #expect(model.requestLibraryAnalysisResume(confirmEndPerformance: true) == .requested)
    #expect(!model.storeAccess.hasActivePerformance)
    await model.finishForShutdown()
}


@Test @MainActor func libraryResumeShowsWaitAndRetriesWhenRefreshReleases() async throws {
    let (model, _, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    model.musicLibraryCatalog = .init(items: [], playlists: [])
    model.nativeMusic.wanted = true
    model.musicLibraryRefreshing = true
    #expect(model.requestLibraryAnalysisResume() == .requested)
    #expect(model.analysisProgress?.message == "Waiting for library refresh.")
    #expect(model.libraryAnalysisOwner == nil)
    let retry = try #require(model.nativeMusic.manualResumeRetry)
    model.musicLibraryRefreshing = false
    await retry.value
    for task in Array(model.nativeMusic.analyses.values) { await task.value }
    #expect(model.nativeMusic.finishedAnalysis != nil)
    #expect(model.analysisProgress == nil)
    await model.finishForShutdown()
}

@Test @MainActor func libraryResumeQueuedTaskNeverStartsDuringPerformance() async throws {
    let (model, _, root) = try musicWorkflow()
    defer { try? FileManager.default.removeItem(at: root) }
    model.musicLibraryCatalog = .init(items: [], playlists: [])
    model.nativeMusic.wanted = true
    model.musicLibraryRefreshing = true
    #expect(model.requestLibraryAnalysisResume() == .requested)
    let retry = try #require(model.nativeMusic.manualResumeRetry)
    model.storeAccess.beginPerformance()
    model.musicLibraryRefreshing = false
    await retry.value
    #expect(model.nativeMusic.manualResumeRetry == nil)
    #expect(model.libraryAnalysisOwner == nil)
    #expect(model.storeAccess.hasActivePerformance)
    await model.finishForShutdown()
}

@Test func completeAnalysisCoverageRequiresKnownCatalogueAndDeepAnalysis() {
    var coverage = LibraryAnalysisCoverage([], catalog: nil)
    #expect(!coverage.isComplete)
    coverage.catalogueKnown = true
    coverage.analysed = 2
    coverage.deep = 1
    #expect(!coverage.isComplete)
    #expect(coverage.deferredDeepCount == 1)
    #expect(coverage.isCompleteForDevice(deepCapable: false, localWorkRemaining: false))
    #expect(!coverage.isCompleteForDevice(deepCapable: true, localWorkRemaining: false))
    #expect(!coverage.isCompleteForDevice(deepCapable: false, localWorkRemaining: true))
    coverage.deep = 2
    coverage.missing = 1
    #expect(!coverage.isComplete)
    coverage.missing = 0
    #expect(coverage.isComplete)
}
