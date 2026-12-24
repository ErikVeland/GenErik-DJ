import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@MainActor private final class HeldNativeLoadLibrary: LocalMusicLibraryProviding {
    let item: MusicLibraryItem
    var held = false
    var holdExport = false
    var temporary = false
    var fails = false
    var preparedURLs: [URL] = []
    let exports = AsyncStream<URL>.makeStream(bufferingPolicy: .bufferingNewest(1))
    var started = AsyncStream<Void>.makeStream()
    var release: CheckedContinuation<Void, Never>?
    func endHold() {
        // Allow subsequent background preparation to finish during shutdown.
        held = false
        holdExport = false
        release?.resume()
        release = nil
    }
    init(url: URL) {
        item = .init(
            source: .init(platform: .iosMusic, persistentID: "owned-native"), title: "Native selection",
            artist: "Selected artist", assetURL: url, availability: .available)
    }
    func catalog() async throws -> MusicLibraryCatalog { .init(items: [item], playlists: []) }
    func prepare(_ item: MusicLibraryItem, in directory: URL) async throws -> PreparedMusicLibraryAudio {
        if held {
            started.continuation.yield(())
            await withCheckedContinuation { release = $0 }
        }
        if fails { throw MusicLibraryError.missingAudio }
        let source = try #require(item.assetURL)
        if temporary {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent(source.lastPathComponent)
            try FileManager.default.copyItem(at: source, to: url)
            preparedURLs.append(url)
            exports.continuation.yield(url)
            if holdExport { await withCheckedContinuation { release = $0 } }
            return .init(url: url, metadata: .init(item: item), temporary: true)
        }
        return .init(url: source, metadata: .init(item: item))
    }
}

@MainActor private func nativeOwnershipFixture() async throws -> (ReplicaModel, HeldNativeLoadLibrary, URL, String) {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let fixtures = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures")
    let provider = HeldNativeLoadLibrary(url: fixtures.appendingPathComponent("clock-a-120.wav"))
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let model = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    await model.openNativeMusicLibrary()
    await model.flushNativeMusicAnalysis()
    model.nativeMusic.wanted = false
    await model.importFiles([fixtures.appendingPathComponent("clock-b-120.wav")])
    let managed = try #require(model.library.tracks.first { $0.nativeLibraryOnly != true }?.id)
    provider.held = true
    return (model, provider, root, managed)
}

@Test @MainActor func managedSelectionSupersedesHeldNativeLoad() async throws {
    let (model, provider, root, managed) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: .a)
    var started = provider.started.stream.makeAsyncIterator()
    _ = await started.next()
    model.load(trackID: managed, deck: .a)
    provider.endHold()
    await model.flushWrites()
    #expect(model.loaded[.a] == managed)
    #expect(model.playback.core.snapshot()?.a.phase == .ready)
    await model.finishForShutdown()
}

@Test @MainActor func nativeLoadReturnsToDeckAfterPreparationFinishes() async throws {
    let (model, provider, root, _) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.browserVisible = true
    model.selectedTrackID = "selected"
    model.loadNativeMusic(provider.item, deck: .a)
    #expect(model.browserVisible)
    #expect(model.selectedTrackID == "selected")
    #expect(model.preparingTrack.contains(.a))
    var started = provider.started.stream.makeAsyncIterator()
    _ = await started.next()
    #expect(model.preparingTrack.contains(.a))
    provider.endHold()
    await model.flushWrites()
    #expect(!model.preparingTrack.contains(.a))
    #expect(!model.browserVisible)
    #expect(model.selectedTrackID == nil)
    #expect(model.playback.core.snapshot()?.a.phase == .ready)
    await model.finishForShutdown()
}

