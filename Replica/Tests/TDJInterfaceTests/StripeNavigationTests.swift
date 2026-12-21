import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@Test(.timeLimit(.minutes(1)), arguments: [false, true], [false, true]) @MainActor
func coldStripeJumpCannotMoveTheCueAfterTrackEnd(waitsForBar: Bool, fullQueue: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = model.playback
    let core = playback.core
    let rate = track.analysis.sampleRate
    let end = Double(track.analysis.frameCount)
    let start = end - 64 * rate / core.sampleRate
    model.loadPreparedTrack(trackID: track.id, deck: .a, sourceURL: nil, nativeMetadata: nil,
                            nativeLoadOwner: nil, sourceFrame: start)
    await model.playbackLoads?.value
    let peer = try PCMAsset(
        interleavedStereo: Array(repeating: [Float(0.2), 0], count: 4096).flatMap { $0 },
        sampleRate: core.sampleRate)
    let peerID = try core.load(peer, deck: .b, grid: nil, synced: false, keylock: false)
    try core.play(deck: .b, generation: peerID)
    try core.setMixer(.crossfader, value: 1)
    try core.setMixer(.cueBlend, value: 0)
    try core.setMixer(.cue, value: 1, deck: .a)
    _ = core.renderBusesOffline(frames: 512)
    let peerOnly = core.renderBusesOffline(frames: 128)
    try #require(peerOnly.left.allSatisfy { $0 > 0 })
    model.beatLockEnabled = false
    model.performance.quantize = waitsForBar ? 4 : 1
    try playback.play(.a)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    try #require(model.playbackSnapshot?.a.phase == .playing && model.playbackSnapshot?.a.sourceFrame == start)
    releaseStripePreview(model)

    var endedBeforeSubmission = false
    playback.sourcePreparedCheckpoint = { [weak playback] control in
        guard case .stripePreviewJump(_, .a, _, _, _) = control, let playback else { return }
        playback.sourcePreparedCheckpoint = nil
        let throughEnd = core.renderBusesOffline(frames: 128)
        #expect(throughEnd.left == peerOnly.left && throughEnd.right == peerOnly.right)
        endedBeforeSubmission = core.snapshot()?.a.phase == .ended
        if fullQueue {
            do {
                for _ in 0..<127 { try core.setMixer(.high, value: 1) }
                #expect(throws: TransportError.queueFull) { try core.setMixer(.high, value: 1) }
            } catch { Issue.record(error) }
        }
    }
    let detail = WaveformGestureSession()
    let tap = SurfacePoint(id: 2, x: 0.61, y: 0.5)
    detail.handle(.init(phase: .began, points: [tap], ending: []), model: model, deck: .a, span: 2 * rate)
    #expect(model.previewing.contains(.a) && playback.hasPendingJump(.a))
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    try #require(endedBeforeSubmission)
    let after = try #require(model.playbackSnapshot)
    #expect(after.a.phase == .ended && after.a.sourceFrame == end && !after.a.jumpPending)
    #expect(model.viewport[.a] == end && !model.previewing.contains(.a))
    let next = core.renderBusesOffline(frames: 128)
    #expect(next.left == peerOnly.left && next.right == peerOnly.right)
    #expect(next.cueLeft.allSatisfy { $0 == 0 } && next.cueRight.allSatisfy { $0 == 0 })
    await model.finishForShutdown()
}

@Test(.timeLimit(.minutes(1)), arguments: [64, 512]) @MainActor
func coldStripeJumpKeepsItsRequestedBar(preparationDelay: Int) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = model.playback
    let core = playback.core
    let sourceRate = track.analysis.sampleRate
    let firstBar = 8 * sourceRate
    model.loadPreparedTrack(trackID: track.id, deck: .a, sourceURL: nil, nativeMetadata: nil,
                            nativeLoadOwner: nil, sourceFrame: firstBar)
    await model.playbackLoads?.value
    try playback.setSync(true, deck: .a)
    try playback.play(.a)
    await playback.flushSourcePreparations()
    let start = try #require(core.snapshot())
    try #require(start.a.phase == .playing && start.a.synced)

    let pcm = [Float(0.2), Float(0.1)]
    let peer = try PCMAsset(interleavedStereo: Array(repeating: pcm, count: 3 * Int(core.sampleRate)).flatMap { $0 },
                            sampleRate: core.sampleRate)
    let generation = try core.load(peer, deck: .b, grid: nil, synced: false, keylock: false)
    try core.play(deck: .b, generation: generation)
    try core.setMixer(.crossfader, value: 1)
    renderStripeFrames(2 * Int(core.sampleRate) - 256, model: model)
    let peerOutput = core.renderBusesOffline(frames: 128)
    try #require(peerOutput.left.allSatisfy { $0 > 0 } && peerOutput.right.allSatisfy { $0 > 0 })
    let before = try #require(core.snapshot())
    let bar = start.masterBeat + 4
    try #require(before.masterBeat < bar && bar - before.masterBeat < 0.01)

    var checkedPreparation = false
    playback.sourcePreparedCheckpoint = { [weak playback] control in
        guard case .stripePreviewJump(_, .a, _, _, _) = control, let playback else { return }
        playback.sourcePreparedCheckpoint = nil
        let held = core.renderBusesOffline(frames: preparationDelay)
        #expect(held.left.allSatisfy { $0 == peerOutput.left.last })
        #expect(held.right.allSatisfy { $0 == peerOutput.right.last })
        let prepared = core.snapshot()
        #expect(prepared?.a.jumpPending == false && prepared?.a.phase == .playing)
        #expect(((prepared?.masterBeat ?? 0) > bar) == (preparationDelay == 512))
        checkedPreparation = true
    }
    let destination = 2 * sourceRate
    try playback.performStripePreviewJump(to: destination, deck: .a, barQuantized: true)
    await playback.flushSourcePreparations()
    try #require(checkedPreparation)
    let after = try #require(core.snapshot())
    #expect(after.a.synced && after.a.phase == .playing)
    #expect(after.b.sourceFrame == before.b.sourceFrame + Double(preparationDelay))
    if preparationDelay == 64 {
        #expect(after.a.jumpPending && after.a.pendingJumpBeat == bar && after.a.pendingJumpFrame == destination)
        _ = core.renderOffline(frames: 128)
        let landed = try #require(core.snapshot())
        #expect(!landed.a.jumpPending && landed.a.sourceFrame > destination && landed.a.sourceFrame < destination + 128)
    } else {
        #expect(!after.a.jumpPending && after.a.sourceFrame == destination)
    }
    await model.finishForShutdown()
}

