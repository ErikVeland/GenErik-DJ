import Foundation
import Observation
import Testing

@testable import TDJCore
@testable import TDJInterface

private final class DisplayChangeCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func changed() {
        lock.lock()
        count += 1
        lock.unlock()
    }
    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

@Test @MainActor func trackHeadphoneBadgesObserveOnlyTheirAssignedDecks() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), automaticTraktorSources: [])
    let peer = TrackHeadphoneIndicator(model: model, trackID: "peer")
    let incoming = TrackHeadphoneIndicator(model: model, trackID: "incoming")
    let cueA: UInt32 = 1 << DeckID.a.transportIndex
    let cueB: UInt32 = 1 << DeckID.b.transportIndex
    model.loaded[.b] = "peer"
    model.controlDisplay.updateHeadphoneCues(cueB)
    #expect(peer.active && !incoming.active)

    let unrelated = DisplayChangeCounter()
    let oldLookup = DisplayChangeCounter()
    for index in 0..<256 {
        let id = "other-\(index)"
        let badge = TrackHeadphoneIndicator(model: model, trackID: id)
        withObservationTracking { _ = badge.active } onChange: { unrelated.changed() }
        withObservationTracking {
            _ = DeckID.allCases.contains { model.loaded[$0] == id && model.controlDisplay[$0].mixer.cue }
        } onChange: { oldLookup.changed() }
    }
    let outgoingChanges = DisplayChangeCounter()
    let incomingChanges = DisplayChangeCounter()
    withObservationTracking { _ = peer.active } onChange: { outgoingChanges.changed() }
    withObservationTracking { _ = incoming.active } onChange: { incomingChanges.changed() }
    model.loaded[.b] = "incoming"
    #expect(!peer.active && incoming.active)
    #expect(outgoingChanges.value == 1 && incomingChanges.value == 1)
    #expect(oldLookup.value == 256 && unrelated.value == 0)

    model.loaded[.a] = "incoming"
    model.controlDisplay.updateHeadphoneCues(cueA | cueB)
    let sharedChanges = DisplayChangeCounter()
    withObservationTracking { _ = incoming.active } onChange: { sharedChanges.changed() }
    model.controlDisplay.updateHeadphoneCues(cueA)
    #expect(incoming.active && sharedChanges.value == 0)
    model.loaded[.a] = nil
    #expect(!incoming.active && sharedChanges.value == 1)
    model.controlDisplay.updateHeadphoneCues(cueB)
    #expect(incoming.active)
    model.loaded[.b] = nil
    #expect(!incoming.active && unrelated.value == 0)
    await model.finishForShutdown()
}

@Test @MainActor func hotcueDisplayObservesItsRecordingAcrossDeckChanges() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let incoming = "incoming"
    let peer = "peer"
    let manualCue = PerformanceCue(frame: 10)
    model.performance.cues[peer] = [3: manualCue]
    model.loaded = [.a: incoming, .b: peer]
    model.hotcuePadsVisible = [.a, .b]

    func cues(_ deck: DeckID, _ id: String) -> [Int: PerformanceCue] {
        ScrollingOverlayState(model: model, deck: deck, trackID: id, mixingHints: false).cues
    }
    let incomingChanges = DisplayChangeCounter()
    let peerChanges = DisplayChangeCounter()
    withObservationTracking { _ = cues(.a, incoming) } onChange: { incomingChanges.changed() }
    withObservationTracking { _ = cues(.b, peer) } onChange: { peerChanges.changed() }

    let sectionCue = PerformanceCue(frame: 20, sectionName: "Break")
    model.performance.cues[incoming] = [0: sectionCue]
    #expect(incomingChanges.value == 1 && peerChanges.value == 0)
    #expect(cues(.a, incoming) == [0: sectionCue] && cues(.b, peer) == [3: manualCue])

    model.loaded[.b] = incoming
    #expect(cues(.b, peer).isEmpty && cues(.b, incoming) == [0: sectionCue])
    let sharedA = DisplayChangeCounter()
    let sharedB = DisplayChangeCounter()
    withObservationTracking { _ = cues(.a, incoming) } onChange: { sharedA.changed() }
    withObservationTracking { _ = cues(.b, incoming) } onChange: { sharedB.changed() }
    var replacement = model.performance
    replacement.quantize = 4
    model.performance = replacement
    #expect(sharedA.value == 0 && sharedB.value == 0)
    replacement.cues[incoming] = nil
    model.performance = replacement
    #expect(sharedA.value == 1 && sharedB.value == 1)
    #expect(cues(.a, incoming).isEmpty && cues(.b, incoming).isEmpty)

    model.loaded[.b] = peer
    #expect(cues(.b, peer) == [3: manualCue])
    model.loaded[.b] = nil
    #expect(cues(.b, peer).isEmpty)
}

