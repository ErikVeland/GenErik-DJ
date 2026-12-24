import Combine
import Foundation
import Observation
import Testing

@testable import TDJCore
@testable import TDJInterface

final class BrowserFreezeCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func increment() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
}

@MainActor final class BrowserPanelWriteLog {
    private(set) var previousHeights: [Double] = []

    func watch(_ library: WorkspaceLibrary) {
        withObservationTracking { _ = library.panel.extent } onChange: { [weak self, weak library] in
            MainActor.assumeIsolated {
                guard let self, let library else { return }
                self.previousHeights.append(library.panel.extent)
                self.watch(library)
            }
        }
    }
}

@MainActor func browserFreezeFixture() async throws -> (ReplicaModel, URL) {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = try WorkspaceStore(root: root)
    var library = LibrarySnapshot()
    // Use the generator's known grids. This check does not test music analysis.
    for (name, frames, bpm) in [("clock-a-120.wav", Int64(705600), 120.0), ("clock-b-128.wav", Int64(661500), 128.0)] {
        let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/" + name)
        try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent(name))
        let analysis = AudioAnalysis(
            implementation: "browser-freeze-fixture", configurationID: "fixture",
            contentSHA256: try AudioAnalyzer.sha256(url: source), sampleRate: 44100, frameCount: frames,
            channelCount: 2, waveformFramesPerBin: 441, waveform: [], bpm: bpm, beatAnchorFrame: 0,
            tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        library.tracks.append(try Track(title: name, mediaFilename: name, analysis: analysis))
    }
    try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), automaticTraktorSources: [])
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    return (model, root)
}

@Test @MainActor func workspaceBrowserObservesTheClosedStopWithoutFollowingDragGeometry() {
    let library = WorkspaceLibrary()
    func observeStop() -> BrowserFreezeCounter {
        let count = BrowserFreezeCounter()
        withObservationTracking { _ = library.isAtClosedStop } onChange: { count.increment() }
        return count
    }

    let resting = observeStop()
    library.panel.updateViewport(width: 1112, height: 774, presented: false)
    #expect(library.isAtClosedStop && resting.value == 0)
    library.panel.beginDrag()
    #expect(!library.isAtClosedStop && resting.value == 1)
    let moving = observeStop()
    let geometry = BrowserFreezeCounter()
    withObservationTracking { _ = library.panel.extent } onChange: { geometry.increment() }
    for position in [24.0, 64.0, 144.0, 96.0, 0.0] {
        library.panel.updateDrag(translation: position)
        #expect(!library.isAtClosedStop && library.panel.extent == position)
        #expect(moving.value == 0)
    }
    #expect(geometry.value == 1)
    library.panel.cancelDrag()
    #expect(library.isAtClosedStop && moving.value == 1)

    library.panel.beginDrag()
    library.panel.updateDrag(translation: 170)
    let opening = observeStop()
    library.panel.endDrag(velocity: 0)
    #expect(!library.isAtClosedStop && library.panel.acceptsContentInput && opening.value == 0)
    library.panel.beginDrag()
    library.panel.updateDrag(translation: -170)
    #expect(!library.isAtClosedStop && !library.panel.acceptsContentInput && opening.value == 0)
    library.panel.endDrag(velocity: 0)
    #expect(library.isAtClosedStop && opening.value == 1)
}

@Test @MainActor func browserHandleCannotTakeOverAHeaderDrag() throws {
    let library = WorkspaceLibrary()
    library.panel.updateViewport(width: 1112, height: 774, presented: true)
    let original = library.panel.extent
    try #require(library.beginDrag(from: .header))
    library.updateDrag(translation: -40, from: .header)
    try #require(library.panel.extent == original - 40)
    let geometry = BrowserFreezeCounter()
    withObservationTracking { _ = library.panel.extent } onChange: { geometry.increment() }

    #expect(!library.beginDrag(from: .handle))
    library.updateDrag(translation: -180, from: .handle)
    #expect(library.endDrag(velocity: -800, from: .handle) == nil)
    #expect(!library.cancelDrag(from: .handle))
    #expect(geometry.value == 0)
    #expect(library.panel.isDragging && library.panel.extent == original - 40)

    library.updateDrag(translation: -60, from: .header)
    #expect(library.panel.extent == original - 60)
    #expect(library.cancelDrag(from: .header))
    #expect(!library.panel.isDragging && library.panel.extent == original)
}

