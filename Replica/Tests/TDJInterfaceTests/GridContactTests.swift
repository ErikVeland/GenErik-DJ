import CoreGraphics
import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@MainActor private func prepareMagneticContact(
    model: ReplicaModel, track: Track, events: [Double] = []
) async throws -> BeatGrid {
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.cancelMagneticGridPreparation(deck: .a)
    let load = try #require(model.loadIdentity(.a))
    let records = events.map { ["seconds": $0, "weight": 1.0] }
    let data = try JSONEncoder().encode(["events": records])
    let prepared = try JSONDecoder().decode(PreparedMagneticGridEvents.self, from: data)
    model.preparedMagneticGridEvents[.a] = (load, prepared)
    return try #require(model.grid(.a))
}

@MainActor private func releaseMagneticDrag(model: ReplicaModel, grid: BeatGrid) {
    model.toggleGridEditing(deck: .a)
    model.viewport[.a] = grid.anchorFrame
    let session = WaveformGestureSession()
    let start = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    let end = SurfacePoint(id: 1, x: 0.55, y: 0.5)
    let span = grid.framesPerBeat * 4
    session.handle(.init(phase: .began, points: [start], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .moved, points: [end], ending: []), model: model, deck: .a, span: span)
    #expect(model.gridGestureDraft[.a] != nil)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    session.handle(.init(phase: .ended, points: [end], ending: [1]), model: model, deck: .a, span: span)
}

@Test(arguments: DeckID.primary, [false, true]) @MainActor
func beatFixTapAppliesTheSourceTimeFitWithoutMovingThePlayingDeck(deck: DeckID, synced: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true, outputRate: 44_100)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: deck)
    await model.playbackLoads?.value
    model.cancelMagneticGridPreparation(deck: deck)
    model.setMasterBPM(120)
    model.setSync(synced, deck: deck)
    model.jump(88_200, deck: deck, quantized: false)
    model.pressPlay(deck: deck, vinylStop: false)
    model.toggleGridEditing(deck: deck)
    model.viewport[deck] = 250_000
    let original = try #require(model.grid(deck))
    let sourceFrames = [88_200, 110_250, 176_400, 198_450]
    var prior = sourceFrames[0]
    for (index, frame) in sourceFrames.enumerated() {
        while prior < frame {
            let count = min(256, frame - prior)
            _ = model.playback.core.renderOffline(frames: count)
            prior += count
        }
        let state = try #require(model.playback.core.snapshot()?[deck])
        try #require(state.phase == .playing && state.sourceFrame == Double(frame))
        model.tapTempo(deck: deck)
        #expect(model.playback.core.snapshot()?[deck].grid == original)
        #expect(model.canApplyBeatFixTaps(deck: deck) == (index == 3))
        if index != 3 { model.applyBeatFixTaps(deck: deck) }
    }
    let before = try #require(model.playback.core.snapshot())
    model.applyBeatFixTaps(deck: deck)
    await model.flushWrites()
    let after = try #require(model.playback.core.snapshot())
    let accepted = after[deck]
    let fitted = try #require(accepted.grid)
    #expect(fitted.bpm == 72)
    let bars = fitted.beat(atFrame: 73_500) / 4
    #expect(abs(bars - bars.rounded()) < 1e-9)
    #expect(accepted.phase == .playing && accepted.sourceFrame == Double(prior))
    #expect(accepted.speed == 1 && accepted.synced == synced)
    #expect(after.masterBPM == (synced ? 72 : before.masterBPM))
    #expect(abs(after.masterBeat - before.masterBeat) < 1e-9)
    #expect(model.library.track(id: track.id)?.grid == fitted)
    #expect(model.canApplyBeatFixTaps(deck: deck))
    model.clearBeatFixTaps(deck: deck)
    #expect(!model.canApplyBeatFixTaps(deck: deck))
    #expect(model.playback.core.snapshot()?[deck].grid == fitted)
    await model.finishForShutdown()
}

@Test @MainActor func beatFixTapUsesThePreparedFitAndKeepsAParkedCue() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true, outputRate: 44_100)
    defer { try? FileManager.default.removeItem(at: root) }
    let events = [4.04, 4.41, 5.05, 5.4]
    let original = try await prepareMagneticContact(model: model, track: track, events: events)
    let rate = track.analysis.sampleRate
    let marks = [4.0, 4.5, 5, 5.5]
    model.toggleGridEditing(deck: .a)
    for _ in 0..<4 { model.tapTempo(deck: .a) }
    #expect(!model.canApplyBeatFixTaps(deck: .a))
    model.clearBeatFixTaps(deck: .a)
    for position in marks {
        model.jump(position * rate, deck: .a, quantized: false)
        model.tapTempo(deck: .a)
    }
    try #require(model.canApplyBeatFixTaps(deck: .a))
    #expect(model.playback.core.snapshot()?.a.grid == original)
    model.applyBeatFixTaps(deck: .a)
    await model.flushWrites()
    let accepted = try #require(model.playback.core.snapshot()?.a)
    let fitted = try #require(accepted.grid)
    #expect(fitted.bpm == 122.4489974975586)
    let bars = fitted.beat(atFrame: 5_292) / 4
    #expect(abs(bars - bars.rounded()) < 1e-9)
    #expect(accepted.sourceFrame == marks.last.map { $0 * rate })
    #expect(model.library.track(id: track.id)?.grid == fitted)
    await model.finishForShutdown()
}

enum BeatFixTapDiskCache: CaseIterable {
    case present, missing, unreadable
}

@Test(arguments: BeatFixTapDiskCache.allCases) @MainActor
func beatFixTapReadsDiskCacheWithoutWaitingForAnalysis(cache: BeatFixTapDiskCache) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true, outputRate: 44_100)
    defer { try? FileManager.default.removeItem(at: root) }
    let gate = model.playback.core.performanceWorkGate
    gate.setProtected(true)
    defer { gate.setProtected(false) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.cancelMagneticGridPreparation(deck: .a)
    let directory = root.appendingPathComponent("MagneticGridEvents", isDirectory: true)
    let path = directory.appendingPathComponent(track.analysis.contentSHA256 + "-v1.json")
    if cache != .missing {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let events = [4.04, 4.41, 5.05, 5.4].map { ["seconds": $0, "weight": 1.0] }
        let data = cache == .present
            ? try JSONEncoder().encode(["events": events]) : Data("Unreadable cache fixture".utf8)
        try data.write(to: path)
    }
    model.correctTempo(deck: .a, factor: 1.1)
    model.toggleGridEditing(deck: .a)
    let original = try #require(model.grid(.a))
    #expect(original.bpm == 132)
    for seconds in [4.0, 4.5, 5, 5.5] {
        model.jump(seconds * track.analysis.sampleRate, deck: .a, quantized: false)
        model.tapTempo(deck: .a)
    }
    try #require(model.preparedMagneticGridEvents[.a] == nil)
    model.applyBeatFixTaps(deck: .a)
    await model.flushWrites()
    let accepted = try #require(model.playback.core.snapshot()?.a)
    let fitted = try #require(accepted.grid)
    let expected = cache == .present ? (122.4489974975586, 5_292.0) : (120, 0)
    #expect(fitted.bpm == expected.0)
    let bars = fitted.beat(atFrame: expected.1) / 4
    #expect(abs(bars - bars.rounded()) < 1e-9)
    #expect(accepted.sourceFrame == 242_550)
    #expect(model.library.track(id: track.id)?.grid == fitted)
    #expect(model.magneticGridPreparation[.a] == nil)
    #expect(model.preparedMagneticGridEvents[.a] == nil)
    if cache == .missing { #expect(!FileManager.default.fileExists(atPath: path.path)) }
    await model.finishForShutdown()
}

@Test @MainActor func largeGridDragCommitsThePreparedEventFit() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track, events: [4.04, 4.41, 5.05, 5.4])
    model.jump(12_000, deck: .a, quantized: false)
    let originalFrame = model.playback.core.snapshot()?.a.sourceFrame
    releaseMagneticDrag(model: model, grid: grid)
    #expect(model.gridGestureDraft[.a] != nil)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    model.toggleGridEditing(deck: .a)
    await model.flushWrites()
    let fitted = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(fitted.bpm == 122.44902801513672)
    let barsFromArchiveAnchor = fitted.beat(atFrame: 5292) / 4
    #expect(abs(barsFromArchiveAnchor - barsFromArchiveAnchor.rounded()) < 0.0000001)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == originalFrame)
    #expect(model.library.track(id: track.id)?.grid == fitted)
    await model.finishForShutdown()
}

