import AVFAudio
import CTDJAudioSource
import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@Test(arguments: [44_100.0, 48_000.0], [
    (bypass: false, streamedDelay: false), (bypass: true, streamedDelay: false),
    (bypass: false, streamedDelay: true), (bypass: true, streamedDelay: true),
]) @MainActor
func originalZ1RebuildPreservesRecordedTakeAndBothOutputBuses(
    sampleRate: Double, configuration: (bypass: Bool, streamedDelay: Bool)
) async throws {
    let controller = try PlaybackController(offline: true, sampleRate: sampleRate)
    let control = try PlaybackController(offline: true, sampleRate: sampleRate)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let actualDirectory = root.appendingPathComponent("reopened")
    let expectedDirectory = root.appendingPathComponent("continuous")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let z1 = AudioOutputDevice(name: "Traktor Kontrol Z1", wired: true, uid: "z1")
    let format = try AudioOutputRoute.masterAndHeadphones.format(sampleRate: sampleRate, device: "Z1")
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512))
    buffer.frameLength = 512
    func makeSource(_ playback: PlaybackController, enabled: Bool) throws -> TDJNativeAudioSource {
        let owner = playback.core.nativeAudioRenderOwnership(metrics: nil)
        let source = try #require(TDJNativeAudioSource(
            channels: 4, core: owner.engineHandle, recording: owner.recordingHandle, metrics: nil,
            traceThreadCPU: false, validationSilence: false, keepAlive: owner))
        source.setMainCompressorEnabled(enabled)
        try #require(source.makeNode(format: format) != nil)
        return source
    }
    func render(_ source: TDJNativeAudioSource, silent: Bool = false) throws -> [[Float]] {
        var timestamp = AudioTimeStamp()
        var silence: ObjCBool = false
        try #require(source.renderBlock(&silence, &timestamp, buffer.frameLength, buffer.mutableAudioBufferList) == noErr)
        #expect(silence.boolValue == silent)
        let channels = try #require(buffer.floatChannelData)
        return (0..<4).map { Array(UnsafeBufferPointer(start: channels[$0], count: Int(buffer.frameLength))) }
    }
    let frameCount = 8192
    let samplesA: [Float] = (0..<frameCount).flatMap { frame in
        let sample: Float = configuration.streamedDelay && frame >= 1280 ? 0 : 0.8 + Float(frame % 128) / 1024
        return [sample, 0]
    }
    let samplesB: [Float] = (0..<frameCount).flatMap { frame in [0, -0.25 - Float(frame % 128) / 2048] }
    let fixtures = [(DeckID.a, samplesA), (.b, samplesB)]
    if configuration.streamedDelay {
        for (deck, samples) in fixtures {
            let url = root.appendingPathComponent("deck-\(deck.rawValue).pcm")
            try samples.withUnsafeBytes { try Data($0).write(to: url) }
        }
    }
    for (playback, directory) in [(controller, actualDirectory), (control, expectedDirectory)] {
        playback.updateOutputDevice([z1])
        let core = playback.core
        for (deck, samples) in fixtures {
            let generation: UInt64
            if configuration.streamedDelay {
                let url = root.appendingPathComponent("deck-\(deck.rawValue).pcm")
                let asset = try PCMAsset(streamedFile: url, frames: UInt64(frameCount), sampleRate: sampleRate,
                                         outputSampleRate: sampleRate)
                generation = try core.reserveLoad(asset, deck: deck, grid: nil, synced: false)
                let ticket = try await asset.prepareSource(.init(position: 0), generation: generation)
                try core.submitPreparedLoad(generation: generation, preparationTicket: ticket)
            } else {
                let asset = try PCMAsset(interleavedStereo: samples, sampleRate: sampleRate)
                generation = try core.load(asset, deck: deck, grid: nil)
            }
            try core.play(deck: deck, generation: generation)
        }
        if configuration.streamedDelay {
            try core.setEffect(PerformanceEffect.delay.rawValue, slot: 0, x: 0, y: 1, enabled: true, deck: .a,
                               synced: false)
            try core.setFilter(deck: .a, x: -0.7, y: 0, enabled: true)
            try await core.prepareActiveSourcesForOutput()
        }
        try core.setMixer(.crossfader, value: 0)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .b)
        try await playback.startRecording(directory: directory)
    }
    let oldSource = try makeSource(controller, enabled: true)
    let uninterrupted = try makeSource(control, enabled: true)
    for _ in 0..<4 { #expect(try render(oldSource) == render(uninterrupted)) }
    let frame = controller.core.renderedOutputFrame
    controller.handleOutputEvent(.interruptionBegan, outputs: [z1]) { Issue.record("Restarted during interruption") }
    oldSource.suspendAndWait()
    #expect(try render(oldSource, silent: true).flatMap { $0 }.allSatisfy { $0 == 0 })
    #expect(controller.isRecording && controller.core.recording.capturedFrames == frame)
    #expect(controller.core.renderedOutputFrame == frame)
    var restartRequested = false
    controller.handleOutputEvent(.interruptionEnded(shouldResume: true), outputs: [z1]) {
        restartRequested = true
    }
    try #require(restartRequested)
    try await controller.core.prepareActiveSourcesForOutput()
    uninterrupted.setMainCompressorEnabled(!configuration.bypass)
    let newSource = try makeSource(controller, enabled: !configuration.bypass)
    let actual = try render(newSource)
    let expected = try render(uninterrupted)
    let peakDelta = zip(actual[0], expected[0]).map { abs($0 - $1) }.max() ?? 0
    #expect(peakDelta == 0)
    #expect(actual[1] == expected[1] && actual[2] == expected[2] && actual[3] == expected[3])
    #expect(actual[2].allSatisfy { $0 == 0 } && actual[3].allSatisfy { $0 < 0 })
    #expect(controller.core.snapshot()?.a.sourceFrame == control.core.snapshot()?.a.sourceFrame)
    #expect(controller.core.snapshot()?.b.sourceFrame == control.core.snapshot()?.b.sourceFrame)
    #expect(controller.core.recording.capturedFrames == frame + 512)
    #expect(controller.core.recording.droppedFrames == 0)
    await controller.finishRecording()
    await control.finishRecording()
    func savedPCM(in directory: URL) throws -> [[Float]] {
        let url = try #require(SetRecorder.savedRecordings(in: directory).first)
        let file = try AVAudioFile(forReading: url)
        #expect(file.length == Int64(frame + 512))
        let pcm = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: pcm)
        let channels = try #require(pcm.floatChannelData)
        return (0..<2).map { Array(UnsafeBufferPointer(start: channels[$0], count: Int(pcm.frameLength))) }
    }
    let recorded = try savedPCM(in: actualDirectory)
    #expect(try recorded == savedPCM(in: expectedDirectory))
    if configuration.streamedDelay {
        // Deck A's dry source has ended before this buffer. Its Delay tail must survive.
        #expect(recorded[0].suffix(512).contains { abs($0) > 0.02 })
        #expect(!controller.core.streamingSummary().continuityFailed)
    } else {
        #expect(recorded[0][Int(frame)] > expected[0][0])
    }
    #expect(recorded[1].suffix(512).allSatisfy { $0 == 0 })
}