@Test @MainActor func failedNativePreparationClearsTheDeckBusyState() async throws {
    let (model, provider, root, _) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    provider.held = false
    provider.fails = true
    model.browserVisible = true
    model.selectedTrackID = "selected"
    model.loadNativeMusic(provider.item, deck: .a)
    #expect(model.preparingTrack.contains(.a))
    await model.flushWrites()
    #expect(model.preparingTrack.isEmpty)
    #expect(model.loaded[.a] == nil)
    #expect(model.browserVisible)
    #expect(model.selectedTrackID == "selected")
    #expect(!model.status.isEmpty)
    await model.finishForShutdown()
}

@Test @MainActor func cancelledNativePreparationCannotClearItsReplacementBusyState() async throws {
    let (model, provider, root, _) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: .a)
    var started = provider.started.stream.makeAsyncIterator()
    _ = await started.next()
    let firstRelease = provider.release
    let firstTask = try #require(model.nativeMusic.loads.values.first)
    model.loadNativeMusic(provider.item, deck: .a)
    _ = await started.next()
    firstRelease?.resume()
    await firstTask.value
    #expect(model.preparingTrack.contains(.a))
    provider.endHold()
    await model.flushWrites()
    #expect(model.preparingTrack.isEmpty)
    #expect(model.playback.core.snapshot()?.a.phase == .ready)
    await model.finishForShutdown()
}

@Test @MainActor func earlierPlaybackLoadCannotClearPendingNativePreparationFeedback() async throws {
    let (model, provider, root, managed) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let decoded = AsyncStream<Void>.makeStream()
    var releaseDecoded: CheckedContinuation<Void, Never>?
    model.playback.loadCheckpoint = { checkpoint in
        if case .decoded = checkpoint {
            decoded.continuation.yield(())
            await withCheckedContinuation { releaseDecoded = $0 }
        }
    }
    model.load(trackID: managed, deck: .a)
    let earlierLoad = model.playbackLoads
    for await _ in decoded.stream { break }
    model.loadNativeMusic(provider.item, deck: .a)
    var started = provider.started.stream.makeAsyncIterator()
    _ = await started.next()
    releaseDecoded?.resume()
    releaseDecoded = nil
    await earlierLoad?.value
    #expect(!model.preparingPlayback.contains(.a))
    #expect(model.preparingTrack.contains(.a))
    model.playback.loadCheckpoint = nil
    provider.endHold()
    await model.flushWrites()
    #expect(model.preparingTrack.isEmpty)
    #expect(model.playback.core.snapshot()?.a.phase == .ready)
    await model.finishForShutdown()
}

@Test @MainActor func stopPreventsHeldNativePreparationFromLoadingLater() async throws {
    let (model, provider, root, _) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: .a)
    var started = provider.started.stream.makeAsyncIterator()
    _ = await started.next()
    model.stopAudio()
    #expect(!model.preparingTrack.contains(.a))
    provider.endHold()
    await model.flushWrites()
    #expect(model.loaded[.a] == nil)
    #expect(model.playback.core.snapshot()?.a.phase == .empty)
    #expect(model.nativeMusic.loads.isEmpty)
    await model.finishForShutdown()
}

