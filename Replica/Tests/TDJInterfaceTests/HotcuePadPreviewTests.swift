import Foundation
import Testing
@testable import TDJCore
@testable import TDJInterface

@MainActor private func hotcueFixture(root: URL, preparedAsset: PCMAsset? = nil) async throws -> (ReplicaModel, Track) {
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "hotcue-fixture", configurationID: "fixture", contentSHA256: String(repeating: "a", count: 64),
        sampleRate: 8000, frameCount: 32000, channelCount: 2, waveformFramesPerBin: 80, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Hotcue fixture", mediaFilename: "fixture.wav", analysis: analysis)
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let playback = try PlaybackController(offline: true, sampleRate: 8000)
    let model = try ReplicaModel(root: root, playback: playback, automaticTraktorSources: [])
    let asset = try preparedAsset ?? PCMAsset(interleavedStereo: [Float](repeating: 0.2, count: 64000), sampleRate: 8000)
    try await playback.load(track: track, store: store, deck: .a, preparedAsset: asset, synced: true)
    model.loaded[.a] = track.id
    model.refreshPlayback()
    return (model, track)
}

@Test(arguments: [
    (false, false, false, false), (true, false, false, false),
    (false, true, false, false), (false, true, true, false), (true, true, false, false), (true, true, true, false),
    (false, true, false, true), (false, true, true, true), (true, true, false, true), (true, true, true, true),
], [(false, false), (false, true), (true, false), (true, true)]) @MainActor
func hotcuePreviewLiftReachesFirstCallbackUnderMixerLoad(
    sourcePath: (streamed: Bool, slicing: Bool, flux: Bool, priorSlice: Bool), scenario: (queued: Bool, pendingRate: Bool)
) async throws {
    let (queued, pendingRate) = scenario
    let (streamed, slicing, flux, priorSlice) = sourcePath
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let pcm = Array(repeating: [Float(0.2), Float(0)], count: 32000).flatMap { $0 }
    let url = root.appendingPathComponent("hotcue.pcm")
    if streamed { try pcm.withUnsafeBytes { try Data($0).write(to: url) } }
    let cue = 18000.5
    let loopEnd = slicing ? cue + 2000 : nil
    let reference = try PCMAsset(
        interleavedStereo: Array(repeating: [Float(0), Float(0.2)], count: 32000).flatMap { $0 }, sampleRate: 8000)

    var models: [ReplicaModel] = []
    for name in ["loaded", "control"] {
        let source = try streamed ? PCMAsset(streamedFile: url, frames: 32000, sampleRate: 8000, outputSampleRate: 8000)
            : PCMAsset(interleavedStereo: pcm, sampleRate: 8000)
        let (model, track) = try await hotcueFixture(
            root: root.appendingPathComponent(name), preparedAsset: source)
        let playback = model.playback
        if !queued { try playback.setSync(false, deck: .a) }
        if flux { try playback.perform(.flux, deck: .a) }
        if priorSlice { try playback.perform(.loop, deck: .a, value: 8000, end: 12000) }
        try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: reference, synced: true)
        try playback.play(.b)
        try playback.core.setMixer(.cueBlend, value: 0)
        try playback.core.setMixer(.cue, value: 1, deck: .a)
        _ = playback.core.renderBusesOffline(frames: 3980)
        model.refreshPlayback()
        if slicing { model.toggleFreeze(deck: .a) }
        model.performance.quantize = 1
        model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: loopEnd)]
        let waveform = WaveformGestureSession()
        let finger = SurfacePoint(id: 1, x: 0.3, y: 0.5)
        if priorSlice {
            model.viewport[.a] = 10000
            model.performance.slicerQuantize = queued
            waveform.handle(.init(phase: .began, points: [finger], ending: []), model: model,
                            deck: .a, span: 4000, superSlicerEnabled: false)
            await playback.flushSourcePreparations()
            let slice = try #require(playback.core.snapshot()?.a)
            try #require(slice.touchActive && slice.jumpPending == queued)
            if !queued {
                let sounding = playback.core.renderBusesOffline(frames: 128)
                #expect(sounding.cueLeft.contains { $0 > 0.01 })
            }
        }
        model.pressHotcuePad(slot: 0, deck: .a)
        await playback.flushSourcePreparations()
        if priorSlice {
            waveform.handle(.init(phase: .ended, points: [finger], ending: [1]), model: model,
                            deck: .a, span: 4000, superSlicerEnabled: false)
            let pad = try #require(playback.core.snapshot()?.a)
            #expect(model.hotcuePreviewContacts[.a] != nil && !pad.jumpPending)
            #expect(pad.loopStart >= 18000 && pad.sourceFrame >= 18000)
        }
        if !queued {
            let preview = playback.core.renderBusesOffline(frames: 128)
            #expect(preview.cueLeft.contains { $0 > 0.01 })
        }
        playback.maintainControlState()
        let held = try #require(playback.core.snapshot())
        try #require(held.a.touchActive && held.a.phase == (queued ? .queued : .playing))
        try #require(held.a.loopEnabled == slicing && held.a.fluxEnabled == flux)
        try #require(held.b.phase == .playing)
        models.append(model)
    }

    let actual = models[0].playback
    let control = models[1].playback
    defer { actual.stopAudio(); control.stopAudio() }
    let before = try #require(actual.core.snapshot())
    for _ in 0..<127 { try actual.core.setMixer(.high, value: 1) }
    #expect(throws: TransportError.queueFull) { try actual.core.setMixer(.high, value: 1) }
    if pendingRate {
        try actual.setFreeRate(1.1, deck: .b)
        for _ in 0..<127 { try actual.core.setMixer(.high, value: 1) }
        #expect(throws: TransportError.queueFull) { try actual.core.setMixer(.high, value: 1) }
    }
    for playback in [actual, control] {
        let generation = try #require(playback.generations[.a])
        if let loopEnd {
            try playback.parkSlicingHotcue(deck: .a, generation: generation, cue: cue, loopEnd: loopEnd)
        } else {
            try playback.finishCueContact(deck: .a, generation: generation, cue: cue, continuePlaying: false,
                                          previewOnly: true)
        }
    }
    let pressured = actual.core.renderBusesOffline(frames: 128)
    let onTime = control.core.renderBusesOffline(frames: 128)
    #expect(pressured.left == onTime.left && pressured.right == onTime.right)
    #expect(pressured.cueLeft == onTime.cueLeft && pressured.cueRight == onTime.cueRight)
    let after = try #require(actual.core.snapshot())
    #expect(after.a.phase == .paused && !after.a.touchActive && after.a.sourceFrame == cue)
    #expect(after.a.loopEnabled == slicing && after.a.fluxEnabled == flux)
    if slicing {
        #expect(before.a.loopStart != cue && after.a.loopStart == before.a.loopStart && after.a.loopEnd == before.a.loopEnd)
    }
    #expect(after.b.sourceFrame == before.b.sourceFrame + 128)
    #expect(!actual.core.streamingSummary().continuityFailed)
}

@Test @MainActor func occupiedHotcuePadPreviewsUntilItsOwnRelease() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let cue = track.analysis.sampleRate + 87.25
    let replacement = cue + track.analysis.sampleRate
    model.performance.cues[track.id] = [0: .init(frame: cue), 1: .init(frame: replacement)]
    model.pressHotcuePad(slot: 0, deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.sourceFrame == cue)
    #expect(model.playbackSnapshot?.a.touchActive == true)
    let play = DeckPlaybackButton(model: model, deck: .a).presentation
    #expect(play.action == .play && !play.highlighted)
    _ = model.playback.core.renderOffline(frames: 1024)
    model.refreshPlayback()
    #expect((model.playbackSnapshot?.a.sourceFrame ?? 0) > cue)

    model.pressHotcuePad(slot: 1, deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.sourceFrame == replacement)
    #expect(!model.finishHotcuePad(slot: 0, deck: .a))
    #expect(model.playbackSnapshot?.a.phase == .playing)
    #expect(model.finishHotcuePad(slot: 1, deck: .a))
    #expect(model.playbackSnapshot?.a.phase == .paused)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.sourceFrame == replacement)

    model.pressHotcuePad(slot: 0, deck: .a)
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    let beforePlay = try #require(model.playbackSnapshot)
    model.pressPlay(deck: .a, vinylStop: false)
    #expect(model.playbackSnapshot?.a.phase == .playing)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.sourceFrame == beforePlay.a.sourceFrame)
    #expect(model.playbackSnapshot?.masterBeat == beforePlay.masterBeat)
    #expect(!model.finishHotcuePad(slot: 0, deck: .a))
    let generation = try #require(playback.generations[.a])
    for synced in [false, true] {
        try playback.core.setSync(synced, deck: .a, generation: generation)
        playback.core.processControlsWhileIdle()
        for size in [0.25, 0.5, 1, 4] {
            model.performance.quantize = size
            _ = playback.core.renderOffline(frames: 73)
            model.refreshPlayback()
            let before = try #require(model.playbackSnapshot)
            model.pressHotcuePad(slot: 1, deck: .a)
            model.refreshPlayback()
            let after = try #require(model.playbackSnapshot)
            #expect(after.a.phase == .playing && after.a.synced == synced)
            #expect(after.a.sourceFrame == replacement && !after.a.jumpPending)
            #expect(after.masterBeat == before.masterBeat)
            #expect(!model.finishHotcuePad(slot: 1, deck: .a))
            #expect(model.playbackSnapshot?.a.sourceFrame == replacement)
        }
    }
    try playback.perform(.loop, deck: .a, value: 12000, end: 20000)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.loopEnabled == true)
    model.pressHotcuePad(slot: 0, deck: .a)
    #expect(model.playbackSnapshot?.a.sourceFrame == cue)
    #expect(!model.finishHotcuePad(slot: 0, deck: .a))
    let outside = try #require(model.playbackSnapshot?.a)
    #expect(outside.phase == .playing && !outside.loopEnabled && !outside.jumpPending)
    #expect(outside.sourceFrame == cue && outside.loopStart == 12000 && outside.loopEnd == 20000)

    try playback.perform(.loop, deck: .a, value: 12000, end: 20000)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.loopEnabled == true)
    model.pressHotcuePad(slot: 1, deck: .a)
    #expect(model.playbackSnapshot?.a.sourceFrame == replacement)
    #expect(!model.finishHotcuePad(slot: 1, deck: .a))
    let inside = try #require(model.playbackSnapshot?.a)
    #expect(inside.phase == .playing && inside.loopEnabled && !inside.jumpPending)
    #expect(inside.sourceFrame == replacement && inside.loopStart == 12000 && inside.loopEnd == 20000)
    await model.finishForShutdown()
}