@Test @MainActor func interruptedBrowserHeaderCannotCancelTheNextHandleDrag() throws {
    let library = WorkspaceLibrary()
    library.panel.updateViewport(width: 1112, height: 774, presented: true)
    try #require(library.beginDrag(from: .header))
    library.updateDrag(translation: -60, from: .header)
    library.panel.updateViewport(width: 834, height: 1052, presented: true)
    let original = library.panel.extent
    #expect(!library.panel.isDragging)
    try #require(library.beginDrag(from: .handle))
    #expect(!library.beginDrag(from: .header))
    library.updateDrag(translation: -40, from: .handle)

    library.updateDrag(translation: -180, from: .header)
    #expect(!library.cancelDrag(from: .header))
    #expect(!library.finishHeaderPull(close: true))
    #expect(library.panel.isDragging && library.panel.extent == original - 40)
    #expect(library.endDrag(velocity: 0, from: .handle) == false)
    #expect(!library.panel.isDragging && library.panel.extent == original - 40)
}

@Test(arguments: [false, true], [false, true]) @MainActor
func browserHeaderReleasePublishesOneHeight(close: Bool, pastClosed: Bool) throws {
    let library = WorkspaceLibrary()
    library.panel.updateViewport(width: 1112, height: 774, presented: true)
    let openHeight = library.panel.extent
    try #require(library.beginDrag(from: .header))
    library.updateDrag(translation: pastClosed ? -openHeight - 12 : -80, from: .header)
    let pulledHeight = library.panel.extent
    let writes = BrowserPanelWriteLog()
    writes.watch(library)

    try #require(library.finishHeaderPull(close: close))
    #expect(writes.previousHeights == [pulledHeight])
    #expect(library.isAtClosedStop == close)
    #expect(!library.panel.isDragging)
    #expect(library.panel.extent == (close ? 0 : openHeight))
    library.panel.setPresented(true)
    #expect(library.panel.extent == openHeight)
}

@Test(arguments: [false, true]) @MainActor
func browserDragPublishesOnlyHeightChanges(towardClosed: Bool) throws {
    let library = WorkspaceLibrary()
    library.panel.updateViewport(width: 1112, height: 774, presented: true)
    let original = library.panel.extent
    let height = towardClosed ? 0 : library.panel.maximumExtent
    let direction = towardClosed ? -1.0 : 1.0
    try #require(library.beginDrag(from: .handle))
    let firstMove = BrowserFreezeCounter()
    withObservationTracking { _ = library.panel.extent } onChange: { firstMove.increment() }
    library.updateDrag(translation: height - original + direction, from: .handle)
    #expect(firstMove.value == 1)
    try #require(library.panel.extent == height && library.panel.isAtStop)

    let clamped = BrowserFreezeCounter()
    for distance in [10.0, 30.0, 20.0] {
        withObservationTracking { _ = library.panel.extent } onChange: { clamped.increment() }
        library.updateDrag(translation: height - original + direction * distance, from: .handle)
    }
    #expect(clamped.value == 0)
    #expect(library.panel.extent == height && library.panel.isDragging)

    let retreat = BrowserFreezeCounter()
    withObservationTracking { _ = library.panel.extent } onChange: { retreat.increment() }
    let half = library.panel.maximumExtent / 2
    library.updateDrag(translation: half - original, from: .handle)
    #expect(retreat.value == 1)
    #expect(library.panel.extent == half)
    #expect(library.endDrag(velocity: 0, from: .handle) == false)
    #expect(!library.panel.isDragging && library.panel.extent == half)
}

@Suite(.serialized) struct BrowserFreezeRegressionTests {
    @Test @MainActor func observationControlDetectsTheLegacyMutationPath() async throws {
        let (model, root) = try await browserFreezeFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let cancelled = BrowserFreezeCounter()
        withObservationTracking {
            model.access(keyPath: \.browserPresentationID)
        } onChange: { cancelled.increment() }
        model.showSuggestions(destination: .b)
        #expect(cancelled.value == 0)
        // Recreate the old setter's notification to prove that the observer is active.
        model.withMutation(keyPath: \.browserPresentationID) {}
        #expect(cancelled.value == 1)
        await model.finishForShutdown()
    }

