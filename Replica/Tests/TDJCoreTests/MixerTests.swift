import AVFoundation
import Foundation
import Testing

@testable import TDJCore

private func mixerPair() throws -> SampleTransport {
    let core = try SampleTransport()
    let a = try core.load(
        PCMAsset(interleavedStereo: Array(repeating: [Float(0.4), 0], count: 96000).flatMap { $0 }, sampleRate: 48000),
        deck: .a, grid: nil, synced: false)
    let b = try core.load(
        PCMAsset(interleavedStereo: Array(repeating: [Float(0), 0.8], count: 96000).flatMap { $0 }, sampleRate: 48000),
        deck: .b, grid: nil, synced: false)
    try core.play(deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    return core
}

@Test func mixerCrossfaderEndpointsAndVolumeDoNotStopTransport() throws {
    let core = try mixerPair()
    try core.setMixer(.crossfader, value: 0)
    _ = core.renderOffline(frames: 1024)
    #expect(core.snapshot()?.b.sourceFrame == 1024)
    let first = core.renderOffline(frames: 1)
    #expect(abs(first.left.last! - 0.2) < 1e-6)
    #expect(first.right.last! == 0)
    try core.setMixer(.crossfader, value: 1)
    _ = core.renderOffline(frames: 1024)
    let next = core.renderOffline(frames: 1)
    #expect(next.left.last! == 0)
    #expect(abs(next.right.last! - 0.4) < 1e-6)
    try core.setMixer(.volume, value: 0, deck: .b)
    _ = core.renderOffline(frames: 1024)
    let muted = core.renderOffline(frames: 1)
    #expect(muted.left.last! == 0 && muted.right.last! == 0)
    #expect(core.snapshot()?.b.phase == .playing)
}

@Test func standardCrossfaderMatchesOriginalGainTargets() throws {
    let core = try mixerPair()
    let positions: [(position: Double, left: Float, right: Float)] = [
        (0, 1, 0), (0.01, 1, 0.02), (0.25, 1, 0.5), (0.5, 1, 1),
        (0.75, 0.5, 1), (0.99, 0.02, 1), (1, 0, 1),
    ]
    for (position, left, right) in positions {
        try core.setMixer(.crossfader, value: position)
        _ = core.renderOffline(frames: 512)
        let audio = core.renderOffline(frames: 1)
        #expect(abs(audio.left[0] - 0.2 * left) < 1e-6)
        #expect(abs(audio.right[0] - 0.4 * right) < 1e-6)
    }
}

@Test(arguments: [(0.0, 0.0), (0.03125, 0.008544921875), (0.25, 0.109375),
                  (0.5, 0.3125), (0.75, 0.609375), (1.0, 1.0)])
func channelVolumeMatchesArchivedMasterGain(position: Double, gain: Double) throws {
    let core = try mixerPair()
    try core.setMixer(.cue, value: 1, deck: .a)
    try core.setMixer(.volume, value: position, deck: .a)
    try core.setMixer(.crossfader, value: 0.75)
    _ = core.renderBusesOffline(frames: 1024)
    let audio = core.renderBusesOffline(frames: 1)
    #expect(abs(Double(audio.left.last!) - 0.1 * gain) < 1e-6)
    #expect(abs(audio.right.last! - 0.4) < 1e-6)
    #expect(abs(audio.cueLeft.last! - 0.17) < 1e-6)
    #expect(core.snapshot()?.a.mixer.volume == position)
}

@Test(arguments: [(64, 8_200_067), (128, 8_289_052), (256, 8_333_907), (512, 8_363_944), (1024, 8_363_944)])
func deckTrimMatchesTheArchivedSharedGainRamp(frames: Int, boostEnd: Int) throws {
    let rate = 44_100.0
    let level: Float = 0.0625
    let core = try SampleTransport(sampleRate: rate, outputGain: 1)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: [level, -level], count: 8192).flatMap { $0 },
                             sampleRate: rate)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.setMixer(.monitor, value: 1)
    try core.setMixer(.cue, value: 1)
    try core.play(deck: .a, generation: generation)
    _ = core.renderBusesOffline(frames: 512)
    try core.setMixer(.gain, value: 4)
    let boost = core.renderBusesOffline(frames: frames)
    for (frame, expected) in [(0, 2_097_152), (frames / 2, 4_191_902), (frames - 1, boostEnd)] {
        let sample = Double(level) * Double(expected) / Double(1 << 21)
        #expect(abs(Double(boost.left[frame]) - sample) < 0.000001)
        #expect(abs(Double(boost.right[frame]) + sample) < 0.000001)
        #expect(abs(Double(boost.cueLeft[frame]) - 0.85 * sample) < 0.000001)
    }
    #expect(core.renderOffline(frames: 1).left == [0.25])
    try core.setMixer(.gain, value: 1)
    _ = core.renderOffline(frames: frames)
    #expect(core.renderOffline(frames: 1).left == [level])
    #expect(core.snapshot()?.a.mixer.gain == 1)
}