@Test(arguments: [90.0, 120.0, 150.0], [false, true])
@MainActor func steadyStutterLoopOffKeepsBothDeckRates(tempo: Double, flux: Bool) async throws {
    let rate = 44_100.0
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = try WorkspaceStore(root: root)
    let playback = try PlaybackController(offline: true, sampleRate: rate)
    defer {
        playback.stopAudio()
        try? FileManager.default.removeItem(at: root)
    }
    let primary = try PCMAsset(interleavedStereo: Array(repeating: [Float(0.2), 0], count: 160_000).flatMap { $0 },
                               sampleRate: rate)
    let peer = try PCMAsset(interleavedStereo: Array(repeating: [Float(0), -0.2], count: 160_000).flatMap { $0 },
                            sampleRate: rate)
    let analysis = AudioAnalysis(
        implementation: "stutter-fixture", configurationID: "fixture", contentSHA256: String(repeating: "b", count: 64),
        sampleRate: rate, frameCount: 160_000, channelCount: 2, waveformFramesPerBin: 80, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Stutter fixture", mediaFilename: "stutter.wav", analysis: analysis)
    try await playback.load(track: track, store: store, deck: .a, preparedAsset: primary, synced: true, recalledKeylock: false)
    try await playback.load(track: track, store: store, deck: .b, preparedAsset: peer, synced: true, recalledKeylock: false)
    playback.setBeatLockEnabled(false)
    try playback.setMasterBPM(tempo)
    try playback.setMixer(.crossfader, value: 0)
    try playback.setMixer(.cueBlend, value: 0)
    try playback.setMixer(.cue, value: 1, deck: .b)
    if flux { try playback.perform(.flux, deck: .a) }
    try playback.perform(.loop, deck: .a, value: 44_100, end: 66_150)
    try playback.play(.a)
    try playback.play(.b)
    await playback.flushSourcePreparations()
    for _ in 0..<8 { _ = playback.core.renderBusesOffline(frames: 128) }
    try playback.perform(.touch, deck: .a, value: 57_881, end: 60_638, touchRate: 1, restoresRetainedLoop: true)
    await playback.flushSourcePreparations()
    for _ in 0..<4 { _ = playback.core.renderBusesOffline(frames: 128) }
    let held = try #require(playback.core.snapshot())
    try #require(held.a.touchActive && held.a.loopEnabled && held.a.synced && held.b.synced)
    try playback.perform(.loop, deck: .a, enabled: false, quantum: 1)
    await playback.flushSourcePreparations()
    let atOff = try #require(playback.core.snapshot())
    #expect(atOff.a.sourceFrame == held.a.sourceFrame && atOff.b.sourceFrame == held.b.sourceFrame)
    #expect(!atOff.a.loopEnabled && !atOff.a.touchActive && !atOff.a.jumpPending)
    let tailFrames = 65_536
    for block in 0..<(tailFrames / 128) {
        let audio = playback.core.renderBusesOffline(frames: 128)
        #expect(audio.left.allSatisfy { $0 > 0 } && audio.right.allSatisfy { $0 == 0 })
        #expect(audio.cueLeft.allSatisfy { $0 == 0 } && audio.cueRight.allSatisfy { $0 < 0 })
        if block == 0 {
            try playback.perform(.touch, deck: .a, value: SourceControl.superSlicerReleaseValue, enabled: false)
            await playback.flushSourcePreparations()
        }
    }
    let end = try #require(playback.core.snapshot())
    let expected = Double(tailFrames) * tempo / 120
    #expect(abs(end.a.sourceFrame - atOff.a.sourceFrame - expected) < 1e-6)
    #expect(abs(end.b.sourceFrame - atOff.b.sourceFrame - expected) < 1e-6)
    #expect(end.a.phase == .playing && end.b.phase == .playing && end.a.synced && end.b.synced)
}

@Test(arguments: [false, true], [false, true])
@MainActor func playingStoredLoopPadSeeksWithoutInstallingTheSavedBounds(frozen: Bool, flux: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let savedStart = 8000.5
    let savedEnd = 12000.5
    model.performance.cues[track.id] = [0: .init(frame: savedStart, loopEnd: savedEnd)]
    model.performance.quantize = 4
    if flux { try playback.perform(.flux, deck: .a) }
    try playback.play(.a)
    _ = playback.core.renderOffline(frames: 13300)
    model.refreshPlayback()
    if frozen { model.toggleFreeze(deck: .a) }
    #expect(model.usesHeldStoredLoopPad(deck: .a, phase: .playing, braking: false))

    model.pressHotcuePad(slot: 0, deck: .a)
    #expect(!model.finishHotcuePad(slot: 0, deck: .a))
    let noLoop = try #require(model.playbackSnapshot?.a)
    #expect(noLoop.sourceFrame == savedStart && noLoop.synced && noLoop.phase == .playing)
    #expect(!noLoop.loopEnabled && !noLoop.jumpPending)
    #expect(model.frozen.contains(.a) == frozen && noLoop.fluxEnabled == flux)

    if frozen { model.toggleFreeze(deck: .a) }
    try playback.perform(.loop, deck: .a, value: 10000, end: 15000)
    _ = playback.core.renderOffline(frames: 600)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.loopEnabled == true)
    if frozen { model.toggleFreeze(deck: .a) }
    model.pressHotcuePad(slot: 0, deck: .a)
    #expect(!model.finishHotcuePad(slot: 0, deck: .a))
    let outside = try #require(model.playbackSnapshot?.a)
    #expect(outside.phase == .playing && !outside.loopEnabled && !outside.jumpPending)
    #expect(outside.sourceFrame == savedStart && outside.loopStart == 10000 && outside.loopEnd == 15000)
    #expect(model.frozen.contains(.a) == frozen && outside.fluxEnabled == flux)

    model.cue(slot: 0, deck: .a, quantized: false)
    let recalled = try #require(model.playbackSnapshot?.a)
    #expect(recalled.loopEnabled && recalled.loopStart == savedStart && recalled.loopEnd == savedEnd)
    await model.finishForShutdown()
}

@Test(arguments: [(false, true), (true, false), (true, true)],
      [(false, false), (false, true), (true, false), (true, true)])
@MainActor func stoppedStoredLoopPadPreviewsAndHonorsPlayHandoff(
    deck: (preparedLoop: Bool, flux: Bool), gesture: (hasReference: Bool, promote: Bool)
) async throws {
    let (preparedLoop, flux) = deck
    let (hasReference, promote) = gesture
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let cue = 9011.5
    model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: cue + 4000)]
    model.performance.quantize = 1
    if preparedLoop { try playback.perform(.loop, deck: .a, value: 10000, end: 15000) }
    if flux { try playback.perform(.flux, deck: .a) }
    if hasReference {
        let silence = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 64000), sampleRate: 8000)
        try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: silence, synced: true)
        try playback.play(.b)
        _ = playback.core.renderOffline(frames: 4210)
    }
    model.refreshPlayback()

    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    if !hasReference {
        _ = playback.core.renderOffline(frames: 67)
        model.refreshPlayback()
    }
    let preview = try #require(model.playbackSnapshot?.a)
    let entry = preparedLoop ? 10000 : hasReference ? 8000 : cue
    let preRoll = 255.0 * 8000 / 44100
    let auditionProgress = preparedLoop ? 67 - preRoll : 67
    #expect(preview.phase == (hasReference ? .queued : .playing))
    #expect(abs(preview.sourceFrame - (entry + (hasReference ? 0 : auditionProgress))) < 0.00001)
    #expect(preview.touchActive && preview.fluxEnabled == flux && preview.loopEnabled == preparedLoop)
    if preparedLoop { #expect(preview.loopStart == 10000 && preview.loopEnd == 15000) }
    #expect(DeckPlaybackButton(model: model, deck: .a).presentation.action == .play)

    if promote { model.pressPlay(deck: .a, vinylStop: false) }
    let exitsOnLift = promote && preparedLoop && flux
    #expect(model.finishHotcuePad(slot: 0, deck: .a) == (!promote || preparedLoop))
    let after = try #require(model.playbackSnapshot?.a)
    #expect(!after.touchActive && after.fluxEnabled == flux)
    #expect(after.loopEnabled == (preparedLoop && !(exitsOnLift && hasReference)))
    #expect(after.jumpPending == (exitsOnLift && !hasReference))
    if preparedLoop && after.loopEnabled { #expect(after.loopStart == 10000 && after.loopEnd == 15000) }
    #expect(after.sourceFrame == (promote ? preview.sourceFrame : cue))
    #expect(after.phase == (promote ? preview.phase : .paused))
    if promote { #expect(after.targetBeat == preview.targetBeat) }

    if hasReference { _ = playback.core.renderOffline(frames: 3822) }
    model.refreshPlayback()
    let final = try #require(model.playbackSnapshot?.a)
    #expect(final.phase == (promote ? .playing : .paused))
    if hasReference && promote {
        let expected = entry + 32 + (preparedLoop && !exitsOnLift ? preRoll.rounded() - preRoll : 0)
        #expect(final.lastStartOutputFrame == 8000 && abs(final.sourceFrame - expected) < 0.00001)
    }
    if exitsOnLift && !hasReference {
        #expect(DeckPlaybackButton(model: model, deck: .a).presentation.action == .stop)
        _ = playback.core.renderOffline(frames: 3933)
        model.refreshPlayback()
        #expect(model.playbackSnapshot?.a.loopEnabled == true)
        _ = playback.core.renderOffline(frames: 1)
        model.refreshPlayback()
        #expect(model.playbackSnapshot?.a.loopEnabled == false)
        let resumed = try #require(model.playbackSnapshot?.a.sourceFrame)
        #expect(abs(resumed - (12001 + preRoll.rounded() - preRoll)) < 0.00001)
    }
    await model.finishForShutdown()
}

@Test @MainActor func promotedUnsyncedHotcueExitsTheLoopAtTheProjectedFrame() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    try playback.setSync(false, deck: .a)
    try playback.perform(.loop, deck: .a, value: 10000, end: 15000)
    try playback.perform(.flux, deck: .a)
    model.performance.cues[track.id] = [0: .init(frame: 18000, loopEnd: 22000)]
    model.refreshPlayback()
    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    _ = playback.core.renderOffline(frames: 500)
    model.refreshPlayback()
    model.pressPlay(deck: .a, vinylStop: false)
    #expect(model.finishHotcuePad(slot: 0, deck: .a))
    #expect(model.playbackSnapshot?.a.jumpPending == true)
    _ = playback.core.renderOffline(frames: 93)
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.loopEnabled == true)
    _ = playback.core.renderOffline(frames: 1)
    model.refreshPlayback()
    let released = try #require(model.playbackSnapshot?.a)
    #expect(released.phase == .playing && !released.loopEnabled && !released.jumpPending)
    let exitFrame = (58140.0 - 255) * 8000 / 44100 + 47
    #expect(abs(released.sourceFrame - exitFrame) < 0.00001)
    await model.finishForShutdown()
}

