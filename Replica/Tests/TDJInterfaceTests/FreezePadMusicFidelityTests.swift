import AVFAudio
import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

private struct FreezePadMusicCapture: Encodable {
    let excerpt: String
    let speed: Double
    let block: Int
    let duration: Int
    let streamed: Bool
    let padFirst: Bool
    let pcm: String
    let cue: Double
    let pad: Double
    let scratch: Double
    let atLift: Double
    let jump: Double?
    let deadline: Double?
    let settled: Double
    let parked: Double
    let padOutput: UInt64
    let liftOutput: UInt64
    let masterBeatAtPad: Double
    let waveformStart: Double?
    let waveformAtPad: Double?
    let cueAtPad: Double?
}

private struct QueuedFreezeMusicCapture: Encodable {
    let excerpt: String
    let speed: Double
    let block: Int
    let streamed: Bool
    let prepared: Bool
    let deadline: Int
    let sourceFrame: Double
    let pcm: String
}

@Test(.timeLimit(.minutes(3))) @MainActor func offlineQueuedFreezeMusicCaptures() async throws {
    let environment = ProcessInfo.processInfo.environment
    guard let input = environment["GENERIK_FIDELITY_FREEZE_MUSIC_INPUT"],
          let output = environment["GENERIK_FIDELITY_QUEUED_FREEZE_OUTPUT"] else { return }
    let excerpts = try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: input)))
    let directory = URL(fileURLWithPath: output, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var captures: [QueuedFreezeMusicCapture] = []
    for path in excerpts {
        let source = URL(fileURLWithPath: path)
        for speed in [0.8, 1.25] {
            for block in [64, 128, 256] {
                for streamed in [false, true] {
                    for prepared in [false, true] {
                        let destination = directory.appendingPathComponent("capture-\(captures.count).f32le")
                        captures.append(try await captureQueuedFreeze(source, at: destination, speed: speed,
                                                                     block: block, streamed: streamed, prepared: prepared))
                    }
                }
            }
        }
    }
    try JSONEncoder().encode(captures).write(to: directory.appendingPathComponent("captures.json"), options: .atomic)
}

@MainActor private func captureQueuedFreeze(
    _ source: URL, at destination: URL, speed: Double, block: Int, streamed: Bool, prepared: Bool
) async throws -> QueuedFreezeMusicCapture {
    let rate = 44100.0
    let cue = 55125.0
    let span = cue * 2
    let clockWait = 2411
    let file = try AVAudioFile(forReading: source)
    try #require(file.fileFormat.sampleRate == rate && file.fileFormat.channelCount == 2)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = try WorkspaceStore(root: root)
    let playback = try PlaybackController(offline: true, sampleRate: rate, streamingPlayback: streamed)
    defer {
        playback.stopAudio()
        try? FileManager.default.removeItem(at: root)
    }
    try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent("fixture.wav"))
    let analysis = AudioAnalysis(
        implementation: "queued-freeze-music", configurationID: "fixture",
        contentSHA256: try AudioAnalyzer.sha256(url: source), sampleRate: rate, frameCount: file.length,
        channelCount: 2, waveformFramesPerBin: 441, waveform: [], bpm: 120 / speed, beatAnchorFrame: 0,
        tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Fixture", mediaFilename: "fixture.wav", analysis: analysis)
    try await playback.load(track: track, store: store, deck: .a)
    try await playback.load(track: track, store: store, deck: .b)
    try playback.setMasterBPM(120)
    try playback.setSync(true, deck: .a)
    try playback.setSync(false, deck: .b)
    try playback.setKeylock(true, deck: .a)
    try playback.setMixer(.cueBlend, value: 0)
    try playback.setMixer(.monitor, value: 1)
    try playback.setMixer(.cue, value: 1, deck: .a)
    await playback.flushSourcePreparations()

    let model = try ReplicaModel(root: root, playback: playback, automaticTraktorSources: [])
    model.library.tracks = [track]
    model.loaded[.a] = track.id
    model.performance.quantize = 0.25
    model.refreshPlayback()
    model.toggleFreeze(deck: .a)
    model.viewport[.a] = cue
    let session = WaveformGestureSession()
    if prepared {
        model.setFreezeWaveformPreparationSpan(span, deck: .a, owner: ObjectIdentifier(session))
        let work = try #require(playback.core.freezeWaveformCachePreparation(deck: .a, column: 4))
        try #require(await work.value)
    }

    try playback.play(.b)
    let firstDeadline = Int(floor((speed < 1 ? 0.125 : 0.25) * rate / 2))
    for first in stride(from: 0, to: firstDeadline - clockWait, by: block) {
        _ = playback.core.renderOffline(frames: min(block, firstDeadline - clockWait - first))
    }
    let finger = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    session.handle(.init(phase: .began, points: [finger], ending: []),
                   model: model, deck: .a, span: span, superSlicerEnabled: false)
    await playback.flushSourcePreparations()
    let armed = try #require(playback.core.snapshot())
    let target = try #require(armed.a.targetBeat)
    let deadline = Int(floor((target - armed.masterBeat) * rate / 2 + 1e-6))
    try #require(armed.a.phase == .queued && armed.a.speed == speed && armed.a.sourceFrame == cue && deadline == clockWait)

    var pcm: [Float] = []
    for _ in stride(from: 0, to: deadline + 1024, by: block) {
        let samples = playback.core.renderBusesOffline(frames: block)
        for (left, right) in zip(samples.cueLeft, samples.cueRight) {
            pcm.append(left)
            pcm.append(right)
        }
    }
    let settled = try #require(playback.core.snapshot())
    #expect(settled.a.phase == .playing && settled.b.phase == .playing)
    #expect(playback.rejectedCommandCount == 0 && !playback.core.streamingSummary().continuityFailed)
    try pcm.withUnsafeBytes { try Data($0).write(to: destination, options: .atomic) }
    await model.finishForShutdown()
    return .init(excerpt: source.lastPathComponent, speed: speed, block: block, streamed: streamed, prepared: prepared,
                 deadline: deadline, sourceFrame: settled.a.sourceFrame, pcm: destination.lastPathComponent)
}