    @Test @MainActor func repeatedRecommendationsBypassPendingObserversAndPreserveOfflineAudio() async throws {
        let (model, root) = try await browserFreezeFixture()
        let (reference, referenceRoot) = try await browserFreezeFixture()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: referenceRoot)
        }
        let cancelled = BrowserFreezeCounter()
        // Represent pending reads from a long session without changing the app's request path.
        for _ in 0..<10_000 {
            withObservationTracking {
                model.access(keyPath: \.browserPresentationID)
            } onChange: { cancelled.increment() }
        }
        let delivered = BrowserFreezeCounter()
        let incoherent = BrowserFreezeCounter()
        let subscription = model.browserPresentationRequests.sink { request in
            delivered.increment()
            if model.suggestionDestination != .b || !model.browserVisible || !model.browserPresentationExpands
                || request != model.browserPresentationID
            { incoherent.increment() }
        }
        defer { subscription.cancel() }
        let loaded = model.loaded
        model.pressPlay(deck: .a)
        reference.pressPlay(deck: .a)
        await model.flushTransportRequests()
        await reference.flushTransportRequests()
        let sync = try #require(model.playback.core.snapshot()).a.synced
        var maximumDifference: Float = 0
        var referencePeak: Float = 0
        var allFinite = true
        var requests = Set<UUID>()
        let clock = ContinuousClock()
        var requestTime = Duration.zero
        for index in 0..<128 {
            if index.isMultiple(of: 2) { model.browserVisible = false }
            let start = clock.now
            model.showSuggestions(destination: .b)
            requestTime += start.duration(to: clock.now)
            requests.insert(model.browserPresentationID)
            #expect(model.suggestionDestination == .b && model.browserVisible && model.browserPresentationExpands)
            let actual = model.playback.core.renderOffline(frames: 512)
            let expected = reference.playback.core.renderOffline(frames: 512)
            #expect(actual.left.count == expected.left.count && actual.right.count == expected.right.count)
            for (a, b) in zip(actual.left + actual.right, expected.left + expected.right) {
                allFinite = allFinite && a.isFinite && b.isFinite
                maximumDifference = max(maximumDifference, abs(a - b))
                referencePeak = max(referencePeak, abs(b))
            }
            let state = try #require(model.playback.core.snapshot())
            let referenceState = try #require(reference.playback.core.snapshot())
            #expect(state.a.phase == referenceState.a.phase)
            #expect(state.a.sourceFrame == referenceState.a.sourceFrame)
            #expect(state.a.synced == sync)
            await Task.yield()
        }
        await model.flushSuggestions()
        #expect(model.suggestions.count == 1)
        #expect(!loaded.values.contains(try #require(model.suggestions.first).id))
        #expect(delivered.value == 128 && requests.count == 128)
        #expect(cancelled.value == 0 && incoherent.value == 0)
        #expect(model.loaded == loaded)
        #expect(allFinite && referencePeak > 0)
        #expect(maximumDifference == 0)
        print("R428: 10000 pending observers, 128 requests, request time \(requestTime), maximum audio difference \(maximumDifference)")
        await model.finishForShutdown()
        await reference.finishForShutdown()
    }
}

@Test @MainActor func playbackCommitKeepsThePreparedTrackAndUpdatesTransport() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    try #require(model.playback.core.snapshot()?.a.phase == .playing)
    let second = model.library.tracks[1]
    try #require(second.analysis.waveform.isEmpty && second.analysis.waveformReference == nil)
    model.load(trackID: second.id, deck: .b)
    #expect(!model.preparingWaveforms.contains(second.id))
    let token = try #require(model.loadIdentity(.b))
    try #require(model.track(.b)?.id == second.id && model.isPreparingTrack(.b))
    try #require(model.waveformTransport(.b) == nil)
    let track = BrowserFreezeCounter()
    let identity = BrowserFreezeCounter()
    let transport = BrowserFreezeCounter()
    withObservationTracking { _ = model.track(.b) } onChange: { track.increment() }
    withObservationTracking { _ = model.loadIdentity(.b) } onChange: { identity.increment() }
    withObservationTracking { _ = model.waveformTransport(.b) } onChange: { transport.increment() }
    await model.flushWrites()
    await model.flushWaveforms()
    model.refreshPlayback()
    let generation = try #require(model.playback.core.snapshot()?.b.generation)
    #expect(model.waveformTransport(.b)?.generation == generation)
    #expect(model.waveformPlayback(.b)?.generation == generation)
    #expect(transport.value == 1)
    #expect(model.loadIdentity(.b) == token)
    #expect(track.value == 0)
    #expect(identity.value == 0)
    model.load(trackID: second.id, deck: .b)
    #expect(model.loadIdentity(.b) != token)
    #expect(model.waveformTransport(.b) == nil)
    #expect(track.value == 1)
    #expect(identity.value == 1)
    await model.flushWrites()
    model.refreshPlayback()
    let replacement = try #require(model.waveformPlayback(.b))
    #expect(replacement.generation != generation)
    #expect(model.waveformTransport(.b)?.generation == replacement.generation)
    await model.finishForShutdown()
}