@Test(arguments: [(0.8, 318, 419430), (1.25, 204, 655360), (1.5, 170, 786432)])
@MainActor func preparedLoopAuditionUsesTheSelectedVarispeed(
    replay: (speed: Double, referenceLead: Double, fixedStep: Double)
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let cue = 18000.5
    try playback.setSync(false, deck: .a)
    try playback.setKeylock(false, deck: .a)
    try playback.setFreeRate(replay.speed, deck: .a)
    try playback.perform(.loop, deck: .a, value: 10000, end: 15000)
    model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: 22000)]
    model.refreshPlayback()
    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    _ = playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    let held = try #require(model.playbackSnapshot?.a)
    let expected = 10000 - replay.referenceLead * 8000 / 44100 + 128 * replay.fixedStep / 524288
    #expect(held.touchActive && held.loopEnabled && !held.keylock)
    #expect(abs(held.sourceFrame - expected) < 0.00001)
    #expect(model.finishHotcuePad(slot: 0, deck: .a))
    #expect(model.playbackSnapshot?.a.sourceFrame == cue && model.playbackSnapshot?.a.phase == .paused)
    await model.finishForShutdown()
}

@Test(arguments: [false, true])
@MainActor func preparedFileStartAuditionParksBeforeFirstRead(promote: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let cue = 18000.5
    try playback.setSync(false, deck: .a)
    try playback.setKeylock(false, deck: .a)
    try playback.setFreeRate(0.8, deck: .a)
    try playback.perform(.loop, deck: .a, value: 0, end: 4000)
    model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: 22000)]
    model.refreshPlayback()

    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    let lead = playback.core.renderOffline(frames: 16)
    #expect(lead.left.allSatisfy { $0 == 0 } && lead.right.allSatisfy { $0 == 0 })
    model.refreshPlayback()
    let held = try #require(model.playbackSnapshot?.a)
    #expect(held.touchActive && held.loopEnabled && held.sourceFrame == 0)
    #expect(held.preparedPreviewFrame == nil)

    if promote {
        model.pressPlay(deck: .a, vinylStop: false)
        model.pressPlay(deck: .a, vinylStop: false)
    } else {
        #expect(model.finishHotcuePad(slot: 0, deck: .a))
    }
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    let parked = try #require(model.playbackSnapshot?.a)
    #expect(parked.phase == .paused && parked.sourceFrame == (promote ? 0 : cue))
    #expect(parked.loopEnabled && !parked.touchActive)
    let stopped = playback.core.renderOffline(frames: 128)
    #expect(stopped.left.allSatisfy { $0 == 0 } && stopped.right.allSatisfy { $0 == 0 })
    await model.finishForShutdown()
}

@Test(arguments: [false, true])
@MainActor func promotedFluxLiftUsesTheSilentFileStartReport(keylock: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let cue = 18000.5
    try playback.setSync(false, deck: .a)
    try playback.setKeylock(keylock, deck: .a)
    try playback.setFreeRate(0.8, deck: .a)
    try playback.perform(.loop, deck: .a, value: 0, end: 4000)
    try playback.perform(.flux, deck: .a)
    model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: 22000)]
    model.refreshPlayback()

    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    let lead = playback.core.renderOffline(frames: 16)
    #expect(lead.left.allSatisfy { $0 == 0 } && lead.right.allSatisfy { $0 == 0 })
    model.refreshPlayback()
    let held = try #require(model.playbackSnapshot?.a)
    let exit = try #require(held.earlyPreviewExitFrame)
    #expect(held.sourceFrame == 0 && held.preparedPreviewFrame == nil)
    #expect(exit > 0 && exit < 4000)

    model.pressPlay(deck: .a, vinylStop: false)
    #expect(model.finishHotcuePad(slot: 0, deck: .a))
    await playback.flushSourcePreparations()
    let pending = try #require(playback.core.snapshot()?.a)
    #expect(pending.jumpPending && pending.pendingLoopPosition == exit)
    let audio = playback.core.renderOffline(frames: 256)
    #expect(audio.left.contains { $0 != 0 })
    let playing = try #require(playback.core.snapshot()?.a)
    #expect(playing.phase == .playing && !playing.loopEnabled && playing.sourceFrame > exit)
    await model.finishForShutdown()
}

@Test @MainActor func promotedFluxReleaseKeepsItsPrerollThroughTheLoopSeam() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let pcm = [Float](repeating: 0.1, count: 22000) + [Float](repeating: 0.4, count: 42000)
    let asset = try PCMAsset(interleavedStereo: pcm, sampleRate: 8000)
    let (model, track) = try await hotcueFixture(root: root, preparedAsset: asset)
    let playback = model.playback
    try playback.setSync(false, deck: .a)
    try playback.perform(.loop, deck: .a, value: 10000, end: 11000)
    try playback.perform(.flux, deck: .a)
    model.performance.cues[track.id] = [0: .init(frame: 18000, loopEnd: 22000)]
    model.refreshPlayback()
    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    let level = try #require(playback.core.renderOffline(frames: 1016).left.last)
    #expect(level > 0)
    model.refreshPlayback()
    model.pressPlay(deck: .a, vinylStop: false)
    #expect(model.finishHotcuePad(slot: 0, deck: .a))

    let overlap = playback.core.renderOffline(frames: 80)
    model.refreshPlayback()
    let waiting = try #require(model.playbackSnapshot?.a)
    #expect(waiting.loopEnabled && waiting.jumpPending)
    let lowest = try #require(overlap.left.min())
    let endOfOverlap = try #require(overlap.left.suffix(8).min())
    #expect(lowest > level * 0.9)
    #expect(endOfOverlap > level * 2.3)
    _ = playback.core.renderOffline(frames: 40)
    model.refreshPlayback()
    let released = try #require(model.playbackSnapshot?.a)
    #expect(released.phase == .playing && !released.loopEnabled && !released.jumpPending)
    await model.finishForShutdown()
}

@Test(arguments: [(false, false), (true, false), (true, true)])
@MainActor func preparedSavedLoopPreRollKeepsTheQueuedBeatThroughLiftOrCancellation(
    gesture: (promote: Bool, flux: Bool)
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let cue = 18000.5
    try playback.perform(.loop, deck: .a, value: 10000, end: 15000)
    if gesture.flux { try playback.perform(.flux, deck: .a) }
    model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: 22000)]
    model.performance.quantize = 1
    let reference = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 64000), sampleRate: 8000)
    try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: reference, synced: true)
    try playback.play(.b)
    _ = playback.core.renderOffline(frames: 3980)
    model.refreshPlayback()

    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    let preview = playback.core.renderOffline(frames: 12)
    #expect(preview.left.contains { $0 > 0.01 })
    model.refreshPlayback()
    let queued = try #require(model.playbackSnapshot?.a)
    #expect(queued.phase == .queued && queued.sourceFrame == 10000 && queued.targetBeat == 1)

    if gesture.promote {
        model.pressPlay(deck: .a, vinylStop: false)
        #expect(model.playbackSnapshot?.a.phase == .queued && model.playbackSnapshot?.a.targetBeat == 1)
    }
    if gesture.flux {
        #expect(model.finishHotcuePad(slot: 0, deck: .a))
        await playback.flushSourcePreparations()
        let exit = try #require(playback.core.snapshot()?.a)
        #expect(exit.phase == .queued && exit.loopEnabled && exit.jumpPending && exit.targetBeat == 1)
        let audio = playback.core.renderOffline(frames: 64)
        model.refreshPlayback()
        let playing = try #require(model.playbackSnapshot?.a)
        #expect(playing.phase == .playing && !playing.loopEnabled && !playing.jumpPending)
        #expect(playing.lastStartOutputFrame == 4000)
        #expect(abs(playing.sourceFrame - (10064 - 255.0 * 8000 / 44100)) < 0.00001)
        #expect(audio.left.allSatisfy { $0 > 0.01 })
        await model.finishForShutdown()
        return
    }
    if gesture.promote {
        model.pressPlay(deck: .a, vinylStop: false)
    } else {
        #expect(model.finishHotcuePad(slot: 0, deck: .a))
    }
    let audio = playback.core.renderOffline(frames: 64)
    model.refreshPlayback()
    let parked = try #require(model.playbackSnapshot?.a)
    #expect(parked.phase == .paused && parked.sourceFrame == cue)
    #expect(parked.loopEnabled && parked.loopStart == 10000 && parked.loopEnd == 15000)
    #expect(audio.left.suffix(8).allSatisfy { $0 == 0 })
    await model.finishForShutdown()
}

@Test(arguments: [(false, false), (false, true), (true, false), (true, true)],
      [(false, false), (false, true), (true, false), (true, true)])
@MainActor func stoppedFrozenStoredLoopPadPreviewsSnappedBounds(
    deck: (preparedLoop: Bool, flux: Bool), gesture: (hasReference: Bool, promote: Bool)
) async throws {
    let (preparedLoop, flux) = deck
    let (hasReference, promote) = gesture
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    if preparedLoop { try playback.perform(.loop, deck: .a, value: 2000, end: 10000) }
    if flux { try playback.perform(.flux, deck: .a) }
    if hasReference {
        let silence = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 64000), sampleRate: 8000)
        try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: silence, synced: true)
        try playback.play(.b)
        _ = playback.core.renderOffline(frames: 4210)
    }
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.performance.quantize = 1
    model.performance.cues[track.id] = [0: .init(frame: 17000, loopEnd: 19000)]
    #expect(model.usesHeldStoredLoopPad(deck: .a, phase: .ready, braking: false))
    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    model.refreshPlayback()

    let preview = try #require(model.playbackSnapshot?.a)
    #expect(preview.phase == (hasReference ? .queued : .playing) && preview.touchActive && preview.loopEnabled)
    #expect(preview.loopStart == 18000 && preview.loopEnd == 20000 && preview.sourceFrame == 18000)
    #expect(model.controlDisplay[.a].loopBounds == 18000..<20000)
    #expect(DeckPlaybackButton(model: model, deck: .a).presentation.action == .play)
    _ = playback.core.renderOffline(frames: 123)
    model.refreshPlayback()

    if promote { model.pressPlay(deck: .a, vinylStop: false) }
    #expect(model.finishHotcuePad(slot: 0, deck: .a))
    let after = try #require(model.playbackSnapshot?.a)
    #expect(after.phase == (promote ? preview.phase : .paused) && !after.touchActive)
    #expect(after.sourceFrame == (promote ? (hasReference ? 18000 : 18123) : 17000))
    if promote && hasReference {
        #expect(after.targetBeat == preview.targetBeat)
        _ = playback.core.renderOffline(frames: 3668)
        model.refreshPlayback()
        #expect(model.playbackSnapshot?.a.lastStartOutputFrame == 8000)
        #expect(model.playbackSnapshot?.a.sourceFrame == 18001)
    }
    #expect(after.loopEnabled && after.loopStart == 18000 && after.loopEnd == 20000)
    #expect(after.synced && after.fluxEnabled == flux && model.frozen.contains(.a))
    await model.finishForShutdown()
}