@Test(arguments: [
    (false, false, 120.0, 22_050.0), (false, true, 122.4489974975586, 28_224.0),
    (true, false, 144.36087036132812, 18_329.0), (true, true, 144.36087036132812, 20_533.0),
], [false, true]) @MainActor
func magneticFitUsesTheReleasedWaveformGuides(
    fit: (Bool, Bool, Double, Double), playing: Bool
) async throws {
    let (pinch, prepared, bpm, recordFrame) = fit
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track, events: [4.04, 4.41, 5.05, 5.4])
    if !prepared { model.cancelMagneticGridPreparation(deck: .a) }
    model.jump(12_000.25, deck: .a, quantized: false)
    try model.playback.core.setMasterBPM(128)
    if playing {
        try model.playback.play(.a)
        _ = model.playback.core.renderOffline(frames: 256)
    }
    model.refreshPlayback()
    let before = try #require(model.playback.core.snapshot())
    try #require(before.a.phase == (playing ? .playing : .ready) && before.a.synced)
    model.toggleGridEditing(deck: .a)
    let span = model.waveformZoomSeconds(deck: .a) * grid.sampleRate
    let begin = pinch ? [SurfacePoint(id: 1, x: 0.25, y: 0.5), SurfacePoint(id: 2, x: 0.75, y: 0.5)]
        : [SurfacePoint(id: 1, x: 0.5, y: 0.5)]
    let lift = pinch ? [SurfacePoint(id: 1, x: 0.22, y: 0.5), SurfacePoint(id: 2, x: 0.82, y: 0.5)]
        : [SurfacePoint(id: 1, x: 0.575, y: 0.5)]
    model.viewport[.a] = (pinch ? 8.000000025 : 7.725000025) * grid.sampleRate
    let session = WaveformGestureSession()
    session.handle(.init(phase: .began, points: begin, ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .moved, points: lift, ending: []), model: model, deck: .a, span: span)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    session.handle(.init(phase: .ended, points: lift, ending: [1], referenceWidth: 800),
        model: model, deck: .a, span: span)
    await model.flushWrites()
    let after = try #require(model.playback.core.snapshot())
    let fitted = try #require(after.a.grid)
    #expect(fitted.bpm == bpm)
    let barsFromArchiveAnchor = fitted.beat(atFrame: recordFrame) / 4
    #expect(abs(barsFromArchiveAnchor - barsFromArchiveAnchor.rounded()) < 0.0000001)
    #expect(after.a.sourceFrame == before.a.sourceFrame)
    #expect(after.a.speed == before.a.speed)
    #expect(abs(after.masterBPM - before.masterBPM * fitted.bpm / grid.bpm) < 1e-9)
    #expect(abs(after.masterBeat - before.masterBeat) < 1e-9)
    #expect(model.library.track(id: track.id)?.grid == fitted)
    if let remaining = lift.last, pinch {
        session.handle(.init(phase: .ended, points: [remaining], ending: [remaining.id], referenceWidth: 800),
            model: model, deck: .a, span: span)
    }
    await model.finishForShutdown()
}

@Test(arguments: [30.9, 31.0, -30.9, -31.0]) @MainActor
func phaseReleaseUsesTheGuideCutoffAfterWholePointRounding(points: Double) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track, events: [4.04, 4.41, 5.05, 5.4])
    model.jump(12_000.25, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    model.viewport[.a] = grid.anchorFrame
    let session = WaveformGestureSession()
    let span = 4 * grid.framesPerBeat
    var contact = TouchContactGeometry(policy: .retainContactSpace)
    let frame = CGRect(x: 0, y: 0, width: 800, height: 250)
    let resized = CGRect(x: 0, y: 0, width: 650, height: 250)
    let viewport = TouchSurfaceViewport(size: CGSize(width: 1024, height: 768), orientation: 1, interruption: UUID())
    let began = contact.begin(id: 1, frame: frame, viewport: viewport)
    try #require(began)
    let start = try #require(contact.point(id: 1, location: CGPoint(x: 320, y: 125), frame: frame))
    let end = try #require(contact.point(id: 1, location: CGPoint(x: 320 + points, y: 125), frame: resized))
    let width = try #require(contact.referenceWidth(id: 1, frame: resized))
    #expect(width == 800)
    session.handle(.init(phase: .began, points: [start], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .moved, points: [end], ending: []), model: model, deck: .a, span: span)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    session.handle(.init(phase: .ended, points: [end], ending: [1], referenceWidth: width),
        model: model, deck: .a, span: span)
    if abs(points) < 31 {
        #expect(model.pendingMagneticGridFits[.a] == nil)
        let expected = points > 0 ? 349_493.0 : 356_107.0
        #expect(model.playback.core.snapshot()?.a.grid?.anchorFrame == expected)
    } else {
        #expect(model.pendingMagneticGridFits[.a] != nil)
        #expect(model.playback.core.snapshot()?.a.grid == grid)
    }
    await model.flushWrites()
    #expect(model.playback.core.snapshot()?.a.sourceFrame == 12_000.25)
    await model.finishForShutdown()
}

@Test func phaseReleaseUsesTheSurvivingContactsWidth() {
    var contact = TouchContactGeometry(policy: .retainContactSpace)
    let first = CGRect(x: 0, y: 0, width: 800, height: 250)
    let second = CGRect(x: 0, y: 0, width: 650, height: 250)
    let viewport = TouchSurfaceViewport(size: CGSize(width: 1024, height: 768), orientation: 1, interruption: UUID())
    let firstBegan = contact.begin(id: 1, frame: first, viewport: viewport)
    let secondBegan = contact.begin(id: 2, frame: second, viewport: viewport)
    #expect(firstBegan && secondBegan)
    contact.end(ids: [1])
    #expect(contact.referenceWidth(id: 2, frame: first) == 650)
    #expect(contact.point(id: 2, location: CGPoint(x: 325, y: 125), frame: first)?.x == 0.5)
}

@Test(arguments: [(0.0, 15.9), (0.0, -15.9), (226.0, 15.9), (226.0, -15.9)]) @MainActor
func phaseReleaseUsesTheGuideBeforeTheLiftMovesTheViewport(leftTicks: Double, points: Double) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track, events: [4.04, 4.41, 5.05, 5.4])
    let cue = 12_000.25
    model.jump(cue, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    let width = 600.0
    let span = model.waveformZoomSeconds(deck: .a) * grid.sampleRate
    let start = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    let end = SurfacePoint(id: 1, x: (300 + points) / width, y: 0.5)
    // The 600-point guide starts 200 columns left of the display centre.
    let displayCenter = (10_000_000 + leftTicks + 0.5) / 10_000_000 * grid.sampleRate
    model.viewport[.a] = displayCenter + (end.x - start.x) * span
    let session = WaveformGestureSession()
    session.handle(.init(phase: .began, points: [start], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .moved, points: [end], ending: []), model: model, deck: .a, span: span)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    session.handle(.init(phase: .ended, points: [end], ending: [1], referenceWidth: width),
        model: model, deck: .a, span: span)
    if leftTicks == 0 {
        #expect(model.pendingMagneticGridFits[.a] == nil)
        #expect(model.playback.core.snapshot()?.a.grid?.anchorFrame == (points > 0 ? 349_493 : 356_107))
    } else {
        #expect(model.pendingMagneticGridFits[.a] != nil)
        #expect(model.playback.core.snapshot()?.a.grid == grid)
    }
    await model.flushWrites()
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    await model.finishForShutdown()
}

