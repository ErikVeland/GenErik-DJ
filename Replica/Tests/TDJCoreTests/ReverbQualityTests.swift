import Foundation
import Testing

@testable import TDJCore

private func reverbImpulse(_ kind: PerformanceEffect, size: Double, polarity: Float = 1, amount: Double = 1,
                           reengage: Bool = false) throws -> (
    left: [Float], right: [Float]
) {
    let rate = 48000.0
    var samples = [Float](repeating: 0, count: 48000 * 4 * 2)
    samples[4800 * 2] = 0.5 * polarity
    samples[4800 * 2 + 1] = 0.5 * polarity
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil, synced: false)
    try core.setEffect(kind.rawValue, slot: 0, x: size, y: amount, enabled: true, deck: .a)
    try core.play(deck: .a, generation: generation)
    let end = 48000 * 4
    if reengage {
        let first = core.renderOffline(frames: 12000)
        try core.setEffect(kind.rawValue, slot: 0, x: size, y: amount, enabled: false, deck: .a)
        let released = core.renderOffline(frames: 2400)
        try core.setEffect(kind.rawValue, slot: 0, x: size, y: amount, enabled: true, deck: .a)
        let rest = core.renderOffline(frames: end - 14400)
        return (first.left + released.left + rest.left, first.right + released.right + rest.right)
    }
    let audio = core.renderOffline(frames: end)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    return (audio.left, audio.right)
}

@Test(arguments: [false, true])
func iceverbAmountStopsIncreasingAtThePadMidpoint(reengage: Bool) throws {
    let half = try reverbImpulse(.iceverb, size: 0.5, amount: 0.25, reengage: reengage)
    let midpoint = try reverbImpulse(.iceverb, size: 0.5, amount: 0.5, reengage: reengage)
    let full = try reverbImpulse(.iceverb, size: 0.5, amount: 1, reengage: reengage)
    #expect(midpoint.left == full.left && midpoint.right == full.right)
    #expect(midpoint.right.contains { abs($0) > 0.00001 })
    #expect(zip(half.left[4801...], midpoint.left[4801...]).allSatisfy { abs(2 * $0 - $1) < 0.000001 })
    #expect(zip(half.right[4801...], midpoint.right[4801...]).allSatisfy { abs(2 * $0 - $1) < 0.000001 })
}

@Test(arguments: [
    (0.0, 0.3, [0, 0, 2, -13, -6, 26, 101, -88, -237, 559, 141, -20], [0, 5, 55, -86, 365]),
    (0.25, 1.0, [1, 19, 45, 31, 198, 726, -127, -1111, -406, 524, 413, 422], [0, -7, -342, 227, -303]),
    (0.5, 1.0, [16, 218, 323, -76, -266, 28, 1869, -1689, -3940, -2134, 238, -933], [9, 486, -3192, -2371, -3258]),
    (0.75, 0.3, [81, 496, -1136, 122, 243, 1089, -1297, -1470, -2282, -4378, 876, -2834], [48, 432, -1969, 3439, -761]),
    (1.0, 1.0, [734, -3733, -6110, 1101, 1101, 361, -821, -4918, -1500, 6167, -8262, -4306], [440, -21, -8016, 859, -2926]),
])
func iceverbImpulseMatchesTheArchivedStereoResponse(reference: (x: Double, y: Double, left: [Int], right: [Int])) throws {
    let rate = 44100.0
    let first = 4096
    let sampleOffsets = [0, 4, 10, 227, 368, 763, 1999, 2662, 2720, 5325, 8000, 12000]
    let frames = first + 16384
    var samples = [Float](repeating: 0, count: frames * 2)
    samples[2 * first] = 0.25
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil)
    try core.setEffect(PerformanceEffect.iceverb.rawValue, slot: 0, x: reference.x, y: reference.y, enabled: true, deck: .a)
    try core.play(deck: .a, generation: generation)
    let audio = core.renderOffline(frames: frames)
    #expect(audio.right[first..<(first + 2662)].allSatisfy { $0 == 0 })
    for (offset, archived) in zip(sampleOffsets, reference.left) {
        let dry = offset == 0 ? 1.0 : 0.0
        let wet = Double(audio.left[first + offset]) / 0.125 - dry
        #expect(abs(wet - Double(archived) / 4_194_304) < 0.000005)
    }
    for (offset, archived) in zip(sampleOffsets.suffix(reference.right.count), reference.right) {
        let wet = Double(audio.right[first + offset]) / 0.125
        #expect(abs(wet - Double(archived) / 4_194_304) < 0.000005)
    }
}

