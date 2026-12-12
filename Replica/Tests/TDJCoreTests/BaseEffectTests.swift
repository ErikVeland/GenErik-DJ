import Foundation
import Testing

@testable import TDJCore

private func effectTone(_ kind: PerformanceEffect?, frequency: Double = 440, x: Double = 0.5, y: Double = 1,
                        amplitude: Double = 0.4) throws -> [Float] {
    let rate = 48000.0
    let samples = (0..<20000).flatMap { frame -> [Float] in
        let value = Float(amplitude * sin(2 * .pi * frequency * Double(frame) / rate))
        return [value, -value]
    }
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil, synced: false)
    if let kind { try core.setEffect(kind.rawValue, slot: 0, x: x, y: y, enabled: true, deck: .a) }
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 2000)
    let audio = core.renderOffline(frames: 10000)
    #expect(audio.left.allSatisfy { $0.isFinite })
    #expect(audio.right.allSatisfy { $0.isFinite })
    if kind != .digitalLoFi {
        #expect(zip(audio.left, audio.right).allSatisfy { abs($0 + $1) < 0.000001 })
    }
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    return audio.left
}
private func effectRMS(_ samples: [Float]) -> Double {
    sqrt(samples.reduce(0) { $0 + Double($1) * Double($1) } / Double(samples.count))
}

@Test func digitalLoFiCrossesFromSampleHoldToQuantization() throws {
    let dry = try effectTone(nil)
    let zeroAmount = try effectTone(.digitalLoFi, x: 0, y: 0)
    #expect(zip(dry, zeroAmount).allSatisfy { abs($0 - $1) < 0.000001 })

    let held = try effectTone(.digitalLoFi, x: 0)
    let heldChanges = zip(held, held.dropFirst()).filter { abs($0 - $1) > 0.0001 }.count
    #expect(heldChanges > 0 && heldChanges < 100)
    let quantized = try effectTone(.digitalLoFi, x: 1)
    let quantizedChanges = zip(quantized, quantized.dropFirst()).filter { abs($0 - $1) > 0.0001 }.count
    #expect(quantizedChanges > 1000)
    #expect(zip(dry, quantized).contains { abs($0 - $1) > 0.03 })
}

@Test func dedicatedEffectFiltersAttenuateOppositeFrequencyBands() throws {
    for (frequency, attenuated, passed, maxRatio) in [
        (100.0, PerformanceEffect.highPass, PerformanceEffect.lowPass, 0.02),
        (3200.0, PerformanceEffect.lowPass, PerformanceEffect.highPass, 0.14),
    ] {
        let dry = effectRMS(try effectTone(nil, frequency: frequency))
        let cut = effectRMS(try effectTone(attenuated, frequency: frequency))
        let kept = effectRMS(try effectTone(passed, frequency: frequency))
        #expect(cut / dry < maxRatio)
        #expect(kept / dry > 0.85)
    }
}

@Test func dedicatedFilterPadControlsCutoffAndResonance() throws {
    let nearEdge = try effectTone(.highPass, frequency: 60, x: 0.01, y: 0)
    #expect(nearEdge == (try effectTone(.highPass, frequency: 60, x: 0, y: 0)))
    let aboveEdge = try effectTone(.highPass, frequency: 60, x: 0.011, y: 0)
    #expect(effectRMS(aboveEdge) < 0.3 * effectRMS(nearEdge))

    for (kind, frequency) in [(PerformanceEffect.highPass, 1414.0), (.lowPass, 1095.0)] {
        let damped = try effectTone(kind, frequency: frequency, y: 0, amplitude: 0.06)
        let resonant = try effectTone(kind, frequency: frequency, y: 1, amplitude: 0.06)
        #expect(effectRMS(resonant) > 12 * effectRMS(damped))
    }
    #expect(PerformanceEffect.highPass.name == "HP Filter")
    #expect(PerformanceEffect.lowPass.name == "LP Filter")
}