@Test(.serialized, .timeLimit(.minutes(1)), arguments: [
    (44_100.0, false, 512, false), (44_100.0, true, 512, false), (48_000.0, true, 512, false),
    (44_100.0, true, 128, false), (48_000.0, true, 32, false), (44_100.0, true, 512, true),
]) @MainActor
func stripeJumpFadesBeforeTheBarWithoutMovingItsPlayhead(
    scenario: (outputRate: Double, streamed: Bool, remaining: Int, cancel: Bool)
) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true, outputRate: scenario.outputRate)
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = model.playback
    let core = playback.core
    let rate = track.analysis.sampleRate
    let frames = Int(track.analysis.frameCount)
    // Separate the outgoing and incoming signals by channel.
    let samples = (0..<frames).flatMap { frame -> [Float] in
        frame < Int(4 * rate) ? [0, 0.25] : [0.25, 0]
    }
    let asset: PCMAsset
    if scenario.streamed {
        let file = root.appendingPathComponent("stripe-fade.pcm")
        try samples.withUnsafeBytes { try Data($0).write(to: file) }
        asset = try PCMAsset(streamedFile: file, frames: UInt64(frames), sampleRate: rate,
                             outputSampleRate: scenario.outputRate, maximumOutputFrames: 512, compactPool: true)
    } else {
        asset = try PCMAsset(interleavedStereo: samples, sampleRate: rate)
    }
    let peer = try PCMAsset(interleavedStereo: Array(repeating: [Float(0.125), 0],
        count: 3 * Int(scenario.outputRate)).flatMap { $0 }, sampleRate: scenario.outputRate)
    let peerID = try core.load(peer, deck: .b, grid: nil, synced: false, keylock: false)
    try core.play(deck: .b, generation: peerID)
    try core.setMixer(.cueBlend, value: 0)
    try core.setMixer(.cue, value: 1, deck: .b)
    playback.setBeatLockEnabled(false)
    let initial = try #require(core.snapshot())
    let bar = initial.masterBeat + 4
    renderStripeFrames(Int(scenario.outputRate) * 2 - 1024, model: model)
    try await playback.load(track: track, store: model.store, deck: .a, preparedAsset: asset,
                            sourceFrame: 8 * rate, recalledKeylock: false)
    try playback.play(.a)
    await playback.flushSourcePreparations()
    let steady = core.renderBusesOffline(frames: 512)
    let peerLevel = try #require(steady.cueLeft.last)
    let outgoingLevel = try #require(steady.left.last)
    try #require(peerLevel > 0 && outgoingLevel > 0 && steady.right.last == 0)
    let before = try #require(core.snapshot())
    try #require(before.a.phase == .playing && before.a.synced && !before.a.keylock)
    try #require(abs((bar - before.masterBeat) * scenario.outputRate / 2 - 512) < 0.001)

    if scenario.remaining < 512 {
        playback.sourcePreparedCheckpoint = { [weak playback] control in
            guard case .stripePreviewJump(_, .a, _, _, _) = control, let playback else { return }
            playback.sourcePreparedCheckpoint = nil
            let waiting = core.renderBusesOffline(frames: 512 - scenario.remaining)
            #expect(waiting.right.allSatisfy { $0 == 0 })
            #expect(waiting.cueLeft.allSatisfy { $0 == peerLevel })
        }
    }
    let destination = 2 * rate
    try playback.performStripePreviewJump(to: destination, deck: .a, barQuantized: true)
    await playback.flushSourcePreparations()
    let queued = try #require(core.snapshot())
    try #require(queued.a.jumpPending && queued.a.pendingJumpFrame == destination && queued.a.pendingJumpBeat == bar)
    try #require(abs((bar - queued.masterBeat) * scenario.outputRate / 2 - Double(scenario.remaining)) < 0.001)
    let beforeBar = core.renderBusesOffline(frames: scenario.remaining - (scenario.cancel ? 128 : 0))
    #expect(beforeBar.cueLeft.allSatisfy { $0 == peerLevel })
    #expect(zip(beforeBar.left, beforeBar.right).allSatisfy { $0 + $1 > 0.99 * outgoingLevel })
    #expect(beforeBar.right.contains { $0 > 0 } == (scenario.remaining >= 128))
    let atBar = try #require(core.snapshot())
    #expect(atBar.a.jumpPending && atBar.a.sourceFrame > 8 * rate)

    if scenario.cancel {
        try playback.play(.a)
        await playback.flushSourcePreparations()
        _ = core.renderBusesOffline(frames: 256)
        let cancelled = try #require(core.snapshot())
        #expect(!cancelled.a.jumpPending && cancelled.a.phase == .paused && cancelled.a.sourceFrame == atBar.a.sourceFrame)
    } else {
        let landing = core.renderBusesOffline(frames: 1)
        let landed = try #require(core.snapshot())
        #expect(!landed.a.jumpPending && abs(landed.a.sourceFrame - destination - rate / scenario.outputRate) < 0.001)
        #expect(landing.cueLeft == [peerLevel])
    }
    await model.finishForShutdown()
}

@Test @MainActor func stoppedWaveformTapIgnoresFingerJitterAndCommitsAtRelease() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.previewing.insert(.a)
    model.viewport[.a] = track.analysis.sampleRate * 6
    let session = WaveformGestureSession()
    let first = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    let jitter = SurfacePoint(id: 1, x: 0.501, y: 0.5)
    let span = track.analysis.sampleRate * 2
    session.handle(.init(phase: .began, points: [first], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .moved, points: [jitter], ending: []), model: model, deck: .a, span: span)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.sourceFrame == 0)
    session.handle(.init(phase: .ended, points: [jitter], ending: [1]), model: model, deck: .a, span: span)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(abs(try #require(model.playbackSnapshot?.a.sourceFrame) - (track.analysis.sampleRate * 6 + 0.001 * span)) < 0.0001)
    #expect(model.playbackSnapshot?.a.synced == true)
    #expect(!model.previewing.contains(.a))
    await model.finishForShutdown()
}

@Test @MainActor func stripeDragRetainsGrabOffsetAndNeverMovesAudio() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    try model.playback.play(.a)
    model.refreshPlayback()
    let frames = Double(track.analysis.frameCount)
    model.viewport[.a] = frames * 0.5
    model.previewing.insert(.a)
    let before = model.playback.core.snapshot()
    let session = StripeGestureSession()
    func send(_ phase: SurfaceEvent.Phase, _ x: Double, ending: Bool = false) {
        session.handle(
            .init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)], ending: ending ? [1] : []),
            model: model, deck: .a, visibleSeconds: track.analysis.duration * 0.2, width: 400, height: 40) { _ in }
    }
    send(.began, 0.58)
    #expect(model.viewport[.a] == frames * 0.5)
    send(.moved, 0.68)
    #expect(!model.canReturnFromStripePreview(.a))
    #expect(abs(try #require(model.viewport[.a]) - frames * 0.6) < 0.001)
    send(.ended, 0.68, ending: true)
    model.refreshPlayback()
    #expect(model.canReturnFromStripePreview(.a))
    #expect(model.previewing.contains(.a))
    #expect(model.playback.core.snapshot() == before)
    send(.began, 1.5)
    send(.ended, 1.5, ending: true)
    #expect(model.viewport[.a] == frames - 1)
    #expect(model.playback.core.snapshot() == before)
    model.returnToPlayhead(deck: .a)
    #expect(model.viewport[.a] == 0 && !model.previewing.contains(.a))
    #expect(!model.canReturnFromStripePreview(.a))
    await model.finishForShutdown()
}

