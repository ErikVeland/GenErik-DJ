import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

@MainActor func loadPlayheadFixture(
    streaming: Bool = false, prepared: Bool = false, outputRate: Double = 48000
) async throws -> (ReplicaModel, URL, Track) {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let temporaryDirectory = ProcessInfo.processInfo.environment["GENERIK_TEST_FIXTURE_DIRECTORY"]
        .map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileManager.default.temporaryDirectory
    let root = temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = try WorkspaceStore(root: root)
    var analysis: AudioAnalysis
    if prepared {
        analysis = AudioAnalysis(
            implementation: "Prepared clock fixture", configurationID: "grid-contact-fixture",
            contentSHA256: try AudioAnalyzer.sha256(url: source), sampleRate: 44100, frameCount: 705_600,
            channelCount: 2, waveformFramesPerBin: 441, waveform: [],
            bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    } else {
        analysis = try await AnalysisWorker.shared.waveformOnly(url: source)
    }
    analysis.musicalAnalysisDeferred = false
    var track = try Track(title: "Offset grid", mediaFilename: "clock.wav", analysis: analysis)
    track.preparation.grid = try BeatGrid(
        bpm: 120, anchorFrame: 8 * analysis.sampleRate, sampleRate: analysis.sampleRate)
    track.preparation.gridIsManual = true
    track.preparation.correctedKey = MusicalKey(tonic: 0, mode: .major)
    try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent(track.mediaFilename))
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let playback = try PlaybackController(offline: true, sampleRate: outputRate, streamingPlayback: streaming)
    return (try ReplicaModel(root: root, playback: playback), root, track)
}

@Test(arguments: DeckID.allCases) @MainActor
func trackLoadCentresFirstBarButAudioStaysAtFileStart(deck: DeckID) async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: deck)
    #expect(model.viewport[deck] == 0)
    await model.playbackLoads?.value
    #expect(model.playbackSnapshot?[deck].phase == .ready)
    let firstBar = 8 * track.analysis.sampleRate
    #expect(model.playbackSnapshot?[deck].sourceFrame == 0)
    #expect(model.viewport[deck] == firstBar)
    #expect(model.grid(deck)?.anchorFrame == firstBar)
    model.refreshPlayback()
    #expect(model.viewport[deck] == firstBar)
    model.pressPlay(deck: deck, vinylStop: false)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(model.viewport[deck] == model.playbackSnapshot?[deck].sourceFrame)
    await model.finishForShutdown()
}

@Test @MainActor func readyDeckWaveformFollowsAudioSeeksWithoutPressingPlay() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.jump(track.analysis.sampleRate * 3, deck: .a, quantized: false)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.phase == .ready)
    #expect(model.playbackSnapshot?.a.sourceFrame == track.analysis.sampleRate * 3)
    #expect(model.viewport[.a] == track.analysis.sampleRate * 3)
    await model.finishForShutdown()
}

@Test @MainActor func replacingPausedTrackIgnoresItsOldPlayheadWhileLoading() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 96000)
    model.pressPlay(deck: .a, vinylStop: false)
    #expect(model.playbackSnapshot?.a.phase == .paused)
    #expect(try #require(model.playbackSnapshot?.a.sourceFrame) > 0)
    let barrier = AsyncStream<Void>.makeStream()
    model.playbackLoads = Task { for await _ in barrier.stream {} }
    model.load(trackID: track.id, deck: .a)
    model.refreshPlayback()
    #expect(model.preparingPlayback.contains(.a))
    #expect(model.viewport[.a] == 0)
    barrier.continuation.finish()
    await model.playbackLoads?.value
    #expect(model.playbackSnapshot?.a.phase == .ready)
    #expect(model.playbackSnapshot?.a.sourceFrame == 0)
    #expect(model.viewport[.a] == 8 * track.analysis.sampleRate)
    await model.finishForShutdown()
}