@Test @MainActor func controlDisplayDoesNotPublishAdvancingClockOrMeterPeaks() throws {
    let core = try SampleTransport()
    let asset = try PCMAsset(
        interleavedStereo: (0..<96000).map { Float(($0 / 2 / 128) % 8 + 1) * 0.05 }, sampleRate: 48000)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    let peer = try core.load(asset, deck: .b, grid: nil, synced: false)
    #expect(core.processControlsWhileIdle())
    try core.play(deck: .a, generation: generation)
    try core.play(deck: .b, generation: peer)
    _ = core.renderOffline(frames: 128)
    let initial = try #require(core.snapshot())
    let display = PlaybackControlDisplay()
    display.update(initial)
    let identity = display[.a]
    let controlChanges = DisplayChangeCounter()
    withObservationTracking {
        _ = display.masterBPM
        _ = display.crossfader
        _ = display[.a].phase
        _ = display[.a].keylock
        _ = display[.a].loopEnabled
        _ = display[.a].waveformTransport
        _ = display[.b].waveformTransport
        _ = display[.a].fluxEnabled
        _ = display[.a].mixer.cue
        _ = display[.a].mixer.volume
        _ = display[.a].mixer.low
    } onChange: {
        controlChanges.changed()
    }
    for _ in 0..<119 {
        _ = core.renderOffline(frames: 128)
        display.update(try #require(core.snapshot()))
    }
    let advanced = try #require(core.snapshot())
    #expect(advanced.a.sourceFrame > initial.a.sourceFrame && advanced.b.sourceFrame > initial.b.sourceFrame)
    #expect(advanced.a.mixer.peak != initial.a.mixer.peak)
    #expect(controlChanges.value == 0)
    #expect(display[.a] === identity)
    try core.setMixer(.low, value: 0.8, deck: .a)
    #expect(core.processControlsWhileIdle())
    display.update(try #require(core.snapshot()))
    #expect(display[.a].mixer.low == 0.8)
    #expect(controlChanges.value == 1)
    let waveformChanges = DisplayChangeCounter()
    withObservationTracking {
        _ = display[.a].waveformTransport
    } onChange: {
        waveformChanges.changed()
    }
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 128)
    display.update(try #require(core.snapshot()))
    #expect(display[.a].waveformTransport?.phase == .paused)
    #expect(display[.b].waveformTransport?.followsPlayback == true)
    #expect(waveformChanges.value == 1)
    display.update(nil)
    #expect(display[.a] === identity)
    #expect(display[.a].phase == .empty && display[.a].mixer.low == 1)
}

@Test @MainActor func filterDisplayChangesDoNotInvalidateUnchangedTransportControls() throws {
    let core = try SampleTransport()
    let display = PlaybackControlDisplay()
    display.update(try #require(core.snapshot()))
    let controls = DisplayChangeCounter()
    let filter = DisplayChangeCounter()
    withObservationTracking {
        _ = display[.a].phase
        _ = display[.a].mixer.cue
        _ = display[.a].loopEnabled
    } onChange: {
        controls.changed()
    }
    withObservationTracking {
        _ = display[.a].mixer.filterY
    } onChange: {
        filter.changed()
    }
    try core.setMixer(.filterY, value: 0.37, deck: .a)
    #expect(core.processControlsWhileIdle())
    let snapshot = try #require(core.snapshot())
    display.update(snapshot)
    #expect(display[.a].mixer.filterY == snapshot.a.mixer.filterY)
    #expect(filter.value == 1 && controls.value == 0)
}

@Test @MainActor func tabletLayoutPolicyChangesOnlyWhenTheFirstDeckStartsOrLastDeckStops() throws {
    let core = try SampleTransport(sampleRate: 48000)
    let display = PlaybackControlDisplay()
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.1, count: 96000), sampleRate: 48000)
    let peer = try core.load(asset, deck: .b, grid: nil, synced: false)
    try #require(core.processControlsWhileIdle())
    display.update(try #require(core.snapshot()))
    #expect(!display.hasActiveDeck)

    let starts = DisplayChangeCounter()
    withObservationTracking { _ = display.hasActiveDeck } onChange: { starts.changed() }
    try core.play(deck: .b, generation: peer)
    _ = core.renderOffline(frames: 128)
    display.update(try #require(core.snapshot()))
    try #require(display.hasActiveDeck && starts.value == 1)

    let layoutChanges = DisplayChangeCounter()
    let incomingChanges = DisplayChangeCounter()
    withObservationTracking { _ = display.hasActiveDeck } onChange: { layoutChanges.changed() }
    withObservationTracking { _ = display[.a].phase } onChange: { incomingChanges.changed() }
    let incoming = try core.load(asset, deck: .a, grid: nil, synced: false)
    _ = core.renderOffline(frames: 128)
    display.update(try #require(core.snapshot()))
    #expect(display[.a].phase == .ready && incomingChanges.value == 1)
    #expect(display.hasActiveDeck && layoutChanges.value == 0)

    try core.play(deck: .a, generation: incoming)
    _ = core.renderOffline(frames: 128)
    display.update(try #require(core.snapshot()))
    try core.play(deck: .b, generation: peer)
    _ = core.renderOffline(frames: 128)
    display.update(try #require(core.snapshot()))
    #expect(display[.a].phase == .playing && display[.b].phase == .paused)
    #expect(display.hasActiveDeck && layoutChanges.value == 0)

    try core.play(deck: .a, generation: incoming)
    _ = core.renderOffline(frames: 128)
    display.update(try #require(core.snapshot()))
    #expect(!display.hasActiveDeck && layoutChanges.value == 1)

    let auxiliary = try core.load(asset, deck: .d, grid: nil, synced: false)
    try #require(core.processControlsWhileIdle())
    try core.play(deck: .d, generation: auxiliary)
    _ = core.renderOffline(frames: 128)
    display.update(try #require(core.snapshot()))
    #expect(display[.d].phase == .playing && display.hasActiveDeck)
    display.update(nil)
    #expect(!display.hasActiveDeck)
}

@Test(arguments: DeckID.allCases, [false, true]) @MainActor
func deckLayoutDoesNotSubscribeToThePlaybackClock(deck: DeckID, editing: Bool) throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = try PlaybackController(offline: true)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.1, count: 288000), sampleRate: 48000)
    let generation = try playback.core.load(asset, deck: deck, grid: nil, synced: false)
    #expect(playback.core.processControlsWhileIdle())
    try playback.core.play(deck: deck, generation: generation)
    _ = playback.core.renderOffline(frames: 128)
    let initial = try #require(playback.core.snapshot())
    let model = try ReplicaModel(root: root, playback: playback)
    let analysis = AudioAnalysis(
        implementation: "test", configurationID: "readout", contentSHA256: "readout", sampleRate: 48000,
        frameCount: 144000, channelCount: 2, waveformFramesPerBin: 480, waveform: [], bpm: nil,
        beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Readout fixture", artist: "Fixture", mediaFilename: "readout.wav", analysis: analysis)
    var library = LibrarySnapshot()
    library.tracks = [track]
    model.adoptLibrary(library)
    model.loaded[deck] = track.id
    model.playbackSnapshot = initial
    if editing { model.editing.insert(deck) }
    let view = DeckView(model: model, deck: deck, panels: DeckPanelPresentation())
    let layoutChanges = DisplayChangeCounter()
    let timeChanges = DisplayChangeCounter()
    let playButtonChanges = DisplayChangeCounter()
    let button = DeckPlaybackButton(model: model, deck: deck)
    withObservationTracking {
        _ = view.content(size: CGSize(width: 1004, height: 360))
    } onChange: {
        layoutChanges.changed()
    }
    withObservationTracking {
        _ = DeckTimeReadout(model: model, deck: deck, editing: editing).body
    } onChange: {
        timeChanges.changed()
    }
    withObservationTracking {
        _ = button.presentation
    } onChange: {
        playButtonChanges.changed()
    }
    _ = playback.core.renderOffline(frames: 128)
    let advanced = try #require(playback.core.snapshot())
    #expect(advanced[deck].sourceFrame > initial[deck].sourceFrame)
    model.playbackSnapshot = advanced
    #expect(layoutChanges.value == 0 && timeChanges.value == 0)
    #expect(playButtonChanges.value == 0)

    for _ in 0..<96 { _ = playback.core.renderOffline(frames: 512) }
    model.playbackSnapshot = try #require(playback.core.snapshot())
    #expect(model.deckTimeValues(deck) == .init(elapsed: 1, remaining: 2))
    #expect(timeChanges.value == 1 && playButtonChanges.value == 0)
}

@Test @MainActor func deckReadoutPublishesOnlyNewTimeAndTempoText() {
    let display = DeckControlDisplay()
    var scale = DeckTimeScale()
    scale.sampleRate = 100
    scale.duration = 2.25
    display.updateTime(frame: 0, scale: scale)
    display.updateTempo(120.01)
    let timeChanges = DisplayChangeCounter()
    let tempoChanges = DisplayChangeCounter()
    withObservationTracking { _ = display.time(in: scale) } onChange: { timeChanges.changed() }
    withObservationTracking { _ = display.tempoText } onChange: { tempoChanges.changed() }

    display.updateTime(frame: 24, scale: scale)
    display.updateTempo(120.04)
    #expect(timeChanges.value == 0 && tempoChanges.value == 0)
    var changedScale = scale
    changedScale.duration = 3.25
    #expect(display.time(in: changedScale) == .init(elapsed: 0, remaining: 4))

    display.updateTime(frame: 25, scale: scale)
    display.updateTempo(120.06)
    #expect(display.time(in: scale) == .init(elapsed: 0, remaining: 2))
    #expect(display.tempoText == "120.1")
    #expect(timeChanges.value == 1 && tempoChanges.value == 1)

    display.updateTime(frame: 175, scale: scale)
    #expect(display.time(in: scale) == .init(elapsed: 1, remaining: 1))
}

@Test @MainActor func deckClockUsesTheRequestedPositionDuringANonzeroLoad() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let deck = DeckID.a
    let rate = track.analysis.sampleRate
    model.load(trackID: track.id, deck: deck)
    await model.playbackLoads?.value
    let generation = try #require(model.playback.generations[deck])
    try model.playback.core.seek(frame: 8 * rate, deck: deck, generation: generation)
    try #require(model.playback.core.processControlsWhileIdle())
    model.refreshPlayback()
    try #require(model.deckTimeValues(deck).elapsed == 8)
    let gate = AsyncStream<Void>.makeStream()
    defer { gate.continuation.finish() }
    model.playbackLoads = Task { for await _ in gate.stream {} }

    let start = 3.25 * rate
    let task = try #require(model.loadPreparedTrack(
        trackID: track.id, deck: deck, sourceURL: nil, nativeMetadata: nil, nativeLoadOwner: nil, sourceFrame: start))
    let expected = DeckTimeScale(analysis: track.analysis).readout(frame: start)
    #expect(model.deckTimeValues(deck) == expected)
    #expect(model.deckTimeValues(deck, usesStripe: false) == expected)
    let changes = DisplayChangeCounter()
    withObservationTracking { _ = model.deckTimeValues(deck) } onChange: { changes.changed() }
    model.controlDisplay[deck].updateTime(frame: 9 * rate, scale: DeckTimeScale(analysis: track.analysis))
    #expect(changes.value == 0)
    gate.continuation.finish()
    await task.value
    #expect(changes.value == 1)
    #expect(model.deckTimeValues(deck) == expected)
    await model.finishForShutdown()
}

@Test(arguments: DeckID.allCases) @MainActor
func sectionHeaderFollowsOnlyItsOwnPlayheadAndViewport(deck: DeckID) async throws {
    let (model, root, _) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 96000), sampleRate: 48000)
    let generation = try core.load(asset, deck: deck, grid: nil, synced: false)
    try #require(core.processControlsWhileIdle())
    try core.play(deck: deck, generation: generation)
    _ = core.renderOffline(frames: 128)
    let initial = try #require(core.snapshot())
    model.playbackSnapshot = initial

    func observe(_ id: DeckID) -> DisplayChangeCounter {
        let changes = DisplayChangeCounter()
        withObservationTracking { _ = model.sectionHeaderPosition(id) } onChange: { changes.changed() }
        return changes
    }
    let other = observe(deck.opposite)
    let preview = observe(deck)
    model.viewport[deck] = 4210.5
    #expect(preview.value == 1)
    let position = model.sectionHeaderPosition(deck)
    #expect(position.viewport == 4210.5 && position.playhead == initial[deck].sourceFrame)

    let clock = observe(deck)
    model.playbackSnapshot = initial
    model.viewport[deck] = 4210.5
    #expect(clock.value == 0)
    _ = core.renderOffline(frames: 128)
    let advanced = try #require(core.snapshot())
    try #require(advanced[deck].sourceFrame > initial[deck].sourceFrame)
    model.playbackSnapshot = advanced
    #expect(clock.value == 1 && other.value == 0)
    let playing = model.sectionHeaderPosition(deck)
    #expect(playing.playhead == advanced[deck].sourceFrame && playing.viewport == 4210.5)

    model.viewport = [:]
    #expect(model.sectionHeaderPosition(deck).viewport == 0)
    #expect(model.sectionHeaderPosition(deck).playhead == advanced[deck].sourceFrame)
    model.playbackSnapshot = nil
    #expect(model.sectionHeaderPosition(deck).playhead == 0)
    await model.finishForShutdown()
}

@Test @MainActor func overviewStripeObservesOnlyItsOwnViewportAndPlayback() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    for deck in DeckID.primary {
        model.load(trackID: track.id, deck: deck)
        await model.playbackLoads?.value
    }
    try model.playback.play(.b)
    _ = model.playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    let parked = model.stripeMarkerFrames(.a)
    let playing = model.stripeMarkerFrames(.b)
    try #require(parked.playhead != nil && playing.playhead != nil)

    func observe(_ deck: DeckID) -> DisplayChangeCounter {
        let changes = DisplayChangeCounter()
        withObservationTracking { _ = model.stripeMarkerFrames(deck) } onChange: { changes.changed() }
        return changes
    }
    let parkedViewportChanges = observe(.a)
    let playingViewportChanges = observe(.b)
    model.viewport[.b] = 4210.5
    #expect(model.stripeMarkerFrames(.b).viewport == 4210.5)
    #expect(playingViewportChanges.value == 1 && parkedViewportChanges.value == 0)

    let parkedClockChanges = observe(.a)
    let playingClockChanges = observe(.b)
    _ = model.playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    #expect(model.stripeMarkerFrames(.b).playhead != playing.playhead)
    #expect(playingClockChanges.value == 1 && parkedClockChanges.value == 0)
    #expect(model.stripeMarkerFrames(.a) == parked)

    let parkedChanges = observe(.a)
    model.viewport[.a] = 123.5
    #expect(parkedChanges.value == 1 && model.stripeMarkerFrames(.a).viewport == 123.5)
    model.playbackSnapshot = nil
    #expect(model.stripeMarkerFrames(.a).playhead == nil && model.stripeMarkerFrames(.b).playhead == nil)
    await model.finishForShutdown()
}

