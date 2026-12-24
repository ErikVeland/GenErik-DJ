import AVFoundation
import CTDJAudioSource
import CTDJTransport
import Foundation
import Observation
@testable import TDJCore
import Testing

@testable import TDJInterface

@MainActor final class DirectNativeLibrary: LocalMusicLibraryProviding {
    let item: MusicLibraryItem
    var exports = 0
    var directOpens = 0
    var failOpening = false
    var openingGate: AsyncStream<Void>?
    init(url: URL, duration: Double = 0) {
        item = .init(
            source: .init(platform: .iosMusic, persistentID: "direct-first-use"), title: "Direct first use",
            artist: "Fixture", duration: duration, assetURL: url, availability: .available)
    }
    func catalog() async throws -> MusicLibraryCatalog { .init(items: [item], playlists: []) }
    func playbackSource(_ item: MusicLibraryItem) async throws -> PreparedMusicLibraryAudio? {
        directOpens += 1
        if let openingGate { for await _ in openingGate {} }
        try Task.checkCancellation()
        if failOpening { throw MusicLibraryError.missingAudio }
        return .init(url: try #require(item.assetURL), metadata: .init(item: item))
    }
    func prepare(_ item: MusicLibraryItem, in directory: URL) async throws -> PreparedMusicLibraryAudio {
        exports += 1
        return .init(url: try #require(item.assetURL), metadata: .init(item: item))
    }
}

@MainActor private func directNativeModel() async throws -> (ReplicaModel, DirectNativeLibrary, URL) {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let provider = DirectNativeLibrary(
        url: base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav"))
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let model = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    await model.refreshMusicLibrary()
    return (model, provider, root)
}

@Test @MainActor func earlyNativeSelectionOpensAudioBeforeAdoptingTheWorkspace() async throws {
    let (first, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    first.loadNativeMusic(provider.item, deck: .a)
    await first.flushWrites()
    let saved = try #require(first.track(.a))
    let cue = PerformanceCue(frame: 44_100.25)
    first.performance.cues[saved.id] = [0: cue]
    await first.flushPerformanceWrites()
    await first.finishForShutdown()

    let held = DirectNativeLibrary(url: try #require(provider.item.assetURL))
    let opening = AsyncStream<Void>.makeStream()
    held.openingGate = opening.stream
    defer { opening.continuation.finish() }
    let reopened = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: held, deferWorkspaceLoad: true)
    #expect(!reopened.workspaceReady)
    reopened.loadNativeMusic(held.item, deck: .a)
    let deadline = ContinuousClock.now + .seconds(3)
    while held.directOpens == 0, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(1))
    }
    try #require(held.directOpens == 1)
    #expect(!reopened.workspaceReady)
    #expect(reopened.pendingNativeSelection[.a]?.id == held.item.id)
    reopened.pressPlay(deck: .a)
    #expect(reopened.playWhenReady.contains(.a))

    opening.continuation.finish()
    await reopened.flushWrites()
    #expect(reopened.workspaceReady)
    #expect(reopened.track(.a)?.id == saved.id)
    #expect(reopened.performance.cues[saved.id]?[0] == cue)
    #expect(reopened.playback.core.snapshot()?.a.phase == .playing)
    #expect(reopened.playback.core.renderOffline(frames: 512).left.contains { $0 != 0 })
    #expect(held.exports == 0)
    await reopened.finishForShutdown()
}

@Test @MainActor func firstNativeLoadShowsRealWaveformAndAcceptsPlayBeforeExportOrFullPCM() async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let reached = AsyncStream<Void>.makeStream()
    let released = AsyncStream<Void>.makeStream()
    defer { released.continuation.finish() }
    model.playback.loadCheckpoint = { checkpoint in
        if case .decoded = checkpoint {
            reached.continuation.yield(())
            for await _ in released.stream {}
        }
    }
    model.showLibrary()
    model.loadNativeMusic(provider.item, deck: .a)
    model.pressPlay(deck: .a)
    for await _ in reached.stream { break }
    let initial = try #require(model.track(.a))
    #expect(provider.directOpens == 1 && provider.exports == 0)
    #expect(initial.analysis.musicalAnalysisDeferred == true)
    #expect(initial.analysis.waveform.count == 50)
    #expect(initial.analysis.waveformDecodedFrames == 22050)
    #expect(model.playWhenReady.contains(.a))
    let browserVisibleBeforeAudioCommit = model.browserVisible
    #expect(!browserVisibleBeforeAudioCommit)
    #expect(!FileManager.default.fileExists(atPath: BandWaveforms.cacheURL(track: initial, store: model.store).path))
    model.showLibrary()
    released.continuation.finish()
    await model.flushWrites()
    #expect(model.playback.core.snapshot()?.a.phase == .playing, "Status: \(model.status)")
    #expect(model.browserVisible)
    #expect(provider.exports == 0)
    let generation = model.playback.generations[.a]
    let cue = PerformanceCue(frame: 88200)
    model.performance.cues[initial.id] = [2: cue]
    model.savePerformance()
    let manual = try BeatGrid(bpm: 123, anchorFrame: 441, sampleRate: initial.analysis.sampleRate)
    model.saveGrid(manual, deck: .a)
    #expect(model.track(.a)?.analysis.waveformDecodedFrames != nil)
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    let stopped = model.playback.core.snapshot()?.a.phase
    try #require(stopped == .paused)
    let core = model.playback.core
    #expect(core.performanceWorkGate.isProtected)
    #expect(WaveformWork.isPaused(core))
    #expect(!WaveformWork.isPaused(core, scope: .stoppedDecks))
    await model.flushNativeWaveforms()
    #expect(core.performanceWorkGate.isProtected, "Waveform completion must not end the performance.")
    let displayed = try #require(model.track(.a))
    var compact = displayed
    compact.analysis = displayed.analysis.replacingWaveform([])
    #expect(displayed.analysis.waveformDecodedFrames == nil)
    #expect(displayed.analysis.waveform.count > 50)
    #expect(displayed.analysis.waveformReference != nil)
    #expect(try model.store.hydrate(compact).analysis.waveform == displayed.analysis.waveform)
    #expect(model.playback.generations[.a] == generation)
    model.endPerformance()
    try #require(!core.performanceWorkGate.isProtected)
    await model.flushWrites()
    await model.flushDeckAnalysis()
    #expect(provider.exports == 1)
    #expect(model.track(.a)?.id == initial.id)
    #expect(model.track(.a)?.analysis.musicalAnalysisDeferred != true)
    #expect(model.performance.cues[initial.id]?[2] == cue)
    #expect(model.track(.a)?.grid == manual)
    #expect(model.playback.generations[.a] == generation)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func delayedMusicLoadKeepsTheNewestBrowserHighlight(returnToOriginal: Bool) async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let opening = AsyncStream<Void>.makeStream()
    provider.openingGate = opening.stream
    defer { opening.continuation.finish() }
    let first = LibraryBrowserEntry(nativeItem: provider.item, track: nil)
    let second = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "next-song"), title: "Next song",
                                  artist: "Fixture", assetURL: provider.item.assetURL, availability: .available)
    let next = LibraryBrowserEntry(nativeItem: second, track: nil)
    let dismissals = BrowserFreezeCounter()
    let subscription = model.browserLoadDismissals.sink { dismissals.increment() }
    defer { subscription.cancel() }

    model.showLibrary(fullyExpanded: true)
    model.selectedTrackID = first.id
    model.loadLibraryEntry(first, deck: .a)
    try #require(model.browserVisible && model.pendingNativeSelection[.a]?.id == provider.item.id)
    model.selectedTrackID = next.id
    if returnToOriginal { model.selectedTrackID = first.id }
    model.pressPlay(deck: .a)
    #expect(model.playWhenReady.contains(.a))
    opening.continuation.finish()
    await model.flushWrites()

    #expect(model.track(.a)?.musicLibrarySources == [provider.item.source])
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    #expect(model.playback.core.renderOffline(frames: 512).left.contains { $0 != 0 })
    #expect(model.browserVisible)
    #expect(model.selectedTrackID == (returnToOriginal ? first.id : next.id))
    #expect(model.dismissedLibrarySelectionID == nil)
    #expect(dismissals.value == 0)
    await model.finishForShutdown()
}

enum PendingMusicBrowserResize: CaseIterable {
    case none, alreadyDragging, startedWhileOpening, finishedWhileOpening, adjustedWhileOpening
}

@Test(arguments: PendingMusicBrowserResize.allCases) @MainActor
func delayedMusicLoadPreservesBrowserResize(resize: PendingMusicBrowserResize) async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let opening = AsyncStream<Void>.makeStream()
    provider.openingGate = opening.stream
    defer { opening.continuation.finish() }
    let library = WorkspaceLibrary()
    model.activeLibraryWorkspace = library
    library.panel.updateViewport(width: 1112, height: 774, presented: false)
    library.panel.apply(.browse)
    let dismissals = BrowserFreezeCounter()
    let subscription = model.browserLoadDismissals.sink {
        dismissals.increment()
        library.panel.setPresented(false)
    }
    defer { subscription.cancel() }

    let entry = LibraryBrowserEntry(nativeItem: provider.item, track: nil)
    model.showLibrary()
    model.selectedTrackID = entry.id
    if resize == .alreadyDragging {
        library.panel.beginDrag()
        library.panel.updateDrag(translation: -100)
    }
    model.loadLibraryEntry(entry, deck: .a)
    try #require(model.pendingNativeSelection[.a]?.id == provider.item.id && model.browserVisible)
    let deadline = ContinuousClock.now + .seconds(3)
    while provider.directOpens == 0, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(1))
    }
    try #require(provider.directOpens == 1)

    switch resize {
    case .none, .alreadyDragging:
        break
    case .startedWhileOpening, .finishedWhileOpening:
        library.panel.beginDrag()
        library.panel.updateDrag(translation: -100)
        if resize == .finishedWhileOpening { library.panel.endDrag(velocity: 0) }
    case .adjustedWhileOpening:
        library.panel.adjust(by: -100)
    }
    let extent = library.panel.extent
    let dragging = library.panel.isDragging
    model.pressPlay(deck: .a)
    #expect(model.playWhenReady.contains(.a))
    opening.continuation.finish()
    await model.flushWrites()

    #expect(model.track(.a)?.musicLibrarySources == [provider.item.source])
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    #expect(model.playback.core.renderOffline(frames: 512).left.contains { $0 != 0 })
    #expect(provider.directOpens == 1 && provider.exports == 0)
    if resize == .none {
        #expect(!model.browserVisible && library.panel.isAtClosedStop && dismissals.value == 1)
        #expect(model.selectedTrackID == nil && model.dismissedLibrarySelectionID == entry.id)
    } else {
        #expect(model.browserVisible && library.panel.extent == extent && library.panel.isDragging == dragging)
        #expect(model.selectedTrackID == entry.id && model.dismissedLibrarySelectionID == nil && dismissals.value == 0)
        if dragging {
            library.panel.updateDrag(translation: -140)
            #expect(library.panel.extent == extent - 40)
            library.panel.endDrag(velocity: 0)
        }
    }
    await model.finishForShutdown()
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
func incomingWaveformDoesNotTakeTouchesBeforeAudioAcceptsTheLoad(overview: Bool) async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = model.playback
    model.loadNativeMusic(provider.item, deck: .a)
    await model.flushWrites()
    model.loadNativeMusic(provider.item, deck: .b)
    await model.flushWrites()
    let track = try #require(model.track(.a))
    let rate = track.analysis.sampleRate
    model.setLoop(start: 0, end: 4 * rate, deck: .b)
    await playback.flushSourcePreparations()
    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    _ = playback.core.renderOffline(frames: 512)
    let before = try #require(playback.core.snapshot())
    try #require(before.a.phase == .ready && before.a.sourceFrame == 0)
    try #require(before.b.phase == .playing && before.b.loopEnabled)
    let outgoing = try #require(model.loadIdentity(.a))

    let reached = AsyncStream<Void>.makeStream()
    let released = AsyncStream<Void>.makeStream()
    defer { released.continuation.finish() }
    playback.loadCheckpoint = { checkpoint in
        if case .decoded = checkpoint {
            reached.continuation.finish()
            for await _ in released.stream {}
        }
    }
    model.showLibrary()
    model.loadNativeMusic(provider.item, deck: .a)
    for await _ in reached.stream {}
    let incoming = try #require(model.loadIdentity(.a))
    try #require(incoming != outgoing && model.unacceptedLoadFrame(.a) == 0)
    try #require(model.pendingNativeSelection[.a] == nil && model.pendingNativeWaveforms[.a] == nil)
    try #require(playback.core.snapshot()?.a.generation == before.a.generation)
    #expect(!model.browserVisible)

    let stripe = StripeGestureSession()
    let detail = WaveformGestureSession()
    let first = SurfacePoint(id: 1, x: 0.75, y: 0.5)
    let second = SurfacePoint(id: 2, x: 0.9, y: 0.5)
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        let event = SurfaceEvent(phase: phase, points: points, ending: ending)
        if overview {
            stripe.handle(event, model: model, deck: .a, visibleSeconds: 4, width: 400, height: 40) { _ in }
        } else {
            detail.handle(event, model: model, deck: .a, span: 4 * rate)
        }
    }
    send(.began, [first])
    #expect(!model.previewing.contains(.a) && model.viewport[.a] == 0)
    send(.ended, [first], ending: [1])
    await playback.flushSourcePreparations()
    #expect(playback.core.snapshot()?.a.sourceFrame == before.a.sourceFrame)

    send(.began, [first])
    playback.loadCheckpoint = nil
    released.continuation.finish()
    await model.flushWrites()
    let committed = try #require(playback.core.snapshot()?.a)
    try #require(committed.generation != before.a.generation && committed.phase == .ready)
    send(.began, [first, second])
    send(.ended, [first, second], ending: [1, 2])
    await playback.flushSourcePreparations()
    #expect(!model.previewing.contains(.a) && model.viewport[.a] == 0)
    #expect(playback.core.snapshot()?.a.sourceFrame == 0)

    send(.began, [first])
    send(.ended, [first], ending: [1])
    await playback.flushSourcePreparations()
    let after = try #require(playback.core.snapshot())
    let target = overview ? Double(track.analysis.frameCount) * first.x : rate
    #expect(after.a.generation == committed.generation && after.a.sourceFrame == target)
    #expect(after.b.generation == before.b.generation && after.b.phase == .playing)
    #expect(after.b.sourceFrame == before.b.sourceFrame && after.b.loopEnabled)
    #expect(after.b.loopStart == before.b.loopStart && after.b.loopEnd == before.b.loopEnd)
    await model.finishForShutdown()
}

