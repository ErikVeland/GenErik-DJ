import Foundation
import Testing

@testable import TDJCore

private func dlcRig(_ samples: [Float], rate: Double = 8000) throws -> (SampleTransport, UInt64) {
    let core = try SampleTransport(sampleRate: rate)
    let g = try core.load(PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: .a, grid: nil, synced: false)
    return (core, g)
}
private func dlcTone(_ effect: PerformanceEffect?, x: Double, frequency: Double = 200) throws -> [Float] {
    let samples = (0..<24000).flatMap { frame -> [Float] in
        let value = Float(0.3 * sin(2 * .pi * frequency * Double(frame) / 8000))
        return [value, -value]
    }
    let (core, g) = try dlcRig(samples)
    if let effect { try core.setEffect(effect.rawValue, slot: 0, x: x, y: 1, enabled: true, deck: .a) }
    try core.play(deck: .a, generation: g)
    let audio = core.renderOffline(frames: 16000)
    #expect(core.snapshot()?.a.sourceFrame == 16000)
    #expect(zip(audio.left, audio.right).allSatisfy { abs($0 + $1) < 0.000001 })
    #expect(audio.left.allSatisfy { $0.isFinite })
    return audio.left
}

@Test func transposeIsNeutralAtCentreAndRaisesAnOctaveWithoutChangingTransportTime() throws {
    let dry = try dlcTone(nil, x: 0.5)
    for position in [0.48, 0.5, 0.52] {
        let neutral = try dlcTone(.transposeStretch, x: position)
        #expect(zip(dry, neutral).allSatisfy { abs($0 - $1) < 0.000001 })
    }
    let shifted = Array(try dlcTone(.transposeStretch, x: 1, frequency: 400).dropFirst(8000))
    let crossings = zip(shifted, shifted.dropFirst()).filter { $0 <= 0 && $1 > 0 }.count
    #expect(abs(crossings - 800) <= 2)
}

@Test func transposeAtTheLeftQuarterLowersOneOctave() throws {
    let shifted = Array(try dlcTone(.transposeStretch, x: 0.25).dropFirst(8000))
    let crossings = zip(shifted, shifted.dropFirst()).filter { $0 <= 0 && $1 > 0 }.count
    // The overlapping grains produce 93 rising crossings in the archived render.
    #expect(abs(crossings - 93) <= 2)
}

@Test func transposeUsesWarmHistoryOnTouchAndClearsItOnTrackLoad() throws {
    let samples = [Float](repeating: 0.125, count: 16000)
    let (core, g) = try dlcRig(samples)
    let kind = PerformanceEffect.transposeStretch.rawValue
    try core.setEffect(kind, slot: 0, x: 1, y: 1, enabled: false, deck: .a)
    try core.play(deck: .a, generation: g)
    let history = core.renderOffline(frames: 2000)
    #expect(history.left[1999] == 0.0625)
    try core.setEffect(kind, slot: 0, x: 1, y: 1, enabled: true, deck: .a)
    let touch = core.renderOffline(frames: 400)
    #expect(touch.left[0] == 0.0625)
    #expect(abs(touch.left[399] - 0.09375) < 0.00001)
    try core.setEffect(kind, slot: 0, x: 1, y: 1, enabled: false, deck: .a)
    _ = core.renderOffline(frames: 32)
    let lifted = core.renderOffline(frames: 32)
    #expect(lifted.left[31] == 0.0625)
    try core.setEffect(kind, slot: 0, x: 1, y: 1, enabled: true, deck: .a)
    _ = core.renderOffline(frames: 200)
    let silent = [Float](repeating: 0, count: 16000)
    try core.play(deck: .a, generation: g)
    let next = try core.load(PCMAsset(interleavedStereo: silent, sampleRate: 8000),
                             deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: next)
    let replaced = core.renderOffline(frames: 1600)
    #expect(replaced.left.dropFirst(64).allSatisfy { $0 == 0 })
    #expect(core.snapshot()?.a.sourceFrame == 1600)
}

@Test func transposeLiftKeepsUnsentStemDry() throws {
    let rate = 44_100.0
    let core = try SampleTransport(sampleRate: rate, outputGain: 1)
    func asset(_ left: Float, _ right: Float) throws -> PCMAsset {
        try PCMAsset(interleavedStereo: (0..<24000).flatMap { _ in [left, right] }, sampleRate: rate)
    }
    let silence = try asset(0, 0)
    let stems = try PCMAsset(master: asset(0.25, 0.125),
                             stems: [asset(0.25, 0), asset(0, 0.125), silence, silence])
    let generation = try core.load(stems, deck: .a, grid: nil, synced: false, keylock: true)
    core.setStemSends(.a, generation: generation, levels: 0xffff00ff)
    let kind = PerformanceEffect.transposeStretch.rawValue
    try core.setEffect(kind, slot: 0, x: 0.75, y: 1, enabled: true, deck: .a)
    try core.play(deck: .a, generation: generation)
    let audible = core.renderOffline(frames: 16000)
    #expect(abs(try #require(audible.right.last) - 0.125) < 0.0001)
    try core.setEffect(kind, slot: 0, x: 0.75, y: 1, enabled: false, deck: .a)
    let first = core.renderOffline(frames: 128)
    let second = core.renderOffline(frames: 128)
    let dry = core.renderOffline(frames: 512)
    #expect((first.right + second.right + dry.right).allSatisfy { abs($0 - 0.125) < 0.0001 })
}

