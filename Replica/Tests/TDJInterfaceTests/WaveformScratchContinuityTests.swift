import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@Test(arguments: [false, true], [-1.0, 1.0]) @MainActor
func fastWaveformThrowKeepsScratchAndPeerAudioContinuous(playing: Bool, direction: Double) async throws {
    for systemRelease in [false, true] {
        try await verifyFastWaveformThrow(playing: playing, direction: direction, systemRelease: systemRelease)
    }
}

@MainActor private func verifyFastWaveformThrow(playing: Bool, direction: Double, systemRelease: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true, outputRate: 44_100)
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = model.playback
    let core = playback.core
    let rate = track.analysis.sampleRate
    let cuePCM = (0..<Int(track.analysis.frameCount)).flatMap { frame -> [Float] in
        let signal = Float(sin(Double(frame) * 220 * 2 * .pi / rate)) * 0.25
        return [signal, signal]
    }
    let cue = try PCMAsset(interleavedStereo: cuePCM, sampleRate: rate)
    let peer = try PCMAsset(interleavedStereo: Array(repeating: 0.2, count: 24_000), sampleRate: rate)
    let peerID = try core.load(peer, deck: .a, grid: nil, synced: false, keylock: false)
    try core.play(deck: .a, generation: peerID)
    try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: cue, synced: false,
                            sourceFrame: 3 * rate)
    model.loaded[.b] = track.id
    if playing { try playback.play(.b) }
    try core.setMixer(.crossfader, value: 0)
    try core.setMixer(.cueBlend, value: 0)
    try core.setMixer(.monitor, value: 1)
    try core.setMixer(.cue, value: 1, deck: .b)
    _ = core.renderBusesOffline(frames: 1024)
    let peerOnly = core.renderBusesOffline(frames: 512)
    try #require(peerOnly.left.allSatisfy { $0 > 0 })
    model.refreshPlayback()

    let span = rate * 2
    let gesture = WaveformGestureSession()
    let start = ProcessInfo.processInfo.systemUptime
    func send(_ phase: SurfaceEvent.Phase, displacement: Double, at frame: Int) {
        gesture.handle(.init(phase: phase, points: [.init(id: 1, x: 0.5 + displacement * direction, y: 0.5)],
                             ending: phase == .ended ? [1] : [], timestamp: start + Double(frame) / rate,
                             systemRelease: phase == .ended && systemRelease),
                       model: model, deck: .b, span: span)
    }
    send(.began, displacement: 0, at: 0)
    _ = core.renderBusesOffline(frames: 512)
    let anchor = try #require(core.snapshot()?.b.sourceFrame)
    for (index, displacement) in [0.02, 0.045, 0.075].enumerated() {
        let before = try #require(core.snapshot()?.b.sourceFrame)
        send(.moved, displacement: displacement, at: 512 * (index + 1))
        let target = anchor - direction * displacement * span
        #expect(abs(try #require(model.viewport[.b]) - target) < 0.001)
        #expect(abs(try #require(core.snapshot()?.b.sourceFrame) - before) < 0.001)
        let audio = core.renderBusesOffline(frames: 512)
        #expect(audio.left == peerOnly.left && audio.right == peerOnly.right)
        #expect((audio.cueLeft.map(abs).max() ?? 0) > 0.1)
        #expect((try #require(core.snapshot()?.b.sourceFrame) - before) * direction < 0)
    }
    send(.ended, displacement: 0.10, at: 2048)
    let tracked = anchor - direction * 0.075 * span
    var target = tracked
    if !systemRelease {
        // A fast lift continues along the last tracked displacement, rather than
        // treating the final untracked lift coordinate as a seek.
        let release = ProcessInfo.processInfo.systemUptime
        gesture.displayFrame(at: release + 0.020)
        let moving = try #require(model.viewport[.b])
        #expect((moving - tracked) * direction < 0)
        #expect(try #require(core.snapshot()?.b.touchActive))
        let sound = core.renderBusesOffline(frames: 512)
        #expect(sound.left == peerOnly.left && sound.right == peerOnly.right)
        #expect((sound.cueLeft.map(abs).max() ?? 0) > 0.1)
        gesture.displayFrame(at: release + 10)
        target = try #require(model.viewport[.b])
        #expect((target - moving) * direction < 0)
    }
    await playback.flushSourcePreparations()
    let landing = try #require(core.snapshot()?.b)
    #expect(abs(landing.sourceFrame - target) < 0.001)
    #expect(landing.phase == (playing ? .playing : .paused) && !landing.touchActive)
    #expect(core.renderBusesOffline(frames: 512).left == peerOnly.left)
    await model.finishForShutdown()
}

