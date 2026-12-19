import Foundation
import TDJCore
import Testing

@testable import TDJInterface

private func instantLoadFixture(_ filename: String) -> URL {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    return base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/\(filename)")
}

@MainActor private func instantLoadModel() async throws -> (ReplicaModel, URL, Track) {
    let source = instantLoadFixture("clock-a-120.wav")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = try WorkspaceStore(root: root)
    let analysis = try await AnalysisWorker.shared.waveformOnly(url: source)
    let track = try Track(title: "Instant load", artist: "Fixture", mediaFilename: "clock.wav", analysis: analysis)
    try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent(track.mediaFilename))
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    return (try ReplicaModel(root: root, playback: PlaybackController(offline: true)), root, track)
}

@Test @MainActor func instantTrackLoadShowsWaveformBeforeAudioReadiness() async throws {
    let (model, root, track) = try await instantLoadModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let barrier = AsyncStream<Void>.makeStream()
    model.playbackLoads = Task { for await _ in barrier.stream {} }
    model.load(trackID: track.id, deck: .a)
    await model.flushWaveforms()
    #expect(model.preparingPlayback.contains(.a))
    #expect(model.track(.a)?.analysis.waveform.isEmpty == false)
    barrier.continuation.finish()
    await model.flushWrites()
    await model.finishForShutdown()
}

@Test @MainActor func instantTrackLoadQueuesPlayBeforeAnalysisAndKeepsTheAudioGeneration() async throws {
    let (model, root, track) = try await instantLoadModel()
    defer { try? FileManager.default.removeItem(at: root) }
    var reachedAudioBeforeAnalysis = false
    model.playback.loadCheckpoint = { checkpoint in
        if case .decoded = checkpoint {
            reachedAudioBeforeAnalysis = model.track(.a)?.analysis.musicalAnalysisDeferred == true
        }
    }
    model.load(trackID: track.id, deck: .a)
    model.pressPlay(deck: .a)
    #expect(model.playWhenReady.contains(.a))
    await model.flushWrites()
    #expect(reachedAudioBeforeAnalysis)
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    #expect(model.playWhenReady.isEmpty)
    #expect(model.track(.a)?.analysis.musicalAnalysisDeferred == true)
    let generation = model.playback.generations[.a]
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushDeckAnalysis()
    #expect(model.playback.core.performanceWorkGate.isProtected)
    #expect(model.track(.a)?.analysis.musicalAnalysisDeferred == true)
    #expect(model.playback.core.snapshot()?.a.phase.active == false)
    model.endPerformance()
    #expect(!model.playback.core.performanceWorkGate.isProtected)
    await model.flushDeckAnalysis()
    #expect(model.track(.a)?.analysis.musicalAnalysisDeferred != true)
    #expect(model.playback.generations[.a] == generation)
    #expect(model.playback.core.snapshot()?.a.phase.active == false)
    await model.finishForShutdown()
}

@Test @MainActor func instantTrackLoadSecondTapCancelsPendingPlay() async throws {
    let (model, root, track) = try await instantLoadModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .b)
    let button = DeckPlaybackButton(model: model, deck: .b)
    model.pressPlay(deck: .b)
    #expect(button.presentation.action == .cancelQueuedPlay)
    #expect(button.presentation.highlighted)
    model.pressPlay(deck: .b)
    #expect(model.playWhenReady.isEmpty)
    #expect(button.presentation.action == .play)
    #expect(!button.presentation.highlighted)
    await model.flushWrites()
    #expect(model.playback.core.snapshot()?.b.phase == .ready)
    await model.finishForShutdown()
}

@Test @MainActor func instantTrackLoadReplacementClearsPendingPlay() async throws {
    let (model, root, track) = try await instantLoadModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    model.pressPlay(deck: .a)
    model.load(trackID: track.id, deck: .a)
    #expect(model.playWhenReady.isEmpty)
    await model.flushWrites()
    #expect(model.playback.core.snapshot()?.a.phase == .ready)
    await model.finishForShutdown()
}