@Test(arguments: [(64, 0.00069904), (128, 0.00066328), (256, 0.00064659), (512, 0.00063848)])
func masterFadersShareTheArchivedCallbackSweep(frames: Int, finalGain: Double) throws {
    let core = try mixerPair()
    try core.setMixer(.volume, value: 0.5, deck: .a)
    try core.setMixer(.crossfader, value: 0.25)
    try core.setMixer(.cue, value: 1, deck: .b)
    _ = core.renderBusesOffline(frames: 512)
    try core.setMixer(.volume, value: 0.75, deck: .a)
    try core.setMixer(.volume, value: 0, deck: .b)
    try core.setMixer(.crossfader, value: 0.75)
    let audio = core.renderBusesOffline(frames: frames)
    let archivedA = [0.31227064, 0.30836296, 0.30450439]
    let archivedB = [0.49938726, 0.01775074, finalGain]
    for (sample, archiveIndex) in zip([0, frames / 2, frames - 1], archivedA.indices) {
        #expect(abs(Double(audio.left[sample]) - 0.2 * archivedA[archiveIndex]) < 1e-6)
        #expect(abs(Double(audio.right[sample]) - 0.4 * archivedB[archiveIndex]) < 1e-6)
        #expect(abs(audio.cueRight[sample] - 0.34) < 1e-6)
    }
    core.processControlsWhileIdle()
    let settled = core.renderBusesOffline(frames: 1)
    #expect(abs(settled.left[0] - 0.0609375) < 1e-6)
    #expect(settled.right[0] == 0)
    #expect(core.snapshot()?.b.phase == .playing)
}

@Test func sharpCrossfaderUsesTheArchivedCutoffAndRampsTheMaster() throws {
    let core = try mixerPair()
    core.setSharpCrossfaderEnabled(true)
    try core.setMixer(.cue, value: 1, deck: .a)
    try core.setMixer(.crossfader, value: 0.98)
    let open = core.renderBusesOffline(frames: 512)
    #expect(abs(open.left[511] - 0.2) < 1e-6)
    #expect(abs(open.right[511] - 0.4) < 1e-6)

    try core.setMixer(.crossfader, value: 0.99)
    let cut = core.renderBusesOffline(frames: 512)
    #expect(abs(cut.left[0] - 0.2) < 1e-6)
    #expect(abs(cut.left[256] - 0.00502377) < 1e-6)
    #expect(abs(cut.left[511] - 0.00012798) < 1e-6)
    #expect(core.renderOffline(frames: 1).left[0] == 0)
    #expect(cut.cueLeft.allSatisfy { abs($0 - 0.17) < 1e-6 })
    #expect(cut.right.allSatisfy { abs($0 - 0.4) < 1e-6 })

    try core.setMixer(.crossfader, value: 0.01)
    _ = core.renderOffline(frames: 512)
    let opposite = core.renderOffline(frames: 1)
    #expect(abs(opposite.left[0] - 0.2) < 1e-6)
    #expect(opposite.right[0] == 0)
    try core.setMixer(.crossfaderAssignment, value: 0, deck: .b)
    _ = core.renderOffline(frames: 512)
    let direct = core.renderOffline(frames: 1)
    #expect(abs(direct.right[0] - 0.4) < 1e-6)
}