@Test func dedicatedFilterPressAndLiftKeepTheirFadeAcrossCallbacks() throws {
    func render(kind: PerformanceEffect, block: Int) throws -> [Float] {
        let rate = 44100.0
        let samples = (0..<4096).flatMap { frame -> [Float] in
            let sample = Float(0.12 * sin(0.125 * Double(frame)))
            return [sample, -sample]
        }
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.load(
            PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil, synced: false)
        try core.play(deck: .a, generation: generation)
        _ = core.renderOffline(frames: 2048)

        var output: [Float] = []
        for enabled in [true, false] {
            try core.setEffect(kind.rawValue, slot: 0, x: 0.5, y: 0.5, enabled: enabled, deck: .a)
            for _ in 0..<(512 / block) {
                output += core.renderOffline(frames: block).left
            }
        }
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
        return output
    }

    for kind in [PerformanceEffect.highPass, .lowPass] {
        let short = try render(kind: kind, block: 16)
        let long = try render(kind: kind, block: 512)
        #expect(zip(short, long).allSatisfy { abs($0 - $1) < 0.000001 })
    }
}

@Test func baseEffectCatalogAndRendererAcceptTheSameKinds() throws {
    #expect(PerformanceEffect.allCases.count == PerformanceEffect.supportedCount)
    let core = try SampleTransport(sampleRate: 48000)
    for effect in PerformanceEffect.allCases {
        try core.setEffect(effect.rawValue, slot: 0, x: 0.5, y: 0.5, enabled: true, deck: .a)
        _ = core.renderOffline(frames: 512)
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    }
    #expect(throws: TransportError.self) {
        try core.setEffect(PerformanceEffect.supportedCount, slot: 0, x: 0.5, y: 0.5, enabled: true, deck: .a)
    }
}

@Test func addedBaseEffectsStayFiniteDuringRapidSweepsAndSwitches() throws {
    let core = try SampleTransport(sampleRate: 48000)
    let samples = (0..<48000).flatMap { frame -> [Float] in
        let sample = Float(0.35 * sin(Double(frame) * 0.3))
        return [sample, -sample]
    }
    let generation = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: 48000), deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    for step in 0..<100 {
        let kind = [PerformanceEffect.digitalLoFi, .highPass, .lowPass][step % 3]
        try core.setEffect(kind.rawValue, slot: 0, x: Double(step % 11) / 10, y: 1, enabled: true, deck: .a)
        let audio = core.renderOffline(frames: 256)
        #expect(audio.left.allSatisfy { $0.isFinite && abs($0) < 1 })
        #expect(audio.right.allSatisfy { $0.isFinite && abs($0) < 1 })
        if kind != .digitalLoFi {
            let settled = zip(audio.left.dropFirst(240), audio.right.dropFirst(240))
            #expect(settled.allSatisfy { abs($0 + $1) < 0.000001 })
        }
    }
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test func addedBaseEffectsCannotReplayHeldAudioAfterBypass() throws {
    for kind in [PerformanceEffect.digitalLoFi, .highPass, .lowPass] {
        let core = try SampleTransport(sampleRate: 48000)
        let samples = (0..<12000).flatMap { frame -> [Float] in
            let value: Float = frame < 4000 ? 0.35 : 0
            return [value, -value]
        }
        let generation = try core.load(
            PCMAsset(interleavedStereo: samples, sampleRate: 48000), deck: .a, grid: nil, synced: false)
        try core.setEffect(kind.rawValue, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a)
        try core.play(deck: .a, generation: generation)
        _ = core.renderOffline(frames: 3000)
        try core.setEffect(kind.rawValue, slot: 0, x: 0.5, y: 1, enabled: false, deck: .a)
        _ = core.renderOffline(frames: 2000)
        try core.setEffect(kind.rawValue, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a)
        let audio = core.renderOffline(frames: 1024)
        #expect(audio.left.allSatisfy { abs($0) < 0.00000001 })
        #expect(audio.right.allSatisfy { abs($0) < 0.00000001 })
    }
}

@Test func freeDelayDoesNotChangeWithMasterTempo() throws {
    func output(bpm: Double, synced: Bool) throws -> [Float] {
        let rate = 8000.0
        let samples = (0..<16000).flatMap { frame -> [Float] in
            let value: Float = frame == 800 ? 0.8 : 0
            return [value, value]
        }
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.load(
            PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil, synced: false)
        try core.setMasterBPM(bpm)
        try core.setEffect(0, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a, synced: synced)
        try core.play(deck: .a, generation: generation)
        return core.renderOffline(frames: 12000).left
    }
    let free120 = try output(bpm: 120, synced: false)
    let free150 = try output(bpm: 150, synced: false)
    #expect(free120 == free150)
    #expect(try output(bpm: 120, synced: true) != output(bpm: 150, synced: true))
}