@Test @MainActor func arrangementReadoutsIgnoreUnchangedCountdownAndMarkerGeometry() {
    let display = DeckControlDisplay()
    let arrangement = TrackArrangement(sections: [], landmarks: [], musicalEnd: 192_000, rhythmicEnd: nil)
    var timeline = arrangement.cueTimeline(
        frame: 0, fileEnd: 192_000, sampleRate: 48_000, timing: nil, reliableGrid: false, rate: 1)
    timeline.next?.beatsAway = 7.9
    timeline.next?.beatAligned = true
    timeline.next?.secondsAway = 3.95

    func update() {
        display.updateArrangementHeader(.init(timeline: timeline, colour: nil), markers: .init(timeline))
    }
    update()
    let headerChanges = DisplayChangeCounter()
    let markerChanges = DisplayChangeCounter()
    withObservationTracking { _ = display.arrangementHeader } onChange: { headerChanges.changed() }
    withObservationTracking { _ = display.waveformHints } onChange: { markerChanges.changed() }

    timeline.next?.beatsAway = 7.5
    timeline.next?.secondsAway = 3.75
    update()
    #expect(headerChanges.value == 0 && markerChanges.value == 0)

    timeline.next?.beatsAway = 3
    update()
    #expect(headerChanges.value == 1 && markerChanges.value == 0)

    timeline.next?.frame = 92_000
    update()
    #expect(markerChanges.value == 1)
}

