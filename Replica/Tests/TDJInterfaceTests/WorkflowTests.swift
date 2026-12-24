import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

@Test(arguments: ["GenErik DJ.app", "GenErik DJ Development.app"])
func packagedAppDoesNotUseFindersWorkingDirectory(_ appName: String) {
    let bundle = URL(fileURLWithPath: "/tmp/project/Replica/Build/\(appName)")
    #expect(
        DevelopmentWorkspace.resolve(override: nil, bundleURL: bundle, currentDirectory: "/").path
            == "/tmp/project/Replica/.workspace")
    #expect(
        DevelopmentWorkspace.resolve(override: "/tmp/explicit", bundleURL: bundle, currentDirectory: "/").path
            == "/tmp/explicit")
    #expect(
        DevelopmentWorkspace.resolve(
            override: nil, bundleURL: URL(fileURLWithPath: "/tmp/binary"), currentDirectory: "/tmp/project"
        ).path == "/tmp/project/.workspace")
}

@MainActor private func makeModel(offline: Bool = true) async throws -> (ReplicaModel, URL) {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: offline))
    await model.importFiles([base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")])
    return (model, root)
}

@Test @MainActor func playDoesNotWaitForUnrelatedPreparationPersistence() async throws {
    let (model, root) = try await makeModel(offline: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    let stalled = AsyncStream<Void>.makeStream()
    model.preparationWrites = Task { for await _ in stalled.stream {} }
    model.pressPlay(deck: .a)
    for _ in 0..<100 {
        if model.playback.core.snapshot()?.a.phase == .playing { break }
        await Task.yield()
    }
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    stalled.continuation.finish()
    await model.flushWrites()
    await model.flushTransportRequests()
    model.stopAudio()
}

@Test(arguments: [false, true]) @MainActor func waveformWaitsWhileAudioOwnsTheLaunchDeadline(requeue: Bool) async throws {
    let (model, root) = try await makeModel(offline: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first)
    #expect(track.analysis.sampleRate == 44100)
    model.load(trackID: track.id, deck: .a)
    model.load(trackID: track.id, deck: .b)
    await model.flushWrites()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 48000)
    model.refreshPlayback()
    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    #expect(model.playbackSnapshot?.b.phase == .queued)
    #expect(model.viewport[.b] == 0)
    #expect(try #require(model.playbackSnapshot?.b.leadInSourceFrame) < 0)
    let moved = requeue ? 1024 : 0
    if requeue {
        _ = model.playback.core.renderOffline(frames: moved)
        model.refreshPlayback()
        model.pressPlay(deck: .b)
        await model.flushTransportRequests()
        #expect(model.playbackSnapshot?.b.phase == .paused)
        #expect(model.playbackSnapshot?.b.sourceFrame == 0)
        #expect(model.playbackSnapshot?.b.leadInSourceFrame == nil)
        model.pressPlay(deck: .b)
        await model.flushTransportRequests()
        #expect(model.playbackSnapshot?.b.phase == .queued)
    }
    _ = model.playback.core.renderOffline(frames: 48000 - moved)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.b.phase == .queued)
    _ = model.playback.core.renderOffline(frames: 1)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.b.phase == .playing)
    #expect(model.playbackSnapshot?.b.lastStartOutputFrame == 96000)
    #expect(try #require(model.viewport[.b]) > 0)
    model.stopAudio()
    #expect(model.playbackSnapshot?.a.phase == .paused)
    #expect(model.playbackSnapshot?.b.phase == .paused)
}