@Test(arguments: ["preview", "freeze", "grid"]) @MainActor
func readyDeckRetainsDeliberateWaveformView(mode: String) async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    switch mode {
    case "preview": model.previewing.insert(.a)
    case "freeze": model.frozen.insert(.a)
    default: model.editing.insert(.a)
    }
    model.viewport[.a] = track.analysis.sampleRate * 5
    model.refreshPlayback()
    #expect(model.viewport[.a] == track.analysis.sampleRate * 5)
    #expect(model.playbackSnapshot?.a.sourceFrame == 0)
    await model.finishForShutdown()
}

@Test @MainActor func clonedTrackRetainsItsDeliberateCursor() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let cursor = 3 * track.analysis.sampleRate
    model.jump(cursor, deck: .a, quantized: false)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    model.cloneTrackDeck(from: .a, to: .b)
    await model.playbackLoads?.value
    #expect(model.playbackSnapshot?.b.sourceFrame == cursor)
    #expect(model.viewport[.b] == cursor)
    #expect(model.loadedWaveformPresentations[.b] == nil)
    await model.finishForShutdown()
}

@Test func firstBarLoadPresentationUsesRealGridAndExpiresOnTransportChange() throws {
    let grid = try BeatGrid(bpm: 120, anchorFrame: 48_000, sampleRate: 48_000, downbeatOffset: 1)
    let timing = BeatTiming(fixed: grid)
    let pin = try #require(LoadedWaveformPresentation(
        generation: 8, phase: .ready, sourceFrame: 0, timing: timing, frameCount: 160_000))
    #expect(pin.center == 72_000)
    #expect(pin.holds(generation: 8, phase: .ready, sourceFrame: 0))
    #expect(!pin.holds(generation: 8, phase: .playing, sourceFrame: 0))
    #expect(!pin.holds(generation: 9, phase: .ready, sourceFrame: 0))
    #expect(!pin.holds(generation: 8, phase: .paused, sourceFrame: 100))
    #expect(LoadedWaveformPresentation(
        generation: 8, phase: .ready, sourceFrame: 0, timing: nil, frameCount: 160_000) == nil)
    let map = BeatGridMap(
        anchors: [.init(beat: 0, frame: 1_500), .init(beat: 4, frame: 111_000)], sampleRate: 48_000,
        downbeatOffset: 2)
    let flex = try #require(LoadedWaveformPresentation(
        generation: 9, phase: .paused, sourceFrame: 0,
        timing: BeatTiming(fixed: grid, adaptive: map), frameCount: 150_000))
    #expect(flex.center == 56_250)
}

