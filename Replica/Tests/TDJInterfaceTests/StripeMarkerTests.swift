import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

@Test @MainActor func overviewStripeKeepsThePlayheadSeparateDuringScrubAndAfterLift() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    try model.playback.play(.a)
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    let starting = try #require(model.playbackSnapshot?.a)
    #expect(model.stripeMarkerFrames(.a).playhead == starting.sourceFrame)

    let session = StripeGestureSession()
    let point = SurfacePoint(id: 1, x: 0.8, y: 0.5)
    session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a,
                   visibleSeconds: 2, width: 400, height: 40) { _ in }
    let target = Double(track.analysis.frameCount) * 0.8
    let held = model.stripeMarkerFrames(.a)
    #expect(held.viewport == target)
    #expect(held.playhead == starting.sourceFrame && held.jumpBack == nil && held.localJumpBack == nil)

    session.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a,
                   visibleSeconds: 2, width: 400, height: 40) { _ in }
    #expect(model.playback.core.snapshot()?.a.sourceFrame == starting.sourceFrame)
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    let advanced = try #require(model.playback.core.snapshot())
    let released = model.stripeMarkerFrames(.a)
    #expect(model.canReturnFromStripePreview(.a))
    #expect(released.viewport == held.viewport && released.playhead == advanced.a.sourceFrame)
    #expect(released.playhead != held.playhead)

    model.returnToPlayhead(deck: .a)
    let returned = model.stripeMarkerFrames(.a)
    #expect(returned.viewport == returned.playhead && returned.playhead == advanced.a.sourceFrame)
    #expect(model.playback.core.snapshot() == advanced)
    await model.finishForShutdown()
}

@Test @MainActor func overviewStripeShowsBothFluxReturnsWhileHoldingAParentLoopSlice() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.setSync(false, deck: .a)
    try model.playback.play(.a)
    model.refreshPlayback()
    model.setLoop(start: 0, end: 4096, deck: .a)
    model.perform(.flux, deck: .a, enabled: true)
    _ = model.playback.core.renderOffline(frames: 3800)
    model.refreshPlayback()
    model.perform(.touch, deck: .a, value: 1200, end: 1456, enabled: true)
    _ = model.playback.core.renderOffline(frames: 1024)
    model.refreshPlayback()

    let held = try #require(model.playbackSnapshot?.a)
    #expect(held.touchActive && held.touchWasPlaying && held.loopEnabled)
    let markers = model.stripeMarkerFrames(.a)
    #expect(markers.playhead == held.sourceFrame)
    #expect(markers.jumpBack == held.continuingFrame && held.continuingFrame >= held.loopEnd)
    let local = try #require(markers.localJumpBack)
    #expect(local >= held.loopStart && local < held.loopEnd && local != held.sourceFrame)

    model.perform(.touch, deck: .a, enabled: false)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let released = try #require(model.playbackSnapshot?.a)
    #expect(abs(released.sourceFrame - local) < 0.01)
    #expect(model.stripeMarkerFrames(.a).localJumpBack == nil)
    #expect(model.stripeMarkerFrames(.a).jumpBack == released.continuingFrame)
    model.perform(.flux, deck: .a, enabled: false)
    #expect(model.stripeMarkerFrames(.a).jumpBack == nil)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true]) @MainActor
