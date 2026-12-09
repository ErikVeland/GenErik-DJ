import AVFoundation
import CTDJTransport
import Testing

@testable import TDJCore

@Test func s2MK3SampleBankPlaysAndReleasesWithoutChangingDecks() throws {
    let core = try SampleTransport(sampleRate: 8000, outputGain: 1)
    let asset = try PCMAsset(
        interleavedStereo: Array(repeating: [Float(0.5), 0.25], count: 1024).flatMap { $0 }, sampleRate: 8000)
    let generation = try core.setPadAsset(asset, slot: 15)
    try core.playPad(15, generation: generation, enabled: true)
    let first = core.renderBusesOffline(frames: 64)
    #expect(core.playingPads == 1 << 15)
    #expect(first.left[0] == 0)
    #expect(abs(first.left[63] - 0.175) < 0.0001)
    #expect(abs(first.right[63] - 0.0875) < 0.0001)
    #expect(first.cueLeft.allSatisfy { $0 == 0 })
    #expect(core.snapshot()?.a.phase == .empty)
    try core.playPad(15, generation: generation, enabled: false)
    let tail = core.renderBusesOffline(frames: 64)
    #expect(tail.left[0] == first.left[63])
    #expect(tail.left[63] == 0)
    #expect(core.playingPads == 0)
    _ = try core.setPadAsset(nil, slot: 15)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(core.asset(generation: generation) == nil)
}

@Test func s2MK3MicrophoneUsesMasterAndRecordingWithRateConversion() throws {
    let core = try SampleTransport(sampleRate: 8000, outputGain: 1)
    let owner = core.nativeAudioRenderOwnership(metrics: nil)
    let input = Array(repeating: Float(0.25), count: 1024)
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 2))
    let recorded = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 256))
    core.recording.start()
    core.setMicrophoneEnabled(true)
    input.withUnsafeBufferPointer { tdj_microphone_push(owner.engineHandle, $0.baseAddress, 1024, 1, 16000) }
    let audio = core.renderBusesOffline(frames: 256)
    #expect(audio.left[255] == 0.25 && audio.right[255] == 0.25)
    #expect(audio.cueLeft.allSatisfy { $0 == 0 } && audio.cueRight.allSatisfy { $0 == 0 })
    #expect(core.recording.read(into: recorded) == 256)
    #expect(recorded.floatChannelData?[0][255] == 0.25)
    core.setMicrophoneEnabled(false)
    let muted = core.renderBusesOffline(frames: 256)
    #expect(muted.left.last == 0)
    core.setMicrophoneEnabled(true)
    #expect(core.renderBusesOffline(frames: 256).left.allSatisfy { $0 == 0 })
}

@Test func s2MK3EjectRetiresOnlyTheStoppedDeck() throws {
    let core = try SampleTransport(sampleRate: 8000, outputGain: 1)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.0, count: 64_000), sampleRate: 8000)
    let a = try core.load(asset, deck: .a, grid: nil)
    let b = try core.load(asset, deck: .b, grid: nil)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    try core.eject(deck: .a, generation: a)
    try core.eject(deck: .b, generation: b)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().compactMap(\.error) == [.protectedDeck])
    #expect(core.asset(generation: a) == nil)
    #expect(core.snapshot()?.a.phase == .empty)
    #expect(core.snapshot()?.b.phase == .playing)
    #expect(core.asset(generation: b) != nil)
}

@Test func s2MK3RollReturnsToTheContinuingCursorWithFluxOff() throws {
    let core = try SampleTransport(sampleRate: 8000, outputGain: 1)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.0, count: 64_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderBusesOffline(frames: 1000)
    try core.perform(.loopRoll, deck: .a, generation: generation, value: 0, end: 4000)
    _ = core.renderBusesOffline(frames: 4500)
    #expect(core.snapshot()?.a.sourceFrame == 1500)
    #expect(core.snapshot()?.a.fluxEnabled == false)
    try core.perform(.loopRoll, deck: .a, generation: generation, enabled: false)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.sourceFrame == 5500)
    #expect(core.snapshot()?.a.loopEnabled == false)
    #expect(core.snapshot()?.a.fluxEnabled == false)
}