@Test @MainActor func slowWaveformMovementFollowsFingerAndStopsWhenHeld() async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.importFiles([base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")])
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    model.performance.waveformScratchAudio = true
    model.jump(96000, deck: .a, quantized: false)
    await model.playback.flushSourcePreparations()
    model.viewport[.a] = 87000
    let session = WaveformGestureSession()
    let time = ProcessInfo.processInfo.systemUptime
    func send(_ phase: SurfaceEvent.Phase, _ x: Double, _ elapsed: Double) {
        session.handle(
            .init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)], ending: phase == .ended ? [1] : [],
                  timestamp: time + elapsed), model: model,
            deck: .a, span: 96000)
    }
    send(.began, 0.5, 0)
    send(.moved, 0.52, 0.016)
    #expect(abs(try #require(model.viewport[.a]) - 94080) < 0.00001)
    #expect(model.playbackSnapshot?.a.touchActive == true)
    #expect(model.playbackSnapshot?.a.sourceFrame == 96000)
    _ = model.playback.core.renderOffline(frames: 128)
    let audible = try #require(model.playback.core.snapshot()?.a.sourceFrame)
    send(.moved, 0.521, 0.032)
    #expect(try #require(model.playbackSnapshot?.a.performanceRate) < 0)
    #expect(model.playbackSnapshot?.a.sourceFrame == audible)
    send(.moved, 0.51, 0.048)
    #expect(try #require(model.playbackSnapshot?.a.performanceRate) > 0)
    // The waveform stays at the finger while the held scratch becomes silent.
    try await Task.sleep(for: .milliseconds(250))
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.performanceRate == 0)
    let beforeHold = try #require(model.playbackSnapshot?.a.sourceFrame)
    _ = model.playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.sourceFrame == beforeHold)
    #expect(model.playbackSnapshot?.a.phase == .playing)
    send(.ended, 0.49, 0.31)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(abs(try #require(model.playbackSnapshot?.a.sourceFrame) - 95040) < 0.00001)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true])
@MainActor func stoppedWaveformDragSeeksOrEditsGridAccordingToMode(snap: Bool, beatFix: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    #expect(!model.performance.snapPlayingWaveform)
    model.performance.snapPlayingWaveform = snap
    model.jump(track.analysis.sampleRate, deck: .a, quantized: false)
    await model.playback.flushSourcePreparations()
    model.pressPlay(deck: .a, vinylStop: false)
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    let atStop = try #require(model.playbackSnapshot?.a.sourceFrame)
    try #require(atStop >= track.analysis.sampleRate)
    model.pressPlay(deck: .a, vinylStop: false)
    _ = model.playback.core.renderOffline(frames: 4096)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.phase == .paused)
    #expect(model.playbackSnapshot?.a.sourceFrame == atStop)
    let originalGrid = try #require(model.grid(.a))
    if beatFix { model.toggleGridEditing(deck: .a) }
    let target = 1234.5
    let span = track.analysis.sampleRate * 2
    let drag = beatFix ? -target : (model.viewport[.a] ?? atStop) - target
    let lift = 0.2 + drag / span
    let gesture = WaveformGestureSession()
    func send(_ phase: SurfaceEvent.Phase, x: Double) {
        gesture.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.6)], ending: phase == .ended ? [1] : [],
                             referenceWidth: 800), model: model, deck: .a, span: span)
    }
    send(.began, x: 0.2)
    send(.moved, x: (0.2 + lift) / 2)
    send(.ended, x: lift)
    await model.playback.flushSourcePreparations()
    await model.flushWrites()
    _ = model.playback.core.renderOffline(frames: 2048)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.phase == .paused)
    let editedGrid = try #require(model.playbackSnapshot?.a.grid)
    let restartPosition = beatFix ? atStop : (atStop + target) / 2
    if beatFix {
        #expect(editedGrid.anchorFrame > originalGrid.anchorFrame)
        #expect(editedGrid.bpm == originalGrid.bpm)
        model.toggleGridEditing(deck: .a)
    } else {
        #expect(editedGrid == originalGrid)
        #expect(abs(try #require(model.viewport[.a]) - restartPosition) < 0.0001)
    }
    #expect(abs(try #require(model.playbackSnapshot?.a.sourceFrame) - restartPosition) < 0.0001)
    model.pressPlay(deck: .a, vinylStop: false)
    await model.playback.flushSourcePreparations()
    let restarted = try #require(model.playback.core.snapshot()?.a)
    #expect(restarted.phase == .playing && restarted.synced)
    #expect(abs(restarted.sourceFrame - restartPosition) < 0.0001)
    await model.finishForShutdown()
}