@Test(arguments: [false, true])
@MainActor func recalledLoopSlicerUsesWholeTickRegionsWhenFitted(zoomedOut: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let loopStart = 16000.0
    let span = 4103.0 * 4000 / 4096
    model.performance.slicerQuantize = false
    model.performance.cues[track.id] = [0: .init(frame: loopStart + 100, loopEnd: loopStart + 100 + span)]
    model.toggleFreeze(deck: .a)
    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    #expect(model.finishHotcuePad(slot: 0, deck: .a))
    #expect(model.controlDisplay[.a].loopBounds == loopStart..<(loopStart + span))
    model.viewport[.a] = loopStart + span / 2

    let visibleSpan = zoomedOut ? 8000 : span
    let sourceStart = zoomedOut ? loopStart + span / 2 - visibleSpan / 2 : loopStart
    let sliceSpan = zoomedOut ? visibleSpan / 8 : 500
    let session = WaveformGestureSession()
    let contacts: [(x: Double, slice: Double)] = [(0, 0), (0.8749, 6), (0.875, 7), (0.9999, 7)]
    for (index, contact) in contacts.enumerated() {
        let point = SurfacePoint(id: 1, x: contact.x, y: 0.5)
        session.handle(
            .init(phase: index == 0 ? .began : .moved, points: [point], ending: []),
            model: model, deck: .a, span: visibleSpan, superSlicerEnabled: false)
        await playback.flushSourcePreparations()
        model.refreshPlayback()
        let preview = try #require(model.playbackSnapshot?.a)
        #expect(preview.touchActive)
        #expect(preview.touchStart == sourceStart + contact.slice * sliceSpan)
        #expect(preview.touchEnd == sourceStart + (contact.slice + 1) * sliceSpan)
    }
    session.handle(
        .init(phase: .ended, points: [.init(id: 1, x: 0.9999, y: 0.5)], ending: [1]),
        model: model, deck: .a, span: visibleSpan, superSlicerEnabled: false)
    await model.finishForShutdown()
}

@Test(arguments: [(true, true), (true, false), (false, true)], [false, true])
@MainActor func promotedSlicingHotcueRetainsTheLoopAndAppliesFluxPhase(
    settings: (sync: Bool, flux: Bool), wrapped: Bool
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    // Eight spans put Loop In 24 ticks past beat four on the fixed 120 BPM grid.
    let span = 2051.0 * 4000 / 4096
    let start = 8 * span
    model.performance.quantize = 1
    model.performance.cues[track.id] = [0: .init(frame: start + 100, loopEnd: start + 100 + span)]
    model.toggleFreeze(deck: .a)
    try playback.setSync(settings.sync, deck: .a)
    if settings.flux { try playback.perform(.flux, deck: .a) }
    let silence = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 64000), sampleRate: 8000)
    try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: silence, synced: true)
    try playback.play(.b)
    _ = playback.core.renderOffline(frames: 4000)
    model.refreshPlayback()

    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    _ = playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    model.pressPlay(deck: .a, vinylStop: false)
    _ = playback.core.renderOffline(frames: wrapped ? 2200 : 220)
    model.refreshPlayback()
    let before = try #require(model.playbackSnapshot?.a)
    #expect(before.phase == .playing && !before.touchActive)
    _ = model.finishHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    let after = try #require(model.playbackSnapshot?.a)
    #expect(after.phase == .playing && after.loopEnabled && !after.jumpPending)
    #expect(after.loopStart == start && after.loopEnd == start + span)
    let correction = settings.sync && settings.flux ? 24.0 * 4000 / 4096 : 0
    #expect(abs(after.sourceFrame - (before.sourceFrame - correction)) < 0.00001)
    await model.finishForShutdown()
}

@Test(arguments: [(false, false), (true, false), (false, true)])
@MainActor func queuedSlicerPromotionKeepsItsEntryAndUsesItsPhaseAfterLaunch(
    release: (liftAfterLaunch: Bool, cancel: Bool)
) async throws {
    let (liftAfterLaunch, cancel) = release
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let span = 2051.0 * 4000 / 4096
    let start = 8 * span
    let cue = start + 100
    model.performance.quantize = 1
    model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: cue + span)]
    model.toggleFreeze(deck: .a)
    try playback.perform(.flux, deck: .a)
    let silence = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 64000), sampleRate: 8000)
    try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: silence, synced: true)
    try playback.play(.b)
    _ = playback.core.renderOffline(frames: 4200)
    model.refreshPlayback()

    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    let preview = try #require(playback.core.snapshot()?.a)
    try #require(preview.phase == .queued && preview.touchActive && preview.targetBeat == 2)
    model.pressPlay(deck: .a, vinylStop: false)
    let promoted = try #require(playback.core.snapshot()?.a)
    #expect(promoted.phase == .queued && !promoted.touchActive && promoted.targetBeat == preview.targetBeat)
    if !liftAfterLaunch {
        _ = model.finishHotcuePad(slot: 0, deck: .a)
        await playback.flushSourcePreparations()
        let lifted = try #require(playback.core.snapshot()?.a)
        #expect(lifted.phase == .queued && lifted.targetBeat == preview.targetBeat)
        #expect(lifted.sourceFrame == start && lifted.loopEnabled)
    }
    if cancel {
        model.pressPlay(deck: .a, vinylStop: false)
        for frames in [3800, 512] {
            let audio = playback.core.renderOffline(frames: frames)
            #expect(audio.left.allSatisfy { $0 == 0 } && audio.right.allSatisfy { $0 == 0 })
        }
        let stopped = try #require(playback.core.snapshot())
        #expect(stopped.outputFrame == 8512)
        #expect(stopped.a.phase == .paused && stopped.a.sourceFrame == cue && stopped.a.loopEnabled)
        await model.finishForShutdown()
        return
    }
    let beforeLaunch = playback.core.renderOffline(frames: 3800)
    #expect(beforeLaunch.left.allSatisfy { $0 == 0 } && beforeLaunch.right.allSatisfy { $0 == 0 })
    let onset = playback.core.renderOffline(frames: 512)
    #expect(onset.left.contains { abs($0) > 0.001 })
    let playing = try #require(playback.core.snapshot()?.a)
    #expect(playing.phase == .playing && playing.lastStartOutputFrame == 8000)
    #expect(playing.loopStart == start && playing.loopEnd == start + span)
    #expect(abs(playing.sourceFrame - (start + 512)) < 0.00001)
    if liftAfterLaunch {
        _ = model.finishHotcuePad(slot: 0, deck: .a)
        await playback.flushSourcePreparations()
        let lifted = try #require(playback.core.snapshot()?.a)
        #expect(lifted.phase == .playing && lifted.loopEnabled && !lifted.jumpPending)
        #expect(abs(lifted.sourceFrame - (16000 + 512)) < 0.00001)
    }
    await model.finishForShutdown()
}

@Test(arguments: [(false, false), (false, true), (true, false), (true, true)],
      [(false, false), (false, true), (true, false), (true, true)])
@MainActor func waveformSliceSpansHeldColumnsUntilTheFinalLift(
    deck: (playing: Bool, flux: Bool), contacts: (superSlicer: Bool, firstLifts: Bool)
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, _) = try await hotcueFixture(root: root)
    let playback = model.playback
    model.performance.slicerQuantize = false
    try playback.perform(.loop, deck: .a, value: 8000, end: 12000)
    if deck.flux { try playback.perform(.flux, deck: .a) }
    if deck.playing { try playback.play(.a) }
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    let y = 0.9
    func send(_ phase: SurfaceEvent.Phase, first: Double?, second: Double?, ending: Set<Int> = []) {
        let points = [first.map { SurfacePoint(id: 1, x: $0, y: y) },
                      second.map { SurfacePoint(id: 2, x: $0, y: y) }].compactMap { $0 }
        session.handle(.init(phase: phase, points: points, ending: ending), model: model,
            deck: .a, span: 4000, superSlicerEnabled: contacts.superSlicer)
    }
    func expectSlice(_ start: Double, _ end: Double, position: Double? = nil) throws {
        let state = try #require(playback.core.snapshot()?.a)
        #expect(state.touchActive && state.touchStart == start && state.touchEnd == end)
        #expect(state.phase == .playing && state.touchWasPlaying == deck.playing)
        #expect(state.loopStart == 8000 && state.loopEnd == 12000)
        #expect(state.sourceFrame == (position ?? start))
    }
    send(.began, first: 0.1875, second: nil)
    try expectSlice(8500, 9000)
    send(.began, first: 0.1875, second: 0.6875)
    try expectSlice(8500, 11000)
    _ = playback.core.renderOffline(frames: 600)
    send(.moved, first: 0.19, second: 0.69)
    try expectSlice(8500, 11000, position: 9100)
    _ = playback.core.renderOffline(frames: 1900)
    try expectSlice(8500, 11000)
    send(.moved, first: 0.4375, second: 0.69)
    try expectSlice(9500, 11000)
    send(.moved, first: 0.4375, second: 0.0625)
    try expectSlice(8000, 10000)
    send(.ended, first: 0.4375, second: 0.0625, ending: contacts.firstLifts ? [1] : [2])
    if contacts.firstLifts { try expectSlice(8000, 8500) }
    else { try expectSlice(9500, 10000) }
    send(.ended, first: contacts.firstLifts ? nil : 0.4375, second: contacts.firstLifts ? 0.0625 : nil,
        ending: contacts.firstLifts ? [2] : [1])
    let released = try #require(playback.core.snapshot()?.a)
    #expect(!released.touchActive && !released.jumpPending)
    #expect(released.phase == (deck.playing ? .playing : .paused))
    #expect(released.loopEnabled && released.loopStart == 8000 && released.loopEnd == 12000)
    await model.finishForShutdown()
}

@Test(arguments: [(false, false), (false, true), (true, false), (true, true)],
      [(false, false), (false, true), (true, false), (true, true)])