@Test(arguments: [
    (936.0, 153.75, 0), (936.0, 154.5, -1), (936.0, 155.0, -1), (936.0, 156.0, 0),
    (936.0, 250.0, 0), (936.0, 325.0, 1), (936.0, 475.0, 2), (936.0, 635.0, 3),
    (936.0, 779.0, 3), (936.0, 780.0, 0), (624.0, 520.0, 4), (624.0, 521.0, 0),
]) @MainActor
func waveformGridTapCommitsTheSignedGuideIntervalAtRelease(width: Double, point x: Double, beats: Int) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    let cue = grid.anchorFrame + 1000.25
    model.jump(cue, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    let originalCenter = try #require(model.viewport[.a])
    let span = model.waveformZoomSeconds(deck: .a) * grid.sampleRate
    let session = WaveformGestureSession()
    let touch = SurfacePoint(id: 1, x: x / width, y: 0.75)
    session.handle(.init(phase: .began, points: [touch], ending: []), model: model, deck: .a, span: span)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    session.handle(.init(phase: .ended, points: [touch], ending: [1], referenceWidth: width),
        model: model, deck: .a, span: span)
    let expected = grid.anchorFrame + Double(beats) * grid.framesPerBeat
    #expect(model.playback.core.snapshot()?.a.grid?.anchorFrame == expected)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    let visualBeats = beats > 2 ? beats - 4 : beats
    #expect(abs((model.viewport[.a] ?? .infinity) - originalCenter - Double(visualBeats) * grid.framesPerBeat) < 0.000001)
    await model.flushWrites()
    #expect(model.library.track(id: track.id)?.grid?.anchorFrame == expected)
    await model.finishForShutdown()
}

@Test(arguments: [(40.17, 14_936_521.0), (110.16, 5_446_622.0)])
func waveformTapUsesTheRendererBeatPeriod(bpm: Double, ticks: Double) {
    #expect(FixedGridOriginEdit.waveformTicks(for: 1, bpm: bpm) == ticks)
}

@Test @MainActor func waveformGridTapDoesNotFollowPinchCancelOrGridLock() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    model.jump(grid.anchorFrame + 1000, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    let span = model.waveformZoomSeconds(deck: .a) * grid.sampleRate
    let session = WaveformGestureSession()
    let first = SurfacePoint(id: 1, x: 0.40, y: 0.75)
    let second = SurfacePoint(id: 2, x: 0.65, y: 0.75)
    session.handle(.init(phase: .began, points: [first], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .began, points: [first, second], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .ended, points: [first, second], ending: [2]), model: model, deck: .a, span: span)
    session.handle(.init(phase: .ended, points: [first], ending: [1], referenceWidth: 936),
        model: model, deck: .a, span: span)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    session.handle(.init(phase: .began, points: [first], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .cancelled, points: [first], ending: [1]), model: model, deck: .a, span: span)
    session.handle(.init(phase: .ended, points: [first], ending: [1], referenceWidth: 936),
        model: model, deck: .a, span: span)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    model.gridLocked.insert(.a)
    session.handle(.init(phase: .began, points: [first], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .ended, points: [first], ending: [1], referenceWidth: 936),
        model: model, deck: .a, span: span)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true]) @MainActor
