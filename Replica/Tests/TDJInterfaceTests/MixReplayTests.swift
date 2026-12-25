#if os(macOS)
    import AppKit
    import CoreFoundation
    import Darwin
    import QuartzCore
    import os
    import SwiftUI
#endif
import CryptoKit
import CTDJTransport
import Foundation
import Observation
import Testing
import os

@testable import TDJCore
@testable import TDJInterface

private final class QueuedReplayLookups: Sendable {
    let file: URL
    let jobs = AsyncStream<@Sendable () -> Void>.makeStream()
    private let queue = DispatchQueue(label: "org.generikdj.replay-music-lookups")
    private let reads = OSAllocatedUnfairLock(initialState: [String]())

    init(file: URL) { self.file = file }

    var readIDs: [String] { reads.withLock { $0 } }

    func open(_ item: MusicLibraryItem) async throws -> PreparedMusicLibraryAudio {
        try await LocalMusicLibrary.readQueuedMedia(submit: { jobs.continuation.yield($0) }) {
            self.reads.withLock { $0.append(item.id) }
            if item.source.persistentID.hasPrefix("abandoned-") { Thread.sleep(forTimeInterval: 0.05) }
            return .init(url: self.file, metadata: .init(item: item))
        }
    }

    func release(_ pending: [@Sendable () -> Void]) {
        for job in pending { queue.async(execute: job) }
    }
}

private struct ReplaySource: Decodable {
    enum Role: String, Decodable { case peer, load }

    let file: String
    let fingerprint: String
    let frames: Int64
    let role: Role?
    var url: URL { URL(fileURLWithPath: file) }

    func compareOpening() async throws -> (sameLength: Bool, sameOpening: Bool) {
        let decoder = try await DecodedAudioSource.asset(url: url)
        let pcm = try decoder.readOpening()
        let digest = pcm.withUnsafeBytes { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }
        let matches = digest == fingerprint && decoder.frames == frames
        print("Local asset frames=\(decoder.frames) fingerprint=\(digest.prefix(12)) match=\(matches)")
        return (decoder.frames == frames, matches)
    }
}

@Test func missingMusicFileKeepsItsDownloadMessage() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let missing = root.appendingPathComponent("missing.caf")
    await #expect(throws: MusicLibraryError.missingAudio) {
        _ = try await NativePlaybackOpening.open(url: missing, sourceIdentity: "missing")
    }

    let invalid = root.appendingPathComponent("invalid.caf")
    try Data("Invalid audio".utf8).write(to: invalid)
    do {
        _ = try await NativePlaybackOpening.open(url: invalid, sourceIdentity: "invalid") {
            try? FileManager.default.removeItem(at: invalid)
        }
        Issue.record("The invalid audio file opened.")
    } catch {
        #expect(error as? MusicLibraryError != .missingAudio)
    }
    #expect(!FileManager.default.fileExists(atPath: invalid.path))
}

#if os(macOS)
    @Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_FULL_DECODE"] == "1"))
    func privateMixDecodesThroughTheLastFrame() async throws {
        let fixture = try #require(ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_FIXTURE"])
        let sources = try JSONDecoder().decode([ReplaySource].self, from: Data(contentsOf: URL(fileURLWithPath: fixture)))
        try #require(!sources.isEmpty)
        let blockFrames = 32_768
        var fileSamples = [Float](repeating: 0, count: blockFrames * 2)
        var assetSamples = fileSamples
        for source in sources {
            try #require(source.url.isFileURL)
            let opening = try await source.compareOpening()
            try #require(opening.sameLength && opening.sameOpening)
            let file = try DecodedAudioSource.file(url: source.url)
            let asset = try await DecodedAudioSource.asset(url: source.url)
            try #require(file.frames == source.frames && asset.frames == source.frames)
            try #require(file.rate == asset.rate && file.channels == asset.channels)
            for first in stride(from: 0, to: Int(source.frames), by: blockFrames) {
                try Task.checkCancellation()
                let count = min(blockFrames, Int(source.frames) - first)
                try fileSamples.withUnsafeMutableBufferPointer { buffer in
                    try file.read(first: Int64(first), count: count, into: buffer.baseAddress!)
                }
                try assetSamples.withUnsafeMutableBufferPointer { buffer in
                    try asset.read(first: Int64(first), count: count, into: buffer.baseAddress!)
                }
                let same = (0..<(count * 2)).allSatisfy { fileSamples[$0].bitPattern == assetSamples[$0].bitPattern }
                try #require(same, "The offline decoders disagree in the block starting at frame \(first).")
            }
            print("Full local decode frames=\(source.frames) rate=\(file.rate) channels=\(file.channels) matching=true")
        }
    }
#endif

@MainActor private final class ReplayProvider: LocalMusicLibraryProviding, ConcurrentMusicPlaybackSource {
    let started: DispatchSemaphore?
    let playbackRequests: OSAllocatedUnfairLock<Int>?
    let temporary: URL?
    let sourceWait: (duration: Duration, files: Set<URL>)?
    let queuedLookups: QueuedReplayLookups?
    var savedCatalogue = MusicLibraryCatalog(items: [], playlists: [])
    private(set) var preparationRequests = 0
    init(
        started: DispatchSemaphore? = nil, temporary: URL? = nil, playbackRequests: OSAllocatedUnfairLock<Int>? = nil,
        sourceWait: (duration: Duration, files: Set<URL>)? = nil, queuedLookups: QueuedReplayLookups? = nil
    ) {
        self.started = started
        self.temporary = temporary
        self.playbackRequests = playbackRequests
        self.sourceWait = sourceWait
        self.queuedLookups = queuedLookups
    }

    func catalog() async throws -> MusicLibraryCatalog { savedCatalogue }
    func prepare(_ item: MusicLibraryItem, in directory: URL) async throws -> PreparedMusicLibraryAudio {
        preparationRequests += 1
        throw MusicLibraryError.missingAudio
    }
    nonisolated func playbackSource(_ item: MusicLibraryItem) async throws -> PreparedMusicLibraryAudio? {
        started?.signal()
        playbackRequests?.withLock { $0 += 1 }
        guard let url = item.assetURL, url.isFileURL else { throw MusicLibraryError.missingAudio }
        if let queuedLookups, queuedLookups.file == url { return try await queuedLookups.open(item) }
        if let sourceWait, sourceWait.duration > .zero, sourceWait.files.contains(url) {
            try await Task.sleep(for: sourceWait.duration)
        }
        return .init(url: url, metadata: .init(item: item), temporary: url == temporary)
    }
}

private func replayClockURL() -> URL {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    return base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
}

private func replayMixHint(bpm: Double) -> NativeAnalysisHint {
    .init(bpm: bpm, beatAnchorSeconds: 0.25, downbeatOffset: 1, key: .init(tonic: 9, mode: .minor),
          isMix: true, analysedSeconds: 60, configurationID: "replay")
}

@Test @MainActor func nativeMixHintChecksTheSourceAndKeepsAnExistingGrid() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true),
                                 musicLibraryProvider: ReplayProvider())
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "mix"),
        title: "Mix", artist: "", duration: 64 * 60, assetURL: replayClockURL(), availability: .available)
    model.analysisHints.entries["other"] = replayMixHint(bpm: 116)
    model.loadNativeMusic(item, deck: .a)
    await model.flushWrites()
    let loaded = try #require(model.library.track(for: item.source))
    #expect(loaded.grid == nil)
    let store = try WorkspaceStore(root: root)
    let original = try Data(contentsOf: store.libraryURL)
    let hint = replayMixHint(bpm: 124)
    model.analysisHints.entries[item.id] = hint
    await model.applyAnalysisHintIfNeeded(trackID: loaded.id)
    let updated = try #require(model.library.track(id: loaded.id))
    let grid = try #require(updated.grid)
    #expect(grid.bpm == 124 && grid.anchorFrame == loaded.analysis.sampleRate / 4 && grid.downbeatOffset == 1)
    #expect(updated.preparation.correctedKey == hint.key)
    let revision = model.library.revision
    model.analysisHints.entries[item.id] = replayMixHint(bpm: 128)
    await model.applyAnalysisHintIfNeeded(trackID: loaded.id)
    #expect(model.library.revision == revision)
    let persisted = try store.load(includeWaveforms: false)
    let current = try Data(contentsOf: store.libraryURL)
    #expect(current == original)
    #expect(persisted.events.map(\.id) == model.library.events.map(\.id))
    #expect(persisted.track(id: loaded.id)?.grid == grid)
    #expect(persisted.track(id: loaded.id)?.preparation.correctedKey == hint.key)
    await model.finishForShutdown()
}

private extension LibraryService {
    func holdRegistration(entered: AsyncStream<Void>.Continuation, release: DispatchSemaphore, timeout: Double = 3) -> Bool {
        entered.finish()
        return release.wait(timeout: .now() + timeout) == .success
    }
}

@Test func queuedMusicLookupSkipsCancelledWork() async throws {
    let jobs = AsyncStream<@Sendable () -> Void>.makeStream()
    let reads = OSAllocatedUnfairLock(initialState: 0)
    let read = Task {
        try await LocalMusicLibrary.readQueuedMedia(submit: { jobs.continuation.yield($0) }) {
            reads.withLock { $0 += 1 }
        }
    }
    var pending = jobs.stream.makeAsyncIterator()
    let job = try #require(await pending.next())
    read.cancel()
    job()
    let outcome = await read.result
    #expect(throws: CancellationError.self) { try outcome.get() }
    #expect(reads.withLock { $0 } == 0)
}

@Test func cancelledMusicLookupDiscardsTheResultAfterWorkStarts() async throws {
    let started = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    let queue = DispatchQueue(label: "org.generikdj.test-started-music-read")
    let read = Task {
        try await LocalMusicLibrary.readQueuedMedia(submit: { queue.async(execute: $0) }) {
            started.continuation.finish()
            return release.wait(timeout: .now() + 3) == .success
        }
    }
    for await _ in started.stream {}
    read.cancel()
    release.signal()
    let outcome = await read.result
    #expect(throws: CancellationError.self) { try outcome.get() }
}

@Test @MainActor func nativeSelectionAcceptsPlayWhileWaitingForRegistration() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true),
                                 musicLibraryProvider: ReplayProvider())
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "registration"),
                                title: "Mix", artist: "", assetURL: replayClockURL(), availability: .available)
    let service = try await model.service
    let entered = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    let held = Task.detached {
        await service.holdRegistration(entered: entered.continuation, release: release)
    }
    for await _ in entered.stream {}
    model.loadNativeMusic(item, deck: .b)
    let deadline = ContinuousClock.now + .seconds(2)
    while model.performanceHealth.report.nativeLoads.last?.stages.contains(where: {
        $0.name == "registrationRequested"
    }) != true, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(2))
    }
    model.pressPlay(deck: .b)
    let accepted = ProcessInfo.processInfo.systemUptime
    #expect(model.pendingNativeSelection[.b]?.id == item.id)
    #expect(model.playWhenReady.contains(.b) && model.loaded[.b] == nil)
    release.signal()
    #expect(await held.value)
    await model.flushWrites()
    let trace = try #require(model.performanceHealth.report.nativeLoads.last)
    let stages = Dictionary(uniqueKeysWithValues: trace.stages.map { ($0.name, $0.uptimeSeconds) })
    let requested = try #require(stages["registrationRequested"])
    let started = try #require(stages["registrationStarted"])
    let finished = try #require(stages["registrationFinished"])
    let returned = try #require(stages["registrationReturned"])
    let adopted = try #require(stages["registrationAdopted"])
    #expect(requested <= accepted && accepted <= started)
    #expect(started <= finished && finished <= returned && returned <= adopted)
    #expect(trace.stages.map(\.uptimeSeconds) == trace.stages.map(\.uptimeSeconds).sorted())
    #expect(model.playback.core.snapshot()?.b.phase == .playing)
    await model.finishForShutdown()
}

@Test @MainActor func nativeSourceStartsDuringPendingLayout() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let started = DispatchSemaphore(value: 0)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true),
        musicLibraryProvider: ReplayProvider(started: started))
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "first"),
        title: "Mix", artist: "", duration: 64 * 60, assetURL: replayClockURL(), availability: .available)
    func selectAndMount() throws {
        model.showLibrary(fullyExpanded: true)
        model.loadNativeMusic(item, deck: .a)
        #expect(model.pendingNativeSelection[.a]?.id == item.id && !model.browserVisible)
        // Keep the main actor in this turn until the provider starts or the test times out.
        let began = started.wait(timeout: .now() + 1)
        #expect(began == .success)
        let owner = try #require(model.nativeMusic.loadOwners[.a])
        model.performanceHealth.markLoad(owner, "pendingMounted")
    }
    try selectAndMount()
    await model.flushNativeMusicLoads()
    let trace = try #require(model.performanceHealth.report.nativeLoads.last)
    #expect(trace.stages.map(\.uptimeSeconds) == trace.stages.map(\.uptimeSeconds).sorted())
    let requested = try #require(trace.stages.first { $0.name == "providerRequested" })
    let mounted = try #require(trace.stages.first { $0.name == "pendingMounted" })
    #expect(!requested.mainThread && requested.uptimeSeconds <= mounted.uptimeSeconds)
    #expect(trace.stages.first { $0.name == "sourceResolved" }?.mainThread == false)
    let preview = try #require(trace.stages.first { $0.name == "previewReady" })
    let resumed = try #require(trace.stages.first { $0.name == "openingWorkerResumed" })
    let received = try #require(trace.stages.first { $0.name == "sourceResultReceived" })
    let opened = try #require(trace.stages.first { $0.name == "openingReturned" })
    #expect(!preview.mainThread && !resumed.mainThread && received.mainThread && opened.mainThread)
    #expect(preview.uptimeSeconds <= resumed.uptimeSeconds && resumed.uptimeSeconds <= received.uptimeSeconds)
    #expect(received.uptimeSeconds <= opened.uptimeSeconds)
    #expect(model.playback.core.snapshot()?.a.phase == .ready)
    await model.finishForShutdown()
}

@Test @MainActor func savedMusicSelectionStartsItsLocalCopyDuringLayout() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let started = DispatchSemaphore(value: 0)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true),
                                 musicLibraryProvider: ReplayProvider(started: started))
    let source = MusicLibrarySource(platform: .iosMusic, persistentID: "saved")
    let remote = MusicLibraryItem(source: source, title: "Remote", artist: "",
                                  assetURL: nil, availability: .notDownloaded)
    let local = MusicLibraryItem(source: source, title: "Mix", artist: "", duration: 64 * 60,
                                 assetURL: replayClockURL(), availability: .available)
    model.loadNativeMusic(local, deck: .a)
    await model.flushNativeMusicLoads()
    let id = try #require(model.preparedTrack(for: local)?.id)
    func selectWhileMainActorIsBusy() throws {
        try #require(started.wait(timeout: .now()) == .success)
        model.musicLibraryCatalog = .init(items: [remote, local], playlists: [])
        model.showLibrary(fullyExpanded: true)
        model.load(trackID: id, deck: .b)
        #expect(model.pendingNativeSelection[.b] == local)
        #expect(!model.browserVisible)
        // The provider can start before SwiftUI returns control to the main actor.
        let began = started.wait(timeout: .now() + 1)
        #expect(began == .success)
    }
    try selectWhileMainActorIsBusy()
    await model.flushNativeMusicLoads()
    let stages = try #require(model.performanceHealth.report.nativeLoads.last?.stages)
    #expect(stages.first { $0.name == "providerRequested" }?.mainThread == false)
    #expect(stages.contains { $0.name == "registrationReused" })
    #expect(model.loaded[.b] == id && model.playback.core.snapshot()?.b.phase == .ready)
    await model.finishForShutdown()
}

@Test @MainActor func nativeSourceReplacementReleasesTheCancelledOpening() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: root) }
    let copy = root.appendingPathComponent("temporary.wav")
    try FileManager.default.copyItem(at: replayClockURL(), to: copy)
    let started = DispatchSemaphore(value: 0)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true),
        musicLibraryProvider: ReplayProvider(started: started, temporary: copy))
    func item(_ name: String, _ url: URL) -> MusicLibraryItem {
        .init(source: .init(platform: .iosMusic, persistentID: name), title: name, artist: "",
              assetURL: url, availability: .available)
    }
    func replaceBeforeAdoption() throws {
        model.loadNativeMusic(item("First", copy), deck: .b)
        let first = try #require(model.nativeMusic.loads.values.first)
        let began = started.wait(timeout: .now() + 1)
        try #require(began == .success)
        model.loadNativeMusic(item("Replacement", replayClockURL()), deck: .b)
        #expect(first.isCancelled)
        #expect(model.pendingNativeSelection[.b]?.title == "Replacement")
    }
    try replaceBeforeAdoption()
    await model.flushNativeMusicLoads()
    #expect(!FileManager.default.fileExists(atPath: copy.path))
    #expect(model.track(.b)?.title == "Replacement")
    #expect(model.trackLoadFailures[.b] == nil)
    #expect(model.performanceHealth.report.nativeLoads.filter { trace in
        trace.stages.contains { $0.name == "transportCommitted" }
    }.count == 1)
    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    try #require(model.playback.core.snapshot()?.b.phase == .playing)
    model.loadNativeMusic(item("Protected", copy), deck: .b)
    #expect(model.nativeMusic.loads.isEmpty && model.pendingNativeSelection[.b] == nil)
    #expect(model.playback.core.snapshot()?.b.phase == .playing)
    await model.finishForShutdown()
}

private final class ReplayRead: @unchecked Sendable {
    private let lock = NSLock()
    private var changed = false
    func record() { lock.withLock { changed = true } }
    var invalidated: Bool { lock.withLock { changed } }
}