@Test @MainActor func deckRecallShowsSavedTitlesWhileAudioHasNoGeneration() async throws {
    let (first, root, track) = try await instantLoadModel()
    defer { try? FileManager.default.removeItem(at: root) }
    first.load(trackID: track.id, deck: .b)
    await first.flushWrites()
    #expect(first.playback.core.snapshot()?.b.phase == .ready)
    await first.finishForShutdown()
    let legacy = try JSONEncoder().encode([DeckID.b: DeckRecall(track)])
    try legacy.write(to: first.deckRecallURL)

    let reopened = try ReplicaModel(root: root, playback: PlaybackController(offline: true), deferWorkspaceLoad: true)
    #expect(reopened.pendingDeckRecall[.b]?.title == track.title)
    #expect(reopened.pendingDeckRecall[.b]?.state == nil)
    #expect(reopened.track(.b) == nil)
    #expect(reopened.playback.core.snapshot()?.b.phase == .empty)
    #expect(await reopened.prepareWorkspaceForUse())
    let release = AsyncStream<Void>.makeStream()
    reopened.playbackLoads = Task { for await _ in release.stream {} }
    reopened.startDeckRecall(visibleDecks: DeckID.primary)
    #expect(reopened.preparingTrack.contains(.b))
    #expect(reopened.playback.core.snapshot()?.b.phase == .empty)
    release.continuation.finish()
    await reopened.flushWrites()
    #expect(reopened.pendingDeckRecall[.b] == nil)
    #expect(reopened.track(.b)?.id == track.id)
    #expect(reopened.playback.core.snapshot()?.b.phase == .ready)
    await reopened.finishForShutdown()
}

@Test @MainActor func manualLoadSupersedesDeckRecallBeforeAudioCommits() async throws {
    let (first, root, track) = try await instantLoadModel()
    defer { try? FileManager.default.removeItem(at: root) }
    first.load(trackID: track.id, deck: .a)
    await first.flushWrites()
    await first.finishForShutdown()

    let reopened = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let release = AsyncStream<Void>.makeStream()
    reopened.playbackLoads = Task { for await _ in release.stream {} }
    reopened.startDeckRecall(visibleDecks: DeckID.primary)
    let recall = try #require(reopened.deckRecallAudio?.task)
    reopened.load(trackID: track.id, deck: .a)
    #expect(recall.isCancelled)
    #expect(reopened.pendingDeckRecall[.a] == nil)
    release.continuation.finish()
    await reopened.flushWrites()
    #expect(reopened.playback.core.snapshot()?.a.phase == .ready)
    #expect(reopened.trackLoadFailures.isEmpty)
    await reopened.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func deckRecallRestoresBothStoppedDecksAndKeepsSavedLoopInactive(streamed: Bool) async throws {
    let (first, root, track) = try await instantLoadModel()
    defer { try? FileManager.default.removeItem(at: root) }
    first.load(trackID: track.id, deck: .a)
    first.load(trackID: track.id, deck: .b)
    await first.flushWrites()
    first.setSync(false, deck: .a)
    if first.playback.core.snapshot()?.a.keylock == true { first.toggleKeylock(deck: .a) }
    if first.playback.core.snapshot()?.b.keylock == false { first.toggleKeylock(deck: .b) }
    first.setLoop(start: 22_050, end: 44_100, deck: .a)
    first.jump(44_075.25, deck: .a, quantized: false)
    first.jump(24_321.5, deck: .b, quantized: false)
    first.perform(.flux, deck: .a, enabled: true)
    first.perform(.flux, deck: .b, enabled: false)
    first.pressPlay(deck: .b, vinylStop: false)
    _ = first.playback.core.renderOffline(frames: 512)
    let before = try #require(first.playback.core.snapshot())
    #expect(before.a.sourceFrame == 44_075.25)
    #expect(before.a.loopEnabled && !before.a.synced && !before.a.keylock)
    #expect(before.a.fluxEnabled && !before.b.fluxEnabled)
    #expect(before.b.phase == .playing && before.b.keylock)
    #expect(before.b.sourceFrame > 24_321.5)
    await first.prepareForBackground()
    let reopened = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true, streamingPlayback: streamed), deferWorkspaceLoad: true)
    #expect(reopened.pendingDeckRecall[.a]?.title == track.title)
    #expect(reopened.pendingDeckRecall[.b]?.title == track.title)
    #expect(reopened.playback.core.snapshot()?.a.phase == .empty)
    #expect(reopened.playback.core.snapshot()?.b.phase == .empty)
    await first.finishForShutdown()

    #expect(await reopened.prepareWorkspaceForUse())
    reopened.startDeckRecall(visibleDecks: DeckID.primary)
    for deck in DeckID.primary {
        #expect(reopened.deckRecallAudio?.deck == deck)
        let task = try #require(reopened.deckRecallAudio?.task)
        await task.value
        for _ in 0..<200 where reopened.deckRecallAudio?.deck == deck {
            try await Task.sleep(for: .milliseconds(1))
        }
    }

    let recalled = try #require(reopened.playback.core.snapshot())
    #expect(recalled.a.phase == .ready && recalled.b.phase == .ready)
    #expect(recalled.a.sourceFrame == before.a.sourceFrame)
    #expect(recalled.b.sourceFrame == before.b.sourceFrame)
    #expect(!recalled.a.loopEnabled && !recalled.b.loopEnabled)
    #expect(recalled.a.loopStart == 22_050 && recalled.a.loopEnd == 44_100)
    #expect(!recalled.a.synced && recalled.b.synced)
    #expect(!recalled.a.keylock && recalled.b.keylock)
    #expect(recalled.a.fluxEnabled && !recalled.b.fluxEnabled)

    let silent = reopened.playback.core.renderOffline(frames: 512)
    #expect(silent.left.allSatisfy { $0 == 0 } && silent.right.allSatisfy { $0 == 0 })
    #expect(reopened.playback.core.snapshot()?.a.sourceFrame == recalled.a.sourceFrame)
    #expect(reopened.playback.core.snapshot()?.b.sourceFrame == recalled.b.sourceFrame)
    await reopened.flushDeckRecallWrites()
    #expect(DeckRecall.read(from: reopened.deckRecallURL)[.a]?.state?.loop?.bounds(frameCount: track.analysis.frameCount)
        == 22_050..<44_100)
    reopened.pressPlay(deck: .a, vinylStop: false)
    await reopened.flushTransportRequests()
    #expect(reopened.playback.core.snapshot()?.a.sourceFrame == recalled.a.sourceFrame)
    let audible = reopened.playback.core.renderOffline(frames: 512)
    #expect(audible.left.contains { $0 != 0 })
    let playing = try #require(reopened.playback.core.snapshot())
    #expect(playing.a.phase == .playing && !playing.a.loopEnabled)
    #expect(playing.a.sourceFrame > recalled.a.loopEnd)
    #expect(playing.b.phase == .ready && playing.b.sourceFrame == recalled.b.sourceFrame)
    reopened.pressPlay(deck: .a, vinylStop: false)
    await reopened.flushTransportRequests()

    reopened.load(trackID: track.id, deck: .a)
    await reopened.flushWrites()
    #expect(reopened.playback.core.snapshot()?.a.sourceFrame == 0)
    #expect(reopened.playback.core.snapshot()?.a.loopEnabled == false)
    #expect(reopened.playback.core.snapshot()?.a.fluxEnabled == false)
    await reopened.finishForShutdown()
}