@Test func headphoneCueIsIndependentOfFadersAndNeverEntersRecording() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let core = try mixerPair()
    try core.setMixer(.crossfader, value: 0)
    try core.setMixer(.volume, value: 0, deck: .b)
    try core.setMixer(.cue, value: 1, deck: .b)
    _ = core.renderOffline(frames: 512)
    let recorder = try SetRecorder(directory: root, sampleRate: 48000, buffer: core.recording)
    let audio = core.renderBusesOffline(frames: 1024)
    #expect(audio.left.allSatisfy { abs($0 - 0.2) < 1e-6 })
    #expect(audio.right.allSatisfy { $0 == 0 })
    #expect(audio.cueLeft.allSatisfy { $0 == 0 })
    #expect(audio.cueRight.allSatisfy { abs($0 - 0.34) < 1e-6 })
    let file = try AVAudioFile(forReading: await recorder.finish())
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024))
    try file.read(into: buffer)
    #expect(UnsafeBufferPointer(start: buffer.floatChannelData![1], count: 1024).allSatisfy { $0 == 0 })
    try core.setMixer(.cueBlend, value: 1)
    _ = core.renderBusesOffline(frames: 1024)
    let masterCue = core.renderBusesOffline(frames: 1)
    #expect(abs(masterCue.cueLeft.last! - 0.2) < 1e-6)
    #expect(masterCue.cueRight.last! == 0)
}

@Test(arguments: [
    (64, 1_589_708, 1_479), (128, 1_683_904, 1_399), (256, 1_729_960, 1_359),
    (512, 1_755_036, 1_339), (1024, 1_767_710, 1_330),
])
func headphoneCueSwitchMatchesArchivedGainAndTiming(frames: Int, openEnd: Int, closeEnd: Int) throws {
    let core = try mixerPair()
    try core.setMixer(.volume, value: 0, deck: .a)
    try core.setMixer(.crossfader, value: 1)
    _ = core.renderBusesOffline(frames: 512)
    let scale = 0.2 / Double(1 << 21)
    for (selected, first, end) in [(true, 1_323, openEnd), (false, 1_780_476, closeEnd)] {
        try core.setMixer(.cue, value: selected ? 1 : 0, deck: .a)
        let audio = core.renderBusesOffline(frames: frames)
        #expect(audio.left.allSatisfy { $0 == 0 })
        for (frame, expected) in [(0, first), (frames / 2, 48_494), (frames - 1, end)] {
            #expect(abs(Double(audio.cueLeft[frame]) - Double(expected) * scale) < 0.000001)
        }
        if frames == 1024 {
            let (frame, expected) = selected ? (859, 557_994) : (538, 40_364)
            #expect(abs(Double(audio.cueLeft[frame]) - Double(expected) * scale) < 0.000001)
        }
        let held = core.renderBusesOffline(frames: 1)
        #expect(abs(held.cueLeft[0] - (selected ? 0.17 : 0)) < 0.000001)
        #expect(core.snapshot()?.a.mixer.cue == selected)
    }
}

@Test func headphoneCueUsesTheProcessedDeckSignal() throws {
    let core = try SampleTransport()
    let tone = (0..<8192).flatMap { frame -> [Float] in
        [Float(0.3 * sin(2 * .pi * 1000 * Double(frame) / 48_000)), 0]
    }
    let asset = try PCMAsset(interleavedStereo: tone, sampleRate: 48_000)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    try core.setMixer(.cue, value: 1, deck: .a)
    try core.setMixer(.low, value: 0.25, deck: .a)
    try core.setMixer(.filterX, value: 0.3, deck: .a)
    try core.setMixer(.filterEnabled, value: 1, deck: .a)
    try core.setEffect(PerformanceEffect.delay.rawValue, slot: 0, x: 0.5, y: 0.5, enabled: true, deck: .a)
    _ = core.renderBusesOffline(frames: 512)
    let audio = core.renderBusesOffline(frames: 512)
    #expect(audio.left.contains { abs($0) > 0.01 })
    #expect(zip(audio.left, audio.cueLeft).allSatisfy { abs($1 - 0.85 * $0) < 0.000001 })
}