@Test @MainActor func nativePreviewStaysVisibleUntilThePlaybackTaskStarts() async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let gate = AsyncStream<Void>.makeStream()
    defer { gate.continuation.finish() }
    model.playbackLoads = Task { for await _ in gate.stream {} }
    model.playback.loadCheckpoint = { [weak model] checkpoint in
        if case .decoded = checkpoint {
            #expect(model?.pendingNativeWaveforms[.a] == nil)
        }
    }
    model.loadNativeMusic(provider.item, deck: .a)
    let deadline = ContinuousClock.now + .seconds(3)
    while model.nativeMusic.rootLoads.isEmpty, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(1))
    }
    try #require(!model.nativeMusic.rootLoads.isEmpty)
    #expect(model.track(.a) == nil)
    #expect(model.pendingNativeSelection[.a]?.source == provider.item.source)
    let preview = try #require(model.pendingNativeDetailWaveform(.a) ?? model.pendingNativeWaveforms[.a])
    #expect(!preview.analysis.waveform.isEmpty)
    #expect(preview.musicLibrarySources?.contains(provider.item.source) == true)
    #expect(model.pendingNativeWaveforms[.b] == nil)
    model.pressPlay(deck: .a)
    #expect(model.playWhenReady.contains(.a))
    gate.continuation.finish()
    await model.flushWrites()
    #expect(model.pendingNativeWaveforms.isEmpty)
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    #expect(model.deckArtworkSource(.a, track: model.track(.a), selection: nil)?.asset == provider.item.assetURL)
    await model.finishForShutdown()
}

@Test(arguments: [DeckID.a, .b]) @MainActor
func nativeHandoffShowsTheIncomingClockBeforeTransportAccepts(deck: DeckID) async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: deck)
    await model.flushWrites()
    let track = try #require(model.track(deck))
    let fileEnd = Double(track.analysis.frameCount)
    model.arrangements[track] = .init(
        sections: [.init(start: 0, end: fileEnd, role: .intro)], landmarks: [],
        musicalEnd: fileEnd, rhythmicEnd: nil)
    model.jump(8 * track.analysis.sampleRate, deck: deck, quantized: false)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    try #require(model.deckTimeValues(deck).elapsed == 8 && model.arrangementCueTimeline(deck: deck) != nil)
    let openingTime = DeckTimeScale(analysis: track.analysis).readout(frame: 0)
    let gate = AsyncStream<Void>.makeStream()
    defer { gate.continuation.finish() }
    model.playbackLoads = Task { for await _ in gate.stream {} }
    model.playback.loadCheckpoint = { [weak model] checkpoint in
        if let model, case .decoded = checkpoint {
            #expect(model.pendingNativeWaveforms[deck] == nil)
            #expect(model.deckTimeValues(deck) == openingTime)
            #expect(model.arrangementCueTimeline(deck: deck) == nil)
        }
    }

    model.loadNativeMusic(provider.item, deck: deck)
    let deadline = ContinuousClock.now + .seconds(3)
    while model.nativeMusic.rootLoads.isEmpty, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(1))
    }
    try #require(!model.nativeMusic.rootLoads.isEmpty && model.pendingNativeSelection[deck]?.source == provider.item.source)
    try #require(model.pendingNativeWaveforms[deck] != nil)
    #expect(model.deckTimeValues(deck) == openingTime)
    #expect(model.arrangementCueTimeline(deck: deck) == nil)
    gate.continuation.finish()
    await model.flushWrites()
    #expect(model.deckTimeValues(deck) == openingTime && model.arrangementCueTimeline(deck: deck) != nil)
    await model.finishForShutdown()
}

@Test @MainActor func queuedNativePlayDoesNotWaitForLibraryPersistence() async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: model.store.libraryURL, withIntermediateDirectories: false)

    model.loadNativeMusic(provider.item, deck: .a)
    model.pressPlay(deck: .a)
    await model.flushWrites()

    #expect(model.playback.core.snapshot()?.a.phase == .playing, "Status: \(model.status)")
    #expect(model.track(.a)?.analysis.waveformDecodedFrames != nil)
    #expect(model.trackLoadFailures[.a] == nil)
    await model.finishForShutdown()
}

@Test @MainActor func directNativeReplacementCannotConsumeEarlierQueuedPlay() async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: .b)
    model.pressPlay(deck: .b)
    model.loadNativeMusic(provider.item, deck: .b)
    #expect(model.playWhenReady.isEmpty)
    await model.flushWrites()
    #expect(model.playback.core.snapshot()?.b.phase == .ready, "Status: \(model.status)")
    #expect(model.playWhenReady.isEmpty)
    await model.finishForShutdown()
}

@Test(arguments: [DeckID.a, .b]) @MainActor func nativeSelectionAppearsSynchronouslyBeforeAnySourceWork(deck: DeckID)
    async throws
{
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: deck)
    #expect(model.pendingNativeSelection[deck]?.title == "Direct first use")
    #expect(model.pendingNativeSelection[deck]?.artist == "Fixture")
    #expect(model.pendingNativeSelection[deck == .a ? .b : .a] == nil)
    #expect(model.loaded[deck] == nil)
    await model.flushWrites()
    #expect(model.pendingNativeSelection.isEmpty)
    #expect(
        model.track(deck)?.title == "Direct first use",
        "Status: \(model.status); failures: \(model.musicLibraryFailures)")
    await model.finishForShutdown()
}

@Test func nativePlaybackReleasesTheSourceOnceWhenTheDecoderCannotOpenIt() async throws {
    let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
    let cleanups = BrowserFreezeCounter()
    await #expect(throws: (any Error).self) {
        _ = try await NativePlaybackOpening.open(url: missing, sourceIdentity: "missing") { cleanups.increment() }
    }
    #expect(cleanups.value == 1)
}

@Test @MainActor func nativePlaybackOpensWhileCatalogueFilesAreBusy() async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: .a)
    model.pressPlay(deck: .a)
    await model.flushWrites()
    try #require(model.playback.core.snapshot()?.a.phase == .playing)
    let files = model.nativeMusic.files
    let release = DispatchSemaphore(value: 0)
    let entered = AsyncStream<Void>.makeStream()
    let blocker = Task {
        await files.run {
            entered.continuation.finish()
            // The timeout releases the queue if playback still waits for it.
            return release.wait(timeout: .now() + 3) == .success
        }
    }
    for await _ in entered.stream {}
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "other"), title: "Replacement",
        artist: "Fixture", assetURL: provider.item.assetURL, availability: .available)
    model.loadNativeMusic(item, deck: .b)
    await model.flushNativeMusicLoads()
    let snapshot = model.playback.core.snapshot()
    release.signal()
    let openedWhileBusy = await blocker.value
    #expect(openedWhileBusy)
    #expect(snapshot?.a.phase == .playing && snapshot?.b.phase == .ready)
    #expect(model.playback.core.renderOffline(frames: 512).left.contains { $0 != 0 })
    let trace = try #require(model.performanceHealth.report.nativeLoads.last)
    let resolved = try #require(trace.stages.first { $0.name == "sourceResolved" })
    let access = try #require(trace.stages.first { $0.name == "sourceAccessStart" })
    let opening = try #require(trace.stages.first { $0.name == "decoderStart" })
    #expect(!access.mainThread && !opening.mainThread)
    #expect(resolved.uptimeSeconds <= access.uptimeSeconds && access.uptimeSeconds <= opening.uptimeSeconds)
    print("Source resolution to decoder start in ms", (opening.uptimeSeconds - resolved.uptimeSeconds) * 1000)
    model.stopAudio()
    await model.finishForShutdown()
}

@Test @MainActor func longNativeMixShowsPendingDeckWhileSourceIsBlockedAndPeerKeepsPlaying() async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: .a)
    model.pressPlay(deck: .a)
    await model.flushWrites()
    try #require(model.playback.core.snapshot()?.a.phase == .playing)

    let blocked = AsyncStream<Void>.makeStream()
    defer { blocked.continuation.finish() }
    provider.openingGate = blocked.stream
    let mix = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "long-mix"), title: "Long mix",
        artist: "Fixture", duration: 64 * 60, assetURL: provider.item.assetURL, availability: .available)
    model.showLibrary()
    model.loadNativeMusic(mix, deck: .b)

    #expect(!model.browserVisible)
    #expect(model.pendingNativeSelection[.b]?.id == mix.id)
    #expect(model.preparingNativeMusic.contains(.b))
    #expect(model.loaded[.b] == nil)
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    #expect(model.playback.core.renderOffline(frames: 512).left.contains { $0 != 0 })

    model.showLibrary()
    blocked.continuation.finish()
    await model.flushWrites()
    #expect(model.browserVisible)
    #expect(model.track(.b)?.title == mix.title)
    let trace = try #require(model.performanceHealth.report.nativeLoads.last)
    #expect(trace.deck == .b && trace.peerPlaying)
    #expect(trace.audioFingerprint != nil)
    let stages = trace.stages.map(\.name)
    #expect(stages.starts(with: [
        "selection", "pendingPublished", "browserDismissalStarted", "browserSearchReleaseStarted",
        "browserDismissalReturned", "providerRequested", "sourceResolved",
    ]))
    let transportStages = trace.stages.filter { $0.name.hasPrefix("transport") }
    #expect(transportStages.map(\.name) == [
        "transportRequested", "transportAssetWorkerStarted", "transportAssetWorkerFinished", "transportAssetReady",
        "transportSourceRequested", "transportSourceWorkerReady", "transportSourceReady", "transportCommandSubmitted",
        "transportCommitted",
    ])
    #expect(transportStages.filter { !$0.mainThread }.map(\.name) == [
        "transportAssetWorkerStarted", "transportAssetWorkerFinished", "transportSourceWorkerReady",
    ])
    #expect(stages.last == "loadReturned")
    #expect(trace.stages.allSatisfy { $0.thread != 0 })
    #expect(trace.stages.first { $0.name == "readStart" }?.mainThread == false)
    #expect(trace.stages.first { $0.name == "transportCommitted" }?.mainThread == true)
    #expect(trace.stages.map(\.uptimeSeconds) == trace.stages.map(\.uptimeSeconds).sorted())
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    await model.finishForShutdown()
}