@Test(arguments: [1, 2], [true, false]) @MainActor
func stripePinchKeepsTheCentreAndHandsOffEitherFinger(lifted: Int, playing: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    if playing { try model.playback.play(.a) }
    model.refreshPlayback()
    let centre = Double(track.analysis.frameCount) * 0.42
    model.viewport[.a] = centre
    let before = try #require(model.playback.core.snapshot())
    let session = StripeGestureSession()
    var seconds = 4.0
    func point(_ id: Int, _ x: Double, _ y: Double = 0.5) -> SurfacePoint { .init(id: id, x: x, y: y) }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], _ ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a,
                       visibleSeconds: seconds, width: 400, height: 40) { seconds = $0 }
    }

    send(.began, [point(1, 0.30), point(2, 0.50)])
    send(.moved, [point(2, 0.76), point(1, 0.36)])
    #expect(abs(seconds - 2) < 0.0001)
    #expect(model.viewport[.a] == centre)
    let survivor = lifted == 1 ? point(2, 0.76) : point(1, 0.36)
    send(.ended, [point(lifted, 0.95), survivor], [lifted])
    #expect(abs(seconds - 2) < 0.0001)
    #expect(model.viewport[.a] == centre && model.previewing.contains(.a))
    #expect(!model.canReturnFromStripePreview(.a))

    send(.moved, [point(survivor.id, survivor.x + 0.01, 0.8)])
    #expect(model.viewport[.a] == centre)
    send(.moved, [point(survivor.id, survivor.x + 0.10)])
    let expected = centre + 0.20 * 2 * track.analysis.sampleRate
    #expect(abs(try #require(model.viewport[.a]) - expected) < 0.001)
    send(.ended, [point(survivor.id, survivor.x + 0.13)], [survivor.id])
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(abs(try #require(model.viewport[.a]) - expected) < 0.001)
    #expect(model.canReturnFromStripePreview(.a))
    #expect(model.playback.core.snapshot() == before)
    await model.finishForShutdown()
}

@Test @MainActor func stripePinchEndsTogetherAndCancellationRestoresFollowing() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let initial = model.viewport[.a]
    let session = StripeGestureSession()
    var seconds = 4.0
    func point(_ id: Int, _ x: Double) -> SurfacePoint { .init(id: id, x: x, y: 0.5) }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], _ ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a,
                       visibleSeconds: seconds, width: 400, height: 40) { seconds = $0 }
    }

    send(.began, [point(1, 0.25), point(2, 0.75)])
    send(.moved, [point(2, 1), point(1, 0)])
    #expect(seconds == 2)
    send(.ended, [point(1, 0.25), point(2, 0.75)], [1, 2])
    #expect(seconds == 2)
    #expect(model.viewport[.a] == initial && !model.previewing.contains(.a))

    seconds = track.analysis.duration * 2
    send(.began, [point(1, 0.25), point(2, 0.75)])
    #expect(seconds == track.analysis.duration)
    send(.ended, [point(1, 0.25), point(2, 0.75)], [1])
    send(.ended, [point(2, 0.8)], [2])
    #expect(model.viewport[.a] == initial && !model.previewing.contains(.a))

    send(.began, [point(3, 0.5)])
    send(.moved, [point(3, 0.6)])
    #expect(try #require(model.viewport[.a]) > 0)
    send(.began, [point(3, 0.6), point(4, 0.9)])
    #expect(model.displayedStripePlayhead(.a) == nil)
    send(.ended, [point(3, 0.6), point(4, 0.9)], [4])
    send(.moved, [point(3, 0.8)])
    send(.cancelled, [point(3, 0.8)], [3])
    #expect(model.viewport[.a] == initial && !model.previewing.contains(.a))
    #expect(!model.canReturnFromStripePreview(.a))
    #expect(model.playbackSnapshot?.a.sourceFrame == 0)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true]) @MainActor
func pendingMusicOverviewRejectsOutgoingTouches(held: Bool, moved: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let session = StripeGestureSession()
    func send(_ phase: SurfaceEvent.Phase, _ x: Double) {
        let point = SurfacePoint(id: 1, x: x, y: 0.5)
        session.handle(.init(phase: phase, points: [point], ending: phase == .ended ? [1] : []),
            model: model, deck: .a, visibleSeconds: 2, width: 400, height: 40) { _ in }
    }
    let center = model.viewport[.a]
    if held {
        send(.began, 0.75)
        try #require(model.viewport[.a] != center)
    }
    model.loadNativeMusic(.init(
        source: .init(platform: .iosMusic, persistentID: "new"), title: "New selection", artist: "",
        assetURL: model.store.mediaDirectory.appendingPathComponent(track.mediaFilename),
        availability: .available), deck: .a)
    try #require(model.pendingNativeSelection[.a] != nil && model.pendingNativeWaveforms[.a] == nil)
    if !held { send(.began, 0.75) }
    if moved { send(.moved, 0.5) }
    if moved || !held {
        #expect(model.viewport[.a] == center && !model.previewing.contains(.a))
        #expect(model.stoppedStripePlayheads[.a] == nil)
    }
    model.cancelNativeMusicLoad(deck: .a)
    send(.ended, moved ? 0.5 : 0.75)
    #expect(model.viewport[.a] == center && !model.previewing.contains(.a))
    #expect(model.stoppedStripePlayheads[.a] == nil)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == 0)
    // A fresh cue on A must survive a new selection on B.
    send(.began, 0.75)
    model.loadNativeMusic(.init(
        source: .init(platform: .iosMusic, persistentID: "other"), title: "Other selection", artist: "",
        assetURL: model.store.mediaDirectory.appendingPathComponent(track.mediaFilename),
        availability: .available), deck: .b)
    try #require(model.pendingNativeSelection[.b] != nil)
    send(.ended, 0.75)
    model.cancelNativeMusicLoad(deck: .b)
    await model.playback.flushSourcePreparations()
    #expect(model.playback.core.snapshot()?.a.sourceFrame == Double(track.analysis.frameCount) * 0.75)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true]) @MainActor
func pendingMusicDetailRejectsOutgoingTouches(held: Bool, moved: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let load = try #require(model.loadIdentity(.a))
    let center = model.viewport[.a]
    let session = WaveformGestureSession()
    let rate = track.analysis.sampleRate
    func send(_ phase: SurfaceEvent.Phase, _ x: Double) {
        let point = SurfacePoint(id: 1, x: x, y: 0.5)
        session.handle(.init(phase: phase, points: [point], ending: phase == .ended ? [1] : []),
            model: model, deck: .a, span: 4 * rate)
    }
    func select(_ deck: DeckID) {
        model.loadNativeMusic(.init(
            source: .init(platform: .iosMusic, persistentID: "new"), title: "New selection", artist: "",
            assetURL: model.store.mediaDirectory.appendingPathComponent(track.mediaFilename),
            availability: .available), deck: deck)
    }

    if held { send(.began, 0.75) }
    select(.a)
    try #require(model.pendingNativeSelection[.a] != nil)
    if !held { send(.began, 0.75) }
    model.cancelNativeMusicLoad(deck: .a)
    try #require(model.loadIdentity(.a) == load && model.pendingNativeSelection[.a] == nil)
    if moved {
        send(.moved, 0.5)
        #expect(model.viewport[.a] == center && !model.previewing.contains(.a))
    }
    send(.ended, moved ? 0.5 : 0.75)
    await model.playback.flushSourcePreparations()
    #expect(model.playback.core.snapshot()?.a.sourceFrame == 0)
    #expect(model.viewport[.a] == center && model.waveformDragOwners[.a] == nil)

    send(.began, 0.75)
    select(.b)
    try #require(model.pendingNativeSelection[.b] != nil)
    send(.ended, 0.75)
    model.cancelNativeMusicLoad(deck: .b)
    await model.playback.flushSourcePreparations()
    #expect(model.playback.core.snapshot()?.a.sourceFrame == rate)
    await model.finishForShutdown()
}

@Test @MainActor func stripeHeldContactCannotMoveAReloadedTrack() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let session = StripeGestureSession()
    let point = SurfacePoint(id: 1, x: 0.75, y: 0.5)
    session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a,
                   visibleSeconds: 2, width: 400, height: 40) { _ in }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let reloadedCenter = model.viewport[.a]
    session.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a,
                   visibleSeconds: 2, width: 400, height: 40) { _ in }
    #expect(model.viewport[.a] == reloadedCenter && !model.previewing.contains(.a))
    #expect(!model.canReturnFromStripePreview(.a))
    #expect(model.playbackSnapshot?.a.sourceFrame == 0)
    await model.finishForShutdown()
}