@Test func reverbsKeepTheirStereoTailsAndMonoEnergy() throws {
    for (effect, minimumDensity) in [(PerformanceEffect.reverb, 0.65), (.iceverb, 0.95)] {
        let audio = try reverbImpulse(effect, size: 0.5)
        let left = audio.left[24000..<48000].map(Double.init)
        let right = audio.right[24000..<48000].map(Double.init)
        let leftEnergy = left.reduce(0) { $0 + $1 * $1 }
        let rightEnergy = right.reduce(0) { $0 + $1 * $1 }
        let cross = zip(left, right).reduce(0) { $0 + $1.0 * $1.1 }
        let density = Double(left.filter { abs($0) > 1e-8 }.count) / Double(left.count)
        let monoEnergy = zip(left, right).reduce(0) { $0 + pow(($1.0 + $1.1) * 0.5, 2) }
        #expect(audio.left.allSatisfy { $0.isFinite && abs($0) < 1 })
        #expect(audio.right.allSatisfy { $0.isFinite && abs($0) < 1 })
        #expect(leftEnergy > 1e-8 && rightEnergy > 1e-8)
        #expect(density > minimumDensity)
        #expect(abs(cross / sqrt(leftEnergy * rightEnergy)) < 0.6)
        #expect(monoEnergy > (leftEnergy + rightEnergy) * 0.1)
    }
}

@Test func iceverbSweepLiftAndReengagementMatchTheArchivedResponse() throws {
    let rate = 44100.0
    let first = 4096
    let frames = first + 16384
    let offsets = [0, 4, 255, 1000, 2662, 4096, 4100, 4200, 4600, 6758, 8192,
                   8196, 8300, 8800, 10854, 12288, 12292, 12388, 14950, 15100, 15900]
    let archived = [
        [1, 11, -19, -41, -667, 153, 165, -341, -1514, -193, -1346,
         -589, 2302, -1571, -1305, 146, -1618, 6211, 3640, -2127, 2486],
        [0, 0, 0, 0, 0, -791, -861, 1396, 447, -2022, -2418,
         -2169, 3371, -444, 1672, 4680, 4465, -3203, 6476, -590, -298],
    ]
    var samples = [Float](repeating: 0, count: frames * 2)
    for impulse in stride(from: first, to: frames, by: 4096) {
        samples[2 * impulse] = 0.25
    }
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil)
    let effect = PerformanceEffect.iceverb.rawValue
    try core.setEffect(effect, slot: 0, x: 0.25, y: 0.3, enabled: true, deck: .a)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: first)
    let initial = core.renderOffline(frames: 4096)
    try core.setEffect(effect, slot: 0, x: 0.75, y: 0.45, enabled: true, deck: .a)
    let sweep = core.renderOffline(frames: 4096)
    try core.setEffect(effect, slot: 0, x: 0.75, y: 0.45, enabled: false, deck: .a)
    let lift = core.renderOffline(frames: 4096)
    try core.setEffect(effect, slot: 0, x: 0.75, y: 0.45, enabled: true, deck: .a)
    let restart = core.renderOffline(frames: 4096)
    let output = [initial.left + sweep.left + lift.left + restart.left,
                  initial.right + sweep.right + lift.right + restart.right]
    for channel in 0..<2 {
        for (frame, fixedPoint) in zip(offsets, archived[channel]) {
            let dry = channel == 0 && frame.isMultiple(of: 4096) ? 1.0 : 0.0
            let wet = Double(output[channel][frame]) / 0.125 - dry
            #expect(abs(wet - Double(fixedPoint) / 4_194_304) < 0.000005)
        }
    }
}