@Test @MainActor func peerDeckLoadDoesNotInvalidatePlayingTrackOrWaveform() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    try #require(model.playback.core.snapshot()?.a.phase == .playing)
    let first = try #require(model.track(.a))
    let second = model.library.tracks[1]
    let track = BrowserFreezeCounter()
    let identity = BrowserFreezeCounter()
    let transport = BrowserFreezeCounter()
    let progress = BrowserFreezeCounter()
    let destination = BrowserFreezeCounter()
    withObservationTracking { _ = model.track(.a) } onChange: { track.increment() }
    withObservationTracking { _ = model.loadIdentity(.a) } onChange: { identity.increment() }
    withObservationTracking { _ = model.waveformTransport(.a) } onChange: { transport.increment() }
    withObservationTracking { _ = model.waveformPreparation[.a] } onChange: { progress.increment() }
    withObservationTracking { _ = model.track(.b) } onChange: { destination.increment() }
    model.load(trackID: second.id, deck: .b)
    await model.flushWrites()
    await model.flushWaveforms()
    #expect(model.track(.a)?.id == first.id && model.track(.b)?.id == second.id)
    #expect(destination.value == 1)
    #expect(track.value == 0)
    #expect(identity.value == 0)
    #expect(transport.value == 0)
    #expect(progress.value == 0)
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    await model.finishForShutdown()
}

@Test @MainActor func readyWaveformDoesNotPublishPreparationDuringDeckLoad() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.pressPlay(deck: .a)
    let peer = try #require(model.playback.core.snapshot()?.a)
    try #require(peer.phase == .playing)

    var library = model.library
    let track = library.tracks[1]
    let url = model.store.mediaDirectory.appendingPathComponent(track.mediaFilename)
    let analysis = try await AnalysisWorker.shared.waveformOnly(url: url)
    library.tracks[1].analysis = analysis
    let saved = try model.store.save(library)
    let compact = try #require(saved.track(id: track.id))
    try #require(compact.analysis.waveform.isEmpty && compact.analysis.waveformReference != nil)
    model.adoptLibrary(try model.store.load())
    try #require(model.library.track(id: track.id)?.analysis.waveform == analysis.waveform)

    let release = AsyncStream<Void>.makeStream()
    defer { release.continuation.finish() }
    model.playbackLoads = Task { for await _ in release.stream {} }
    let progress = BrowserFreezeCounter()
    withObservationTracking { _ = model.waveformPreparation[.b] } onChange: { progress.increment() }
    model.load(trackID: track.id, deck: .b)
    #expect(model.waveformPreparation[.b] == nil)
    #expect(model.track(.b)?.analysis.waveform == analysis.waveform)
    #expect(model.cachedNativePreview(for: compact)?.analysis.waveform == analysis.waveform)
    let publication = BrowserFreezeCounter()
    withObservationTracking { _ = model.track(.b) } onChange: { publication.increment() }
    await model.flushWaveforms()
    #expect(progress.value == 0)
    #expect(publication.value == 0)

    release.continuation.finish()
    await model.flushWrites()
    #expect(model.waveformTrack(.b)?.analysis.waveform == analysis.waveform)
    #expect(model.playback.core.snapshot()?.a.generation == peer.generation)
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    await model.finishForShutdown()
}