@Test @MainActor func stripeReturnWhilePlayingChangesOnlyDisplayedFrame() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    try model.playback.play(.a)
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    let session = StripeGestureSession()
    let point = SurfacePoint(id: 1, x: 0.9, y: 0.5)
    session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a,
                   visibleSeconds: 2, width: 400, height: 40) { _ in }
    #expect(!model.canReturnFromStripePreview(.a))
    session.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a,
                   visibleSeconds: 2, width: 400, height: 40) { _ in }
    #expect(model.canReturnFromStripePreview(.a))
    let preview = model.viewport[.a]
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(model.viewport[.a] == preview)
    let before = try #require(model.playback.core.snapshot())
    #expect(before.a.phase == .playing)
    model.returnToPlayhead(deck: .a)
    #expect(!model.canReturnFromStripePreview(.a))
    #expect(model.viewport[.a] == before.a.sourceFrame)
    #expect(model.playback.core.snapshot() == before)
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(model.viewport[.a] == model.playbackSnapshot?.a.sourceFrame)
    #expect(model.viewport[.a] != before.a.sourceFrame)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [nil as Bool?, false, true]) @MainActor
func stripePreviewTapQueuesOneJumpAndFollowsWhenItPlays(streaming: Bool, loopFlux: Bool?) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.performance.quantize = 1
    try model.playback.play(.a)
    await model.playback.flushSourcePreparations()
    if let loopFlux {
        let beforeLoop = try #require(model.playback.core.snapshot())
        if beforeLoop.a.fluxEnabled != loopFlux { try model.playback.perform(.flux, deck: .a) }
        model.setLoop(start: 0, end: 0.25 * track.analysis.sampleRate, deck: .a)
        await model.playback.flushSourcePreparations()
    }
    let framesPerBeat = Int(model.playback.core.sampleRate / 2)
    let startBeat = try #require(model.playback.core.snapshot()).masterBeat
    renderStripeFrames(framesPerBeat, model: model)
    model.refreshPlayback()

    if loopFlux == nil {
        releaseStripePreview(model)
    } else {
        model.beginS4StripeNavigation(.a)
        model.moveS4StripeNavigation(.a, ticks: 1_250, platterHeld: false)
    }
    let preview = try #require(model.viewport[.a])
    let before = try #require(model.playbackSnapshot)
    #expect(before.a.phase == .playing && before.a.synced)
    #expect(before.a.loopEnabled == (loopFlux != nil))
    if let loopFlux { #expect(before.a.fluxEnabled == loopFlux) }
    #expect(before.masterBeat == startBeat + 1 && startBeat.truncatingRemainder(dividingBy: 4) == 0)
    #expect(preview > before.a.sourceFrame && model.canReturnFromStripePreview(.a))

    let detail = WaveformGestureSession()
    let detailPoint = SurfacePoint(id: 2, x: 0.61, y: 0.5)
    let span = 2 * track.analysis.sampleRate
    detail.handle(.init(phase: .began, points: [detailPoint], ending: []), model: model, deck: .a, span: span)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let queued = try #require(model.playbackSnapshot?.a)
    let destination = 12 * track.analysis.sampleRate
    #expect(!queued.loopEnabled)
    #expect(queued.jumpPending && queued.pendingJumpFrame == destination)
    #expect(queued.pendingJumpBeat == startBeat + 4)
    let outgoing = loopFlux == true ? before.a.continuingFrame : before.a.sourceFrame
    #expect(abs(queued.sourceFrame - outgoing) < 0.001 && model.viewport[.a] == preview)
    #expect(queued.fluxEnabled == before.a.fluxEnabled)

    let lift = SurfacePoint(id: 2, x: 0.9, y: 0.5)
    detail.handle(.init(phase: .ended, points: [lift], ending: [2]), model: model, deck: .a, span: span)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a == queued)
    renderStripeFrames(3 * framesPerBeat - 1, model: model)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.jumpPending == true && model.viewport[.a] == preview)
    _ = model.playback.core.renderOffline(frames: 2)
    model.refreshPlayback()
    let landed = try #require(model.playbackSnapshot?.a)
    #expect(!landed.jumpPending && landed.synced && landed.phase == .playing)
    #expect(landed.sourceFrame >= destination && landed.sourceFrame < destination + 512)
    #expect(model.viewport[.a] == landed.sourceFrame && !model.previewing.contains(.a))
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(model.viewport[.a] == model.playbackSnapshot?.a.sourceFrame)
    #expect(try #require(model.viewport[.a]) > landed.sourceFrame)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func stripePreviewTapClearsThePendingJumpAtTrackEnd(streaming: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let rate = track.analysis.sampleRate
    let end = Double(track.analysis.frameCount)
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.performance.quantize = 4
    try model.playback.play(.a)
    await model.playback.flushSourcePreparations()
    renderStripeFrames(Int(rate / 2), model: model)
    let beforeLoop = try #require(model.playback.core.snapshot())
    if beforeLoop.a.fluxEnabled { try model.playback.perform(.flux, deck: .a) }
    model.setLoop(start: end - 0.25 * rate, end: end, deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let looped = try #require(model.playbackSnapshot?.a)
    try #require(looped.loopEnabled && looped.synced && looped.sourceFrame >= end - 0.25 * rate)

    releaseStripePreview(model)
    let detail = WaveformGestureSession()
    let tap = SurfacePoint(id: 2, x: 0.61, y: 0.5)
    detail.handle(.init(phase: .began, points: [tap], ending: []), model: model, deck: .a, span: 2 * rate)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let queued = try #require(model.playbackSnapshot?.a)
    try #require(queued.jumpPending && !queued.loopEnabled && queued.pendingJumpFrame < looped.sourceFrame)

    renderStripeFrames(Int(rate / 2), model: model)
    model.refreshPlayback()
    let ended = try #require(model.playbackSnapshot?.a)
    #expect(ended.phase == .ended && ended.sourceFrame == end && !ended.jumpPending)
    #expect(model.viewport[.a] == end && !model.previewing.contains(.a))
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [(32000.0, -1), (32000.0, 0), (32000.0, 1),
                                 (44100.0, -1), (44100.0, 0), (44100.0, 1),
                                 (48000.0, -1), (48000.0, 0), (48000.0, 1)]) @MainActor