@Test(arguments: [false, true])
@MainActor func explicitSyncToggleRestoresAlignmentAndRetainsOffChoice(withUnsyncedPeer: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer {
        model.stopAudio()
        try? FileManager.default.removeItem(at: root)
    }
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    if withUnsyncedPeer {
        model.load(trackID: track.id, deck: .b)
        await model.flushWrites()
        model.setSync(false, deck: .b)
    }
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 4800)
    if withUnsyncedPeer {
        model.pressPlay(deck: .b)
        await model.flushTransportRequests()
        try model.playback.perform(.jump, deck: .b, value: track.analysis.sampleRate * 1.1)
        await model.playback.flushSourcePreparations()
    }
    model.refreshPlayback()
    let running = try #require(model.playbackSnapshot)
    let grid = try #require(running.a.grid)
    let timing = try #require(running.a.timing)
    let aligned = try #require(
        timing.nearestPhaseAlignedFrame(
            to: track.analysis.sampleRate * 3, masterBeat: running.masterBeat,
            within: 0..<Double(track.analysis.frameCount), period: 4))
    model.toggleSync(deck: .a)
    try model.playback.perform(.jump, deck: .a, value: aligned + grid.framesPerBeat * 0.25)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let before = try #require(model.playbackSnapshot)
    #expect(!before.a.synced)
    #expect(abs(try #require(before.syncPhaseError(.a))) > 0.1)
    if withUnsyncedPeer {
        #expect(before.b.phase == .playing && !before.b.synced)
    }
    model.toggleSync(deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let restored = try #require(model.playbackSnapshot)
    #expect(restored.a.synced && !restored.syncNeedsAlignment(.a))
    #expect(restored.a.sourceFrame == before.a.sourceFrame)
    let sourceBeat = timing.beat(atFrame: before.a.sourceFrame) - Double(timing.downbeatOffset)
    #expect(abs((restored.masterBeat - sourceBeat).remainder(dividingBy: 4)) < 1e-9)
    #expect(restored.masterBeat >= before.masterBeat && restored.outputFrame == before.outputFrame)
    #expect(restored.b == before.b)
    model.toggleSync(deck: .a)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.synced == false)
    #expect(model.playbackSnapshot?.a.sourceFrame == restored.a.sourceFrame)
}

@Test(arguments: [DeckID.a, .b], [96.0, 150.0])
@MainActor func firstSyncPressWithAPlayingSyncedPeerKeepsTheSource(deck: DeckID, tempo: Double) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer {
        model.stopAudio()
        try? FileManager.default.removeItem(at: root)
    }
    let peer: DeckID = deck == .a ? .b : .a
    for id in [deck, peer] {
        model.load(trackID: track.id, deck: id)
        await model.flushWrites()
        model.setSync(false, deck: id)
        model.pressPlay(deck: id)
    }
    await model.playback.flushSourcePreparations()
    let running = try #require(model.playback.core.snapshot())
    let grid = try #require(running[deck].timing)
    let peerGrid = try #require(running[peer].timing)
    try model.playback.setMasterBPM(tempo)
    try model.playback.perform(.jump, deck: deck, value: grid.frame(atBeat: 2.375))
    try model.playback.perform(.jump, deck: peer, value: peerGrid.frame(atBeat: 3.75))
    try model.playback.setSync(true, deck: peer)
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    let before = try #require(model.playbackSnapshot)
    try #require(before[deck].phase == .playing && before[peer].phase == .playing)
    try #require(!before[deck].synced && before[peer].synced)

    model.toggleSync(deck: deck)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let enabled = try #require(model.playbackSnapshot)
    #expect(enabled[deck].synced && enabled[deck].sourceFrame == before[deck].sourceFrame)
    #expect(enabled[peer] == before[peer] && enabled.masterBeat == before.masterBeat)
    #expect(enabled.masterBPM == tempo)
    #expect(enabled.syncButtonNeedsAlignment(deck))

    model.toggleSync(deck: deck)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let aligned = try #require(model.playbackSnapshot)
    #expect(aligned[deck].synced && aligned[deck].sourceFrame != enabled[deck].sourceFrame)
    #expect(!aligned.syncButtonNeedsAlignment(deck))
}