@Test(arguments: [false, true])
@MainActor func playingWaveformDropUsesTheSnapOption(snap: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    model.performance.snapPlayingWaveform = snap
    model.pressPlay(deck: .a, vinylStop: false)
    await model.playback.flushSourcePreparations()
    let gesture = WaveformGestureSession()
    let span = track.analysis.sampleRate * 2
    for (phase, x): (SurfaceEvent.Phase, Double) in [(.began, 0.8), (.moved, 0.5), (.ended, 0.49)] {
        gesture.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.6)], ending: phase == .ended ? [1] : []),
                       model: model, deck: .a, span: span)
    }
    await model.playback.flushSourcePreparations()
    let result = try #require(model.playback.core.snapshot())
    #expect(result.a.phase == .playing && !result.a.touchActive && result.a.synced)
    let target = (0.8 - 0.5) * span
    if snap {
        #expect(abs(try #require(result.syncPhaseError(.a))) < 0.001)
        #expect(abs(result.a.sourceFrame - target) > 1)
    } else {
        #expect(abs(result.a.sourceFrame - target) < 0.0001)
    }
    await model.finishForShutdown()
}

@Test(arguments: [true, false]) @MainActor
func stoppedWaveformDragParksAtLastMoveAndZ1StartsThere(synced: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    if !synced { model.toggleSync(deck: .a) }
    let span = track.analysis.sampleRate * 16
    let session = WaveformGestureSession()
    func send(_ phase: SurfaceEvent.Phase, _ x: Double) {
        session.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)], ending: phase == .ended ? [1] : []),
                       model: model, deck: .a, span: span)
    }
    send(.began, 0.9)
    send(.moved, 0.2)
    send(.ended, 0.19)
    let target = (0.9 - 0.2) * span
    let reports = try ([0, 2, 0x12, 0x12] as [UInt8]).map { try performanceZ1Report(buttons: $0) }
    model.receiveZ1Reports(reports, refresh: model.refreshPlayback)
    await model.playback.flushSourcePreparations()
    let state = try #require(model.playback.core.snapshot()?.a)
    #expect(state.phase == .playing && !state.touchActive && state.synced == synced)
    #expect(abs(state.sourceFrame - target) < 0.0001)
    // The seek lands at 11.2 seconds. Render through the next click at 11.5 seconds.
    var peak: Float = 0
    for _ in 0..<128 {
        let audio = model.playback.core.renderOffline(frames: 128)
        peak = max(peak, audio.left.map(abs).max() ?? 0)
    }
    #expect(peak > 0.00001)
    #expect((model.playback.core.snapshot()?.a.sourceFrame ?? 0) > target)
    await model.finishForShutdown()
}