@Test(arguments: [(64, 371, 292122), (128, 350, 304452), (256, 340, 311148), (512, 335, 314283)])
func outputMixFollowsArchivedMonitoringAndSpeakerGains(frames: Int, masterEnd: Int, phonesEnd: Int) throws {
    let core = try SampleTransport(sampleRate: 44_100, outputGain: 1)
    let master = try PCMAsset(interleavedStereo: Array(repeating: [Float(0.125), 0.0625], count: 8192).flatMap { $0 },
                              sampleRate: 44_100)
    let cue = try PCMAsset(interleavedStereo: Array(repeating: [Float(0.03125), 0.015625], count: 8192).flatMap { $0 },
                           sampleRate: 44_100)
    let a = try core.load(master, deck: .a, grid: nil, synced: false)
    let b = try core.load(cue, deck: .b, grid: nil, synced: false)
    try core.setMixer(.volume, value: 0, deck: .b)
    try core.setMixer(.cue, value: 1, deck: .b)
    try core.setMixer(.monitor, value: 1)
    try core.play(deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    _ = core.renderBusesOffline(frames: 512)
    try core.setMixer(.master, value: 0)
    try core.setMixer(.monitor, value: 0.5)
    try core.setMixer(.cueBlend, value: 0.5)
    let transition = core.renderBusesOffline(frames: frames)
    // The archive fixture uses input at one quarter of this test's PCM level.
    let scale = Double(1 << 22)
    for (index, sample) in [0, frames / 2, frames - 1].enumerated() {
        let masterReference = Double([524288, 13169, masterEnd][index]) / scale
        let phonesReference = Double([111741, 88037, phonesEnd][index]) / scale
        #expect(abs(Double(transition.left[sample]) - masterReference) < 0.000003)
        #expect(abs(Double(transition.cueLeft[sample]) - phonesReference) < 0.000003)
    }
    let held = core.renderBusesOffline(frames: 1)
    #expect(held.left[0] == 0 && held.right[0] == 0)
    #expect(abs(held.cueLeft[0] - 0.07578125) < 0.000001)
    #expect(abs(held.cueRight[0] - 0.037890625) < 0.000001)
    #expect(core.snapshot()?.cueBlend == 0.5)
}

@Test func mixerChangesRampAndInvalidValuesLeaveTargetsUnchanged() throws {
    let core = try mixerPair()
    _ = core.renderOffline(frames: 512)
    _ = core.acknowledgements()
    try core.setMixer(.master, value: 0)
    let audio = core.renderOffline(frames: 512)
    #expect(audio.left.first! > 0.19)
    #expect(audio.left.last! > 0 && audio.left.last! < 0.0003)
    #expect(zip(audio.left, audio.left.dropFirst()).allSatisfy { $0 >= $1 })
    #expect(core.renderOffline(frames: 1).left[0] == 0)
    for value in [Double.nan, .infinity, -1, 2] { try core.setMixer(.crossfader, value: value) }
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.crossfader == 0.5)
    #expect(core.acknowledgements().filter { $0.error == .invalid }.count == 4)
}

@Test func deckEQRejectsAnInvalidBandWithoutApplyingTheOthers() throws {
    let core = try SampleTransport(sampleRate: 44_100)
    try core.setEQ(deck: .a, low: 0.4, mid: .nan, high: 1.6)
    core.processControlsWhileIdle()
    let mixer = try #require(core.snapshot()?.a.mixer)
    #expect(mixer.low == 1 && mixer.mid == 1 && mixer.high == 1)
    #expect(core.acknowledgements().last?.error == .invalid)
}

@Test func neutralEQIsTransparentAndEQResetDoesNotResetVolume() throws {
    let core = try mixerPair()
    _ = core.renderOffline(frames: 96)
    let audio = core.renderOffline(frames: 1024)
    #expect(audio.left.allSatisfy { abs($0 - 0.2) < 1e-6 })
    try core.setMixer(.volume, value: 0.3)
    for band in [MixerParameter.low, .mid, .high] { try core.setMixer(band, value: 0) }
    _ = core.renderOffline(frames: 1024)
    let cut = core.renderOffline(frames: 1)
    #expect(abs(cut.left.last! + 0.00285) < 0.00005)
    for band in [MixerParameter.low, .mid, .high] { try core.setMixer(band, value: 1) }
    _ = core.renderOffline(frames: 1024)
    let restored = core.renderOffline(frames: 1)
    #expect(abs(restored.left.last! - 0.0285) < 1e-6)
    #expect(core.snapshot()?.a.mixer.volume == 0.3)
}