@Test func s2MK3GridTickFollowsTheDraftAndStaysInCue() throws {
    let core = try SampleTransport(sampleRate: 8000, outputGain: 1)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.0, count: 64_000), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: false)
    try core.setMixer(.cue, value: 1, deck: .a)
    try core.play(deck: .a, generation: generation)
    try core.setGridMetronome(offset: 1000, deck: .a, generation: generation)
    let audio = core.renderBusesOffline(frames: 1200)
    #expect(audio.left.allSatisfy { $0 == 0 })
    #expect(audio.cueLeft.prefix(1000).allSatisfy { $0 == 0 })
    #expect(audio.cueLeft.dropFirst(1000).contains { abs($0) > 0.01 })
    try core.setGridMetronome(offset: nil, deck: .a, generation: generation)
    #expect(core.renderBusesOffline(frames: 4500).cueLeft.allSatisfy { $0 == 0 })
    try core.setMixer(.cue, value: 0, deck: .a)
    try core.setGridMetronome(offset: 0, deck: .a, generation: generation)
    #expect(core.renderBusesOffline(frames: 4500).cueLeft.allSatisfy { $0 == 0 })
}

@Test func s3MasterMeterReadsFinalStereoMasterInsteadOfCue() throws {
    let core = try SampleTransport(sampleRate: 8000, outputGain: 1)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: [Float(0.25), 0.75], count: 4000).flatMap { $0 }, sampleRate: 8000)
    let generation = try core.load(asset, deck: .a, grid: nil)
    try core.setMixer(.cue, value: 1, deck: .a)
    try core.setMixer(.master, value: 0.5)
    core.setMasterMeterEnabled(true)
    _ = core.renderBusesOffline(frames: 1024)
    try core.play(deck: .a, generation: generation)
    _ = core.renderBusesOffline(frames: 1024)
    #expect(abs(core.masterMeter.left - 0.125) < 0.001)
    #expect(abs(core.masterMeter.right - 0.375) < 0.001)
    core.setMasterMeterEnabled(false)
    #expect(core.masterMeter.left == 0)
}

@Test func s3PreviewFeedsOnlyHeadphonesAndRejectsOldProducer() throws {
    let core = try SampleTransport(sampleRate: 8000, outputGain: 1)
    core.setPreviewGeneration(1)
    try core.setMixer(.monitor, value: 1)
    _ = core.renderBusesOffline(frames: 1)
    let samples: [Float] = Array(repeating: [Float(0.25), Float(0.5)], count: 512).flatMap { $0 }
    #expect(core.pushPreview(samples, frames: 512, sampleRate: 8000, generation: 1))
    let playing = core.renderBusesOffline(frames: 256)
    #expect(playing.left.allSatisfy { $0 == 0 } && playing.right.allSatisfy { $0 == 0 })
    #expect(playing.cueRight.last == 0.25)
    core.setPreviewGeneration(0)
    #expect(!core.pushPreview(samples, frames: 512, sampleRate: 8000, generation: 1))
    #expect(core.renderBusesOffline(frames: 256).cueRight.last == 0)
}

@Test func s3ExternalInputPreservesStereoAndCueIgnoresTheFader() throws {
    let core = try SampleTransport(sampleRate: 8000, outputGain: 1)
    let owner = core.nativeAudioRenderOwnership(metrics: nil)
    let left = [Float](repeating: 0.25, count: 1024)
    let right = [Float](repeating: 0.75, count: 1024)
    core.setExternalInputMix(level: 0, cue: true)
    try core.setMixer(.monitor, value: 1)
    core.setMicrophoneEnabled(true)
    _ = core.renderBusesOffline(frames: 1)
    left.withUnsafeBufferPointer { l in
        right.withUnsafeBufferPointer { r in
            tdj_external_input_push(owner.engineHandle, l.baseAddress, r.baseAddress, 1024, 1, 8000)
        }
    }
    let cue = core.renderBusesOffline(frames: 256)
    #expect(cue.left.last == 0 && cue.right.last == 0)
    #expect(cue.cueLeft.last == 0.25 && cue.cueRight.last == 0.75)
    core.setExternalInputMix(level: 0.5, cue: false)
    let main = core.renderBusesOffline(frames: 256)
    #expect(main.left.last == 0.125 && main.right.last == 0.375)
    #expect(main.cueLeft.last == 0 && main.cueRight.last == 0)
}