@Test func reverseGrainWaitsForTheColdBarAndUsesThePadRate() throws {
    let samples = (0..<24000).flatMap { frame -> [Float] in
        let tag = Float(frame) * 0.000006 + 0.1
        return [tag, -tag]
    }
    var meanTags: [Double] = []
    for x in [0.25, 0.75] {
        let (core, g) = try dlcRig(samples)
        try core.setMasterBPM(120)
        try core.setEffect(PerformanceEffect.reverseGrain.rawValue, slot: 0, x: x, y: 1, enabled: true, deck: .a)
        try core.play(deck: .a, generation: g)
        let before = core.renderOffline(frames: 15999)
        #expect(abs(before.left[8000] - samples[2 * 8000] * 0.5) < 0.000001)
        #expect(abs(before.left[15998] - samples[2 * 15998] * 0.5) < 0.000001)
        let pressed = core.renderOffline(frames: 1200)
        // The first reader moves backwards one frame per sample at both pad positions.
        let firstGrainDelta = pressed.left[128] - pressed.left[64]
        #expect(abs(firstGrainDelta + 64 * 0.000003) < 0.000001)
        let settled = pressed.left[800..<1200]
        meanTags.append(settled.reduce(0) { $0 + Double($1) } / Double(settled.count))
        #expect(core.snapshot()?.a.sourceFrame == 17199)
    }
    #expect(meanTags[0] > meanTags[1])
}

@Test func reverseGrainCapturesAudioAndReengagementCannotReplayItsOldCapture() throws {
    let samples = (0..<32000).flatMap { frame -> [Float] in
        let value: Float = frame < 16000 ? 0.25 : 0
        return [value, -value]
    }
    let (core, g) = try dlcRig(samples)
    try core.setMasterBPM(120)
    try core.setEffect(PerformanceEffect.reverseGrain.rawValue, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a)
    try core.play(deck: .a, generation: g)
    let captured = core.renderOffline(frames: 18000)
    #expect(captured.left.suffix(1000).allSatisfy { abs($0 - 0.125) < 0.000001 })
    #expect(core.snapshot()?.a.sourceFrame == 18000)
    try core.play(deck: .a, generation: g)
    let held = core.renderOffline(frames: 1000)
    #expect(held.left.allSatisfy { abs($0 - 0.125) < 0.000001 })
    try core.setEffect(PerformanceEffect.reverseGrain.rawValue, slot: 0, x: 0.5, y: 1, enabled: false, deck: .a)
    _ = core.renderOffline(frames: 100)
    try core.setEffect(PerformanceEffect.reverseGrain.rawValue, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a)
    let recaptured = core.renderOffline(frames: 5000)
    #expect(recaptured.left.allSatisfy { abs($0) < 0.0000001 })
    #expect(recaptured.right.allSatisfy { abs($0) < 0.0000001 })
}

@Test func reverseGrainArmedWhileStoppedLetsNewAudioThrough() throws {
    let (core, g) = try dlcRig((0..<64000).map { $0.isMultiple(of: 2) ? 0.25 : -0.25 })
    try core.setMasterBPM(120)
    try core.setEffect(PerformanceEffect.reverseGrain.rawValue, slot: 0, x: 1, y: 1, enabled: true, deck: .a)
    _ = core.renderOffline(frames: 18000)
    try core.play(deck: .a, generation: g)
    let played = core.renderOffline(frames: 2000)
    #expect(played.left[128..<450].allSatisfy { abs($0 - 0.125) < 0.000001 })
    let minimum = try #require(played.left.dropFirst(128).min())
    #expect(minimum > 0.11)
}

@Test func reverseGrainInvalidatesTheCaptureWhenATrackLoads() throws {
    let (core, g) = try dlcRig((0..<64000).map { $0.isMultiple(of: 2) ? 0.25 : -0.25 })
    try core.setMasterBPM(120)
    let kind = PerformanceEffect.reverseGrain.rawValue
    try core.setEffect(kind, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a)
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 18000)
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 512)
    let quiet = try core.load(
        PCMAsset(interleavedStereo: Array(repeating: 0, count: 40000), sampleRate: 8000),
        deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: quiet)
    let reloaded = core.renderOffline(frames: 17000)
    #expect(reloaded.left.allSatisfy { abs($0) < 0.0000001 })
    #expect(reloaded.right.allSatisfy { abs($0) < 0.0000001 })
}

