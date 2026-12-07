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
    let first = core.renderOffline(frames: 1024)
    #expect(abs(first.left.last! - 0.2) < 1e-6)
    #expect(first.right.last! == 0)
    #expect(core.snapshot()?.b.sourceFrame == 1024)
    try core.setMixer(.crossfader, value: 1)
    let next = core.renderOffline(frames: 1024)
    #expect(next.left.last! == 0)
    #expect(abs(next.right.last! - 0.4) < 1e-6)
    try core.setMixer(.volume, value: 0, deck: .b)
    let muted = core.renderOffline(frames: 1024)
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
        let audio = core.renderOffline(frames: 512)
        #expect(abs(audio.left[511] - 0.2 * left) < 1e-6)
        #expect(abs(audio.right[511] - 0.4 * right) < 1e-6)
    }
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
    #expect(cut.left[0] > 0.19 && cut.left[239] == 0)
    #expect(zip(cut.left, cut.left.dropFirst()).allSatisfy { abs($0 - $1) < 0.001 })
    #expect(cut.cueLeft.allSatisfy { abs($0 - 0.2) < 1e-6 })
    #expect(cut.right.allSatisfy { abs($0 - 0.4) < 1e-6 })

    try core.setMixer(.crossfader, value: 0.01)
    let opposite = core.renderOffline(frames: 512)
    #expect(abs(opposite.left[511] - 0.2) < 1e-6)
    #expect(opposite.right[511] == 0)
    try core.setMixer(.crossfaderAssignment, value: 0, deck: .b)
    let direct = core.renderOffline(frames: 512)
    #expect(abs(direct.right[511] - 0.4) < 1e-6)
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
    #expect(audio.cueRight.allSatisfy { abs($0 - 0.4) < 1e-6 })
    let file = try AVAudioFile(forReading: await recorder.finish())
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024))
    try file.read(into: buffer)
    #expect(UnsafeBufferPointer(start: buffer.floatChannelData![1], count: 1024).allSatisfy { $0 == 0 })
    try core.setMixer(.cueBlend, value: 1)
    let masterCue = core.renderBusesOffline(frames: 1024)
    #expect(abs(masterCue.cueLeft.last! - 0.1) < 1e-6)
    #expect(masterCue.cueRight.last! == 0)
}

@Test func mixerChangesRampAndInvalidValuesLeaveTargetsUnchanged() throws {
    let core = try mixerPair()
    _ = core.renderOffline(frames: 512)
    _ = core.acknowledgements()
    try core.setMixer(.master, value: 0)
    let audio = core.renderOffline(frames: 512)
    #expect(audio.left.first! > 0.19)
    #expect(audio.left[239] == 0)
    for i in 1..<240 { #expect(abs(audio.left[i] - audio.left[i - 1]) < 0.001) }
    for value in [Double.nan, .infinity, -1, 2] { try core.setMixer(.crossfader, value: value) }
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.crossfader == 0.5)
    #expect(core.acknowledgements().filter { $0.error == .invalid }.count == 4)
}

@Test func neutralEQIsTransparentAndEQResetDoesNotResetVolume() throws {
    let core = try mixerPair()
    _ = core.renderOffline(frames: 96)
    let audio = core.renderOffline(frames: 1024)
    #expect(audio.left.allSatisfy { abs($0 - 0.2) < 1e-6 })
    try core.setMixer(.volume, value: 0.3)
    for band in [MixerParameter.low, .mid, .high] { try core.setMixer(band, value: 0) }
    let killed = core.renderOffline(frames: 1024)
    #expect(abs(killed.left.last!) < 1e-6)
    for band in [MixerParameter.low, .mid, .high] { try core.setMixer(band, value: 1) }
    let restored = core.renderOffline(frames: 1024)
    #expect(abs(restored.left.last! - 0.06) < 1e-6)
    #expect(core.snapshot()?.a.mixer.volume == 0.3)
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