@Test func z1OutputMatchesTheRearAndHeadphoneChannelLabels() throws {
    let format = try AudioOutputRoute.masterAndHeadphones.format(sampleRate: 48000, device: "Z1")
    let layout = try #require(format.channelLayout)
    #expect(layout.layoutTag == kAudioChannelLayoutTag_UseChannelDescriptions)
    let offset = try #require(MemoryLayout<AudioChannelLayout>.offset(of: \.mChannelDescriptions))
    let channels = UnsafeRawPointer(layout.layout).advanced(by: offset).assumingMemoryBound(to: AudioChannelDescription.self)
    let labels = (0..<Int(layout.channelCount)).map { channels[$0].mChannelLabel }
    #expect(labels == [kAudioChannelLabel_Left, kAudioChannelLabel_Right,
                       kAudioChannelLabel_Discrete_2, kAudioChannelLabel_Discrete_3])
}

@Test(arguments: [44100.0, 48000.0])
func splitOutputBuildsFourDiscreteChannels(sampleRate: Double) throws {
    let format = try AudioOutputRoute.masterAndHeadphones.format(sampleRate: sampleRate)
    #expect(format.channelCount == 4)
    #expect(format.channelLayout?.layoutTag == (kAudioChannelLayoutTag_DiscreteInOrder | 4))
    #expect(!format.isInterleaved && format.sampleRate == sampleRate)
    #expect(try AudioOutputRoute.stereoMaster.format(sampleRate: sampleRate).channelCount == 2)
}