@Test(arguments: [
    (64, -3.751, -0.519),
    (128, -3.860, -0.008),
    (256, -3.916, 0.996),
    (512, -3.945, 0.996),
])
func deckEQGainSpansTheCallbackAndCentreUsesTheBlendClock(
    frames: Int, boostEnd: Double, centreEnd: Double
) throws {
    let rate = 44_100.0
    let level: Float = 0.05
    let core = try SampleTransport(sampleRate: rate, outputGain: 1)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: [level, 0], count: 8192).flatMap { $0 },
                             sampleRate: rate)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    try core.setMixer(.low, value: 0)
    _ = core.renderOffline(frames: 1024)
    try core.setMixer(.low, value: 2)
    let boosted = core.renderOffline(frames: frames)
    #expect(abs(Double(boosted.left[0] / level) + 0.100) < 0.003)
    #expect(abs(Double(boosted.left[frames / 2] / level) + 0.629) < 0.003)
    #expect(abs(Double(boosted.left[frames - 1] / level) - boostEnd) < 0.003)
    _ = core.renderOffline(frames: frames)
    try core.setMixer(.low, value: 1)
    let returning = core.renderOffline(frames: frames)
    #expect(abs(Double(returning.left[frames - 1] / level) - centreEnd) < 0.004)
    _ = core.renderOffline(frames: 256)
    #expect(core.renderOffline(frames: 1).left[0] == level)
}

@Test(arguments: [
    (MixerParameter.low, 2.0, 100.0, 11.733),
    (.mid, 2.0, 2500.0, 10.914),
    (.high, 2.0, 10_000.0, 11.722),
    (.low, 0.0, 100.0, -14.046),
    (.mid, 0.0, 1000.0, -13.119),
    (.high, 0.0, 10_000.0, -13.900),
])
func deckEQMatchesArchivedResponse(band: MixerParameter, position: Double, frequency: Double, decibels: Double) throws {
    let rate = 44_100.0
    let core = try SampleTransport(sampleRate: rate, outputGain: 1)
    let tone = (0..<44_100).map { Float(0.08 * sin(2 * .pi * frequency * Double($0) / rate)) }
    let asset = try PCMAsset(interleavedStereo: tone.flatMap { [$0, 0] }, sampleRate: rate)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    try core.setMixer(band, value: position, deck: .a)
    _ = core.renderOffline(frames: 2048)
    let audio = core.renderOffline(frames: 8820)
    let power = audio.left.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(audio.left.count)
    let actual = 10 * log10(power / (0.08 * 0.08 / 2))
    #expect(abs(actual - decibels) < 0.08)
    #expect(audio.right.allSatisfy { $0 == 0 })
}