func acceptedGridWriteRefitsTheViewportOnTheDisplayClock(interrupted: Bool, held: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    let cue = grid.anchorFrame + 1000.25
    model.jump(cue, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    let frames = PerformanceDisplayFrames()
    model.setGridInspectionFrames(frames)
    defer { model.setGridInspectionFrames(nil) }
    let before = try #require(model.viewport[.a])
    let oldSeconds = model.waveformZoomSeconds(deck: .a)
    let touch = SurfacePoint(id: 1, x: 0.5, y: 0.75)
    let session = WaveformGestureSession()
    let oldSpan = oldSeconds * grid.sampleRate
    if held {
        session.handle(.init(phase: .began, points: [touch], ending: []), model: model, deck: .a, span: oldSpan)
    }
    var edited = grid
    try edited.setBPM(150)
    model.saveGrid(edited, deck: .a, edit: .tempoFit)
    #expect(model.viewport[.a] == before)
    #expect(model.playback.core.snapshot()?.a.grid == edited)
    if held {
        guard case .waiting = model.gridInspectionSettlements[.a] else {
            Issue.record("The accepted grid update moved the view during a held contact.")
            return
        }
        session.handle(.init(phase: .ended, points: [touch], ending: [1]), model: model, deck: .a, span: oldSpan)
    }
    guard case let .moving(motion) = model.gridInspectionSettlements[.a] else {
        Issue.record("The accepted grid update did not start a viewport transition.")
        return
    }
    let target = edited.anchorFrame + (2 + 1.0 / 156) * edited.framesPerBeat
    frames.deliverFrame(at: motion.start + 0.075)
    let halfCenter = (before + target) / 2
    let halfSeconds = 2 / (1 / oldSeconds + 1 / 2.4)
    #expect(abs((model.viewport[.a] ?? .infinity) - halfCenter) < 0.000001)
    #expect(abs(model.waveformZoomSeconds(deck: .a) - halfSeconds) < 0.000001)
    if interrupted {
        let span = model.waveformZoomSeconds(deck: .a) * grid.sampleRate
        session.handle(.init(phase: .began, points: [touch], ending: []), model: model, deck: .a, span: span)
        session.handle(.init(phase: .cancelled, points: [touch], ending: [1]), model: model, deck: .a, span: span)
    }
    frames.deliverFrame(at: motion.start + 0.151)
    #expect(model.gridInspectionSettlements[.a] == nil)
    #expect(abs((model.viewport[.a] ?? .infinity) - (interrupted ? halfCenter : target)) < 0.000001)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    await model.flushWrites()
    await model.finishForShutdown()
}

@Test func gridRefitUsesThePreviousGuideAtASharedBarBoundary() throws {
    let grid = try BeatGrid(bpm: 120, anchorFrame: 48_000, sampleRate: 48_000)
    let boundary = grid.frame(atBeat: 4)
    let offset = (2 + 1.0 / 156) * grid.framesPerBeat
    let fromWiderGuide = GridInspectionViewport.fitted(from: boundary, grid: grid, priorSeconds: 4.2)
    let fromNarrowerGuide = GridInspectionViewport.fitted(from: boundary, grid: grid, priorSeconds: 2.4)
    #expect(abs((fromWiderGuide?.center ?? .infinity) - (grid.anchorFrame + offset)) < 0.000001)
    #expect(abs((fromNarrowerGuide?.center ?? .infinity) - (boundary + offset)) < 0.000001)
}

@Test(arguments: [0, 3], [0, 1, 2, 3]) @MainActor
func numberedGridSelectionWritesTheArchivedBarOrigin(startingOffset: Int, interval: Int) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    _ = try await prepareMagneticContact(model: model, track: track)
    let rate = track.analysis.sampleRate
    let bpm = 123.45
    let origin = 88_201.0
    let period = 60 / bpm * rate
    let grid = try BeatGrid(
        bpm: bpm, anchorFrame: origin - Double(startingOffset) * period,
        sampleRate: rate, downbeatOffset: startingOffset)
    model.saveGrid(grid, deck: .a)
    let cue = origin + 1000.25
    model.jump(cue, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    model.chooseGridDownbeat(beat: startingOffset + interval + 4, deck: .a)
    let expected = [88_201.0, 109_635, 131_068, 152_502][interval]
    let edited = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(abs(edited.frame(atBeat: Double(edited.downbeatOffset)) - expected) < 0.000001)
    #expect(edited.bpm == grid.bpm)
    #expect(edited.downbeatOffset == startingOffset)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    await model.flushWrites()
    #expect(model.library.track(id: track.id)?.grid == edited)
    await model.finishForShutdown()
}

@Test(arguments: [DeckID.a, .b], [false, true]) @MainActor
func gridOriginEditsApplyInOrderAfterTheFittedGrid(tapDeck: DeckID, numberedSecond: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track, events: [4.04, 4.41, 5.05, 5.4])
    let cue = 12_000.25
    if tapDeck == .b {
        model.load(trackID: track.id, deck: .b)
        await model.playbackLoads?.value
        model.toggleGridEditing(deck: .b)
    }
    model.jump(cue, deck: .a, quantized: false)
    releaseMagneticDrag(model: model, grid: grid)
    let pending = try #require(model.pendingMagneticGridFits[.a])
    let events = try #require(model.preparedMagneticGridEvents[.a]?.events)
    let span = 6 * grid.framesPerBeat
    let session = WaveformGestureSession()
    func tap(id: Int, x: Double) {
        let tap = SurfacePoint(id: id, x: x, y: 0.75)
        session.handle(.init(phase: .began, points: [tap], ending: []), model: model, deck: tapDeck, span: span)
        session.handle(.init(phase: .ended, points: [tap], ending: [id], referenceWidth: 936),
            model: model, deck: tapDeck, span: span)
    }
    tap(id: 3, x: 0.4)
    let second: FixedGridOriginEdit
    if numberedSecond {
        model.chooseGridDownbeat(beat: grid.downbeatOffset + 6, deck: tapDeck)
        second = .numbered(2, outputRate: model.playback.core.sampleRate)
    } else {
        tap(id: 4, x: 0.55)
        second = .waveform(2)
    }
    let edits: [FixedGridOriginEdit] = [.waveform(1), second]
    #expect(model.pendingMagneticGridFits[.a]?.followUps == edits.map(MagneticGridFollowUp.origin))
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    let start = pending.preview.anchorFrame
    let guide = MagneticGridGuide(start: start, end: start + 4 * pending.preview.framesPerBeat,
        sampleRate: pending.preview.sampleRate, edit: pending.edit)
    let reference = try await events.fit(guide: guide, preview: pending.preview, saved: grid)
    let fitted = try #require(reference)
    let expected = edits.reduce(fitted) { $1.applying(to: $0) }
    await model.flushWrites()
    #expect(model.playback.core.snapshot()?.a.grid == expected)
    #expect(model.playback.core.snapshot()?[tapDeck].grid == expected)
    #expect(model.library.track(id: track.id)?.grid == expected)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [BeatGridEdit.phase, .tempoFit]) @MainActor
func gridReleaseWithUnavailableCacheUsesTheEmptyEventFit(corrupt: Bool, edit: BeatGridEdit) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    if corrupt {
        let directory = root.appendingPathComponent("MagneticGridEvents", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent(track.analysis.contentSHA256 + "-v1.json")
        try Data("Unreadable cache fixture".utf8).write(to: path)
    }
    let gate = model.playback.core.performanceWorkGate
    gate.setProtected(true)
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let preparation = try #require(model.magneticGridPreparation[.a]?.task)
    let original = try #require(model.grid(.a))
    #expect(model.preparedMagneticGridEvents[.a] == nil)
    model.jump(12_000.25, deck: .a, quantized: false)
    if edit == .phase {
        releaseMagneticDrag(model: model, grid: original)
    } else {
        model.toggleGridEditing(deck: .a)
        model.viewport[.a] = original.anchorFrame
        let session = WaveformGestureSession()
        let span = original.framesPerBeat * 4
        let start = [SurfacePoint(id: 1, x: 0.25, y: 0.5), SurfacePoint(id: 2, x: 0.75, y: 0.5)]
        let end = [SurfacePoint(id: 1, x: 1.0 / 6, y: 0.5), SurfacePoint(id: 2, x: 5.0 / 6, y: 0.5)]
        session.handle(.init(phase: .began, points: start, ending: []), model: model, deck: .a, span: span)
        session.handle(.init(phase: .moved, points: end, ending: []), model: model, deck: .a, span: span)
        #expect(model.playback.core.snapshot()?.a.grid == original)
        session.handle(.init(phase: .ended, points: end, ending: [1, 2]), model: model, deck: .a, span: span)
    }
    #expect(model.pendingMagneticGridFits[.a] == nil)
    let fitted = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(fitted.bpm == (edit == .phase ? 120.00003814697266 : 160))
    let barsFromArchiveAnchor = fitted.beat(atFrame: edit == .phase ? 88_199 : 16_537) / 4
    #expect(abs(barsFromArchiveAnchor - barsFromArchiveAnchor.rounded()) < 0.0000001)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == 12_000.25)
    await model.flushWrites()
    gate.setProtected(false)
    await preparation.value
    #expect(model.preparedMagneticGridEvents[.a]?.load == model.loadIdentity(.a))
    #expect(model.library.track(id: track.id)?.grid == fitted)
    #expect(model.playback.core.snapshot()?.a.grid == fitted)
    await model.finishForShutdown()
}

enum GridReleasePlayCase: String, CaseIterable {
    case queued, immediate, cancelledBeforeFit, cancelledAfterQueuing, unsynced, sameTrack, editedReference
    case reloaded, stoppedReference, becomesQueued, becomesImmediate
}

@Test(arguments: GridReleasePlayCase.allCases, [false, true]) @MainActor
func immediateSyncedPlayUsesTheReleasedMagneticGrid(scenario: GridReleasePlayCase, streaming: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track, events: [4.04, 4.41, 5.05, 5.4])
    if scenario == .sameTrack {
        model.load(trackID: track.id, deck: .b)
        await model.playbackLoads?.value
    } else {
        try await model.playback.load(track: track, store: model.store, deck: .b)
    }
    try model.playback.setSync(true, deck: .b)
    try model.playback.setSync(scenario != .unsynced, deck: .a)
    model.beatLockEnabled = true
    let editedDeck: DeckID = .a
    let playingDeck: DeckID = scenario == .sameTrack || scenario == .editedReference ? .a : .b
    let incomingDeck = playingDeck.opposite
    model.pressPlay(deck: playingDeck, vinylStop: false)
    await model.playback.flushSourcePreparations()
    for _ in 0..<66 { _ = model.playback.core.renderOffline(frames: 500) }
    let cue: Double = switch scenario {
    case .immediate: 22_350.25
    case .becomesQueued: 12_000.25
    case .becomesImmediate: 33_500.25
    default: 42_350.25
    }
    try model.playback.perform(.jump, deck: incomingDeck, value: cue)
    await model.playback.flushSourcePreparations()
    let before = try #require(model.playback.core.snapshot())
    let beforeLoad = model.loadIdentity(.a)
    try #require(before[playingDeck].phase == .playing && before[playingDeck].synced)
    try #require(abs(before[playingDeck].sourceFrame - 30_318.75) < 0.001)
    try #require(before[incomingDeck].sourceFrame == cue)
    releaseMagneticDrag(model: model, grid: grid)
    model.pressPlay(deck: incomingDeck, vinylStop: false)
    if scenario == .unsynced {
        #expect(!model.hasPendingPlay(incomingDeck))
    } else {
        #expect(model.hasPendingPlay(incomingDeck))
        #expect(model.playback.core.snapshot()?[incomingDeck].sourceFrame == cue)
    }
    if scenario == .cancelledBeforeFit { model.pressPlay(deck: incomingDeck, vinylStop: false) }
    if scenario == .reloaded { model.load(trackID: track.id, deck: .a) }
    if scenario == .stoppedReference {
        model.pressPlay(deck: playingDeck, vinylStop: false)
        #expect(model.playback.core.snapshot()?[playingDeck].phase == .paused)
    }
    await model.flushWrites()
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let fitted = try #require(model.playback.core.snapshot()?[editedDeck].grid)
    let after = try #require(model.playback.core.snapshot())
    #expect(fitted.bpm == (scenario == .reloaded ? grid.bpm : 122.44902801513672))
    #expect(!model.hasPendingPlay(incomingDeck))
    if playingDeck != editedDeck { #expect(after[playingDeck].sourceFrame == before[playingDeck].sourceFrame) }
    let incoming = after[incomingDeck]
    let reference = try #require(after[playingDeck].timing)
    let source = try #require(incoming.timing)
    let archiveTickFrames = source.fixed.sampleRate / 10_000_000
    let referenceBeat = reference.beat(atFrame: after[playingDeck].sourceFrame) - Double(reference.downbeatOffset)
    switch scenario {
    case .cancelledBeforeFit:
        #expect(incoming.phase == before[incomingDeck].phase)
        #expect(incoming.sourceFrame == cue)
    case .immediate, .becomesImmediate:
        let sourceBar = 4 * floor(source.beat(atFrame: cue) / 4)
        let expectedFrame = source.frame(atBeat: sourceBar + referenceBeat - 4 * floor(referenceBeat / 4))
        #expect(incoming.phase == .playing,
            "Reference \(referenceBeat), cue beat \(source.beat(atFrame: cue)), launch \(incoming.sourceFrame), target \(incoming.targetBeat).")
        #expect(incoming.lastStartOutputFrame == before.outputFrame)
        #expect(abs(incoming.sourceFrame - expectedFrame) < 0.00001)
        #expect(abs(incoming.sourceFrame - 35_004.36177) < archiveTickFrames)
    case .unsynced, .stoppedReference:
        #expect(incoming.phase == .playing && incoming.sourceFrame == cue)
    case .reloaded:
        #expect(model.loadIdentity(.a) != beforeLoad)
        #expect(incoming.phase == .ready && incoming.sourceFrame == 0)
    case .queued, .cancelledAfterQueuing, .sameTrack, .editedReference, .becomesQueued:
        let expectedFrame = source.frame(atBeat: source.beat(atFrame: cue).rounded())
        #expect(incoming.phase == .queued)
        #expect(abs(incoming.sourceFrame - expectedFrame) < 0.00001)
        if scenario == .sameTrack { #expect(incoming.grid == fitted) }
        if scenario == .queued {
            #expect(abs(incoming.sourceFrame - 48_509.98236) < archiveTickFrames)
            let target = try #require(incoming.targetBeat)
            #expect(abs(target - after.masterBeat - 0.625) < 0.0000001)
            for _ in 0..<29 { _ = model.playback.core.renderOffline(frames: 500) }
            #expect(model.playback.core.snapshot()?[incomingDeck].phase == .queued)
            _ = model.playback.core.renderOffline(frames: 501)
            #expect(model.playback.core.snapshot()?[incomingDeck].phase == .playing)
            #expect(model.playback.core.snapshot()?[incomingDeck].lastStartOutputFrame == before.outputFrame + 15_000)
        }
        if scenario == .becomesQueued {
            #expect(abs(incoming.sourceFrame - 5292) < 0.001)
            let target = try #require(incoming.targetBeat)
            #expect(abs(target - after.masterBeat - 2.625) < 0.0000001)
        }
        if scenario == .cancelledAfterQueuing {
            model.pressPlay(deck: incomingDeck, vinylStop: false)
            await model.playback.flushSourcePreparations()
            for _ in 0..<96 { _ = model.playback.core.renderOffline(frames: 500) }
            #expect(model.playback.core.snapshot()?[incomingDeck].sourceFrame == cue)
            #expect(model.playback.core.snapshot()?[incomingDeck].phase == .paused)
        }
    }
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func gridReleaseRetainsPlayPressOrderWhenBothDecksWait(streaming: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track, events: [4.04, 4.41, 5.05, 5.4])
    model.load(trackID: track.id, deck: .b)
    await model.playbackLoads?.value
    try model.playback.setSync(true, deck: .a)
    try model.playback.setSync(true, deck: .b)
    model.beatLockEnabled = true
    let firstCue = 42_350.25
    model.jump(firstCue, deck: .b, quantized: false)
    model.jump(12_000.25, deck: .a, quantized: false)
    await model.playback.flushSourcePreparations()
    releaseMagneticDrag(model: model, grid: grid)
    model.pressPlay(deck: .b, vinylStop: false)
    model.pressPlay(deck: .a, vinylStop: false)
    #expect(model.playWhenReady == [.a, .b])
    await model.flushWrites()
    await model.playback.flushSourcePreparations()
    let snapshot = try #require(model.playback.core.snapshot())
    #expect(snapshot.a.grid == snapshot.b.grid)
    #expect(snapshot.a.grid?.bpm == 122.44902801513672)
    #expect(snapshot.b.phase == .playing && snapshot.b.sourceFrame == firstCue)
    #expect(snapshot.a.phase == .queued && abs(snapshot.a.sourceFrame - 5292) < 0.001)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func lateMagneticFitDoesNotOverwriteADownbeatOrReload(reload: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    let load = model.loadIdentity(.a)
    releaseMagneticDrag(model: model, grid: grid)
    let delayed = try #require(model.pendingMagneticGridFits[.a]?.task)
    var expected = grid
    if reload {
        model.load(trackID: track.id, deck: .a)
    } else {
        try expected.selectDownbeat(2)
        model.selectDownbeat(deck: .a, beat: 2)
    }
    await delayed.value
    await model.flushWrites()
    #expect((load != model.loadIdentity(.a)) == reload)
    #expect(model.gridGestureDraft[.a] == nil)
    #expect(model.playback.core.snapshot()?.a.grid == expected)
    #expect(model.library.track(id: track.id)?.grid == expected)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func magneticPinchKeepsTheSurvivingContactWhenFitFinishes(settleFirst: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    model.toggleGridEditing(deck: .a)
    model.viewport[.a] = grid.anchorFrame
    let session = WaveformGestureSession()
    let span = grid.framesPerBeat * 4
    func point(_ id: Int, _ x: Double) -> SurfacePoint { .init(id: id, x: x, y: 0.5) }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a, span: span)
    }
    send(.began, [point(1, 0.25), point(2, 0.75)])
    send(.moved, [point(1, 0.225), point(2, 0.775)])
    let preview = try #require(model.gridGestureDraft[.a])
    send(.ended, [point(1, 0.225), point(2, 0.775)], ending: [2])
    let first = try #require(model.pendingMagneticGridFits[.a])
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    if settleFirst { await first.task.value }
    let expectedBPM = settleFirst ? try #require(model.grid(.a)?.bpm) : preview.bpm
    send(.moved, [point(1, 0.25)])
    #expect(abs((model.gridGestureDraft[.a]?.bpm ?? 0) - expectedBPM) < 0.001)
    send(.ended, [point(1, 0.25)], ending: [1])
    if !settleFirst {
        #expect(model.pendingMagneticGridFits[.a]?.request != first.request)
        #expect(first.task.isCancelled)
        #expect(model.playback.core.snapshot()?.a.grid == grid)
    }
    await model.flushWrites()
    #expect(abs((model.playback.core.snapshot()?.a.grid?.bpm ?? 0) - expectedBPM) < 0.001)
    #expect(model.gridGestureDraft[.a] == nil)
    await model.finishForShutdown()
}