func stripePreviewJumpAtTheFileBoundary(streaming: Bool, scenario: (outputRate: Double, outgoingOffset: Int)) async throws {
    let (outputRate, outgoingOffset) = scenario
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming, prepared: true, outputRate: outputRate)
    defer { try? FileManager.default.removeItem(at: root) }
    let rate = track.analysis.sampleRate
    let end = Double(track.analysis.frameCount)
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.performance.quantize = 4
    try model.playback.play(.a)
    await model.playback.flushSourcePreparations()
    renderStripeFrames(Int(outputRate / 2), model: model)
    let untilJump = Int(1.5 * outputRate)
    let outgoing = end - 1.5 * rate + Double(outgoingOffset)
    try model.playback.dropWaveform(at: outgoing, snap: false, deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    try #require(model.playbackSnapshot?.a.sourceFrame == outgoing)

    releaseStripePreview(model)
    let detail = WaveformGestureSession()
    let tap = SurfacePoint(id: 2, x: 0.61, y: 0.5)
    detail.handle(.init(phase: .began, points: [tap], ending: []), model: model, deck: .a, span: 2 * rate)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let queued = try #require(model.playbackSnapshot)
    let target = 12 * rate
    try #require(queued.a.jumpPending && queued.a.pendingJumpFrame == target)
    try #require((queued.a.pendingJumpBeat - queued.masterBeat) * outputRate / 2 == Double(untilJump))

    renderStripeFrames(untilJump, model: model)
    model.refreshPlayback()
    if outgoingOffset <= 0 {
        #expect(model.playbackSnapshot?.a.jumpPending == true)
    }
    _ = model.playback.core.renderOffline(frames: 1)
    model.refreshPlayback()
    let after = try #require(model.playbackSnapshot?.a)
    #expect(!after.jumpPending && model.viewport[.a] == after.sourceFrame)
    if outgoingOffset > 0 {
        #expect(after.phase == .ended && after.sourceFrame == end)
    } else {
        #expect(after.phase == .playing && abs(after.sourceFrame - target - rate / outputRate) < 0.00001)
    }
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true]) @MainActor
func stripePreviewTapWithFluxAlreadyPastTheFile(streaming: Bool, waitsForBar: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let rate = track.analysis.sampleRate
    let end = Double(track.analysis.frameCount)
    model.loadPreparedTrack(trackID: track.id, deck: .a, sourceURL: nil, nativeMetadata: nil,
                            nativeLoadOwner: nil, sourceFrame: end - 0.25 * rate)
    await model.playbackLoads?.value
    model.performance.quantize = waitsForBar ? 4 : 1
    try model.playback.play(.a)
    await model.playback.flushSourcePreparations()
    if model.playback.core.snapshot()?.a.fluxEnabled == false {
        try model.playback.perform(.flux, deck: .a)
    }
    model.setLoop(start: 4 * rate, end: 5 * rate, deck: .a)
    await model.playback.flushSourcePreparations()
    renderStripeFrames(Int(0.375 * rate), model: model)
    model.refreshPlayback()
    let snapshot = try #require(model.playbackSnapshot)
    let looped = snapshot.a
    let phase = snapshot.masterBeat - 4 * floor(snapshot.masterBeat / 4)
    try #require(phase > 0 && phase < 1)
    try #require(looped.phase == .playing && looped.synced && looped.fluxEnabled && looped.loopEnabled)
    try #require(looped.sourceFrame < 5 * rate && looped.continuingFrame > end)

    releaseStripePreview(model)
    let detail = WaveformGestureSession()
    let tap = SurfacePoint(id: 2, x: 0.61, y: 0.5)
    detail.handle(.init(phase: .began, points: [tap], ending: []), model: model, deck: .a, span: 2 * rate)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    if waitsForBar {
        let releasing = try #require(model.playbackSnapshot?.a)
        #expect(releasing.phase == .playing && !releasing.jumpPending && !releasing.loopEnabled)
        renderStripeFrames(128, model: model)
        let audibleTail = try #require(model.playback.core.snapshot()?.a)
        #expect(audibleTail.phase == .playing && audibleTail.sourceFrame != releasing.sourceFrame)
        #expect(audibleTail.sourceFrame >= looped.loopStart && audibleTail.sourceFrame < looped.loopEnd)
        renderStripeFrames(Int(rate * 0.02), model: model)
        model.refreshPlayback()
    }
    let after = try #require(model.playbackSnapshot?.a)
    if waitsForBar {
        #expect(after.phase == .ended && after.sourceFrame == end)
    } else {
        #expect(after.phase == .playing && abs(after.sourceFrame - (12 + phase / 2) * rate) < 0.001)
    }
    #expect(!after.jumpPending && !after.loopEnabled && after.fluxEnabled && after.synced)
    #expect(model.viewport[.a] == after.sourceFrame && !model.previewing.contains(.a))
    await model.finishForShutdown()
}

@Test(arguments: PerformancePreparation.quantizeSizes, [false, true]) @MainActor
func stripePreviewJumpUsesSyncAndQuantizeSizeDuringTheFirstBeat(quantize: Double, synced: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.performance.quantize = quantize
    try model.playback.setSync(synced, deck: .a)
    try model.playback.play(.a)
    await model.playback.flushSourcePreparations()
    if !synced {
        model.setLoop(start: 0, end: track.analysis.sampleRate, deck: .a)
        await model.playback.flushSourcePreparations()
    }
    let startBeat = try #require(model.playback.core.snapshot()).masterBeat
    renderStripeFrames(Int(model.playback.core.sampleRate * 0.375), model: model)
    model.refreshPlayback()
    releaseStripePreview(model)
    let preview = model.viewport[.a]
    let before = try #require(model.playbackSnapshot)
    #expect(before.masterBeat == startBeat + 0.75 && startBeat.truncatingRemainder(dividingBy: 4) == 0)
    #expect(before.a.synced == synced && before.a.loopEnabled == !synced)

    let session = WaveformGestureSession()
    let point = SurfacePoint(id: 2, x: 0.61, y: 0.5)
    session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a,
                   span: 2 * track.analysis.sampleRate)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let landed = try #require(model.playbackSnapshot?.a)
    let targetBar = 12 * track.analysis.sampleRate
    if synced && quantize == 4 {
        #expect(landed.jumpPending && landed.pendingJumpBeat == startBeat + 4 && landed.pendingJumpFrame == targetBar)
        #expect(landed.sourceFrame == before.a.sourceFrame && model.viewport[.a] == preview)
    } else {
        let offset = synced ? 0.375 * track.analysis.sampleRate : 0
        #expect(!landed.jumpPending && abs(landed.sourceFrame - (targetBar + offset)) < 0.001)
        #expect(model.viewport[.a] == landed.sourceFrame && !model.previewing.contains(.a))
    }
    #expect(landed.synced == synced && landed.phase == .playing && !landed.loopEnabled)
    await model.finishForShutdown()
}

@MainActor private func releaseStripePreview(_ model: ReplicaModel) {
    let session = StripeGestureSession()
    let point = SurfacePoint(id: 1, x: 0.80, y: 0.5)
    for phase: SurfaceEvent.Phase in [.began, .ended] {
        session.handle(.init(phase: phase, points: [point], ending: phase == .ended ? [1] : []),
                       model: model, deck: .a, visibleSeconds: 2, width: 400, height: 40) { _ in }
    }
}

@MainActor private func renderStripeFrames(_ frames: Int, model: ReplicaModel) {
    for start in stride(from: 0, to: frames, by: 512) {
        _ = model.playback.core.renderOffline(frames: min(512, frames - start))
    }
}