@Test @MainActor func failedNativeSelectionBlocksPreviousDeckPlaybackUntilSuccessfulLoad() async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: .b)
    await model.flushWrites()
    let previous = model.loaded[.b]
    let replacement = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "replacement"), title: "Replacement", artist: "Next artist",
        assetURL: provider.item.assetURL, availability: .available)
    provider.failOpening = true
    model.loadNativeMusic(replacement, deck: .b)
    #expect(model.pendingNativeSelection[.b]?.title == "Replacement")
    await model.flushWrites()
    #expect(model.pendingNativeSelection.isEmpty)
    #expect(model.loaded[.b] == previous)
    #expect(model.track(.b)?.title == "Direct first use")
    #expect(model.deckArtworkSource(.b, track: model.track(.b), selection: nil)?.asset == provider.item.assetURL)
    #expect(model.trackLoadFailures[.b]?.contains("Replacement") == true)
    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    #expect(model.playback.core.snapshot()?.b.phase == .ready)
    provider.failOpening = false
    model.loadNativeMusic(replacement, deck: .b)
    await model.flushNativeMusicLoads()
    #expect(model.trackLoadFailures[.b] == nil)
    #expect(model.track(.b)?.title == "Replacement")
    await model.finishForShutdown()
}

@Test @MainActor func cancelledNativeSelectionCannotClearItsImmediateReplacement() async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: .b)
    let old = try #require(model.nativeMusic.loads.values.first)
    let gate = AsyncStream<Void>.makeStream()
    provider.openingGate = gate.stream
    defer { gate.continuation.finish() }
    let replacement = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "replacement"), title: "Replacement", artist: "Next artist",
        assetURL: provider.item.assetURL, availability: .available)
    model.loadNativeMusic(replacement, deck: .b)
    #expect(model.pendingNativeSelection[.b]?.title == "Replacement")
    await old.value
    #expect(model.pendingNativeSelection[.b]?.title == "Replacement")
    model.stopAudio()
    #expect(model.pendingNativeSelection.isEmpty)
    gate.continuation.finish()
    await model.finishForShutdown()
}

@Test(arguments: [true, false]) @MainActor
func secondDeckSelectionKeepsPlayingDeckAudioUnchanged(prepared: Bool) async throws {
    let (model, provider, root) = try await directNativeModel()
    let (control, controlProvider, controlRoot) = try await directNativeModel()
    defer {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: controlRoot)
    }
    model.loadNativeMusic(provider.item, deck: .a)
    control.loadNativeMusic(controlProvider.item, deck: .a)
    await model.flushWrites()
    await control.flushWrites()
    _ = try #require(model.track(.a), "Before B: \(model.status); failures: \(model.musicLibraryFailures)")
    _ = try #require(control.track(.a), "Control: \(control.status); failures: \(control.musicLibraryFailures)")
    model.playback.updateOutputDevice([AudioOutputDevice(name: "Traktor Kontrol Z1", wired: true, uid: "z1")])
    for core in [model.playback.core, control.playback.core] {
        try core.setMixer(.crossfader, value: 0)
        try core.setMixer(.monitor, value: 1)
        try core.setMixer(.cueBlend, value: 0)
    }
    model.pressPlay(deck: .a)
    control.pressPlay(deck: .a)
    await model.flushTransportRequests()
    await control.flushTransportRequests()
    let generation = model.playback.generations[.a]
    let exportsBeforeIncomingLoad = provider.exports
    let gate = AsyncStream<Void>.makeStream()
    provider.openingGate = gate.stream
    defer { gate.continuation.finish() }
    let item = prepared ? provider.item : MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "incoming"), title: provider.item.title,
        artist: provider.item.artist, assetURL: provider.item.assetURL, availability: .available)
    var submittedBytes: UInt64?
    model.playback.loadCheckpoint = { checkpoint in
        guard case .submitted(let generation) = checkpoint else { return }
        let asset = try #require(model.playback.core.asset(generation: generation))
        var telemetry = tdj_stream_telemetry()
        tdj_asset_stream_telemetry(asset.pointer, &telemetry)
        submittedBytes = telemetry.bytes_read
    }
    model.loadNativeMusic(item, deck: .b)
    model.toggleHeadphoneCue(deck: .b)
    #expect(model.pendingNativeSelection[.b]?.title == "Direct first use")
    #expect(model.playback.core.snapshot()?.a.phase == .playing, "Status: \(model.status)")
    #expect(model.playback.generations[.a] == generation)
    let actual = model.playback.core.renderOffline(frames: 4096)
    let expected = control.playback.core.renderOffline(frames: 4096)
    #expect(actual.left == expected.left)
    #expect(actual.right == expected.right)
    #expect(actual.left.contains { $0 != 0 })
    gate.continuation.finish()
    await model.flushNativeMusicLoads()
    model.playback.loadCheckpoint = nil
    let bytes = try #require(submittedBytes)
    let openingBytes = 2 * UInt64(TDJ_STREAM_BLOCK_FRAMES) * 8
    #expect(bytes == openingBytes, "Music load submitted after \(bytes) PCM bytes")
    #expect(model.pendingNativeSelection.isEmpty)
    #expect(model.playback.core.snapshot()?.b.phase == .ready)
    #expect(model.playback.core.snapshot()?.b.mixer.cue == true)
    #expect(provider.exports == exportsBeforeIncomingLoad)

    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    #expect(model.playback.core.snapshot()?.b.phase == .playing)
    let incoming = model.playback.core.renderBusesOffline(frames: 4096)
    let master = control.playback.core.renderBusesOffline(frames: 4096)
    #expect(incoming.left == master.left)
    #expect(incoming.right == master.right)
    #expect(incoming.cueLeft.contains { $0 != 0 } || incoming.cueRight.contains { $0 != 0 })
    let incomingGeneration = try #require(model.playback.generations[.b])
    let asset = try #require(model.playback.core.asset(generation: incomingGeneration))
    var telemetry = tdj_stream_telemetry()
    tdj_asset_stream_telemetry(asset.pointer, &telemetry)
    #expect(telemetry.source_read_misses == 0 && telemetry.missing_output_frames == 0)
    await model.finishForShutdown()
    await control.finishForShutdown()
}

@MainActor private func savedNativeWaveformModel(root: URL) async throws
    -> (ReplicaModel, DirectNativeLibrary, NativePlaybackOpening, AudioAnalysis)
{
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let provider = DirectNativeLibrary(url: source)
    let store = try WorkspaceStore(root: root)
    let decoded = try await AnalysisWorker.shared.waveformOnly(url: source)
    let analysis = decoded.replacingWaveform(
        decoded.waveform, configurationID: UUID().uuidString, frameCount: decoded.frameCount, decodedFrames: nil)
    var track = try Track(title: "Saved waveform", artist: "Fixture", mediaFilename: "clock.native", analysis: analysis)
    let opening = try await NativePlaybackOpening.open(url: source, sourceIdentity: provider.item.source.id)
    track.nativeLibraryOnly = true
    track.musicLibrarySources = [provider.item.source]
    track.nativePlaybackIdentity = opening.analysis.contentSHA256
    track.nativeAudioFingerprint = opening.audioFingerprint
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let model = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    return (model, provider, opening, analysis)
}

@Test(arguments: [true, false]) @MainActor
func savedNativeWaveformAppearsWhileItsAudioSourceIsStillHeld(cancelLoad: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, provider, opening, analysis) = try await savedNativeWaveformModel(root: root)
    let store = model.store
    let gate = AsyncStream<Void>.makeStream()
    provider.openingGate = gate.stream
    defer { gate.continuation.finish() }
    model.showLibrary()
    model.loadNativeMusic(provider.item, deck: .b)
    await model.flushNativeWaveformPreviews()
    let preview = try #require(model.pendingNativeWaveforms[.b])
    try #require(analysis.waveform.count > 512)
    #expect(preview.analysis.waveform == analysis.waveform)
    let overview = WaveformIndexes.visible(
        preview.analysis, nativeFingerprint: preview.nativeAudioFingerprint, prepared: nil, readyIndexes: .shared,
        viewport: (left: 0, span: Double(analysis.frameCount)))
    let exact = WaveformRangeIndex(analysis.waveform)
    #expect(overview.count == exact.count)
    #expect(overview.extent(from: exact.count / 2, to: exact.count) ==
        exact.extent(from: exact.count / 2, to: exact.count))
    #expect(model.loaded[.b] == nil)
    #expect(model.preparingTrack.contains(.b))
    #expect(!model.browserVisible)
    if cancelLoad {
        model.stopAudio()
        #expect(model.pendingNativeWaveforms.isEmpty)
        #expect(model.pendingNativeDetailWaveform(.b) == nil)
        gate.continuation.finish()
    } else {
        model.showLibrary()
        let reference = try #require(preview.analysis.waveformReference)
        try FileManager.default.removeItem(at: store.waveformDirectory.appendingPathComponent(reference))
        gate.continuation.finish()
        await model.flushWrites()
        await model.flushWaveforms()
        #expect(model.pendingNativeWaveforms.isEmpty)
        let keptWaveform = model.track(.b)?.analysis.waveform == preview.analysis.waveform
        #expect(keptWaveform)
        #expect(model.browserVisible)
        let warmGate = AsyncStream<Void>.makeStream()
        provider.openingGate = warmGate.stream
        model.loadNativeMusic(provider.item, deck: .b)
        #expect(model.pendingNativeWaveforms[.b]?.analysis.waveform == preview.analysis.waveform)
        #expect(model.nativePreviewReads[.b] == nil)
        warmGate.continuation.finish()
        await model.flushWrites()
        #expect(model.track(.b)?.analysis.waveform == preview.analysis.waveform)

        await WaveformIndexes.shared.trimCache()
        let rebuiltGate = AsyncStream<Void>.makeStream()
        provider.openingGate = rebuiltGate.stream
        defer { rebuiltGate.continuation.finish() }
        model.loadNativeMusic(provider.item, deck: .b)
        #expect(model.pendingNativeWaveforms[.b]?.analysis.waveform.isEmpty == true)
        let detail = try #require(model.pendingNativeDetailWaveform(.b))
        #expect(detail.analysis.waveform == preview.analysis.waveform)
        #expect(detail.timing == preview.timing)
        #expect(WaveformIndexes.shared.readyIndex(for: WaveformIndexKey(detail)) == nil)
        #expect(model.waveformInputAwaitsLoad(.b))
        try #require(opening.analysis.waveform.count < detail.analysis.waveform.count)
        let publications = BrowserFreezeCounter()
        withObservationTracking { _ = model.pendingNativeWaveforms[.b] } onChange: { publications.increment() }
        // Accept the source before the overview worker can publish its index.
        try model.updatePendingNativeWaveform(after: opening, item: provider.item, deck: .b)
        #expect(publications.value == 0)
        #expect(model.pendingNativeWaveforms[.b]?.analysis.waveform.isEmpty == true)
        #expect(model.pendingNativeDetailWaveform(.b)?.analysis.waveform == detail.analysis.waveform)
        #expect(model.pendingNativeDetailWaveform(.b)?.timing == detail.timing)
        await model.flushNativeWaveformPreviews()
        let rebuilt = try #require(model.pendingNativeWaveforms[.b])
        #expect(rebuilt.analysis.waveform == preview.analysis.waveform)
        let rebuiltOverview = WaveformIndexes.visible(
            rebuilt.analysis, nativeFingerprint: rebuilt.nativeAudioFingerprint, prepared: nil, readyIndexes: .shared,
            viewport: (left: 0, span: Double(analysis.frameCount)))
        #expect(rebuiltOverview.count == exact.count)
        #expect(rebuiltOverview.extent(from: exact.count / 2, to: exact.count) ==
            exact.extent(from: exact.count / 2, to: exact.count))
        rebuiltGate.continuation.finish()
        await model.flushWrites()
    }
    await model.finishForShutdown()
}