@Test func reverbSizeExtendsTheTailAndPolarityRemainsLinear() throws {
    for effect in [PerformanceEffect.reverb, .iceverb] {
        let short = try reverbImpulse(effect, size: 0)
        let long = try reverbImpulse(effect, size: 1)
        let inverted = try reverbImpulse(effect, size: 1, polarity: -1)
        let shortEnergy = short.left[96000..<144000].reduce(0.0) { $0 + Double($1) * Double($1) }
        let longEnergy = long.left[96000..<144000].reduce(0.0) { $0 + Double($1) * Double($1) }
        #expect(longEnergy > shortEnergy * 10)
        #expect(zip(long.left, inverted.left).allSatisfy { abs($0 + $1) < 1e-7 })
        #expect(zip(long.right, inverted.right).allSatisfy { abs($0 + $1) < 1e-7 })
    }
}

@Test(arguments: [44_100.0, 48_000.0],
      [(0.0, [-59_496, -33_332, -44_832, -78_184]),
       (0.1, [-1_747_014, -1_559_103, -1_653_330, -1_841_049]),
       (0.5, [-751_229, -695_224, -723_693, -778_152])])
func reverbFirstReflectionsMatchTheArchivedStereoPaths(rate: Double, reference: (size: Double, gains: [Int])) throws {
    let arrivals = [[5333, 5987], [5653, 5023]]
    let impulse = 4096
    let frames = impulse + Int(0.15 * rate)
    for source in 0..<2 {
        var samples = [Float](repeating: 0, count: frames * 2)
        samples[impulse * 2 + source] = 0.25
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.load(PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil)
        try core.setEffect(PerformanceEffect.reverb.rawValue, slot: 0, x: reference.size, y: 1, enabled: true, deck: .a)
        try core.play(deck: .a, generation: generation)
        let rendered = core.renderOffline(frames: frames)
        let output = [rendered.left, rendered.right]
        let dry = output[source][impulse]
        #expect(dry == 0.125 && output[1 - source][impulse] == 0)
        for destination in 0..<2 {
            let first = impulse + Int((Double(arrivals[destination][source]) * rate / 44_100).rounded())
            #expect(output[destination][(impulse + 1)..<first].allSatisfy { $0 == 0 })
            let target = Double(reference.gains[destination * 2 + source]) / 4_194_304
            #expect(abs(Double(output[destination][first] / dry) - target) < 0.00001)
        }
    }
}

@Test func reverbReleasePreservesTheTailAndZeroYStopsIt() throws {
    for effect in [PerformanceEffect.reverb, .iceverb] {
        let rate = 48000.0
        var samples = [Float](repeating: 0, count: 48000 * 2 * 2)
        samples[4800 * 2] = 0.5
        samples[4800 * 2 + 1] = 0.5
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.load(
            PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil, synced: false)
        try core.setEffect(effect.rawValue, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a)
        try core.play(deck: .a, generation: generation)
        _ = core.renderOffline(frames: 24000)

        try core.setEffect(effect.rawValue, slot: 0, x: 0.5, y: 1, enabled: false, deck: .a)
        let released = core.renderOffline(frames: 4800)
        let lateEnergy = released.left[480...].reduce(0.0) { $0 + Double($1) * Double($1) }
        #expect(lateEnergy > 1e-8)
        #expect(released.left.allSatisfy { $0.isFinite })
        #expect(released.right.allSatisfy { $0.isFinite })

        try core.setEffect(effect.rawValue, slot: 0, x: 0.5, y: 0, enabled: false, deck: .a)
        let muted = core.renderOffline(frames: 960)
        #expect(muted.left[480...].allSatisfy { $0 == 0 })
        #expect(muted.right[480...].allSatisfy { $0 == 0 })

        try core.setEffect(effect.rawValue, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a)
        let restarted = core.renderOffline(frames: 4800)
        #expect(restarted.left.allSatisfy { $0 == 0 })
        #expect(restarted.right.allSatisfy { $0 == 0 })
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    }
}