@Test(arguments: [8_000.0, 44_100.0, 48_000.0])
func iceverbPauseRetainsTheTailOfTheSummedStereoInput(rate: Double) throws {
    let impulse = Int((4096 * rate / 44_100).rounded())
    let stop = Int((4608 * rate / 44_100).rounded())
    let tailFrames = Int((8192 * rate / 44_100).rounded())
    let kind = PerformanceEffect.iceverb.rawValue

    func render(left: Float, right: Float, pause: Bool, lift: Bool = false) throws -> (left: [Float], right: [Float]) {
        var samples = [Float](repeating: 0, count: (stop + tailFrames + 1) * 2)
        samples[2 * impulse] = left
        samples[2 * impulse + 1] = right
        let (core, generation) = try dlcRig(samples, rate: rate)
        try core.setEffect(kind, slot: 0, x: 0.5, y: 1, enabled: true, deck: .a)
        try core.play(deck: .a, generation: generation)
        let leading = core.renderOffline(frames: stop)
        #expect(abs(leading.left[impulse]) > 0.03)
        if pause {
            try core.play(deck: .a, generation: generation)
        }
        if lift {
            try core.setEffect(kind, slot: 0, x: 0.5, y: 1, enabled: false, deck: .a)
        }
        let tail = core.renderOffline(frames: tailFrames)
        #expect(core.snapshot()?.a.phase == (pause ? .paused : .playing))
        #expect(core.snapshot()?.a.sourceFrame == Double(pause ? stop : stop + tailFrames))
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
        return tail
    }

    let playing = try render(left: 0.25, right: 0, pause: false)
    #expect(playing.left.contains { abs($0) > 0.00001 })
    #expect(playing.right.contains { abs($0) > 0.00001 })
    #expect(playing.left != playing.right)
    let paused = try render(left: 0.25, right: 0, pause: true)
    for tail in [paused,
                 try render(left: 0.125, right: 0.125, pause: true),
                 try render(left: 0.25, right: 0, pause: true, lift: true)] {
        #expect(tail.left == playing.left && tail.right == playing.right)
    }
    let cancelled = try render(left: 0.25, right: -0.25, pause: true)
    #expect(cancelled.left.allSatisfy { $0 == 0 } && cancelled.right.allSatisfy { $0 == 0 })
    if rate == 44_100 {
        let archived = [(0, -1434, 0), (24, 591, 0), (256, 1384, 0), (1000, -3567, 0), (2150, -1689, 9),
                        (2275, -2086, 428), (3584, -1916, 1395), (6000, -1322, 2070), (8191, -1653, -85)]
        for (offset, left, right) in archived {
            #expect(abs(Double(paused.left[offset]) / 0.125 - Double(left) / 4_194_304) < 0.000005)
            #expect(abs(Double(paused.right[offset]) / 0.125 - Double(right) / 4_194_304) < 0.000005)
        }
    }
}

@Test func everyDlcHandlesRapidParametersKindChangesAndBypassWithoutInvalidAudio() throws {
    let samples = (0..<16000).flatMap { frame -> [Float] in
        let value = Float(0.2 * sin(Double(frame) * 0.13))
        return [value, -value]
    }
    let (core, g) = try dlcRig(samples)
    try core.play(deck: .a, generation: g)
    try core.perform(.loop, deck: .a, generation: g, value: 0, end: 16000)
    for kind in [PerformanceEffect.iceverb, .transposeStretch, .reverseGrain] {
        for step in 0..<30 {
            try core.setEffect(
                kind.rawValue, slot: 0, x: Double(step % 11) / 10, y: 1, enabled: step % 7 != 0, deck: .a)
            let audio = core.renderOffline(frames: 512)
            #expect(audio.left.allSatisfy { $0.isFinite && abs($0) < 2 })
            #expect(audio.right.allSatisfy { $0.isFinite && abs($0) < 2 })
            if kind != .iceverb {
                #expect(zip(audio.left.dropFirst(64), audio.right.dropFirst(64)).allSatisfy { abs($0 + $1) < 0.000001 })
            }
        }
    }
    #expect(PerformanceEffect.supportedCount == 11)
    #expect(PerformanceEffect.allCases.count == 11)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test func dlcLiveProcessorsCannotReplayClearedAudio() throws {
    for kind in [PerformanceEffect.iceverb, .transposeStretch] {
        let samples = (0..<16000).flatMap { frame -> [Float] in
            let value: Float = frame < 4000 ? 0.25 : 0
            return [value, -value]
        }
        let (core, g) = try dlcRig(samples)
        try core.setEffect(kind.rawValue, slot: 0, x: 0.8, y: 1, enabled: true, deck: .a)
        try core.play(deck: .a, generation: g)
        _ = core.renderOffline(frames: 3500)
        // Iceverb retains its released tail; Y=0 explicitly clears it before re-engagement.
        let bypassY: Double = kind == .iceverb ? 0 : 1
        try core.setEffect(kind.rawValue, slot: 0, x: 0.8, y: bypassY, enabled: false, deck: .a)
        _ = core.renderOffline(frames: 1500)
        try core.setEffect(kind.rawValue, slot: 0, x: 0.8, y: 1, enabled: true, deck: .a)
        let audio = core.renderOffline(frames: 5000)
        #expect(audio.left.allSatisfy { abs($0) < 0.0000001 })
        #expect(audio.right.allSatisfy { abs($0) < 0.0000001 })
    }
}