@MainActor func storedLoopPadAndWaveformSliceKeepTheirOwnLiftOrder(
    deck: (playing: Bool, flux: Bool), contacts: (waveformFirst: Bool, padLiftsFirst: Bool)
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let savedCue = 16123.0
    model.performance.cues[track.id] = [0: .init(frame: savedCue, loopEnd: savedCue + 4000)]
    model.performance.slicerQuantize = false
    try playback.perform(.loop, deck: .a, value: 8000, end: 12000)
    if deck.flux { try playback.perform(.flux, deck: .a) }
    if deck.playing {
        try playback.play(.a)
        _ = playback.core.renderOffline(frames: 128)
    }
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    func waveform(_ phase: SurfaceEvent.Phase, at x: Double) {
        session.handle(
            .init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)], ending: phase == .ended ? [1] : []),
            model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    }

    if contacts.waveformFirst { waveform(.began, at: 0.3) }
    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    let afterPad = try #require(playback.core.snapshot()?.a)
    let loopStart = deck.playing ? 8000.0 : 16000.0
    #expect(afterPad.loopEnabled && afterPad.loopStart == loopStart && afterPad.loopEnd == loopStart + 4000)
    if contacts.waveformFirst && deck.playing {
        #expect(afterPad.touchActive && afterPad.touchStart == 9000 && afterPad.touchEnd == 9500)
        #expect(afterPad.sourceFrame == 9000)
    }
    if !contacts.waveformFirst {
        model.viewport[.a] = loopStart + 2000
        waveform(.began, at: 0.3)
    }
    waveform(.moved, at: 0.55)
    let waveformOwnsVoice = !contacts.waveformFirst || deck.playing
    let held = try #require(playback.core.snapshot()?.a)
    #expect(held.touchActive)
    #expect(held.touchEnd == (waveformOwnsVoice ? loopStart + 2500 : 0))
    _ = playback.core.renderOffline(frames: 63)
    let beforeLift = try #require(playback.core.snapshot()?.a)
    if contacts.padLiftsFirst {
        _ = model.finishHotcuePad(slot: 0, deck: .a)
        let afterFirstLift = try #require(playback.core.snapshot()?.a)
        #expect(afterFirstLift.touchActive == waveformOwnsVoice)
        if waveformOwnsVoice { #expect(afterFirstLift.sourceFrame == beforeLift.sourceFrame) }
        if !waveformOwnsVoice {
            waveform(.moved, at: 0.65)
            #expect(playback.core.snapshot()?.a.sourceFrame == savedCue)
        }
        waveform(.ended, at: 0.55)
    } else {
        waveform(.ended, at: 0.55)
        #expect(playback.core.snapshot()?.a.touchActive == !waveformOwnsVoice)
        _ = model.finishHotcuePad(slot: 0, deck: .a)
    }
    await playback.flushSourcePreparations()
    let released = try #require(playback.core.snapshot()?.a)
    #expect(released.phase == (deck.playing ? .playing : .paused) && !released.touchActive && !released.jumpPending)
    #expect(released.loopEnabled && released.loopStart == loopStart && released.loopEnd == loopStart + 4000)
    if !deck.playing {
        #expect(released.sourceFrame == (waveformOwnsVoice ? beforeLift.sourceFrame : savedCue))
    }
    await model.finishForShutdown()
}

@Test(arguments: [(false, false), (false, true), (true, false), (true, true)],
      ["hold", "lift", "pad"])
@MainActor func stoppedWaveformSliceWaitsForItsQuarterBeat(
    options: (hasReference: Bool, flux: Bool), action: String
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let silence = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 64000), sampleRate: 8000)
    try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: silence, synced: true)
    try playback.play(.b)
    _ = playback.core.renderOffline(frames: 128)
    if !options.hasReference { try playback.play(.b) }

    try playback.perform(.loop, deck: .a, value: 8000, end: 12000)
    if options.flux { try playback.perform(.flux, deck: .a) }
    model.performance.cues[track.id] = [0: .init(frame: 16123, loopEnd: 20123)]
    model.performance.quantize = 4
    model.performance.slicerQuantize = true
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let before = try #require(playback.core.snapshot())
    let deadline = ceil(before.masterBeat * 4) / 4
    let wait = Int(((deadline - before.masterBeat) * 4000).rounded())
    try #require(wait > 128)
    let session = WaveformGestureSession()
    let finger = SurfacePoint(id: 1, x: 0.3, y: 0.5)
    session.handle(.init(phase: .began, points: [finger], ending: []), model: model,
        deck: .a, span: 4000, superSlicerEnabled: false)
    let pending = try #require(playback.core.snapshot()?.a)
    #expect(pending.phase == before.a.phase && pending.sourceFrame == before.a.sourceFrame)
    #expect(pending.touchActive && !pending.touchWasPlaying && pending.jumpPending)
    #expect(pending.pendingJumpBeat == deadline)
    #expect(pending.pendingJumpFrame == 9000 && pending.pendingTouchEnd == 9500)

    func lift() {
        session.handle(.init(phase: .ended, points: [finger], ending: [1]), model: model,
            deck: .a, span: 4000, superSlicerEnabled: false)
    }
    let early = playback.core.renderOffline(frames: action == "hold" ? wait : 64)
    #expect(early.left.allSatisfy { $0 == 0 })
    #expect(playback.core.snapshot()?.a.sourceFrame == before.a.sourceFrame)
    if action == "hold" {
        let onset = playback.core.renderOffline(frames: 16)
        let started = try #require(playback.core.snapshot()?.a)
        #expect(started.phase == .playing && started.touchActive && !started.jumpPending)
        #expect(started.sourceFrame == 9016)
        #expect(onset.left.contains { abs($0) > 0.001 })
        lift()
    } else {
        if action == "pad" {
            model.pressHotcuePad(slot: 0, deck: .a)
            await playback.flushSourcePreparations()
            #expect(model.hotcuePreviewContacts[.a] != nil)
            #expect(playback.core.snapshot()?.a.jumpPending == false)
            lift()
            #expect(model.finishHotcuePad(slot: 0, deck: .a))
        } else {
            lift()
        }
        let pastDeadline = playback.core.renderOffline(frames: wait)
        #expect(pastDeadline.left.allSatisfy { $0 == 0 })
    }
    let released = try #require(playback.core.snapshot())
    #expect(released.a.phase == .paused && !released.a.touchActive && !released.a.jumpPending)
    #expect(released.a.sourceFrame == (action == "hold" ? 9016 : action == "pad" ? 16123 : before.a.sourceFrame))
    #expect(released.b.phase == before.b.phase)
    #expect(released.b.sourceFrame == before.b.sourceFrame + Double(options.hasReference ? wait + (action == "hold" ? 16 : 64) : 0))
    await model.finishForShutdown()
}

@Test(arguments: [9123.0, 16123.0], [(false, false), (false, true), (true, false), (true, true)])
@MainActor func playingSavedLoopPadPreservesTheQueuedWaveformSlice(
    savedCue: Double, options: (padLiftsFirst: Bool, flux: Bool)
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    model.performance.cues[track.id] = [0: .init(frame: savedCue, loopEnd: savedCue + 4000)]
    model.performance.quantize = 4
    model.performance.slicerQuantize = true
    try playback.perform(.loop, deck: .a, value: 8000, end: 12000)
    if options.flux { try playback.perform(.flux, deck: .a) }
    try playback.play(.a)
    _ = playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    let finger = SurfacePoint(id: 1, x: 0.3, y: 0.5)
    session.handle(.init(phase: .began, points: [finger], ending: []), model: model,
        deck: .a, span: 4000, superSlicerEnabled: false)
    let queued = try #require(playback.core.snapshot()?.a)
    #expect(queued.jumpPending && queued.pendingJumpFrame == 9000 && queued.pendingTouchEnd == 9500)
    #expect(queued.pendingJumpBeat == 2.25)
    _ = playback.core.renderOffline(frames: 32)
    model.pressHotcuePad(slot: 0, deck: .a)
    await playback.flushSourcePreparations()
    let afterPad = try #require(playback.core.snapshot()?.a)
    #expect(afterPad.jumpPending && afterPad.pendingJumpBeat == queued.pendingJumpBeat)
    #expect(afterPad.pendingJumpFrame == 9000 && afterPad.pendingTouchEnd == 9500)
    #expect(afterPad.sourceFrame == (savedCue < 9500 ? savedCue : 9000))
    #expect(afterPad.loopStart == 8000 && afterPad.loopEnd == 12000)

    func endWaveform() {
        session.handle(.init(phase: .ended, points: [finger], ending: [1]), model: model,
            deck: .a, span: 4000, superSlicerEnabled: false)
    }
    if options.padLiftsFirst {
        _ = model.finishHotcuePad(slot: 0, deck: .a)
        #expect(playback.core.snapshot()?.a.jumpPending == true)
        _ = playback.core.renderOffline(frames: 856)
        let started = try #require(playback.core.snapshot()?.a)
        #expect(!started.jumpPending && started.touchActive && started.sourceFrame == 9016)
        endWaveform()
    } else {
        endWaveform()
        _ = model.finishHotcuePad(slot: 0, deck: .a)
        #expect(playback.core.snapshot()?.a.jumpPending == false)
        _ = playback.core.renderOffline(frames: 856)
    }
    let released = try #require(playback.core.snapshot()?.a)
    #expect(released.phase == .playing && !released.touchActive && !released.jumpPending)
    #expect(released.loopEnabled && released.loopStart == 8000 && released.loopEnd == 12000)
    await model.finishForShutdown()
}

@Test(arguments: [(false, false), (false, true), (true, false), (true, true)], ["lift", "hold", "stop"])
@MainActor func playTakesOverStoppedWaveformSlice(
    options: (entered: Bool, flux: Bool), action: String
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, _) = try await hotcueFixture(root: root)
    let playback = model.playback
    try playback.play(.a)
    _ = playback.core.renderOffline(frames: 128)
    try playback.play(.a)
    _ = playback.core.renderOffline(frames: 128)
    try playback.perform(.loop, deck: .a, value: 8000, end: 12000)
    if options.flux { try playback.perform(.flux, deck: .a) }
    model.performance.slicerQuantize = true
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    let finger = SurfacePoint(id: 1, x: 0.3, y: 0.5)
    session.handle(.init(phase: .began, points: [finger], ending: []), model: model,
        deck: .a, span: 4000, superSlicerEnabled: false)
    let wait = 872
    if options.entered { _ = playback.core.renderOffline(frames: wait + 64) }
    let before = try #require(playback.core.snapshot()?.a)
    try #require(before.touchActive && before.jumpPending != options.entered)
    model.refreshPlayback()
    #expect(DeckPlaybackButton(model: model, deck: .a).presentation.action == .play)

    model.pressPlay(deck: .a, vinylStop: true)
    let promoted = try #require(playback.core.snapshot()?.a)
    #expect(promoted.touchActive && promoted.slicePlayPromoted && promoted.touchWasPlaying)
    #expect(promoted.jumpPending == before.jumpPending && promoted.sourceFrame == before.sourceFrame)
    if !options.entered { #expect(promoted.pendingJumpBeat == before.pendingJumpBeat) }
    #expect(DeckPlaybackButton(model: model, deck: .a).presentation.action == .stop)

    let lead = action == "hold" && !options.entered ? wait : 0
    let elapsed = action == "hold" ? lead + 656 : 64
    let rendered = playback.core.renderOffline(frames: elapsed)
    if !options.entered {
        #expect(rendered.left.prefix(lead > 0 ? lead : elapsed).allSatisfy { $0 == 0 })
    }
    if action == "hold" {
        #expect(rendered.left.suffix(32).contains { abs($0) > 0.001 })
        #expect(playback.core.snapshot()?.a.jumpPending == false)
    }
    let beforeLift = try #require(playback.core.snapshot()?.a)
    if action == "stop" { model.pressPlay(deck: .a, vinylStop: false) }
    session.handle(.init(phase: .ended, points: [finger], ending: [1]), model: model,
        deck: .a, span: 4000, superSlicerEnabled: false)
    let released = try #require(playback.core.snapshot()?.a)
    #expect(released.phase == (action == "stop" ? .paused : .playing))
    #expect(!released.slicePlayPromoted && !released.touchActive && !released.jumpPending)
    #expect(released.loopEnabled && released.loopStart == 8000 && released.loopEnd == 12000)
    #expect(abs(released.sourceFrame - (action == "stop" ? beforeLift.sourceFrame : before.sourceFrame + Double(elapsed))) < 0.00001)
    await model.finishForShutdown()
}