@Test func filterCutsFrequencyAndRetainsResonanceWhenBypassed() throws {
    let core = try SampleTransport()
    let samples = (0..<48000).flatMap { i -> [Float] in
        let x = Float(sin(2 * .pi * 8000 * Double(i) / 48000)) * 0.3
        return [x, -x]
    }
    let a = try core.load(PCMAsset(interleavedStereo: samples, sampleRate: 48000), deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: a)
    try core.setMixer(.filterX, value: -0.7)
    try core.setMixer(.filterY, value: 0.3)
    try core.setMixer(.filterEnabled, value: 1)
    let filtered = core.renderOffline(frames: 12000)
    #expect(filtered.left.suffix(6000).map { abs($0) }.max()! < 0.001)
    try core.setMixer(.filterEnabled, value: 0)
    let dry = core.renderOffline(frames: 12000)
    #expect(dry.left.suffix(6000).map { abs($0) }.max()! > 0.12)
    #expect(core.snapshot()?.a.mixer.filterY == 0.3)
    for i in dry.left.indices { #expect(abs(dry.left[i] + dry.right[i]) < 1e-6) }
}

@Test func channelFilterMatchesTheArchivedSteadyResponse() throws {
    let rate = 44100.0
    let frequencies = [50.0, 100, 250, 500, 1000, 2500, 5000, 10000]
    let count = 4410
    let tones = frequencies.map { frequency in
        (0..<count).map { sin(2 * .pi * frequency * Double($0) / rate) }
    }
    let samples = (0..<count).flatMap { index -> [Float] in
        let mono = Float(tones.reduce(0) { $0 + $1[index] } * 0.01)
        return [mono, -mono / 2]
    }
    let cases: [(x: Double, y: Double, gains: [Double])] = [
        (0, 0, [-4.02, -12.40, -35.02, -57.28]),
        (0.125, 1, [0.15, 0.62, 4.58, -4.91, -25.39, -55.35]),
        (0.25, 0.5, [0.01, 0.03, 0.20, 0.79, 2.33, -14.26, -35.50]),
        (0.449, 0, [0, 0, 0, 0, 0, -0.02, -0.09, -0.28]),
        (0.45, 1, Array(repeating: 0, count: 8)),
        (0.5, 0, Array(repeating: 0, count: 8)),
        (0.55, 1, Array(repeating: 0, count: 8)),
        (0.551, 0.5, [-0.44, -0.10, -0.01, 0, 0, 0, 0, 0]),
        (0.625, 0, [-28.47, -12.36, -2.67, -0.71, -0.18, -0.03, -0.01, 0]),
        (0.75, 1, [-61.80, -38.63, -10.89, 6.45, 1.52, 0.22, 0.05, 0.01]),
        (1, 0.5, [-110.54, -109.58, -99.13, -77.42, -53.90, -24.45, -4.85, 1.69]),
    ]
    for (x, y, gains) in cases {
        let core = try SampleTransport(sampleRate: rate, outputGain: 1)
        let generation = try core.load(PCMAsset(interleavedStereo: samples + samples, sampleRate: rate),
                                       deck: .a, grid: nil, synced: false)
        try core.setMixer(.filterX, value: x * 2 - 1)
        try core.setMixer(.filterY, value: y)
        try core.setMixer(.filterEnabled, value: 1)
        try core.play(deck: .a, generation: generation)
        _ = core.renderOffline(frames: count)
        let audio = core.renderOffline(frames: count)
        for (index, expected) in gains.enumerated() where expected >= -60 {
            var sine = 0.0, cosine = 0.0
            for frame in 0..<count {
                let phase = 2 * .pi * frequencies[index] * Double(frame) / rate
                sine += Double(audio.left[frame]) * tones[index][frame]
                cosine += Double(audio.left[frame]) * cos(phase)
            }
            let gain = 20 * log10(hypot(sine, cosine) / (Double(count) * 0.005))
            #expect(abs(gain - expected) < 0.12, "X \(x), Y \(y), \(frequencies[index]) Hz")
        }
        #expect(zip(audio.left, audio.right).allSatisfy { abs($0 / 2 + $1) < 1e-7 })
    }
}

@Test func channelFilterFollowsTheArchivedSweepAndRelease() throws {
    let rate = 44100.0
    let scale = 16777216.0
    let lead = 256
    let count = 2048
    let indices = [0, 4, 15, 31, 63, 67, 68, 95, 127, 255, 511, 1023]
    let sequence: [(x: Double, y: Double, enabled: Bool, samples: [Int])] = [
        (0.2, 0.25, true, [-971834, -691980, 704584, 125485, 902080, 991849,
                           969122, -759877, -143794, 496718, -355258, 237474]),
        (0.8, 0.9, true, [-157140, -351241, 365032, -1161729, -42753, -598062,
                          -709258, 1115563, 112132, -166886, -1367193, 724082]),
        (0.2, 0.5, true, [-954587, -1244424, -1090174, 822145, -895142, -562908,
                          -447263, -34287, 980121, -901565, 277939, -29800]),
        (0.5, 0.5, true, [488409, 565514, -345579, 728414, 173908, 733543,
                          838987, -1018329, -128295, 341054, 998471, -912623]),
        (0.6, 0.75, true, [-63211, 482997, 850090, -980892, 395973, -160913,
                           -302063, 766929, -729687, -955806, -407508, 766319]),
        (0.6, 0.75, false, [933817, 588450, -802469, 40003, -989843, -917277,
                            -851491, 332191, 868582, 350910, -833440, 491582]),
    ]
    let signal = (0..<(lead + sequence.count * count)).flatMap { frame -> [Float] in
        let pcm = (1_000_000 * sin(2 * .pi * 997 * Double(frame) / rate)).rounded()
        return [Float(pcm / scale), 0]
    }
    let core = try SampleTransport(sampleRate: rate, outputGain: 1)
    let generation = try core.load(PCMAsset(interleavedStereo: signal, sampleRate: rate),
                                   deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: lead)
    for (x, y, enabled, samples) in sequence {
        try core.setMixer(.filterX, value: x * 2 - 1)
        try core.setMixer(.filterY, value: y)
        try core.setMixer(.filterEnabled, value: enabled ? 1 : 0)
        let output = core.renderOffline(frames: count)
        for (index, expected) in zip(indices, samples) {
            #expect(abs(Double(output.left[index]) - Double(expected) / scale) < 0.000035,
                    "X \(x), enabled \(enabled), frame \(index)")
        }
        #expect(output.right.allSatisfy { $0 == 0 })
    }
}