@Test @MainActor func changingOutputRouteCannotStopPlayingAudio() throws {
    let controller = try PlaybackController(offline: true)
    let reference = try SampleTransport(sampleRate: controller.core.sampleRate)
    let asset = try PCMAsset(
        interleavedStereo: Array(repeating: 0.25, count: 96000 * 2), sampleRate: controller.core.sampleRate)
    for core in [controller.core, reference] {
        let generation = try core.load(asset, deck: .a, grid: nil)
        core.processControlsWhileIdle()
        _ = core.acknowledgements()
        try core.play(deck: .a, generation: generation)
        _ = core.renderOffline(frames: 1024)
    }
    let before = try #require(controller.core.snapshot())
    #expect(throws: TransportError.cache("Stop playback before changing audio routing.")) {
        try controller.setOutputRoute(.masterAndHeadphones)
    }
    let after = try #require(controller.core.snapshot())
    #expect(after.a.phase == .playing)
    #expect(after.a.sourceFrame == before.a.sourceFrame)
    #expect(controller.outputRoute == .stereoMaster)
    let actual = controller.core.renderOffline(frames: 512)
    let expected = reference.renderOffline(frames: 512)
    #expect(actual.left == expected.left)
    #expect(actual.right == expected.right)
    controller.stopAudio()
}

@Test @MainActor func outputRecoveryKeepsDecksAndHonoursInterruptionEnd() throws {
    let controller = try PlaybackController(offline: true)
    let core = controller.core
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.25, count: 192000), sampleRate: 48000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: true)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 1024)
    let before = try #require(core.snapshot())
    var restarts = 0
    func send(_ event: PlaybackController.OutputEvent) {
        controller.handleOutputEvent(event) { restarts += 1 }
    }
    send(.interruptionBegan)
    send(.configurationChanged)
    #expect(restarts == 0)
    #expect(controller.outputRecoveryPending)
    #expect(core.snapshot()?.a.sourceFrame == before.a.sourceFrame)
    #expect(core.snapshot()?.a.phase == .playing)
    #expect(core.snapshot()?.a.synced == before.a.synced)
    #expect(core.snapshot()?.masterBeat == before.masterBeat)
    send(.interruptionEnded(shouldResume: true))
    #expect(restarts == 1)
    #expect(core.snapshot()?.a.sourceFrame == before.a.sourceFrame)
    #expect(core.snapshot()?.a.phase == .playing)
    #expect(core.snapshot()?.a.synced == before.a.synced)
    #expect(core.snapshot()?.masterBeat == before.masterBeat)
    send(.interruptionBegan)
    send(.interruptionEnded(shouldResume: false))
    send(.configurationChanged)
    #expect(restarts == 1)
    #expect(controller.outputRecoveryPending)
    #expect(core.snapshot()?.a.synced == true)
    controller.stopAudio()
    send(.interruptionEnded(shouldResume: true))
    #expect(restarts == 1)
    #expect(!controller.outputRecoveryPending)
}

@Test @MainActor func outputRecoveryDoesNotAutoPlayOnStereoDisconnectOrMediaReset() throws {
    let controller = try PlaybackController(offline: true)
    let core = controller.core
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.25, count: 192000), sampleRate: 48000)
    let generation = try core.load(asset, deck: .a, grid: nil)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 1024)
    let before = try #require(core.snapshot())
    var restarts = 0
    controller.handleOutputEvent(.routeChanged(disconnected: true)) { restarts += 1 }
    controller.handleOutputEvent(.routeChanged(disconnected: false)) { restarts += 1 }
    controller.handleOutputEvent(.mediaServicesReset) { restarts += 1 }
    #expect(restarts == 0)
    #expect(controller.outputRecoveryPending)
    #expect(core.snapshot()?.a.sourceFrame == before.a.sourceFrame)
    #expect(core.snapshot()?.a.phase == .playing)
    #expect(core.snapshot()?.a.synced == before.a.synced)
    #expect(core.snapshot()?.masterBeat == before.masterBeat)
    controller.stopAudio()
}