@Test @MainActor func iPadQueuedPlayFeedbackFollowsTheAudioClock() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = try PlaybackController(offline: true, sampleRate: 8000)
    let model = try ReplicaModel(root: root, playback: playback)
    let core = playback.core
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.1, count: 256000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let a = try core.load(asset, deck: .a, grid: grid)
    let b = try core.load(asset, deck: .b, grid: grid, sourceFrame: 5000)
    let button = DeckPlaybackButton(model: model, deck: .b)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 2000)

    try core.play(deck: .b, generation: b)
    model.refreshPlayback()
    let queued = try #require(model.playbackSnapshot?.b)
    #expect(queued.phase == .queued && queued.sourceFrame == 4000)
    #expect(button.presentation.action == .cancelQueuedPlay && button.presentation.highlighted)
    #expect(button.presentation.symbol(usesIPadPlayIndicator: true) == "play.fill")

    try core.play(deck: .b, generation: b)
    model.refreshPlayback()
    let cancelled = try #require(model.playbackSnapshot?.b)
    #expect(cancelled.phase == .paused && cancelled.sourceFrame == 5000)
    #expect(cancelled.leadInSourceFrame == nil)
    #expect(button.presentation.action == .play && !button.presentation.highlighted)

    try core.play(deck: .b, generation: b)
    _ = core.renderOffline(frames: 256)
    model.refreshPlayback()
    let leadingIn = try #require(model.playbackSnapshot?.b)
    #expect(leadingIn.phase == .queued && leadingIn.sourceFrame == queued.sourceFrame)
    let originalMarker = try #require(queued.leadInSourceFrame)
    let advancedMarker = try #require(leadingIn.leadInSourceFrame)
    #expect(advancedMarker > originalMarker)
    _ = core.renderOffline(frames: 1744)
    model.refreshPlayback()
    #expect(button.presentation.action == .cancelQueuedPlay)
    _ = core.renderOffline(frames: 1)
    model.refreshPlayback()
    let started = try #require(model.playbackSnapshot?.b)
    #expect(started.phase == .playing && started.lastStartOutputFrame == 4000)
    #expect(started.leadInSourceFrame == nil)
    #expect(button.presentation.action == .stop && button.presentation.highlighted)
    #expect(button.presentation.symbol(usesIPadPlayIndicator: true) == "play.fill")
    #expect(button.presentation.symbol(usesIPadPlayIndicator: false) == "stop.fill")
}