@Test(.timeLimit(.minutes(3))) @MainActor func offlineFreezePadMusicCaptures() async throws {
    let environment = ProcessInfo.processInfo.environment
    guard let input = environment["GENERIK_FIDELITY_FREEZE_MUSIC_INPUT"],
        let output = environment["GENERIK_FIDELITY_FREEZE_MUSIC_OUTPUT"]
    else { return }
    let excerpts = try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: input)))
    let directory = URL(fileURLWithPath: output, isDirectory: true)
    let includesOnset = environment["GENERIK_FIDELITY_FREEZE_MUSIC_ONSET"] == "1"
    let warmWaveform = environment["GENERIK_FIDELITY_FREEZE_MUSIC_WARM_WAVEFORM"] == "1"
    let leadIn = Int(environment["GENERIK_FIDELITY_FREEZE_MUSIC_LEAD_IN"] ?? "1024") ?? 1024
    try #require(leadIn > 0 && leadIn.isMultiple(of: 64))
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var captures: [FreezePadMusicCapture] = []
    for path in excerpts {
        let source = URL(fileURLWithPath: path)
        for speed in [0.8, 1.25] {
            for block in [64, 128, 256] where !includesOnset || leadIn.isMultiple(of: block) {
                for duration in [512, 3584] {
                    for streamed in [false, true] {
                        for padFirst in [false, true] {
                            let name = "capture-\(captures.count).f32le"
                            let config = FreezePadMusicGesture(speed: speed, block: block, duration: duration,
                                                               streamed: streamed, padFirst: padFirst,
                                                               includesOnset: includesOnset, warmWaveform: warmWaveform,
                                                               leadIn: leadIn)
                            captures.append(try await config.capture(source, at: directory.appendingPathComponent(name)))
                        }
                    }
                }
            }
        }
    }
    try JSONEncoder().encode(captures).write(to: directory.appendingPathComponent("captures.json"), options: .atomic)
}

private struct FreezePadMusicGesture {
    let speed: Double
    let block: Int
    let duration: Int
    let streamed: Bool
    let padFirst: Bool
    let includesOnset: Bool
    let warmWaveform: Bool
    let leadIn: Int