@Test @MainActor func magneticGridPreparationYieldsWithoutHoldingDeckReadiness() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let gate = model.playback.core.performanceWorkGate
    gate.setProtected(true)
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    #expect(model.playbackSnapshot?.a.phase == .ready)
    #expect(!model.preparingTrack.contains(.a))
    #expect(model.preparedMagneticGridEvents[.a] == nil)
    let task = try #require(model.magneticGridPreparation[.a]?.task)
    gate.setProtected(false)
    await task.value
    #expect(model.preparedMagneticGridEvents[.a]?.load == model.loadIdentity(.a))
    await model.finishForShutdown()
}

@Test @MainActor func extraGridContactCannotCommitAnUnrelatedPhaseShift() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let grid = try #require(model.grid(.a))
    model.editing.insert(.a)
    model.viewport[.a] = 96000
    let session = WaveformGestureSession()
    let first = SurfacePoint(id: 1, x: 0.25, y: 0.5)
    let moved = SurfacePoint(id: 1, x: 0.3, y: 0.5)
    let second = SurfacePoint(id: 2, x: 0.75, y: 0.5)
    session.handle(.init(phase: .began, points: [first], ending: []), model: model, deck: .a, span: 96000)
    session.handle(.init(phase: .moved, points: [moved], ending: []), model: model, deck: .a, span: 96000)
    #expect(model.gridGestureDraft[.a] != nil)
    session.handle(.init(phase: .began, points: [moved, second], ending: []), model: model, deck: .a, span: 96000)
    session.handle(.init(phase: .moved, points: [moved, second], ending: []), model: model, deck: .a, span: 96000)
    session.handle(.init(phase: .ended, points: [moved, second], ending: [1, 2]), model: model, deck: .a, span: 96000)
    await model.flushWrites()
    #expect(model.gridGestureDraft[.a] == nil)
    #expect(model.grid(.a) == grid)
    #expect(model.viewport[.a] == 96000)
    model.editing.remove(.a)
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 100)
    model.refreshPlayback()
    let playing = try #require(model.playbackSnapshot?.a)
    model.previewing.insert(.a)
    model.viewport[.a] = 150000
    model.returnToPlayhead(deck: .a)
    #expect(!model.previewing.contains(.a))
    #expect(model.viewport[.a] == playing.sourceFrame)
    #expect(model.playbackSnapshot?.a.sourceFrame == playing.sourceFrame)
    #expect(model.playbackSnapshot?.a.phase == playing.phase)
    model.frozen.insert(.a)
    model.viewport[.a] = 0
    model.performance.slicerQuantize = false
    let slices = WaveformGestureSession()
    let span = track.analysis.sampleRate * 8
    let blank = SurfacePoint(id: 2, x: 0.05, y: 0.5)
    let valid = SurfacePoint(id: 1, x: 0.75, y: 0.5)
    slices.handle(.init(phase: .began, points: [blank], ending: []), model: model, deck: .a, span: span)
    slices.handle(.init(phase: .ended, points: [blank], ending: [2]), model: model, deck: .a, span: span)
    #expect(model.playbackSnapshot?.a.sourceFrame == playing.sourceFrame)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    slices.handle(.init(phase: .began, points: [valid], ending: []), model: model, deck: .a, span: span)
    let heldFrame = model.playbackSnapshot?.a.sourceFrame
    #expect(model.playbackSnapshot?.a.touchActive == true)
    slices.handle(.init(phase: .began, points: [valid, blank], ending: []), model: model, deck: .a, span: span)
    #expect(model.playbackSnapshot?.a.sourceFrame == heldFrame)
    slices.handle(.init(phase: .ended, points: [valid, blank], ending: [1]), model: model, deck: .a, span: span)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    slices.handle(.init(phase: .ended, points: [blank], ending: [2]), model: model, deck: .a, span: span)
    #expect(model.playbackSnapshot?.a.sourceFrame == heldFrame)
    await model.finishForShutdown()
}

