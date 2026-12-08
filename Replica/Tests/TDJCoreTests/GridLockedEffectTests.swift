import Foundation
import Testing

@testable import TDJCore

// 120 BPM at 8 kHz: one beat is 4000 frames. Ungridded decks follow the master clock.
private func gridRender(_ samples: [Float], effect: PerformanceEffect?, x: Double, frames: Int) throws -> (
    left: [Float], right: [Float]
) {
    let core = try SampleTransport(sampleRate: 8000)
    let generation = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: 8000), deck: .a, grid: nil, synced: false)
    try core.setMasterBPM(120)
    if let effect { try core.setEffect(effect.rawValue, slot: 0, x: x, y: 1, enabled: true, deck: .a) }
    try core.play(deck: .a, generation: generation)
    var audio = (left: [Float](), right: [Float]())
    for offset in stride(from: 0, to: frames, by: 256) {
        let block = core.renderOffline(frames: min(256, frames - offset))
        audio.left.append(contentsOf: block.left)
        audio.right.append(contentsOf: block.right)
    }
    #expect(audio.left.allSatisfy { $0.isFinite })
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    return audio
}
@Test func flangerPeriodFollowsTheElevenArchivedPadBands() {
    let effect = PerformanceEffect.flanger
    let periods: [Double] = [64, 32, 16, 8, 4, 2, 1.5, 1, 0.75, 0.5, 0.25]
    for (index, beats) in periods.enumerated() {
        #expect(effect.gridBeats(x: (Double(index) + 0.5) / 11) == beats)
    }
    for index in 1..<periods.count {
        let boundary = Float(index) / 11
        for x in [boundary.nextDown, boundary, boundary.nextUp] {
            #expect(effect.gridBeats(x: Double(x)) == periods[Int(x * 11)])
        }
    }
    #expect(effect.gridBeats(x: 0) == 64)
    #expect(effect.gridBeats(x: 1) == 0.25)
    #expect(effect.gridBeats(x: .nan) == nil)
}

