import Foundation
import TDJCore
import Testing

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