@Test @MainActor func gridPinchFitsBeatSpacingAtTheFingerMidpointOnRelease() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.cancelMagneticGridPreparation(deck: .a)
    model.setSync(false, deck: .a)
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    let original = try #require(model.playback.core.snapshot().map(\.a))
    #expect(original.phase == .playing && !original.synced)
    let grid = try #require(model.grid(.a))
    model.editing.insert(.a)
    model.viewport[.a] = 96000
    let session = WaveformGestureSession()
    var span = 96000.0
    var zooms: [Double] = []
    func point(_ id: Int, _ x: Double) -> SurfacePoint { .init(id: id, x: x, y: 0.5) }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], _ ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a, span: span) {
            span = $0
            zooms.append($0)
        }
    }
    send(.began, [point(1, 0.25)])
    send(.moved, [point(1, 0.3)])
    #expect(model.gridGestureDraft[.a] != nil)
    send(.began, [point(1, 0.3), point(2, 0.75)])
    send(.moved, [point(2, 0.75), point(1, 0.3)])
    #expect(zooms.isEmpty && model.gridGestureDraft[.a] == nil && model.viewport[.a] == 96000)
    send(.moved, [point(2, 0.825), point(1, 0.225)])
    #expect(abs(span - 72000) < 0.000001)
    #expect(abs((model.viewport[.a] ?? 0) - 96600) < 0.000001)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    #expect(abs((model.gridInspectionTiming(.a)?.fixed.bpm ?? 0) - grid.bpm * 4 / 3) < 0.000001)
    let count = zooms.count
    send(.ended, [point(1, 0.225), point(2, 0.825)], [2])
    let released = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(released.bpm > grid.bpm)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == original.sourceFrame)
    send(.ended, [point(1, 0.225)], [1])
    #expect(zooms.count == count && model.playback.core.snapshot()?.a.grid == released)
    // A third contact ends zoom ownership until every contact has lifted.
    send(.began, [point(3, 0.25), point(4, 0.75)])
    send(.began, [point(3, 0.25), point(4, 0.75), point(5, 0.5)])
    send(.ended, [point(3, 0.25), point(4, 0.75), point(5, 0.5)], [5])
    send(.moved, [point(3, 0.1), point(4, 0.9)])
    send(.ended, [point(3, 0.1), point(4, 0.9)], [3, 4])
    #expect(zooms.count == count)
    send(.began, [point(6, 0.25), point(7, 0.75)])
    send(.moved, [point(6, 0.1), point(7, 0.9)])
    #expect(span < 72000)
    send(.cancelled, [point(6, 0.1), point(7, 0.9)], [6, 7])
    #expect(abs(span - 72000) < 0.000001 && model.grid(.a) == released)
    send(.began, [point(8, 0.25), point(9, 0.75)])
    let beforeModeChange = zooms.count
    model.editing.remove(.a)
    send(.moved, [point(8, 0.1), point(9, 0.9)])
    send(.ended, [point(8, 0.1), point(9, 0.9)], [8, 9])
    #expect(zooms.count == beforeModeChange)

    // A view left wider than the track can still receive a stationary pinch.
    model.editing.insert(.a)
    span = Double(track.analysis.frameCount) + 1000
    let stationary = [point(10, 0.25), point(11, 0.75)]
    send(.began, stationary)
    send(.ended, stationary, [10, 11])
    #expect(zooms.count == beforeModeChange)
    await model.flushWrites()
    #expect(model.grid(.a) == released)
    #expect(model.library.track(id: track.id)?.grid == released)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == original.sourceFrame)
    await model.finishForShutdown()
}

@Test(arguments: [
    (1.5, [0.11, 0.82], [0.35, 0.4], 50_725_000.0, 112_500.0, 40.0),
    (6.0, [0.45, 0.55], [0.01, 0.98], 40_072_000.0, 18_000.0, 250.0),
]) @MainActor
func fixedGridPinchKeepsTheArchivedLimitsAtEachStartingZoom(
    seconds: Double, first: [Double], last: [Double], centerTicks: Double, step: Double, bpm: Double
) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    let cue = 12_000.25
    model.jump(cue, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    model.gridInspectionZoom[.a] = seconds
    model.viewport[.a] = 4.000000025 * grid.sampleRate
    let width = 800.0
    var span = seconds * grid.sampleRate
    let session = WaveformGestureSession()
    func send(_ phase: SurfaceEvent.Phase, _ positions: [Double], ending: Set<Int> = []) {
        let points = positions.enumerated().map { SurfacePoint(id: $0.offset + 1, x: $0.element, y: 0.5) }
        session.handle(.init(phase: phase, points: points, ending: ending, referenceWidth: width),
            model: model, deck: .a, span: span) { span = $0 }
    }
    send(.began, first)
    send(.moved, last)
    let expectedSpan = step * width / 10_000_000 * grid.sampleRate
    let expectedCenter = centerTicks / 10_000_000 * grid.sampleRate
    #expect(abs(span - expectedSpan) < 0.000001)
    #expect(abs((model.viewport[.a] ?? 0) - expectedCenter) < 0.000001)
    #expect(model.gridGestureDraft[.a]?.bpm == bpm)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    send(.ended, [0.25, 0.75], ending: [2])
    #expect(abs(span - expectedSpan) < 0.000001)
    #expect(abs((model.viewport[.a] ?? 0) - expectedCenter) < 0.000001)
    #expect(model.pendingMagneticGridFits[.a] != nil)
    await model.flushWrites()
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    send(.ended, [0.25], ending: [1])
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true]) @MainActor
func fixedGridPinchKeepsTheFirstContactAndTheDisplayedViewport(mirrored: Bool, liftFirst: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    let cue = 12_000.25
    model.jump(cue, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    model.viewport[.a] = 9.000000025 * grid.sampleRate
    var span = model.waveformZoomSeconds(deck: .a) * grid.sampleRate
    let width = 800.0
    let session = WaveformGestureSession()
    func point(_ id: Int, _ coordinate: Double) -> SurfacePoint {
        SurfacePoint(id: id, x: mirrored ? 1 - coordinate : coordinate, y: 0.5)
    }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending, referenceWidth: width),
            model: model, deck: .a, span: span) { span = $0 }
    }
    let advanced = point(1, 0.3971)
    let second = point(2, 0.7)
    send(.began, [point(1, 0.2475)])
    send(.moved, [advanced])
    let displayed = try #require(model.viewport[.a])
    send(.began, [advanced, second])
    send(.moved, [advanced, second])
    #expect(model.viewport[.a] == displayed)
    #expect(model.playback.core.snapshot()?.a.grid == grid)

    let pinched = [point(1, 0.3471), point(2, 0.77)]
    send(.moved, pinched)
    let expectedCenter = (mirrored ? 94_289_575.0 : 85_710_425.0) / 10_000_000 * grid.sampleRate
    let expectedSpan = 26_859.0 * width / 10_000_000 * grid.sampleRate
    #expect(abs((model.viewport[.a] ?? 0) - expectedCenter) < 0.000001)
    #expect(abs(span - expectedSpan) < 0.000001)
    #expect(model.gridGestureDraft[.a]?.bpm == 167.54161071777344)
    let lifting = liftFirst ? pinched[0] : pinched[1]
    let survivor = liftFirst ? pinched[1] : pinched[0]
    send(.ended, pinched, ending: [lifting.id])
    #expect(model.pendingMagneticGridFits[.a] != nil)
    #expect(abs((model.viewport[.a] ?? 0) - expectedCenter) < 0.000001)
    await model.flushWrites()
    let fitted = model.playback.core.snapshot()?.a.grid
    send(.cancelled, [survivor], ending: [survivor.id])
    #expect(model.playback.core.snapshot()?.a.grid == fitted)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    await model.finishForShutdown()
}