@Test func soundButtonUsesRECOnlyWhileCapturing() {
    #expect(RecordingOutputIndicator(active: false, starting: false, finishing: false) == .idle)
    #expect(RecordingOutputIndicator(active: false, starting: true, finishing: false) == .starting)
    #expect(RecordingOutputIndicator(active: true, starting: false, finishing: false) == .recording)
    #expect(RecordingOutputIndicator(active: true, starting: false, finishing: true) == .finishing)
}

@Test(arguments: [false, true]) @MainActor
func stoppedStripeCommitsCursorOnceWithoutStartingOrChangingPhase(streaming: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let original = try #require(model.playbackSnapshot?.a)
    let gesture = StripeGestureSession()
    let target = Double(track.analysis.frameCount) * 0.95
    let point = SurfacePoint(id: 1, x: 0.95, y: 0.5)
    gesture.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a,
                   visibleSeconds: 1, width: 400, height: 40) { _ in }
    #expect(model.displayedStripePlayhead(.a) == target)
    let moving = model.stripeMarkerFrames(.a)
    #expect(moving.playhead == target && moving.viewport == target)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == original.sourceFrame)
    gesture.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a,
                   visibleSeconds: 1, width: 400, height: 40) { _ in }
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let parked = try #require(model.playbackSnapshot?.a)
    #expect(abs(parked.sourceFrame - target) < 0.01)
    #expect(parked.phase == original.phase)
    #expect(!model.canReturnFromStripePreview(.a))
    #expect(model.displayedStripePlayhead(.a) == nil)
    #expect(model.stripeMarkerFrames(.a).playhead == parked.sourceFrame)
    model.pressPlay(deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let started = try #require(model.playbackSnapshot?.a)
    #expect(started.phase == .playing)
    #expect(started.sourceFrame == parked.sourceFrame)
    _ = model.playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.lastStartOutputFrame == started.lastStartOutputFrame)
    await model.finishForShutdown()
}

@Test @MainActor func playDuringColdStoppedSeekStartsAtRequestedFrame() async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .b)
    await model.playbackLoads?.value
    let original = try #require(model.playbackSnapshot?[.b])
    let target = Double(track.analysis.frameCount) * 0.96
    var settled = false
    try model.playback.seekStoppedPreview(to: target, deck: .b, generation: original.generation) {
        settled = true
    }
    try model.playback.play(.b)
    #expect(model.playback.playAfterStoppedPreview.contains(.b))
    model.refreshPlayback()
    let button = DeckPlaybackButton(model: model, deck: .b)
    #expect(button.presentation.action == .cancelQueuedPlay)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let started = try #require(model.playbackSnapshot?[.b])
    #expect(settled)
    #expect(started.phase == .playing)
    #expect(abs(started.sourceFrame - target) < 0.01)
    #expect(!model.playback.playAfterStoppedPreview.contains(.b))
    #expect(button.presentation.action == .stop)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func systemStripeCancellationCommitsTheStoppedCueForPlay(streamed: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streamed, prepared: true, outputRate: 44_100)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let before = try #require(model.playback.core.snapshot()?.a)
    let session = StripeGestureSession()
    func send(_ phase: SurfaceEvent.Phase, x: Double, ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)], ending: ending),
                       model: model, deck: .a, visibleSeconds: 2, width: 400, height: 40) { _ in }
    }
    send(.began, x: 0.8)
    send(.moved, x: 0.9)
    #expect(model.displayedStripePlayhead(.a) == Double(track.analysis.frameCount) * 0.9)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == before.sourceFrame)
    let finalX = 0.94
    StripeGestureSession.systemCancellation.deliver(ownsContact: true) {
        send(.cancelled, x: finalX, ending: [1])
    } release: {
        send(.ended, x: finalX, ending: [1])
    }
    try model.playback.play(.a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let started = try #require(model.playback.core.snapshot()?.a)
    let target = Double(track.analysis.frameCount) * finalX
    #expect(started.phase == .playing && started.synced == before.synced)
    #expect(abs(started.sourceFrame - target) < 0.001)
    #expect(!model.playback.playAfterStoppedPreview.contains(.a) && model.displayedStripePlayhead(.a) == nil)
    _ = model.playback.core.renderOffline(frames: 64)
    model.refreshPlayback()
    #expect(abs(try #require(model.stripeMarkerFrames(.a).playhead) - target - 64) < 0.001)
    #expect(!model.playback.core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}

@Test(arguments: [1, 2], [false, true]) @MainActor
func systemStripeCancellationHandsOffThePinchAndKeepsTheNextJump(lifted: Int, streamed: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streamed, prepared: true, outputRate: 44_100)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.performance.quantize = 4
    try model.playback.play(.a)
    await model.playback.flushSourcePreparations()
    let core = model.playback.core
    renderStripeFrames(11_025, model: model)
    model.refreshPlayback()
    let before = try #require(core.snapshot())
    let rate = track.analysis.sampleRate
    let center = 12.25 * rate
    model.viewport[.a] = center
    let session = StripeGestureSession()
    var seconds = 4.0
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a,
                       visibleSeconds: seconds, width: 400, height: 40) { seconds = $0 }
    }
    send(.began, [.init(id: 1, x: 0.4, y: 0.5), .init(id: 2, x: 0.6, y: 0.5)])
    let pinched = [SurfacePoint(id: 1, x: 0.3, y: 0.5), SurfacePoint(id: 2, x: 0.7, y: 0.5)]
    send(.moved, pinched)
    StripeGestureSession.systemCancellation.deliver(ownsContact: true) {
        send(.cancelled, pinched, ending: [1, 2])
    } release: {
        send(.ended, pinched, ending: [lifted])
    }
    #expect(abs(seconds - 2) < 0.000001)
    #expect(model.viewport[.a] == center && !model.canReturnFromStripePreview(.a))
    var survivor = pinched[lifted == 1 ? 1 : 0]
    survivor.x += 0.05
    send(.moved, [survivor])
    send(.ended, [survivor], ending: [survivor.id])
    let preview = try #require(model.viewport[.a])
    #expect(abs(preview - (center + 0.2 * rate)) < 0.001)
    #expect(core.snapshot()?.a == before.a)
    try #require(model.canReturnFromStripePreview(.a))

    let detail = WaveformGestureSession()
    let tap = SurfacePoint(id: 3, x: 0.5, y: 0.5)
    detail.handle(.init(phase: .began, points: [tap], ending: []), model: model, deck: .a, span: seconds * rate)
    detail.handle(.init(phase: .ended, points: [tap], ending: [3]), model: model, deck: .a, span: seconds * rate)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let queued = try #require(core.snapshot()?.a)
    try #require(queued.jumpPending)
    let deadline = queued.pendingJumpBeat
    #expect(queued.pendingJumpFrame == 12 * rate && model.viewport[.a] == preview)
    let wait = Int(((deadline - before.masterBeat) * rate / 2).rounded())
    try #require(wait > 0)
    renderStripeFrames(wait + 1, model: model)
    model.refreshPlayback()
    let landed = try #require(core.snapshot()?.a)
    #expect(!landed.jumpPending && landed.phase == .playing && landed.synced)
    #expect(abs(landed.sourceFrame - 12 * rate - 1) < 0.001)
    #expect(!model.previewing.contains(.a) && model.viewport[.a] == landed.waveformFrame)
    #expect(!core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}