@Test(arguments: [
    (false, false, nil), (false, true, nil), (true, false, nil), (true, true, nil),
    (false, false, 1), (false, true, 1), (false, false, 32), (false, true, 32),
] as [(Bool, Bool, Int?)], [false, true]) @MainActor
func originalZ1StopKeepsTheHeldSliceParkedUntilItChangesColumn(
    phase: (entered: Bool, flux: Bool, stopLead: Int?), moves: Bool
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, _) = try await hotcueFixture(root: root)
    let playback = model.playback
    let core = playback.core
    try playback.play(.a)
    _ = core.renderOffline(frames: 128)
    try playback.play(.a)
    let peer = try PCMAsset(interleavedStereo: Array(repeating: [Float(0.3), 0], count: 8192).flatMap { $0 }, sampleRate: 8000)
    let peerGeneration = try core.load(peer, deck: .b, grid: nil, synced: false)
    try core.play(deck: .b, generation: peerGeneration)
    try playback.perform(.loop, deck: .a, value: 8000, end: 12000)
    if phase.flux { try playback.perform(.flux, deck: .a) }

    var startup = Z1AccessoryProtocol.Startup()
    for id in UInt8(0xd0)...0xd2 {
        _ = try startup.consume(.init(reportID: id, payload: Array(repeating: 0xff, count: 32)))
    }
    model.applyZ1ConnectionState("Z1", mapper: startup.controlMapper)
    var axes = [UInt16](repeating: 2048, count: 14)
    axes[10] = 0
    axes[11] = 4095
    axes[12] = 4095
    axes[13] = 4095
    let bytes = axes.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] }
    func hardware(_ buttons: UInt8...) throws {
        let reports = try buttons.map { button in
            let report = try startup.input(.init(reportID: 1, payload: bytes + [button]))
            return try #require(report)
        }
        model.receiveZ1Reports(reports, refresh: model.refreshPlayback)
    }
    try hardware(0, 0x10, 0)
    model.setMixer(.monitor, value: 1)
    _ = core.renderBusesOffline(frames: 128)
    let peerOnly = core.renderBusesOffline(frames: 128)
    #expect(peerOnly.left.allSatisfy { $0 > 0 })

    model.performance.slicerQuantize = true
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    func send(_ phase: SurfaceEvent.Phase, x: Double) {
        session.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)], ending: phase == .ended ? [1] : []),
                       model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    }
    send(.began, x: 0.3)
    let initial = try #require(core.snapshot())
    try #require(initial.a.touchActive && initial.a.jumpPending)
    try hardware(2, 0x12, 2)
    #expect(core.snapshot()?.a.slicePlayPromoted == true)
    if phase.entered {
        let wait = Int(ceil((initial.a.pendingJumpBeat - initial.masterBeat) * 4000))
        _ = core.renderBusesOffline(frames: wait + 64)
        #expect(core.snapshot()?.a.jumpPending == false)
    }
    if let stopLead = phase.stopLead {
        let clock = try #require(core.snapshot())
        let wait = Int(ceil((clock.a.pendingJumpBeat - clock.masterBeat) * 4000))
        try #require(wait > stopLead)
        _ = core.renderBusesOffline(frames: wait - stopLead)
        let poised = try #require(core.snapshot()?.a)
        try #require(poised.jumpPending && poised.slicePlayPromoted && poised.phase == .paused)
        for _ in 0..<127 { try core.setMixer(.high, value: 1, deck: .a) }
        #expect(throws: TransportError.queueFull) { try core.setMixer(.high, value: 1, deck: .a) }
        // Use the transport entry point so offline UI refresh cannot flush its pending commands.
        try playback.play(.a)
        let boundary = core.renderBusesOffline(frames: 128)
        #expect(boundary.left == peerOnly.left && boundary.right == peerOnly.right)
        #expect(boundary.cueLeft.allSatisfy { $0 == 0 } && boundary.cueRight.allSatisfy { $0 == 0 })
        #expect(core.snapshot()?.a.sourceFrame == poised.sourceFrame)
    } else {
        try hardware(0x12, 2)
    }
    let stopped = try #require(core.snapshot())
    #expect(stopped.a.phase == .paused && !stopped.a.touchActive && !stopped.a.jumpPending)
    _ = core.renderBusesOffline(frames: 384)
    let afterStop = core.renderBusesOffline(frames: 128)
    #expect(afterStop.left == peerOnly.left && afterStop.right == peerOnly.right)
    #expect(afterStop.cueLeft.allSatisfy { $0 == 0 } && afterStop.cueRight.allSatisfy { $0 == 0 })
    model.refreshPlayback()
    #expect(DeckPlaybackButton(model: model, deck: .a).presentation.action == .play)
    send(.moved, x: moves ? 0.55 : 0.31)
    let afterMove = try #require(core.snapshot())
    #expect(afterMove.a.touchActive == moves && afterMove.a.jumpPending == moves)
    #expect(afterMove.a.sourceFrame == stopped.a.sourceFrame)
    if moves {
        #expect(afterMove.a.pendingJumpFrame == 10000)
        #expect(afterMove.a.pendingJumpBeat == ceil(afterMove.masterBeat * 4) / 4)
    }
    send(.ended, x: moves ? 0.55 : 0.31)
    let released = try #require(core.snapshot())
    #expect(released.a.phase == .paused && !released.a.touchActive && !released.a.jumpPending)
    #expect(released.a.sourceFrame == stopped.a.sourceFrame && released.a.loopEnabled && released.a.synced)
    for _ in 0..<12 {
        let audio = core.renderBusesOffline(frames: 128)
        #expect(audio.left == peerOnly.left && audio.right == peerOnly.right)
        #expect(audio.cueLeft.allSatisfy { $0 == 0 } && audio.cueRight.allSatisfy { $0 == 0 })
    }
    #expect(core.snapshot()?.b.sourceFrame == stopped.b.sourceFrame + 2048)
    await model.finishForShutdown()
}

@Test(arguments: [(0.5, 4000.0, 1.0, [256, 512, 768, 1024, 1280]),
                  (0.1, 4000.0, 1.0, [170, 341, 512, 682, 853]),
                  (0.1, 1000.0, 1.0, [170, 341, 512, 682, 852]),
                  (0.5, 2000.0, 0.75, [128, 256, 384, 512, 640]),
                  (0.5, 2000.0, 1.25, [256, 512, 768, 1024, 1280])])
@MainActor func fractionalStutterAdvancesAtTheArchivedColumnDeadlines(
    row: (y: Double, span: Double, speed: Double, ticks: [Int])
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, _) = try await hotcueFixture(root: root)
    let playback = model.playback
    model.performance.slicerQuantize = false
    if row.speed != 1 {
        try playback.setKeylock(true, deck: .a)
        try playback.setMasterBPM(120 * row.speed)
        try #require(playback.core.snapshot()?.a.speed == row.speed)
    }
    try playback.perform(.loop, deck: .a, value: 8000, end: 8000 + row.span)
    model.refreshPlayback()
    model.selectSuperSlicerFamily(.loopStutter, deck: .a)
    model.viewport[.a] = 8000 + row.span / 2
    let session = WaveformGestureSession()
    let left = SurfacePoint(id: 1, x: 0.1875, y: row.y)
    let right = SurfacePoint(id: 2, x: 0.6875, y: row.y)
    let step = row.span / 8
    session.handle(.init(phase: .began, points: [left], ending: []), model: model, deck: .a, span: row.span)
    session.handle(.init(phase: .began, points: [left, right], ending: []), model: model, deck: .a, span: row.span)
    #expect(playback.core.snapshot()?.a.sourceFrame == 8000 + step)
    var rendered = 0
    for (column, tick) in zip([2, 3, 4, 5, 1], row.ticks) {
        let deadline = Int(ceil(Double(tick) * 4000 / (4096 * row.speed)))
        _ = playback.core.renderOffline(frames: deadline - rendered)
        rendered = deadline
        let entry = 8000 + Double(column) * step
        let position = try #require(playback.core.snapshot()?.a.sourceFrame)
        #expect(position >= entry - 0.000001 && position < entry + row.speed + 0.000001)
    }
    session.handle(.init(phase: .ended, points: [left, right], ending: [1]), model: model, deck: .a, span: row.span)
    let surviving = 8000 + 5 * step
    #expect(playback.core.snapshot()?.a.sourceFrame == surviving)
    if row.span == 1000 {
        let duration = 168.0 * 4000 / 4096
        #expect(playback.core.snapshot()?.a.touchEnd == surviving + duration)
        _ = playback.core.renderOffline(frames: Int(ceil(duration)))
        let wrapped = try #require(playback.core.snapshot()?.a.sourceFrame)
        #expect(wrapped >= surviving && wrapped < surviving + 1)
    }
    session.handle(.init(phase: .ended, points: [right], ending: [2]), model: model, deck: .a, span: row.span)
    #expect(playback.core.snapshot()?.a.phase == .paused && playback.core.snapshot()?.a.loopEnabled == true)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true])
