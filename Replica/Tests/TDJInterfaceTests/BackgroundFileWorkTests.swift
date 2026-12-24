import CoreGraphics
import Darwin
import Foundation
import ImageIO
import Testing

@testable import TDJCore
@testable import TDJInterface

private final class WorkObservations: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [(Int, UInt32, Bool, Int32, Int32, kern_return_t)] = []
    func record(_ value: Int) {
        // qos_class_self reports requested QoS and misses temporary overrides. Also
        // sample public Mach scheduler state; background scheduling priority is at most 4.
        var info = thread_extended_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<thread_extended_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                thread_info(pthread_mach_thread_np(pthread_self()), thread_flavor_t(THREAD_EXTENDED_INFO), $0, &count)
            }
        }
        let entry = (value, qos_class_self().rawValue, Thread.isMainThread, info.pth_priority, info.pth_curpri, status)
        lock.withLock { entries.append(entry) }
    }
    var values: [Int] { lock.withLock { entries.map(\.0) } }
    var allBackground: Bool {
        lock.withLock {
            !entries.isEmpty
                && entries.allSatisfy {
                    $0.1 == QOS_CLASS_BACKGROUND.rawValue && !$0.2 && $0.3 <= 4 && $0.4 <= 4 && $0.5 == KERN_SUCCESS
                }
        }
    }
}

private final class WorkGate: @unchecked Sendable {
    private let entered = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    private let permit = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var expired = false
    func pause() {
        entered.continuation.yield(())
        let result = permit.wait(timeout: .now() + 60)
        lock.withLock { expired = result == .timedOut }
    }
    func waitUntilPaused() async { for await _ in entered.stream { return } }
    func release() { permit.signal() }
    var timedOut: Bool { lock.withLock { expired } }
}

@Test(arguments: [false, true]) @MainActor
func sharedCatalogueStopsReadingAtTheNextTrack(cancelTask: Bool) async throws {
    let observations = WorkObservations()
    let gate = WorkGate()
    let playback = PerformanceWorkGate()
    let worker = BackgroundFileWork(label: "org.generikdj.tests.pool-read")
    let items = (1...SharedAnalysisCatalogue.batchSize).map { number in
        MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: String(number)),
            title: "Song", artist: "", assetURL: URL(fileURLWithPath: "/fixture.caf"), availability: .available)
    }
    let catalog = MusicLibraryCatalog(items: items,
        playlists: [.init(id: "set", name: "Set", itemIDs: items.map(\.id))])
    let tracks = try items.enumerated().map { index, item in
        let analysis = AudioAnalysis(
            implementation: "fixture", configurationID: "fixture", contentSHA256: String(format: "%064x", index + 1),
            sampleRate: 44100, frameCount: 441000, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
            bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        var track = try Track(title: "Song", mediaFilename: "\(index).caf", analysis: analysis)
        track.musicLibrarySources = [item.source]
        return track
    }
    let task = Task {
        try await worker.readSharedAnalysis(whileIdle: playback) { check in
            try SharedAnalysisCatalogue.page(
                tracks: tracks, catalog: catalog, excluding: [], start: 0, checkWorkAllowed: check
            ) { track in
                observations.record(1)
                if track.id == tracks[0].id { gate.pause() }
                return .current
            }
        }
    }
    await gate.waitUntilPaused()
    if cancelTask { task.cancel() } else { playback.setProtected(true) }
    gate.release()
    do {
        _ = try await task.value
        Issue.record("The interrupted lookup returned a page.")
    } catch is CancellationError {}
    #expect(!gate.timedOut)
    #expect(observations.allBackground)
    #expect(observations.values.count == 1)
    playback.setProtected(false)
    let retry = try await worker.readSharedAnalysis(whileIdle: playback) { check in
        try SharedAnalysisCatalogue.page(
            tracks: tracks, catalog: catalog, excluding: [], start: 0, checkWorkAllowed: check
        ) { _ in .current }
    }
    #expect(retry.names.count == tracks.count)
    #expect(retry.nextIndex == 0)
}