#if os(macOS)
    /// Releases the test gate independently of the main queue and reports the release time.
    @MainActor private func holdReplayRegistration(_ model: ReplicaModel, milliseconds: Int) async throws -> Task<Double?, Never> {
        let service = try await model.service
        let entered = AsyncStream<Void>.makeStream()
        let release = DispatchSemaphore(value: 0)
        let held = Task.detached {
            await service.holdRegistration(entered: entered.continuation, release: release,
                                           timeout: Double(milliseconds) / 1000 + 5)
        }
        for await _ in entered.stream {}
        return Task.detached {
            try? await Task.sleep(for: .milliseconds(milliseconds))
            let released = ProcessInfo.processInfo.systemUptime
            release.signal()
            return await held.value ? released : nil
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_GRID_LOOKUP_FIXTURE"] != nil))
    @MainActor func savedLibraryGridCueLookup() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["TDJ_GRID_LOOKUP_FIXTURE"])
        let source = URL(fileURLWithPath: path).appendingPathComponent("library.json")
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        let store = try WorkspaceStore(root: root)
        try files.copyItem(at: source, to: store.libraryURL)
        let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
        try #require(model.library.sharesIndexedTracks(with: model.library))
        var saved = PerformancePreparation()
        var entries: [(Int, String, BeatGrid)] = []
        for (index, track) in model.library.tracks.enumerated() {
            guard track.traktorPreparation == nil, track.musicLibrarySources?.isEmpty == false,
                let grid = track.grid, (0..<Double(track.analysis.frameCount)).contains(grid.anchorFrame)
            else { continue }
            saved.synchronizeGridCue(trackID: track.id, frame: grid.anchorFrame)
            entries.append((index, track.id, grid))
        }
        let last = try #require(entries.last)
        model.performance = saved
        // Repeat the commit check with the marker already in place to isolate lookup from disk writes.
        let unchangedGeneration = model.localCueInputGeneration
        for pass in 0..<2 {
            var samples: [(Int, UInt64)] = []
            samples.reserveCapacity(entries.count)
            for (index, id, grid) in pass == 0 ? entries : entries.reversed() {
                let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                model.synchronizeGridCue(trackID: id, grid: grid)
                samples.append((index, clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start))
            }
            #expect(model.performance.cues == saved.cues)
            #expect(model.localCueInputGeneration == unchangedGeneration)
            for (index, cpu) in samples { print("Grid check pass=\(pass) index=\(index) cpuNS=\(cpu)") }
        }
        model.synchronizeGridCue(trackID: "absent", grid: last.2)
        let end = Double(model.library.tracks[last.0].analysis.frameCount)
        model.synchronizeGridCue(trackID: last.1, grid: try BeatGrid(
            bpm: last.2.bpm, anchorFrame: end, sampleRate: last.2.sampleRate))
        #expect(model.performance.cues == saved.cues)
        #expect(model.localCueInputGeneration == unchangedGeneration)
        await model.finishForShutdown()
    }

    // Compare elapsed time with CPU time on the main thread and across the test process.
    @MainActor private struct ReplayLayoutSample {
        let uptime = DispatchTime.now().uptimeNanoseconds
        let uptimeSeconds = ProcessInfo.processInfo.systemUptime
        let thread = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        let process = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)

        func interval(since other: Self, name: String) -> String {
            let elapsed = (Double(uptime) - Double(other.uptime)) / 1e6
            let cpu = (Double(thread) - Double(other.thread)) / 1e6
            return "\(name)MS=\(elapsed) \(name)CPU=\(cpu)"
        }

        func report(selection: Self, returned: Self, load: Int) {
            print("Mac layout load=\(load) startNS=\(selection.uptime) "
                + returned.interval(since: selection, name: "selection") + " "
                + interval(since: returned, name: "layout") + " "
                + "processCPU=\(Double(process - selection.process) / 1e6)")
        }
    }

    private struct ReplayCadenceGap: Equatable {
        let start: Double
        let end: Double
        var seconds: Double { end - start }

        func overlap(with window: Range<Double>) -> Double {
            max(0, min(end, window.upperBound) - max(start, window.lowerBound))
        }

        static func longestWithin(
            _ window: Range<Double>, in ticks: ArraySlice<Double>
        ) -> Self? {
            zip(ticks, ticks.dropFirst()).lazy
                .map { start, end in Self(start: start, end: end) }
                .filter { $0.overlap(with: window) > 0 }
                .max { $0.overlap(with: window) < $1.overlap(with: window) }
        }

        static func longest(in ticks: [Double], overlapping window: Range<Double>) -> Self? {
            zip(ticks, ticks.dropFirst()).lazy
                .filter { start, end in start < window.upperBound && window.lowerBound < end }
                .map { start, end in Self(start: start, end: end) }
                .max { $0.seconds < $1.seconds }
        }
    }

    @Test func catalogueCadenceKeepsTheCompleteIntervalAcrossAPhaseBoundary() {
        let ticks = [1.0, 4, 5, 11, 12, 20]
        #expect(ReplayCadenceGap.longest(in: ticks, overlapping: 4.5..<10) == .init(start: 5, end: 11))
        #expect(ReplayCadenceGap.longest(in: ticks, overlapping: 4..<5) == .init(start: 4, end: 5))
        #expect(ReplayCadenceGap.longest(in: ticks, overlapping: 20..<21) == nil)
    }

    @Test func loadCadenceRanksIntervalsByTheTimeInsideThePhase() {
        let ticks = [0.0, 30, 45, 58, 61, 99]
        let phase = 29.0..<59
        let longest = ReplayCadenceGap.longestWithin(phase, in: ticks[...])
        #expect(longest == .init(start: 30, end: 45))
        #expect(longest?.overlap(with: phase) == 15)
        let boundary = ReplayCadenceGap.longestWithin(57..<60, in: ticks[...])
        #expect(boundary == .init(start: 58, end: 61))
        #expect(boundary?.overlap(with: 57..<60) == 2)
        #expect(ReplayCadenceGap.longestWithin(100..<102, in: ticks[...]) == nil)
    }

    private enum ReplaySelectionLayout: String {
        case forced, scheduled
    }

    private enum ReplaySliderRoute: String {
        case command, gesture
    }

    @MainActor private func sendReplayMouseEvent(_ type: NSEvent.EventType, window: NSWindow, point: CGPoint) throws {
        let event = try #require(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        NSApplication.shared.sendEvent(event)
    }

    @MainActor private func clickReplayBrowser(window: NSWindow, point: CGPoint) throws {
        try sendReplayMouseEvent(.leftMouseDown, window: window, point: point)
        try sendReplayMouseEvent(.leftMouseUp, window: window, point: point)
    }

    @MainActor private func clickReplayBrowserRow(
        window: NSWindow, index: Int, count: Int, restoredSong: Bool = false, onArtwork: Bool = false
    ) async throws {
        let host = try #require(window.contentView)
        let rowHeight = LibraryBrowserRowWindow.rowHeight
        var listGeometry: [String] = []

        func list(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView, let document = scroll.documentView {
                let table = document as? NSTableView
                let height = document.bounds.height
                let viewport = scroll.contentView.bounds.size
                listGeometry.append("rows=\(table?.numberOfRows ?? 0) height=\(height) viewport=\(viewport)")
                let expectedHeight = Double(count) * rowHeight
                // Lazy song rows report an estimate until they enter the viewport.
                let matches = table.map { $0.numberOfRows == count }
                    ?? (restoredSong ? abs(height - expectedHeight) < expectedHeight / 4 : abs(height - expectedHeight) < 1)
                if matches && viewport.width > 0 && viewport.height > 0 {
                    return scroll
                }
            }
            return view.subviews.lazy.compactMap(list).first
        }

        var mountedList: NSScrollView?
        for _ in 0..<40 {
            host.layoutSubtreeIfNeeded()
            listGeometry.removeAll(keepingCapacity: true)
            if let scroll = list(in: host) {
                mountedList = scroll
                break
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        if mountedList == nil {
            print("Replay list missing expectedCount=\(count) candidates=\(listGeometry.joined(separator: "; "))")
        }
        let scroll = try #require(mountedList, "The replay list must be mounted before it selects a row.")
        let document = try #require(scroll.documentView)
        let clip = scroll.contentView
        if restoredSong {
            let visible = scroll.documentVisibleRect
            if let table = document as? NSTableView {
                try #require(table.row(at: CGPoint(x: visible.midX, y: visible.minY + rowHeight / 2)) == index)
            }
            try clickReplayBrowser(window: window, point: document.convert(
                CGPoint(x: visible.minX + 32, y: visible.minY + rowHeight / 2), to: nil))
            return
        }
        let rowCentre = (document as? NSTableView)?.rect(ofRow: index).midY ?? (Double(index) + 0.5) * rowHeight
        let offset = min(max(0, rowCentre - clip.bounds.height / 2), max(0, document.bounds.height - clip.bounds.height))
        clip.scroll(to: CGPoint(x: clip.bounds.minX, y: offset))
        scroll.reflectScrolledClipView(clip)
        host.layoutSubtreeIfNeeded()
        let clickX = onArtwork ? clip.bounds.minX + 32 : clip.bounds.midX
        try clickReplayBrowser(window: window, point: document.convert(CGPoint(x: clickX, y: rowCentre), to: nil))
    }

    private typealias ReplayPlaylistRow = (id: String, index: Int, count: Int)

    @MainActor private func openReplayPlaylist(
        window: NSWindow, browserHeight: Double, model: ReplicaModel, items: [MusicLibraryItem]
    ) async throws -> [ReplayPlaylistRow] {
        let catalogue = try #require(model.musicLibraryCatalog)
        let playlist = try #require(catalogue.playlists.first { playlist in
            items.allSatisfy { playlist.itemIDs.contains($0.id) }
        })
        let projection = try await LibraryBrowserProjection.build(
            tracks: model.library.tracks, suggestionIDs: nil, search: "", sort: nil, category: .playlists,
            group: "music:" + playlist.id, playlists: model.collectionPlaylists.value, catalog: catalogue)
        let groups = try await LibraryGroupProjection.build(source: projection.groupSource, search: "").groups
        let index = try #require(groups.firstIndex { $0.id == "music:" + playlist.id })
        let rows: [ReplayPlaylistRow] = try items.map { item in
            let songIndex = try #require(projection.entries.firstIndex { $0.nativeItem?.id == item.id })
            return (projection.entries[songIndex].id, songIndex, projection.entries.count)
        }
        let first = try #require(rows.first)
        model.playlistScrollHistory.remember(first.id, in: "music:" + playlist.id)

        // The second rail button sits below the search bar and Songs button.
        try clickReplayBrowser(window: window, point: CGPoint(x: 32, y: browserHeight - 56 - 14 - 60 - 23))
        try await clickReplayBrowserRow(window: window, index: index, count: groups.count)
        print("Replay playlist selected groups=\(groups.count) entries=\(projection.entries.count) index=\(index)")
        return rows
    }

    @MainActor private struct ReplayLoadSlider {
        let window: NSWindow
        let centre: CGPoint
        let tall: Bool

        init(window: NSWindow, browserHeight: Double) {
            let width = window.contentLayoutRect.width
            // Match the search bar and slider in the tablet song details.
            let searchBarHeight = 56.0
            let header = BrowserDetailHeaderLayout(width: (width - 64) / 2, height: browserHeight - searchBarHeight)
            let sliderWidth = header.tallLoader ? 104.0 : 64.0
            self.window = window
            tall = header.tallLoader
            centre = CGPoint(x: width - BrowserDetailHeaderLayout.trailingInset - sliderWidth / 2,
                             y: browserHeight - searchBarHeight - header.height / 2)
        }

        /**
         * Sends the event to the replay window without posting it to the system event stream.
         */
        func send(_ type: NSEvent.EventType, upward: Double = 0) throws {
            try sendReplayMouseEvent(type, window: window, point: CGPoint(x: centre.x, y: centre.y + upward))
        }
    }

    @MainActor private final class ReplayHostLayoutProbe {
        private struct LayerChange {
            let kind: String
            let type: String
            let bounds: CGRect
            let hidden: Bool
        }

        private struct LayerPass {
            let index: Int
            let root: CGRect
            let flipped: Bool
            let changes: [LayerChange]
        }

        private var passes: [(start: Double, end: Double, cpu: UInt64)] = []
        private var recording = false
        private let samplesLayers = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_LAYER_INVENTORY"] == "1"
        private var priorLayers: Set<ObjectIdentifier> = []
        private var layerPasses: [LayerPass] = []

        func begin(layers: CALayer?) {
            passes.removeAll(keepingCapacity: true)
            priorLayers.removeAll(keepingCapacity: true)
            layerPasses.removeAll(keepingCapacity: true)
            if let layers, samplesLayers { sample(layers, baseline: true) }
            recording = true
        }

        func measure(_ layout: () -> Void, layers: () -> CALayer?) {
            guard recording else { return layout() }
            let start = ProcessInfo.processInfo.systemUptime
            let cpu = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            layout()
            let spent = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - cpu
            passes.append((start, ProcessInfo.processInfo.systemUptime, spent))
            if let root = samplesLayers ? layers() : nil { sample(root, baseline: false) }
        }

        /**
         * Records model-layer activity at the end of layout. The replay reports it separately from timing.
         */
        private func sample(_ root: CALayer, baseline: Bool) {
            var remaining = [(root, false)]
            var present: Set<ObjectIdentifier> = []
            var changes: [LayerChange] = []
            while let (layer, parentHidden) = remaining.popLast() {
                let identity = ObjectIdentifier(layer)
                present.insert(identity)
                let hidden = parentHidden || layer.isHidden || layer.opacity == 0
                for child in layer.sublayers ?? [] { remaining.append((child, hidden)) }
                guard !baseline else { continue }
                let created = !priorLayers.contains(identity)
                let dirty = layer.needsDisplay()
                guard created || dirty else { continue }
                let kind = created ? (dirty ? "newDirty" : "new") : "dirty"
                changes.append(.init(
                    kind: kind, type: String(describing: type(of: layer)),
                    bounds: root.convert(layer.bounds, from: layer), hidden: hidden))
            }
            priorLayers = present
            if !baseline {
                layerPasses.append(.init(index: passes.count - 1, root: root.bounds,
                                         flipped: root.isGeometryFlipped, changes: changes))
            }
        }

        func report(from start: Double, through end: Double, load: Int) throws {
            recording = false
            let completed = passes.filter { $0.start >= start && $0.end <= end }
            try #require(!completed.isEmpty)
            for pass in completed {
                print("Mac host layout load=\(load) atMS=\((pass.start - start) * 1000) "
                    + "endMS=\((pass.end - start) * 1000) cpuNS=\(pass.cpu)")
            }
            if samplesLayers { try #require(!layerPasses.isEmpty) }
            for sample in layerPasses {
                let pass = passes[sample.index]
                guard pass.start >= start, pass.end <= end else { continue }
                print("Mac layer pass load=\(load) index=\(sample.index) atMS=\((pass.end - start) * 1000) "
                    + "rootWidth=\(sample.root.width) rootHeight=\(sample.root.height) flipped=\(sample.flipped)")
                for change in sample.changes {
                    let bounds = change.bounds.offsetBy(dx: -sample.root.minX, dy: -sample.root.minY)
                    print("Mac layer change kind=\(change.kind) type=\(change.type) hidden=\(change.hidden) "
                        + "x=\(bounds.minX) y=\(bounds.minY) width=\(bounds.width) height=\(bounds.height)")
                }
            }
        }
    }

    @MainActor private final class ReplayLayoutHost<Content: View>: NSHostingView<Content> {
        var probe: ReplayHostLayoutProbe?

        override func layout() {
            guard let probe else { return super.layout() }
            probe.measure({ super.layout() }, layers: { layer })
        }
    }

    @MainActor private struct ReplayRefresh {
        let time: Double
        let before: ReplayLayoutSample
        let returned: ReplayLayoutSample
        let layout: ReplayLayoutSample?
        let hadHeader: Bool
        let hasHeader: Bool

        init(model: ReplicaModel, layoutWindow: NSWindow?) {
            let display = model.controlDisplay[.a]
            hadHeader = display.arrangementHeader != nil
            time = ProcessInfo.processInfo.systemUptime
            before = ReplayLayoutSample()
            model.refreshPlayback()
            returned = ReplayLayoutSample()
            hasHeader = display.arrangementHeader != nil
            if let layoutWindow {
                layoutWindow.contentView?.layoutSubtreeIfNeeded()
                layout = ReplayLayoutSample()
            } else {
                layout = nil
            }
        }
    }

    private enum ReplayCueTiming: String {
        case fixed = "1"
        case phases, registration, heldHandoff, commitWindow
        case firstRefresh, secondRefresh, thirdRefresh

        var refreshNumber: Int? {
            switch self {
            case .fixed, .phases, .registration, .heldHandoff, .commitWindow: nil
            case .firstRefresh: 1
            case .secondRefresh: 2
            case .thirdRefresh: 3
            }
        }

        func milliseconds(pass: Int, sourceDelayMS: Int = 0, fixedSelectionMS: Int = 4) -> Int {
            switch self {
            case .fixed: return fixedSelectionMS
            case .registration: return 28
            case .phases: return 4 + 8 * (pass % 4)
            case .heldHandoff: return 106 + 3 * (pass % 4)
            case .commitWindow:
                if pass == 0 { return sourceDelayMS == 100 ? 156 : 64 }
                let firstRepeat = sourceDelayMS == 100 ? 132 : 48
                return firstRepeat + 8 * ((pass - 1) % 4)
            case .firstRefresh, .secondRefresh, .thirdRefresh: return 1
            }
        }
    }

    @Test func replayCueTimingKeepsTheSameDelayAcrossSourcesOnEachPass() {
        #expect((0..<8).map { ReplayCueTiming.phases.milliseconds(pass: $0) } == [4, 12, 20, 28, 4, 12, 20, 28])
        #expect((0..<4).map { ReplayCueTiming.fixed.milliseconds(pass: $0) } == [4, 4, 4, 4])
        #expect((0..<4).map { ReplayCueTiming.fixed.milliseconds(pass: $0, fixedSelectionMS: 20) } == [20, 20, 20, 20])
        #expect((0..<4).map { ReplayCueTiming.registration.milliseconds(pass: $0) } == [28, 28, 28, 28])
        let handoff = (0..<8).map { ReplayCueTiming.heldHandoff.milliseconds(pass: $0) }
        #expect(handoff == [106, 109, 112, 115, 106, 109, 112, 115])
        #expect(ReplayCueTiming.registration.refreshNumber == nil)
    }

    @Test func replayCueTimingTargetsOnePlaybackUpdate() {
        let updates: [ReplayCueTiming] = [.firstRefresh, .secondRefresh, .thirdRefresh]
        #expect(updates.compactMap(\.refreshNumber) == [1, 2, 3])
        #expect(updates.allSatisfy { $0.milliseconds(pass: 0) == 1 && $0.milliseconds(pass: 3) == 1 })
        #expect(ReplayCueTiming.fixed.refreshNumber == nil && ReplayCueTiming.phases.refreshNumber == nil)
    }

    @Test func replayCueTimingCoversFirstAndRepeatTransportWindows() {
        let timing = ReplayCueTiming.commitWindow
        #expect(timing.refreshNumber == nil)
        #expect((0..<9).map { timing.milliseconds(pass: $0) } == [64, 48, 56, 64, 72, 48, 56, 64, 72])
        #expect((0..<9).map { timing.milliseconds(pass: $0, sourceDelayMS: 100) }
            == [156, 132, 140, 148, 156, 132, 140, 148, 156])
    }

    @Test(arguments: [ReplayLoadAnchor.loadRequested, .transportCommitted]) @MainActor
    func replayLoadAnchorReportsTheRecordedStageOncePerOwner(anchor: ReplayLoadAnchor) throws {
        let recorder = PerformanceHealthRecorder()
        let first = UUID()
        let repeatLoad = UUID()
        var anchors: [(UUID, NativeLoadStage)] = []
        recorder.replayLoadAnchor = (anchor, { owner, stage in anchors.append((owner, stage)) })
        recorder.beginLoad(first, deck: .a, peerPlaying: true, stage: NativeLoadStage("selection"))
        recorder.markLoad(first, "transportRequested")
        recorder.markLoad(UUID(), anchor.rawValue)
        #expect(anchors.isEmpty)
        recorder.markLoad(first, anchor.rawValue)
        recorder.markLoad(first, anchor.rawValue)
        recorder.beginLoad(repeatLoad, deck: .a, peerPlaying: true, stage: NativeLoadStage("selection"))
        recorder.markLoad(repeatLoad, anchor.rawValue)
        #expect(anchors.map(\.0) == [first, repeatLoad])
        for (owner, stage) in anchors {
            let trace = try #require(recorder.report.nativeLoads.first { $0.owner == owner })
            let stored = try #require(trace.stages.last)
            #expect(stage.name == anchor.rawValue && stored.name == stage.name)
            #expect(stored.uptimeSeconds == stage.uptimeSeconds && stored.thread == stage.thread && stage.mainThread)
        }
    }

    private let replayProfileLog = OSLog(subsystem: "local.generikdj.replay", category: .pointsOfInterest)

    private enum ReplayCueDispatch: String, Sendable {
        case main, worker, runLoop
    }

    private enum ReplayCueRoute: String {
        case command, button

        /**
         * Uses the lower utility strip in the fixed landscape replay window after dismissal.
         */
        @MainActor static func click(window: NSWindow, x: CGFloat) throws {
            let point = CGPoint(x: x, y: 74)
            try sendReplayMouseEvent(.leftMouseDown, window: window, point: point)
            try sendReplayMouseEvent(.leftMouseUp, window: window, point: point)
        }
    }

    private enum ReplayClockedBuffer: Int, Sendable {
        case short = 256
        case recorded = 512

        var captureLimit: Int { 256 * Self.recorded.rawValue / rawValue }
    }

    @Test func clockedCueCaptureKeepsTheSameAudioSpanAtBothBufferSizes() {
        #expect(ReplayClockedBuffer.short.captureLimit * ReplayClockedBuffer.short.rawValue
            == ReplayClockedBuffer.recorded.captureLimit * ReplayClockedBuffer.recorded.rawValue)
    }

    /**
     * Schedules one offline consumer and checks the same peer loop through an independent transport.
     */
    private final class ClockedPeerReplay: Sendable {
        struct Block: Sendable {
            let start: Double
            let end: Double
            let startTicks: UInt64
            let endTicks: UInt64
            let frame: UInt64
            let cueTarget: Bool
            let firstSignalChange: Int?
            let firstReferenceAudible: Int?
            let firstAudible: Int?
            let firstQuiet: Int?
            let matchedCue: Bool
            let silentCue: Bool
        }

        private struct State {
            var stopping = false
            var capture = false
            var blocks: [Block] = []
            var dropped = 0
            var matchedFrames: UInt64 = 0
            var longestGap = 0.0
            var longestGapStart = 0.0
            var lastRenderStart: Double?
            var catalogueTicks: [Double]?
            var maxTrialRenderCPU: UInt64 = 0
            var failureFrame: UInt64?
        }

        private let state = OSAllocatedUnfairLock(initialState: State())
        private let finished = DispatchGroup()
        private let queue = DispatchQueue(label: "local.generikdj.replay.render", qos: .userInitiated)
        private let buffer: ReplayClockedBuffer
        let measuresCadence: Bool

        init(trial: SampleTransport, reference: SampleTransport, buffer: ReplayClockedBuffer?) {
            self.buffer = buffer ?? .recorded
            measuresCadence = buffer != nil
            finished.enter()
            queue.async {
                defer { self.finished.leave() }
                self.run(trial: trial, reference: reference)
            }
        }

        func beginCue() {
            state.withLock {
                $0.capture = true
                $0.blocks.removeAll(keepingCapacity: true)
                $0.blocks.reserveCapacity(buffer.captureLimit)
                $0.dropped = 0
            }
        }

        func finishCue(expected: Bool, after accepted: UInt64) throws -> [Block]? {
            let (blocks, dropped) = state.withLock { state -> ([Block]?, Int) in
                guard let transition = state.blocks.first(where: {
                    $0.endTicks >= accepted && $0.cueTarget == expected
                }), let latest = state.blocks.last, latest.frame > transition.frame
                else { return (nil, state.dropped) }
                let settled = state.blocks.contains {
                    guard $0.startTicks >= accepted, $0.cueTarget == expected else { return false }
                    return expected ? $0.matchedCue && $0.firstAudible != nil : $0.silentCue && $0.firstQuiet != nil
                }
                guard settled else { return (nil, state.dropped) }
                state.capture = false
                return (state.blocks, state.dropped)
            }
            try #require(dropped == 0)
            return blocks
        }

        func stop() {
            state.withLock { $0.stopping = true }
            finished.wait()
        }

        func beginCatalogue() {
            state.withLock { $0.catalogueTicks = $0.lastRenderStart.map { [$0] } ?? [] }
        }

        func finishCatalogue() -> [Double] {
            state.withLock {
                let ticks = $0.catalogueTicks ?? []
                $0.catalogueTicks = nil
                return ticks
            }
        }

        func report() throws {
            let result = state.withLock { $0 }
            try #require(result.failureFrame == nil, "The peer master changed during clocked rendering.")
            try #require(result.matchedFrames > 0)
            print("Clocked peer matchedFrames=\(result.matchedFrames) longestRenderGapMS=\(result.longestGap * 1000)")
            if measuresCadence {
                print("Clocked peer cadence frames=\(buffer.rawValue) maxTrialRenderCPUNS=\(result.maxTrialRenderCPU)")
                print("Clocked peer longest gap start=\(result.longestGapStart) end=\(result.longestGapStart + result.longestGap)")
            }
        }

        private func run(trial: SampleTransport, reference: SampleTransport) {
            let frames = buffer.rawValue
            let captureLimit = buffer.captureLimit
            let period = Double(frames) / trial.sampleRate
            let threshold: Float = 0.0001
            var trialAudio = [Float](repeating: 0, count: frames * 4)
            var referenceAudio = trialAudio
            var deadline = ProcessInfo.processInfo.systemUptime
            var previous = deadline
            var frame = trial.renderedOutputFrame
            trialAudio.withUnsafeMutableBufferPointer { trialBuffer in
                referenceAudio.withUnsafeMutableBufferPointer { referenceBuffer in
                    let actual = trialBuffer.baseAddress!
                    let expected = referenceBuffer.baseAddress!
                    func render(_ core: SampleTransport, _ buffer: UnsafeMutablePointer<Float>) -> Bool {
                        core.renderBuses(count: UInt32(frames), left: buffer, right: buffer + frames,
                            cueLeft: buffer + frames * 2, cueRight: buffer + frames * 3)
                    }
                    while !state.withLock({ $0.stopping }) {
                        let remaining = deadline - ProcessInfo.processInfo.systemUptime
                        if remaining > 0 { Thread.sleep(forTimeInterval: remaining) }
                        guard !state.withLock({ $0.stopping }) else { break }
                        let cpuStart = measuresCadence ? clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) : 0
                        let start = ProcessInfo.processInfo.systemUptime
                        let startTicks = mach_absolute_time()
                        let rendered = render(trial, actual)
                        let endTicks = mach_absolute_time()
                        let end = ProcessInfo.processInfo.systemUptime
                        let cpuTime = measuresCadence ? clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - cpuStart : 0
                        guard rendered, render(reference, expected),
                            (0..<(frames * 2)).allSatisfy({ actual[$0] == expected[$0] })
                        else {
                            state.withLock { [frame] in $0.failureFrame = frame }
                            break
                        }
                        let gap = start - previous
                        previous = start
                        deadline = max(deadline + period, start + period / 2)
                        let capture = state.withLock {
                            $0.matchedFrames += UInt64(frames)
                            if gap > $0.longestGap {
                                $0.longestGap = gap
                                $0.longestGapStart = start - gap
                            }
                            $0.lastRenderStart = start
                            $0.catalogueTicks?.append(start)
                            if measuresCadence { $0.maxTrialRenderCPU = max($0.maxTrialRenderCPU, cpuTime) }
                            return $0.capture
                        }
                        if capture, let cueTarget = trial.snapshot()?.b.mixer.cue {
                            let actualCue = actual + frames * 2
                            let referenceCue = expected + frames * 2
                            let signalChange = (0..<frames).first {
                                if cueTarget { return actualCue[$0] != 0 || actualCue[frames + $0] != 0 }
                                return actualCue[$0] != referenceCue[$0] || actualCue[frames + $0] != referenceCue[frames + $0]
                            }
                            let referenceAudible = (0..<frames).first {
                                max(abs(referenceCue[$0]), abs(referenceCue[frames + $0])) >= threshold
                            }
                            let audible = (0..<frames).first {
                                max(abs(referenceCue[$0]), abs(referenceCue[frames + $0])) >= threshold
                                    && max(abs(actualCue[$0]), abs(actualCue[frames + $0])) >= threshold
                            }
                            let quiet = (0..<frames).first {
                                max(abs(referenceCue[$0]), abs(referenceCue[frames + $0])) >= threshold
                                    && max(abs(actualCue[$0]), abs(actualCue[frames + $0])) < threshold
                            }
                            let block = Block(start: start, end: end, startTicks: startTicks, endTicks: endTicks,
                                frame: frame, cueTarget: cueTarget,
                                firstSignalChange: signalChange, firstReferenceAudible: referenceAudible,
                                firstAudible: audible, firstQuiet: quiet,
                                matchedCue: (0..<(frames * 2)).allSatisfy { actualCue[$0] == referenceCue[$0] },
                                silentCue: (0..<(frames * 2)).allSatisfy { actualCue[$0] == 0 })
                            state.withLock {
                                guard $0.capture else { return }
                                if $0.blocks.count < captureLimit { $0.blocks.append(block) } else { $0.dropped += 1 }
                            }
                        }
                        frame += UInt64(frames)
                    }
                }
            }
        }
    }

    // Schedule one input per load. The observer reads the same value as the headphone button.
    @MainActor private final class ReplayCueProbe {
        private struct Submission {
            let handler: NativeLoadStage
            let started: UInt64
            let native: NativeControlSubmissionTiming
        }

        private let timing: ReplayCueTiming
        private let sourceDelayMS: Int
        private let firstCommitDeadlineMS: Int?
        private let fixedSelectionMS: Int
        private let dispatch: ReplayCueDispatch?
        private let worker: DispatchQueue?
        private let audio: ClockedPeerReplay?
        let route: ReplayCueRoute?
        weak var window: NSWindow?
        private var due = 0.0
        private var expected = false
        private var handled: Double?
        private var returned: Double?
        private var firstRead: Double?
        private var observed: Double?
        private var anchor: (stage: ReplayLoadAnchor, offsetMS: Int)?
        private var armedAt: Double?
        private var wake: OSAllocatedUnfairLock<NativeLoadStage?>?
        private var submission: Submission?
        private var cueBlocks: [ClockedPeerReplay.Block]?

        init(
            timing: ReplayCueTiming, sourceDelayMS: Int, firstCommitDeadlineMS: Int?, fixedSelectionMS: Int,
            dispatch: ReplayCueDispatch?, route: ReplayCueRoute? = nil,
            audio: ClockedPeerReplay? = nil
        ) {
            self.timing = timing
            self.sourceDelayMS = sourceDelayMS
            self.firstCommitDeadlineMS = firstCommitDeadlineMS
            self.fixedSelectionMS = fixedSelectionMS
            self.dispatch = dispatch
            self.audio = audio
            self.route = route
            worker = dispatch.map { _ in DispatchQueue(label: "local.generikdj.replay.cue", qos: .userInitiated) }
        }

        func prepareSelection(model: ReplicaModel) {
            reset(model: model)
        }

        func schedule(model: ReplicaModel, pass: Int, prepared: Bool = false) {
            let scheduled = timing.milliseconds(pass: pass, sourceDelayMS: sourceDelayMS, fixedSelectionMS: fixedSelectionMS)
            let delay = pass == 0 ? firstCommitDeadlineMS ?? scheduled : scheduled
            if !prepared { reset(model: model) }
            due = ProcessInfo.processInfo.systemUptime + Double(delay) / 1000
            enqueue(model: model, delay: .milliseconds(delay))
        }

        func arm(model: ReplicaModel, after stage: ReplayLoadAnchor, offsetMS: Int) {
            reset(model: model)
            anchor = (stage, offsetMS)
            model.performanceHealth.replayLoadAnchor = (stage, { [weak self, weak model] owner, recorded in
                guard let self, let model, model.nativeMusic.loadOwners[.a] == owner else { return }
                model.performanceHealth.replayLoadAnchor = nil
                due = recorded.uptimeSeconds + Double(offsetMS) / 1000
                let now = ProcessInfo.processInfo.systemUptime
                armedAt = now
                let remainingNS = Int(max(0, (due - now) * 1e9).rounded(.up))
                enqueue(model: model, delay: .nanoseconds(remainingNS))
            })
        }

        private func reset(model: ReplicaModel) {
            expected = !model.controlDisplay[.b].mixer.cue
            audio?.beginCue()
            handled = nil
            returned = nil
            firstRead = nil
            observed = nil
            anchor = nil
            armedAt = nil
            wake = nil
            submission = nil
            cueBlocks = nil
        }

        private func enqueue(model: ReplicaModel, delay: DispatchTimeInterval) {
            let deadline = DispatchTime.now() + delay
            let handle: @MainActor @Sendable () -> Void = { [weak self, weak model] in
                guard let self, let model else { return }
                handleCue(model: model)
            }
            if let worker, let dispatch {
                let witness = OSAllocatedUnfairLock(initialState: NativeLoadStage?.none)
                wake = witness
                worker.asyncAfter(deadline: deadline) {
                    let stage = NativeLoadStage("cueDeadline")
                    witness.withLock { $0 = stage }
                    switch dispatch {
                    case .main:
                        break
                    case .worker:
                        DispatchQueue.main.async { handle() }
                    case .runLoop:
                        let runLoop = CFRunLoopGetMain()
                        CFRunLoopPerformBlock(runLoop, RunLoop.Mode.common.rawValue as CFString) {
                            MainActor.assumeIsolated { handle() }
                        }
                        CFRunLoopWakeUp(runLoop)
                    }
                }
            }
            if dispatch == nil || dispatch == .main {
                DispatchQueue.main.asyncAfter(deadline: deadline) { handle() }
            }
        }

        private func handleCue(model: ReplicaModel) {
            if dispatch == nil {
                handled = ProcessInfo.processInfo.systemUptime
                model.toggleHeadphoneCue(deck: .b)
            } else {
                let handler = NativeLoadStage("cueHandler")
                let started = mach_absolute_time()
                handled = handler.uptimeSeconds
                let native = model.playback.core.captureFirstControlSubmission {
                    if route == .button {
                        do {
                            try ReplayCueRoute.click(window: #require(window), x: 486)
                        } catch {
                            Issue.record(error)
                        }
                    } else {
                        model.toggleHeadphoneCue(deck: .b)
                    }
                }
                if let native {
                    submission = Submission(handler: handler, started: started, native: native)
                }
            }
            returned = ProcessInfo.processInfo.systemUptime
        }

        private func reportDispatch(load: Int, returned: Double, observed: Double) throws {
            guard let dispatch else { return }
            let worker = try #require(wake?.withLock { $0 })
            let submission = try #require(submission)
            let handled = submission.handler.uptimeSeconds
            #expect(!worker.mainThread && submission.handler.mainThread)
            #expect(due <= worker.uptimeSeconds)
            if dispatch != .main { #expect(worker.uptimeSeconds <= handled) }
            let native = submission.native
            try #require(submission.started <= native.beganMachTicks && native.beganMachTicks <= native.acceptedMachTicks)
            var timebase = mach_timebase_info_data_t()
            try #require(mach_timebase_info(&timebase) == KERN_SUCCESS && timebase.denom > 0)
            let tickSeconds = 1e-9 * Double(timebase.numer) / Double(timebase.denom)
            let accepted = handled + Double(native.acceptedMachTicks - submission.started) * tickSeconds
            #expect(handled <= accepted && accepted <= returned)
            print("Mac cue dispatch load=\(load) route=\(dispatch.rawValue) "
                + "workerLateMS=\((worker.uptimeSeconds - due) * 1000) "
                + "handlerAfterWorkerMS=\((handled - worker.uptimeSeconds) * 1000) "
                + "nativeAfterHandlerMS=\((accepted - handled) * 1000) "
                + "observerAfterNativeMS=\((observed - accepted) * 1000) "
                + "workerThread=\(worker.thread) handlerThread=\(submission.handler.thread) commandID=\(native.commandID)")
            if let audio {
                let blocks = try #require(cueBlocks)
                try #require(blocks.contains {
                    $0.start >= due - 0.08 && $0.endTicks < native.acceptedMachTicks && $0.cueTarget != expected
                        && (expected ? $0.silentCue : $0.matchedCue)
                })
                let rendered = try #require(blocks.first {
                    $0.endTicks >= native.acceptedMachTicks && $0.cueTarget == expected
                })
                if audio.measuresCadence {
                    let firstAfterDeadline = try #require(blocks.first { $0.start >= due })
                    let completedBeforeNative = blocks.prefix { $0.frame < rendered.frame }.filter {
                        $0.start >= due && $0.endTicks < native.acceptedMachTicks
                    }.count
                    print("Clocked cue cadence load=\(load) firstAfterDeadlineMS=\((firstAfterDeadline.start - due) * 1000) "
                        + "completedBeforeNative=\(completedBeforeNative)")
                    let firstAfterNative = try #require(blocks.first { $0.startTicks >= native.acceptedMachTicks })
                    let nextRenderMS = Double(firstAfterNative.startTicks - native.acceptedMachTicks) * tickSeconds * 1000
                    print("Clocked cue application load=\(load) targetFrame=\(rendered.frame) "
                        + "firstFrameAfterNative=\(firstAfterNative.frame) nextRenderMS=\(nextRenderMS)")
                    #expect(rendered.frame <= firstAfterNative.frame, "The first render after native acceptance can apply the cue.")
                }
                let changedBlocks = blocks.drop(while: { $0.frame < rendered.frame })
                let afterFade = changedBlocks.dropFirst()
                let firstAfterFade = try #require(afterFade.first)
                let referenceAfterFade = afterFade.first { $0.firstReferenceAudible != nil }
                let mismatches = afterFade.filter {
                    $0.cueTarget != expected || (expected ? !$0.matchedCue : !$0.silentCue)
                }.count
                print("Clocked cue after fade load=\(load) firstEndMS=\((firstAfterFade.end - due) * 1000) "
                    + "referenceEndMS=\(referenceAfterFade.map { ($0.end - due) * 1000 } ?? -1) "
                    + "buffers=\(afterFade.count) mismatches=\(mismatches)")
                try #require(mismatches == 0, "The headphone signal differs from its target after the one-buffer fade.")
                let signal = try #require(changedBlocks.first { $0.firstSignalChange != nil })
                let signalOffset = try #require(signal.firstSignalChange)
                let reference = try #require(changedBlocks.first { $0.firstReferenceAudible != nil })
                let referenceOffset = try #require(reference.firstReferenceAudible)
                let output = try #require(changedBlocks.first {
                    (expected ? $0.firstAudible : $0.firstQuiet) != nil
                })
                let offset = try #require(expected ? output.firstAudible : output.firstQuiet)
                let settled = try #require(changedBlocks.first {
                    $0.frame >= output.frame && (expected ? $0.matchedCue : $0.silentCue)
                })
                let signalFrame = signal.frame + UInt64(signalOffset)
                let referenceFrame = reference.frame + UInt64(referenceOffset)
                let outputFrame = output.frame + UInt64(offset)
                try #require(signalFrame <= outputFrame && referenceFrame <= outputFrame)
                print("Clocked cue load=\(load) enabled=\(expected) nativeMS=\((accepted - due) * 1000) "
                    + "renderStartMS=\((rendered.start - due) * 1000) renderEndMS=\((rendered.end - due) * 1000) "
                    + "outputStartMS=\((output.start - due) * 1000) outputEndMS=\((output.end - due) * 1000) "
                    + "outputFrame=\(outputFrame) blockOffset=\(offset) "
                    + "readMS=\(((firstRead ?? observed) - due) * 1000) observerMS=\((observed - due) * 1000)")
                print("Clocked cue signal load=\(load) targetFrame=\(rendered.frame) "
                    + "signalFrame=\(signalFrame) signalEndMS=\((signal.end - due) * 1000) "
                    + "referenceFrame=\(referenceFrame) referenceEndMS=\((reference.end - due) * 1000) "
                    + "settledFrame=\(settled.frame) settledEndMS=\((settled.end - due) * 1000)")
            }
        }

        func read(_ value: Bool) {
            if handled != nil, firstRead == nil, value == expected { firstRead = ProcessInfo.processInfo.systemUptime }
        }

        func changed(_ value: Bool) {
            if handled != nil, observed == nil, value == expected { observed = ProcessInfo.processInfo.systemUptime }
        }

        func waitForClockedCue() async throws {
            guard let audio else { return }
            let deadline = ContinuousClock.now + .seconds(2)
            while observed == nil && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(observed != nil)
            try await Task.sleep(for: .milliseconds(90))
            let accepted = try #require(submission?.native.acceptedMachTicks)
            cueBlocks = try audio.finishCue(expected: expected, after: accepted)
            while cueBlocks == nil && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(5))
                cueBlocks = try audio.finishCue(expected: expected, after: accepted)
            }
            try #require(cueBlocks != nil, "The headphone signal did not settle during the cue capture.")
        }

        func check(
            load: Int, start: Double, commit: Double, end: Double, refreshes: [ReplayRefresh], actual: Bool,
            stages: [NativeLoadStage], queue: ReplayMainQueue?
        ) throws {
            let handled = try #require(handled)
            let returned = try #require(returned)
            let firstRead = try #require(firstRead)
            let observed = try #require(observed)
            #expect(actual == expected)
            #expect(start <= due && due <= handled && handled <= returned)
            #expect(handled <= firstRead && firstRead <= observed)
            try reportDispatch(load: load, returned: returned, observed: observed)
            let request = try #require(stages.first { $0.name == "loadRequested" })
            let transport = try #require(stages.first { $0.name == "transportRequested" })
            #expect(request.mainThread && transport.mainThread)
            if let anchor {
                let armedAt = try #require(armedAt)
                let anchorTime = anchor.stage == .transportCommitted ? commit : request.uptimeSeconds
                #expect(due == anchorTime + Double(anchor.offsetMS) / 1000)
                #expect(anchorTime <= armedAt && armedAt <= handled)
                let name = anchor.stage == .transportCommitted ? "commit" : "deck"
                let lag = anchor.stage == .transportCommitted ? "armedAfterCommitMS" : "armedAfterRequestMS"
                print("Mac cue \(name) anchor load=\(load) targetMS=\(anchor.offsetMS) "
                    + "\(lag)=\((armedAt - anchorTime) * 1000)")
            }
            print("Mac cue phases load=\(load) callMS=\((returned - handled) * 1000) "
                + "readMS=\((firstRead - due) * 1000) changeMS=\((observed - firstRead) * 1000) "
                + "requestMS=\((request.uptimeSeconds - start) * 1000) "
                + "transportMS=\((transport.uptimeSeconds - start) * 1000)")
            if let number = timing.refreshNumber {
                try #require(refreshes.count >= number)
                let target = refreshes[number - 1]
                #expect(due >= target.time && observed <= end)
                print("Mac cue target load=\(load) refresh=\(number) dueAfterStartMS=\((due - target.time) * 1000) "
                    + "observerMS=\((observed - handled) * 1000)")
            } else if timing == .commitWindow {
                #expect(due < end)
                print("Mac cue commit window load=\(load) dueAfterCommitMS=\((due - commit) * 1000) "
                    + "handlerAfterCommitMS=\((handled - commit) * 1000) "
                    + "observerAfterCommitMS=\((observed - commit) * 1000) afterWrites=\(observed > end)")
            } else {
                #expect(due < commit && handled < commit)
            }
            print("Mac cue load=\(load) dueMS=\((due - start) * 1000) "
                + "handlingMS=\((handled - due) * 1000) responseMS=\((observed - due) * 1000) "
                + "beforeCommit=\(observed <= commit)")
            queue?.reportCueInterval(load: load, start: start, end: end, due: due, handled: handled)
            if (timing == .commitWindow || audio != nil), replayProfileLog.signpostsEnabled {
                let marker = ProcessInfo.processInfo.systemUptime
                os_signpost(.event, log: replayProfileLog, name: "Mix replay cue window",
                            "load=%{public}d startAgoNS=%{public}lld commitAgoNS=%{public}lld dueAgoNS=%{public}lld handledAgoNS=%{public}lld observerAgoNS=%{public}lld",
                            Int32(load), Int64((marker - start) * 1e9), Int64((marker - commit) * 1e9),
                            Int64((marker - due) * 1e9), Int64((marker - handled) * 1e9), Int64((marker - observed) * 1e9))
            }
        }
    }

    @MainActor private struct ReplayCueReadback: View {
        let mixer: MixerControlDisplay
        let probe: ReplayCueProbe

        var body: some View {
            let cue = mixer.cue
            let _ = probe.read(cue)
            Color.clear.allowsHitTesting(false).onChange(of: cue) { _, value in probe.changed(value) }
        }
    }

    // The offscreen window has no display link. Measure main queue service separately from presentation.
    @MainActor private final class ReplayMainQueue {
        private var ticks: [Double] = []
        private var callbacks: [ReplayLayoutSample] = []
        private let timer = DispatchSource.makeTimerSource(queue: .main)
        var selection: ReplayLayoutSample?
        var writesCompleted: ReplayLayoutSample?
        var mounted: ReplayLayoutSample?
        var renderStart: ReplayLayoutSample?
        var renderEnd: ReplayLayoutSample?
        private var firstTick: ReplayLayoutSample?

        init(measureRefreshes: Bool) {
            ticks.reserveCapacity(64)
            if measureRefreshes { callbacks.reserveCapacity(64) }
            timer.schedule(deadline: .now() + .milliseconds(8), repeating: .milliseconds(8), leeway: .milliseconds(1))
            timer.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if self.firstTick == nil || measureRefreshes {
                        let sample = ReplayLayoutSample()
                        self.ticks.append(sample.uptimeSeconds)
                        if self.firstTick == nil { self.firstTick = sample }
                        if measureRefreshes { self.callbacks.append(sample) }
                    } else {
                        self.ticks.append(ProcessInfo.processInfo.systemUptime)
                    }
                }
            }
            timer.resume()
        }

        func report(_ refresh: ReplayRefresh, start: Double, load: Int) {
            var line = "Mac playback tick load=\(load) atMS=\((refresh.time - start) * 1000) "
                + refresh.returned.interval(since: refresh.before, name: "refresh")
            line += " hadHeader=\(refresh.hadHeader) hasHeader=\(refresh.hasHeader)"
            if let layout = refresh.layout {
                line += " " + layout.interval(since: refresh.returned, name: "layout")
            }
            if let callback = callbacks.first(where: { $0.uptime >= refresh.returned.uptime }) {
                line += " " + callback.interval(since: refresh.returned, name: "toCallback")
            }
            print(line)
        }

        static func longestInterval(
            ticks: [Double], start: Double, end: Double, endingAfter: Double
        ) -> (from: Double, gap: Double, count: Int, firstTick: Int?, lastTick: Int?) {
            // Keep the original sample indices even if a tick falls outside the load.
            let indices = ticks.indices.filter { ticks[$0] > start && ticks[$0] < end }
            let times = [start] + indices.map { ticks[$0] } + [end]
            var worst = (from: start, gap: 0.0, first: Int?.none, last: Int?.none)
            for index in 0...indices.count {
                let from = times[index], to = times[index + 1]
                guard to > endingAfter, to - from > worst.gap else { continue }
                worst = (from, to - from, index == 0 ? nil : indices[index - 1],
                         index == indices.count ? nil : indices[index])
            }
            return (worst.from, worst.gap, indices.count, worst.first, worst.last)
        }

        static func interval(
            containing timestamp: Double, ticks: [Double], start: Double, end: Double
        ) -> (from: Double, to: Double)? {
            guard start <= timestamp, timestamp < end else { return nil }
            let from = ticks.last { start < $0 && $0 <= timestamp } ?? start
            let to = ticks.first { timestamp < $0 && $0 < end } ?? end
            return (from, to)
        }

        /**
         * Reports the timer interval at the cue deadline, independent of the longest load gap.
         */
        func reportCueInterval(load: Int, start: Double, end: Double, due: Double, handled: Double) {
            guard let interval = Self.interval(containing: due, ticks: ticks, start: start, end: end) else { return }
            print("Mac cue queue interval load=\(load) atMS=\((interval.from - start) * 1000) "
                + "gapMS=\((interval.to - interval.from) * 1000) "
                + "handlerInInterval=\(handled < interval.to) fromSelection=\(interval.from == start) toWrites=\(interval.to == end)")
        }

        /**
         * Reports queue intervals that end before the provider returns, with the unfinished interval separate.
         */
        func reportSourceWait(load: Int, start: Double, stages: [NativeLoadStage], delayMS: Int) throws {
            let requested = try #require(stages.first { $0.name == "providerRequested" })
            let resolved = try #require(stages.first { $0.name == "sourceResolved" })
            let mounted = try #require(stages.first { $0.name == "pendingMounted" })
            let resolution = resolved.uptimeSeconds
            #expect(!requested.mainThread && !resolved.mainThread)
            #expect(resolution - requested.uptimeSeconds >= Double(delayMS) / 1000)
            let times = [start] + ticks.filter { $0 > start && $0 <= resolution }
            let intervals = zip(times, times.dropFirst())
            let gap = intervals.map { $1 - $0 }.max() ?? 0
            let afterMount = intervals.filter { $0.0 >= mounted.uptimeSeconds }.map { $1 - $0 }.max()
            let tail = resolution - (times.last ?? start)
            print("Mac source wait load=\(load) requestMS=\((requested.uptimeSeconds - start) * 1000) "
                + "resolvedMS=\((resolution - start) * 1000) mountMS=\((mounted.uptimeSeconds - start) * 1000) "
                + "callbacks=\(times.count - 1) gapMS=\(gap * 1000) tailMS=\(tail * 1000) "
                + "gapAfterMountMS=\((afterMount ?? 0) * 1000)")
            if replayProfileLog.signpostsEnabled, let callback = times.dropFirst().first, let renderEnd {
                let observed = ProcessInfo.processInfo.systemUptime
                os_signpost(.event, log: replayProfileLog, name: "Mix replay held source",
                            "load=%{public}d startAgoNS=%{public}lld requestAgoNS=%{public}lld mountAgoNS=%{public}lld callbackAgoNS=%{public}lld sourceAgoNS=%{public}lld renderEndAgoNS=%{public}lld",
                            Int32(load), Int64((observed - start) * 1e9),
                            Int64((observed - requested.uptimeSeconds) * 1e9),
                            Int64((observed - mounted.uptimeSeconds) * 1e9), Int64((observed - callback) * 1e9),
                            Int64((observed - resolution) * 1e9), Int64(observed * 1e9) - Int64(renderEnd.uptime))
            }
        }

        func finish(from start: Double, commit: Double, writesFinished: Double, load: Int) {
            timer.cancel()
            if let mounted, let renderStart, let renderEnd, let firstTick {
                print("Mac first callback load=\(load) "
                    + renderStart.interval(since: mounted, name: "checks") + " "
                    + renderEnd.interval(since: renderStart, name: "render") + " "
                    + firstTick.interval(since: renderEnd, name: "dispatch"))
            }
            if let selection, let firstTick {
                let afterLayout = mounted.map { " " + firstTick.interval(since: $0, name: "afterLayout") } ?? ""
                print("Mac callback after selection load=\(load) "
                    + firstTick.interval(since: selection, name: "total") + afterLayout)
            }
            let worst = Self.longestInterval(ticks: ticks, start: start, end: commit, endingAfter: start)
            print("Mac main queue load=\(load) callbacks=\(worst.count) "
                + "gapMS=\(worst.gap * 1000) atMS=\((worst.from - start) * 1000)")
            // Transport commit is not a timer tick. Keep any interval that spans it intact.
            let later = Self.longestInterval(ticks: ticks, start: start, end: writesFinished, endingAfter: commit)
            print("Mac queue through writes load=\(load) durationMS=\((writesFinished - start) * 1000) "
                + "gapMS=\(later.gap * 1000) atMS=\((later.from - start) * 1000)")
            if let selection, let writesCompleted {
                guard callbacks.count == ticks.count else {
                    Issue.record("The callback count differs from the CPU sample count.")
                    return
                }
                // Only the full interval has measured endpoints. Commit can split a callback interval.
                let full = Self.longestInterval(ticks: ticks, start: start, end: writesFinished, endingAfter: start)
                let first = full.firstTick.map { callbacks[$0] } ?? selection
                let last = full.lastTick.map { callbacks[$0] } ?? writesCompleted
                #expect(abs(full.gap - max(worst.gap, later.gap)) < 1e-9)
                print("Mac longest interval load=\(load) atMS=\((full.from - start) * 1000) gapMS=\(full.gap * 1000) "
                    + "fromSelection=\(full.firstTick == nil) toWrites=\(full.lastTick == nil) "
                    + last.interval(since: first, name: "sample"))
            }
        }

        func finishBrowsing(
            from start: Double, end: Double, samples: (start: ReplayLayoutSample, end: ReplayLayoutSample)?
        ) -> Range<Double> {
            timer.cancel()
            let worst = Self.longestInterval(ticks: ticks, start: start, end: end, endingAfter: start)
            print("Mac catalogue queue ms=\((end - start) * 1000) callbacks=\(worst.count) gapMS=\(worst.gap * 1000)")
            if let samples {
                let first = worst.firstTick.map { callbacks[$0] } ?? samples.start
                let last = worst.lastTick.map { callbacks[$0] } ?? samples.end
                print("Mac catalogue queue interval start=\(first.uptimeSeconds) end=\(last.uptimeSeconds) "
                    + last.interval(since: first, name: "sample")
                    + " processCPU=\(Double(last.process - first.process) / 1e6)")
                return first.uptimeSeconds..<last.uptimeSeconds
            }
            return worst.from..<(worst.from + worst.gap)
        }
    }

    @MainActor private final class ReplayClosedCatalogue {
        enum Mode: String { case control, paused }
        private let mode: Mode
        #if DEBUG
            private var starts: [UInt64: Int] = [:]
            private var publications: [UInt64: Int] = [:]
        #endif

        init?(environment: [String: String]) throws {
            guard let mode = environment["TDJ_MIX_REPLAY_CLOSED_CATALOGUE"] else { return nil }
            self.mode = try #require(Mode(rawValue: mode))
            #if !DEBUG
                try #require(self.mode == .paused, "Use a debug build to replay the original catalogue request path.")
            #endif
        }

        #if DEBUG
            func begin() {
                LibrarySongRequest.replayKeepsClosedRequests = mode == .control
                LibrarySongRequest.replayEvent = { [weak self] request, event in
                    switch event {
                    case .started: self?.starts[request.catalogueVersion, default: 0] += 1
                    case .published: self?.publications[request.catalogueVersion, default: 0] += 1
                    }
                }
            }

            func end() {
                LibrarySongRequest.replayEvent = nil
                LibrarySongRequest.replayKeepsClosedRequests = false
            }
        #endif

        func refresh(_ model: ReplicaModel) throws -> UInt64 {
            try #require(!model.browserVisible)
            let previous = model.musicLibraryCatalogVersion
            model.musicLibraryCatalog = try #require(model.musicLibraryCatalog)
            try #require(model.musicLibraryCatalogVersion != previous)
            return model.musicLibraryCatalogVersion
        }

        #if DEBUG
            func checkClosed(revision: UInt64, load: Int) {
                let expected = mode == .control ? 1 : 0
                #expect(starts[revision, default: 0] == expected)
                #expect(publications[revision, default: 0] == expected)
                print("Mac closed catalogue load=\(load) mode=\(mode.rawValue) revision=\(revision) "
                    + "started=\(starts[revision, default: 0]) published=\(publications[revision, default: 0])")
            }

            func checkReopened(revision: UInt64, load: Int) async throws {
                let deadline = ContinuousClock.now + .seconds(2)
                while publications[revision, default: 0] == 0, ContinuousClock.now < deadline {
                    try await Task.sleep(for: .milliseconds(10))
                }
                #expect(starts[revision, default: 0] == 1)
                #expect(publications[revision, default: 0] == 1)
                print("Mac reopened catalogue load=\(load) mode=\(mode.rawValue) revision=\(revision) "
                    + "started=\(starts[revision, default: 0]) published=\(publications[revision, default: 0])")
            }
        #endif
    }

    @MainActor private final class ReplayCatalogueBrowse {
        enum Mode: String { case stationary, scroll }
        enum RowRendering: String { case inline, retained }

        private struct Step {
            let page: Int
            let before: ReplayLayoutSample
            let scrolled: ReplayLayoutSample
            let laidOut: ReplayLayoutSample
        }

        private let mode: Mode
        private let pages: Int
        private let stepIntervalMS: Int?
        private let rowRendering: RowRendering?
        private let tracesCadence: Bool
        private var phases: [(name: String, load: Int?, stamp: Double)] = []
        #if DEBUG
            private var rows: Set<String> = []
            private var reads = 0
            private var rowBuilds = 0
        #endif

        init?(environment: [String: String]) throws {
            guard let mode = environment["TDJ_MIX_REPLAY_BROWSE"] else { return nil }
            self.mode = try #require(Mode(rawValue: mode))
            pages = try #require(Int(environment["TDJ_MIX_REPLAY_BROWSE_PAGES"] ?? "256"))
            try #require((1...2_000).contains(pages))
            if let interval = environment["TDJ_MIX_REPLAY_BROWSE_STEP_MS"] {
                let milliseconds = try #require(Int(interval))
                try #require((16...100).contains(milliseconds))
                stepIntervalMS = milliseconds
            } else {
                stepIntervalMS = nil
            }
            rowRendering = try environment["TDJ_MIX_REPLAY_ROW_RENDERING"].map {
                try #require(RowRendering(rawValue: $0))
            }
            tracesCadence = environment["TDJ_MIX_REPLAY_CATALOGUE_TIMELINE"] == "1"
            #if !DEBUG
                try #require(rowRendering != .inline, "Use a debug build to replay inline song rows.")
            #endif
        }

        func markTimeline(_ name: String, load: Int? = nil, at stamp: Double? = nil) {
            guard tracesCadence else { return }
            phases.append((name, load, stamp ?? ProcessInfo.processInfo.systemUptime))
        }

        func reportTimeline(displayTicks: [Double]) {
            for phase in phases {
                let load = phase.load.map(String.init) ?? "none"
                print("Mac replay timeline phase=\(phase.name) load=\(load) at=\(phase.stamp)")
            }
            guard let firstTick = displayTicks.first, let lastTick = displayTicks.last else { return }
            let byLoad = Dictionary(grouping: phases.compactMap { phase in
                phase.load.map { ($0, phase.name, phase.stamp) }
            }, by: { $0.0 })
            var tickIndex = 0
            for load in byLoad.keys.sorted() {
                let stamps = Dictionary(uniqueKeysWithValues: (byLoad[load] ?? []).map { ($0.1, $0.2) })
                for (name, start, end) in [
                    ("browserPosition", "browserPositionStarted", "browserPositionLaidOut"),
                    ("selectionToCommit", "selection", "transportCommitted"),
                    ("commitToWrites", "transportCommitted", "writesFinished"),
                ] {
                    guard let from = stamps[start], let to = stamps[end], from < to else { continue }
                    while tickIndex + 1 < displayTicks.count && displayTicks[tickIndex + 1] <= from {
                        tickIndex += 1
                    }
                    let first = tickIndex
                    while tickIndex + 1 < displayTicks.count && displayTicks[tickIndex + 1] < to {
                        tickIndex += 1
                    }
                    let last = min(tickIndex + 1, displayTicks.count - 1)
                    let window = from..<to
                    let covered = firstTick <= from && to <= lastTick
                    guard let gap = ReplayCadenceGap.longestWithin(window, in: displayTicks[first...last]) else {
                        print("Mac display phase load=\(load) phase=\(name) covered=\(covered) intervals=0")
                        continue
                    }
                    print("Mac display phase load=\(load) phase=\(name) covered=\(covered) "
                        + "windowStart=\(from) windowEnd=\(to) start=\(gap.start) end=\(gap.end) "
                        + "gapMS=\(gap.seconds * 1000) overlapMS=\(gap.overlap(with: window) * 1000)")
                }
            }
        }

        #if DEBUG
            func begin() {
                LibraryRowBackground.replayRead = { [weak self] id in
                    self?.reads += 1
                    self?.rows.insert(id)
                }
                if let rowRendering {
                    BrowserView.replayBuildsRowsInline = rowRendering == .inline
                    BrowserView.replaySongRowRead = { [weak self] _ in self?.rowBuilds += 1 }
                }
            }

            func end() {
                LibraryRowBackground.replayRead = nil
                BrowserView.replayBuildsRowsInline = false
                BrowserView.replaySongRowRead = nil
            }

            func beginLoad() { rowBuilds = 0 }

            func reportLoad(_ load: Int) {
                if let rowRendering {
                    print("Mac song row builds load=\(load) rendering=\(rowRendering.rawValue) count=\(rowBuilds)")
                }
            }

            func report(_ phase: String) {
                print("Mac catalogue rows phase=\(phase) mode=\(mode.rawValue) reads=\(reads) unique=\(rows.count)")
                rows.removeAll(keepingCapacity: true)
                reads = 0
            }
        #endif

        func run(
            window: NSWindow, playback: PlaybackController, rendersOnMainActor: Bool,
            audio: ClockedPeerReplay?, waveform: ReplayWaveformFrames?
        ) async throws {
            let host = try #require(window.contentView)
            let scroll = try await catalogueScroll(in: host)
            let clip = scroll.contentView
            let original = clip.bounds.origin
            let page = clip.bounds.height * 0.8
            let height = try #require(scroll.documentView?.bounds.height)
            let end = max(original.y, height - clip.bounds.height)
            let first = try #require(playback.core.snapshot()?.b)
            let footprint = try Self.footprint()
            let monitor = ReplayMainQueue(measureRefreshes: tracesCadence)
            if tracesCadence {
                try #require(audio != nil && waveform != nil)
                audio?.beginCatalogue()
                waveform?.beginCatalogue()
            }
            var steps: [Step] = []
            if tracesCadence { steps.reserveCapacity(pages) }
            let firstSample = tracesCadence ? ReplayLayoutSample() : nil
            let started = firstSample?.uptimeSeconds ?? ProcessInfo.processInfo.systemUptime
            let stepStart = ContinuousClock.now
            #if DEBUG
                let initialRows = rows.count
            #endif
            for index in 1...pages {
                let before = tracesCadence ? ReplayLayoutSample() : nil
                if mode == .scroll {
                    let y = min(end, original.y + Double(index) * page)
                    clip.scroll(to: CGPoint(x: original.x, y: y))
                    scroll.reflectScrolledClipView(clip)
                }
                let scrolled = tracesCadence ? ReplayLayoutSample() : nil
                host.layoutSubtreeIfNeeded()
                if let before, let scrolled {
                    steps.append(.init(page: index, before: before, scrolled: scrolled, laidOut: .init()))
                }
                if rendersOnMainActor { _ = playback.core.renderOffline(frames: 512) }
                if let stepIntervalMS {
                    try await ContinuousClock().sleep(until: stepStart + .milliseconds(index * stepIntervalMS))
                } else {
                    try await Task.sleep(for: .milliseconds(16))
                }
            }
            let lastSample = tracesCadence ? ReplayLayoutSample() : nil
            let endOfWalk = lastSample?.uptimeSeconds ?? ProcessInfo.processInfo.systemUptime
            let queueGap: Range<Double>
            if let firstSample, let lastSample {
                queueGap = monitor.finishBrowsing(from: started, end: endOfWalk, samples: (firstSample, lastSample))
            } else {
                queueGap = monitor.finishBrowsing(from: started, end: endOfWalk, samples: nil)
            }
            let reached = clip.bounds.minY
            markTimeline("returnStarted")
            if mode == .scroll {
                #expect(reached > original.y)
                #if DEBUG
                    #expect(rows.count > initialRows)
                #endif
                clip.scroll(to: original)
                scroll.reflectScrolledClipView(clip)
                host.layoutSubtreeIfNeeded()
            }
            markTimeline("returnLaidOut")
            try await Task.sleep(for: .milliseconds(350))
            markTimeline("returnSettled")
            if tracesCadence {
                let renderTicks = try #require(audio?.finishCatalogue())
                let displayTicks = try #require(waveform?.finishCatalogue())
                try reportCadence(browse: started..<endOfWalk, queueGap: queueGap, steps: steps,
                                  render: renderTicks, display: displayTicks)
            }
            let last = try #require(playback.core.snapshot()?.b)
            #expect(last.generation == first.generation && last.phase == .playing && last.loopEnabled)
            #expect(abs(clip.bounds.minY - original.y) < 1)
            print("Mac catalogue walk mode=\(mode.rawValue) pages=\(pages) viewport=\(clip.bounds.height) "
                + "height=\(height) initialY=\(original.y) reachedY=\(reached) finalY=\(clip.bounds.minY) "
                + "footprintBefore=\(footprint) footprintAfter=\(try Self.footprint())")
            #if DEBUG
                report("browse")
            #endif
        }

        private func reportCadence(
            browse: Range<Double>, queueGap: Range<Double>, steps: [Step], render: [Double], display: [Double]
        ) throws {
            print("Mac catalogue timeline start=\(browse.lowerBound) end=\(browse.upperBound)")
            for (clock, ticks) in [("render", render), ("display", display)] {
                let worst = try #require(ReplayCadenceGap.longest(in: ticks, overlapping: browse))
                let overlap = ReplayCadenceGap.longest(in: ticks, overlapping: queueGap)
                let count = zip(ticks, ticks.dropFirst()).filter { start, end in
                    start < browse.upperBound && browse.lowerBound < end
                }.count
                print("Mac catalogue cadence clock=\(clock) intervals=\(count) "
                    + "start=\(worst.start) end=\(worst.end) gapMS=\(worst.seconds * 1000) "
                    + "overlappingQueueGapMS=\((overlap?.seconds ?? 0) * 1000)")
            }
            let overlapping = steps.filter {
                $0.before.uptimeSeconds < queueGap.upperBound && queueGap.lowerBound < $0.laidOut.uptimeSeconds
            }
            for (window, candidates) in [("all", steps), ("queue", overlapping)] {
                print("Mac catalogue step window=\(window) count=\(candidates.count)")
                guard let worst = candidates.max(by: {
                    $0.laidOut.uptime - $0.before.uptime < $1.laidOut.uptime - $1.before.uptime
                }) else { continue }
                print("Mac catalogue step window=\(window) page=\(worst.page) start=\(worst.before.uptimeSeconds) "
                    + "end=\(worst.laidOut.uptimeSeconds) " + worst.scrolled.interval(since: worst.before, name: "scroll")
                    + " " + worst.laidOut.interval(since: worst.scrolled, name: "layout"))
            }
        }

        private func catalogueScroll(in host: NSView) async throws -> NSScrollView {
            func find(in view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView, let height = scroll.documentView?.bounds.height,
                    height >= 1_000 * LibraryBrowserRowWindow.rowHeight, scroll.contentView.bounds.height > 0
                {
                    return scroll
                }
                return view.subviews.lazy.compactMap(find).first
            }
            for _ in 0..<40 {
                host.layoutSubtreeIfNeeded()
                if let scroll = find(in: host) { return scroll }
                try await Task.sleep(for: .milliseconds(50))
            }
            return try #require(find(in: host), "The full Music catalogue must be mounted before the replay.")
        }

        private static func footprint() throws -> UInt64 {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
            let code = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                }
            }
            try #require(code == KERN_SUCCESS)
            return info.phys_footprint
        }
    }

    @Test @MainActor func replayKeepsTheFullIntervalAcrossTransportCommit() {
        let ticks = [1.0, 14, 19, 27, 28, 50]
        let early = ReplayMainQueue.longestInterval(ticks: ticks, start: 4, end: 24, endingAfter: 4)
        #expect(early.from == 4 && early.gap == 10 && early.count == 2)
        #expect(early.firstTick == nil && early.lastTick == 1)
        let later = ReplayMainQueue.longestInterval(ticks: ticks, start: 4, end: 32, endingAfter: 24)
        #expect(later.from == 19 && later.gap == 8 && later.count == 4)
        #expect(later.firstTick == 2 && later.lastTick == 3)
        let final = ReplayMainQueue.longestInterval(ticks: [], start: 4, end: 32, endingAfter: 24)
        #expect(final.from == 4 && final.gap == 28 && final.count == 0)
        #expect(final.firstTick == nil && final.lastTick == nil)
        let tail = ReplayMainQueue.longestInterval(ticks: ticks, start: 14, end: 49, endingAfter: 14)
        #expect(tail.firstTick == 4 && tail.lastTick == nil && tail.gap == 21)
    }

    @Test @MainActor func replayCueUsesItsOwnQueueInterval() throws {
        let ticks = [1.0, 14, 19, 27, 28, 50]
        let cue = try #require(ReplayMainQueue.interval(containing: 24, ticks: ticks, start: 4, end: 32))
        #expect(cue.from == 19 && cue.to == 27)
        let first = try #require(ReplayMainQueue.interval(containing: 4, ticks: ticks, start: 4, end: 32))
        #expect(first.from == 4 && first.to == 14)
        let last = try #require(ReplayMainQueue.interval(containing: 28, ticks: ticks, start: 4, end: 32))
        #expect(last.from == 28 && last.to == 32)
        #expect(ReplayMainQueue.interval(containing: 32, ticks: ticks, start: 4, end: 32) == nil)
    }

    @MainActor private final class ReplayWaveformFrames {
        enum Mode: String { case stationary, scrolling }

        let mode: Mode
        let frames = PerformanceDisplayFrames()
        private let tracesCadence: Bool
        private var timer: Timer?
        private var catalogueFirstTick: Int?
        private(set) var cadenceTicks: [Double] = []
        private var previousTick: Double?
        private var longestGap: ReplayCadenceGap?

        init?(environment: [String: String]) throws {
            guard let value = environment["TDJ_MIX_REPLAY_WAVEFORM_RENDERER"] else { return nil }
            mode = try #require(Mode(rawValue: value))
            tracesCadence = environment["TDJ_MIX_REPLAY_CATALOGUE_TIMELINE"] == "1"
        }

        func start(model: ReplicaModel, playback: PlaybackSnapshot) {
            model.performanceDisplayFrames = frames
            frames.observePlayback(playback)
            let interval = 1.0 / 120
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let now = CACurrentMediaTime()
                    if self.tracesCadence {
                        let stamp = ProcessInfo.processInfo.systemUptime
                        if let previous = self.previousTick, stamp - previous > (self.longestGap?.seconds ?? 0) {
                            self.longestGap = .init(start: previous, end: stamp)
                        }
                        self.previousTick = stamp
                        self.cadenceTicks.append(stamp)
                    }
                    self.frames.deliverFrame(at: now + interval, deliveredAt: now)
                }
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
            print("Mac replay waveform renderer=\(mode.rawValue) frameTargetHz=120")
        }

        func stop() {
            guard timer != nil else { return }
            timer?.invalidate()
            timer = nil
            if let longestGap {
                print("Mac display clock longest gap start=\(longestGap.start) end=\(longestGap.end) gapMS=\(longestGap.seconds * 1000)")
            }
        }

        func beginCatalogue() { catalogueFirstTick = max(0, cadenceTicks.count - 1) }

        func finishCatalogue() -> [Double] {
            guard let first = catalogueFirstTick else { return [] }
            catalogueFirstTick = nil
            return Array(cadenceTicks[first...])
        }

        func preparedRasterCount(in view: NSView) -> Int {
            if let surface = view as? WaveformRasterSurface.Surface {
                return surface.raster.root.sublayers?.contains { $0.contents != nil } == true ? 1 : 0
            }
            return view.subviews.reduce(0) { $0 + preparedRasterCount(in: $1) }
        }
    }

    @MainActor private func checkReplayContactsBeforeWaveformAcceptance(
        model: ReplicaModel, outgoing: DeckPlaybackSnapshot
    ) async throws {
        let playback = model.playback
        let before = try #require(playback.core.snapshot()?.a)
        try #require(before.generation == outgoing.generation && before.phase == .ready)
        try #require(model.unacceptedLoadFrame(.a) == 0)
        try #require(model.pendingNativeSelection[.a] == nil && model.pendingNativeWaveforms[.a] == nil)
        let track = try #require(model.waveformTrack(.a))
        let detail = WaveformGestureSession()
        let overview = StripeGestureSession()
        let point = SurfacePoint(id: 1, x: 0.75, y: 0.5)
        for event in [SurfaceEvent(phase: .began, points: [point], ending: []),
                      SurfaceEvent(phase: .ended, points: [point], ending: [1])] {
            detail.handle(event, model: model, deck: .a, span: track.analysis.sampleRate * 4)
            overview.handle(event, model: model, deck: .a, visibleSeconds: 4, width: 400, height: 40) { _ in }
            try #require(model.viewport[.a] == 0 && !model.previewing.contains(.a))
        }
        await playback.flushSourcePreparations()
        try #require(playback.core.snapshot()?.a.sourceFrame == outgoing.sourceFrame)
        print("Mac waveform handoff contacts detail=true overview=true outgoingFramePreserved=true")
    }

    @MainActor private func makeReplayWindow(
        model: ReplicaModel, library: WorkspaceLibrary, cue: ReplayCueProbe?, layoutProbe: ReplayHostLayoutProbe?,
        waveform: ReplayWaveformFrames.Mode? = nil
    ) throws -> NSWindow {
        let size = CGSize(width: 1112, height: 774)
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        var view = ReplicaView(model: model, workspaceLibrary: library)
        view.usesTabletPanelPolicy = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_TABLET"] == "1"
        try #require(model.controlDisplay[.b].phase.active)
        print("Replay tablet panel policy=\(view.usesTabletPanelPolicy)")
        print("Replay tablet Load spring=\(LoadSlider.replaysTabletSpring)")
        let root = view.frame(width: size.width, height: size.height)
        @ViewBuilder func content<Content: View>(_ view: Content) -> some View {
            if let waveform {
                view.environment(\.replayScrollingWaveforms, waveform == .scrolling)
            } else {
                view
            }
        }
        func makeHost<Content: View>(_ content: Content) -> NSView {
            guard let layoutProbe else { return NSHostingView(rootView: content) }
            let host = ReplayLayoutHost(rootView: content)
            host.probe = layoutProbe
            return host
        }
        let host: NSView
        if let cue {
            let observed = content(root.overlay {
                ReplayCueReadback(mixer: model.controlDisplay[.b].mixer, probe: cue)
            })
            if cue.route != nil {
                let settings = try #require(UserDefaults(suiteName: "local.generikdj.replay.\(UUID().uuidString)"))
                settings.register(defaults: [DeckToolSettings.headphoneButton: true])
                host = makeHost(observed.defaultAppStorage(settings))
            } else {
                host = makeHost(observed)
            }
        } else {
            host = makeHost(content(root))
        }
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        return window
    }