private enum ColdSavedWaveformHandoff: CaseIterable {
    case accept, cancel, replace
}

@Test(arguments: ColdSavedWaveformHandoff.allCases) @MainActor
private func coldSavedDetailAppearsBeforeTheOverviewIndex(handoff: ColdSavedWaveformHandoff) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, provider, audio, analysis) = try await savedNativeWaveformModel(root: root)
    let sourceGate = AsyncStream<Void>.makeStream()
    provider.openingGate = sourceGate.stream
    defer { sourceGate.continuation.finish() }
    let queue = DispatchQueue(label: "test.native-waveform-index")
    let indexes = WaveformIndexes(worker: queue)
    model.nativeMusic.waveformIndexes = indexes

    do {
        queue.suspend()
        defer { queue.resume() }
        model.showLibrary(fullyExpanded: true)
        model.loadNativeMusic(provider.item, deck: .a)
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(3)
        while await indexes.pendingCount == 0, clock.now < deadline {
            try await clock.sleep(for: .milliseconds(1))
        }
        try #require(await indexes.pendingCount == 1)
        let detail = try #require(model.pendingNativeDetailWaveform(.a))
        try #require(!detail.analysis.waveform.isEmpty)
        #expect(detail.analysis.waveform.count < analysis.waveform.count)
        #expect(detail.analysis.waveform.elementsEqual(analysis.waveform.prefix(detail.analysis.waveform.count)))
        #expect(detail.timing == model.preparedTrack(for: provider.item)?.timing)
        #expect(model.pendingNativeWaveforms[.a]?.analysis.waveform.isEmpty == true)
        #expect(model.waveformInputAwaitsLoad(.a))
        #expect(model.loaded[.a] == nil)

        let span = WaveformLayers.defaultSeconds(bpm: nil) * analysis.sampleRate
        let partial = WaveformRangeIndex(detail.analysis.waveform)
        let full = WaveformRangeIndex(analysis.waveform)
        for width in [73, 996] {
            let shown = WaveformLayers(index: partial, framesPerBin: analysis.waveformFramesPerBin,
                                       left: -span / 2, span: span, width: width, height: 96)
            let expected = WaveformLayers(index: full, framesPerBin: analysis.waveformFramesPerBin,
                                           left: -span / 2, span: span, width: width, height: 96)
            #expect(shown == expected)
        }

        if handoff == .replace {
            let other = try #require(provider.item.assetURL).deletingLastPathComponent()
                .appendingPathComponent("clock-b-120.wav")
            let replacement = try await NativePlaybackOpening.open(url: other, sourceIdentity: provider.item.id)
            try model.updatePendingNativeWaveform(after: replacement, item: provider.item, deck: .a)
            #expect(model.pendingNativeSavedOpening[.a] == nil)
            #expect(model.pendingNativeDetailWaveform(.a)?.analysis.waveform == replacement.analysis.waveform)
        } else if handoff == .accept {
            try model.updatePendingNativeWaveform(after: audio, item: provider.item, deck: .a)
            #expect(model.pendingNativeDetailWaveform(.a) == detail)
            #expect(model.pendingNativeWaveforms[.a]?.analysis.waveform.isEmpty == true)
        }
        if handoff != .accept {
            model.cancelNativeMusicLoad(deck: .a)
            #expect(model.pendingNativeDetailWaveform(.a) == nil)
        }
    }

    if handoff == .accept {
        await model.flushNativeWaveformPreviews()
        let overview = try #require(model.pendingNativeWaveforms[.a])
        #expect(overview.analysis.waveform == analysis.waveform)
        #expect(indexes.readyIndex(for: WaveformIndexKey(overview))?.count == analysis.waveform.count)
    }
    sourceGate.continuation.finish()
    await model.flushWrites()
    #expect(model.pendingNativeSavedOpening.isEmpty)
    await model.finishForShutdown()
}

@Test @MainActor
func coldSavedOpeningSurvivesTheTransportHandoff() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, provider, audio, analysis) = try await savedNativeWaveformModel(root: root)
    let source = AsyncStream<Void>.makeStream()
    defer { source.continuation.finish() }
    provider.openingGate = source.stream
    let queue = DispatchQueue(label: "test.native-waveform-handoff-index")
    let indexes = WaveformIndexes(worker: queue)
    model.nativeMusic.waveformIndexes = indexes

    do {
        queue.suspend()
        defer { queue.resume() }
        model.loadNativeMusic(provider.item, deck: .a)
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(3)
        while await indexes.pendingCount == 0, clock.now < deadline {
            try await clock.sleep(for: .milliseconds(1))
        }
        try #require(await indexes.pendingCount == 1)
        let saved = try #require(model.pendingNativeDetailWaveform(.a))
        try #require(saved.analysis.waveform.count > audio.analysis.waveform.count)

        var reachedTransport = false
        model.playback.loadCheckpoint = { [weak model] checkpoint in
            guard let model, case .decoded = checkpoint else { return }
            reachedTransport = true
            #expect(model.pendingNativeDetailWaveform(.a) == nil)
            let detail = try #require(model.waveformTrack(.a, forDetail: true))
            #expect(detail.analysis.waveform == saved.analysis.waveform)
            #expect(detail.analysis.waveformDecodedFrames == saved.analysis.waveformDecodedFrames)
            #expect(detail.timing == saved.timing)
            #expect(model.waveformTrack(.a)?.analysis.waveform == audio.analysis.waveform)
            #expect(model.unacceptedLoadFrame(.a) == 0)
            #expect(model.waveformInputAwaitsLoad(.a))
        }
        source.continuation.finish()
        await model.flushWrites()
        model.playback.loadCheckpoint = nil
        #expect(reachedTransport)
        #expect(await indexes.pendingCount == 1)
        #expect(model.waveformTrack(.a, forDetail: true)?.analysis.waveform == saved.analysis.waveform)
        #expect(model.playback.core.snapshot()?.a.phase == .ready)
        #expect(!model.waveformInputAwaitsLoad(.a))
    }

    await model.flushWaveforms()
    #expect(model.waveformTrack(.a, forDetail: true)?.analysis.waveform == analysis.waveform)
    #expect(model.waveformTrack(.a)?.analysis.waveform == analysis.waveform)
    await model.finishForShutdown()
}

private enum InlineNativePreviewCase: CaseIterable {
    case openPartial, openShort, closedShort, openMix
}

@Test(arguments: InlineNativePreviewCase.allCases) @MainActor
private func inlineNativePreviewPublishesOnceWhileAudioOpens(_ scenario: InlineNativePreviewCase) async throws {
    let complete = scenario != .openPartial
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let url: URL
    if complete {
        url = root.appendingPathComponent("opening.caf")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 12_000))
        buffer.frameLength = buffer.frameCapacity
        try #require(buffer.floatChannelData)[0].initialize(repeating: 0.25, count: Int(buffer.frameLength))
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    } else {
        var base = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { base.deleteLastPathComponent() }
        url = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    }
    let duration = scenario == .openMix ? NativeAnalysisPlan.mixThresholdSeconds + 1 : 0
    let provider = DirectNativeLibrary(url: url, duration: duration)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: provider.item.id)
    var analysis = opening.analysis
    try #require((analysis.waveformDecodedFrames == analysis.frameCount) == complete)
    if complete { analysis.waveformDecodedFrames = nil }
    let service = try await model.service
    let registration = try await service.registerNativeSelection(
        analysis: analysis, metadata: .init(item: provider.item), audioFingerprint: opening.audioFingerprint)
    model.adoptLibrary(registration.snapshot)
    let inline = try #require(model.preparedTrack(for: provider.item))
    try #require(!inline.analysis.waveform.isEmpty && inline.analysis.waveformReference == nil)
    try #require(model.cachedNativePreview(for: inline) == nil)
    let gate = AsyncStream<Void>.makeStream()
    provider.openingGate = gate.stream
    defer { gate.continuation.finish() }

    if scenario != .closedShort { model.showLibrary() }
    model.loadNativeMusic(provider.item, deck: .b)
    try #require(model.pendingNativeWaveforms[.b]?.analysis.waveform == analysis.waveform)
    #expect(model.browserVisible == (scenario == .openPartial || scenario == .openShort))
    #expect((model.nativePreviewReads[.b] != nil) == (scenario == .openShort))
    let publications = BrowserFreezeCounter()
    withObservationTracking { _ = model.pendingNativeWaveforms[.b] } onChange: { publications.increment() }
    await model.flushNativeWaveformPreviews()
    #expect(publications.value == 0)
    #expect(model.browserVisible == !complete)
    #expect(model.pendingNativeSelection[.b]?.id == provider.item.id)
    #expect(model.loaded[.b] == nil)

    gate.continuation.finish()
    await model.flushWrites()
    #expect(model.track(.b)?.id == inline.id)
    #expect(!model.browserVisible)
    if complete { #expect(model.waveformTrack(.b)?.analysis.waveform == analysis.waveform) }
    #expect(model.pendingNativeWaveforms[.b] == nil)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func verifiedOpeningKeepsSavedTimingWhileWaveformFileIsUnavailable(wholeOpening: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = try WorkspaceStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let url: URL
    if wholeOpening {
        url = root.appendingPathComponent("opening.caf")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 12_000))
        buffer.frameLength = buffer.frameCapacity
        try #require(buffer.floatChannelData)[0].initialize(repeating: 0.25, count: Int(buffer.frameLength))
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    } else {
        var base = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { base.deleteLastPathComponent() }
        url = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    }
    let provider = DirectNativeLibrary(url: url)
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: provider.item.id)
    let analysis = try await AnalysisWorker.shared.waveformOnly(url: url)
    try #require((opening.analysis.waveformDecodedFrames == analysis.frameCount) == wholeOpening)
    var saved = try Track(title: "Prepared recording", mediaFilename: "opening.native", analysis: analysis)
    saved.nativeLibraryOnly = true
    saved.musicLibrarySources = [provider.item.source]
    saved.nativePlaybackIdentity = opening.analysis.contentSHA256
    saved.nativeAudioFingerprint = opening.audioFingerprint
    saved.preparation.grid = try BeatGrid(bpm: 123, anchorFrame: 321, sampleRate: analysis.sampleRate)
    saved.preparation.gridIsManual = true
    saved.preparation.correctedKey = .init(tonic: 2, mode: .minor)
    var snapshot = LibrarySnapshot()
    snapshot.tracks = [saved]
    let compact = try #require(try store.save(snapshot).tracks.first)
    let waveform = store.waveformDirectory.appendingPathComponent(try #require(compact.analysis.waveformReference))
    let withheld = root.appendingPathComponent("withheld.tdjwave")
    try FileManager.default.moveItem(at: waveform, to: withheld)

    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let end = Double(analysis.frameCount)
    model.arrangements[saved] = .init(sections: [.init(start: 0, end: end, role: .intro)],
                                     landmarks: [], musicalEnd: end, rhythmicEnd: nil)
    let gate = AsyncStream<Void>.makeStream()
    defer { gate.continuation.finish() }
    model.playbackLoads = Task { for await _ in gate.stream {} }
    model.playback.loadCheckpoint = { [weak model] checkpoint in
        if let model, case .decoded = checkpoint {
            await model.flushWaveforms()
            let display = try #require(model.waveformTrack(.a))
            #expect(display.analysis.waveform == opening.analysis.waveform)
            #expect(display.analysis.waveformDecodedFrames == opening.analysis.waveformDecodedFrames)
            #expect(display.analysis.configurationID == opening.analysis.configurationID)
            #expect(display.analysis.waveformReference == nil)
            #expect(model.cachedNativePreview(for: compact) == nil)
            try FileManager.default.moveItem(at: withheld, to: waveform)
            try await model.prepareLoadedWaveforms()
        }
    }
    model.loadNativeMusic(provider.item, deck: .a)
    model.pressPlay(deck: .a)
    let deadline = ContinuousClock.now + .seconds(3)
    while model.nativeMusic.rootLoads.isEmpty, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(1))
    }
    try #require(!model.nativeMusic.rootLoads.isEmpty)
    let preview = try #require(model.pendingNativeWaveforms[.a])
    #expect(preview.id == saved.id && preview.grid == saved.grid && preview.key == saved.key)
    #expect(preview.analysis.waveform == opening.analysis.waveform)
    #expect(preview.analysis.waveformDecodedFrames == opening.analysis.waveformDecodedFrames)
    #expect(preview.analysis.waveformReference == nil)
    #expect(WaveformIndexKey(preview) != WaveformIndexKey(saved))
    let expectedSections = model.sectionColourRanges(deck: .a, track: saved)
    try #require(!expectedSections.isEmpty)
    #expect(model.sectionColourRanges(deck: .a, track: preview) == expectedSections)
    #expect(model.hasPendingPlay(.a))
    gate.continuation.finish()
    await model.flushWrites()
    #expect(model.track(.a)?.preparation == saved.preparation)
    #expect(model.waveformTrack(.a)?.analysis.waveform == analysis.waveform)
    #expect(model.waveformTrack(.a)?.analysis.waveformDecodedFrames == nil)
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func savedNativeOpeningBridgesTheFirstWaveformRead(staleRead: Bool) async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let url = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let provider = DirectNativeLibrary(url: url)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = try await AnalysisWorker.shared.waveformOnly(url: url)
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: provider.item.id)
    var saved = try Track(title: "Saved", artist: "Fixture", mediaFilename: "clock.native", analysis: analysis)
    saved.nativeLibraryOnly = true
    saved.musicLibrarySources = [provider.item.source]
    saved.nativePlaybackIdentity = opening.analysis.contentSHA256
    saved.nativeAudioFingerprint = opening.audioFingerprint
    var library = LibrarySnapshot()
    library.tracks = [saved]
    try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let compact = try #require(model.library.track(id: saved.id))
    try #require(compact.analysis.waveform.isEmpty && compact.analysis.waveformReference != nil)
    let preview: Track
    if staleRead {
        let previous = try WorkspaceStore(root: root.appendingPathComponent("previous"))
        var older = library
        older.tracks[0].analysis = analysis.replacingWaveform(
            analysis.waveform, configurationID: "previous-waveform", frameCount: analysis.frameCount, decodedFrames: nil)
        let previousSnapshot = try previous.save(older)
        preview = try previous.hydrate(#require(previousSnapshot.track(id: saved.id)))
        try #require(preview.analysis.waveformReference != compact.analysis.waveformReference)
    } else {
        preview = try store.hydrate(compact)
        let reference = try #require(compact.analysis.waveformReference)
        try FileManager.default.removeItem(at: store.waveformDirectory.appendingPathComponent(reference))
    }
    let owner = UUID()
    let waveformRead = AsyncStream<Void>.makeStream()
    defer { waveformRead.continuation.finish() }
    model.nativeMusic.loadOwners[.b] = owner
    let heldRead = Task { [preview] in
        for await _ in waveformRead.stream {}
        return preview
    }
    let read = Task<Track?, Never> { @MainActor in await heldRead.value }
    model.nativePreviewReads[.b] = .init(track: preview, task: read)
    let openings = BrowserFreezeCounter()
    model.playback.loadCheckpoint = { [weak model] checkpoint in
        guard let model, case .decoded = checkpoint else { return }
        openings.increment()
        #expect(model.nativePreviewReads[.b] == nil)
        let first = try #require(model.waveformTrack(.b))
        if !staleRead {
            #expect(first.analysis.waveform == opening.analysis.waveform)
            #expect(first.analysis.waveformDecodedFrames == opening.analysis.waveformDecodedFrames)
            #expect(model.track(.b)?.analysis.waveform.isEmpty == true)
            #expect(model.cachedNativePreview(for: compact) == nil)
        }
        #expect(first.analysis.contentSHA256 == analysis.contentSHA256)
    }
    let load = try #require(model.loadPreparedTrack(
        trackID: saved.id, deck: .b, sourceURL: url, nativeMetadata: .init(item: provider.item),
        nativeLoadOwner: owner, opening: opening))
    #expect(model.nativePreviewReads[.b] != nil)
    #expect(model.loaded[.b] == nil)
    await load.value
    if staleRead {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(2)
        while model.cachedNativePreview(for: compact) == nil, clock.now < deadline {
            try await clock.sleep(for: .milliseconds(1))
        }
        #expect(model.cachedNativePreview(for: compact)?.analysis.waveform == analysis.waveform,
                "The current waveform must appear while the earlier read still waits.")
    }
    waveformRead.continuation.finish()
    _ = await heldRead.value
    #expect(openings.value == 1)
    await model.flushWaveforms()
    #expect(model.waveformTrack(.b)?.analysis.waveform == analysis.waveform)
    #expect(model.waveformTrack(.b)?.analysis.waveformDecodedFrames == nil)
    #expect(model.cachedNativePreview(for: compact)?.analysis.waveform == analysis.waveform)
    await model.finishForShutdown()
}