@Test(arguments: [1, 2], [(false, false), (false, true), (true, false), (true, true)]) @MainActor
func frozenStripePinchAndPanSnapTheViewWithoutMovingAudio(
    lifted: Int, mode: (cancelled: Bool, automatic: Bool)
) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.performance.freezeOnLoad = mode.automatic
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let rate = track.analysis.sampleRate
    let before = try #require(model.playback.core.snapshot())
    let initialCenter = 1.125 * rate
    if !mode.automatic {
        model.toggleFreeze(deck: .a)
        model.viewport[.a] = initialCenter
    }
    #expect(model.viewport[.a] == initialCenter)
    let session = StripeGestureSession()
    var seconds = model.waveformZoomSeconds(deck: .a)
    func point(_ id: Int, _ x: Double) -> SurfacePoint { .init(id: id, x: x, y: 0.5) }
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], _ ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a,
                       visibleSeconds: seconds, width: 400, height: 40,
                       superSlicerEnabled: mode.automatic) { seconds = $0 }
    }

    send(.began, [point(1, 0.20), point(2, 0.55)])
    send(.moved, [point(1, 0.20), point(2, 0.70)])
    let survivor = lifted == 1 ? point(2, 0.70) : point(1, 0.20)
    send(.ended, [point(lifted, 0.9), survivor], [lifted])
    #expect(abs(seconds - 1.75) < 0.0001)
    #expect(model.viewport[.a] == 1.21875 * rate)

    let moved = point(survivor.id, survivor.x + 0.11)
    send(.moved, [moved])
    #expect(model.viewport[.a] == 1.65625 * rate)
    send(mode.cancelled ? .cancelled : .ended, [moved], [moved.id])
    #expect(model.viewport[.a] == (mode.cancelled ? initialCenter : 1.65625 * rate))
    #expect(abs(seconds - (mode.cancelled ? 2.5 : 1.75)) < 0.0001)
    #expect(model.frozen.contains(.a) && model.previewing.contains(.a))
    #expect(model.playback.core.snapshot() == before)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [(false, false), (false, true), (true, false), (true, true)]) @MainActor
func ordinaryFreezeKeepsItsReadThroughZoomAndRetargetsFromTheNewView(
    streaming: Bool, settings: (playing: Bool, flux: Bool)
) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.performance.freezeOnLoad = true
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let playback = model.playback
    try playback.setSync(false, deck: .a)
    if settings.flux { try playback.perform(.flux, deck: .a) }
    if settings.playing { try playback.play(.a) }
    model.refreshPlayback()

    let waveform = WaveformGestureSession()
    let stripe = StripeGestureSession()
    let rate = track.analysis.sampleRate
    var seconds = model.waveformZoomSeconds(deck: .a)
    func point(_ id: Int, _ x: Double) -> SurfacePoint { .init(id: id, x: x, y: 0.5) }
    func moveStripe(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        stripe.handle(.init(phase: phase, points: points, ending: ending), model: model, deck: .a,
                      visibleSeconds: seconds, width: 400, height: 40) { seconds = $0 }
    }
    func touchWave(_ phase: SurfaceEvent.Phase, _ x: Double, ending: Set<Int> = []) {
        waveform.handle(.init(phase: phase, points: [point(1, x)], ending: ending),
                        model: model, deck: .a, span: seconds * rate)
    }

    touchWave(.began, 0.32)
    await playback.flushSourcePreparations()
    let initial = try #require(playback.core.snapshot()?.a)
    #expect(initial.touchActive && abs(initial.sourceFrame - 0.5 * rate) < 0.001)

    moveStripe(.began, [point(2, 0.20), point(3, 0.55)])
    moveStripe(.moved, [point(2, 0.20), point(3, 0.70)])
    moveStripe(.ended, [point(2, 0.20), point(3, 0.70)], ending: [2])
    moveStripe(.moved, [point(3, 0.81)])
    moveStripe(.ended, [point(3, 0.81)], ending: [3])
    #expect(model.viewport[.a] == 1.65625 * rate)
    touchWave(.moved, 0.33)
    await playback.flushSourcePreparations()
    #expect(playback.core.snapshot()?.a == initial)
    _ = playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    let advanced = try #require(playback.core.snapshot()?.a)
    #expect(advanced.touchActive && advanced.sourceFrame > initial.sourceFrame)

    touchWave(.moved, 0.79)
    await playback.flushSourcePreparations()
    let retargeted = try #require(playback.core.snapshot()?.a)
    #expect(retargeted.touchActive && abs(retargeted.sourceFrame - 2.09375 * rate) < 0.001)
    _ = playback.core.renderOffline(frames: 256)
    let beforeLift = try #require(playback.core.snapshot()?.a)
    touchWave(.ended, 0.79, ending: [1])
    await playback.flushSourcePreparations()
    let released = try #require(playback.core.snapshot()?.a)
    let expected = settings.playing && settings.flux ? beforeLift.continuingFrame : beforeLift.sourceFrame
    #expect(released.phase == (settings.playing ? .playing : .paused))
    #expect(!released.touchActive && abs(released.sourceFrame - expected) < 0.001)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true]) @MainActor
func manualFreezeFitsTheDeckPositionAfterStripeInspection(playing: Bool, streaming: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let rate = track.analysis.sampleRate
    model.loadPreparedTrack(trackID: track.id, deck: .a, sourceURL: nil, nativeMetadata: nil,
                            nativeLoadOwner: nil, sourceFrame: 0.875 * rate)
    await model.playbackLoads?.value
    try model.playback.setSync(false, deck: .a)
    if playing { try model.playback.play(.a) }
    model.refreshPlayback()

    let stripe = StripeGestureSession()
    let point = SurfacePoint(id: 1, x: 0.21875, y: 0.5)
    for phase in [SurfaceEvent.Phase.began, .ended] {
        stripe.handle(.init(phase: phase, points: [point], ending: phase == .ended ? [point.id] : []),
                      model: model, deck: .a, visibleSeconds: 2.5, width: 400, height: 40) { _ in }
    }
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    let before = try #require(model.playback.core.snapshot())
    #expect(before.a.sourceFrame == (playing ? 0.875 : 3.5) * rate)
    #expect(model.viewport[.a] == 3.5 * rate)
    #expect(model.releasedStripePreviews.contains(.a) == playing)

    model.toggleFreeze(deck: .a)
    let firstSource = (playing ? 0.8125 : 3.625) * rate
    #expect(model.viewport[.a] == firstSource + 1.25 * rate)
    #expect(model.frozen.contains(.a) && model.previewing.contains(.a))
    #expect(!model.releasedStripePreviews.contains(.a))
    #expect(model.playback.core.snapshot() == before)

    let waveform = WaveformGestureSession()
    let first = SurfacePoint(id: 2, x: 0.02, y: 0.5)
    waveform.handle(.init(phase: .began, points: [first], ending: []), model: model,
                    deck: .a, span: 2.5 * rate, superSlicerEnabled: false)
    await model.playback.flushSourcePreparations()
    let read = try #require(model.playback.core.snapshot()?.a)
    #expect(read.touchActive && abs(read.sourceFrame - firstSource) < 0.001)
    waveform.handle(.init(phase: .ended, points: [first], ending: [first.id]), model: model,
                    deck: .a, span: 2.5 * rate, superSlicerEnabled: false)
    await model.finishForShutdown()
}