@Test @MainActor func peerWaveformIgnoresOtherSectionsAndLoadFailures() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let first = try #require(model.track(.a))
    let second = model.library.tracks[1]
    let colour = BrowserFreezeCounter()
    let failure = BrowserFreezeCounter()
    let destination = BrowserFreezeCounter()
    withObservationTracking {
        _ = model.sectionColourRanges(deck: .a, track: first)
    } onChange: { colour.increment() }
    withObservationTracking { _ = model.trackLoadFailures[.a] } onChange: { failure.increment() }
    withObservationTracking { _ = model.arrangements[second] } onChange: { destination.increment() }
    model.arrangements[second] = TrackArrangement.prepare(analysis: second.analysis)
    model.trackLoadFailures[.b] = "The file is missing."
    #expect(destination.value == 1)
    #expect(colour.value == 0)
    #expect(failure.value == 0)
    model.loaded[.b] = first.id
    let shared = BrowserFreezeCounter()
    withObservationTracking {
        _ = model.sectionColourRanges(deck: .b, track: first)
    } onChange: { shared.increment() }
    model.arrangements[first] = TrackArrangement.prepare(analysis: first.analysis)
    #expect(colour.value == 1)
    #expect(shared.value == 1)
    model.trackLoadFailures[.a] = "The file is missing."
    #expect(failure.value == 1)
    await model.finishForShutdown()
}

@Test @MainActor func queuedPlayObservesOnlyItsOwnDeck() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let peer = BrowserFreezeCounter()
    let own = BrowserFreezeCounter()
    let all = BrowserFreezeCounter()
    withObservationTracking { _ = model.hasPendingPlay(.a) } onChange: { peer.increment() }
    withObservationTracking { _ = model.hasPendingPlay(.b) } onChange: { own.increment() }
    withObservationTracking { _ = model.playWhenReady } onChange: { all.increment() }

    model.cancelDeckLoadIntent(deck: .b)
    #expect(own.value == 0 && all.value == 0)
    model.preparingNativeMusic.insert(.b)
    model.nativeMusic.loadOwners[.b] = UUID()
    model.pressPlay(deck: .b)
    #expect(model.hasPendingPlay(.b) && model.playWhenReady == [.b])
    #expect(own.value == 1 && all.value == 1)
    let cancelled = BrowserFreezeCounter()
    withObservationTracking { _ = model.hasPendingPlay(.b) } onChange: { cancelled.increment() }
    model.pressPlay(deck: .b)
    #expect(!model.hasPendingPlay(.b) && model.playWhenReady.isEmpty)
    #expect(cancelled.value == 1)
    #expect(peer.value == 0)
    model.cancelNativeMusicLoad(deck: .b)
    await model.finishForShutdown()
}

@Test @MainActor func peerNativeSelectionOnlyNotifiesItsOwnDeck() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "2"),
        title: "Mix", artist: "", duration: 3884, assetURL: root, availability: .available)
    let peer = BrowserFreezeCounter()
    let same = BrowserFreezeCounter()
    let own = BrowserFreezeCounter()
    withObservationTracking {
        _ = model.pendingNativeSelection[.a]
        _ = model.pendingNativeWaveforms[.a]
    } onChange: { peer.increment() }
    withObservationTracking { _ = model.pendingNativeSelection[.b] } onChange: { own.increment() }
    model.pendingNativeSelection[.b] = item
    model.pendingNativeWaveforms[.b] = model.library.tracks[1]
    withObservationTracking { _ = model.pendingNativeSelection[.b] } onChange: { same.increment() }
    model.pendingNativeSelection[.b] = item
    #expect(same.value == 0)
    #expect(own.value == 1)
    model.pendingNativeSelection[.b] = nil
    #expect(same.value == 1)
    model.pendingNativeWaveforms[.b] = nil
    #expect(peer.value == 0)
    await model.finishForShutdown()
}

@Test @MainActor func historyWritesKeepSongRowsUntilTheTracksChange() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let events = model.library.events.count
    let before = model.browserTrackRevision
    let changes = BrowserFreezeCounter()
    withObservationTracking { _ = model.browserTrackRevision } onChange: { changes.increment() }
    model.load(trackID: model.library.tracks[1].id, deck: .b)
    await model.flushWrites()
    #expect(model.library.events.count > events)
    #expect(model.browserTrackRevision == before)
    #expect(changes.value == 0)
    var updated = model.library
    updated.tracks[0].title = "New title"
    model.adoptLibrary(updated.preparingTrackLookup())
    #expect(model.browserTrackRevision != before)
    #expect(changes.value == 1)
    await model.finishForShutdown()
}