private let reverbTailFixtures: [(x: Double, source: Int, left: [(Int, Int)], right: [(Int, Int)])] = [
    (0.075, 0, [(10666, 251856), (16973, 88379), (24249, -18101), (27095, -11937)],
     [(10356, 267139), (17329, -54861), (23317, -20982), (28716, -6513)]),
    (0.2, 1, [(10356, -270222), (17075, 125695), (25161, -48884), (31242, 33730)],
     [(10046, 281788), (16663, -134014), (22042, -50251), (29236, 35482)]),
    (0.5, 0, [(10666, 159660), (16973, 90755), (24249, -32427), (31242, -26993)],
     [(10356, 165382), (17329, -57890), (23317, -34993), (32066, -17664)]),
    (1.0, 1, [(10356, -165383), (17075, 88963), (25161, -41210), (31242, 32432)],
     [(10046, 171308), (16663, -94008), (24851, 41936), (29236, 32665)]),
]

@Test(arguments: reverbTailFixtures)
func reverbFeedbackMatchesTheArchivedTail(reference: (x: Double, source: Int, left: [(Int, Int)], right: [(Int, Int)])) throws {
    let rate = 44100.0
    let first = 4096
    let frames = first + 32768
    var samples = [Float](repeating: 0, count: frames * 2)
    samples[2 * first + reference.source] = 0.25
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil)
    try core.setEffect(PerformanceEffect.reverb.rawValue, slot: 0, x: reference.x, y: 1, enabled: true, deck: .a)
    try core.play(deck: .a, generation: generation)
    let audio = core.renderOffline(frames: frames)
    for (channel, archived) in [(audio.left, reference.left), (audio.right, reference.right)] {
        for (offset, sample) in archived {
            let wet = Double(channel[first + offset]) / 0.125
            #expect(abs(wet - Double(sample) / 4_194_304) < 0.000005)
        }
    }
}

@Test func reverbPadMotionKeepsTheArchivedReflections() throws {
    let rate = 44100.0
    let first = 4096
    let frames = first + 32768
    let impulses = [0, 4096, 4352, 8256, 12288, 16448, 16640]
    let archived = [
        [(5333, -1026210), (5334, 147751), (9429, -560487), (9685, 0), (14762, 119121),
         (16426, -129760), (17621, 0), (21781, -241675), (21973, -585145), (27306, 116231)],
        [(5653, -981775), (9749, -539941), (14452, 123391), (16550, -121229),
         (22101, -229106), (22293, -552588), (26996, 128427), (31000, 813)],
    ]
    var samples = [Float](repeating: 0, count: frames * 2)
    for impulse in impulses {
        samples[2 * (impulse + first)] = 0.25
    }
    let core = try SampleTransport(sampleRate: rate)
    let deck = DeckID.a
    let generation = try core.load(PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: deck, grid: nil)
    let effect = PerformanceEffect.reverb.rawValue
    try core.setEffect(effect, slot: 0, x: 0.2, y: 0.75, enabled: true, deck: deck)
    try core.play(deck: deck, generation: generation)
    _ = core.renderOffline(frames: first)
    let original = core.renderOffline(frames: 4096)
    try core.setEffect(effect, slot: 0, x: 0.2, y: 0, enabled: true, deck: deck)
    let zero = core.renderOffline(frames: 4096)
    try core.setEffect(effect, slot: 0, x: 0.5, y: 0, enabled: true, deck: deck)
    let resized = core.renderOffline(frames: 4096)
    try core.setEffect(effect, slot: 0, x: 0.5, y: 0, enabled: false, deck: deck)
    let released = core.renderOffline(frames: 4096)
    try core.setEffect(effect, slot: 0, x: 0.35, y: 0.6, enabled: true, deck: deck)
    let pressed = core.renderOffline(frames: 16384)
    let output = [original.left + zero.left + resized.left + released.left + pressed.left,
                  original.right + zero.right + resized.right + released.right + pressed.right]
    for (samples, reference) in zip(output, archived) {
        for (frame, expected) in reference {
            #expect(abs(Double(samples[frame]) / 0.125 - Double(expected) / 4_194_304) < 0.000005)
        }
    }
}