@MainActor func ordinaryFreezePointContinuesPastTheRegionAndCanKeepPlaying(flux: Bool, promote: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, _) = try await hotcueFixture(root: root)
    let playback = model.playback
    if flux { try playback.perform(.flux, deck: .a) }
    model.performance.slicerQuantize = false
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    let point = SurfacePoint(id: 1, x: 0.3, y: 0.5)
    session.handle(.init(phase: .began, points: [point], ending: []),
                   model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    let pressed = try #require(playback.core.snapshot()?.a)
    #expect(pressed.touchActive && !pressed.loopEnabled && pressed.touchEnd == 0)
    #expect(pressed.sourceFrame == 9000)
    _ = playback.core.renderOffline(frames: 640)
    model.refreshPlayback()
    let advanced = try #require(playback.core.snapshot()?.a)
    #expect(advanced.sourceFrame == pressed.sourceFrame + 640)
    if promote {
        #expect(DeckPlaybackButton(model: model, deck: .a).presentation.action == .play)
        model.pressPlay(deck: .a, vinylStop: true)
        #expect(playback.core.snapshot()?.a.phase == .playing)
    }
    session.handle(.init(phase: .ended, points: [point], ending: [1]),
                   model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    let released = try #require(playback.core.snapshot()?.a)
    #expect(released.phase == (promote ? .playing : .paused))
    #expect(!released.touchActive && !released.loopEnabled)
    #expect(released.sourceFrame == advanced.sourceFrame)
    await model.finishForShutdown()
}

@Test(arguments: [(0.25, 0.625), (0.5, 0.875), (1.0, 1.375), (4.0, 2.375)],
                 ["lift", "play", "stop", "unsynced", "hidden-reference"])
@MainActor func ordinaryFreezeLaunchUsesSourcePhaseAndGlobalQuantize(
    size: (quantize: Double, deadline: Double), action: String
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.2, count: 64000), sampleRate: 8000)
    try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: asset, synced: true)
    if action == "unsynced" { try playback.setSync(false, deck: .a) }
    if action == "hidden-reference" { try playback.setMixer(.crossfader, value: 0) }
    try playback.play(.b)
    _ = playback.core.renderOffline(frames: 1600)
    model.performance.quantize = size.quantize
    model.performance.slicerQuantize = false
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    let point = SurfacePoint(id: 1, x: 0.4, y: 0.5)
    session.handle(.init(phase: .began, points: [point], ending: []),
                   model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    let press = try #require(playback.core.snapshot())
    let immediate = action == "unsynced" || action == "hidden-reference"
    #expect(press.a.sourceFrame == 9500 && !press.a.loopEnabled)
    #expect(press.a.phase == (immediate ? .playing : .queued))
    #expect(press.a.targetBeat == (immediate ? nil : size.deadline))
    #expect(DeckPlaybackButton(model: model, deck: .a).presentation.action == .play)
    let promote = action == "play" || action == "stop"
    if promote {
        model.pressPlay(deck: .a, vinylStop: false)
        #expect(playback.core.snapshot()?.a.targetBeat == size.deadline)
        #expect(DeckPlaybackButton(model: model, deck: .a).presentation.action == .cancelQueuedPlay)
        if action == "stop" { model.pressPlay(deck: .a, vinylStop: false) }
    }
    session.handle(.init(phase: .ended, points: [point], ending: [1]),
                   model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    #expect(playback.core.snapshot()?.a.phase == (action == "play" ? .queued : .paused))
    let wait = Int(((size.deadline - press.masterBeat) * 4000).rounded())
    try #require(wait > 0)
    _ = playback.core.renderOffline(frames: wait)
    #expect(playback.core.snapshot()?.a.sourceFrame == 9500)
    _ = playback.core.renderOffline(frames: 1)
    #expect(playback.core.snapshot()?.a.phase == (action == "play" ? .playing : .paused))
    #expect(playback.core.snapshot()?.a.sourceFrame == (action == "play" ? 9501 : 9500))
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [(32000.0, 20000.0), (64000.0, 16000.0)])
@MainActor func ordinaryFreezeRoundsDownAtWideZoomEvenWithoutSync(
    playing: Bool, zoom: (span: Double, entry: Double)
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, _) = try await hotcueFixture(root: root)
    let playback = model.playback
    try playback.setSync(false, deck: .a)
    if playing { try playback.play(.a) }
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 22123
    let session = WaveformGestureSession()
    let point = SurfacePoint(id: 1, x: 0.56, y: 0.5)
    session.handle(.init(phase: .began, points: [point], ending: []),
                   model: model, deck: .a, span: zoom.span, superSlicerEnabled: false)
    let pressedFrame = try #require(playback.core.snapshot()?.a.sourceFrame)
    #expect(abs(pressedFrame - zoom.entry) < 0.001)
    #expect(playback.core.snapshot()?.a.phase == .playing)
    _ = playback.core.renderOffline(frames: 256)
    session.handle(.init(phase: .ended, points: [point], ending: [1]),
                   model: model, deck: .a, span: zoom.span, superSlicerEnabled: false)
    let releasedFrame = try #require(playback.core.snapshot()?.a.sourceFrame)
    #expect(abs(releasedFrame - zoom.entry - 256) < 0.001)
    #expect(playback.core.snapshot()?.a.phase == (playing ? .playing : .paused))
    await model.finishForShutdown()
}

@Test(arguments: [(false, false), (false, true), (true, false), (true, true)], [-96, -28, 0, 28, 96])
@MainActor func ordinaryFreezePlayingLiftUsesTheFluxReturnClock(
    settings: (synced: Bool, flux: Bool), offset: Int
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, _) = try await hotcueFixture(root: root)
    let playback = model.playback
    try playback.setSync(settings.synced, deck: .a)
    try playback.play(.a)
    let original = 4000 + Double(offset) * 4000 / 4096
    try playback.dropWaveform(at: original, snap: false, deck: .a)
    if settings.flux { try playback.perform(.flux, deck: .a) }
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    let point = SurfacePoint(id: 1, x: 0.4, y: 0.5)
    session.handle(.init(phase: .began, points: [point], ending: []),
                   model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    #expect(playback.core.snapshot()?.a.sourceFrame == 9500)
    #expect(playback.core.snapshot()?.a.targetBeat == nil)
    _ = playback.core.renderOffline(frames: 256)
    session.handle(.init(phase: .ended, points: [point], ending: [1]),
                   model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    let released = try #require(playback.core.snapshot()?.a)
    let corrected = settings.synced && abs(offset) < 52
    let expected = settings.flux ? (corrected ? 4256 : original + 256) : 9756
    #expect(abs(released.sourceFrame - expected) < 0.000001)
    #expect(released.phase == .playing && !released.touchActive && !released.loopEnabled)
    await model.finishForShutdown()
}

@Test(arguments: [(1, 5), (5, 1), (3, 3)], [(false, false), (false, true), (true, false), (true, true)])
@MainActor func ordinaryFreezeLatestRegionOwnsLift(
    columns: (first: Int, next: Int), options: (latestLiftsFirst: Bool, playing: Bool)
) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, _) = try await hotcueFixture(root: root)
    let playback = model.playback
    if options.playing { try playback.play(.a) }
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    let first = SurfacePoint(id: 1, x: (Double(columns.first) + 0.5) / 8, y: 0.5)
    let newer = SurfacePoint(id: 2, x: (Double(columns.next) + 0.5) / 8, y: 0.5)
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], changed: Set<Int>, ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending, changed: changed),
                       model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    }
    send(.began, [first], changed: [1])
    #expect(playback.core.snapshot()?.a.sourceFrame == 8000 + Double(columns.first) * 500)
    _ = playback.core.renderOffline(frames: 64)
    send(.began, [first, newer], changed: [2])
    let secondStart = 8000 + Double(columns.next) * 500
    #expect(playback.core.snapshot()?.a.sourceFrame == secondStart)
    _ = playback.core.renderOffline(frames: 96)
    let removed = options.latestLiftsFirst ? newer : first
    let remaining = options.latestLiftsFirst ? first : newer
    let releasesEarly = options.latestLiftsFirst || columns.first == columns.next
    send(.ended, [first, newer], changed: [removed.id], ending: [removed.id])
    #expect(playback.core.snapshot()?.a.sourceFrame == secondStart + 96)
    #expect(playback.core.snapshot()?.a.touchActive == !releasesEarly)
    send(.moved, [remaining], changed: [remaining.id])
    #expect(playback.core.snapshot()?.a.sourceFrame == secondStart + 96)
    #expect(playback.core.snapshot()?.a.touchActive == !releasesEarly)
    send(.ended, [remaining], changed: [remaining.id], ending: [remaining.id])
    #expect(playback.core.snapshot()?.a.sourceFrame == secondStart + 96)
    #expect(playback.core.snapshot()?.a.phase == (options.playing ? .playing : .paused))
    #expect(playback.core.snapshot()?.a.touchActive == false)
    await model.finishForShutdown()
}

@Test(arguments: [false, true])
@MainActor func ordinaryFreezeSecondRegionReplacesTheQueuedStart(reverse: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.2, count: 64000), sampleRate: 8000)
    try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: asset, synced: true)
    try playback.play(.b)
    _ = playback.core.renderOffline(frames: 1600)
    model.performance.quantize = 0.25
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    let first = SurfacePoint(id: 1, x: reverse ? 0.65 : 0.15, y: 0.5)
    let second = SurfacePoint(id: 2, x: reverse ? 0.15 : 0.65, y: 0.5)
    func send(_ phase: SurfaceEvent.Phase, points: [SurfacePoint], changed: Set<Int>, ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending, changed: changed),
                       model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    }
    send(.began, points: [first], changed: [1])
    try #require(playback.core.snapshot()?.a.targetBeat == 0.625)
    _ = playback.core.renderOffline(frames: 128)
    send(.began, points: [first, second], changed: [2])
    let replaced = try #require(playback.core.snapshot()?.a)
    let start = reverse ? 8500.0 : 10500.0
    #expect(replaced.phase == .playing && replaced.targetBeat == nil)
    #expect(replaced.sourceFrame == start)
    send(.ended, points: [first, second], changed: [1], ending: [1])
    #expect(playback.core.snapshot()?.a.touchActive == true)
    _ = playback.core.renderOffline(frames: 1000)
    #expect(playback.core.snapshot()?.a.sourceFrame == start + 1000)
    send(.ended, points: [second], changed: [2], ending: [2])
    #expect(playback.core.snapshot()?.a.phase == .paused)
    #expect(playback.core.snapshot()?.a.sourceFrame == start + 1000)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], ["new-lifts", "old-lifts", "separate-press", "stop", "live"])