@Test(arguments: [64, 512]) func flangerDryGainRecoversOnLift(block: Int) throws {
    let rate = block == 64 ? 44100.0 : 48000.0
    let core = try SampleTransport(sampleRate: rate)
    let input = (0..<4096).flatMap { _ -> [Float] in [0, 0.2] }
    let generation = try core.load(
        PCMAsset(interleavedStereo: input, sampleRate: rate), deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    let dry = core.renderOffline(frames: 512).right[511]
    #expect(dry > 0.05)
    let effect = PerformanceEffect.flanger.rawValue
    try core.setEffect(effect, slot: 0, x: 1, y: 0.6, enabled: true, deck: .a)
    _ = core.renderOffline(frames: 512)
    let partial = core.renderOffline(frames: 128)
    #expect(partial.right.allSatisfy { abs($0 - 0.4 * dry) < 0.00002 })
    try core.setEffect(effect, slot: 0, x: 1, y: 1, enabled: true, deck: .a)
    _ = core.renderOffline(frames: 512)
    let full = core.renderOffline(frames: 128)
    #expect(full.left.allSatisfy { $0 == 0 })
    #expect(full.right.allSatisfy { $0 == 0 })
    try core.setEffect(effect, slot: 0, x: 1, y: 1, enabled: false, deck: .a)
    let released = (0..<(512 / block)).flatMap { _ in core.renderOffline(frames: block).right }
    #expect(released[0] == 0)
    #expect(released[128] > 0.4 * dry && released[128] < 0.6 * dry)
    #expect(abs(released[511] - dry) < 0.005 * dry)
    #expect(zip(released, released.dropFirst()).allSatisfy { abs($0 - $1) <= 0.004 * dry })
    #expect(core.renderOffline(frames: 64).right.allSatisfy { $0 == dry })
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test func flangerReturnsTheSameLeftInputEchoInBothChannels() throws {
    let rate = 44100.0
    let core = try SampleTransport(sampleRate: rate)
    var input = [Float](repeating: 0, count: 4096 * 2)
    input[1024 * 2] = 0.2
    let generation = try core.load(
        PCMAsset(interleavedStereo: input, sampleRate: rate), deck: .a, grid: nil, synced: false)
    try core.setEffect(PerformanceEffect.flanger.rawValue, slot: 0, x: 1, y: 1, enabled: true, deck: .a)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 512)
    let audio = core.renderOffline(frames: 1024)
    let difference = zip(audio.left, audio.right).map { abs($0 - $1) }.max() ?? 0
    #expect(difference == 0)
    #expect(audio.left[512] == 0)
    #expect(audio.left[528..<600].contains { abs($0) > 0.015 })
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

private func beatmasherFixture() throws -> (SampleTransport, [Float]) {
    let tags = (0..<24000).map { 0.1 + Float($0) * 0.00002 }
    let input = tags.flatMap { [$0, -$0] }
    let core = try SampleTransport(sampleRate: 44100)
    let generation = try core.load(
        PCMAsset(interleavedStereo: input, sampleRate: 44100), deck: .a, grid: nil, synced: false)
    try core.setMasterBPM(120)
    try core.setEffect(PerformanceEffect.beatmasher.rawValue, slot: 0, x: 1, y: 1, enabled: false, deck: .a)
    try core.play(deck: .a, generation: generation)
    return (core, tags)
}

@Test func beatmasherEarlyPressRepeatsAudioFromBeforeTheTouch() throws {
    let (core, tags) = try beatmasherFixture()
    let press = 1024
    _ = core.renderOffline(frames: press)
    try core.setEffect(PerformanceEffect.beatmasher.rawValue, slot: 0, x: 1, y: 1, enabled: true, deck: .a)
    let audio = (0..<13).flatMap { _ in core.renderOffline(frames: 256).left }
    #expect(abs(audio[2400 - press] - tags[2400] * 0.5) < 0.00001)
    let difference = (3328..<3584).map { abs(audio[$0 - press] - tags[$0 - 2756] * 0.5) }.max() ?? 1
    #expect(difference < 0.00001)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test func beatmasherLatePressWaitsForTheNextCellAndCompletesTheFadeOnLift() throws {
    let (core, tags) = try beatmasherFixture()
    let press = 7000
    _ = core.renderOffline(frames: press)
    try core.setEffect(PerformanceEffect.beatmasher.rawValue, slot: 0, x: 1, y: 1, enabled: true, deck: .a)
    let audio = (0..<40).flatMap { _ in core.renderOffline(frames: 256).left }
    let lift = press + audio.count
    #expect(abs(audio[10000 - press] - tags[10000] * 0.5) < 0.00001)
    let difference = (14300..<14500).map { abs(audio[$0 - press] - tags[$0 - 2756] * 0.5) }.max() ?? 1
    #expect(difference < 0.00002)
    try core.setEffect(PerformanceEffect.beatmasher.rawValue, slot: 0, x: 1, y: 1, enabled: false, deck: .a)
    let tail = (0..<5).flatMap { _ in core.renderOffline(frames: 64).left }
    #expect(abs(tail[0] - (audio.last ?? 0)) < 0.002)
    #expect(zip(tail, tail.dropFirst()).allSatisfy { abs($0 - $1) < 0.002 })
    #expect(abs(tail[319] - tags[lift + 319] * 0.5) < 0.00001)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test func beatmasherDropsThePreviousTrackCaptureOnLoad() throws {
    let (core, _) = try beatmasherFixture()
    _ = core.renderOffline(frames: 1024)
    try core.setEffect(PerformanceEffect.beatmasher.rawValue, slot: 0, x: 1, y: 1, enabled: true, deck: .a)
    let original = core.renderOffline(frames: 3072).left
    #expect((original.last ?? 0) > 0.04)
    try core.stopAll()
    let input = (0..<10000).flatMap { _ -> [Float] in [-0.3, 0.3] }
    let generation = try core.load(
        PCMAsset(interleavedStereo: input, sampleRate: 44100), deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 512)
    let replaced = (0..<16).flatMap { _ in core.renderOffline(frames: 256).left }
    #expect(replaced.allSatisfy { $0 <= 0 })
    #expect(replaced.contains { $0 < -0.12 })
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test func beatmasherUsesSixRecordedPadBands() {
    let effect = PerformanceEffect.beatmasher
    let periods: [Double] = [4, 2, 1, 0.5, 0.25, 0.125]
    for (index, beats) in periods.enumerated() {
        #expect(effect.gridBeats(x: (Double(index) + 0.5) / 6) == beats)
    }
    for index in 1..<periods.count {
        let threshold = Float(index) / 6
        for x in [threshold.nextDown, threshold, threshold.nextUp] {
            #expect(effect.gridBeats(x: Double(x)) == periods[Int(x * 6)])
        }
    }
    #expect(effect.gridBeats(x: 0) == 4)
    #expect(effect.gridBeats(x: 1) == 0.125)
}

@Test func gaterUsesTwoThirdsOfEachGridDivisionWithFades() throws {
    let input = (0..<12000).flatMap { _ -> [Float] in [0.4, -0.4] }
    let audio = try gridRender(input, effect: .gater, x: 0, frames: 8000)
    // The stereo difference cancels the Gater's shared noise.
    let gated = zip(audio.left, audio.right).map { $0 - $1 }
    for start in [0, 4000] {
        let open = gated[(start + 300)..<(start + 2600)]
        let error = open.map { abs($0 - 0.4) }.max() ?? 1
        #expect(error < 0.00002)
        #expect(((start + 2700)..<(start + 3900)).allSatisfy { abs(gated[$0]) < 0.000001 })
    }
    #expect(abs(gated[2666 - 23] - 0.2) < 0.001)
    #expect(abs(gated[4000 + 23] - 0.2) < 0.001)
}

@Test(arguments: [(0.0, 1.0), (0.25, 0.5), (0.5, 0.25), (0.75, 0.125), (1.0, 0.125)])
func gaterDivisionsFollowTheFourPadBands(x: Double, beats: Double) throws {
    #expect(PerformanceEffect.gater.gridBeats(x: x) == beats)
    let input = (0..<12000).flatMap { _ -> [Float] in [0.4, -0.4] }
    let audio = try gridRender(input, effect: .gater, x: x, frames: 12000)
    let signal = zip(audio.left, audio.right).map { $0 - $1 }
    let period = Int(beats * 4000)
    for start in [period, period * 2] {
        #expect(signal[start + period / 2] > 0.39)
        #expect(abs(signal[start + period * 5 / 6]) < 0.000001)
    }
}

@Test func gaterOpensOffGridThenWaitsForTheNextPulse() throws {
    let core = try SampleTransport(sampleRate: 8000)
    let input = (0..<8000).flatMap { _ -> [Float] in [0.4, -0.4] }
    let generation = try core.load(
        PCMAsset(interleavedStereo: input, sampleRate: 8000), deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 750)
    try core.setEffect(PerformanceEffect.gater.rawValue, slot: 0, x: 0, y: 1, enabled: true, deck: .a)
    let rendered = core.renderOffline(frames: 3500)
    let signal = zip(rendered.left, rendered.right).map { $0 - $1 }
    #expect(signal[100] > 0.39)
    #expect(abs(signal[2900]) < 0.000001)
    #expect(signal[3350] > 0.39)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test func gaterNoiseFilterStaysBoundedDuringAbruptPadMoves() throws {
    let core = try SampleTransport(sampleRate: 8000)
    let silence = [Float](repeating: 0, count: 8192 * 2)
    let generation = try core.load(
        PCMAsset(interleavedStereo: silence, sampleRate: 8000), deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    var peak: Float = 0
    for index in 0..<128 {
        let x = index.isMultiple(of: 2) ? 0.0 : 1.0
        try core.setEffect(PerformanceEffect.gater.rawValue, slot: 0, x: x, y: 1, enabled: true, deck: .a)
        let audio = core.renderOffline(frames: 47)
        #expect(audio.left.allSatisfy { $0.isFinite })
        peak = max(peak, audio.left.map(abs).max() ?? 0)
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    }
    #expect(peak > 0.01 && peak < 0.5)
}