@MainActor private func holdStoppedStripeAtLateCue(_ model: ReplicaModel) -> StripeGestureSession {
    let stripe = StripeGestureSession()
    moveHeldStripe(stripe, model: model, phase: .began, x: 0.9)
    moveHeldStripe(stripe, model: model, phase: .moved, x: 0.9375)
    return stripe
}

@MainActor private func moveHeldStripe(
    _ stripe: StripeGestureSession, model: ReplicaModel, phase: SurfaceEvent.Phase, x: Double
) {
    let point = SurfacePoint(id: 1, x: x, y: 0.5)
    stripe.handle(.init(phase: phase, points: [point], ending: phase == .ended ? [point.id] : []),
                  model: model, deck: .a, visibleSeconds: 2.5, width: 400, height: 40) { _ in }
}

@Test(arguments: [false, true]) @MainActor
func manualFreezeTakesTheCueFromAStillHeldStripe(streaming: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let rate = track.analysis.sampleRate
    let stripe = holdStoppedStripeAtLateCue(model)
    #expect(model.displayedStripePlayhead(.a) == 15 * rate)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == 0)

    model.toggleFreeze(deck: .a)
    #expect(model.frozen.contains(.a))
    #expect(model.viewport[.a] == 16.125 * rate)
    moveHeldStripe(stripe, model: model, phase: .moved, x: 0.6)
    moveHeldStripe(stripe, model: model, phase: .ended, x: 0.6)
    await model.playback.flushSourcePreparations()

    let parked = try #require(model.playback.core.snapshot()?.a)
    #expect(parked.phase == .ready && !parked.touchActive)
    #expect(parked.sourceFrame == 15 * rate)
    #expect(model.viewport[.a] == 16.125 * rate)
    #expect(model.stoppedStripePlayheads[.a] == nil)
    await model.finishForShutdown()
}

@Test(arguments: ["hold", "lift", "play", "cancel-play"]) @MainActor
func coldStripeCueSettlesBeforeTheFirstFreezeAudition(action: String) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let rate = track.analysis.sampleRate
    let stripe = holdStoppedStripeAtLateCue(model)
    model.toggleFreeze(deck: .a)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == 0)
    #expect(model.stripeMarkerFrames(.a).playhead == 15 * rate)

    let waveform = WaveformGestureSession()
    let contact = SurfacePoint(id: 2, x: 0.02, y: 0.5)
    func touch(_ phase: SurfaceEvent.Phase) {
        waveform.handle(.init(phase: phase, points: [contact], ending: phase == .ended ? [contact.id] : []),
                        model: model, deck: .a, span: 2.5 * rate, superSlicerEnabled: false)
    }
    touch(.began)
    if action == "play" || action == "cancel-play" { model.pressPlay(deck: .a, vinylStop: false) }
    if action != "hold" { touch(.ended) }
    if action == "cancel-play" { model.pressPlay(deck: .a, vinylStop: false) }
    moveHeldStripe(stripe, model: model, phase: .ended, x: 0.6)
    #expect(model.stripeMarkerFrames(.a).playhead == 15 * rate)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()

    let state = try #require(model.playback.core.snapshot()?.a)
    let startsSlice = action == "hold" || action == "play"
    #expect(state.phase == (startsSlice ? .playing : .ready))
    #expect(state.touchActive == (action == "hold"))
    #expect(abs(state.sourceFrame - (startsSlice ? 14.875 : 15) * rate) < 0.01)
    #expect(model.displayedStripePlayhead(.a) == nil)
    #expect(model.viewport[.a] == 16.125 * rate)
    if action == "hold" { touch(.ended) }
    await model.finishForShutdown()
}

@Test @MainActor func manualFreezeKeepsPlayQueuedForAJustReleasedColdStripeCue() async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let stripe = holdStoppedStripeAtLateCue(model)
    moveHeldStripe(stripe, model: model, phase: .ended, x: 0.9375)
    model.pressPlay(deck: .a, vinylStop: false)
    #expect(model.playback.playAfterStoppedPreview == [.a])
    model.toggleFreeze(deck: .a)
    #expect(model.playback.playAfterStoppedPreview == [.a])
    #expect(model.viewport[.a] == 16.125 * track.analysis.sampleRate)
    await model.playback.flushSourcePreparations()

    let started = try #require(model.playback.core.snapshot()?.a)
    #expect(started.phase == .playing && !started.touchActive)
    #expect(started.sourceFrame == 15 * track.analysis.sampleRate)
    #expect(model.playback.playAfterStoppedPreview.isEmpty)
    await model.finishForShutdown()
}

@Test(arguments: [
    "park", "old-stripe-lift", "play-after-exit", "play-before-exit", "cancel-and-restart", "reenter", "reenter-held",
    "reenter-cancel-and-restart"
])
@MainActor
func freezeExitWhileAStoppedStripeCuePrepares(action: String) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let rate = track.analysis.sampleRate
    let stripe = holdStoppedStripeAtLateCue(model)
    model.toggleFreeze(deck: .a)

    let waveform = WaveformGestureSession()
    let contact = SurfacePoint(id: 2, x: 0.02, y: 0.5)
    func touch(_ phase: SurfaceEvent.Phase, x: Double = 0.02) {
        let point = SurfacePoint(id: contact.id, x: x, y: contact.y)
        waveform.handle(.init(phase: phase, points: [point], ending: phase == .ended ? [point.id] : []),
                        model: model, deck: .a, span: 2.5 * rate, superSlicerEnabled: false)
    }
    touch(.began)
    let reenterThenRestart = action == "reenter-cancel-and-restart"
    let reenters = action == "reenter" || action == "reenter-held" || reenterThenRestart
    let lateStripeLift = action == "old-stripe-lift" || reenters
    if !lateStripeLift { moveHeldStripe(stripe, model: model, phase: .ended, x: 0.6) }
    let promoted = action == "play-before-exit" || action == "cancel-and-restart" || reenterThenRestart
    if promoted { model.pressPlay(deck: .a, vinylStop: false) }
    model.toggleFreeze(deck: .a)
    #expect(!model.frozen.contains(.a))
    #expect(model.stripeMarkerFrames(.a).playhead == 15 * rate)
    if action == "cancel-and-restart" { model.pressPlay(deck: .a, vinylStop: false) }
    if action == "play-after-exit" || action == "cancel-and-restart" {
        model.pressPlay(deck: .a, vinylStop: false)
    }
    if lateStripeLift { moveHeldStripe(stripe, model: model, phase: .ended, x: 0.6) }
    if action != "reenter-held" { touch(.ended) }
    if reenters {
        model.toggleFreeze(deck: .a)
        #expect(model.viewport[.a] == 16.125 * rate)
        if action == "reenter" { touch(.began) }
        if action == "reenter-held" { touch(.moved, x: 0.3) }
        if reenterThenRestart {
            model.pressPlay(deck: .a, vinylStop: false)
            model.pressPlay(deck: .a, vinylStop: false)
        }
    }
    await model.playback.flushSourcePreparations()

    let state = try #require(model.playback.core.snapshot()?.a)
    let parked = action == "park" || action == "old-stripe-lift" || action == "reenter-held"
    #expect(state.phase == (parked ? .ready : .playing))
    #expect(state.touchActive == (action == "reenter"))
    let playsSlice = action == "play-before-exit" || action == "reenter"
    #expect(abs(state.sourceFrame - (playsSlice ? 14.875 : 15) * rate) < 0.01)
    if reenters { touch(.ended) }
    await model.finishForShutdown()
}