func preparedFreezeReportsThePlayheadWithoutMovingTheReadCursor(streamed: Bool, promote: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streamed, prepared: true, outputRate: 44_100)
    let playback = model.playback
    defer {
        playback.stopAudio()
        try? FileManager.default.removeItem(at: root)
    }
    for deck in [DeckID.a, .b] {
        model.load(trackID: track.id, deck: deck)
        await model.playbackLoads?.value
    }
    let generation = try #require(playback.generations[.a])
    let cue = 352800.0
    try playback.seekStoppedPreview(to: cue, deck: .a, generation: generation) {}
    try playback.setMasterBPM(96)
    try playback.setSync(true, deck: .a)
    try playback.setSync(false, deck: .b)
    try playback.setKeylock(true, deck: .a)
    await playback.flushSourcePreparations()
    model.performance.quantize = 0.25
    model.refreshPlayback()
    if !model.frozen.contains(.a) { model.toggleFreeze(deck: .a) }
    model.viewport[.a] = cue
    let session = WaveformGestureSession()
    let span = 44100.0
    model.setFreezeWaveformPreparationSpan(span, deck: .a, owner: ObjectIdentifier(session))
    let prepared = try #require(playback.core.freezeWaveformCachePreparation(deck: .a, column: 4))
    try #require(await prepared.value)

    func render(_ frames: Int) {
        for first in stride(from: 0, to: frames, by: 128) {
            _ = playback.core.renderOffline(frames: min(128, frames - first))
        }
        model.refreshPlayback()
    }
    let finger = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    func waveform(_ phase: SurfaceEvent.Phase) {
        session.handle(.init(phase: phase, points: [finger], ending: phase == .ended ? [1] : []),
                       model: model, deck: .a, span: span, superSlicerEnabled: false)
    }
    try playback.play(.b)
    let pressedAt = promote ? 6763 : 512
    render(pressedAt)
    waveform(.began)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    let queued = try #require(model.waveformPlayback(.a))
    let clock = try #require(playback.core.snapshot())
    try #require(queued.phase == .queued, "Deck A \(queued.phase), deck B \(clock.b.phase), master \(clock.masterBPM) at beat \(clock.masterBeat)")
    // The reference deck starts at the file's first frame, 16 beats before its grid anchor.
    try #require(queued.targetBeat == -15.75)
    try #require(queued.sourceFrame == cue)
    #expect(model.stripeMarkerFrames(.a).playhead == cue)
    if promote {
        model.pressPlay(deck: .a, vinylStop: false)
        waveform(.ended)
    }

    let entryStart = promote ? pressedAt : 6635
    render(entryStart - pressedAt + 64)
    let entry = try #require(model.waveformPlayback(.a))
    #expect(abs(entry.sourceFrame - 352596.805) < 0.01)
    #expect(model.stripeMarkerFrames(.a).playhead == 352788)
    #expect(model.stripeMarkerFrames(.a).viewport == cue)
    #expect(model.waveformPlayback(.b)?.phase == .playing)

    render(64)
    let next = try #require(model.waveformPlayback(.a))
    #expect(next.sourceFrame > entry.sourceFrame)
    #expect(model.stripeMarkerFrames(.a).playhead == 352775)
    if promote {
        render(32)
        let display = try #require(playback.core.waveformPosition(deck: .a, generation: generation))
        #expect(display.frame == 352769 && display.framesPerSecond == -8820)
        render(96)
    } else {
        waveform(.ended)
        await playback.flushSourcePreparations()
        model.refreshPlayback()
        #expect(model.waveformPlayback(.a)?.phase == .paused)
        #expect(model.waveformPlayback(.a)?.sourceFrame == next.sourceFrame)
    }
    let settled = try #require(model.waveformPlayback(.a))
    #expect(model.stripeMarkerFrames(.a).playhead == settled.sourceFrame)
    #expect(!playback.core.streamingSummary().continuityFailed && playback.rejectedCommandCount == 0)
    await model.finishForShutdown()
}

@Test func overviewStripeProjectsVisibleCursorsAtBothTrackEdgesAndHidesOverlaps() {
    let layout = StripeMarkerLayout(width: 200, frameCount: 2000, visibleFraction: 0.025)
    #expect(layout.windowWidth == 10)
    #expect(layout.viewportOffset(for: 0) == -5)
    #expect(layout.viewportOffset(for: 2000) == 195)
    #expect(layout.cursorOffset(for: 0) == 0)
    #expect(layout.cursorOffset(for: 2000) == 199)
    #expect(layout.cursorOffset(for: .nan) == nil)
    #expect(layout.cursorOffset(for: 1000) == 99.5)
    #expect(layout.cursorOffset(for: 1005, avoiding: 99.5) == nil)
    #expect(layout.cursorOffset(for: 1030, avoiding: 99.5) == 102.5)
    #expect(layout.cursorOffset(for: 1030, avoiding: 99.5, and: 102.5) == nil)
    let narrow = StripeMarkerLayout(width: 8, frameCount: 2000, visibleFraction: 0.5)
    #expect(narrow.windowWidth == 8)
}