@Test @MainActor func musicCueTimingKeepsThePlayPressWhileTheSourceIsHeld() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("cue.caf")
    let audioFormat = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
    let tone = try #require(AVAudioPCMBuffer(pcmFormat: audioFormat, frameCapacity: 48_000))
    tone.frameLength = 48_000
    try #require(tone.floatChannelData)[0].initialize(repeating: 0, count: 48_000)
    try #require(tone.floatChannelData)[1].initialize(repeating: 0.25, count: 48_000)
    do {
        let file = try AVAudioFile(forWriting: url, settings: audioFormat.settings)
        try file.write(from: tone)
        try file.write(from: tone)
    }
    let provider = DirectNativeLibrary(url: url)
    let model = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let playback = model.playback
    playback.updateOutputDevice([AudioOutputDevice(name: "Traktor Kontrol Z1", wired: true, uid: "z1")])
    let peer = try PCMAsset(interleavedStereo: Array(repeating: 0.1, count: 96_000), sampleRate: 48_000)
    let generation = try playback.core.load(peer, deck: .a, grid: nil)
    try playback.core.play(deck: .a, generation: generation)
    _ = playback.core.renderOffline(frames: 128)
    let gate = AsyncStream<Void>.makeStream()
    provider.openingGate = gate.stream
    defer { gate.continuation.finish() }

    func latestTiming() throws -> [String: Any] {
        let data = try JSONEncoder().encode(model.performanceHealth.report)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try #require((json["musicCueTimings"] as? [[String: Any]])?.last)
    }

    model.loadNativeMusic(provider.item, deck: .b)
    model.pressPlay(deck: .b)
    #expect(model.playWhenReady.contains(.b))
    let before = try latestTiming()
    let selected = try #require(before["selectionUptimeNanoseconds"] as? UInt64)
    let pressed = try #require(before["playPressUptimeNanoseconds"] as? UInt64)
    #expect(pressed >= selected)
    #expect(before["outputAtPlayPress"] as? String == "Z1")
    #expect(before["firstZ1CueRenderUptimeNanoseconds"] == nil)

    gate.continuation.finish()
    await model.flushNativeMusicLoads()
    await model.flushTransportRequests()
    #expect(playback.core.snapshot()?.b.phase == .playing)
    let after = try latestTiming()
    #expect(after["playPressUptimeNanoseconds"] as? UInt64 == pressed)
    #expect(after["firstZ1CueRenderUptimeNanoseconds"] == nil)

    let format = try AudioOutputRoute.masterAndHeadphones.format(sampleRate: 48_000, device: "Z1")
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 128))
    buffer.frameLength = 128
    let owner = playback.core.nativeAudioRenderOwnership(metrics: nil)
    let source = try #require(TDJNativeAudioSource(
        channels: 4, core: owner.engineHandle, recording: owner.recordingHandle, metrics: nil,
        traceThreadCPU: false, validationSilence: false, keepAlive: owner))
    func render() throws {
        var timestamp = AudioTimeStamp()
        var silence: ObjCBool = false
        try #require(source.renderBlock(&silence, &timestamp, buffer.frameLength, buffer.mutableAudioBufferList) == noErr)
        model.refreshPlayback()
    }

    try playback.core.setMixer(.crossfader, value: 0)
    try playback.core.setMixer(.monitor, value: 1)
    try playback.core.setMixer(.cueBlend, value: 0)
    try playback.core.setMixer(.cue, value: 1, deck: .a)
    try playback.core.setMixer(.cue, value: 1, deck: .b)
    try render()
    #expect(try latestTiming()["firstZ1CueRenderUptimeNanoseconds"] == nil)
    try playback.core.setMixer(.cue, value: 0, deck: .b)
    for _ in 0..<8 { try render() }

    source.setMeasuresZ1Cue(true)
    try render()
    let channels = try #require(buffer.floatChannelData)
    #expect(UnsafeBufferPointer(start: channels[2], count: 128).contains { $0 != 0 })
    #expect(try latestTiming()["firstZ1CueRenderUptimeNanoseconds"] == nil)

    try playback.core.setMixer(.cue, value: 1, deck: .b)
    for _ in 0..<8 { try render() }
    let measured = try latestTiming()
    let headphone = try #require(measured["firstZ1CueRenderUptimeNanoseconds"] as? UInt64)
    #expect(headphone >= pressed)
    #expect(measured["playToZ1CueRenderMilliseconds"] as? Double == Double(headphone - pressed) / 1_000_000)
    try render()
    #expect(try latestTiming()["firstZ1CueRenderUptimeNanoseconds"] as? UInt64 == headphone)
    await model.finishForShutdown()
}