@Test @MainActor func loadedDeckReadsSavedCuesWhileLibraryFilesAreBusy() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let end = Double(track.analysis.frameCount)
    let arrangement = TrackArrangement(sections: [
        .init(start: 0, end: end / 2, role: .instrumental, name: "Intro"),
        .init(start: end / 2, end: end, role: .instrumental, name: "Break"),
    ], landmarks: [], musicalEnd: end, rhythmicEnd: nil)
    let cache = ArrangementCache(
        version: MusicalStructureAnalyzer.version, content: track.analysis.contentSHA256,
        configuration: track.analysis.configurationID, context: .init(track: track), arrangement: arrangement,
        automaticCues: SectionCueAllocator.allocate(sections: arrangement.sections, existing: [:], alreadyPrepared: false))
    try cache.write(to: model.arrangementURL(track.id))
    model.loaded[.a] = track.id
    let manual = PerformanceCue(frame: 1234)
    model.performance.cues[track.id] = [3: manual]

    let gate = WorkGate()
    let other = Task { await model.nativeMusic.files.run { gate.pause() } }
    await gate.waitUntilPaused()
    let read = Task { await model.prepareArrangement(deck: .a) }
    let deadline = ContinuousClock.now + .seconds(2)
    let source = try #require(track.arrangementSource)
    while model.arrangementVersions[source] == nil && ContinuousClock.now < deadline && !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(5))
    }
    let sections = model.arrangements[track]
    let cues = model.performance.cues[track.id] ?? [:]
    gate.release()
    await other.value
    await read.value
    #expect(!gate.timedOut)
    #expect(sections == arrangement)
    #expect(cues[3] == manual)
    #expect(cues.values.contains { $0.sectionName == "Break" })
    await model.finishForShutdown()
}

private enum ArrangementReadRestart: CaseIterable, Sendable {
    case waveform, replacement, grid, gridAndWaveform

    var editsGrid: Bool { self == .grid || self == .gridAndWaveform }
}

@Test(arguments: ArrangementReadRestart.allCases) @MainActor
private func savedArrangementReadSurvivesWaveformTaskRestart(restart: ArrangementReadRestart) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.loaded[.a] = track.id
    let manual = PerformanceCue(frame: 1234)
    model.performance.cues[track.id] = [3: manual]
    let end = Double(track.analysis.frameCount)
    let gate = WorkGate()
    let observations = WorkObservations()
    var reads = 0
    let read: @MainActor (Track, Bool) async -> DeckArrangementRead.Value? = { candidate, _ in
        reads += 1
        let request = reads
        let name = restart != .waveform && request == 1 ? "Old break" : "Break"
        let boundary = end * 0.75
        let arrangement = TrackArrangement(sections: [
            .init(start: 0, end: boundary, role: .instrumental, name: "Intro"),
            .init(start: boundary, end: end, role: .instrumental, name: name),
        ], landmarks: [], musicalEnd: end, rhythmicEnd: nil)
        return await model.nativeMusic.arrangementFiles.run {
            observations.record(request)
            if request == 1 { gate.pause() }
            let cache = ArrangementCache(
                version: MusicalStructureAnalyzer.version, content: candidate.analysis.contentSHA256,
                configuration: candidate.analysis.configurationID, context: .init(track: candidate),
                arrangement: arrangement)
            return .init(cache: cache, fromSavedReply: restart.editsGrid)
        }
    }
    let allowSavedReply = restart.editsGrid
    let first = Task { await model.prepareArrangement(deck: .a, readCache: read, useSavedSharedReply: { allowSavedReply }) }
    await gate.waitUntilPaused()
    defer { gate.release() }

    switch restart {
    case .replacement:
        model.load(trackID: track.id, deck: .a)
        await model.playbackLoads?.value
        #expect(model.loadIdentity(.a) != nil)
    case .waveform:
        model.nativeWaveformCacheReady[.a] = UUID()
        first.cancel()
    case .grid, .gridAndWaveform:
        let grid = try #require(track.grid)
        let edited = try BeatGrid(bpm: grid.bpm, anchorFrame: grid.anchorFrame + 2_205, sampleRate: grid.sampleRate)
        model.saveGrid(edited, deck: .a)
        await model.flushWrites()
        #expect(model.library.track(id: track.id)?.grid == edited)
        if restart == .gridAndWaveform {
            model.nativeWaveformCacheReady[.a] = UUID()
            first.cancel()
        }
    }
    var second: Task<Void, Never>?
    if restart != .grid {
        let started = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        second = Task {
            started.continuation.finish()
            await model.prepareArrangement(deck: .a, readCache: read, useSavedSharedReply: { allowSavedReply })
        }
        for await _ in started.stream {}
    }
    gate.release()
    await first.value
    await second?.value

    #expect(!gate.timedOut && observations.allBackground)
    #expect(observations.values == (restart == .waveform ? [1] : [1, 2]))
    #expect(model.arrangements[track]?.sections.map(\.name) == ["Intro", "Break"])
    let cues = model.performance.cues[track.id] ?? [:]
    #expect(cues[3] == manual)
    #expect(cues.values.contains { $0.sectionName == "Break" })
    await model.finishForShutdown()
}