@Test(arguments: [DeckID.a, .b], [false, true]) @MainActor
func automaticFreezeLoadStartsInOrdinaryFreeze(deck: DeckID, streaming: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.superSlicerFamilies[deck] = .loopStutter
    model.performance.freezeOnLoad = true
    model.performance.slicerQuantize = false
    var frozenAtAcceptance = false
    model.playback.loadCheckpoint = { checkpoint in
        if case .accepted = checkpoint {
            frozenAtAcceptance = model.frozen.contains(deck)
        }
    }
    model.load(trackID: track.id, deck: deck)
    await model.playbackLoads?.value
    model.playback.loadCheckpoint = nil
    #expect(frozenAtAcceptance)
    #expect(model.frozen == [deck])
    #expect(model.previewing.contains(deck))
    #expect(model.viewport[deck] == 1.125 * track.analysis.sampleRate)
    #expect(model.playbackSnapshot?[deck].sourceFrame == 0)
    #expect(model.playbackSnapshot?[deck].phase == .ready)

    let span = track.analysis.sampleRate * model.waveformZoomSeconds(deck: deck)
    let first = SurfacePoint(id: 1, x: 0.02, y: 0.5)
    let point = SurfacePoint(id: 2, x: 0.76, y: 0.5)
    let session = WaveformGestureSession()
    session.handle(.init(phase: .began, points: [first], ending: []), model: model, deck: deck, span: span)
    await model.playback.flushSourcePreparations()
    let edge = try #require(model.playback.core.snapshot()?[deck])
    #expect(edge.touchActive && edge.sourceFrame == 0)
    session.handle(.init(phase: .ended, points: [first], ending: [first.id]), model: model, deck: deck, span: span)
    session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: deck, span: span)
    await model.playback.flushSourcePreparations()
    let pressed = try #require(model.playback.core.snapshot()?[deck])
    #expect(pressed.touchActive && pressed.touchEnd == 0 && !pressed.loopEnabled)
    let entry = 1.75 * track.analysis.sampleRate
    #expect(abs(pressed.sourceFrame - entry) < 0.001)
    _ = model.playback.core.renderOffline(frames: 512)
    session.handle(.init(phase: .ended, points: [point], ending: [point.id]), model: model, deck: deck, span: span)
    #expect(model.playback.core.snapshot()?[deck].phase == .paused)
    let resumedFrame = try #require(model.playback.core.snapshot()?[deck].sourceFrame)
    let sourceProgress = 512 * track.analysis.sampleRate / model.playback.core.sampleRate
    #expect(abs(resumedFrame - entry - sourceProgress) < 0.001)

    model.selectSuperSlicerFamily(.loopStutter, deck: deck)
    session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: deck, span: span)
    await model.playback.flushSourcePreparations()
    let affected = try #require(model.playback.core.snapshot()?[deck])
    #expect(affected.touchActive && affected.touchEnd > affected.touchStart)
    session.handle(.init(phase: .ended, points: [point], ending: [point.id]), model: model, deck: deck, span: span)
    await model.finishForShutdown()
}

@Test @MainActor func replacementAppliesFreezePreferenceAtCommit() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.performance.freezeOnLoad = true
    model.load(trackID: track.id, deck: .a)
    model.load(trackID: track.id, deck: .b)
    await model.playbackLoads?.value
    #expect(model.frozen == [.a, .b])

    model.playback.loadCheckpoint = { checkpoint in
        if case .decoded = checkpoint { model.performance.freezeOnLoad = false }
    }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.playback.loadCheckpoint = nil
    #expect(model.frozen == [.b])
    #expect(model.previewing == [.b])
    #expect(model.usesSuperSlicer(deck: .a, enabled: true))
    #expect(!model.usesSuperSlicer(deck: .b, enabled: true))
    #expect(model.viewport[.a] == 8 * track.analysis.sampleRate)
    #expect(model.playbackSnapshot?.a.sourceFrame == 0)
    await model.finishForShutdown()
}

@Test @MainActor func automaticFreezeUsesTheSpanKnownAtAcceptance() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.performance.freezeOnLoad = true
    let sourceFrame = 0.375 * track.analysis.sampleRate
    var centerAtAcceptance: Double?
    model.playback.loadCheckpoint = { checkpoint in
        switch checkpoint {
        case .decoded:
            model.setWaveformZoomSeconds(4, deck: .a, loadID: model.loadIdentity(.a))
        case .accepted:
            centerAtAcceptance = model.viewport[.a]
        case .submitted:
            break
        }
    }
    model.loadPreparedTrack(trackID: track.id, deck: .a, sourceURL: nil, nativeMetadata: nil,
                            nativeLoadOwner: nil, sourceFrame: sourceFrame)
    await model.playbackLoads?.value
    model.playback.loadCheckpoint = nil
    #expect(model.waveformZoomSeconds(deck: .a) == 4)
    #expect(centerAtAcceptance == 2.5 * track.analysis.sampleRate)
    #expect(model.viewport[.a] == centerAtAcceptance)
    #expect(model.playbackSnapshot?.a.sourceFrame == sourceFrame)
    #expect(model.playbackSnapshot?.a.phase == .ready)
    await model.finishForShutdown()
}