@Test @MainActor func longNativeLoadDefersFullWaveformWhileOtherDeckKeepsPlaying() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let source = root.appendingPathComponent("long.caf")
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48000))
    buffer.frameLength = 48000
    for channel in 0..<2 { buffer.floatChannelData![channel].initialize(repeating: 0.2, count: 48000) }
    var file: AVAudioFile? = try AVAudioFile(forWriting: source, settings: format.settings)
    for _ in 0..<1200 { try file!.write(from: buffer) }
    file = nil
    let provider = DirectNativeLibrary(url: source)
    let model = try ReplicaModel(
        root: root.appendingPathComponent("workspace"),
        playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let core = model.playback.core
    let reference = try SampleTransport()
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.4, count: 48000 * 20), sampleRate: 48000)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    let referenceGeneration = try reference.load(asset, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    try reference.play(deck: .a, generation: referenceGeneration)
    _ = core.renderOffline(frames: 512)
    _ = reference.renderOffline(frames: 512)
    model.refreshPlayback()
    model.loadNativeMusic(provider.item, deck: .b)
    await model.flushWrites()
    let track = try #require(model.track(.b), "Status: \(model.status)")
    #expect(track.analysis.duration == 1200)
    let initial = track.analysis.waveform.count
    for _ in 0..<32 {
        let actual = core.renderOffline(frames: 512)
        let expected = reference.renderOffline(frames: 512)
        #expect(actual.left == expected.left && actual.right == expected.right)
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(model.track(.b)?.analysis.waveform.count == initial)
    #expect(model.track(.b)?.analysis.waveformDecodedFrames == 24000)
    #expect(!FileManager.default.fileExists(atPath: BandWaveforms.cacheURL(track: track, store: model.store).path))
    #expect(core.snapshot()?.a.phase == .playing)
    model.stopAudio()
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func savedNativeWaveformRepairsMissingOrShortColourCacheWhenIdle(shortCache: Bool) async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let provider = DirectNativeLibrary(url: source)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = try await AnalysisWorker.shared.waveformOnly(url: source)
    var track = try Track(title: "Saved waveform", artist: "Fixture", mediaFilename: "clock.native", analysis: analysis)
    let opening = try await NativePlaybackOpening.open(url: source, sourceIdentity: provider.item.id)
    track.nativeLibraryOnly = true
    track.nativePlaybackIdentity = opening.analysis.contentSHA256
    track.nativeAudioFingerprint = opening.audioFingerprint
    track.musicLibrarySources = [provider.item.source]
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)

    let cache = BandWaveforms.cacheURL(track: track, store: store)
    if shortCache {
        try FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0, count: 8).write(to: cache)
    }
    func cacheSize() -> Int64? {
        (try? cache.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init)
    }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let peerCache = BrowserFreezeCounter()
    let ownCache = BrowserFreezeCounter()
    withObservationTracking { _ = model.nativeWaveformCacheReady[.a] } onChange: { peerCache.increment() }
    withObservationTracking { _ = model.nativeWaveformCacheReady[.b] } onChange: { ownCache.increment() }
    let core = model.playback.core
    let peer = try PCMAsset(interleavedStereo: [Float](repeating: 0.25, count: 48_000 * 4), sampleRate: 48_000)
    let generation = try core.load(peer, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 512)
    model.refreshPlayback()
    model.loadNativeMusic(provider.item, deck: .b)
    await model.flushWrites()
    #expect(model.track(.b)?.id == track.id)
    #expect(model.track(.b)?.analysis.waveformDecodedFrames == nil)
    try await Task.sleep(for: .milliseconds(150))
    #expect(core.snapshot()?.a.phase == .playing)
    #expect(cacheSize() == (shortCache ? 8 : nil))

    try core.stopAll()
    _ = core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(core.performanceWorkGate.isProtected)
    await model.flushNativeWaveforms()
    let repairedSize = cacheSize()
    try #require(repairedSize == analysis.frameCount * 8)
    let bands = await BandWaveforms().load(track: track, store: store, core: core, patience: 0)
    #expect(bands != nil)
    #expect(model.nativeWaveformCacheReady[.b] == model.loadIdentity(.b))
    #expect(peerCache.value == 0)
    #expect(ownCache.value == 1)
    #expect(core.performanceWorkGate.isProtected)
    #expect(model.track(.b)?.analysis.configurationID == analysis.configurationID)
    #expect(model.track(.b)?.analysis.waveformDecodedFrames == nil)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func parkedNativeDeckRepairsItsSavedWaveform(damaged: Bool) async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let fixtures = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let source = fixtures.appendingPathComponent("clock-a-120.wav")
    let provider = DirectNativeLibrary(url: source)
    let opening = try await NativePlaybackOpening.open(url: source, sourceIdentity: provider.item.id)
    let complete = try await opening.waveform(cache: nil, matching: opening.analysis) { _ in }
    var track = try Track(title: "Saved waveform", mediaFilename: "clock.native", analysis: complete)
    track.nativeLibraryOnly = true
    track.nativePlaybackIdentity = opening.analysis.contentSHA256
    track.nativeAudioFingerprint = opening.audioFingerprint
    track.musicLibrarySources = [provider.item.source]
    track.preparation.grid = try BeatGrid(bpm: 123, anchorFrame: 321, sampleRate: complete.sampleRate)
    track.preparation.gridIsManual = true
    track.preparation.correctedKey = .init(tonic: 2, mode: .minor)
    var library = LibrarySnapshot()
    library.tracks = [track]
    let saved = try #require(try store.save(library).track(id: track.id))
    let reference = try #require(saved.analysis.waveformReference)
    let waveformFile = store.waveformDirectory.appendingPathComponent(reference)
    let badBytes: Data? = damaged ? Data([0, 1, 2, 3]) : nil
    if let badBytes {
        try badBytes.write(to: waveformFile)
        let colourCache = BandWaveforms.cacheURL(track: saved, store: store)
        _ = try await opening.waveform(cache: colourCache, matching: saved.analysis, includeWaveform: false) { _ in }
    } else {
        try FileManager.default.removeItem(at: waveformFile)
    }

    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let core = model.playback.core
    let uninterrupted = try SampleTransport(sampleRate: core.sampleRate)
    let peer = try await PCMAsset.preparePadClip(url: fixtures.appendingPathComponent("clock-b-120.wav"))
    let loopEnd = min(Double(peer.frames), peer.sampleRate)
    for transport in [core, uninterrupted] {
        let generation = try transport.load(peer, deck: .b, grid: nil, synced: false)
        try transport.perform(.loop, deck: .b, generation: generation, value: 0, end: loopEnd)
        try transport.setMixer(.crossfader, value: 1)
        try transport.play(deck: .b, generation: generation)
        _ = transport.renderOffline(frames: 512)
    }
    try #require(core.snapshot()?.b.phase == .playing)
    model.refreshPlayback()
    model.loadNativeMusic(provider.item, deck: .a)
    await model.flushWrites()
    await model.flushWaveforms()
    #expect(core.snapshot()?.a.phase == .ready)
    #expect(core.snapshot()?.b.phase == .playing)
    #expect(model.waveformTrack(.a)?.analysis.waveform == opening.analysis.waveform)
    for _ in 0..<16 {
        let actual = core.renderOffline(frames: 512)
        let reference = uninterrupted.renderOffline(frames: 512)
        #expect(actual.left == reference.left && actual.right == reference.right)
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect((try? Data(contentsOf: waveformFile)) == badBytes)

    try core.stopAll()
    _ = core.renderOffline(frames: 512)
    model.refreshPlayback()
    await model.flushNativeWaveforms()
    let repaired = try? store.hydrate(saved)
    let cacheMatches = repaired?.analysis.waveform == complete.waveform
    let displayMatches = model.waveformTrack(.a)?.analysis.waveform == complete.waveform
    #expect(cacheMatches, "The parked deck must restore the full saved waveform at its original reference.")
    #expect(displayMatches)
    #expect(model.track(.a)?.analysis.waveformReference == reference)
    #expect(model.track(.a)?.preparation == saved.preparation)
    #expect(!model.status.hasPrefix("Waveform unavailable"))
    await model.finishForShutdown()
}

@Test(arguments: [false, true])
func colourWaveformsUseTheCurrentNativeSource(sameRevision: Bool) async throws {
    var fixtures = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { fixtures.deleteLastPathComponent() }
    fixtures.appendPathComponent("Analysis/Traktor-DJ-1x/fixtures")
    let firstURL = fixtures.appendingPathComponent("clock-a-120.wav")
    let secondURL = fixtures.appendingPathComponent("clock-b-120.wav")
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "colour-replacement"), title: "Clock",
        artist: "Fixture", assetURL: firstURL, availability: .available)
    let first = try await NativePlaybackOpening.open(url: firstURL, sourceIdentity: item.id)
    let second = try await NativePlaybackOpening.open(url: secondURL, sourceIdentity: item.id)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let service = try LibraryService(store: store)
    let original = try await service.registerNativePlayback(
        analysis: first.analysis, metadata: .init(item: item), audioFingerprint: first.audioFingerprint)
    let old = try #require(original.track(for: item.source))
    let oldPCM = BandWaveforms.cacheURL(track: old, store: store)
    var legacy = old
    legacy.nativeAudioFingerprint = nil
    #expect(BandWaveforms.cacheURL(track: legacy, store: store) != oldPCM)
    _ = try await first.waveform(cache: oldPCM, matching: old.analysis, includeWaveform: false) { _ in }
    let warm = BandWaveforms()
    let core = try SampleTransport()
    let oldBands = try #require(await warm.load(track: old, store: store, core: core, patience: 0))

    let replacement = try await service.registerNativePlayback(
        analysis: sameRevision ? first.analysis : second.analysis, metadata: .init(item: item),
        audioFingerprint: second.audioFingerprint)
    let current = try #require(replacement.track(for: item.source))
    #expect(current.id == old.id)
    #expect(current.analysis.frameCount == old.analysis.frameCount)
    #expect(current.nativeAudioFingerprint != old.nativeAudioFingerprint)
    #expect((current.nativePlaybackIdentity == old.nativePlaybackIdentity) == sameRevision)
    let currentPCM = BandWaveforms.cacheURL(track: current, store: store)
    #expect(currentPCM != oldPCM)
    let cold = BandWaveforms()
    #expect(await cold.load(track: current, store: store, core: core, patience: 0) == nil)
    #expect(await warm.load(track: current, store: store, core: core, patience: 0) == nil)

    _ = try await second.waveform(cache: currentPCM, matching: current.analysis, includeWaveform: false) { _ in }
    _ = try await first.waveform(cache: oldPCM, matching: old.analysis, includeWaveform: false) { _ in }
    let expected = try BandWaveform.load(pcm: currentPCM, sampleRate: current.analysis.sampleRate)
    #expect(expected.levels != oldBands.levels)
    #expect(await warm.load(track: current, store: store, core: core, patience: 0)?.levels == expected.levels)
    #expect(await warm.load(track: old, store: store, core: core, patience: 0)?.levels == oldBands.levels)
}

func performanceZ1Report(buttons: UInt8) throws -> Z1InputReport {
    var controls = [UInt16](repeating: 2048, count: 14)
    controls[11] = 4095
    controls[12] = 4095
    return try Z1InputReport(bytes: [1] + controls.flatMap { [UInt8($0 & 255), UInt8($0 >> 8)] } + [buttons])
}

@Test(arguments: [DeckID.a, .b]) @MainActor
func z1ModeAndCueStartsSelectedNativeDeckDuringLoad(deck: DeckID) async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.receiveZ1(try performanceZ1Report(buttons: 0))
    model.loadLibraryEntry(.init(nativeItem: provider.item, track: nil), deck: deck)
    let chord: UInt8 = deck == .a ? 0x12 : 0x03
    for buttons in [2, chord, chord, 2, 0] {
        model.receiveZ1(try performanceZ1Report(buttons: buttons))
    }
    #expect(model.playWhenReady.contains(deck))
    await model.flushNativeMusicLoads()
    await model.flushTransportRequests()
    let state = try #require(model.playback.core.snapshot())
    #expect(state[deck].phase == .playing && state[deck.opposite].phase == .empty)
    #expect(state[deck].mixer.volume == 1 && !state[deck].mixer.cue)
    #expect(model.playback.core.renderOffline(frames: 4096).left.contains { abs($0) > 0.00001 })
    await model.finishForShutdown()
}

private extension LibraryService {
    func holdLibraryForPlaybackCheck(started: AsyncStream<Void>.Continuation, release: DispatchSemaphore) -> Bool {
        started.yield(())
        return release.wait(timeout: .now() + 10) == .success
    }
}

@Test(arguments: [false, true]) @MainActor
func pendingWaveformFollowsTheOpenedMusicReplacement(sameRevision: Bool) async throws {
    var fixtures = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { fixtures.deleteLastPathComponent() }
    fixtures.appendPathComponent("Analysis/Traktor-DJ-1x/fixtures")
    let originalURL = fixtures.appendingPathComponent("clock-a-120.wav")
    let replacementURL = fixtures.appendingPathComponent("clock-b-120.wav")
    let provider = DirectNativeLibrary(url: replacementURL)
    let sourceID = provider.item.id
    let original = try await NativePlaybackOpening.open(url: originalURL, sourceIdentity: sourceID)
    let replacement = try await NativePlaybackOpening.open(url: replacementURL, sourceIdentity: sourceID)
    try #require(original.audioFingerprint != replacement.audioFingerprint)
    try #require(original.analysis.frameCount == replacement.analysis.frameCount)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let savedAnalysis = try await AnalysisWorker.shared.waveformOnly(url: originalURL)
    var saved = try Track(title: provider.item.title, artist: provider.item.artist,
                          mediaFilename: "clock.native", analysis: savedAnalysis)
    saved.nativeLibraryOnly = true
    saved.musicLibrarySources = [provider.item.source]
    saved.nativePlaybackIdentity = (sameRevision ? replacement : original).analysis.contentSHA256
    saved.nativeAudioFingerprint = original.audioFingerprint
    saved.preparation.grid = try BeatGrid(bpm: 123, anchorFrame: 321, sampleRate: savedAnalysis.sampleRate)
    saved.preparation.gridIsManual = true
    saved.preparation.correctedKey = .init(tonic: 2, mode: .minor)
    var library = LibrarySnapshot()
    library.tracks = [saved]
    try store.save(library)

    let opening = AsyncStream<Void>.makeStream()
    provider.openingGate = opening.stream
    defer { opening.continuation.finish() }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let core = model.playback.core
    let peer = try PCMAsset(interleavedStereo: [Float](repeating: 0.25, count: 48_000 * 4), sampleRate: 48_000)
    let generation = try core.load(peer, deck: .b, grid: nil, synced: false)
    try core.play(deck: .b, generation: generation)
    _ = core.renderOffline(frames: 512)
    model.refreshPlayback()
    try #require(core.performanceWorkGate.isProtected)
    let service = try await model.service
    let started = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    defer { release.signal() }
    let busy = Task { await service.holdLibraryForPlaybackCheck(started: started.continuation, release: release) }
    for await _ in started.stream { break }
    model.loadNativeMusic(provider.item, deck: .a)
    await model.flushNativeWaveformPreviews()
    #expect(model.pendingNativeWaveforms[.a]?.analysis.waveform == savedAnalysis.waveform)
    opening.continuation.finish()

    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(3)
    while model.performanceHealth.report.nativeLoads.last?.stages.last?.name != "registrationRequested",
        clock.now < deadline
    {
        try await clock.sleep(for: .milliseconds(2))
    }
    try #require(model.performanceHealth.report.nativeLoads.last?.stages.last?.name == "registrationRequested")
    #expect(model.pendingNativeSelection[.a]?.id == sourceID)
    #expect(model.loaded[.a] == nil)
    #expect(model.pendingNativeWaveforms[.a]?.analysis.waveform == replacement.analysis.waveform)
    #expect(model.pendingNativeWaveforms[.a]?.analysis.contentSHA256 == replacement.analysis.contentSHA256)
    release.signal()
    #expect(await busy.value)
    await model.flushWrites()
    let accepted = try #require(model.track(.a))
    #expect(accepted.id == saved.id)
    #expect(accepted.nativeAudioFingerprint == replacement.audioFingerprint)
    #expect(accepted.analysis.waveform == replacement.analysis.waveform)
    #expect(accepted.grid == saved.grid)
    #expect(accepted.preparation.correctedKey == saved.preparation.correctedKey)
    let cover = try #require(model.deckArtworkSource(.a, track: accepted, selection: nil))
    #expect(cover.asset == replacementURL)
    #expect(cover.openedRecording == PCMCache.Identity(accepted))
    #expect(cover.openedRecording != PCMCache.Identity(saved))
    #expect(core.snapshot()?.b.phase == .playing)
    await model.finishForShutdown()
}