@Test @MainActor func loadDismissalClosesOnlyItsOriginalBrowserPresentation() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let library = WorkspaceLibrary()
    model.activeLibraryWorkspace = library
    library.panel.updateViewport(width: 1366, height: 1024, presented: false)
    library.panel.present(fullyExpanded: true)
    let owner = UUID()
    model.nativeMusic.loadOwners[.a] = owner
    model.performanceHealth.beginLoad(owner, deck: .a, peerPlaying: true, stage: NativeLoadStage("selection"))
    let beforeRelease = ["selection", "browserDismissalStarted", "browserPanelClosed", "browserSearchReleaseStarted"]
    let dismissals = BrowserFreezeCounter()
    let subscription = model.browserLoadDismissals.sink {
        MainActor.assumeIsolated {
            dismissals.increment()
            #expect(library.isAtClosedStop)
            #expect(model.performanceHealth.report.nativeLoads.last?.stages.map(\.name) == beforeRelease)
        }
    }
    defer { subscription.cancel() }
    model.showLibrary(fullyExpanded: true)
    let selected = try #require(model.library.tracks.first?.id)
    model.selectedTrackID = selected
    let old = model.currentLibraryLoadPresentation()
    model.showLibrary(fullyExpanded: true)
    model.revealDeck(for: old, deck: .a, nativeLoadOwner: owner)
    #expect(library.panel.extent == library.panel.maximumExtent && dismissals.value == 0)
    #expect(model.browserLoadDestination == nil)
    #expect(model.dismissedLibrarySelectionID == nil && model.selectedTrackID == selected)
    #expect(model.performanceHealth.report.nativeLoads.last?.stages.map(\.name) == ["selection"])
    let current = model.currentLibraryLoadPresentation()
    model.selectedTrackID = selected
    model.revealDeck(for: current, deck: .a, nativeLoadOwner: owner)
    #expect(!model.browserVisible && library.panel.extent == 0)
    #expect(model.browserLoadDestination == .a)
    #expect(model.dismissedLibrarySelectionID == selected && model.selectedTrackID == nil)
    model.revealDeck(for: current, deck: .a, nativeLoadOwner: owner)
    #expect(dismissals.value == 1)
    let stages = try #require(model.performanceHealth.report.nativeLoads.last?.stages)
    #expect(stages.map(\.name) == beforeRelease + ["browserDismissalReturned"])
    #expect(stages.allSatisfy { $0.mainThread })
    #expect(stages.map(\.uptimeSeconds) == stages.map(\.uptimeSeconds).sorted())
    model.showLibrary(fullyExpanded: true)
    #expect(model.dismissedLibrarySelectionID == nil && model.selectedTrackID == nil)
    library.panel.setPresented(true)
    #expect(library.panel.extent == library.panel.maximumExtent)
    await model.finishForShutdown()
}


@Test @MainActor func searchLoadClosesRetainedPanelBeforeKeyboardViewportChanges() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let library = WorkspaceLibrary()
    model.activeLibraryWorkspace = library
    // Search keyboard consumes the lower part of the tablet workspace.
    library.panel.updateViewport(width: 1112, height: 430, presented: false)
    model.showLibrary(fullyExpanded: true)
    library.panel.present(fullyExpanded: true)
    let selected = try #require(model.library.tracks.last)
    model.selectedTrackID = selected.id
    let dismissals = BrowserFreezeCounter()
    let subscription = model.browserLoadDismissals.sink {
        MainActor.assumeIsolated {
            dismissals.increment()
            #expect(!model.browserVisible)
            #expect(library.isAtClosedStop)
            // Simulate the resize callback during release of search focus.
            library.panel.updateViewport(width: 1112, height: 774, presented: model.browserVisible)
            model.browserVisible = library.panel.extent > 0
        }
    }
    defer { subscription.cancel() }
    model.loadLibraryEntry(.init(track: selected), deck: .b, revealImmediately: true)
    #expect(dismissals.value == 1)
    #expect(library.panel.extent == 0)
    #expect(!model.browserVisible)
    #expect(model.browserLoadDestination == .b)
    #expect(model.selectedTrackID == nil)
    // A deliberate reopen after the load must still work.
    model.showLibrary(fullyExpanded: true)
    library.panel.present(fullyExpanded: true)
    #expect(model.browserVisible && library.panel.extent == library.panel.maximumExtent)
    await model.finishForShutdown()
}