@Test func changingAReleasedReverbFadesWithoutReplayingItsHistory() throws {
    let rate = 48000.0
    var samples = [Float](repeating: 0, count: 48000 * 2 * 2)
    samples[4800 * 2] = 0.5
    samples[4800 * 2 + 1] = 0.5
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil, synced: false)
    try core.setEffect(PerformanceEffect.iceverb.rawValue, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 24000)
    try core.setEffect(PerformanceEffect.iceverb.rawValue, slot: 0, x: 0.5, y: 1, enabled: false, deck: .a)
    let released = core.renderOffline(frames: 480)
    let last = try #require(released.left.last)
    #expect(abs(last) > 1e-8)

    try core.setEffect(PerformanceEffect.delay.rawValue, slot: 0, x: 0.5, y: 1, enabled: false, deck: .a)
    let changed = core.renderOffline(frames: 960)
    #expect(abs(changed.left[0] - last) < abs(last) * 0.02 + 1e-7)
    #expect(changed.left[480...].allSatisfy { $0 == 0 })
    #expect(changed.right[480...].allSatisfy { $0 == 0 })

    try core.setEffect(PerformanceEffect.iceverb.rawValue, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a)
    let restarted = core.renderOffline(frames: 4800)
    #expect(restarted.left.allSatisfy { $0 == 0 })
    #expect(restarted.right.allSatisfy { $0 == 0 })
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test(arguments: [(PerformanceEffect.reverb, 0.0, 1.0, 0.2),
                  (PerformanceEffect.iceverb, 1.0, 0.3, 4.5 + 4.603 * 0.3)])
func reverbReleaseUsesTheArchivedTailLimit(reference: (kind: PerformanceEffect, x: Double, y: Double, seconds: Double))
    throws
{
    let rate = 48000.0
    let impulse = 4800
    let lift = 5040
    let limit = Int(rate * reference.seconds)
    let frames = lift + limit + 1024
    var samples = [Float](repeating: 0, count: frames * 2)
    samples[impulse * 2] = 0.5
    samples[impulse * 2 + 1] = 0.5
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil, synced: false)
    try core.setEffect(reference.kind.rawValue, slot: 0, x: reference.x, y: reference.y, enabled: true, deck: .a)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: lift)
    try core.setEffect(reference.kind.rawValue, slot: 0, x: reference.x, y: reference.y, enabled: false, deck: .a)

    let output = core.renderOffline(frames: frames - lift)
    #expect(output.left[(limit - 2400)..<(limit - 960)].contains { abs($0) > 0.00000001 })
    #expect(output.left[limit...].allSatisfy { $0 == 0 })
    #expect(output.right[limit...].allSatisfy { $0 == 0 })
}

@Test(arguments: [44_100.0, 48_000.0, 96_000.0])
func iceverbExpiryUsesA256FrameReferenceFade(rate: Double) throws {
    let lift = 8192
    let amount = 0.1
    let limit = Int(rate * (4.5 + 4.603 * amount))
    let fade = Int((256 * rate / 44_100).rounded())
    let effect = PerformanceEffect.iceverb.rawValue
    var samples = [Float](repeating: 0, count: (lift + limit + 32) * 2)
    for frame in 2048..<lift {
        let phase = 2 * Double.pi * Double(frame) / rate
        samples[2 * frame] = Float(0.08 * (sin(170 * phase) + sin(352 * phase) + sin(817 * phase)))
        samples[2 * frame + 1] = Float(0.08 * (sin(213 * phase) + sin(487 * phase) + sin(1047 * phase)))
    }
    let asset = try PCMAsset(interleavedStereo: samples, sampleRate: rate)

    func tail(release: Bool) throws -> (left: [Float], right: [Float]) {
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
        try core.setEffect(effect, slot: 0, x: 0.7, y: amount, enabled: true, deck: .a)
        try core.play(deck: .a, generation: generation)
        _ = core.renderOffline(frames: lift)
        if release {
            try core.setEffect(effect, slot: 0, x: 0.7, y: amount, enabled: false, deck: .a)
        }
        _ = core.renderOffline(frames: limit - 2 * fade)
        let output = core.renderOffline(frames: 2 * fade + 32)
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
        return output
    }

    let held = try tail(release: false)
    let released = try tail(release: true)
    for (control, output) in [(held.left, released.left), (held.right, released.right)] {
        try #require(control[..<(2 * fade)].contains { abs($0) > 1e-6 })
        var largestError: Float = 0
        for frame in 0..<(2 * fade) {
            let gain = frame < fade ? 1 : Float(2 * fade - frame - 1) / Float(fade)
            largestError = max(largestError, abs(output[frame] - control[frame] * gain))
        }
        #expect(largestError < 1e-8)
        #expect(output[(2 * fade)...].allSatisfy { $0 == 0 })
    }
}