@Test @MainActor func pendingDrawRejectsTheEarlierOpeningAtTheSameMusicRevision() async throws {
    var fixtures = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { fixtures.deleteLastPathComponent() }
    fixtures.appendPathComponent("Analysis/Traktor-DJ-1x/fixtures")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let source = root.appendingPathComponent("clock.wav")
    func install(_ fixture: String) throws {
        try Data(contentsOf: fixtures.appendingPathComponent(fixture)).write(to: source, options: .atomic)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1000)], ofItemAtPath: source.path)
    }
    try install("clock-a-120.wav")
    let provider = DirectNativeLibrary(url: source)
    let model = try ReplicaModel(
        root: root.appendingPathComponent("Library"), playback: PlaybackController(offline: true),
        musicLibraryProvider: provider)
    let service = try await model.service
    let started = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    defer { release.signal() }
    let busy = Task { await service.holdLibraryForPlaybackCheck(started: started.continuation, release: release) }
    for await _ in started.stream { break }
    func pending(replacing previous: AudioAnalysis? = nil) async throws -> Track {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(3)
        while clock.now < deadline {
            if let preview = model.pendingNativeDetailWaveform(.a), preview.analysis.waveform != previous?.waveform {
                return preview
            }
            try await clock.sleep(for: .milliseconds(2))
        }
        throw CancellationError()
    }

    model.loadNativeMusic(provider.item, deck: .a)
    let original = try await pending()
    let previous = WaveformView(track: original, grid: nil, centerFrame: 0, visibleSeconds: 8, pendingOpening: true)
    let previousKey = try #require(previous.indexRequest)
    let indexes = WaveformIndexes()
    let oldIndex = await indexes.load(original.analysis, nativeFingerprint: original.nativeAudioFingerprint)
    #expect(indexes.readyIndex(for: previousKey) != nil)

    try install("clock-b-120.wav")
    model.loadNativeMusic(provider.item, deck: .a)
    let replacement = try await pending(replacing: original.analysis)
    try #require(replacement.analysis.contentSHA256 == original.analysis.contentSHA256)
    try #require(replacement.analysis.frameCount == original.analysis.frameCount)
    try #require(replacement.analysis.waveform.count == original.analysis.waveform.count)
    let fingerprint = try #require(replacement.nativeAudioFingerprint)
    #expect(fingerprint != original.nativeAudioFingerprint)
    #expect(model.loaded[.a] == nil)
    let next = WaveformView(track: replacement, grid: nil, centerFrame: 0, visibleSeconds: 8, pendingOpening: true)
    let nextKey = try #require(next.indexRequest)
    #expect(previous != next)
    #expect(previousKey != nextKey)
    #expect(indexes.readyIndex(for: nextKey) == nil)
    let firstDraw = WaveformIndexes.visible(
        replacement.analysis, nativeFingerprint: fingerprint, prepared: (previousKey, oldIndex), readyIndexes: indexes)
    let warmed = await indexes.load(replacement.analysis, nativeFingerprint: fingerprint)
    let expected = WaveformRangeIndex(replacement.analysis.waveform)
    for bin in replacement.analysis.waveform.indices {
        let extent = expected.extent(from: bin, to: bin + 1)
        #expect(firstDraw.extent(from: bin, to: bin + 1) == extent)
        #expect(warmed.extent(from: bin, to: bin + 1) == extent)
    }

    release.signal()
    #expect(await busy.value)
    await model.flushWrites()
    #expect(model.track(.a)?.nativePlaybackIdentity == replacement.analysis.contentSHA256)
    #expect(model.playback.core.snapshot()?.a.phase == .ready)
    await model.finishForShutdown()
}

@Test @MainActor func registeredMusicCanStartWhileTheLibraryIsBusy() async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadNativeMusic(provider.item, deck: .a)
    model.pressPlay(deck: .a)
    await model.flushWrites()
    model.pressPlay(deck: .a, vinylStop: false)

    let started = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    let service = try await model.service
    let busy = Task { await service.holdLibraryForPlaybackCheck(started: started.continuation, release: release) }
    for await _ in started.stream { break }
    model.loadNativeMusic(provider.item, deck: .b)
    model.pressPlay(deck: .b)
    await model.flushNativeMusicLoads()
    await model.playback.flushSourcePreparations()
    #expect(model.playback.core.snapshot()?.b.phase == .playing)
    release.signal()
    #expect(await busy.value)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func replacementDeckKeepsSectionsWithTheOriginalRecording(warm: Bool) async throws {
    var fixtures = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { fixtures.deleteLastPathComponent() }
    fixtures.appendPathComponent("Analysis/Traktor-DJ-1x/fixtures")
    let originalURL = fixtures.appendingPathComponent("clock-a-120.wav")
    let provider = DirectNativeLibrary(url: fixtures.appendingPathComponent("clock-b-120.wav"))
    let originalItem = MusicLibraryItem(source: provider.item.source, title: provider.item.title,
                                        artist: provider.item.artist, assetURL: originalURL, availability: .available)
    let original = try await NativePlaybackOpening.open(url: originalURL, sourceIdentity: originalItem.id)
    let analysis = try await AnalysisWorker.shared.waveformOnly(url: originalURL)
    var saved = try Track(title: originalItem.title, artist: originalItem.artist,
                          mediaFilename: "clock.native", analysis: analysis)
    saved.nativeLibraryOnly = true
    saved.musicLibrarySources = [originalItem.source]
    saved.nativePlaybackIdentity = original.analysis.contentSHA256
    saved.nativeAudioFingerprint = original.audioFingerprint
    saved.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: analysis.sampleRate)
    saved.preparation.gridIsManual = true
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    var library = LibrarySnapshot()
    library.tracks = [saved]
    try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let end = Double(analysis.frameCount)
    let arrangement = TrackArrangement(sections: [.init(start: 0, end: end, role: .intro)], landmarks: [],
                                       musicalEnd: end, rhythmicEnd: nil)
    let cache = ArrangementCache(version: MusicalStructureAnalyzer.version, content: analysis.contentSHA256,
                                 configuration: analysis.configurationID, context: .init(track: saved),
                                 arrangement: arrangement, automaticCues: [:])
    let sectionsURL = model.arrangementURL(saved.id)
    try cache.write(to: sectionsURL)
    try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)],
                                          ofItemAtPath: sectionsURL.path)
    let originalBytes = try Data(contentsOf: sectionsURL)
    let manual = PerformanceCue(frame: 88_200, kind: .cue)
    model.performance.cues[saved.id] = [7: manual]
    model.loadNativeMusic(originalItem, deck: .b)
    model.pressPlay(deck: .b)
    await model.flushWrites()
    await model.flushWaveforms()
    let peer = try #require(model.playback.core.snapshot()?.b)
    try #require(peer.phase == .playing)
    try #require(model.track(.b)?.analysis.waveform == analysis.waveform)
    if warm { await model.prepareArrangement(deck: .b) }

    let peerWaveform = BrowserFreezeCounter()
    let peerPreparation = BrowserFreezeCounter()
    withObservationTracking { _ = model.track(.b) } onChange: { peerWaveform.increment() }
    withObservationTracking { _ = model.waveformPreparation[.b] } onChange: { peerPreparation.increment() }
    model.loadNativeMusic(provider.item, deck: .a)
    await model.flushWrites()
    await model.flushWaveforms()
    let replacement = try #require(model.track(.a))
    try #require(replacement.id == saved.id && replacement.nativeSourceNeedsAnalysis == true)
    #expect(replacement.analysis.frameCount == analysis.frameCount)
    #expect(replacement.nativeAudioFingerprint != original.audioFingerprint)
    await model.prepareArrangement(deck: .a)
    #expect(model.sectionColourRanges(deck: .a, track: replacement).isEmpty)
    #expect(model.arrangementCueTimeline(deck: .a) == nil)
    #expect(model.arrangementStatus(deck: .a) == nil)
    var legacyRefresh = replacement
    legacyRefresh.nativeSourceNeedsAnalysis = nil
    #expect(legacyRefresh.arrangementSource == nil)
    #expect(model.sectionColourRanges(deck: .a, track: legacyRefresh).isEmpty)
    await model.prepareArrangement(deck: .b)
    let playing = try #require(model.track(.b))
    let retainedOriginalWaveform = playing.analysis.waveform == analysis.waveform
    #expect(retainedOriginalWaveform)
    #expect(peerWaveform.value == 0)
    #expect(peerPreparation.value == 0)
    #expect(model.sectionColourRanges(deck: .b, track: playing).first?.role == .intro)
    #expect(model.arrangementCueTimeline(deck: .b) != nil)
    #expect(model.playback.core.snapshot()?.b.generation == peer.generation)
    #expect(model.playback.core.snapshot()?.b.phase == .playing)
    #expect(model.performance.cues[saved.id]?[7] == manual)
    var edited = arrangement
    edited.sections[0].name = "Reviewed intro"
    edited.sections[0].locked = true
    #expect(model.updateArrangement(edited, deck: .b))
    await model.flushPreferenceWrites()
    #expect(await model.currentLibraryArrangement(playing)?.arrangement.sections.first?.name == "Reviewed intro")
    #expect(try Data(contentsOf: sectionsURL) == originalBytes)

    var verified = replacement
    verified.analysis = try await AnalysisWorker.shared.waveformOnly(url: try #require(provider.item.assetURL))
    verified.nativeSourceNeedsAnalysis = nil
    #expect(model.arrangements[verified] == nil)
    let replacementSections = TrackArrangement(sections: [.init(start: 0, end: end, role: .verse)], landmarks: [],
                                                musicalEnd: end, rhythmicEnd: nil)
    model.arrangements[verified] = replacementSections
    #expect(model.sectionColourRanges(deck: .a, track: verified).first?.role == .verse)
    #expect(model.sectionColourRanges(deck: .b, track: playing).first?.label == "Reviewed intro")
    var returned = model.library
    returned.replaceTrack(at: try #require(returned.trackIndex(id: saved.id)), with: saved)
    returned.revision += 1
    model.adoptLibrary(returned)
    #expect(await model.currentLibraryArrangement(playing)?.arrangement.sections.first?.name == "Reviewed intro")
    #expect(try Data(contentsOf: sectionsURL) == originalBytes)
    await model.finishForShutdown()

    try store.save(returned)
    let idle = try ReplicaModel(root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let adopted = try await idle.saveSharedArrangement(cache, track: saved)
    #expect(adopted?.arrangement.sections.first?.name == "Reviewed intro")
    #expect(try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: sectionsURL))
        .arrangement.sections.first?.name == "Reviewed intro")
    await idle.finishForShutdown()
}

@Test @MainActor func deckRecallReopensTheExactNativeSourceWithoutExporting() async throws {
    let (first, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    first.loadNativeMusic(provider.item, deck: .a)
    await first.flushWrites()
    let track = try #require(first.track(.a))
    first.jump(10_001.25, deck: .a, quantized: false)
    first.setSync(false, deck: .a)
    first.perform(.flux, deck: .a, enabled: true)
    if first.playback.core.snapshot()?.a.keylock == true { first.toggleKeylock(deck: .a) }
    await first.finishForShutdown()

    provider.directOpens = 0
    provider.exports = 0
    let reopened = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider, deferWorkspaceLoad: true)
    #expect(reopened.pendingDeckRecall[.a]?.trackID == track.id)
    #expect(reopened.playback.core.snapshot()?.a.phase == .empty)
    await reopened.refreshMusicLibrary()
    reopened.startDeckRecall(visibleDecks: DeckID.primary)
    await reopened.flushWrites()
    #expect(reopened.track(.a)?.id == track.id)
    let recalled = try #require(reopened.playback.core.snapshot()?.a)
    #expect(recalled.phase == .ready)
    #expect(recalled.sourceFrame == 10_001.25)
    #expect(!recalled.synced && !recalled.keylock)
    #expect(recalled.fluxEnabled)
    #expect(provider.directOpens == 1 && provider.exports == 0)
    await reopened.finishForShutdown()
}

@Test @MainActor func nativeLoadHistoryBoundsEventsAndRejectsStaleWaveformMounts() {
    let health = PerformanceHealthRecorder()
    let loadingPeer = UUID()
    let awaitingWaveform = UUID()
    let peerWaveform = UUID()
    let start = NativeLoadStage("selection")
    health.beginLoad(awaitingWaveform, deck: .c, peerPlaying: true, stage: start)
    health.bindWaveform(peerWaveform, deck: .c, owner: awaitingWaveform)
    health.finishLoad(awaitingWaveform, deck: .c)
    #expect(!health.deliveredDuringLoad(at: start.uptimeSeconds, previous: nil))
    health.beginLoad(loadingPeer, deck: .b, peerPlaying: true, stage: start)
    let ordinaryLoad = UUID()
    health.beginLoad(ordinaryLoad, deck: .a, peerPlaying: true, stage: start)
    health.finishLoad(ordinaryLoad, deck: .a)
    #expect(health.deliveredDuringLoad(at: start.uptimeSeconds + 0.016, previous: start.uptimeSeconds))
    for _ in 0..<40 {
        health.beginLoad(UUID(), deck: .a, peerPlaying: true, stage: NativeLoadStage("selection"))
    }
    health.markLoad(loadingPeer, "transportCommitted")
    health.waveformMounted(peerWaveform, deck: .c, coverage: .complete)
    #expect(health.report.nativeLoads.first { $0.owner == loadingPeer }?.stages.last?.name == "transportCommitted")
    #expect(health.report.nativeLoads.first { $0.owner == awaitingWaveform }?.stages.last?.name == "fullWaveformMounted")
    #expect(health.report.olderNativeLoadsWithLongestDisplayGaps.isEmpty)
    let owner = UUID()
    let load = UUID()
    health.beginLoad(owner, deck: .a, peerPlaying: true, stage: NativeLoadStage("selection"))
    health.bindWaveform(load, deck: .a, owner: owner)
    health.waveformMounted(UUID(), deck: .a)
    health.waveformMounted(load, deck: .b)
    #expect(health.report.nativeLoads.last?.stages.count == 1)
    health.waveformMounted(load, deck: .a)
    health.waveformMounted(load, deck: .a)
    #expect(health.report.nativeLoads.count == 16)
    #expect(health.report.nativeLoads.last?.stages.map(\.name) == ["selection", "waveformMounted"])
}

@Test @MainActor func longNativeMixColdAndWarmLoadsKeepPeerLoopAndAudioIdentity() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let url = root.appendingPathComponent("mix.caf")
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8000))
    buffer.frameLength = 8000
    buffer.floatChannelData![0].initialize(repeating: 0.15, count: 8000)
    do {
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        for _ in 0..<(64 * 60) { try file.write(from: buffer) }
    }
    let provider = DirectNativeLibrary(url: url)
    let mix = MusicLibraryItem(source: provider.item.source, title: "Mix", artist: "Fixture",
                               duration: 3840, assetURL: url, availability: .available)
    let model = try ReplicaModel(root: root.appendingPathComponent("workspace"),
                                 playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let core = model.playback.core
    let reference = try SampleTransport()
    let pcm = (0..<96000).map { Float(($0 / 2) % 128) / 256 }
    let asset = try PCMAsset(interleavedStereo: pcm, sampleRate: 48000)
    for engine in [core, reference] {
        let generation = try engine.load(asset, deck: .a, grid: nil, synced: false)
        try engine.play(deck: .a, generation: generation)
        try engine.perform(.loop, deck: .a, generation: generation, value: 0, end: 8192)
        _ = engine.renderOffline(frames: 512)
    }
    model.refreshPlayback()
    for _ in 0..<2 {
        model.showLibrary()
        model.loadNativeMusic(mix, deck: .b)
        #expect(model.pendingNativeSelection[.b]?.id == mix.id)
        for _ in 0..<40 {
            let output = core.renderOffline(frames: 512)
            let expected = reference.renderOffline(frames: 512)
            #expect(output.left == expected.left && output.right == expected.right)
            try await Task.sleep(for: .milliseconds(2))
        }
        await model.flushWrites()
        #expect(model.track(.b)?.analysis.duration == 3840)
        #expect(core.snapshot()?.a.loopEnabled == true && core.snapshot()?.a.phase == .playing)
    }
    let traces = model.performanceHealth.report.nativeLoads
    try #require(traces.count == 2)
    #expect(traces[0].sourceIdentity != nil && traces[0].sourceIdentity == traces[1].sourceIdentity)
    #expect(traces[0].audioFingerprint != nil && traces[0].audioFingerprint == traces[1].audioFingerprint)
    #expect(traces[0].stages.contains { $0.name == "registrationRequested" })
    #expect(traces[1].stages.contains { $0.name == "registrationReused" })
    for trace in traces {
        let start = try #require(trace.stages.first?.uptimeSeconds)
        print("Native mix", trace.stages.map { ($0.name, ($0.uptimeSeconds - start) * 1000, $0.thread) })
    }
    model.stopAudio()
    await model.finishForShutdown()
}