@Test(arguments: [44100.0, 48000, 96000])
func channelFilterReleaseKeepsTheSameTimeAcrossRates(rate: Double) throws {
    let core = try SampleTransport(sampleRate: rate, outputGain: 1)
    let source = try PCMAsset(interleavedStereo: Array(repeating: 0.125, count: 16384), sampleRate: rate)
    let generation = try core.load(source, deck: .a, grid: nil, synced: false)
    try core.setMixer(.filterX, value: 0.8)
    try core.setMixer(.filterEnabled, value: 1)
    try core.play(deck: .a, generation: generation)
    let held = core.renderOffline(frames: 4096)
    #expect(abs(held.left[4095]) < 0.000001)

    try core.setMixer(.filterEnabled, value: 0)
    let released = core.renderOffline(frames: 1024)
    for frame in [1, 32, 64, 128, 256, 512, 1024] {
        let expected = 0.125 * (1 - pow(0.99, Double(frame) * 44100 / rate))
        #expect(abs(Double(released.left[frame - 1]) - expected) < 0.000001)
    }
}

@Test func onlyAudibleMasterOverlapCountsAsAPair() throws {
    let core = try mixerPair()
    try core.setMixer(.crossfader, value: 0)
    // Let smoothing finish before loading again to reset the pair generation.
    _ = core.renderOffline(frames: 512)
    try core.stopAll()
    core.processControlsWhileIdle()
    let replacement = try core.load(
        PCMAsset(interleavedStereo: Array(repeating: [Float(0), 0.8], count: 96000).flatMap { $0 }, sampleRate: 48000),
        deck: .b, grid: nil, synced: false)
    let a = try #require(core.snapshot()?.a.generation)
    try core.play(deck: .a, generation: a)
    try core.play(deck: .b, generation: replacement)
    try core.setMixer(.cue, value: 1, deck: .b)
    _ = core.renderBusesOffline(frames: 1024)
    #expect(core.snapshot()?.pairedFrames == 0)
    try core.setMixer(.crossfader, value: 0.5)
    _ = core.renderOffline(frames: 1024)
    #expect(try #require(core.snapshot()?.pairedFrames) > 0)
}

@Test func rapidMixerAndResonantFilterChangesRemainFinite() throws {
    let core = try mixerPair()
    for i in 0..<256 {
        try core.setMixer(.filterEnabled, value: 1)
        try core.setMixer(.filterX, value: Double(i % 21) / 10 - 1)
        try core.setMixer(.filterY, value: Double(i % 11) / 10)
        try core.setMixer(.crossfader, value: Double(i % 7) / 6)
        let block = core.renderBusesOffline(frames: 128)
        #expect(block.left.allSatisfy { $0.isFinite && abs($0) < 10 })
        #expect(block.cueLeft.allSatisfy { $0.isFinite })
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    }
}