@Test @MainActor func enforcedFileWorkStaysBackgroundUnderHighPriorityMainActorAwait() async {
    let observations = WorkObservations()
    let gate = WorkGate()
    let worker = BackgroundFileWork(label: "org.generikdj.tests.background-await")
    let producer = Task.detached(priority: .background) {
        await worker.run {
            observations.record(0)
            gate.pause()
            for index in 1...256 { observations.record(index) }
            return 73
        }
    }
    await gate.waitUntilPaused()
    let waiter = Task(priority: .high) { @MainActor in
        #expect(Task.currentPriority == .high)
        return await producer.value
    }
    // The high-priority waiter is live before the synchronous block resumes sampling.
    await Task.yield()
    gate.release()
    #expect(await waiter.value == 73)
    #expect(observations.allBackground)
    #expect(observations.values.count == 257)
    #expect(!gate.timedOut)
}

@Test @MainActor func writerCoalescesWhileBusyAndFlushWaitsForAtomicWriteAtBackgroundQoS() async throws {
    let observations = WorkObservations()
    let gate = WorkGate()
    var drains = 0
    let writer = CoalescingFileWriter<Int> { _ in drains += 1 }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let write: @Sendable (Int) throws -> Void = { value in
        observations.record(value)
        if value == 1 {
            gate.pause()
            observations.record(-1)
        }
        try Data(String(value).utf8).write(to: url, options: .atomic)
    }
    var errors: [String] = []
    let submit = Task(priority: .high) { @MainActor in
        writer.enqueue(1, write: write, reportError: { errors.append($0) })
    }
    await submit.value
    await gate.waitUntilPaused()
    writer.enqueue(2, write: write, reportError: { errors.append($0) })
    writer.enqueue(3, write: write, reportError: { errors.append($0) })
    var flushed = false
    let flush = Task(priority: .high) { @MainActor in
        await writer.flush()
        flushed = true
    }
    await Task.yield()
    #expect(!flushed)
    #expect(drains == 0)
    #expect(!FileManager.default.fileExists(atPath: url.path))
    gate.release()
    await flush.value
    #expect(flushed && errors.isEmpty)
    #expect(drains == 1)
    #expect(observations.values == [1, -1, 3])
    #expect(observations.allBackground && !gate.timedOut)
    #expect(try String(contentsOf: url, encoding: .utf8) == "3")
    // A finished writer starts another drain and flush still observes it.
    writer.enqueue(4, write: write, reportError: { errors.append($0) })
    await writer.flush()
    await writer.flush()
    #expect(drains == 2)
    #expect(try String(contentsOf: url, encoding: .utf8) == "4")
    #expect(observations.values == [1, -1, 3, 4])
}

@Test @MainActor func writerReportsFailureOnMainActorAndContinuesThroughCancelledFlushWaiter() async {
    enum Failure: LocalizedError {
        case expected
        var errorDescription: String? { "expected-write-failure" }
    }
    var drains = 0
    let writer = CoalescingFileWriter<Int> { _ in
        MainActor.preconditionIsolated()
        drains += 1
    }
    let gate = WorkGate()
    let observations = WorkObservations()
    var errors: [String] = []
    let report: (String) -> Void = { message in
        MainActor.preconditionIsolated()
        errors.append(message)
    }
    let write: @Sendable (Int) throws -> Void = { value in
        observations.record(value)
        if value == 1 {
            gate.pause()
            throw Failure.expected
        }
    }
    writer.enqueue(1, write: write, reportError: { _ in Issue.record("Replaced error callback must not run") })
    await gate.waitUntilPaused()
    writer.enqueue(2, write: write, reportError: report)
    let flush = Task(priority: .high) { @MainActor in await writer.flush() }
    flush.cancel()
    #expect(drains == 0)
    gate.release()
    await flush.value
    await writer.flush()
    #expect(drains == 1)
    #expect(errors == ["expected-write-failure"])
    #expect(observations.values == [1, 2])
    #expect(observations.allBackground && !gate.timedOut)
}