@Test(arguments: [(false, false, 357_140.0), (false, true, 142_855.0),
                  (true, false, 0.0), (true, true, -178_570.0)], [false, true]) @MainActor
func fixedGridPinchSurvivorAppliesTheArchivedPhaseAfterThePinchFit(
    scenario: (liftFirst: Bool, moves: Bool, ticks: Double), settleFirst: Bool
) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    let cue = 12_000.25
    model.jump(cue, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    model.viewport[.a] = 9.000000025 * grid.sampleRate
    var span = model.waveformZoomSeconds(deck: .a) * grid.sampleRate
    let width = 800.0
    let session = WaveformGestureSession()
    func point(_ id: Int, _ x: Double) -> SurfacePoint { .init(id: id, x: x, y: 0.5) }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending, referenceWidth: width),
            model: model, deck: .a, span: span) { span = $0 }
    }
    let pinched = [point(1, 0.2375), point(2, 0.7625)]
    send(.began, [point(1, 0.25), point(2, 0.75)])
    send(.moved, pinched)
    send(.ended, pinched, ending: [scenario.liftFirst ? 1 : 2])
    let pinchFit = try #require(model.pendingMagneticGridFits[.a])
    let guide = GridWaveformCoordinates.pinchGuide(centerTicks: 90_000_000, width: width, step: 35_714)
    let base = try #require(PreparedMagneticGridEvents.fitWithoutEvents(guide: guide, preview: pinchFit.preview, saved: grid))
    let edit = FixedGridOriginEdit.phaseDrag(ticks: scenario.ticks)
    if settleFirst { await pinchFit.task.value }
    let survivor = scenario.liftFirst ? pinched[1] : pinched[0]
    let end = point(survivor.id, survivor.x + 5.9 / width)
    if scenario.moves { send(.moved, [end]) }
    send(.ended, [end], ending: [survivor.id])
    if !settleFirst {
        #expect(model.pendingMagneticGridFits[.a]?.request == pinchFit.request)
        let releases = model.pendingMagneticGridFits[.a]?.followUps ?? []
        #expect(releases.count == (scenario.ticks == 0 ? 0 : 1))
        if case let .release(interval, _, _) = releases.first { #expect(interval == scenario.ticks) }
    }
    await model.flushWrites()
    let expected = edit.applying(to: base)
    #expect(model.playback.core.snapshot()?.a.grid == expected)
    #expect(model.library.track(id: track.id)?.grid == expected)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func fixedGridPinchSurvivorCanUseTheMagneticRouteAtFinalLift(settleFirst: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    let cue = 12_000.25
    model.jump(cue, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    model.viewport[.a] = 9.000000025 * grid.sampleRate
    let span = model.waveformZoomSeconds(deck: .a) * grid.sampleRate
    let session = WaveformGestureSession()
    func point(_ id: Int, _ x: Double) -> SurfacePoint { .init(id: id, x: x, y: 0.5) }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending, referenceWidth: 800),
            model: model, deck: .a, span: span)
    }
    let pinched = [point(1, 0.17), point(2, 0.83)]
    send(.began, [point(1, 0.25), point(2, 0.75)])
    send(.moved, pinched)
    send(.ended, pinched, ending: [2])
    let pinch = try #require(model.pendingMagneticGridFits[.a])
    if settleFirst { await pinch.task.value }
    send(.ended, [pinched[0]], ending: [1])
    let continuation = try #require(model.pendingMagneticGridFits[.a])
    #expect((continuation.request != pinch.request) == settleFirst)
    #expect(continuation.followUps.count == (settleFirst ? 0 : 1))
    await model.flushWrites()
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    await model.finishForShutdown()
}

@Test @MainActor func pendingPhaseReleaseUsesTheFirstFitsTempo() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try await prepareMagneticContact(model: model, track: track)
    model.toggleGridEditing(deck: .a)
    let first = MagneticGridGuide(leftTicks: 0, rightTicks: 16_666_666, edit: .tempoFit)
    let started = model.startPreparedMagneticGridFit(deck: .a, guide: first, preview: grid, saved: grid, edit: .tempoFit)
    try #require(started)
    model.pendingMagneticGridFits[.a]?.followUps.append(.release(interval: -700_000, leftTicks: 60_000_000, preview: nil))
    model.applyFixedGridOriginEdit(.waveform(1), deck: .a)
    await model.flushWrites()
    let saved = try #require(model.grid(.a))
    #expect(saved.bpm == 144)
    let archive = try BeatGrid(bpm: 144, anchorFrame: 36_750, sampleRate: grid.sampleRate)
    let expected = FixedGridOriginEdit.waveform(1).applying(to: archive)
    let bars = saved.beat(atFrame: expected.anchorFrame) / 4
    #expect(abs(bars - bars.rounded()) < 0.00005)
    await model.finishForShutdown()
}

@Test @MainActor func gridEditsTakeEffectBeforeDoneWithoutSeeking() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.jump(12_000, deck: .a, quantized: false)
    let before = try #require(model.playback.core.snapshot()?.a)
    let grid = try #require(before.grid)
    model.toggleGridEditing(deck: .a)
    let session = WaveformGestureSession()
    let began = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    let moved = SurfacePoint(id: 1, x: 0.515625, y: 0.5)
    session.handle(.init(phase: .began, points: [began], ending: []), model: model, deck: .a, span: 64_000)
    session.handle(.init(phase: .moved, points: [moved], ending: []), model: model, deck: .a, span: 64_000)
    #expect(model.playback.core.snapshot()?.a.grid == grid)
    session.handle(.init(phase: .ended, points: [moved], ending: [1]), model: model, deck: .a, span: 64_000)
    let shifted = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(shifted.anchorFrame == grid.anchorFrame - 1000)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == before.sourceFrame)
    let downbeat = (grid.downbeatOffset + 1) % 4
    model.chooseGridDownbeat(beat: downbeat + 4, deck: .a)
    let numbered = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(numbered.anchorFrame == shifted.anchorFrame + shifted.framesPerBeat)
    #expect(numbered.downbeatOffset == shifted.downbeatOffset)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == before.sourceFrame)
    #expect(model.editing.contains(.a))
    await model.flushWrites()
    model.toggleGridEditing(deck: .a)
    #expect(model.library.track(id: track.id)?.grid == numbered)
    await model.finishForShutdown()
}