@Test(arguments: [DeckID.a, .b], [false, true])
@MainActor func playingHotcueThenTabletSyncMatchesArchiveReport(deck: DeckID, halfSync: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true, outputRate: 44_100)
    defer {
        model.stopAudio()
        try? FileManager.default.removeItem(at: root)
    }
    let peer: DeckID = deck == .a ? .b : .a
    let timing = try await startAlignedDecks(model, track: track, deck: deck, peer: peer)

    if halfSync {
        let dropFrame = timing.frame(atBeat: 2.375)
        model.perform(.touch, deck: deck, value: dropFrame, touchRate: 0, followsPosition: true)
        await model.playback.flushSourcePreparations()
        try model.playback.dropWaveform(at: dropFrame, snap: false, deck: deck)
        await model.playback.flushSourcePreparations()
        model.refreshPlayback()
        try #require(model.controlDisplay[deck].needsAlignment)
    }

    let cueFrame = timing.frame(atBeat: 4.375)
    model.performance.cues[track.id] = [0: .init(frame: cueFrame)]
    model.pressHotcuePad(slot: 0, deck: deck)
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 1024)
    model.finishHotcuePad(slot: 0, deck: deck)
    _ = model.playback.core.renderOffline(frames: 1024)
    model.refreshPlayback()
    let released = try #require(model.playbackSnapshot)
    try #require(released[deck].synced && released[deck].sourceFrame >= cueFrame)
    try #require(released[peer].sourceFrame < cueFrame)
    #expect(model.controlDisplay[deck].needsAlignment == halfSync)
    #expect(!model.controlDisplay[peer].needsAlignment)

    model.toggleSyncFromButton(deck: deck)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let tapped = try #require(model.playbackSnapshot)
    #expect(tapped[peer].sourceFrame == released[peer].sourceFrame)
    #expect(tapped[deck].sourceFrame == released[deck].sourceFrame)
    #expect(tapped[deck].synced == halfSync)
    #expect(model.controlDisplay[deck].needsAlignment == halfSync)
}

@Test(arguments: [DeckID.a, .b], [false, true])
@MainActor func tabletSyncAfterWaveformDropKeepsTheSource(deck: DeckID, flux: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true, outputRate: 44_100)
    defer {
        model.stopAudio()
        try? FileManager.default.removeItem(at: root)
    }
    let peer: DeckID = deck == .a ? .b : .a
    let timing = try await startAlignedDecks(model, track: track, deck: deck, peer: peer)
    model.perform(.flux, deck: deck, enabled: flux)
    let dropFrame = timing.frame(atBeat: 2.375)
    for beat in [2.25, 2.375] {
        model.perform(.touch, deck: deck, value: timing.frame(atBeat: beat), touchRate: 0, followsPosition: true)
        await model.playback.flushSourcePreparations()
        model.setMixer(.low, value: 0.75, deck: peer)
        model.refreshPlayback()
        try #require(model.playback.core.snapshot()?[deck].touchActive == true)
        #expect(!model.controlDisplay[deck].needsAlignment)
        #expect(!model.controlDisplay[peer].needsAlignment)
    }
    try model.playback.dropWaveform(at: dropFrame, snap: false, deck: deck)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let released = try #require(model.playbackSnapshot)
    try #require(released[deck].phase == .playing && released[deck].synced && !released[deck].touchActive)
    #expect(released[deck].sourceFrame == dropFrame)
    #expect(model.controlDisplay[deck].needsAlignment)
    #expect(!model.controlDisplay[peer].needsAlignment)
    #expect(!released.syncNeedsAlignment(peer))

    for _ in 0..<2 {
        model.toggleSyncFromButton(deck: deck)
        await model.playback.flushSourcePreparations()
        model.refreshPlayback()
        let tapped = try #require(model.playbackSnapshot)
        #expect(tapped[deck].sourceFrame == dropFrame)
        #expect(tapped[deck].synced && model.controlDisplay[deck].needsAlignment)
        #expect(tapped[peer] == released[peer] && tapped.masterBeat == released.masterBeat)
    }

    try model.playback.perform(.jump, deck: deck, value: timing.frame(atBeat: 2.625))
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    try #require(model.controlDisplay[deck].needsAlignment)
    model.toggleSyncFromButton(deck: deck)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?[deck].synced == true)
    #expect(!model.controlDisplay[deck].needsAlignment)
}

@MainActor private func startAlignedDecks(
    _ model: ReplicaModel, track: Track, deck: DeckID, peer: DeckID
) async throws -> BeatTiming {
    for id in [deck, peer] {
        model.load(trackID: track.id, deck: id)
        await model.flushWrites()
        model.setSync(false, deck: id)
        model.pressPlay(deck: id)
    }
    await model.playback.flushSourcePreparations()
    let timing = try #require(model.playback.core.snapshot()?[deck].timing)
    let start = timing.frame(atBeat: 2)
    for id in [deck, peer] {
        try model.playback.perform(.jump, deck: id, value: start)
        try model.playback.setSync(true, deck: id)
    }
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let before = try #require(model.playbackSnapshot)
    try #require(before[deck].phase == .playing && before[peer].phase == .playing)
    try #require(model.controlDisplay[deck].synced && !model.controlDisplay[deck].needsAlignment)
    return timing
}