private func artworkFixture() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
    let context = try #require(
        CGContext(
            data: nil, width: 512, height: 256, bitsPerComponent: 8, bytesPerRow: 2048,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let image = try #require(context.makeImage())
    let output = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(output, image, nil)
    #expect(CGImageDestinationFinalize(output))
    return url
}

@Test @MainActor func artworkDecodeRemainsBackgroundAndSharedCacheSurvivesCancelledWaiter() async throws {
    let observations = WorkObservations()
    let gate = WorkGate()
    let url = try artworkFixture()
    defer { try? FileManager.default.removeItem(at: url) }
    let cache = ArtworkThumbnails { url in
        observations.record(1)
        gate.pause()
        let result = ArtworkThumbnails.decodeThumbnail(url)
        observations.record(2)
        return result
    }
    let owner = Task(priority: .high) { @MainActor in await cache.load(url) }
    await gate.waitUntilPaused()
    let other = Task(priority: .high) { @MainActor in await cache.load(url) }
    owner.cancel()
    await Task.yield()
    gate.release()
    let a = await owner.value
    let b = await other.value
    let image = try #require(b?.image)
    #expect(image === a?.image)
    #expect(image.width == 192 && image.height == 96)
    // Successful decode belongs to the cache, even if its original UI waiter was cancelled.
    try FileManager.default.removeItem(at: url)
    #expect(await cache.load(url)?.image === image)
    #expect(observations.values == [1, 2])
    #expect(observations.allBackground && !gate.timedOut)
}

