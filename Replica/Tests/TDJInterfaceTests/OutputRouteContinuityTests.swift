import AVFAudio
import Foundation
import TDJCore
import Testing

@testable import TDJInterface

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