@Test func syncedDelayPreservesFourBeatsAtSlowTempo() throws {
    let rate = 8000.0
    let samples = (0..<76000).flatMap { frame -> [Float] in
        let value: Float = frame == 800 ? 0.8 : 0
        return [value, value]
    }
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil, synced: false)
    try core.setMasterBPM(30)
    try core.setEffect(0, slot: 0, x: 1, y: 1, enabled: true, deck: .a)
    try core.play(deck: .a, generation: generation)
    let output = core.renderOffline(frames: 70000).left
    #expect(abs(output[64800]) > 0.01)
    #expect(abs(output[16801]) < 0.000001)
}

@Test(arguments: [(0.0, 1.0, 4_194_304, 416_340, -5_976),
                  (0.5, 0.45, 1_887_360, 843_170, -12_098),
                  (1.0, 1.0, 4_194_304, 3_331_362, -47_800)])
func dottedDelayMatchesArchivedImpulse(
    reference: (x: Double, y: Double, first: Int, second: Int, afterSecond: Int)
) throws {
    let rate = 44_100.0
    let impulse = 1024
    let distance = 16_537
    let frames = impulse + distance * 2 + 32
    var samples = [Float](repeating: 0, count: frames * 2)
    samples[impulse * 2] = 0.25
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a,
        grid: BeatGrid(bpm: 90, anchorFrame: 0, sampleRate: rate), synced: false)
    try core.setMasterBPM(120)
    try core.setEffect(0, slot: 2, x: reference.x, y: reference.y, enabled: true, deck: .a, dottedDelay: true)
    try core.play(deck: .a, generation: generation)
    let output = core.renderOffline(frames: frames)
    let first = impulse + distance
    let second = first + distance
    #expect(output.left[impulse] > 0.1)
    #expect(output.left[(impulse + 1)..<first].allSatisfy { abs($0) < 0.000001 })
    #expect(output.left[(first + 1)..<second].allSatisfy { abs($0) < 0.000001 })
    #expect(output.right.allSatisfy { abs($0) < 0.000001 })
    for (frame, archived) in [(first, reference.first), (second, reference.second), (second + 1, reference.afterSecond)] {
        let actual = Double(output.left[frame] / output.left[impulse])
        #expect(abs(actual - Double(archived) / 4_194_304) < 0.00005)
    }
}

@Test(arguments: [(120.0, 180.0, 11025), (180.0, 120.0, 16537)],
      [(false, false), (true, false), (false, true)])
func dottedDelayMovesAQuietTapAtTheTempoChange(
    tempo: (before: Double, after: Double, distance: Int), state: (released: Bool, audibleTap: Bool)
) throws {
    let rate = 44_100.0
    let change = 30_720
    let onset = 32
    let input = change + onset - tempo.distance
    var samples = [Float](repeating: 0, count: (change + 256) * 2)
    samples[2 * input] = 0.25
    samples[2 * input + 1] = -0.125
    if state.audibleTap { samples[2 * (input - onset) + 1] = 0.125 }

    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a,
                                   grid: nil, synced: false)
    try core.setMasterBPM(tempo.before)
    try core.setEffect(0, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a, dottedDelay: true)
    try core.play(deck: .a, generation: generation)
    let before = core.renderOffline(frames: change - 512)
    if state.released {
        try core.setEffect(0, slot: 0, x: 0.5, y: 1, enabled: false, deck: .a, dottedDelay: true)
    }
    _ = core.renderOffline(frames: 512)
    try core.setMasterBPM(tempo.after)
    let output = core.renderOffline(frames: 128)

    let progress = Float(onset) / Float(Int(rate * 0.025))
    let gain = state.audibleTap ? progress * progress * (3 - 2 * progress) : 1
    #expect(output.left[..<onset].allSatisfy { $0 == 0 })
    #expect(output.right[0] == 0)
    #expect(abs(output.left[onset] - before.left[input] * gain) < 1e-7)
    #expect(abs(output.right[onset] - before.right[input] * gain) < 1e-7)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}