@Test func delayAddsEchoesToAnUntouchedDryTrack() throws {
    func render(_ position: Double?) throws -> [Float] {
        var samples = [Float](repeating: 0, count: 24000)
        samples[800 * 2] = 0.5
        samples[800 * 2 + 1] = -0.5
        let core = try SampleTransport(sampleRate: 8000)
        let generation = try core.load(
            PCMAsset(interleavedStereo: samples, sampleRate: 8000), deck: .a, grid: nil, synced: false)
        if let position {
            try core.setEffect(PerformanceEffect.delay.rawValue, slot: 0, x: position, y: 1, enabled: true, deck: .a)
        }
        try core.play(deck: .a, generation: generation)
        return core.renderOffline(frames: 8000).left
    }
    let dry = try render(nil)
    for (position, delay) in [(0.0, 1000), (0.25, 2000)] {
        let audio = try render(position)
        // Full Y leaves the dry track at 100 % until the first echo arrives.
        #expect(audio[..<(800 + delay)] == dry[..<(800 + delay)])
        let pulse = dry[800]
        let firstEcho = audio[800 + delay]
        let secondEcho = audio[800 + delay * 2]
        #expect(abs(pulse) > 0.1)
        #expect(abs(firstEcho / pulse - 0.6) < 0.001)
        #expect(abs(secondEcho / firstEcho - 0.5) < 0.001)
    }
}

@Test(arguments: [false, true])
func deckFilterShapesAnEchoAlreadyInTheDelayBuffer(stopDeck: Bool) throws {
    let rate = 48_000.0
    var samples = [Float](repeating: 0, count: 48_000 * 2)
    for frame in 4800..<7200 {
        let sample = Float(sin(Double(frame) * 2 * .pi * 6000 / rate)) * 0.25
        samples[frame * 2] = sample
        samples[frame * 2 + 1] = -sample
    }
    let asset = try PCMAsset(interleavedStereo: samples, sampleRate: rate)

    func render(filtering: Bool) throws -> (master: Double, cue: Double) {
        let core = try SampleTransport(sampleRate: rate, outputGain: 1)
        let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
        try core.setMasterBPM(120)
        try core.setEffect(PerformanceEffect.delay.rawValue, slot: 0, x: 0.25, y: 1, enabled: true, deck: .a,
                           dottedDelay: true)
        try core.toggleHeadphoneCue(deck: .a)
        try core.play(deck: .a, generation: generation)
        _ = core.renderOffline(frames: 7800)
        if stopDeck {
            try core.play(deck: .a, generation: generation)
        }
        if filtering {
            try core.setFilter(deck: .a, x: -1, y: 0, enabled: true)
        }
        let echo = core.renderBusesOffline(frames: 18_000)
        func echoPower(_ channel: [Float]) -> Double {
            // The first dotted-eighth repeat starts at output frame 22,800.
            let repeatBody = channel[15_600..<17_100]
            return repeatBody.reduce(0) { $0 + Double($1 * $1) } / Double(repeatBody.count)
        }
        return (echoPower(echo.left), echoPower(echo.cueLeft))
    }

    let dry = try render(filtering: false)
    let filtered = try render(filtering: true)
    #expect(dry.master > 0.002 && dry.cue > 0.002)
    #expect(filtered.master < dry.master / 100)
    #expect(filtered.cue < dry.cue / 100)
}