@Test @MainActor func closedRetainedLoaderStopsObservingThePlayheadUntilReopen() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let library = WorkspaceLibrary()
    library.panel.updateViewport(width: 1112, height: 774, presented: false)
    let snapshot = try #require(model.playbackSnapshot)
    let closedUpdates = BrowserFreezeCounter()

    withObservationTracking {
        #expect(model.libraryLoadBeatPulse(.a, in: library) == 1)
    } onChange: { closedUpdates.increment() }
    model.playbackSnapshot = nil
    #expect(closedUpdates.value == 0)
    library.panel.setPresented(true)
    #expect(closedUpdates.value == 1)

    let openUpdates = BrowserFreezeCounter()
    model.playbackSnapshot = snapshot
    let visiblePulse = model.libraryLoadBeatPulse(.a)
    withObservationTracking {
        #expect(model.libraryLoadBeatPulse(.a, in: library) == visiblePulse)
    } onChange: { openUpdates.increment() }
    model.playbackSnapshot = nil
    #expect(openUpdates.value == 1)
    await model.finishForShutdown()
}

@Test(arguments: [true, false], [
    (expanded: true, playlist: false), (expanded: true, playlist: true),
    (expanded: false, playlist: false), (expanded: false, playlist: true),
]) @MainActor
func browserClearsTheLoadTargetWhileItClipsThePlayingLayout(
    playing: Bool, browser: (expanded: Bool, playlist: Bool)
) async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let workspace = WorkspaceLibrary()
    workspace.retainsClippedSelection = true
    workspace.panel.updateViewport(width: 1112, height: 774, presented: false)
    workspace.panel.present(fullyExpanded: true)
    if !browser.expanded { workspace.panel.adjust(by: -workspace.panel.extent / 2) }
    model.activeLibraryWorkspace = workspace
    if playing {
        model.pressPlay(deck: .a)
        _ = model.playback.core.renderOffline(frames: 512)
        model.refreshPlayback()
        try #require(model.controlDisplay.hasActiveDeck)
    }
    model.showLibrary()
    let track = try #require(model.library.tracks.last)
    let rowID = if browser.playlist {
        try #require(try LibraryPlaylistOccurrences.build(playlistID: "test", itemIDs: [track.id, track.id]).last?.id)
    } else { track.id }
    model.selectedTrackID = rowID
    let selection = model.libraryTrackSelection
    let revision = selection.revision
    let logicalChanges = BrowserFreezeCounter()
    let drawnChanges = BrowserFreezeCounter()
    let rowChanges = BrowserFreezeCounter()
    withObservationTracking { _ = selection.id } onChange: { logicalChanges.increment() }
    withObservationTracking { _ = selection.displayedID } onChange: { drawnChanges.increment() }
    withObservationTracking { _ = selection[rowID] } onChange: { rowChanges.increment() }

    model.revealDeck(for: model.currentLibraryLoadPresentation(), deck: .b)
    #expect(!model.browserVisible && model.selectedTrackID == nil && selection.revision != revision)
    #expect(logicalChanges.value == 1)
    let keepsDrawnSelection = playing && (browser.expanded || browser.playlist)
    #expect(selection.displayedID == (keepsDrawnSelection ? rowID : nil))
    #expect(selection[rowID] == keepsDrawnSelection)
    #expect(drawnChanges.value == (keepsDrawnSelection ? 0 : 1))
    #expect(rowChanges.value == (keepsDrawnSelection ? 0 : 1))

    model.showLibrary()
    #expect(model.browserVisible && model.selectedTrackID == nil && selection.displayedID == nil)
    #expect(!selection[rowID] && rowChanges.value == 1 && drawnChanges.value == 1)
    model.selectedTrackID = rowID
    #expect(selection[rowID] && selection.revision != revision)
    await model.finishForShutdown()
}

@Test @MainActor func libraryLoadUsesEndedTransportRatherThanStalePlayingDisplay() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let replacement = try #require(model.library.tracks.last)
    // A short resident source ends naturally. Do not rely on a streaming seek
    // whose asynchronous source preparation may leave transport playing.
    let frames = 4096
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: frames * 2), sampleRate: 44_100)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 512)
    model.refreshPlayback()
    try #require(model.controlDisplay[.a].phase == .playing)
    #expect(!model.libraryDeckCanLoad(.a))
    _ = core.renderOffline(frames: frames * 2)
    try #require(core.snapshot()?.a.phase == .ended)
    #expect(model.controlDisplay[.a].phase == .playing)
    #expect(model.libraryDeckCanLoad(.a))
    model.showLibrary()
    model.selectedTrackID = replacement.id
    model.loadLibraryEntry(.init(track: replacement), deck: .a, revealImmediately: true)
    #expect(!model.browserVisible)
    await model.flushWrites()
    #expect(model.loaded[.a] == replacement.id)
    await model.finishForShutdown()
}