@Test func gridZoomUsesTheExistingStripeScaleBounds() {
    #expect(WaveformZoom.frames(1, sampleRate: 48000, frameCount: 240 * 48000) == 48_000)
    #expect(WaveformZoom.frames(999 * 48000, sampleRate: 48000, frameCount: 240 * 48000) == 240 * 48_000)
    #expect(WaveformZoom.frames(96_000, sampleRate: 44100, frameCount: 705_600) == 96_000)
    #expect(WaveformZoom.frames(1, sampleRate: 48000, frameCount: 24000) == 24_000)
}

@Test @MainActor func deckZoomResetsOnSameTrackReloadAndKeepsTheOtherDecksZoom() async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let fixtures = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.importFiles(["clock-a-120.wav", "clock-b-128.wav"].map { fixtures.appendingPathComponent($0) })
    let tracks = model.library.tracks.sorted { ($0.bpm ?? 0) < ($1.bpm ?? 0) }
    let a = try #require(tracks.first)
    let b = try #require(tracks.last)
    try #require(a.bpm != b.bpm)
    model.load(trackID: a.id, deck: .a)
    model.load(trackID: b.id, deck: .b)
    await model.flushWrites()

    #expect(model.waveformZoomSeconds(deck: .a) == 2.5)
    #expect(model.waveformZoomSeconds(deck: .b) == 2.5)
    let original = try #require(model.loadIdentity(.a))
    model.setWaveformZoomSeconds(4, deck: .a, loadID: original)
    model.setWaveformZoomSeconds(6, deck: .b, loadID: model.loadIdentity(.b))
    #expect(model.waveformZoomSeconds(deck: .a) == 4)

    model.load(trackID: a.id, deck: .a)
    #expect(model.waveformZoomSeconds(deck: .a) == 2.5)
    await model.flushWrites()
    #expect(model.loaded[.a] == a.id)
    #expect(model.loadIdentity(.a) != original)
    model.setWaveformZoomSeconds(4, deck: .a, loadID: original)
    #expect(model.waveformZoomSeconds(deck: .a) == 2.5)
    #expect(model.waveformZoomSeconds(deck: .b) == 6)
    await model.finishForShutdown()
}

@Test @MainActor func beatFixFitsTheCurrentBarWithoutSeekingAndRestoresPerformanceZoom() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.jump(12_000, deck: .a, quantized: false)
    let before = try #require(model.playbackSnapshot?.a.sourceFrame)
    let grid = try #require(model.grid(.a))
    let load = try #require(model.loadIdentity(.a))
    model.setWaveformZoomSeconds(4, deck: .a, loadID: load)
    model.pressPlay(deck: .a, vinylStop: false)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    let playing = try #require(model.playbackSnapshot?.a)
    #expect(playing.phase == .playing)
    let source = try #require(model.viewport[.a])
    let beatOne = Double(grid.downbeatOffset)
    let bar = beatOne + 4 * floor((grid.beat(atFrame: source) - beatOne) / 4)
    let target = grid.frame(atBeat: bar + 2 + 1.0 / 156)
    model.toggleGridEditing(deck: .a)
    #expect(abs((model.viewport[.a] ?? .infinity) - target) < 0.000001)
    #expect(model.waveformZoomSeconds(deck: .a) == 6 * 60 / grid.bpm)
    #expect(model.playbackSnapshot?.a.sourceFrame == playing.sourceFrame)
    for _ in 0..<3 {
        _ = model.playback.core.renderOffline(frames: 512)
        model.refreshPlayback()
        #expect(abs((model.viewport[.a] ?? .infinity) - target) < 0.000001)
    }
    #expect(model.playbackSnapshot?.a.sourceFrame != before)
    model.viewport[.a] = 9876
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(model.viewport[.a] == 9876)
    let beforeDone = try #require(model.playbackSnapshot?.a)
    #expect(beforeDone.phase == .playing)
    model.setWaveformZoomSeconds(3.25, deck: .a, loadID: load)
    #expect(model.waveformZoomSeconds(deck: .a) == 3.25)
    model.toggleGridEditing(deck: .a)
    #expect(model.waveformZoomSeconds(deck: .a) == 4)
    #expect(model.playbackSnapshot?.a.phase == .playing)
    #expect(model.playbackSnapshot?.a.sourceFrame == beforeDone.sourceFrame)
    #expect(model.viewport[.a] == beforeDone.sourceFrame)
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.phase == .playing)
    #expect(model.viewport[.a] == model.playbackSnapshot?.a.sourceFrame)
    await model.finishForShutdown()
}

@Test(arguments: [
    (source: 0.0, expectedStart: -62_400.0), (source: 33_599.75, expectedStart: -62_400.0),
    (source: 33_600.0, expectedStart: 33_600.0), (source: 129_599.75, expectedStart: 33_600.0),
    (source: 129_600.0, expectedStart: 129_600.0), (source: 176_999.75, expectedStart: 129_600.0),
]) func fixedGridInspectionFitsBeforeAndAfterFileEdges(source: Double, expectedStart: Double) throws {
    let grid = try BeatGrid(bpm: 120, anchorFrame: 33_600, sampleRate: 48_000)
    let inspection = GridInspectionViewport.start(
        current: source, playhead: nil, timing: BeatTiming(fixed: grid), frameCount: 177_000)
    let leftLine = inspection.center + (155.0 / 936 - 0.5) * 6 * grid.framesPerBeat
    let rightLine = inspection.center + (779.0 / 936 - 0.5) * 6 * grid.framesPerBeat
    #expect(inspection.previous == source)
    #expect(abs(leftLine - expectedStart) < 0.000001)
    #expect(abs(rightLine - (expectedStart + 4 * grid.framesPerBeat)) < 0.000001)
}

@Test func gridInspectionPinsCurrentViewportWhenNoBeatOneCanBeFound() throws {
    let noGrid = GridInspectionViewport.start(current: 5000, playhead: 6000, timing: nil, frameCount: 99_000)
    #expect(noGrid.previous == 5000 && noGrid.center == 5000)
    let fixed = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000, downbeatOffset: 1)
    let short = GridInspectionViewport.start(
        current: .nan, playhead: 4000, timing: BeatTiming(fixed: fixed), frameCount: 20_000)
    #expect(short.previous == 4000 && short.center == 4000)
    let missing = GridInspectionViewport.start(current: nil, playhead: .infinity, timing: nil, frameCount: 0)
    #expect(missing.previous == 0 && missing.center == 0)
}

@Test func gridDragKeepsPhaseMovementAfterReachingFileStart() throws {
    let grid = try BeatGrid(bpm: 120, anchorFrame: 1200, sampleRate: 8000)
    let drag = GridDrag(grid: grid, viewportFrame: 1200, framesPerPoint: 8000)
    let atStart = try drag.inspectionPreview(translationPoints: 0.15, lastFrame: 32_000)
    let earlier = try drag.inspectionPreview(translationPoints: 0.30, lastFrame: 32_000)
    #expect(atStart.viewportFrame == 0 && earlier.viewportFrame == 0)
    #expect(atStart.grid.anchorFrame == 0)
    #expect(earlier.grid.anchorFrame == -1200)
    #expect(earlier.grid.frame(atBeat: 1) == 2800)
}

@Test func shiftedFlexDraftDerivesInFileEndpointsAndRetainsUnevenSpacing() throws {
    let map = BeatGridMap(
        anchors: [
            .init(beat: 0, frame: 1100), .init(beat: 2, frame: 8700),
            .init(beat: 4, frame: 17200), .init(beat: 8, frame: 33100)
        ], sampleRate: 8000)
    let shifted = try map.transforming(tempoFactor: 1, frameOffset: -2000, frameCount: 34_000)
    #expect(shifted.anchors.first?.frame == 0)
    #expect(shifted.frame(atBeat: 2) == map.frame(atBeat: 2) - 2000)
    #expect(shifted.frame(atBeat: 4) - shifted.frame(atBeat: 2)
        == map.frame(atBeat: 4) - map.frame(atBeat: 2))
    #expect(map.anchors.first?.frame == 1100)
}