@MainActor private final class BlockedAnalysisLibrary: LocalMusicLibraryProviding {
    let items: [MusicLibraryItem]
    let started = AsyncStream<Void>.makeStream()
    var releases: [CheckedContinuation<Void, Never>] = []
    var backgroundPreparations = 0
    var releasedByWatchdog = false
    private var isOpen = false
    init(url: URL) {
        items = ["background", "performer"].map {
            .init(
                source: .init(platform: .iosMusic, persistentID: $0), title: $0, artist: "Alias artist", assetURL: url,
                availability: .available)
        }
    }
    func catalog() async throws -> MusicLibraryCatalog { .init(items: items, playlists: []) }
    func prepare(_ item: MusicLibraryItem, in directory: URL) async throws -> PreparedMusicLibraryAudio {
        if item.id == items[0].id {
            backgroundPreparations += 1
            if !isOpen {
                started.continuation.yield(())
                await withCheckedContinuation { releases.append($0) }
            }
        }
        return .init(url: try #require(item.assetURL), metadata: .init(item: item))
    }
    func open(watchdog: Bool = false) {
        releasedByWatchdog = releasedByWatchdog || watchdog
        isOpen = true
        started.continuation.finish()
        let waiting = releases
        releases.removeAll()
        for gate in waiting { gate.resume() }
    }
}

@Test @MainActor func performerLoadDoesNotJoinAnUncooperativeBackgroundPreparation() async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let fixtures = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures")
    let provider = BlockedAnalysisLibrary(url: fixtures.appendingPathComponent("clock-a-120.wav"))
    let roots = (0..<2).map { _ in FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    defer { for root in roots { try? FileManager.default.removeItem(at: root) } }
    let model = try ReplicaModel(
        root: roots[0], playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let control = try ReplicaModel(root: roots[1], playback: PlaybackController(offline: true))
    for player in [model, control] {
        await player.importFiles([fixtures.appendingPathComponent("clock-b-128.wav")])
        player.load(trackID: try #require(player.library.tracks.first?.id), deck: .a)
        await player.flushWrites()
        try #require(player.playback.core.snapshot()?.a.phase == .ready)
    }
    let startupWatchdog = Task { @MainActor in
        do {
            try await Task.sleep(for: .seconds(10))
            provider.open(watchdog: true)
        } catch {}
    }
    defer {
        startupWatchdog.cancel()
        model.nativeMusic.wanted = false
        provider.open()
    }
    await model.openNativeMusicLibrary()
    var started = provider.started.stream.makeAsyncIterator()
    try #require(await started.next() != nil && !provider.releasedByWatchdog)
    startupWatchdog.cancel()
    let owner = try #require(model.libraryAnalysisOwner)
    let analysis = try #require(model.nativeMusic.analyses[owner])

    for player in [model, control] {
        player.pressPlay(deck: .a)
        await player.flushTransportRequests()
        try #require(player.playback.core.snapshot()?.a.phase == .playing)
    }
    try #require(analysis.isCancelled && model.libraryAnalysisOwner == nil)
    try #require(provider.releases.count == 1)
    let watchdog = Task { @MainActor in
        do {
            try await Task.sleep(for: .seconds(3))
            provider.open(watchdog: true)
        } catch {}
    }
    defer { watchdog.cancel() }
    model.loadNativeMusic(provider.items[1], deck: .b)
    await model.flushWrites()
    #expect(!provider.releasedByWatchdog)
    #expect(provider.releases.count == 1)
    for _ in 0..<20 { await Task.yield() }
    #expect(provider.backgroundPreparations == 1)
    let track = try #require(model.preparedTrack(for: provider.items[1]))
    #expect(model.loaded[.b] == track.id)
    #expect(model.playback.core.snapshot()?.b.phase == .ready)
    let actual = model.playback.core.renderOffline(frames: 4096)
    let expected = control.playback.core.renderOffline(frames: 4096)
    #expect(expected.left.contains { $0 != 0 })
    #expect(actual.left == expected.left)
    #expect(actual.right == expected.right)
    model.nativeMusic.wanted = false
    provider.open()
    watchdog.cancel()
    await model.finishForShutdown()
    await control.finishForShutdown()
}

@Test @MainActor func nativeTemporarySourceLivesThroughLoadAndIsRemovedAfterwards() async throws {
    let (model, provider, root, _) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    provider.held = false
    provider.temporary = true
    model.loadNativeMusic(provider.item, deck: .b)
    await model.flushWrites()
    #expect(model.playback.core.snapshot()?.b.phase == .ready)
    #expect(model.performanceHealth.report.nativeLoads.count == 1)
    let loadSource = try #require(provider.preparedURLs.first)
    #expect(!FileManager.default.fileExists(atPath: loadSource.path))
    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    #expect(model.playback.core.renderOffline(frames: 1024).left.contains { $0 != 0 })
    await model.finishForShutdown()
    #expect(provider.preparedURLs.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
    #expect(
        try FileManager.default.contentsOfDirectory(atPath: root.path).allSatisfy { !$0.hasPrefix(".native-source-") })
}

@Test(arguments: [false, true]) @MainActor
func interruptedExportCleanupKeepsANewFallbackLoadPlayable(streamed: Bool) async throws {
    var project = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { project.deleteLastPathComponent() }
    let file = project.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let provider = HeldNativeLoadLibrary(url: file)
    provider.temporary = true
    provider.holdExport = true
    defer { provider.endHold() }
    let model = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true, streamingPlayback: streamed), musicLibraryProvider: provider)
    let interrupted = [".native-source-legacy", ".music-import-legacy", ".native-source-\(UUID())-\(UUID())"].map {
        root.appendingPathComponent($0, isDirectory: true)
    }
    for directory in interrupted {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    let entered = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    let filesHeld = Task {
        await model.nativeMusic.files.run {
            entered.continuation.yield(())
            release.wait()
        }
    }
    defer { release.signal() }
    for await _ in entered.stream { break }
    let cleanup = Task { await model.removeStaleNativeSources() }
    while !model.staleSourcesCleaned { await Task.yield() }

    let liveImport = MusicTemporaryDirectory.musicImport.url(in: root)
    try FileManager.default.createDirectory(at: liveImport, withIntermediateDirectories: true)
    let watchdog = Task {
        do { try await Task.sleep(for: .seconds(5)) } catch { return }
        provider.exports.continuation.finish()
    }
    defer { watchdog.cancel() }
    model.loadNativeMusic(provider.item, deck: .a)
    var exports = provider.exports.stream.makeAsyncIterator()
    let export = try #require(await exports.next())
    watchdog.cancel()
    release.signal()
    await filesHeld.value
    await cleanup.value
    #expect(FileManager.default.fileExists(atPath: export.path))
    provider.endHold()
    await model.flushNativeMusicLoads()

    #expect(interrupted.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
    #expect(FileManager.default.fileExists(atPath: liveImport.path))
    #expect(model.playback.core.snapshot()?.a.phase == .ready)
    #expect(!FileManager.default.fileExists(atPath: export.deletingLastPathComponent().path))
    let report = try #require(model.performanceHealth.report.nativeLoads.last { $0.deck == .a })
    #expect(report.stages.contains { $0.name == "transportSourceVerificationReused" && !$0.mainThread } == streamed)
    #expect(report.stages.contains { $0.name == "transportSourceVerified" && !$0.mainThread } == !streamed)
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    #expect(model.playback.core.renderOffline(frames: 1024).left.contains { $0 != 0 })
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func fallbackNativeLoadCompletesWhileBackgroundMusicWorkIsBusy(holdingFileWorker: Bool) async throws {
    let (model, provider, root, managed) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let native = try #require(model.preparedTrack(for: provider.item))
    provider.held = false
    provider.temporary = true
    model.load(trackID: managed, deck: .a)
    await model.flushWrites()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 512)
    let peer = try #require(model.playback.core.snapshot()?.a)
    #expect(peer.phase == .playing)

    let entered = AsyncStream<Void>.makeStream()
    let gate = DispatchSemaphore(value: 0)
    let worker = holdingFileWorker ? model.nativeMusic.files : model.nativeMusic.analysisProjection
    let held = Task {
        await worker.run {
            entered.continuation.yield(())
            gate.wait()
        }
    }
    for await _ in entered.stream { break }
    var releasedByWatchdog = false
    let watchdog = Task {
        do {
            try await Task.sleep(for: .seconds(5))
            releasedByWatchdog = true
            gate.signal()
        } catch {}
    }
    defer {
        watchdog.cancel()
        gate.signal()
    }

    model.loadNativeMusic(provider.item, deck: .b)
    await model.flushNativeMusicLoads()
    #expect(!releasedByWatchdog)
    #expect(provider.preparedURLs.count == 1)
    let export = try #require(provider.preparedURLs.first)
    #expect(!FileManager.default.fileExists(atPath: export.deletingLastPathComponent().path))
    #expect(model.loaded[.b] == native.id)
    #expect(model.playback.core.snapshot()?.b.phase == .ready)
    #expect(model.playback.core.snapshot()?.a.generation == peer.generation)
    #expect(model.playback.core.snapshot()?.a.phase == .playing)

    let report = try #require(model.performanceHealth.report.nativeLoads.last { $0.deck == .b })
    let names = [
        "transportAssetWorkerStarted", "transportSourceVerificationStarted", "transportSourceVerified",
        "transportAssetWorkerFinished", "transportAssetReady",
    ]
    let stages = report.stages.filter { names.contains($0.name) }
    #expect(stages.map(\.name) == names)
    #expect(stages.dropLast().allSatisfy { !$0.mainThread && $0.thread == stages.first?.thread })
    #expect(stages.last?.mainThread == true)

    watchdog.cancel()
    gate.signal()
    await held.value
    await model.finishForShutdown()
}

@Test(arguments: [true, false]) @MainActor func nativeSourceLookupIsOwnedBeforeItsBackgroundResultReturns(stop: Bool)
    async throws
{
    let (model, provider, root, managed) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let native = try #require(model.preparedTrack(for: provider.item))
    let entered = AsyncStream<Void>.makeStream()
    let gate = DispatchSemaphore(value: 0)
    let held = Task {
        await model.nativeMusic.loadLookup.run {
            entered.continuation.yield(())
            gate.wait()
        }
    }
    for await _ in entered.stream { break }
    model.load(trackID: native.id, deck: .a)
    #expect(model.nativeMusic.loads.count == 1)
    if stop { model.stopAudio() } else { model.load(trackID: managed, deck: .a) }
    gate.signal()
    await held.value
    await model.flushWrites()
    #expect(model.loaded[.a] == (stop ? nil : managed))
    #expect(model.nativeMusic.loads.isEmpty)
    await model.finishForShutdown()
}

@Test @MainActor func managedNativeAliasUsesSelectedRecordingTitleWithoutPreparingTheSource() async throws {
    let (model, provider, root, managed) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first { $0.id == managed })
    let alias = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "selected-alias"), title: "Chosen playlist title",
        artist: "Chosen playlist artist", assetURL: nil, availability: .notDownloaded)
    let entry = LibraryBrowserEntry(nativeItem: alias, track: track)
    #expect(entry.canLoad)
    await model.toggleRecording()
    model.loadLibraryEntry(entry, deck: .a)
    await model.flushWrites()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 4096)
    await model.toggleRecording()
    let recording = try #require(model.recordings.first)
    let text = try String(contentsOf: recording.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
    #expect(text.contains("Chosen playlist artist"))
    #expect(text.contains("Chosen playlist title"))
    #expect(provider.release == nil)
    #expect(provider.preparedURLs.isEmpty)
    await model.finishForShutdown()
}

@Test @MainActor func repeatedRecordingsRetainTheAcceptedNativeAliasWithoutReloading() async throws {
    let (model, provider, root, managed) = try await nativeOwnershipFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first { $0.id == managed })
    let alias = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "repeat-recording-alias"),
        title: "Selected title for both recordings", artist: "Selected recording artist", assetURL: nil,
        availability: .notDownloaded)
    model.loadLibraryEntry(.init(nativeItem: alias, track: track), deck: .a)
    await model.flushWrites()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    for _ in 0..<2 {
        let previous = Set(model.recordings)
        await model.toggleRecording()
        _ = model.playback.core.renderOffline(frames: 48000)
        await model.toggleRecording()
        let recording = try #require(model.recordings.first { !previous.contains($0) })
        let text = try String(
            contentsOf: recording.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
        #expect(text.contains("Selected title for both recordings"))
        #expect(text.contains("Selected recording artist"))
        #expect(!text.contains(track.title))
    }
    #expect(provider.release == nil)
    await model.finishForShutdown()
}