#endif

private enum ReplayLibraryCommand: Int, CaseIterable {
    case detailSelected, savedClear, savedSelected, detailClear

    var detail: Bool { self == .detailSelected || self == .detailClear }
    var highlight: Bool { self == .detailSelected || self == .savedSelected }

    // In 16 loads, each command follows each other command once within a group of four.
    static func ordered(pass: Int, start: Int) -> Self {
        let order = [0, 1, 3, 2]
        return allCases[(start + pass / 4 + order[pass % 4]) % 4]
    }
}

private enum ReplayBrowserStart: String {
    case expanded, partial, closed

    #if os(macOS)
        @MainActor func setPosition(model: ReplicaModel, library: WorkspaceLibrary, partialHeight: Double? = nil) throws {
            switch self {
            case .expanded: break
            case .partial:
                let panel = library.panel
                try #require(panel.maximumExtent > 0 && panel.extent == panel.maximumExtent)
                let target = partialHeight ?? panel.maximumExtent / 2
                try #require(target > 0 && target < panel.maximumExtent)
                library.panel.adjust(by: target - panel.extent)
            case .closed: model.browserVisible = false
            }
        }

        @MainActor func checkPosition(
            model: ReplicaModel, library: WorkspaceLibrary, load: Int, partialHeight: Double? = nil
        ) throws {
            let panel = library.panel
            let extent = panel.extent
            let available = panel.maximumExtent
            try #require(available > 0 && !panel.isDragging)
            try #require(model.browserVisible == (self != .closed))
            switch self {
            case .expanded: try #require(extent == available && panel.acceptsContentInput)
            case .partial: try #require(extent == (partialHeight ?? available / 2) && panel.acceptsContentInput)
            case .closed: try #require(panel.isAtClosedStop)
            }
            print("Replay browser load=\(load) state=\(rawValue)")
            print("Replay workspace load=\(load) browserHeight=\(extent) deckHeight=\(available - extent)")
        }
    #endif
}