@Test func deckRecallDecodesSavedStateBeforeFluxWasStored() throws {
    let data = Data("""
        {"audioIdentity":"fixture","sourceFrame":3200.25,"loop":{"start":1000,"end":6000},
        "synced":false,"keylock":true}
        """.utf8)
    let state = try JSONDecoder().decode(DeckRecall.State.self, from: data)
    #expect(state.sourceFrame == 3200.25)
    #expect(state.loop?.bounds(frameCount: 8000) == 1000..<6000)
    #expect(!state.synced && state.keylock)
    #expect(state.fluxEnabled == nil)
}

@Test(arguments: DeckID.primary)
@MainActor func deckRecallSkipsMissingTrackAndRestoresAvailableDeck(_ missingDeck: DeckID) async throws {
    let (first, root, availableTrack) = try await instantLoadModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let availableDeck: DeckID = missingDeck == .a ? .b : .a
    let missingAnalysis = try await AnalysisWorker.shared.waveformOnly(url: instantLoadFixture("clock-b-120.wav"))
    let missingTrack = try Track(title: "Missing track", mediaFilename: "missing.wav", analysis: missingAnalysis)
    await first.finishForShutdown()
    let recall = [missingDeck: DeckRecall(missingTrack), availableDeck: DeckRecall(availableTrack)]
    try JSONEncoder().encode(recall).write(to: first.deckRecallURL)

    let reopened = try ReplicaModel(
        root: root, playback: PlaybackController(offline: true, streamingPlayback: true), deferWorkspaceLoad: true)
    #expect(reopened.pendingDeckRecall[missingDeck]?.trackID == missingTrack.id)
    #expect(await reopened.prepareWorkspaceForUse())
    reopened.startDeckRecall(visibleDecks: [missingDeck, availableDeck])
    #expect(reopened.deckRecallAudio?.deck == availableDeck)
    let preparation = try #require(reopened.deckRecallAudio?.task)
    await preparation.value

    let snapshot = try #require(reopened.playback.core.snapshot())
    #expect(snapshot[missingDeck].phase == .empty)
    #expect(reopened.trackLoadFailures[missingDeck]?.contains(missingTrack.title) == true)
    #expect(snapshot[availableDeck].phase == .ready)
    #expect(snapshot[availableDeck].sourceFrame == 0)
    #expect(reopened.track(availableDeck)?.id == availableTrack.id)
    let rendered = reopened.playback.core.renderOffline(frames: 256)
    #expect(rendered.left.allSatisfy { $0 == 0 } && rendered.right.allSatisfy { $0 == 0 })
    await reopened.finishForShutdown()
}