    @MainActor func capture(_ source: URL, at destination: URL) async throws -> FreezePadMusicCapture {
        let file = try AVAudioFile(forReading: source)
        let rate = file.fileFormat.sampleRate
        let channels = Int(file.fileFormat.channelCount)
        let cue = 3 * rate
        try #require((1...2).contains(channels))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try WorkspaceStore(root: root)
        let playback = try PlaybackController(offline: true, sampleRate: 44100, streamingPlayback: streamed)
        defer {
            playback.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let mediaFilename = "fixture." + source.pathExtension
        try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent(mediaFilename))
        let analysis = AudioAnalysis(
            implementation: "freeze-music-fidelity", configurationID: "fixture",
            contentSHA256: try AudioAnalyzer.sha256(url: source), sampleRate: rate, frameCount: file.length,
            channelCount: channels, waveformFramesPerBin: 441, waveform: [], bpm: 120, beatAnchorFrame: 0,
            tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        let track = try Track(title: source.deletingPathExtension().lastPathComponent, mediaFilename: mediaFilename,
                              analysis: analysis)
        try await playback.load(track: track, store: store, deck: .a)
        try playback.setSync(false, deck: .a)
        try playback.setFreeRate(speed, deck: .a)
        try playback.setKeylock(true, deck: .a)
        await playback.flushSourcePreparations()

        let model = try ReplicaModel(root: root, playback: playback, automaticTraktorSources: [])
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        model.performance.cues[track.id] = [7: .init(frame: cue, loopEnd: cue + rate / 2)]
        model.refreshPlayback()
        let preparation = try #require(playback.core.freezePadCachePreparation(deck: .a, pad: 7))
        try #require(await preparation.value)

        model.toggleFreeze(deck: .a)
        model.viewport[.a] = rate / 2
        let session = WaveformGestureSession()
        if includesOnset && warmWaveform {
            model.setFreezeWaveformPreparationSpan(rate, deck: .a, owner: ObjectIdentifier(session))
            let preparation = try #require(playback.core.freezeWaveformCachePreparation(deck: .a, column: 4))
            try #require(await preparation.value)
        }
        func waveform(_ phase: SurfaceEvent.Phase, x: Double) {
            session.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)],
                                 ending: phase == .ended ? [1] : [], changed: [1], referenceWidth: 800),
                           model: model, deck: .a, span: rate, superSlicerEnabled: false)
        }

        var pcm = [Float]()
        func render(_ frames: Int, capture: Bool = true) {
            for first in stride(from: 0, to: frames, by: block) {
                let samples = playback.core.renderOffline(frames: min(block, frames - first))
                if capture {
                    for index in samples.left.indices {
                        pcm.append(samples.left[index])
                        pcm.append(samples.right[index])
                    }
                }
            }
        }

        waveform(.began, x: includesOnset ? 0.5 : 0.3)
        await playback.flushSourcePreparations()
        var waveformStart: Double?
        var waveformAtPad: Double?
        if includesOnset {
            waveformStart = try #require(playback.core.snapshot()?.a.sourceFrame)
            render(leadIn)
            waveformAtPad = try #require(playback.core.snapshot()?.a.sourceFrame)
        }
        model.pressHotcuePad(slot: 7, deck: .a)
        await playback.flushSourcePreparations()
        let admitted = try #require(playback.core.snapshot())
        try #require(admitted.a.phase == .playing && admitted.a.keylock && admitted.a.speed == speed)
        render(256, capture: includesOnset)
        render(256)
        let pad = try #require(playback.core.snapshot()?.a.sourceFrame)
        waveform(.moved, x: 0.55)
        await playback.flushSourcePreparations()
        let scratch = try #require(playback.core.snapshot()?.a.sourceFrame)
        render(duration / 2)
        waveform(.moved, x: 0.67)
        render(duration / 2)
        let held = try #require(playback.core.snapshot())

        if padFirst {
            try #require(model.finishHotcuePad(slot: 7, deck: .a))
            let afterPadLift = try #require(playback.core.snapshot()?.a)
            #expect(afterPadLift.phase == .playing && afterPadLift.touchActive)
            #expect(afterPadLift.sourceFrame == held.a.sourceFrame)
        }
        waveform(.ended, x: 0.67)
        await playback.flushSourcePreparations()
        let released = try #require(playback.core.snapshot()?.a)
        #expect(released.jumpPending && released.pendingGridReset == nil)
        render(1024)
        let settled = try #require(playback.core.snapshot()?.a)
        #expect(settled.phase == .playing && settled.touchActive)
        try #require(model.finishHotcuePad(slot: 7, deck: .a))
        await playback.flushSourcePreparations()
        let parked = try #require(playback.core.snapshot()?.a)
        #expect(parked.phase == .paused && parked.sourceFrame == cue && !parked.jumpPending)
        #expect(!settled.jumpPending && playback.rejectedCommandCount == 0)
        #expect(!playback.core.streamingSummary().continuityFailed)
        let finite = pcm.allSatisfy { $0.isFinite }
        #expect(finite)
        try pcm.withUnsafeBytes { try Data($0).write(to: destination, options: .atomic) }
        await model.finishForShutdown()
        return .init(excerpt: source.lastPathComponent, speed: speed, block: block, duration: duration,
                     streamed: streamed, padFirst: padFirst, pcm: destination.lastPathComponent, cue: cue, pad: pad,
                     scratch: scratch, atLift: held.a.sourceFrame, jump: released.pendingJumpFrame,
                     deadline: released.pendingJumpBeat, settled: settled.sourceFrame,
                     parked: parked.sourceFrame, padOutput: admitted.outputFrame, liftOutput: held.outputFrame,
                     masterBeatAtPad: admitted.masterBeat, waveformStart: waveformStart,
                     waveformAtPad: waveformAtPad, cueAtPad: includesOnset ? admitted.a.sourceFrame : nil)
    }
}