#if os(macOS)
    private struct ReplayMainPause {
        let started: Double
        let released: Double
        let frames: UInt64
        let maxRenderGapMS: Double
    }

    /**
     * Holds the main actor while a separate worker renders and compares the peer loop at the audio clock rate.
     */
    @MainActor private func pauseReplayMainActor(
        milliseconds: Int, blockFrames: Int, trial: SampleTransport, control: SampleTransport
    ) throws -> ReplayMainPause {
        let started = ProcessInfo.processInfo.systemUptime
        guard milliseconds > 0 else {
            return ReplayMainPause(started: started, released: started, frames: 0, maxRenderGapMS: 0)
        }
        let complete = DispatchSemaphore(value: 0)
        let result = OSAllocatedUnfairLock(initialState: (matchedFrames: UInt64(0), maxRenderGap: 0.0, hasSignal: false))
        let interval = Double(blockFrames) / trial.sampleRate
        let blocks = Int(ceil(Double(milliseconds) / (1000 * interval)))
        DispatchQueue.global(qos: .userInitiated).async {
            defer { complete.signal() }
            var previous = started
            var matchedFrames: UInt64 = 0
            var maxRenderGap = 0.0
            var hasSignal = false
            for block in 0..<blocks {
                let remaining = started + Double(block) * interval - ProcessInfo.processInfo.systemUptime
                if remaining > 0 { Thread.sleep(forTimeInterval: remaining) }
                let time = ProcessInfo.processInfo.systemUptime
                maxRenderGap = max(maxRenderGap, time - previous)
                previous = time
                let actual = trial.renderBusesOffline(frames: blockFrames)
                let expected = control.renderBusesOffline(frames: blockFrames)
                guard actual.left == expected.left, actual.right == expected.right,
                    actual.cueLeft.allSatisfy({ abs($0) < 0.0001 }), actual.cueRight.allSatisfy({ abs($0) < 0.0001 })
                else { break }
                if !hasSignal { hasSignal = actual.left.contains { $0 != 0 } }
                matchedFrames += UInt64(blockFrames)
            }
            result.withLock { [matchedFrames, maxRenderGap, hasSignal] in
                $0 = (matchedFrames, maxRenderGap, hasSignal)
            }
        }
        try #require(complete.wait(timeout: .now() + .milliseconds(milliseconds + 3000)) == .success)
        let measurement = result.withLock { $0 }
        try #require(measurement.matchedFrames == UInt64(blocks * blockFrames) && measurement.hasSignal)
        let remaining = started + Double(milliseconds) / 1000 - ProcessInfo.processInfo.systemUptime
        if remaining > 0 { Thread.sleep(forTimeInterval: remaining) }
        return ReplayMainPause(started: started, released: ProcessInfo.processInfo.systemUptime,
            frames: measurement.matchedFrames, maxRenderGapMS: measurement.maxRenderGap * 1000)
    }

    /// Reads the first incoming headphone signal while an identical control plays the peer loop.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_FIRST_AUDIO"] == "1"))
    @MainActor func retainedMixReachesHeadphonesWhilePeerLoopStaysExact() async throws {
        let environment = ProcessInfo.processInfo.environment
        let traceHandoff = environment["TDJ_MIX_REPLAY_TRACE_HANDOFF"] == "1"
        let verifySavedPreparation = environment["TDJ_MIX_REPLAY_VERIFY_SAVED_PREPARATION"] == "1"
        let verifyMissingSourceRetry = environment["TDJ_MIX_REPLAY_VERIFY_MISSING_SOURCE_RETRY"] == "1"
        if verifyMissingSourceRetry { try #require(verifySavedPreparation) }
        let fixture = try #require(environment["TDJ_MIX_REPLAY_FIXTURE"])
        let sources = try JSONDecoder().decode([ReplaySource].self, from: Data(contentsOf: URL(fileURLWithPath: fixture)))
        let mix = try #require(sources.first { $0.frames > 100_000_000 })
        let peer = try #require(sources.first { $0.frames < 100_000_000 })
        for source in [mix, peer] {
            let opening = try await source.compareOpening()
            try #require(opening.sameLength && opening.sameOpening)
        }
        let delay = try #require(Int(environment["TDJ_MIX_REPLAY_SOURCE_DELAY_MS"] ?? "100"))
        try #require(delay >= 0)
        let registrationWait = try environment["TDJ_MIX_REPLAY_REGISTRATION_WAIT_MS"].map { try #require(Int($0)) }
        if let registrationWait { try #require((0...30_000).contains(registrationWait)) }
        if verifySavedPreparation { try #require(registrationWait == nil) }
        let mainPauseMS = try environment["TDJ_MIX_REPLAY_MAIN_PAUSE_MS"].map { try #require(Int($0)) }
        if let mainPauseMS {
            try #require((0...30_000).contains(mainPauseMS) && registrationWait == nil && delay == 0)
        }
        let browser = try #require(ReplayBrowserStart(rawValue: environment["TDJ_MIX_REPLAY_BROWSER"] ?? "expanded"))
        let retained = URL(fileURLWithPath: try #require(environment["TDJ_MIX_REPLAY_LIBRARY"]), isDirectory: true)
        let registeredID = try #require(environment["TDJ_MIX_REPLAY_REGISTERED"])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try WorkspaceStore(root: root.appendingPathComponent("trial"))
        for name in ["library.json", "Waveforms", "Arrangements"] {
            try FileManager.default.copyItem(at: retained.appendingPathComponent(name),
                                             to: store.root.appendingPathComponent(name))
        }
        let lookups = environment["TDJ_MIX_REPLAY_QUEUED_REPLACEMENTS"] == "1" ? QueuedReplayLookups(file: mix.url) : nil
        if verifyMissingSourceRetry { try #require(lookups == nil) }
        var lookupJobs = lookups?.jobs.stream.makeAsyncIterator()
        let provider = ReplayProvider(sourceWait: delay > 0 ? (.milliseconds(delay), [mix.url]) : nil, queuedLookups: lookups)
        let catalogueFile = retained.appendingPathComponent("catalog.json")
        provider.savedCatalogue = try JSONDecoder().decode(MusicLibraryCatalog.self, from: Data(contentsOf: catalogueFile))
        let retainedItem = try #require(provider.savedCatalogue.items.first { $0.id == registeredID })
        try #require(retainedItem.isOnDevice && retainedItem.assetURL == mix.url)
        let item: MusicLibraryItem
        if registrationWait != nil {
            item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "first-output-registration"),
                title: retainedItem.title, artist: retainedItem.artist, album: retainedItem.album,
                genre: retainedItem.genre, duration: retainedItem.duration, dateAdded: retainedItem.dateAdded,
                assetURL: retainedItem.assetURL, availability: retainedItem.availability)
            let saved = provider.savedCatalogue
            provider.savedCatalogue = .init(items: saved.items + [item], playlists: saved.playlists)
        } else {
            item = retainedItem
        }
        let trial = try ReplicaModel(root: store.root, playback: PlaybackController(offline: true),
                                     musicLibraryProvider: provider, usesIPadRecommendationHistory: true)
        let control = try ReplicaModel(root: root.appendingPathComponent("control"),
                                       playback: PlaybackController(offline: true), musicLibraryProvider: ReplayProvider())
        trial.musicLibraryCatalog = provider.savedCatalogue
        let savedTrack = try #require(trial.preparedTrack(for: retainedItem))
        if registrationWait != nil { try #require(trial.preparedTrack(for: item) == nil) }
        let peerItem = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "reference"),
            title: "Peer", artist: "", duration: Double(peer.frames) / 44100, assetURL: peer.url, availability: .available)
        for model in [trial, control] {
            model.loadNativeMusic(peerItem, deck: .b)
            await model.flushWrites()
            let track = try #require(model.track(.b))
            let trace = try #require(model.performanceHealth.report.nativeLoads.last)
            try #require(trace.audioFingerprint == peer.fingerprint)
            try model.playback.perform(.loop, deck: .b, value: 0, end: track.analysis.sampleRate * 4)
            await model.playback.flushSourcePreparations()
            try model.playback.core.setMixer(.crossfader, value: 1)
            try model.playback.core.setMixer(.monitor, value: 1)
            try model.playback.core.setMixer(.cueBlend, value: 0)
            try model.playback.core.setMixer(.cue, value: 1, deck: .a)
            try model.playback.core.setMixer(.cue, value: 0, deck: .b)
            model.pressPlay(deck: .b)
            await model.flushTransportRequests()
        }
        let frames = 512
        let blockTime = Duration.seconds(Double(frames) / trial.playback.core.sampleRate)
        var peerSignal = false
        func renderPair(_ count: Int) throws -> Int? {
            let actual = trial.playback.core.renderBusesOffline(frames: count)
            let expected = control.playback.core.renderBusesOffline(frames: count)
            try #require(actual.left == expected.left && actual.right == expected.right, "Peer master output differs.")
            if !peerSignal { peerSignal = expected.left.contains { $0 != 0 } || expected.right.contains { $0 != 0 } }
            return actual.cueLeft.indices.first { max(abs(actual.cueLeft[$0]), abs(actual.cueRight[$0])) >= 0.0001 }
        }
        for _ in 0..<32 { try #require(try renderPair(frames) == nil) }
        try #require(peerSignal)
        trial.refreshPlayback()
        let initial = try #require(trial.playback.core.snapshot()?.b)
        try #require(initial.phase == .playing && initial.loopEnabled)
        let library = WorkspaceLibrary()
        let window = try makeReplayWindow(model: trial, library: library, cue: nil, layoutProbe: nil)
        defer { window.contentView = nil }
        let clock = ContinuousClock()
        let display = mainPauseMS.map { _ in PerformanceDisplayFrames() }
        let peerWaveform = display.map { frames in
            let waveform = WaveformDisplayClock()
            waveform.start(on: frames, deck: .b) {
                trial.playback.core.waveformDisplayPosition(deck: .b, generation: initial.generation)
            }
            return waveform
        }
        for pass in 0..<2 {
            trial.showLibrary(fullyExpanded: true)
            window.contentView?.layoutSubtreeIfNeeded()
            try browser.setPosition(model: trial, library: library)
            var lastAudiblePrerollBlock: Int?
            for block in 0..<32 {
                if try renderPair(frames) != nil { lastAudiblePrerollBlock = block }
                try await clock.sleep(for: blockTime)
            }
            // The warm pass can start with the previous deck's stop fade.
            try #require(pass > 0 || lastAudiblePrerollBlock == nil)
            try #require(lastAudiblePrerollBlock.map { $0 < 24 } ?? true, "Headphones did not settle before selection.")
            trial.refreshPlayback()
            try browser.checkPosition(model: trial, library: library, load: pass)
            let before = try #require(trial.playback.core.snapshot()?.a)
            try #require(!before.phase.active)
            let retryBySavedID = verifyMissingSourceRetry && pass == 1
            if retryBySavedID {
                let catalogue = try #require(trial.musicLibraryCatalog)
                let previouslySaved = try #require(trial.preparedTrack(for: item))
                let missingURL = root.appendingPathComponent("missing-download.caf")
                let missing = MusicLibraryItem(
                    source: item.source, title: item.title, artist: item.artist, album: item.album,
                    genre: item.genre, duration: item.duration, dateAdded: item.dateAdded,
                    assetURL: missingURL, availability: .available)
                trial.musicLibraryCatalog = .init(
                    items: catalogue.items.map { $0.id == item.id ? missing : $0 }, playlists: catalogue.playlists)
                defer { trial.musicLibraryCatalog = catalogue }

                trial.load(trackID: savedTrack.id, deck: .a)
                try #require(trial.pendingNativeSelection[.a]?.assetURL == missingURL)
                trial.pressPlay(deck: .a)
                try #require(trial.hasPendingPlay(.a))
                await trial.flushNativeMusicLoads()
                let failure = try #require(trial.trackLoadFailures[.a])
                try #require(failure.contains(MusicLibraryError.missingAudio.localizedDescription))
                let rejected = try #require(trial.performanceHealth.report.nativeLoads.last)
                try #require(rejected.audioFingerprint == nil)
                try #require(rejected.stages.map(\.name).contains("sourceResolved"))
                try #require(!rejected.stages.map(\.name).contains("transportCommitted"))
                try #require(!trial.hasPendingPlay(.a) && !trial.isPreparingTrack(.a))
                try #require(trial.pendingNativeSelection[.a] == nil && trial.pendingNativeWaveforms[.a] == nil)
                try #require(trial.loaded[.a] == savedTrack.id && trial.preparedTrack(for: item) == previouslySaved)

                trial.pressPlay(deck: .a)
                await trial.flushTransportRequests()
                for _ in 0..<16 { try #require(try renderPair(frames) == nil) }
                let after = try #require(trial.playback.core.snapshot())
                try #require(after.a.generation == before.generation && !after.a.phase.active)
                try #require(after.b.generation == initial.generation && after.b.phase == .playing && after.b.loopEnabled)
                print("Missing Music source kept preparation and blocked Play, identicalMasterFrames=\(16 * frames)")
            }
            let newRegistration = registrationWait != nil && pass == 0
            let waitMS = newRegistration ? registrationWait ?? 0 : 0
            let hold = waitMS > 0 ? try await holdReplayRegistration(trial, milliseconds: waitMS) : nil
            defer { hold?.cancel() }
            var abandoned: [@Sendable () -> Void] = []
            let readCount = lookups?.readIDs.count ?? 0
            if lookups != nil {
                for index in 0..<4 {
                    let old = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "abandoned-\(pass)-\(index)"),
                        title: item.title, artist: item.artist, duration: item.duration, assetURL: item.assetURL,
                        availability: item.availability)
                    trial.loadNativeMusic(old, deck: .a)
                    trial.pressPlay(deck: .a)
                    try #require(trial.hasPendingPlay(.a))
                    abandoned.append(try #require(await lookupJobs?.next()))
                }
            }
            let monitor = registrationWait == nil ? nil : ReplayMainQueue(measureRefreshes: true)
            if let monitor { monitor.selection = ReplayLayoutSample() }
            let beforeSelection = try display.map { display in
                let snapshot = try #require(trial.playback.core.snapshot())
                display.observePlayback(snapshot)
                display.deliverFrame(at: ProcessInfo.processInfo.systemUptime)
                return snapshot
            }
            if retryBySavedID { trial.load(trackID: savedTrack.id, deck: .a) }
            else { trial.loadNativeMusic(item, deck: .a) }
            try #require(!trial.hasPendingPlay(.a))
            if let lookups { lookups.release(abandoned + [try #require(await lookupJobs?.next())]) }
            trial.setMixer(.cue, value: 1, deck: .a)
            let play = ProcessInfo.processInfo.systemUptime
            trial.pressPlay(deck: .a)
            try #require(trial.hasPendingPlay(.a))
            var mainPause: ReplayMainPause?
            if let mainPauseMS, let display, let peerWaveform, let beforeSelection {
                let pause = try pauseReplayMainActor(milliseconds: mainPauseMS, blockFrames: frames,
                    trial: trial.playback.core, control: control.playback.core)
                mainPause = pause
                let resumed = try #require(trial.playback.core.snapshot())
                try #require(resumed.outputFrame == beforeSelection.outputFrame + pause.frames)
                try #require(resumed.a.generation == before.generation && resumed.b.generation == initial.generation
                    && resumed.b.phase == .playing && resumed.b.loopEnabled && trial.hasPendingPlay(.a))
                try #require(resumed.b.loopStart == initial.loopStart && resumed.b.loopEnd == initial.loopEnd)
                let latest = try #require(trial.playback.core.waveformDisplayPosition(deck: .b, generation: initial.generation))
                display.loadRecorder = trial.performanceHealth
                display.deliverFrame(at: ProcessInfo.processInfo.systemUptime)
                try #require(peerWaveform.frame == latest.frame)
            }
            let queuedPlayCheck = hold.map { _ in
                let halfWait = waitMS / 2
                let due = ProcessInfo.processInfo.systemUptime + Double(halfWait) / 1000
                let deadline = clock.now + .milliseconds(halfWait)
                return Task { @MainActor in
                    try await clock.sleep(until: deadline)
                    let handled = ProcessInfo.processInfo.systemUptime
                    try #require(trial.hasPendingPlay(.a) && trial.loaded[.a] == nil)
                    trial.pressPlay(deck: .a)
                    try #require(!trial.hasPendingPlay(.a))
                    trial.pressPlay(deck: .a)
                    try #require(trial.hasPendingPlay(.a))
                    return (handled: handled, handlerMS: (handled - due) * 1000)
                }
            }
            defer { queuedPlayCheck?.cancel() }
            var firstAudio: (time: Double, frame: Int)?
            var renderedFrames = 0
            var nextBlock = clock.now
            let deadline = nextBlock + .seconds(3) + .milliseconds(waitMS)
            while clock.now < deadline, firstAudio == nil {
                let time = ProcessInfo.processInfo.systemUptime
                if let frame = try renderPair(frames) { firstAudio = (time, renderedFrames + frame) }
                display?.deliverFrame(at: time)
                renderedFrames += frames
                if monitor != nil, renderedFrames.isMultiple(of: 3 * frames) { trial.refreshPlayback() }
                nextBlock += blockTime
                if firstAudio == nil { try await clock.sleep(until: nextBlock) }
            }
            let output = try #require(firstAudio, "Incoming mix never reached the headphone bus.")
            let state = try #require(trial.playback.core.snapshot())
            try #require(state.a.generation != before.generation && state.a.phase == .playing)
            try #require(state.b.generation == initial.generation && state.b.phase == .playing && state.b.loopEnabled)
            await trial.flushNativeMusicLoads()
            if retryBySavedID {
                try #require(trial.trackLoadFailures[.a] == nil && trial.musicLibraryFailures[item.id] == nil)
            }
            let trace = try #require(trial.performanceHealth.report.nativeLoads.last)
            try #require(trace.audioFingerprint == mix.fingerprint)
            try #require(trace.stages.contains { $0.name == (newRegistration ? "registrationStarted" : "registrationReused") })
            let selected = try #require(trace.stages.first?.uptimeSeconds)
            let committed = try #require(trace.stages.first { $0.name == "transportCommitted" }?.uptimeSeconds)
            let resolved = try #require(trace.stages.first { $0.name == "sourceResolved" }?.uptimeSeconds)
            try #require(output.time >= committed && committed >= play)
            if verifySavedPreparation {
                let saved = try await store.hydrateAsync(savedTrack)
                let cached = try JSONDecoder().decode(ArrangementCache.self,
                    from: Data(contentsOf: trial.arrangementURL(saved.id)))
                await trial.flushWaveforms()
                await trial.prepareArrangement(deck: .a)
                let loaded = try #require(trial.track(.a))
                let deep = try #require(loaded.analysis.deepBeatAnalysis)
                let identity = AnalysisAudioIdentity(saved.analysis)
                try deep.validate(matching: saved.analysis)
                try #require(deep.audio == identity && deep.profile == .current)
                try #require(deep.coveredFrames == saved.analysis.frameCount && deep == saved.analysis.deepBeatAnalysis)
                try #require(loaded.analysis.acceptedDeepBeatAnalysis == saved.analysis.acceptedDeepBeatAnalysis)
                try #require(loaded.id == saved.id && AnalysisAudioIdentity(loaded.analysis) == identity)
                try #require(loaded.grid == saved.grid && trial.grid(.a) == saved.grid)
                try #require(loaded.key == saved.key && loaded.preparation.correctedKey == saved.preparation.correctedKey)
                try #require(loaded.analysis.waveformDecodedFrames == nil && !saved.analysis.waveform.isEmpty)
                try #require(loaded.analysis.waveform == saved.analysis.waveform)
                let source = try #require(loaded.arrangementSource)
                let arrangement = try #require(trial.arrangements[source])
                try #require(trial.arrangementVersions[source] == MusicalStructureAnalyzer.version)
                try #require(arrangement == cached.arrangement && !arrangement.sections.isEmpty)
                let cues = try #require(trial.performance.cues[loaded.id])
                let actionable = cues.values.filter { $0.category != .grid && $0.fits(before: Double(mix.frames)) }
                try #require(!actionable.isEmpty)
                print("Saved preparation while playing pass=\(pass) rhythmFrames=\(deep.coveredFrames) "
                    + "acceptedRhythm=\(loaded.analysis.acceptedDeepBeatAnalysis != nil) "
                    + "grid=\(loaded.grid != nil) key=\(loaded.key != nil) "
                    + "waveform=\(loaded.analysis.waveform.count) sections=\(arrangement.sections.count) cues=\(actionable.count)")
            }
            if let mainPause, let mainPauseMS {
                let provider = try #require(trace.stages.first { $0.name == "providerRequested" })
                let preview = try #require(trace.stages.first { $0.name == "previewReady" })
                let gap = try #require(trace.worstDisplayIntervalSeconds)
                let gapEnd = try #require(trace.worstDisplayIntervalEndUptimeSeconds)
                if mainPauseMS > 0 {
                    try #require(!provider.mainThread && !preview.mainThread && preview.uptimeSeconds >= mainPause.started
                        && preview.uptimeSeconds < mainPause.released)
                    try #require(committed >= mainPause.released && gap >= Double(mainPauseMS) / 1000)
                }
                print("Main pause pass=\(pass) requestedMS=\(mainPauseMS) "
                    + "actualMS=\((mainPause.released - mainPause.started) * 1000) "
                    + "heldMatchingFrames=\(mainPause.frames) maxRenderGapMS=\(mainPause.maxRenderGapMS) "
                    + "gapMS=\(gap * 1000) gapEndAfterReleaseMS=\((gapEnd - mainPause.released) * 1000) "
                    + "providerFromSelectionMS=\((provider.uptimeSeconds - selected) * 1000) "
                    + "previewFromSelectionMS=\((preview.uptimeSeconds - selected) * 1000) "
                    + "previewFromPauseMS=\((preview.uptimeSeconds - mainPause.started) * 1000) "
                    + "commitFromReleaseMS=\((committed - mainPause.released) * 1000) "
                    + "headphonesFromReleaseMS=\((output.time - mainPause.released) * 1000) "
                    + "threads=\(provider.thread)/\(preview.thread)")
                let recordedLoad = try JSONEncoder().encode(trace)
                print("Main pause trace pass=\(pass) \(String(decoding: recordedLoad, as: UTF8.self))")
            }
            if delay > 0 { try #require(play <= resolved) }
            if let lookups {
                let reads = Array(lookups.readIDs.dropFirst(readCount))
                print("Replacement lookups pass=\(pass) queued=\(abandoned.count + 1) executed=\(reads.count) "
                    + "selectionToSourceMS=\((resolved - selected) * 1000)")
                #expect(reads == [item.id])
            }
            for _ in 0..<32 { _ = try renderPair(frames) }
            if let monitor {
                await trial.flushWrites()
                let end = ReplayLayoutSample()
                monitor.writesCompleted = end
                monitor.finish(from: selected, commit: committed, writesFinished: Double(end.uptime) / 1e9, load: pass)
                let savedAfter = try #require(trial.preparedTrack(for: retainedItem))
                try #require(savedAfter.id == savedTrack.id && savedAfter.analysis == savedTrack.analysis
                             && savedAfter.preparation == savedTrack.preparation)
                if newRegistration {
                    let mounted = try #require(trace.stages.first { $0.name == "pendingMounted" })
                    let request = try #require(trace.stages.first { $0.name == "registrationRequested" })
                    let start = try #require(trace.stages.first { $0.name == "registrationStarted" })
                    let finished = try #require(trace.stages.first { $0.name == "registrationFinished" })
                    let returned = try #require(trace.stages.first { $0.name == "registrationReturned" })
                    try #require(mounted.mainThread && request.mainThread && !start.mainThread
                                 && !finished.mainThread && returned.mainThread)
                    try #require(resolved <= request.uptimeSeconds && request.uptimeSeconds <= start.uptimeSeconds
                                 && start.uptimeSeconds <= finished.uptimeSeconds
                                 && finished.uptimeSeconds <= returned.uptimeSeconds && returned.uptimeSeconds <= committed
                                 && mounted.uptimeSeconds < committed)
                    print("First registration browser=\(browser.rawValue) waitMS=\(waitMS) "
                        + "mountMS=\((mounted.uptimeSeconds - selected) * 1000) "
                        + "queuedMS=\((start.uptimeSeconds - request.uptimeSeconds) * 1000) "
                        + "workerMS=\((finished.uptimeSeconds - start.uptimeSeconds) * 1000) "
                        + "returnMS=\((returned.uptimeSeconds - finished.uptimeSeconds) * 1000) "
                        + "threads=\(request.thread)/\(start.thread)/\(finished.thread)/\(returned.thread)")
                    if let hold, let queuedPlayCheck {
                        let released = try #require(await hold.value)
                        let touch = try await queuedPlayCheck.value
                        try #require(request.uptimeSeconds < touch.handled && touch.handled < released
                                     && released <= start.uptimeSeconds)
                        print("Queued Play check browser=\(browser.rawValue) handlerMS=\(touch.handlerMS) held=true")
                    }
                }
            }
            if traceHandoff {
                if replayProfileLog.signpostsEnabled {
                    let observed = ProcessInfo.processInfo.systemUptime
                    os_signpost(.event, log: replayProfileLog, name: "Mix replay registration handoff",
                                "load=%{public}d selectionAgoNS=%{public}lld commitAgoNS=%{public}lld",
                                Int32(pass), Int64((observed - selected) * 1e9), Int64((observed - committed) * 1e9))
                }
                let stages = try JSONEncoder().encode(trace.stages)
                print("First output stages load=\(pass) \(String(decoding: stages, as: UTF8.self))")
            }
            print("First mix output browser=\(browser.rawValue) delayMS=\(delay) pass=\(pass) "
                + "selectionToCommitMS=\((committed - selected) * 1000) playToHeadphonesMS=\((output.time - play) * 1000) "
                + "commitToHeadphonesMS=\((output.time - committed) * 1000) cueFrame=\(output.frame) "
                + "identicalMasterFrames=\(renderedFrames + 32 * frames) "
                + "lastAudiblePrerollBlock=\(lastAudiblePrerollBlock.map(String.init) ?? "none")")
            if pass == 1, environment["TDJ_MIX_REPLAY_COLD_STRIPES"] == "1" {
                try await replayColdStripeJumps(trial, blockFrames: frames, compareMasterAndReadCue: renderPair)
            }
            trial.pressPlay(deck: .a)
            await trial.flushTransportRequests()
        }
        for model in [trial, control] {
            let counts = model.playback.core.streamingSummary()
            #expect(counts.sourceReadMisses == 0 && counts.missingOutputFrames == 0 && counts.ioErrors == 0)
            if registrationWait != nil || mainPauseMS != nil || verifySavedPreparation {
                print("First output streaming readMisses=\(counts.sourceReadMisses) "
                    + "missingFrames=\(counts.missingOutputFrames) ioErrors=\(counts.ioErrors)")
            }
        }
        await trial.finishForShutdown()
        await control.finishForShutdown()
    }

    /// Replays an overview preview and detail tap without stopping the peer renderer during preparation.
    @MainActor private func replayColdStripeJumps(
        _ model: ReplicaModel, blockFrames: Int, compareMasterAndReadCue: (Int) throws -> Int?
    ) async throws {
        let playback = model.playback
        let core = playback.core
        let track = try #require(model.track(.a))
        let clock = ContinuousClock()
        let blockTime = Duration.seconds(Double(blockFrames) / core.sampleRate)
        model.performance.quantize = 4

        for (fraction, nearBar) in [(0.25, false), (0.82, false), (0.5, true)] {
            let start = try #require(core.snapshot())
            let startBar = ceil(start.masterBeat / 4) * 4
            let untilBar = (startBar - start.masterBeat) * core.sampleRate * 60 / start.masterBPM
            // Leave room for rounding while starting the late case within the final render block of the bar.
            let advance = nearBar ? max(0, Int(untilBar.rounded(.down)) - 32)
                : (untilBar < Double(blockFrames * 24) ? blockFrames * 24 : 0)
            for frame in stride(from: 0, to: advance, by: blockFrames) {
                _ = try compareMasterAndReadCue(min(blockFrames, advance - frame))
            }
            model.refreshPlayback()
            let before = try #require(core.snapshot())
            try #require(before.a.phase == .playing && before.a.synced && before.b.loopEnabled)
            let timing = try #require(before.a.timing)
            let asset = try #require(core.asset(generation: before.a.generation))
            try #require(asset.isStreamed)

            let stripe = StripeGestureSession()
            let point = SurfacePoint(id: 1, x: fraction, y: 0.5)
            for phase: SurfaceEvent.Phase in [.began, .ended] {
                stripe.handle(.init(phase: phase, points: [point], ending: phase == .ended ? [1] : []),
                              model: model, deck: .a, visibleSeconds: 2, width: 400, height: 40) { _ in }
            }
            try #require(model.canReturnFromStripePreview(.a))
            let preview = try #require(model.viewport[.a])
            let downbeat = Double(timing.downbeatOffset)
            let sourceBar = floor((timing.beat(atFrame: preview) - downbeat) / 4) * 4 + downbeat
            let destination = timing.frame(atBeat: sourceBar)
            let referenceBar = ceil(before.masterBeat / 4) * 4
            if nearBar {
                try #require(referenceBar == startBar && before.masterBeat < referenceBar)
                let framesBeforeBar = (referenceBar - before.masterBeat) * core.sampleRate * 60 / before.masterBPM
                try #require(framesBeforeBar < Double(blockFrames))
            }

            var telemetry = tdj_stream_telemetry()
            tdj_asset_stream_telemetry(asset.pointer, &telemetry)
            let priorBytes = telemetry.bytes_read
            let requested = clock.now
            var prepared: (time: ContinuousClock.Instant, beat: Double)?
            playback.sourcePreparedCheckpoint = { command in
                if case .stripePreviewJump(_, .a, _, _, _) = command, let snapshot = core.snapshot() {
                    prepared = (clock.now, snapshot.masterBeat)
                }
            }
            defer { playback.sourcePreparedCheckpoint = nil }
            let detail = WaveformGestureSession()
            let tap = SurfacePoint(id: 2, x: 0.5, y: 0.5)
            let span = 2 * track.analysis.sampleRate
            detail.handle(.init(phase: .began, points: [tap], ending: []), model: model, deck: .a, span: span)
            detail.handle(.init(phase: .ended, points: [tap], ending: [2]), model: model, deck: .a, span: span)

            var queued = false
            var blocks = 0
            var quietBlocks = 0
            var nextBlock = requested
            var previousBeat = before.masterBeat
            var landed: ContinuousClock.Instant?
            let deadline = requested + .seconds(4)
            while clock.now < deadline, landed == nil {
                let renderStarted = clock.now
                if try compareMasterAndReadCue(blockFrames) == nil { quietBlocks += 1 }
                blocks += 1
                let current = try #require(core.snapshot())
                try #require(current.a.generation == before.a.generation && current.a.phase == .playing)
                if current.a.jumpPending {
                    try #require(abs(current.a.pendingJumpFrame - destination) < 0.01)
                    try #require(abs(current.a.pendingJumpBeat - referenceBar) < 0.0001)
                    queued = true
                } else if abs(current.a.sourceFrame - destination) <= Double(blockFrames) * current.a.speed + 1 {
                    let readiness = try #require(prepared)
                    if nearBar {
                        try #require(queued == false && readiness.beat >= referenceBar)
                        try #require(abs(previousBeat - readiness.beat) < 0.0001)
                    } else {
                        try #require(queued && readiness.beat < referenceBar)
                        try #require(previousBeat <= referenceBar + 0.0001 && current.masterBeat >= referenceBar - 0.0001)
                    }
                    try #require(current.b.generation == before.b.generation && current.b.phase == .playing && current.b.loopEnabled
                                 && current.b.loopStart == before.b.loopStart && current.b.loopEnd == before.b.loopEnd)
                    landed = renderStarted
                }
                previousBeat = current.masterBeat
                if blocks.isMultiple(of: 3) { model.refreshPlayback() }
                nextBlock += blockTime
                if landed == nil { try await clock.sleep(until: nextBlock) }
            }
            let completed = try #require(landed, "The mix did not reach the selected bar.")
            let preparation = try #require(prepared, "The jump did not run a cold source preparation.")
            for _ in 0..<8 { if try compareMasterAndReadCue(blockFrames) == nil { quietBlocks += 1 } }
            model.refreshPlayback()
            try #require(!model.previewing.contains(.a))
            let displayed = try #require(model.playbackSnapshot?.a.sourceFrame)
            try #require(model.viewport[.a] == displayed)
            tdj_asset_stream_telemetry(asset.pointer, &telemetry)
            try #require(telemetry.bytes_read > priorBytes)
            print("Cold stripe fraction=\(fraction) destinationSeconds=\(destination / track.analysis.sampleRate) "
                + "referenceBeat=\(referenceBar) preparedBeat=\(preparation.beat) queued=\(queued) "
                + "preparation=\(requested.duration(to: preparation.time)) "
                + "landing=\(requested.duration(to: completed)) sourceBytes=\(telemetry.bytes_read - priorBytes) "
                + "identicalMasterFrames=\((blocks + 8) * blockFrames) quietCueBlocks=\(quietBlocks)")
            #expect(quietBlocks == 0)
        }
    }
#endif

@Test func replayLibraryCommandBalancesPositionAndPrecedingCommand() {
    for start in 0..<4 {
        let commands = (0..<16).map { ReplayLibraryCommand.ordered(pass: $0, start: start) }
        var pairs: Set<[ReplayLibraryCommand]> = []
        for position in 0..<4 {
            let column = stride(from: position, to: 16, by: 4).map { commands[$0] }
            #expect(Set(column).count == 4)
            let group = commands[(position * 4)..<(position * 4 + 4)]
            #expect(Set(group).count == 4)
            for (first, second) in zip(group, group.dropFirst()) { pairs.insert([first, second]) }
        }
        #expect(pairs.count == 12)
    }
}

@Test @MainActor func headphoneReadbackUsesThePublishedCueTargets() throws {
    let core = try SampleTransport(sampleRate: 48000)
    let display = PlaybackControlDisplay()
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 1024), sampleRate: 48000)
    try core.load(asset, deck: .d, grid: nil)
    try core.setMixer(.cue, value: 1, deck: .b)
    try core.setMixer(.cue, value: 1, deck: .d)
    #expect(core.headphoneCueMask == 0)
    try #require(core.processControlsWhileIdle())
    let mask = try #require(core.headphoneCueMask)
    display.updateHeadphoneCues(mask)
    #expect(display[.b].mixer.cue && display[.d].mixer.cue)
    #expect(!display[.a].mixer.cue && !display[.c].mixer.cue)
    let observed = ReplayRead()
    withObservationTracking {
        _ = display[.b].mixer.cue
        _ = display[.d].mixer.volume
    } onChange: { observed.record() }
    try core.toggleHeadphoneCue(deck: .d)
    #expect(core.headphoneCueMask == mask)
    try #require(core.processControlsWhileIdle())
    display.updateHeadphoneCues(try #require(core.headphoneCueMask))
    #expect(display[.b].mixer.cue && !display[.d].mixer.cue)
    #expect(!observed.invalidated)
}

@Test @MainActor func nativeWaveformHandoffChecksOwnershipUntilFullCoverage() {
    let health = PerformanceHealthRecorder()
    let original = UUID(), originalWaveform = UUID()
    health.beginLoad(original, deck: .a, peerPlaying: true, stage: NativeLoadStage("selection"))
    health.bindWaveform(originalWaveform, deck: .a, owner: original)
    health.waveformMounted(originalWaveform, deck: .a, coverage: .awaitingFullWaveform)
    health.waveformMounted(originalWaveform, deck: .a, coverage: .awaitingFullWaveform)
    #expect(health.report.nativeLoads.last?.stages.map(\.name) == ["selection", "waveformMounted"])

    let replacement = UUID(), replacementWaveform = UUID()
    health.beginLoad(replacement, deck: .a, peerPlaying: true, stage: NativeLoadStage("selection"))
    health.bindWaveform(replacementWaveform, deck: .a, owner: replacement)
    health.waveformMounted(originalWaveform, deck: .a, coverage: .complete)
    health.waveformMounted(replacementWaveform, deck: .b, coverage: .complete)
    #expect(health.report.nativeLoads.last?.stages.map(\.name) == ["selection"])

    health.waveformMounted(replacementWaveform, deck: .a, coverage: .awaitingFullWaveform)
    health.waveformMounted(replacementWaveform, deck: .a, coverage: .complete)
    health.waveformMounted(replacementWaveform, deck: .a, coverage: .complete)
    #expect(health.report.nativeLoads.last?.stages.map(\.name) == ["selection", "waveformMounted", "fullWaveformMounted"])
}

/// Use local files only. Compare the asset reader with a saved device trace before the offline playback run.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_FIXTURE"] != nil))
@MainActor func localMixWithLoopReplay() async throws {
    let path = try #require(ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_FIXTURE"])
    let files = try JSONDecoder().decode([ReplaySource].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    #if os(macOS)
        let windowed = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_WINDOW"] == "1"
        let rendersOnMainActor = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_CLOCKED_CUE"] != "1"
        let refreshDuringLoad = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_REFRESH"] == "1"
        let firstDelay = try #require(Int(ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_FIRST_REFRESH_MS"] ?? "33"))
        try #require((1...33).contains(firstDelay))
        let advancePeer = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_PREROLL"] == "1"
        let layoutAfterRefresh = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_REFRESH_LAYOUT"] == "1"
        try #require(!(advancePeer || layoutAfterRefresh) || (windowed && refreshDuringLoad))
        let selectionLayout = try ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_LAYOUT"].map { value in
            try #require(ReplaySelectionLayout(rawValue: value))
        }
        try #require(selectionLayout == nil || (windowed && !layoutAfterRefresh))
        let sourceWaitMS = try ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_SOURCE_DELAY_MS"].map { value in
            let delay = try #require(Int(value))
            try #require(selectionLayout == .scheduled && delay >= 0)
            return delay
        }
    #else
        let windowed = false
        let rendersOnMainActor = true
    #endif
    let samplesSavedPreview = windowed && ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_SAMPLE_SAVED_PREVIEW"] == "1"
    let browserStart = try ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_BROWSER"].map { value in
        try #require(ReplayBrowserStart(rawValue: value))
    }
    try #require(browserStart == nil || windowed)
    var referenceFile: ReplaySource?
    var mixes = [ReplaySource]()
    let usesSourceRoles = files.contains { $0.role != nil }
    if usesSourceRoles {
        try #require(files.allSatisfy { $0.role != nil })
        try #require(files.count(where: { $0.role == .peer }) == 1)
    }
    for file in files {
        let check = try await file.compareOpening()
        if windowed { try #require(check.sameLength && check.sameOpening) }
        let playsAsPeer = usesSourceRoles ? file.role == .peer : file.frames < 100_000_000
        let loadsOnA = usesSourceRoles ? file.role == .load : file.frames > 100_000_000
        if playsAsPeer, check.sameOpening { referenceFile = file }
        if loadsOnA, check.sameLength { mixes.append(file) }
    }
    let peer = try #require(referenceFile)
    try #require(!mixes.isEmpty)
    let repetitions = Int(ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_PASSES"] ?? "") ?? 12
    try #require(repetitions > 0)
    let initialBytes = tdj_stream_reserved_pcm_bytes()
    weak var session: ReplicaModel?
    weak var controller: PlaybackController?
    do {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let playback = try PlaybackController(offline: true)
        #if os(macOS)
            let recallOnly = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_RECALL_ONLY"] == "1"
            let cachedLoadOnly = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_CACHED_LOAD_ONLY"] == "1"
            let playbackRequests = recallOnly || cachedLoadOnly
                ? OSAllocatedUnfairLock(initialState: 0) : nil
            let provider = ReplayProvider(playbackRequests: playbackRequests,
                                          sourceWait: sourceWaitMS.map { (.milliseconds($0), Set(mixes.map(\.url))) })
            if let sourceWaitMS { print("Mac replay source delay ms=\(sourceWaitMS)") }
        #else
            let provider = ReplayProvider()
        #endif
        var registered: [MusicLibraryItem]?
        var hasArrangement = false
        #if os(macOS)
            // Copy metadata to a disposable workspace. The provider opens only the local replay files.
            let directory = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_LIBRARY"]
            let registeredID = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_REGISTERED"]
            let holdLibrary = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_HOLD_LIBRARY"] == "1"
            try #require(registeredID == nil || directory != nil)
            try #require(!holdLibrary || (windowed && registeredID != nil))
            if let directory {
                let saved = URL(fileURLWithPath: directory, isDirectory: true)
                let workspace = try WorkspaceStore(root: root)
                try FileManager.default.copyItem(at: saved.appendingPathComponent("library.json"), to: workspace.libraryURL)
                provider.savedCatalogue = try JSONDecoder().decode(MusicLibraryCatalog.self,
                    from: Data(contentsOf: saved.appendingPathComponent("catalog.json")))
                try #require(!provider.savedCatalogue.items.isEmpty)
                if let registeredID {
                    let ids = registeredID.split(separator: ",", omittingEmptySubsequences: false)
                    try #require(windowed && ids.count == mixes.count && Set(ids).count == ids.count)
                    registered = try zip(ids, mixes).map { id, source in
                        let item = try #require(provider.savedCatalogue.items.first { $0.id == id })
                        try #require(item.assetURL == source.url && item.isOnDevice)
                        return item
                    }
                    try FileManager.default.copyItem(at: saved.appendingPathComponent("Waveforms"),
                                                     to: workspace.waveformDirectory)
                    let arrangements = saved.appendingPathComponent("Arrangements")
                    if FileManager.default.fileExists(atPath: arrangements.path) {
                        try FileManager.default.copyItem(at: arrangements, to: root.appendingPathComponent("Arrangements"))
                        hasArrangement = true
                    }
                }
            }
        #endif
        #if os(macOS)
            let environment = ProcessInfo.processInfo.environment
            let history = environment["TDJ_MIX_REPLAY_IPAD_HISTORY"] ?? environment["TDJ_MIX_REPLAY_TABLET"]
            let model = try ReplicaModel(
                root: root, playback: playback, musicLibraryProvider: provider,
                usesIPadRecommendationHistory: history == "1")
            print("Replay iPad recommendation history=\(model.usesIPadRecommendationHistory)")
        #else
            let model = try ReplicaModel(root: root, playback: playback, musicLibraryProvider: provider)
        #endif
        #if os(macOS)
            let withHints = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_HINTS"] == "1"
            if withHints {
                for index in mixes.indices {
                    let source = MusicLibrarySource(platform: .iosMusic, persistentID: "mix-\(index)")
                    model.analysisHints.entries[source.id] = replayMixHint(bpm: 124)
                }
            }
        #endif
        let savedIDs = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_SAVED_IDS"] == "1"
        let detailCommand = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_DETAIL"] == "1"
        let selection = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_HIGHLIGHT"].map { $0 == "1" }
        let rotation = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_ROTATION"].map { Int($0) ?? -1 }
        try #require(!detailCommand || (windowed && !savedIDs))
        try #require(selection != true || windowed)
        let items = registered ?? mixes.enumerated().map { index, source in
            MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "mix-\(index)"),
                title: "Mix", artist: "", duration: Double(source.frames) / 44100, assetURL: source.url, availability: .available)
        }
        let originalTracks = try registered?.map { item in
            try #require(model.library.track(for: item.source))
        }
        let verifiedWaveforms: [[WaveformBin]]? = try originalTracks.flatMap { tracks in
            guard tracks.count > 1 else { return nil }
            return try tracks.map { track in
                let waveform = try model.store.hydrate(track).analysis.waveform
                try #require(!waveform.isEmpty)
                return waveform
            }
        }
        let expectsArrangements = originalTracks?.map { track in
            hasArrangement && (items.count == 1
                || FileManager.default.fileExists(atPath: model.arrangementURL(track.id).path))
        }
        #if os(macOS)
            let checksPendingSavedWaveform = samplesSavedPreview && verifiedWaveforms != nil && (sourceWaitMS ?? 0) >= 100
        #endif
        if let rotation {
            try #require(windowed && originalTracks?.count == 1 && repetitions.isMultiple(of: 16))
            try #require((0..<4).contains(rotation) && !savedIDs && !detailCommand && selection == nil)
        } else if savedIDs || detailCommand || selection == true {
            let saved = provider.savedCatalogue
            try #require(!saved.items.isEmpty && (registered != nil || repetitions > 1))
            if registered == nil {
                provider.savedCatalogue = .init(items: saved.items + items, playlists: saved.playlists)
            }
            if detailCommand { print(selection == false ? "Replay unselected Music row" : "Replay highlighted Music row") }
            if savedIDs { print("Replay repeat selection by saved track ID") }
            print("Replay row selected=\(selection ?? detailCommand)")
        }
        let savedCount = model.library.tracks.count
        if !provider.savedCatalogue.items.isEmpty {
            try #require(savedCount > 0)
            model.musicLibraryCatalog = provider.savedCatalogue
            print("Replay library tracks=\(savedCount) items=\(provider.savedCatalogue.items.count) "
                + "playlists=\(provider.savedCatalogue.playlists.count)")
        }
        #if os(macOS)
            if let playbackRequests {
                try #require(originalTracks?.count == 1)
                let saved = try #require(originalTracks?.first)
                try #require(saved.nativeLibraryOnly == true && saved.nativePlaybackIdentity != saved.analysis.contentSHA256)
                if recallOnly {
                    model.pendingDeckRecall[.a] = DeckRecall(saved)
                    model.startDeckRecall(visibleDecks: [.a])
                } else {
                    model.loadNativeMusic(try #require(registered?.first), deck: .a)
                }
                await model.flushWrites()
                await model.flushDeckAnalysis()
                await model.magneticGridPreparation[.a]?.task.value
                await model.flushWaveforms()
                let sourceReads = playbackRequests.withLock { $0 }
                let gridReads = provider.preparationRequests
                let loadKind = recallOnly ? "recall" : "manual load"
                print("Mac cached \(loadKind) sourceReads=\(sourceReads) coldGridReads=\(gridReads)")
                try #require(sourceReads == 1 && gridReads == 0)
                let trace = try #require(model.performanceHealth.report.nativeLoads.last)
                try #require(trace.deck == .a && trace.audioFingerprint == mixes[0].fingerprint)
                try #require(playback.core.snapshot()?.a.phase == .ready && model.track(.a)?.id == saved.id)
                try #require(model.track(.a)?.grid == saved.grid && model.track(.a)?.key == saved.key)
                try #require(model.waveformTrack(.a)?.analysis.waveform.count == 388_443)
                try #require(model.preparedMagneticGridEvents[.a] == nil)
                print("Mac cached \(loadKind) bins=388443 deckReady=true")
                await model.finishForShutdown()
                return
            }
        #endif
        session = model
        controller = playback
        let reference = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "reference"),
            title: "Reference", artist: "", duration: Double(peer.frames) / 44100, assetURL: peer.url, availability: .available)
        model.loadNativeMusic(reference, deck: .b)
        await model.flushNativeMusicLoads()
        let track = try #require(model.track(.b))
        if windowed {
            let peerLoad = try #require(model.performanceHealth.report.nativeLoads.last)
            try #require(peerLoad.deck == .b && peerLoad.audioFingerprint == peer.fingerprint)
        }
        try playback.perform(.loop, deck: .b, value: 0, end: track.analysis.sampleRate * 4)
        await playback.flushSourcePreparations()
        model.pressPlay(deck: .b)
        await model.flushTransportRequests()
        _ = playback.core.renderOffline(frames: 512)
        model.refreshPlayback()
        let before = try #require(playback.core.snapshot()?.b)
        try #require(before.phase == .playing && before.loopEnabled)
        try #require(playback.core.asset(generation: before.generation)?.isStreamed == true)
        print("Replay audio streamed=true")
        #if os(macOS)
            var clockedAudio: ClockedPeerReplay?
            var clockedReference: ReplicaModel?
            let clockedBuffer = try environment["TDJ_MIX_REPLAY_CLOCKED_BLOCK_FRAMES"].map { value in
                try #require(!rendersOnMainActor)
                let frames = try #require(Int(value))
                return try #require(ReplayClockedBuffer(rawValue: frames))
            }
            defer {
                if let clockedAudio {
                    clockedAudio.stop()
                    playback.setClockedReplayOutput(false)
                    clockedReference?.playback.setClockedReplayOutput(false)
                }
            }
            if !rendersOnMainActor {
                try #require(windowed && registered != nil && refreshDuringLoad)
                if environment["TDJ_MIX_REPLAY_DISABLE_CUE_READBACK"] == "1" {
                    playback.headphoneCueReadback = nil
                }
                let referencePlayback = try PlaybackController(offline: true, sampleRate: playback.core.sampleRate)
                let peerModel = try ReplicaModel(root: root.appendingPathComponent("clocked-reference"),
                    playback: referencePlayback, musicLibraryProvider: ReplayProvider())
                peerModel.loadNativeMusic(reference, deck: .b)
                await peerModel.flushWrites()
                let peerTrace = try #require(peerModel.performanceHealth.report.nativeLoads.last)
                try #require(peerTrace.deck == .b && peerTrace.audioFingerprint == peer.fingerprint)
                try referencePlayback.perform(.loop, deck: .b, value: 0, end: track.analysis.sampleRate * 4)
                await referencePlayback.flushSourcePreparations()
                peerModel.pressPlay(deck: .b)
                await peerModel.flushTransportRequests()
                _ = referencePlayback.core.renderOffline(frames: 512)
                let peerState = try #require(referencePlayback.core.snapshot()?.b)
                try #require(peerState.phase == .playing && peerState.loopEnabled && peerState.sourceFrame == before.sourceFrame)
                try #require(referencePlayback.core.asset(generation: peerState.generation)?.isStreamed == true)
                try #require(referencePlayback.core.renderedOutputFrame == playback.core.renderedOutputFrame)
                for core in [playback.core, referencePlayback.core] {
                    try core.setMixer(.crossfader, value: 1)
                    try core.setMixer(.monitor, value: 1)
                    try core.setMixer(.cueBlend, value: 0)
                    try core.setMixer(.cue, value: 0, deck: .a)
                    try core.setMixer(.cue, value: core === referencePlayback.core ? 1 : 0, deck: .b)
                    core.processControlsWhileIdle()
                }
                model.refreshPlayback()
                playback.setClockedReplayOutput(true)
                referencePlayback.setClockedReplayOutput(true)
                clockedAudio = ClockedPeerReplay(trial: playback.core, reference: referencePlayback.core, buffer: clockedBuffer)
                clockedReference = peerModel
                playback.startControlMaintenance()
            }
            let deferredCatalogueRemovals = try environment["TDJ_MIX_REPLAY_DEFERRED_CATALOGUE_REMOVALS"].map { value in
                let count = try #require(Int(value))
                try #require(count > 0 && registered != nil && clockedAudio != nil)
                return count
            }
            if deferredCatalogueRemovals != nil {
                try #require(playback.core.performanceWorkGate.isProtected)
                let beforeRefresh = model.library.tracks.map(\.id)
                let started = ProcessInfo.processInfo.systemUptime
                await model.refreshMusicLibrary()
                try #require(model.musicLibraryAvailabilityCurrent && model.library.tracks.map(\.id) == beforeRefresh)
                print("Mac refresh during peer playback tracks=\(beforeRefresh.count) "
                    + "durationMS=\((ProcessInfo.processInfo.systemUptime - started) * 1000)")
            }
            let closedCatalogue = try ReplayClosedCatalogue(environment: ProcessInfo.processInfo.environment)
            if let closedCatalogue {
                try #require(windowed && registered != nil && browserStart == .expanded && detailCommand
                    && model.usesIPadRecommendationHistory)
                #if DEBUG
                    closedCatalogue.begin()
                #endif
            }
            #if DEBUG
                defer { closedCatalogue?.end() }
            #endif
            let catalogueBrowse = try ReplayCatalogueBrowse(environment: ProcessInfo.processInfo.environment)
            if let catalogueBrowse {
                // The replay opens the browser for the catalogue walk before it sets the selection state.
                try #require(windowed && registered != nil && browserStart != nil)
                #if DEBUG
                    catalogueBrowse.begin()
                #endif
            }
            #if DEBUG
                defer { catalogueBrowse?.end() }
            #endif
            if ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_WAIT_FOR_HISTORY"] == "1" {
                let started = ProcessInfo.processInfo.systemUptime
                await model.flushWrites()
                print("Peer writes ms=\((ProcessInfo.processInfo.systemUptime - started) * 1000)")
            }
            let timing = ReplayCueTiming(rawValue: ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_CUE"] ?? "")
            let firstCommitDeadlineMS = try ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_FIRST_COMMIT_CUE_MS"].map { value in
                let milliseconds = try #require(Int(value))
                try #require(timing == .commitWindow && (1...500).contains(milliseconds))
                return milliseconds
            }
            let cueAfterCommitMS = try ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_CUE_AFTER_COMMIT_MS"].map { value in
                let milliseconds = try #require(Int(value))
                try #require(timing == .commitWindow && firstCommitDeadlineMS == nil && (1...500).contains(milliseconds))
                return milliseconds
            }
            let cueAfterDeckRequestMS = try environment["TDJ_MIX_REPLAY_CUE_AFTER_DECK_REQUEST_MS"].map { value in
                let milliseconds = try #require(Int(value))
                try #require(timing == .fixed && clockedAudio != nil && (1...500).contains(milliseconds))
                print("Mac replay deck request cue ms=\(milliseconds)")
                return milliseconds
            }
            let clockedSelectionCue = clockedAudio != nil && timing == .fixed && cueAfterDeckRequestMS == nil
            let fixedSelectionMS = try environment["TDJ_MIX_REPLAY_SELECTION_CUE_MS"].map { value in
                let milliseconds = try #require(Int(value))
                try #require(clockedSelectionCue && (1...500).contains(milliseconds))
                print("Mac replay selection cue ms=\(milliseconds)")
                return milliseconds
            }
            let cueDispatch = try environment["TDJ_MIX_REPLAY_CUE_DISPATCH"].map { value in
                try #require(cueAfterCommitMS != nil || cueAfterDeckRequestMS != nil || clockedSelectionCue)
                return try #require(ReplayCueDispatch(rawValue: value))
            }
            let cueRoute = try environment["TDJ_MIX_REPLAY_CUE_ROUTE"].map { value in
                try #require(clockedAudio != nil && cueDispatch == .main)
                return try #require(ReplayCueRoute(rawValue: value))
            }
            try #require(clockedAudio == nil || cueDispatch != nil)
            let cue = timing.map {
                ReplayCueProbe(
                    timing: $0, sourceDelayMS: sourceWaitMS ?? 0, firstCommitDeadlineMS: firstCommitDeadlineMS,
                    fixedSelectionMS: fixedSelectionMS ?? 4, dispatch: cueDispatch, route: cueRoute, audio: clockedAudio)
            }
            try #require(cue == nil || windowed)
            try #require(timing?.refreshNumber == nil || refreshDuringLoad)
            try #require(timing != .heldHandoff || sourceWaitMS == 100)
            try #require(timing != .commitWindow || [0, 100].contains(sourceWaitMS ?? 0))
            let withPads = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_HOTCUES"] == "1"
            if withPads {
                try #require(windowed)
                model.toggleHotcuePads(deck: .a)
                print("Replay hotcue pads on deck A")
            }
            let withPeerPads = ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_PEER_HOTCUES"] == "1"
            if withPeerPads {
                try #require(windowed)
                model.toggleHotcuePads(deck: .b)
                print("Replay hotcue pads on deck B")
            }
            let layoutProbe = selectionLayout.map { _ in ReplayHostLayoutProbe() }
            let sliderRoute = try environment["TDJ_MIX_REPLAY_SLIDER_ROUTE"].map { value in
                try #require(ReplaySliderRoute(rawValue: value))
            }
            if cueRoute != nil {
                try #require(sliderRoute == .gesture && !withPeerPads && environment["TDJ_MIX_REPLAY_TABLET"] == "1")
            }
            if sliderRoute != nil {
                try #require(windowed && detailCommand && selection != false)
                try #require(browserStart == .partial || browserStart == .expanded)
                NSApplication.shared.setActivationPolicy(.accessory)
                NSApplication.shared.finishLaunching()
            }
            let partialHeight = try environment["TDJ_MIX_REPLAY_PARTIAL_HEIGHT"].map { value in
                let height = try #require(Double(value))
                try #require(browserStart == .partial && height.isFinite && height > 0)
                return height
            }
            let loadsFromPlaylist = environment["TDJ_MIX_REPLAY_PLAYLIST"] == "1"
            try #require(!loadsFromPlaylist || (sliderRoute == .gesture && registered != nil))
            let expectsClippedSelection = try environment["TDJ_MIX_REPLAY_CLIPPED_SELECTION"].map { mode in
                try #require(mode == "retain" || mode == "clear")
                return mode == "retain"
            }
            try #require(expectsClippedSelection == nil || loadsFromPlaylist)
            var playlistRows: [ReplayPlaylistRow]?
            let highlightLeadMS = try environment["TDJ_MIX_REPLAY_HIGHLIGHT_TO_LOAD_MS"].map { value in
                let milliseconds = try #require(Int(value))
                try #require((1...350).contains(milliseconds) && browserStart == .expanded && windowed)
                return milliseconds
            }
            let library = WorkspaceLibrary()
            let waveformFrames = try ReplayWaveformFrames(environment: environment)
            defer { catalogueBrowse?.reportTimeline(displayTicks: waveformFrames?.cadenceTicks ?? []) }
            let checkWaveformContacts = environment["TDJ_MIX_REPLAY_HANDOFF_CONTACTS"] == "1"
            try #require(!checkWaveformContacts || (windowed && registered != nil && repetitions >= 2))
            defer { waveformFrames?.stop() }
            if let waveformFrames {
                try #require(windowed && clockedAudio != nil && environment["TDJ_MIX_REPLAY_TABLET"] == "1")
                waveformFrames.start(model: model, playback: try #require(playback.core.snapshot()))
            }
            let window = windowed
                ? try makeReplayWindow(model: model, library: library, cue: cue, layoutProbe: layoutProbe,
                                       waveform: waveformFrames?.mode) : nil
            if sliderRoute != nil, let window {
                window.setFrameOrigin(CGPoint(x: -10_000, y: -10_000))
                window.alphaValue = 0.001
                window.orderFrontRegardless()
            }
            defer { if sliderRoute != nil { window?.orderOut(nil) } }
            if let selectionLayout { print("Mac replay selection layout=\(selectionLayout.rawValue)") }
            // Advance the offline loop during the existing wait for the window to settle.
            func settleWindow(milliseconds: Int) async throws {
                guard advancePeer else {
                    try await Task.sleep(for: .milliseconds(milliseconds))
                    return
                }
                let clock = ContinuousClock()
                let start = clock.now
                let end = start + .milliseconds(milliseconds)
                let block = 512.0 / playback.core.sampleRate
                var nextRefresh = start + .milliseconds(33)
                var count = 0
                while clock.now < end {
                    if rendersOnMainActor { _ = playback.core.renderOffline(frames: 512) }
                    count += 1
                    if clock.now >= nextRefresh {
                        model.refreshPlayback()
                        nextRefresh = clock.now + .milliseconds(33)
                    }
                    try await clock.sleep(until: min(start + .seconds(Double(count) * block), end))
                }
                let peer = try #require(playback.core.snapshot()?.b)
                try #require(peer.generation == before.generation && peer.phase == .playing && peer.loopEnabled)
                print("Mac peer pre-roll ms=\(milliseconds) blocks=\(count) frame=\(peer.sourceFrame)")
            }
            if let window {
                try await settleWindow(milliseconds: 700)
                window.contentView?.layoutSubtreeIfNeeded()
                if let cueRoute {
                    try #require(library.panel.isAtClosedStop)
                    cue?.window = window
                    try ReplayCueRoute.click(window: window, x: 32)
                    try await settleWindow(milliseconds: 350)
                    print("Mac replay headphone route=\(cueRoute.rawValue) with peer utility strip open")
                }
                if let waveformFrames, let host = window.contentView {
                    let prepared = waveformFrames.preparedRasterCount(in: host)
                    let delivered = waveformFrames.frames.waveformTiming.single.intervals
                    try #require(prepared == (waveformFrames.mode == .scrolling ? 1 : 0))
                    try #require(waveformFrames.mode != .scrolling || delivered > 0)
                    print("Mac waveform before selection rasterSurfaces=\(prepared) peerFrameIntervals=\(delivered)")
                }
            }
        #endif
        var peakBytes: UInt64 = 0
        var identities: [Int: String] = [:]
        // The playing deck must stay unchanged. One observer covers every load.
        let peerRead = ReplayRead()
        withObservationTracking {
            _ = model.track(.b)
            _ = model.loadIdentity(.b)
            _ = model.pendingNativeSelection[.b]
            _ = model.isPreparingTrack(.b)
            _ = model.hasPendingPlay(.b)
            _ = model.nativeWaveformCacheReady[.b]
            _ = model.trackLoadFailures[.b]
            _ = model.waveformPreparation[.b]
            _ = model.sectionColourRanges(deck: .b, track: track)
        } onChange: { peerRead.record() }
        for ordinal in 0..<(repetitions * mixes.count) {
            let index = ordinal % mixes.count
            let pass = ordinal / mixes.count
            let source = mixes[index]
            let item = items[index]
            let originalTrack = originalTracks?[index]
            let command = rotation.map { ReplayLibraryCommand.ordered(pass: pass, start: $0) }
            let useDetail = command?.detail ?? detailCommand
            let useSavedIDs = command.map { !$0.detail } ?? savedIDs
            let highlight = command?.highlight ?? selection ?? detailCommand
            try #require(browserStart != .closed || (!highlight && !useDetail))
            if let command {
                print("Replay command load=\(ordinal) route=\(command) cueBefore=\(model.controlDisplay[.b].mixer.cue)")
            }
            let savedID = useSavedIDs && (pass > 0 || originalTrack != nil)
                ? try #require(model.preparedTrack(for: item)?.id) : nil
            if pass == 0, savedID != nil { print("Replay first selection by saved ID") }
            model.showLibrary(fullyExpanded: true)
            let row = useDetail || highlight ? LibraryBrowserEntry(nativeItem: item, track: model.preparedTrack(for: item)) : nil
            let detail = useDetail ? row : nil
            func loadCommand() {
                if let detail { model.loadLibraryEntry(detail, deck: .a) }
                else if let savedID { model.load(trackID: savedID, deck: .a) }
                else { model.loadNativeMusic(item, deck: .a) }
            }
            #if os(macOS)
                var highlightID = row?.id
                if ordinal == 0, let catalogueBrowse, let window {
                    try await catalogueBrowse.run(
                        window: window, playback: playback, rendersOnMainActor: rendersOnMainActor,
                        audio: clockedAudio, waveform: waveformFrames)
                }
                if loadsFromPlaylist, let window {
                    if ordinal == 0 {
                        playlistRows = try await openReplayPlaylist(
                            window: window, browserHeight: library.panel.extent, model: model, items: items)
                    }
                    highlightID = try #require(playlistRows?[index]).id
                }
                func highlightSong() async throws {
                    let playlistRow = playlistRows?[index]
                    if let playlistRow, let window {
                        // Enter from the artwork so the row's separate Load menu cannot take the click.
                        try await clickReplayBrowserRow(
                            window: window, index: playlistRow.index, count: playlistRow.count,
                            restoredSong: items.count == 1, onArtwork: true)
                        try #require(model.selectedTrackID == playlistRow.id)
                        print("Replay playlist song selected load=\(ordinal) index=\(playlistRow.index)")
                    } else {
                        let id: String = try #require(highlightID)
                        model.selectedTrackID = id
                    }
                }
                if highlight && highlightLeadMS == nil {
                    try await highlightSong()
                }
            #else
                if highlight { model.selectedTrackID = try #require(row?.id) }
            #endif
            #if os(macOS)
                // Capture the last cue state during the window's existing settle interval.
                if clockedSelectionCue { cue?.prepareSelection(model: model) }
                if let window {
                    window.contentView?.layoutSubtreeIfNeeded()
                    if let browserStart {
                        // Start from the same expanded browser before moving to the tested position.
                        try await settleWindow(milliseconds: 350)
                        try #require(model.browserVisible)
                        catalogueBrowse?.markTimeline("browserPositionStarted", load: ordinal)
                        try browserStart.setPosition(model: model, library: library, partialHeight: partialHeight)
                        window.contentView?.layoutSubtreeIfNeeded()
                        catalogueBrowse?.markTimeline("browserPositionLaidOut", load: ordinal)
                    }
                    if let highlightLeadMS {
                        try #require(highlight && model.selectedTrackID == nil)
                        try await settleWindow(milliseconds: 350 - highlightLeadMS)
                        try await highlightSong()
                        window.contentView?.layoutSubtreeIfNeeded()
                        try await settleWindow(milliseconds: highlightLeadMS)
                    } else {
                        try await settleWindow(milliseconds: 350)
                    }
                    window.contentView?.layoutSubtreeIfNeeded()
                    try browserStart?.checkPosition(model: model, library: library, load: ordinal,
                                                    partialHeight: partialHeight)
                    if useDetail || useSavedIDs || highlight {
                        try #require(model.selectedTrackID == (highlight ? highlightID : nil))
                    }
                }
                #if DEBUG
                    if ordinal == 0 { catalogueBrowse?.report("highlight") }
                #endif
                var libraryRelease: DispatchSemaphore?
                let libraryHold: Task<Bool, Never>?
                if holdLibrary && ordinal == 0 {
                    let service = try await model.service
                    let entered = AsyncStream<Void>.makeStream()
                    let release = DispatchSemaphore(value: 0)
                    libraryRelease = release
                    libraryHold = Task.detached {
                        await service.holdRegistration(entered: entered.continuation, release: release)
                    }
                    for await _ in entered.stream {}
                } else {
                    libraryHold = nil
                }
                defer { libraryRelease?.signal() }
                let checkContactsThisLoad = checkWaveformContacts && ordinal == 1
                var checkedContacts = false
                if checkContactsThisLoad {
                    let outgoing = try #require(playback.core.snapshot()?.a)
                    playback.loadCheckpoint = { [weak model] checkpoint in
                        guard case .decoded = checkpoint, let model else { return }
                        try await checkReplayContactsBeforeWaveformAcceptance(model: model, outgoing: outgoing)
                        checkedContacts = true
                    }
                }
                defer { if checkContactsThisLoad { playback.loadCheckpoint = nil } }
                let slider: ReplayLoadSlider? = if sliderRoute == .gesture, let window {
                    ReplayLoadSlider(window: window, browserHeight: library.panel.extent)
                } else { nil }
                if let slider, partialHeight != nil {
                    print("Mac replay slider load=\(ordinal) tall=\(slider.tall)")
                }
                if sliderRoute != nil {
                    try slider?.send(.leftMouseDown)
                    try await settleWindow(milliseconds: 40)
                    try slider?.send(.leftMouseDragged, upward: TallLoadSliderMetrics.maximumTravel)
                    try await settleWindow(milliseconds: 40)
                    try slider?.send(.leftMouseDragged, upward: 50)
                    try await settleWindow(milliseconds: 40)
                    try #require(model.pendingNativeSelection[.a] == nil && model.browserVisible)
                }
                if let expectsClippedSelection {
                    try #require(model.activeLibraryWorkspace === library && library.retainsClippedSelection)
                    library.retainsClippedSelection = expectsClippedSelection
                }
                let monitor = windowed ? ReplayMainQueue(measureRefreshes: refreshDuringLoad) : nil
                // Follow the playback monitor cadence while the other deck advances offline.
                var refreshes: [ReplayRefresh] = []
                if refreshDuringLoad { refreshes.reserveCapacity(8) }
                let refresh = refreshDuringLoad ? Task { @MainActor in
                    while !Task.isCancelled {
                        let delay = refreshes.isEmpty ? firstDelay : 33
                        do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                        guard !Task.isCancelled else { return }
                        if timing?.refreshNumber == refreshes.count + 1 {
                            cue?.schedule(model: model, pass: pass)
                        }
                        refreshes.append(ReplayRefresh(model: model, layoutWindow: layoutAfterRefresh ? window : nil))
                    }
                } : nil
                defer { refresh?.cancel() }
                layoutProbe?.begin(layers: window?.contentView?.layer)
                if let cueAfterCommitMS, let cue {
                    cue.arm(model: model, after: .transportCommitted, offsetMS: cueAfterCommitMS)
                } else if let cueAfterDeckRequestMS, let cue {
                    cue.arm(model: model, after: .loadRequested, offsetMS: cueAfterDeckRequestMS)
                } else if timing?.refreshNumber == nil {
                    cue?.schedule(model: model, pass: pass, prepared: clockedSelectionCue)
                }
                defer {
                    if cueAfterCommitMS != nil || cueAfterDeckRequestMS != nil {
                        model.performanceHealth.replayLoadAnchor = nil
                    }
                }
                #if DEBUG
                    catalogueBrowse?.beginLoad()
                #endif
                let selection = windowed ? ReplayLayoutSample() : nil
                monitor?.selection = selection
                if let selection {
                    catalogueBrowse?.markTimeline("selection", load: ordinal, at: selection.uptimeSeconds)
                }
                if let slider {
                    try slider.send(.leftMouseUp, upward: 50)
                } else {
                    loadCommand()
                }
                if sliderRoute != nil {
                    try #require(model.pendingNativeSelection[.a]?.id == item.id && !model.browserVisible)
                }
                let catalogueRevision = try closedCatalogue?.refresh(model)
                if selectionLayout != .scheduled, let window, let selection {
                    let returned = selectionLayout == nil ? ReplayLayoutSample() : nil
                    let host = try #require(window.contentView)
                    host.layoutSubtreeIfNeeded()
                    let mounted = ReplayLayoutSample()
                    monitor?.mounted = mounted
                    if let returned {
                        let elapsed = Double(mounted.uptime - selection.uptime) / 1e6
                        mounted.report(selection: selection, returned: returned, load: ordinal)
                        print("Selection to first Mac layout source=\(index) pass=\(pass) ms=\(elapsed)")
                    }
                }
            #else
                loadCommand()
            #endif
            #expect(model.pendingNativeSelection[.a]?.id == item.id && !model.browserVisible)
            if useDetail || useSavedIDs || highlight { #expect(model.selectedTrackID == nil) }
            var pendingSavedPreview: (time: Double, bins: Int)?
            #if os(macOS)
                var verifiedPendingTrack: Track?
            #endif
            for block in 0..<36 {
                #if os(macOS)
                    if block == 0 { monitor?.renderStart = ReplayLayoutSample() }
                #endif
                if rendersOnMainActor { _ = playback.core.renderOffline(frames: 512) }
                #if os(macOS)
                    if block == 0 { monitor?.renderEnd = ReplayLayoutSample() }
                #endif
                try await Task.sleep(for: .milliseconds(3))
                if samplesSavedPreview, pendingSavedPreview == nil, model.pendingNativeSelection[.a]?.id == item.id,
                    let preview = model.pendingNativeWaveforms[.a], preview.analysis.waveformDecodedFrames == nil,
                    !preview.analysis.waveform.isEmpty
                {
                    pendingSavedPreview = (ProcessInfo.processInfo.systemUptime, preview.analysis.waveform.count)
                    #if os(macOS)
                        if checksPendingSavedWaveform { verifiedPendingTrack = preview }
                    #endif
                }
            }
            #if os(macOS)
                try await cue?.waitForClockedCue()
                if browserStart != nil { try #require(library.panel.isAtClosedStop) }
                if let libraryHold {
                    await model.flushNativeMusicLoads()
                    #expect(playback.core.snapshot()?.a.phase == .ready)
                    libraryRelease?.signal()
                    libraryRelease = nil
                    let releasedByReplay = await libraryHold.value
                    #expect(releasedByReplay)
                    print("Replay retained load finished with library held=\(releasedByReplay)")
                }
            #endif
            let flushStarted = ProcessInfo.processInfo.systemUptime
            await model.flushWrites()
            let writesFinished = ProcessInfo.processInfo.systemUptime
            #if os(macOS)
                if let refresh {
                    monitor?.writesCompleted = ReplayLayoutSample()
                    refresh.cancel()
                    #expect(refreshes.count >= 2)
                }
            #endif
            if windowed {
                print("Replay writes load=\(ordinal) ms=\((writesFinished - flushStarted) * 1000)")
            }
            model.refreshPlayback()
            let state = try #require(playback.core.snapshot())
            let report = try #require(model.performanceHealth.report.nativeLoads.last)
            try #require(state.a.phase == .ready && report.deck == .a)
            try #require(playback.core.asset(generation: state.a.generation)?.isStreamed == true)
            #if os(macOS)
                if checkContactsThisLoad { try #require(checkedContacts) }
                if withPads { #expect(model.hotcuePadsVisible.contains(.a)) }
                if withPeerPads { #expect(model.hotcuePadsVisible.contains(.b)) }
            #endif
            #expect(state.b.generation == before.generation && state.b.phase == .playing && state.b.loopEnabled)
            #expect(!peerRead.invalidated)
            if pass == 0 { identities[index] = report.sourceIdentity }
            #expect(identities[index] != nil && identities[index] == report.sourceIdentity)
            let newRegistration = pass == 0 && registered == nil
            #expect(report.stages.contains { $0.name == (newRegistration ? "registrationRequested" : "registrationReused") })
            peakBytes = max(peakBytes, tdj_stream_reserved_pcm_bytes())
            let start = try #require(report.stages.first?.uptimeSeconds)
            if windowed {
                #expect(report.audioFingerprint == source.fingerprint)
                if samplesSavedPreview {
                    if let pendingSavedPreview {
                        let opening = report.stages.first { $0.name == "openingReturned" }
                        let openingMS = opening.map { String(($0.uptimeSeconds - start) * 1000) } ?? "unreported"
                        let sampledMS = (pendingSavedPreview.time - start) * 1000
                        print("Mac saved waveform sample load=\(ordinal) bins=\(pendingSavedPreview.bins) "
                            + "observedMS=\(sampledMS) openingReturnedMS=\(openingMS)")
                    } else {
                        print("Mac saved waveform sample load=\(ordinal) observed=false")
                    }
                }
                if checksPendingSavedWaveform {
                    let preview = try #require(verifiedPendingTrack)
                    let observed = try #require(pendingSavedPreview)
                    let resolved = try #require(report.stages.first { $0.name == "sourceResolved" })
                    let saved = try #require(verifiedWaveforms?[index])
                    #expect(observed.time < resolved.uptimeSeconds)
                    #expect(preview.id == originalTrack?.id)
                    #expect(preview.analysis.waveform == saved)
                }
                if ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_WAVEFORM_HANDOFF"] == "1" {
                    let pending = try #require(report.stages.first { $0.name == "pendingMounted" })
                    let pendingCPU = try #require(report.mainCPUToPendingMountSeconds)
                    let waveform = try #require(report.stages.first { $0.name == "waveformMounted" })
                    let full = try #require(report.stages.first { $0.name == "fullWaveformMounted" })
                    #expect(pending.mainThread && waveform.mainThread && full.mainThread)
                    #expect(pending.uptimeSeconds <= waveform.uptimeSeconds && waveform.uptimeSeconds <= full.uptimeSeconds)
                    #expect(pendingCPU >= 0 && pendingCPU <= pending.uptimeSeconds - start + 0.001)
                    print("Mac waveform handoff load=\(ordinal) pendingMS=\((pending.uptimeSeconds - start) * 1000) "
                        + "waveformMS=\((waveform.uptimeSeconds - start) * 1000) "
                        + "fullMS=\((full.uptimeSeconds - start) * 1000)")
                    print("Mac pending mount CPU load=\(ordinal) cpuMS=\(pendingCPU * 1000)")
                    let openingStages = report.stages.filter { stage in
                        switch stage.name {
                        case "previewReady", "openingWorkerResumed", "sourceResultReceived", "openingReturned": true
                        default: false
                        }
                    }
                    if !openingStages.isEmpty {
                        let precise = openingStages.map { "\($0.name)=\(($0.uptimeSeconds - start) * 1000)" }
                        print("Mac opening stages in ms", ordinal, precise.joined(separator: " "))
                    }
                    let browserStages = report.stages.filter { $0.name.hasPrefix("browser") }
                    if !browserStages.isEmpty {
                        let precise = browserStages.map { "\($0.name)=\(($0.uptimeSeconds - start) * 1000)" }
                        print("Mac browser stages in ms", ordinal, precise.joined(separator: " "))
                    }
                }
                let stages = report.stages.map { "\($0.name)=\(Int(($0.uptimeSeconds - start) * 1000))" }
                print("Mac load stages in ms", ordinal, stages.joined(separator: " "))
                let contexts = report.stages.map { "\($0.name)=\($0.thread)/\($0.mainThread ? "main" : "worker")" }
                print("Mac load threads", ordinal, contexts.joined(separator: " "))
                let handoff = report.stages.filter { $0.name == "loadRequested" || $0.name.hasPrefix("transport") }
                let precise = handoff.map { "\($0.name)=\(($0.uptimeSeconds - start) * 1000)" }
                print("Mac transport stages in ms", ordinal, precise.joined(separator: " "))
            }
            let finish = try #require(report.stages.first { $0.name == "transportCommitted" }?.uptimeSeconds)
            #if os(macOS)
                if let sliderRoute, let selection {
                    print("Mac load input load=\(ordinal) route=\(sliderRoute.rawValue) deck=a "
                        + "toSelectionMS=\((start - selection.uptimeSeconds) * 1000)")
                }
                catalogueBrowse?.markTimeline("transportCommitted", load: ordinal, at: finish)
                catalogueBrowse?.markTimeline("writesFinished", load: ordinal, at: writesFinished)
                monitor?.finish(from: start, commit: finish, writesFinished: writesFinished, load: ordinal)
                if let sourceWaitMS {
                    try monitor?.reportSourceWait(load: ordinal, start: start, stages: report.stages, delayMS: sourceWaitMS)
                }
                if refreshDuringLoad {
                    print("Mac playback refreshes load=\(ordinal) count=\(refreshes.count) firstDelayMS=\(firstDelay)")
                    for sample in refreshes { monitor?.report(sample, start: start, load: ordinal) }
                }
                try cue?.check(
                    load: ordinal, start: start, commit: finish, end: writesFinished,
                    refreshes: refreshes, actual: state.b.mixer.cue, stages: report.stages, queue: monitor)
                if let expectsClippedSelection {
                    let displayed = model.libraryTrackSelection.displayedID
                    try #require(displayed == (expectsClippedSelection ? highlightID : nil))
                    library.retainsClippedSelection = true
                }
                if loadsFromPlaylist {
                    print("Replay clipped selection load=\(ordinal) retained=\(model.libraryTrackSelection.displayedID != nil)")
                }
                if withHints { #expect(model.library.track(for: item.source)?.grid?.bpm == 124) }
            #endif
            print("Replay source=\(index) pass=\(pass) ms=\((finish - start) * 1000) peerChanged=\(peerRead.invalidated) pcmBytes=\(tdj_stream_reserved_pcm_bytes()) fileOpeningMatches=\(report.audioFingerprint == source.fingerprint)")
            if registered != nil {
                let saved = try #require(originalTrack)
                let current = try #require(model.track(.a))
                // Check coverage separately. A complete analysis can retain the existing grid.
                let deep = try #require(current.analysis.deepBeatAnalysis)
                #expect(deep.profile == .current && deep.coveredFrames == saved.analysis.frameCount)
                #expect(deep.audio == AnalysisAudioIdentity(saved.analysis) && deep == saved.analysis.deepBeatAnalysis)
                #expect(current.grid == saved.grid && current.preparation.correctedKey == saved.preparation.correctedKey)
                #expect(current.id == saved.id && report.sourceIdentity == saved.nativePlaybackIdentity)
                let display = try #require(model.waveformTrack(.a))
                let visible = display.analysis.waveform.count
                #expect(display.id == saved.id && visible > 0)
                if let verifiedWaveforms {
                    #expect(display.analysis.waveform == verifiedWaveforms[index])
                }
                let sections = model.arrangements[current]?.sections.count ?? 0
                let cueBank = model.performance.cues[current.id]
                let cues = cueBank?.values.filter {
                    $0.category != .grid && $0.fits(before: Double(saved.analysis.frameCount))
                }.count ?? 0
                #if os(macOS)
                    if ProcessInfo.processInfo.environment["TDJ_MIX_REPLAY_GRID_CUE"] == "1" {
                        #expect(saved.traktorPreparation == nil)
                        let grid = try #require(saved.grid)
                        let markers = cueBank?.values.filter { $0.category == .grid } ?? []
                        #expect(markers.map(\.frame) == [grid.anchorFrame])
                        print("Registered grid cue load=\(ordinal) frame=\(grid.anchorFrame) count=\(markers.count)")
                    }
                #endif
                print("Registered mix load=\(ordinal) bins=\(current.analysis.waveform.count) visible=\(visible) "
                    + "sections=\(sections) cues=\(cues)")
                if expectsArrangements?[index] == true {
                    #expect(sections > 0 && cues > 0)
                    #expect(model.arrangementVersions[try #require(current.arrangementSource)]
                        == MusicalStructureAnalyzer.version)
                    #if os(macOS)
                        if checksPendingSavedWaveform && (sections == 0 || cues == 0) {
                            let source = try #require(current.arrangementSource)
                            let clock = ContinuousClock()
                            let deadline = clock.now + .milliseconds(250)
                            let missingAt = ProcessInfo.processInfo.systemUptime
                            while model.arrangementVersions[source] != MusicalStructureAnalyzer.version,
                                clock.now < deadline
                            {
                                try await clock.sleep(for: .milliseconds(2))
                            }
                            let ready = model.arrangementVersions[source] == MusicalStructureAnalyzer.version
                            let lateSections = model.arrangements[source]?.sections.count ?? 0
                            let lateCues = model.performance.cues[current.id]?.values.count ?? 0
                            let observedAt = ProcessInfo.processInfo.systemUptime
                            print("Mac saved arrangement after Ready load=\(ordinal) ready=\(ready) "
                                + "sections=\(lateSections) cueSlots=\(lateCues) "
                                + "afterCommitMS=\((observedAt - finish) * 1000) "
                                + "afterCheckMS=\((observedAt - missingAt) * 1000)")
                        }
                    #endif
                }
            }
            #if os(macOS)
                try layoutProbe?.report(from: start, through: writesFinished, load: ordinal)
                #if DEBUG
                    if ordinal == 0 { catalogueBrowse?.report("load") }
                    catalogueBrowse?.reportLoad(ordinal)
                #endif
                if let catalogueRevision, let window {
                    try await settleWindow(milliseconds: 250)
                    try #require(!model.browserVisible)
                    #if DEBUG
                        closedCatalogue?.checkClosed(revision: catalogueRevision, load: ordinal)
                    #endif
                    model.showLibrary(fullyExpanded: true)
                    window.contentView?.layoutSubtreeIfNeeded()
                    #if DEBUG
                        try await closedCatalogue?.checkReopened(revision: catalogueRevision, load: ordinal)
                    #else
                        try #require(model.browserVisible && model.musicLibraryCatalogVersion == catalogueRevision)
                        print("Mac catalogue revision load=\(ordinal) revision=\(catalogueRevision) reopened=true")
                    #endif
                }
            #endif
        }
        if registered != nil {
            let parked = ReplayRead()
            let preview = withObservationTracking {
                model.waveformTrack(.a)?.analysis.waveform.count
            } onChange: { parked.record() }
            await model.flushWaveforms()
            let analysis = try #require(model.track(.a)?.analysis)
            let step = Int64(analysis.waveformFramesPerBin)
            try #require(step > 0)
            #expect(analysis.waveform.count == Int((analysis.frameCount + step - 1) / step))
            #expect(analysis.waveformDecodedFrames == nil)
            let display = try #require(model.waveformTrack(.a)?.analysis)
            #expect(display.waveform.count == analysis.waveform.count && display.waveformDecodedFrames == nil)
            if preview != display.waveform.count { #expect(parked.invalidated) }
            print("Parked waveform initial=\(preview ?? 0) full=\(display.waveform.count) changed=\(parked.invalidated)")
        }
        #if os(macOS)
            if let waveformFrames, let host = window?.contentView {
                try await settleWindow(milliseconds: 700)
                host.layoutSubtreeIfNeeded()
                let prepared = waveformFrames.preparedRasterCount(in: host)
                let delivered = waveformFrames.frames.waveformTiming.single
                try #require(prepared == (waveformFrames.mode == .scrolling ? 2 : 0))
                try #require(waveformFrames.mode != .scrolling || delivered.intervals > 0)
                print("Mac waveform after handoff rasterSurfaces=\(prepared) peerFrameIntervals=\(delivered.intervals) "
                    + "peerFrameGapMS=\(delivered.maximumIntervalSeconds * 1000)")
                waveformFrames.stop()
            }
            if let audio = clockedAudio, let reference = clockedReference {
                audio.stop()
                playback.setClockedReplayOutput(false)
                reference.playback.setClockedReplayOutput(false)
                clockedAudio = nil
                try audio.report()
                let counts = reference.playback.core.streamingSummary()
                #expect(counts.sourceReadMisses == 0 && counts.missingOutputFrames == 0 && counts.ioErrors == 0)
                reference.stopAudio()
                await reference.finishForShutdown()
            }
        #endif
        let summary = playback.core.streamingSummary()
        if !provider.savedCatalogue.items.isEmpty {
            #expect(model.musicLibraryCatalog?.items.count == provider.savedCatalogue.items.count)
            #expect(model.library.tracks.count == savedCount + (registered == nil ? identities.count : 0) + 1)
        }
        #expect(summary.sourceReadMisses == 0)
        #expect(summary.missingOutputFrames == 0)
        #expect(summary.ioErrors == 0)
        print("Replay peak sampled PCM bytes=\(peakBytes) readMisses=\(summary.sourceReadMisses) "
            + "missingFrames=\(summary.missingOutputFrames) ioErrors=\(summary.ioErrors)")
        #if os(macOS)
            if let removed = deferredCatalogueRemovals {
                let beforeEnd = Set(model.library.tracks.map(\.id))
                model.stopAudio()
                try #require(model.canEndPerformance)
                model.endPerformance()
                let deadline = ContinuousClock.now + .seconds(15)
                while model.library.tracks.count == beforeEnd.count, ContinuousClock.now < deadline {
                    try await Task.sleep(for: .milliseconds(20))
                }
                let remaining = Set(model.library.tracks.map(\.id))
                let archive = root.appendingPathComponent("UnavailableTracks")
                let receipts = try FileManager.default.contentsOfDirectory(at: archive, includingPropertiesForKeys: nil)
                let unavailable = try receipts.flatMap { try JSONDecoder().decode([Track].self, from: Data(contentsOf: $0)) }
                try #require(beforeEnd.count - remaining.count == removed)
                try #require(Set(unavailable.map(\.id)) == beforeEnd.subtracting(remaining))
                try #require(registered?.allSatisfy { model.preparedTrack(for: $0) != nil } == true)
                print("Mac catalogue cleanup after performance before=\(beforeEnd.count) after=\(remaining.count) archived=\(removed)")
            }
            window?.contentView = nil
            if windowed { try await Task.sleep(for: .milliseconds(100)) }
        #endif
        model.stopAudio()
        await model.finishForShutdown()
    }
    for _ in 0..<100 {
        if tdj_stream_reserved_pcm_bytes() == initialBytes { break }
        try await Task.sleep(for: .milliseconds(20))
    }
    print("After shutdown initial=\(initialBytes) remaining=\(tdj_stream_reserved_pcm_bytes()) "
        + "sessionAlive=\(session != nil) controllerAlive=\(controller != nil)")
    #expect(tdj_stream_reserved_pcm_bytes() == initialBytes)
    #expect(session == nil)
    #expect(controller == nil)
}