@Test func artworkFailureIsRetriedAndOldestEntryIsEvictedAtThirtyTwo() async throws {
    let observations = WorkObservations()
    let fixture = try artworkFixture()
    defer { try? FileManager.default.removeItem(at: fixture) }
    let cache = ArtworkThumbnails { url in
        observations.record(url.lastPathComponent == "missing" ? -1 : 1)
        guard url.lastPathComponent != "missing", let result = ArtworkThumbnails.decodeThumbnail(fixture) else {
            return nil
        }
        return ArtworkThumbnail(url: url, image: result.image)
    }
    let missing = URL(fileURLWithPath: "/synthetic/missing")
    #expect(await cache.load(missing) == nil)
    #expect(await cache.load(missing) == nil)
    let urls = (0..<33).map { URL(fileURLWithPath: "/synthetic/artwork-\($0)") }
    let first = try #require(await cache.load(urls[0]))
    for url in urls.dropFirst() { #expect(await cache.load(url) != nil) }
    let before = observations.values.count
    #expect(await cache.load(urls[1]) != nil)
    #expect(observations.values.count == before)
    let reloaded = try #require(await cache.load(urls[0]))
    #expect(first.image !== reloaded.image)
    #expect(observations.values.count == before + 1)
    #expect(observations.values.prefix(2) == [-1, -1])
    #expect(observations.allBackground)
}

@Test @MainActor func artworkSkipsAbandonedQueuedCoversAndRetriesARevisitedRow() async throws {
    let observations = WorkObservations()
    let gate = WorkGate()
    let fixture: URL
    if let path = ProcessInfo.processInfo.environment["TDJ_ARTWORK_CANCEL_SOURCE"] {
        let cover = try #require(await ArtworkThumbnails.embeddedArtwork(URL(fileURLWithPath: path)))
        fixture = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try cover.write(to: fixture)
        print("Queued artwork replay embedded bytes=\(cover.count)")
    } else {
        fixture = try artworkFixture()
    }
    defer { try? FileManager.default.removeItem(at: fixture) }
    let abandoned = URL(fileURLWithPath: "/artwork/abandoned.png")
    let revisited = URL(fileURLWithPath: "/artwork/revisited.png")
    let cache = ArtworkThumbnails { url in
        if url == fixture {
            observations.record(1)
            gate.pause()
        } else {
            observations.record(url == abandoned ? 2 : 3)
        }
        return ArtworkThumbnails.decodeThumbnail(fixture)
    }
    let active = Task { await cache.load(fixture) }
    defer { gate.release() }
    await gate.waitUntilPaused()
    let left = Task { await cache.load(abandoned) }
    let previous = Task { await cache.load(revisited) }
    for _ in 0..<100 where await cache.pendingCount < 3 {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(await cache.pendingCount == 3)
    left.cancel()
    previous.cancel()
    let again = Task { await cache.load(revisited) }
    gate.release()
    #expect(await active.value != nil)
    #expect(await left.value == nil)
    #expect(await previous.value == nil)
    let image = try #require(await again.value?.image)
    #expect(await cache.load(revisited)?.image === image)
    #expect(observations.values == [1, 3])
    #expect(observations.allBackground && !gate.timedOut)
}

@Test @MainActor func artworkIdleWarmupYieldsQueuedWorkAndReusesPreparedCover() async throws {
    let observations = WorkObservations()
    let blocker = WorkGate()
    let idle = PerformanceWorkGate()
    let fixture = try artworkFixture()
    defer { try? FileManager.default.removeItem(at: fixture) }
    let later = URL(fileURLWithPath: "/synthetic/idle-warmup.png")
    let source = ArtworkSource(file: later)
    let cache = ArtworkThumbnails { url in
        observations.record(url == fixture ? 1 : 2)
        if url == fixture { blocker.pause() }
        return ArtworkThumbnails.decodeThumbnail(fixture)
    }
    let foreground = Task { await cache.load(fixture) }
    defer { blocker.release() }
    await blocker.waitUntilPaused()
    let queued = Task { await cache.warm(source) { !idle.isProtected } }
    for _ in 0..<100 where await cache.pendingCount < 2 {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(await cache.pendingCount == 2)
    idle.setProtected(true)
    blocker.release()
    #expect(await foreground.value != nil)
    #expect(await queued.value == nil)
    #expect(observations.values == [1])
    idle.setProtected(false)
    let warmed = try #require(await cache.warm(source) { !idle.isProtected })
    idle.setProtected(true)
    #expect(await cache.load(source)?.image === warmed.image)
    #expect(observations.values == [1, 2])
    #expect(observations.allBackground && !blocker.timedOut)
}

@Test @MainActor func browserDismissalSkipsQueuedCoversUntilReopening() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), automaticTraktorSources: [])
    let observations = WorkObservations()
    let blocker = WorkGate()
    let fixture: URL
    if let path = ProcessInfo.processInfo.environment["TDJ_ARTWORK_CANCEL_SOURCE"] {
        let cover = try #require(await ArtworkThumbnails.embeddedArtwork(URL(fileURLWithPath: path)))
        fixture = root.appendingPathComponent("replay-cover")
        try cover.write(to: fixture)
        print("Browser artwork replay embedded bytes=\(cover.count)")
    } else {
        fixture = try artworkFixture()
    }
    defer { try? FileManager.default.removeItem(at: fixture) }
    let hidden = ArtworkSource(file: URL(fileURLWithPath: "/artwork/hidden.png"))
    let shared = ArtworkSource(file: URL(fileURLWithPath: "/artwork/shared.png"))
    let cache = ArtworkThumbnails { url in
        if url == fixture {
            observations.record(1)
            blocker.pause()
        } else {
            observations.record(url == hidden.file ? 2 : 3)
        }
        return ArtworkThumbnails.decodeThumbnail(fixture)
    }
    let active = Task { await cache.load(fixture) }
    defer { blocker.release() }
    await blocker.waitUntilPaused()
    model.browserVisible = true
    var hiddenImage: CGImage?
    let hiddenRow = Task { @MainActor in
        hiddenImage = await model.browserArtworkVisibility.load(hidden, using: cache)?.image
    }
    let sharedRow = Task { await model.browserArtworkVisibility.load(shared, using: cache) }
    defer {
        hiddenRow.cancel()
        sharedRow.cancel()
    }
    for _ in 0..<100 where await cache.pendingCount < 3 {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(await cache.pendingCount == 3)
    let deck = Task { await cache.load(shared) }
    model.browserVisible = false
    blocker.release()
    let deckImage = try #require(await deck.value?.image)
    #expect(await active.value != nil)
    #expect(await cache.cached(hidden) == nil)
    #expect(hiddenImage == nil)
    #expect(observations.values == [1, 3])

    model.browserVisible = true
    let deadline = ContinuousClock.now + .seconds(2)
    while hiddenImage == nil && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(hiddenImage != nil)
    #expect(await sharedRow.value?.image === deckImage)
    #expect(observations.values == [1, 3, 2])
    #expect(observations.allBackground && !blocker.timedOut)
    await model.finishForShutdown()
}