/// A shared grid/key result can coexist with a partial local waveform. The idle
/// catalogue pass must finish that waveform, not wait for a deck selection.
@Test @MainActor func idleLibraryAnalysisCompletesAndReusesNativeWaveform() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let provider = DirectNativeLibrary(url: base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav"))
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), musicLibraryProvider: provider)
    let opening = try await NativePlaybackOpening.open(
        url: try #require(provider.item.assetURL), sourceIdentity: provider.item.id)
    let service = try await model.service
    let registered = try await service.registerNativePlayback(
        analysis: opening.analysis, metadata: .init(item: provider.item), audioFingerprint: opening.audioFingerprint)
    let original = try #require(registered.track(for: provider.item.source))
    var preparation = original.preparation
    preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 441, sampleRate: original.analysis.sampleRate)
    preparation.gridIsManual = true
    preparation.correctedKey = .init(tonic: 1, mode: .minor)
    let corrected = try await service.updatePreparation(trackID: original.id, preparation: preparation)
    model.adoptLibrary(corrected)
    let partial = try #require(corrected.track(id: original.id))
    try #require(partial.analysis.waveformDecodedFrames != nil)
    #expect(partial.grid != nil && partial.key != nil)

    let full = try await model.prepareLibraryWaveform(partial, item: provider.item)
    #expect(full.analysis.waveformDecodedFrames == nil)
    #expect(full.preparation == preparation)
    #expect(provider.directOpens == 1 && provider.exports == 0)
    #expect(model.loaded.values.isEmpty)
    let hydrated = try model.store.hydrate(full)
    let bins = hydrated.analysis.waveform
    #expect(bins.count == 1 + (full.analysis.frameCount - 1) / Int64(full.analysis.waveformFramesPerBin))

    // A valid disk cache needs no Music source access at all.
    let reused = try await model.prepareLibraryWaveform(full, item: provider.item)
    #expect(reused.analysis.waveformReference == full.analysis.waveformReference)
    #expect(provider.directOpens == 1)
    let cache = model.store.waveformDirectory.appendingPathComponent(try #require(full.analysis.waveformReference))
    try Data([0, 1, 2]).write(to: cache)
    let fixed = try await model.prepareLibraryWaveform(reused, item: provider.item)
    #expect(provider.directOpens == 2)
    #expect(try model.store.hydrate(fixed).analysis.waveform == bins)
    #expect(fixed.preparation == preparation)
    try FileManager.default.removeItem(at: cache)
    let restored = try await model.prepareLibraryWaveform(fixed, item: provider.item)
    #expect(provider.directOpens == 3)
    #expect(try model.store.hydrate(restored).analysis.waveform == bins)
    #expect(restored.preparation == preparation)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true]) @MainActor
func expandedBrowserDismissesImmediatelyAndPendingViewSurvivesHeldTransport(reopen: Bool, playlist: Bool) async throws {
    let (model, provider, root) = try await directNativeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let opening = AsyncStream<Void>.makeStream()
    provider.openingGate = opening.stream
    let prior = AsyncStream<Void>.makeStream()
    defer {
        opening.continuation.finish()
        prior.continuation.finish()
    }
    model.playbackLoads = Task { for await _ in prior.stream {} }
    let library = WorkspaceLibrary()
    model.activeLibraryWorkspace = library
    library.panel.updateViewport(width: 1112, height: 774, presented: false)
    library.panel.present(fullyExpanded: !playlist)
    let dismissals = BrowserFreezeCounter()
    let subscription = model.browserLoadDismissals.sink {
        dismissals.increment()
        library.panel.setPresented(false)
    }
    defer { subscription.cancel() }
    let entry = LibraryBrowserEntry(nativeItem: provider.item, track: nil)
    model.showLibrary(fullyExpanded: !playlist)
    model.selectedTrackID = entry.id
    model.loadLibraryEntry(entry, deck: .a, revealImmediately: playlist)
    #expect(!model.browserVisible && library.panel.isAtClosedStop && dismissals.value == 1)
    #expect(model.browserLoadDestination == .a)
    #expect(model.pendingNativeSelection[.a]?.id == provider.item.id)
    #expect(model.loaded[.a] == nil)
    opening.continuation.finish()
    let deadline = ContinuousClock.now + .seconds(5)
    while model.performanceHealth.report.nativeLoads.last?.stages.contains(where: { $0.name == "loadTaskEntered" }) != true,
        ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(1))
    }
    try #require(model.performanceHealth.report.nativeLoads.last?.stages.contains(where: { $0.name == "loadTaskEntered" }) == true)
    #expect(model.pendingNativeSelection[.a]?.id == provider.item.id)
    #expect(model.loaded[.a] == nil)
    #expect(model.pendingNativeWaveforms[.a]?.analysis.waveform.isEmpty == false)
    #expect(model.performanceHealth.report.nativeLoads.last?.stages.contains(where: { $0.name == "transportRequested" }) == false)
    if reopen {
        model.showLibrary(fullyExpanded: true)
        library.panel.present(fullyExpanded: true)
        model.selectedTrackID = "later-selection"
    }
    prior.continuation.finish()
    await model.flushWrites()
    #expect(model.track(.a)?.musicLibrarySources == [provider.item.source])
    #expect(model.pendingNativeSelection[.a] == nil)
    #expect(model.pendingNativeWaveforms[.a] == nil)
    #expect(model.browserVisible == reopen)
    #expect(dismissals.value == 1)
    if reopen { #expect(model.selectedTrackID == "later-selection") }
    let stages = try #require(model.performanceHealth.report.nativeLoads.last?.stages.map(\.name))
    let task = try #require(stages.firstIndex(of: "loadTaskEntered"))
    let published = try #require(stages.firstIndex(of: "deckPresentationPublished"))
    let transport = try #require(stages.firstIndex(of: "transportRequested"))
    #expect(task < published && published < transport)
    await model.finishForShutdown()
}