@Test(arguments: [false, true]) @MainActor
func outputRecoveryStartsAtTheNextSampleOnBothDecks(secondDeckPlaying: Bool) throws {
    let controller = try PlaybackController(offline: true)
    defer { controller.stopAudio() }
    let reference = try SampleTransport(sampleRate: controller.core.sampleRate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: controller.core.sampleRate)
    var leftDeck = [Float]()
    var rightDeck = [Float]()
    for frame in 0..<12_000 {
        leftDeck.append(contentsOf: [Float(frame) / 16_000, 0])
        rightDeck.append(contentsOf: [0, Float(12_000 - frame) / 16_000])
    }
    let assets = try [leftDeck, rightDeck].map {
        try PCMAsset(interleavedStereo: $0, sampleRate: controller.core.sampleRate)
    }
    for core in [controller.core, reference] {
        let a = try core.load(assets[0], deck: .a, grid: grid, synced: true, keylock: true)
        let b = try core.load(assets[1], deck: .b, grid: grid, synced: false)
        try core.seek(frame: 960, deck: .a, generation: a)
        try core.seek(frame: 3600, deck: .b, generation: b)
        try core.perform(.loop, deck: .a, generation: a, value: 900, end: 2000)
        try core.play(deck: .a, generation: a)
        if secondDeckPlaying { try core.play(deck: .b, generation: b) }
        _ = core.renderOffline(frames: 1024)
    }
    let before = try #require(controller.core.snapshot())
    #expect(before.a.phase == .playing)
    #expect(before.a.loopEnabled)
    #expect(before.a.synced)
    #expect(before.a.keylock)
    #expect(before.a.sourceFrame == 1984)
    #expect(before.b.phase == (secondDeckPlaying ? .playing : .paused))
    var restarts = 0
    controller.handleOutputEvent(.interruptionBegan) { restarts += 1 }
    controller.handleOutputEvent(.configurationChanged) { restarts += 1 }
    #expect(restarts == 0)
    let suspended = try #require(controller.core.snapshot())
    for deck in [DeckID.a, .b] {
        #expect(suspended[deck].sourceFrame == before[deck].sourceFrame)
        #expect(suspended[deck].phase == before[deck].phase)
        #expect(suspended[deck].synced == before[deck].synced)
        #expect(suspended[deck].keylock == before[deck].keylock)
        #expect(suspended[deck].loopEnabled == before[deck].loopEnabled)
        #expect(suspended[deck].loopStart == before[deck].loopStart)
        #expect(suspended[deck].loopEnd == before[deck].loopEnd)
    }
    #expect(suspended.masterBeat == before.masterBeat)

    controller.handleOutputEvent(.interruptionEnded(shouldResume: true)) { restarts += 1 }
    #expect(restarts == 1)
    let actual = controller.core.renderOffline(frames: 512)
    let expected = reference.renderOffline(frames: 512)
    #expect(expected.left.contains { $0 != 0 })
    #expect(expected.right.contains { $0 != 0 } == secondDeckPlaying)
    #expect(actual.left == expected.left)
    #expect(actual.right == expected.right)
    #expect(controller.core.snapshot()?.a == reference.snapshot()?.a)
    #expect(controller.core.snapshot()?.b == reference.snapshot()?.b)
}

@Test(arguments: [false, true]) @MainActor
func outputRecoveryRetriesAndStopsAfterSuccessOrBudget(persistent: Bool) throws {
    let controller = try PlaybackController(offline: true)
    defer { controller.stopAudio() }
    let core = controller.core
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.25, count: 192000), sampleRate: 48000)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: true)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 512)
    let before = try #require(core.snapshot())
    var attempts = 0
    let fault = TransportError.cache("Test output startup failure.")
    controller.handleOutputEvent(.configurationChanged) {
        attempts += 1
        throw fault
    }
    controller.retryOutputIfDue(now: .now) { attempts += 1 }
    #expect(attempts == 1)
    let start = ContinuousClock.now
    for second in 1...5 {
        controller.retryOutputIfDue(now: start + .seconds(second)) {
            attempts += 1
            if persistent { throw fault }
        }
    }
    #expect(attempts == (persistent ? 4 : 2))
    #expect(core.snapshot()?.a.sourceFrame == before.a.sourceFrame)
    #expect(core.snapshot()?.a.synced == true)
    if persistent {
        #expect(controller.snapshotAndMessages().1.contains {
            $0.error?.localizedDescription.contains("Press Play") == true
        })
    }
    controller.handleOutputEvent(.configurationChanged) { throw fault }
    controller.stopAudio()
    controller.retryOutputIfDue(now: start + .seconds(60)) { Issue.record("Restarted after Stop") }
}