@MainActor func ordinaryFreezeNewRegionAfterPlayCanReplaceThePendingRead(flux: Bool, action: String) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let (model, track) = try await hotcueFixture(root: root)
    let playback = model.playback
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.2, count: 64000), sampleRate: 8000)
    try await playback.load(track: track, store: model.store, deck: .b, preparedAsset: asset, synced: true)
    if flux { try playback.perform(.flux, deck: .a) }
    try playback.play(.b)
    _ = playback.core.renderOffline(frames: 1600)
    model.performance.quantize = 0.25
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    let first = SurfacePoint(id: 1, x: 0.15, y: 0.5)
    let second = SurfacePoint(id: 2, x: 0.3, y: 0.5)
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], _ id: Int) {
        session.handle(.init(phase: phase, points: points, ending: phase == .ended ? [id] : [], changed: [id]),
                       model: model, deck: .a, span: 4000, superSlicerEnabled: false)
    }
    send(.began, [first], 1)
    try #require(playback.core.snapshot()?.a.targetBeat == 0.625)
    model.pressPlay(deck: .a, vinylStop: false)
    try #require(playback.core.snapshot()?.a.phase == .queued)
    let separatePress = action == "separate-press"
    if separatePress { send(.ended, [first], 1) }
    if action == "live" {
        _ = playback.core.renderOffline(frames: 901)
        model.refreshPlayback()
        try #require(playback.core.snapshot()?.a.sourceFrame == 8501)
    }
    let both = separatePress ? [second] : [first, second]
    send(.began, both, 2)
    let retargeted = try #require(playback.core.snapshot()?.a)
    #expect(retargeted.sourceFrame == 9000)
    if action == "live" {
        #expect(retargeted.phase == .playing && retargeted.targetBeat == nil)
        #expect(retargeted.touchActive && retargeted.touchWasPlaying)
        send(.ended, both, 2)
        send(.ended, [first], 1)
        #expect(playback.core.snapshot()?.a.phase == .playing)
        #expect(playback.core.snapshot()?.a.sourceFrame == (flux ? 8501 : 9000))
    } else {
        #expect(retargeted.phase == .queued && retargeted.targetBeat == 0.5 && !retargeted.touchActive)
        #expect(DeckPlaybackButton(model: model, deck: .a).presentation.action == .cancelQueuedPlay)
        if action == "stop" { model.pressPlay(deck: .a, vinylStop: false) }
        if separatePress {
            send(.ended, [second], 2)
        } else if action == "old-lifts" {
            send(.ended, both, 1)
            send(.ended, [second], 2)
        } else {
            send(.ended, both, 2)
            send(.ended, [first], 1)
        }
        if action == "stop" {
            _ = playback.core.renderOffline(frames: 1024)
            #expect(playback.core.snapshot()?.a.phase == .paused)
            #expect(playback.core.snapshot()?.a.sourceFrame == 9000)
        } else {
            #expect(playback.core.snapshot()?.a.targetBeat == 0.5)
            _ = playback.core.renderOffline(frames: 400)
            #expect(playback.core.snapshot()?.a.phase == .queued)
            _ = playback.core.renderOffline(frames: 1)
            #expect(playback.core.snapshot()?.a.phase == .playing)
            #expect(playback.core.snapshot()?.a.sourceFrame == 9001)
        }
    }
    await model.finishForShutdown()
}

enum RetainedStutterStart: CaseIterable {
    case immediate, quantized, retargeted, cancelled
}

@Test(arguments: [false, true], RetainedStutterStart.allCases.flatMap { start in
    [false, true].map { streamed in (start, streamed) }
})
@MainActor func playingStutterReenablesRetainedLoop(
    flux: Bool, scenario: (RetainedStutterStart, Bool)
) async throws {
    let (start, streamed) = scenario
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    var prepared: PCMAsset?
    if streamed {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("stutter.pcm")
        try [Float](repeating: 0.2, count: 64000).withUnsafeBytes { try Data($0).write(to: file) }
        prepared = try PCMAsset(streamedFile: file, frames: 32000, sampleRate: 8000, outputSampleRate: 8000)
    }
    let (model, _) = try await hotcueFixture(root: root, preparedAsset: prepared)
    let playback = model.playback
    model.performance.slicerQuantize = start != .immediate
    playback.core.setBeatLockEnabled(false)
    if flux { try playback.perform(.flux, deck: .a) }
    try playback.perform(.loop, deck: .a, value: 8000, end: 12000)
    await playback.flushSourcePreparations()
    try playback.perform(.loop, deck: .a, enabled: false)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    let parked = try #require(playback.core.snapshot()?.a)
    try #require(!parked.loopEnabled && parked.loopStart == 8000 && parked.loopEnd == 12000)
    try playback.play(.a)
    await playback.flushSourcePreparations()
    _ = playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    model.selectSuperSlicerFamily(.loopStutter, deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    let contact = SurfacePoint(id: 1, x: 0.6875, y: 0.5)
    session.handle(.init(phase: .began, points: [contact], ending: []),
                   model: model, deck: .a, span: 4000)
    await playback.flushSourcePreparations()
    let pressed = try #require(playback.core.snapshot()?.a)
    #expect(pressed.phase == .playing && pressed.touchActive)
    #expect(pressed.synced)
    var contacts = [contact]
    if start == .immediate {
        #expect(pressed.loopEnabled && !pressed.jumpPending)
    } else {
        #expect(!pressed.loopEnabled && pressed.jumpPending)
        if start == .retargeted {
            contacts.append(SurfacePoint(id: 2, x: 0.8125, y: 0.5))
            session.handle(.init(phase: .began, points: contacts, ending: []),
                           model: model, deck: .a, span: 4000)
            await playback.flushSourcePreparations()
            let retargeted = try #require(playback.core.snapshot()?.a)
            #expect(!retargeted.loopEnabled && retargeted.jumpPending && retargeted.pendingStutter != nil)
        }
        if start != .cancelled {
            let audio = playback.core.renderBusesOffline(frames: 1024)
            #expect(audio.left.allSatisfy { $0 > 0 })
            let started = try #require(playback.core.snapshot()?.a)
            #expect(started.loopEnabled && !started.jumpPending && started.touchActive)
        }
    }
    session.handle(.init(phase: .ended, points: contacts, ending: Set(contacts.map(\.id))),
                   model: model, deck: .a, span: 4000)
    await playback.flushSourcePreparations()
    let released = try #require(playback.core.snapshot()?.a)
    #expect(released.phase == .playing && !released.touchActive)
    #expect(released.loopEnabled == (start != .cancelled))
    #expect(released.loopStart == 8000 && released.loopEnd == 12000)
    #expect(released.synced)
    let audio = playback.core.renderBusesOffline(frames: 4096)
    #expect(audio.left.allSatisfy { $0 > 0 })
    if released.loopEnabled {
        let wrapped = try #require(playback.core.snapshot()?.a)
        #expect((8000..<12000).contains(wrapped.sourceFrame))
    }
    #expect(!playback.core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [(120.0, 120.0), (150.0, 150.0), (120.0, 150.0), (150.0, 90.0)].flatMap { tempo in
    [false, true].map { streamed in (tempo.0, tempo.1, streamed, false) }
} + [(120.0, 150.0, false, true)])
@MainActor func loopOffEndsHeldStutter(flux: Bool, scenario: (Double, Double, Bool, Bool)) async throws {
    let (oldTempo, newTempo, streamed, singleContact) = scenario
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    var prepared: PCMAsset?
    if streamed {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("stutter.pcm")
        try [Float](repeating: 0.2, count: 64000).withUnsafeBytes { try Data($0).write(to: file) }
        prepared = try PCMAsset(streamedFile: file, frames: 32000, sampleRate: 8000, outputSampleRate: 8000)
    }
    let (model, _) = try await hotcueFixture(root: root, preparedAsset: prepared)
    let playback = model.playback
    model.performance.slicerQuantize = false
    playback.core.setBeatLockEnabled(false)
    if flux { try playback.perform(.flux, deck: .a) }
    try playback.setMasterBPM(oldTempo)
    try playback.perform(.loop, deck: .a, value: 8000, end: 12000)
    await playback.flushSourcePreparations()
    try playback.play(.a)
    await playback.flushSourcePreparations()
    _ = playback.core.renderOffline(frames: 128)
    model.refreshPlayback()
    model.selectSuperSlicerFamily(.loopStutter, deck: .a)
    model.viewport[.a] = 10000
    let session = WaveformGestureSession()
    var contacts = [SurfacePoint(id: 1, x: 0.625, y: 0.5)]
    session.handle(.init(phase: .began, points: [contacts[0]], ending: []),
                   model: model, deck: .a, span: 4000)
    if !singleContact {
        contacts.append(SurfacePoint(id: 2, x: 0.8125, y: 0.5))
        session.handle(.init(phase: .began, points: contacts, ending: []),
                       model: model, deck: .a, span: 4000)
    }
    await playback.flushSourcePreparations()
    _ = playback.core.renderOffline(frames: 48)
    model.refreshPlayback()
    let held = try #require(playback.core.snapshot()?.a)
    try #require(held.phase == .playing && held.touchActive && held.loopEnabled)
    #expect((held.stutter == nil) == singleContact)
    let atEdit = try #require(playback.core.snapshot())
    let edited = oldTempo != newTempo
    try playback.setMasterBPM(newTempo)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    model.toggleLoopFromButton(deck: .a, syncedExit: true)
    await playback.flushSourcePreparations()
    let atOff = try #require(playback.core.snapshot())
    let off = atOff.a
    #expect(!off.loopEnabled && off.phase == .playing)
    #expect(!off.touchActive)
    #expect(off.sourceFrame == held.sourceFrame)
    #expect(off.jumpPending == edited)
    if edited {
        let sourceBeat = held.sourceFrame / 4000
        let nextBeat = floor(sourceBeat) + 1
        #expect(off.pendingJumpFrame == nextBeat * 4000)
        #expect(abs(off.pendingJumpBeat - atEdit.masterBeat - nextBeat + sourceBeat) < 1e-9)
    }
    let first = playback.core.renderBusesOffline(frames: 96)
    #expect(first.left.allSatisfy { $0 > 0 })
    let beforeLift = try #require(playback.core.snapshot()?.a.sourceFrame)
    session.handle(.init(phase: .ended, points: contacts, ending: Set(contacts.map(\.id))),
                   model: model, deck: .a, span: 4000)
    await playback.flushSourcePreparations()
    let afterLift = try #require(playback.core.snapshot()?.a)
    #expect(afterLift.sourceFrame == beforeLift)
    #expect(abs(beforeLift - held.sourceFrame - 96 * oldTempo / 120) < 1e-6)
    #expect(afterLift.jumpPending == edited)
    #expect(afterLift.synced && !afterLift.loopEnabled && !afterLift.touchActive)
    for offset in stride(from: 0, to: 6000, by: 128) {
        let tail = playback.core.renderBusesOffline(frames: min(128, 6000 - offset))
        #expect(tail.left.allSatisfy { $0 > 0 })
        if streamed { try await Task.sleep(for: .milliseconds(2)) }
    }
    let settled = try #require(playback.core.snapshot()?.a)
    #expect(settled.phase == .playing && !settled.jumpPending && !settled.touchActive && !settled.loopEnabled)
    if edited {
        let framesToCut = ceil((off.pendingJumpBeat - atOff.masterBeat) * 8000 * 60 / newTempo - 1e-6)
        let expected = off.pendingJumpFrame + (6096 - framesToCut) * newTempo / 120
        #expect(abs(settled.sourceFrame - expected) <= settled.speed)
    } else {
        #expect(abs(settled.sourceFrame - off.sourceFrame - 6096 * oldTempo / 120) < 1e-6)
    }
    #expect(!playback.core.streamingSummary().continuityFailed)
    await model.finishForShutdown()
}