@Test @MainActor func developmentKeylockIsPerDeckAndSurvivesReloadWithoutChangingSync() async throws {
    let (model, root) = try await makeModel(offline: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    model.load(trackID: track.id, deck: .b)
    await model.flushWrites()
    #expect(model.playbackSnapshot?.a.keylock == true)
    #expect(model.playbackSnapshot?.b.keylock == true)
    model.toggleKeylock(deck: .a)
    #expect(model.playbackSnapshot?.a.keylock == false)
    #expect(model.playbackSnapshot?.a.synced == true)
    #expect(model.playbackSnapshot?.b.keylock == true)
    model.toggleSync(deck: .a)
    #expect(model.playbackSnapshot?.a.keylock == false)
    #expect(model.playbackSnapshot?.a.synced == false)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    #expect(model.playbackSnapshot?.a.keylock == false)
    #expect(model.playbackSnapshot?.b.keylock == true)
    #expect(model.playbackSnapshot?.a.phase == .ready)
}

@Test @MainActor func developmentStopClearsQueuedAudioEvenWhenControlRingsAreFull() async throws {
    let (model, root) = try await makeModel(offline: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    model.load(trackID: track.id, deck: .b)
    await model.flushWrites()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 24000)
    model.refreshPlayback()
    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    for _ in 0..<4 {
        for _ in 0..<127 { try? model.playback.core.setMasterBPM(129) }
        model.playback.core.processControlsWhileIdle()
    }
    var full = false
    for _ in 0..<128 {
        do { try model.playback.core.setMasterBPM(130) } catch {
            full = true
            break
        }
    }
    #expect(full)
    model.stopAudio()
    #expect(model.playbackSnapshot?.a.phase == .paused)
    #expect(model.playbackSnapshot?.b.phase == .paused)
    #expect(model.playbackSnapshot?.clockRunning == false)
    let stopped = model.playback.core.snapshot()
    let output = model.playback.core.renderOffline(frames: 256)
    #expect(output.left.allSatisfy(\.isFinite) && output.right.allSatisfy(\.isFinite))
    #expect(output.left.suffix(160).allSatisfy { $0 == 0 })
    #expect(output.right.suffix(160).allSatisfy { $0 == 0 })
    #expect(model.playback.core.snapshot()?.a.sourceFrame == stopped?.a.sourceFrame)
    #expect(model.playback.core.snapshot()?.b.sourceFrame == stopped?.b.sourceFrame)
    #expect(model.playback.core.snapshot()?.masterBeat == stopped?.masterBeat)
}

@Test @MainActor func rapidLoadsCommitOnlyTheLatestPreparedTrack() async throws {
    let (model, root) = try await makeModel(offline: true)
    defer { try? FileManager.default.removeItem(at: root) }
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    await model.importFiles([base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-b-128.wav")])
    let first = model.library.tracks[0]
    let last = model.library.tracks[1]
    model.load(trackID: first.id, deck: .a)
    model.load(trackID: last.id, deck: .a)
    await model.flushWrites()
    #expect(model.loaded[.a] == last.id)
    #expect(model.preparingPlayback.isEmpty)
    #expect(model.playbackSnapshot?.a.sourceBPM == last.bpm)
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 48000)
    model.refreshPlayback()
    #expect(abs(try #require(model.playbackSnapshot?.a.sourceFrame) - 44100) < 0.001)
    model.load(trackID: first.id, deck: .a)
    #expect(model.loaded[.a] == last.id)
    #expect(model.status == TransportError.protectedDeck.localizedDescription)
    model.stopAudio()
}

@Test @MainActor func protectedLibraryLoadKeepsTheQueuedStartUntilExplicitCancellation() async throws {
    let (model, root) = try await makeModel()
    defer {
        model.stopAudio()
        try? FileManager.default.removeItem(at: root)
    }
    let current = try #require(model.library.tracks.first)
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    await model.importFiles([base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-b-128.wav")])
    let replacement = try #require(model.library.tracks.first { $0.id != current.id })
    model.load(trackID: current.id, deck: .a)
    model.load(trackID: current.id, deck: .b)
    await model.flushWrites()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 48000)
    model.refreshPlayback()
    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    let before = try #require(model.playbackSnapshot)
    try #require(before.b.phase == .queued && before.b.targetBeat != nil)

    #expect(LoadDeckTargets().protectedLoadTarget(armedDirection: .b) { before[$0].phase } == .b)
    model.showSuggestions(fromCover: .a)
    model.loadLibraryEntry(LibraryBrowserEntry(track: replacement), deck: .b, revealImmediately: true)
    #expect(model.status == "Deck B is playing. Loading is limited to off-air decks.")
    #expect(model.loaded[.b] == current.id)
    #expect(model.playback.core.snapshot()?.b.phase == .queued)
    model.load(trackID: replacement.id, deck: .b)
    await model.flushWrites()
    #expect(model.status == TransportError.protectedDeck.localizedDescription)
    #expect(model.loaded[.b] == current.id)
    #expect(model.playbackSnapshot?.b.generation == before.b.generation)
    #expect(model.playbackSnapshot?.b.phase == .queued)
    #expect(model.playbackSnapshot?.b.sourceFrame == before.b.sourceFrame)
    #expect(model.playbackSnapshot?.b.targetBeat == before.b.targetBeat)

    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    #expect(model.playbackSnapshot?.b.phase == .paused)
    #expect(model.playbackSnapshot?.b.sourceFrame == before.b.sourceFrame)
    #expect(model.playbackSnapshot?.b.targetBeat == nil)
    model.load(trackID: replacement.id, deck: .b)
    await model.flushWrites()
    #expect(model.loaded[.b] == replacement.id)
    #expect(model.playbackSnapshot?.b.generation != before.b.generation)
    #expect(model.playbackSnapshot?.b.phase.active == false)
    #expect(model.playbackSnapshot?.a.generation == before.a.generation)
    #expect(model.playbackSnapshot?.a.phase == .playing)
}

@Test(arguments: DeckID.primary) @MainActor func coverSuggestionsUseTappedTrackAndIdleDeck(playing: DeckID) async throws {
    let idle = playing.opposite
    let (model, root) = try await makeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let first = try #require(model.library.tracks.first)
    var fixtures = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { fixtures.deleteLastPathComponent() }
    await model.importFiles([fixtures.appendingPathComponent(
        "Analysis/Traktor-DJ-1x/fixtures/clock-b-128.wav")])
    let second = try #require(model.library.tracks.first { $0.id != first.id })

    model.load(trackID: first.id, deck: playing)
    model.showSuggestions(fromCover: playing)
    #expect(model.browserVisible && model.browserPresentationExpands)
    #expect(model.suggestionDestination == idle)
    #expect(model.recommendationSeedDeck(destination: idle) == playing)
    #expect(model.loaded[idle] == nil)

    model.load(trackID: second.id, deck: idle)
    await model.flushWrites()
    model.pressPlay(deck: playing)
    _ = model.playback.core.renderOffline(frames: 512)
    #expect(model.playback.core.snapshot()?[playing].phase.active == true)

    model.showSuggestions(fromCover: idle)
    #expect(model.suggestionDestination == idle)
    #expect(model.recommendationSeedDeck(destination: idle) == idle)
    #expect(model.libraryDeckCanLoad(idle) && !model.libraryDeckCanLoad(playing))
    #expect(model.loaded[playing] == first.id && model.loaded[idle] == second.id)
    model.clearCoverSuggestionLoadScope()
    #expect(model.coverSuggestionReference == nil && model.suggestionDestination == nil)
    #expect(model.libraryDeckCanLoad(idle) && !model.libraryDeckCanLoad(playing))

    model.showSuggestions(fromCover: playing)
    #expect(model.recommendationSeedDeck(destination: idle) == playing)
    model.pressPlay(deck: idle)
    _ = model.playback.core.renderOffline(frames: 512)
    #expect(model.playback.core.snapshot()?[idle].phase.active == true)
    #expect(!model.libraryDeckCanLoad(idle))
    let entry = try #require(model.recommendationSeed(deck: playing))
    model.loadLibraryEntry(entry, deck: idle)
    #expect(model.status == "Deck \(idle.rawValue.uppercased()) is playing. Loading is limited to off-air decks.")
    #expect(model.loaded[idle] == second.id)

    model.showSuggestions(fromCover: idle)
    #expect(model.browserVisible)
    #expect(model.suggestionDestination == nil && model.coverSuggestionReference == nil)
    #expect(model.loaded[playing] == first.id && model.loaded[idle] == second.id)
    model.showLibrary()
    await model.flushWrites()
}

@Test(arguments: DeckID.primary, DeckID.primary)
@MainActor func coverRecommendationsCanLoadEitherStoppedDeck(cover: DeckID, target: DeckID) async throws {
    let (model, root) = try await makeModel()
    defer {
        model.stopAudio()
        try? FileManager.default.removeItem(at: root)
    }
    let reference = try #require(model.library.tracks.first)
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    await model.importFiles([base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-b-128.wav")])
    let replacement = try #require(model.library.tracks.first { $0.id != reference.id })
    model.load(trackID: reference.id, deck: .a)
    model.load(trackID: reference.id, deck: .b)
    await model.flushWrites()
    let peerGeneration = model.playback.core.snapshot()?[target.opposite].generation
    model.showSuggestions(fromCover: cover)
    #expect(model.suggestionDestination == cover.opposite)
    #expect(model.recommendationSeedDeck(destination: cover.opposite) == cover)
    #expect(model.libraryDeckCanLoad(.a) && model.libraryDeckCanLoad(.b))

    let entry = LibraryBrowserEntry(track: replacement)
    model.selectedTrackID = entry.id
    model.loadLibraryEntry(entry, deck: target, revealImmediately: true)
    await model.flushWrites()
    #expect(model.loaded[target] == replacement.id)
    #expect(model.loaded[target.opposite] == reference.id)
    #expect(model.playback.core.snapshot()?[target.opposite].generation == peerGeneration)
    #expect(!model.browserVisible)
}

@Test @MainActor func selectionAndArtworkUsePerformerPolicyWithoutLoading() async throws {
    let (model, root) = try await makeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first)
    model.showLibrary()
    model.selectedTrackID = track.id
    #expect(model.loaded.isEmpty)
    model.load(trackID: track.id, deck: .a)
    #expect(model.loaded[.a] == track.id)
    #expect(model.loaded[.b] == nil)
    await model.flushWrites()
    #expect(model.browserVisible == false)
    model.showSuggestions(destination: .b)
    #expect(model.suggestionDestination == .b)
    #expect(model.browserVisible)
    #expect(model.suggestions.isEmpty)
    #expect(model.suggestionMessage == nil)
    await model.flushWrites()
    let stored = try model.store.load()
    #expect(stored.events.count == 1)
    #expect(stored.events.first?.kind == .load)
    #expect(stored.adaptiveMemory.revision == 0)
}

@Test @MainActor func gridEditsPersistWithoutChangingDeckIdentityOrDetectedTempo() async throws {
    let (model, root) = try await makeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .b)
    model.correctTempo(deck: .b, factor: 0.5)
    model.selectDownbeat(deck: .b, beat: 2)
    await model.flushWrites()
    let restored = try model.store.load()
    #expect(model.loaded[.b] == track.id)
    #expect(restored.tracks[0].bpm == 60)
    #expect(model.playback.core.snapshot()?.b.sourceBPM == 60)
    #expect(restored.tracks[0].analysis.bpm == 120)
    #expect(restored.tracks[0].grid?.downbeatOffset == 2)
    #expect(restored.tracks[0].preparation.gridIsManual)
}

@Test @MainActor func loadedTrackLookupRefreshesAfterLibraryEditsAndDeckChanges() async throws {
    let (model, root) = try await makeModel(offline: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let original = try #require(model.library.tracks.first)
    model.loaded[.a] = original.id
    #expect(model.track(.a)?.artist == original.artist)
    let revision = model.library.revision
    model.library.tracks[0].artist = "Updated while loaded"
    #expect(model.library.revision == revision)
    #expect(model.track(.a)?.artist == "Updated while loaded")
    model.loaded[.a] = "missing"
    #expect(model.track(.a) == nil)
    model.loaded[.a] = original.id
    #expect(model.track(.a)?.artist == "Updated while loaded")
    model.library.tracks.removeAll()
    #expect(model.track(.a) == nil)
}

@Test @MainActor func newlyPreparedDeckCanPlayBeforeLoadHistoryFinishesSaving() async throws {
    let (model, root) = try await makeModel(offline: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first)
    let blocked = AsyncStream<Void>.makeStream()
    model.historyWrites = Task { for await _ in blocked.stream {} }
    model.load(trackID: track.id, deck: .a)
    for _ in 0..<2000 {
        if !model.preparingPlayback.contains(.a) { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    let ready = !model.preparingPlayback.contains(.a)
    if ready {
        model.pressPlay(deck: .a)
        await model.flushTransportRequests()
    }
    let playing = model.playbackSnapshot?.a.phase == .playing
    blocked.continuation.finish()
    await model.flushWrites()
    #expect(ready)
    #expect(playing)
    #expect(model.library.events.contains { $0.kind == .load && $0.toTrackID == track.id })
    await model.finishForShutdown()
}

@Test @MainActor func olderLibraryCompletionsCannotReplaceNewerState() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    var newer = LibrarySnapshot()
    newer.revision = 2
    var older = LibrarySnapshot()
    older.revision = 1
    model.adoptLibrary(newer)
    model.adoptLibrary(older)
    #expect(model.library.revision == 2)
}

@Test @MainActor func snapshotWaveformsHydrateWithoutStartingAudio() async throws {
    let (model, root) = try await makeModel(offline: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let id = try #require(model.library.tracks.first?.id)
    #expect(model.library.tracks[0].analysis.waveform.isEmpty)
    model.loaded[.a] = id
    try await model.prepareLoadedWaveforms()
    #expect(model.track(.a)?.analysis.waveform.isEmpty == false)
    #expect(model.library.tracks[0].analysis.waveform.isEmpty)
    #expect(model.playback.core.snapshot()?.a.phase == .empty)
    #expect(!model.playback.outputActive)
}

@Test @MainActor func missingWaveformRecoveryCannotHoldIncomingAudioBehindAnalysis() async throws {
    let (model, root) = try await makeModel(offline: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first)
    let store = try WorkspaceStore(root: root)
    let filename = try #require(track.analysis.waveformReference)
    try FileManager.default.removeItem(at: store.waveformDirectory.appendingPathComponent(filename))
    let entered = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    let blocker = Task {
        try await AnalysisWorker.shared.run { _ in
            entered.continuation.yield(())
            release.wait()
        }
    }
    defer {
        release.signal()
        blocker.cancel()
        entered.continuation.finish()
    }
    var start = entered.stream.makeAsyncIterator()
    _ = await start.next()
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    #expect(!model.preparingPlayback.contains(.a))
    #expect(model.preparingWaveforms.contains(track.id))
    #expect(model.waveformPreparation[.a] == .waveform)
    #expect(model.waveformPreparation[.b] == nil)
    #expect(model.track(.a)?.analysis.waveform.isEmpty == true)
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    release.signal()
    try await blocker.value
    await model.flushWaveforms()
    #expect(model.waveformPreparation[.a] == nil)
    #expect(model.track(.a)?.analysis.waveform.isEmpty == false)
    model.stopAudio()
}

@Test @MainActor func recordingTracklistIncludesPlayingTrackOnce() async throws {
    let (model, root) = try await makeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 512)
    await model.toggleRecording()
    _ = model.playback.core.renderOffline(frames: 1024)
    model.refreshPlayback()
    model.refreshPlayback()
    await model.toggleRecording()
    let recording = try #require(model.recordings.first)
    let contents = try String(
        contentsOf: recording.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
    let artist = track.artist.isEmpty ? "Unknown Artist" : track.artist
    #expect(contents == "00:00:00 - \(artist) - \(track.title)\n")
}

@Test @MainActor func recordingTracklistRetainsTrackHeardBetweenSnapshots() async throws {
    let (model, root) = try await makeModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    model.setMixer(.volume, value: 0, deck: .a)
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 512)
    await model.toggleRecording()
    try model.playback.core.setMixer(.volume, value: 1, deck: .a)
    _ = model.playback.core.renderOffline(frames: 48000)
    try model.playback.core.setMixer(.volume, value: 0, deck: .a)
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    await model.toggleRecording()
    let recording = try #require(model.recordings.first)
    let contents = try String(
        contentsOf: recording.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
    #expect(contents.contains(track.title))
}