@Test(arguments: [
    "hold", "lift", "late", "late-lift", "late-mid-slice", "late-wrap",
    "late-reverse", "late-reverse-lift", "late-pitch-up", "late-pitch-down",
    "armed-lift", "busy-armed-lift", "busy-armed-reverse-lift",
    "backlog-armed-lift", "backlog-armed-reverse-lift",
    "local-rate-armed-lift", "local-rate-armed-reverse-lift",
]) @MainActor
func originalZ1StopThenColdSliceMoveHonoursHoldOrLift(action: String) async throws {
    let delayed = action.hasPrefix("late")
    let liftsEarly = action.hasSuffix("lift")
    let liftsAfterArming = action.contains("armed")
    let fillsLiveQueue = action.hasPrefix("busy")
    let deferredPeerRate = action.hasPrefix("backlog")
    let deferredLocalRate = action.hasPrefix("local-rate")
    let deferredRateDeck: DeckID? = deferredLocalRate ? .a : deferredPeerRate ? .b : nil
    let cancelsBeforeArming = liftsEarly && !liftsAfterArming
    let family: SuperSlicerFamily? =
        action.contains("reverse") ? .turntablism : action.contains("pitch") ? .pitch : nil
    let row = action.hasSuffix("pitch-up") ? 0.1 : family != nil ? 0.9 : 0.5
    let sliceRate: Double = switch action {
    case "late-reverse", "late-reverse-lift", "busy-armed-reverse-lift",
        "backlog-armed-reverse-lift", "local-rate-armed-reverse-lift": -1
    case "late-pitch-up": 5468.0 / 4096
    case "late-pitch-down": 0.75
    default: 1
    }
    let (model, root, track) = try await loadPlayheadFixture(streaming: true, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: track.id, deck: .a)
    await model.playbackLoads?.value
    let playback = model.playback
    let core = playback.core
    let rate = track.analysis.sampleRate
    let span = 16 * rate
    let coldFrame = 12 * rate
    let peer = try PCMAsset(
        interleavedStereo: Array(repeating: [Float(0.25), 0], count: 120_000).flatMap { $0 },
        sampleRate: deferredPeerRate ? rate : core.sampleRate)
    if deferredPeerRate {
        try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: peer, synced: false)
        try playback.play(.b)
    } else {
        let peerID = try core.load(peer, deck: .b, grid: nil, synced: false)
        try core.play(deck: .b, generation: peerID)
    }
    try playback.perform(.loop, deck: .a, value: 0, end: span)
    await playback.flushSourcePreparations()

    var startup = Z1AccessoryProtocol.Startup()
    for id in UInt8(0xd0)...0xd2 {
        _ = try startup.consume(.init(reportID: id, payload: Array(repeating: 0xff, count: 32)))
    }
    model.applyZ1ConnectionState("Z1", mapper: startup.controlMapper)
    func hardware(_ buttons: UInt8...) throws {
        model.receiveZ1Reports(try buttons.map { try performanceZ1Report(buttons: $0) }, refresh: model.refreshPlayback)
    }
    try hardware(0, 0x10, 0)
    model.setMixer(.crossfader, value: 1)
    model.setMixer(.cueBlend, value: 0)
    model.setMixer(.monitor, value: 1)
    _ = core.renderBusesOffline(frames: 512)
    let peerOnly = core.renderBusesOffline(frames: 128)
    try #require(peerOnly.left.allSatisfy { $0 > 0 })
    model.performance.slicerQuantize = true
    model.refreshPlayback()
    if let family { model.selectSuperSlicerFamily(family, deck: .a) }
    else { model.toggleFreeze(deck: .a) }
    model.viewport[.a] = span / 2
    let gesture = WaveformGestureSession()
    func send(_ phase: SurfaceEvent.Phase, x: Double, y: Double = 0.5) {
        gesture.handle(
            .init(phase: phase, points: [.init(id: 1, x: x, y: y)], ending: phase == .ended ? [1] : []),
            model: model, deck: .a, span: span, superSlicerEnabled: family != nil)
    }
    send(.began, x: 0.04, y: family == .turntablism ? row : 0.5)
    await playback.flushSourcePreparations()
    try #require(core.snapshot()?.a.jumpPending == true)
    try hardware(2, 0x12, 2)
    try #require(core.snapshot()?.a.slicePlayPromoted == true)
    try hardware(0x12, 2)
    let parked = try #require(core.snapshot())
    try #require(parked.a.phase == .paused && !parked.a.jumpPending && parked.a.loopEnabled)
    let preparations = playback.sourcePreparationRequests
    send(.moved, x: 0.8, y: row)
    try #require(playback.preparingSourceDecks.contains(.a))
    #expect(playback.sourcePreparationRequests > preparations)
    #expect(core.snapshot()?.a.sourceFrame == parked.a.sourceFrame)
    #expect(core.snapshot()?.a.jumpPending == false)
    let loading = core.renderBusesOffline(frames: 128)
    #expect(loading.left == peerOnly.left && loading.right == peerOnly.right)
    #expect(loading.cueLeft.allSatisfy { $0 == 0 } && loading.cueRight.allSatisfy { $0 == 0 })
    let originalDeadline = ceil(parked.masterBeat * 4) / 4
    if delayed {
        let missedFrames = switch action {
        case "late-reverse", "late-reverse-lift": Int(core.sampleRate / 2) - 256
        case "late-mid-slice": Int(core.sampleRate / 2) + 256
        case "late-wrap": Int(core.sampleRate * 2) + 256
        default: 256
        }
        var clock = try #require(core.snapshot())
        let frames = Int(ceil((originalDeadline - clock.masterBeat) * 60 / clock.masterBPM * core.sampleRate))
        try #require(frames > 0 && frames <= 6000)
        for offset in stride(from: 0, to: frames + missedFrames, by: 128) {
            let block = core.renderBusesOffline(frames: min(128, frames + missedFrames - offset))
            #expect(block.cueLeft.allSatisfy { $0 == 0 } && block.cueRight.allSatisfy { $0 == 0 })
            #expect(block.left.elementsEqual(peerOnly.left.prefix(block.left.count)))
            #expect(block.right.elementsEqual(peerOnly.right.prefix(block.right.count)))
        }
        clock = try #require(core.snapshot())
        #expect(clock.masterBeat > originalDeadline)
        #expect(clock.a.sourceFrame == parked.a.sourceFrame && !clock.a.jumpPending)
        #expect(playback.preparingSourceDecks.contains(.a))
    }
    if cancelsBeforeArming { send(.ended, x: 0.8, y: row) }
    await playback.flushSourcePreparations()

    let armed = try #require(core.snapshot())
    #expect(armed.a.touchActive == !cancelsBeforeArming)
    let resumedLate = delayed && !liftsEarly
    let elapsed = resumedLate ? (armed.masterBeat - originalDeadline) * 60 / armed.masterBPM * rate : 0
    let sliceWidth = span / 8
    let startOffset = sliceRate < 0 ? sliceWidth - 1 : 0
    let offset = (startOffset + elapsed * sliceRate).truncatingRemainder(dividingBy: sliceWidth)
    let sliceOffset = offset < 0 ? offset + sliceWidth : offset
    if resumedLate {
        #expect(armed.a.phase == .playing && !armed.a.jumpPending)
        #expect(abs(armed.a.sourceFrame - (coldFrame + sliceOffset)) <= 1)
    } else {
        #expect(armed.a.jumpPending == !cancelsBeforeArming)
        let deadline = delayed ? (floor(armed.masterBeat * 4) + 1) / 4 : originalDeadline
        if !cancelsBeforeArming {
            #expect(armed.a.pendingJumpFrame == coldFrame && armed.a.pendingJumpBeat == deadline)
        }
        let wait = Int(ceil((deadline - armed.masterBeat) * 60 / armed.masterBPM * core.sampleRate))
        try #require(wait > 0 && wait <= 6000)
        let silentFrames = liftsAfterArming ? wait - 32 : wait
        for offset in stride(from: 0, to: silentFrames, by: 128) {
            let block = core.renderBusesOffline(frames: min(128, silentFrames - offset))
            #expect(block.cueLeft.allSatisfy { $0 == 0 } && block.cueRight.allSatisfy { $0 == 0 })
            #expect(block.left.elementsEqual(peerOnly.left.prefix(block.left.count)))
        }
        if liftsAfterArming {
            try #require(core.snapshot()?.a.jumpPending == true)
            if let deferredRateDeck {
                for _ in 0..<127 { try core.setMixer(.high, value: 1) }
                #expect(throws: TransportError.queueFull) { try core.setMixer(.high, value: 1) }
                try playback.setFreeRate(1.05, deck: deferredRateDeck)
                for _ in 0..<127 { try core.setMixer(.high, value: 1) }
                #expect(throws: TransportError.queueFull) { try core.setMixer(.high, value: 1) }
                try playback.perform(.touch, deck: .a, value: SourceControl.superSlicerReleaseValue, enabled: false)
            } else if fillsLiveQueue {
                for _ in 0..<127 { try core.setMixer(.high, value: 1) }
                // Submit the waveform lift without idle maintenance draining the queue.
                let lift = SourceControl.performance(
                    .touch, .a, armed.a.generation, value: SourceControl.superSlicerReleaseValue,
                    end: 0, enabled: false, quantum: 0)
                do { try core.submit(lift) }
                catch { Issue.record("The render queue rejected the waveform lift: \(error)") }
            } else {
                send(.ended, x: 0.8, y: row)
            }
        }
    }
    let onset = core.renderBusesOffline(frames: 128)
    #expect(onset.left == peerOnly.left && onset.right == peerOnly.right)
    #expect(onset.cueLeft.contains { abs($0) > 0.00001 } == !liftsEarly)
    if !liftsEarly {
        let sounding = try #require(core.snapshot()?.a)
        #expect(sounding.phase == .playing && !sounding.jumpPending)
        #expect(abs(sounding.sourceFrame - (coldFrame + sliceOffset + 128 * rate / core.sampleRate * sliceRate)) <= 1)
        send(.ended, x: 0.8, y: row)
        await playback.flushSourcePreparations()
    }
    #expect(core.snapshot()?.a.phase == .paused && core.snapshot()?.a.touchActive == false)
    if liftsAfterArming {
        #expect(core.snapshot()?.a.sourceFrame == parked.a.sourceFrame)
        #expect(onset.cueLeft.allSatisfy { $0 == 0 } && onset.cueRight.allSatisfy { $0 == 0 })
        if fillsLiveQueue { send(.ended, x: 0.8, y: row) }
    }
    if let deferredRateDeck {
        #expect(core.snapshot()?[deferredRateDeck].freeRate == 1)
        playback.maintainControlState()
        #expect(core.snapshot()?[deferredRateDeck].freeRate == 1.05)
        send(.ended, x: 0.8, y: row)
    }
    #expect(playback.sourcePreparationFailures == 0 && !core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}