@Test func s4MK2InputRoutesLinePairsThroughEmptyOuterMixersAndMicToMain() throws {
    let core = try SampleTransport(sampleRate: 8_000, outputGain: 1)
    try core.prepareExtraDecks()
    let owner = core.nativeAudioRenderOwnership(metrics: nil)
    try core.setMixer(.volume, value: 1, deck: .c)
    try core.setMixer(.volume, value: 0, deck: .d)
    try core.setMixer(.cue, value: 1, deck: .d)
    try core.setMixer(.monitor, value: 1)
    tdj_s4_input_set_channels(owner.engineHandle, 6)
    _ = core.renderBusesOffline(frames: 1)
    let channels: [Float] = [0.125, 0.25, 0.375, 0.5, 0.0625, 0.0625]
    let block = (0..<2_048).flatMap { _ in channels }
    block.withUnsafeBufferPointer { buffer in
        let pointers = (0..<6).map { buffer.baseAddress?.advanced(by: $0) }
        let strides = [UInt32](repeating: 6, count: 6)
        tdj_s4_input_push(owner.engineHandle, pointers, strides, 2_048, 6, 8_000)
    }
    let initial = core.renderBusesOffline(frames: 256)
    #expect(initial.left.last == 0.125 && initial.right.last == 0.25)
    #expect(abs((initial.cueLeft.last ?? 0) - 0.31875) < 0.000001)
    #expect(abs((initial.cueRight.last ?? 0) - 0.425) < 0.000001)
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 2))
    let recorded = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 256))
    core.recording.start()
    core.setS4MicLevel(0.5)
    let half = core.renderBusesOffline(frames: 256)
    #expect(half.left.first.map { $0 > 0.125 && $0 < 0.15625 } == true)
    #expect(half.left.last == 0.15625 && half.right.last == 0.28125)
    #expect(core.recording.read(into: recorded) == 256)
    #expect(recorded.floatChannelData?[0][255] == 0.15625)
    core.setS4MicLevel(1)
    let full = core.renderBusesOffline(frames: 256)
    #expect(full.left.last == 0.1875 && full.right.last == 0.3125)
    core.setS4MicLevel(0)
    let lowered = core.renderBusesOffline(frames: 256)
    #expect(lowered.left.last == 0.125 && lowered.right.last == 0.25)
    #expect(abs((lowered.cueLeft.last ?? 0) - 0.31875) < 0.000001)
    #expect(abs((lowered.cueRight.last ?? 0) - 0.425) < 0.000001)
    tdj_s4_input_set_channels(owner.engineHandle, 0)
    let muted = core.renderBusesOffline(frames: 256)
    #expect(muted.left.last == 0 && muted.cueRight.last == 0)
}

@Test func s4MK2FourChannelRouteKeepsTheMicOffAndYieldsToALoadedDeck() throws {
    let core = try SampleTransport(sampleRate: 8_000, outputGain: 1)
    try core.prepareExtraDecks()
    let owner = core.nativeAudioRenderOwnership(metrics: nil)
    try core.setMixer(.volume, value: 1, deck: .c)
    try core.setMixer(.volume, value: 1, deck: .d)
    tdj_s4_input_set_channels(owner.engineHandle, 4)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0, count: 16_000), sampleRate: 8_000)
    _ = try core.load(asset, deck: .c, grid: nil)
    let channels: [Float] = [0.125, 0.25, 0.375, 0.5]
    let block = (0..<1_024).flatMap { _ in channels }
    block.withUnsafeBufferPointer { buffer in
        let pointers = (0..<4).map { buffer.baseAddress?.advanced(by: $0) }
        let strides = [UInt32](repeating: 4, count: 4)
        tdj_s4_input_push(owner.engineHandle, pointers, strides, 1_024, 4, 8_000)
    }
    let transition = core.renderBusesOffline(frames: 256)
    let lastGain = Float(pow(10.0, -0.25 / 20.0))
    #expect(abs((transition.left.last ?? 0) - 0.375 * lastGain) < 0.000001)
    #expect(abs((transition.right.last ?? 0) - 0.5 * lastGain) < 0.000001)
    #expect(transition.cueLeft.allSatisfy { $0 == 0 } && transition.cueRight.allSatisfy { $0 == 0 })
    let settled = core.renderBusesOffline(frames: 256)
    #expect(settled.left.allSatisfy { $0 == 0.375 } && settled.right.allSatisfy { $0 == 0.5 })
    #expect(settled.cueLeft.allSatisfy { $0 == 0 } && settled.cueRight.allSatisfy { $0 == 0 })
}