@Test(arguments: [false, true], [false, true]) @MainActor
func overviewContactInterruptsAThrowWithoutOldLanding(playing: Bool, streaming: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: streaming, prepared: true, outputRate: 44_100)
    defer { try? FileManager.default.removeItem(at: root) }
    model.loadPreparedTrack(trackID: track.id, deck: .a, sourceURL: nil, nativeMetadata: nil,
                            nativeLoadOwner: nil, sourceFrame: 3 * track.analysis.sampleRate)
    await model.playbackLoads?.value
    if playing { try model.playback.play(.a) }
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    let wave = WaveformGestureSession()
    let rate = track.analysis.sampleRate
    let time = ProcessInfo.processInfo.systemUptime
    func detail(_ phase: SurfaceEvent.Phase, x: Double, t: Double) {
        wave.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)],
                          ending: phase == .ended ? [1] : [], timestamp: time + t),
                    model: model, deck: .a, span: rate * 2)
    }
    detail(.began, x: 0.5, t: 0)
    for (i, x) in [0.52, 0.545, 0.575].enumerated() {
        detail(.moved, x: x, t: Double(i + 1) * 0.012)
        _ = model.playback.core.renderOffline(frames: 256)
    }
    detail(.ended, x: 0.59, t: 0.048)
    let released = ProcessInfo.processInfo.systemUptime
    wave.displayFrame(at: released + 0.020)
    try #require(model.waveformThrowCancellations[.a] != nil)
    let stripe = StripeGestureSession()
    let frames = Double(track.analysis.frameCount)
    func overview(_ phase: SurfaceEvent.Phase, x: Double) {
        let point = SurfacePoint(id: 2, x: x, y: 0.5)
        stripe.handle(.init(phase: phase, points: [point], ending: phase == .ended ? [point.id] : []),
                      model: model, deck: .a, visibleSeconds: 2, width: 400, height: 40) { _ in }
    }
    overview(.began, x: 0.7)
    overview(.moved, x: 0.8)
    let selected = try #require(model.viewport[.a])
    #expect(abs(selected - 0.8 * frames) < 0.001)
    #expect(model.waveformThrowCancellations[.a] == nil && model.waveformDragOwners[.a] == nil)
    wave.displayFrame(at: released + 0.1)
    #expect(model.viewport[.a] == selected)
    overview(.ended, x: 0.8)
    wave.displayFrame(at: released + 10)
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(abs(try #require(model.viewport[.a]) - selected) < 0.001)
    let state = try #require(model.playback.core.snapshot()?.a)
    #expect(!state.touchActive)
    if playing {
        #expect(state.phase == .playing)
        #expect(model.releasedStripePreviews.contains(.a))
    } else {
        #expect(state.phase == .paused || state.phase == .ready)
        #expect(abs(state.sourceFrame - selected) < 0.001)
    }
    await model.finishForShutdown()
}
