import Foundation
import Testing

@testable import TDJCore

@Test func keylockPrimeProbeJoinsBothDecksToTheRenderCallbackWithoutChangingAudio() throws {
    let metrics = try AudioCallbackMetrics(sampleRate: 8000, traceThreadCPU: true)
    let traced = try SampleTransport(sampleRate: 8000, keylockDiagnostics: metrics)
    let reference = try SampleTransport(sampleRate: 8000)
    let samples = (0..<64000).map { Float(sin(Double($0) * 0.017)) * 0.2 }
    for core in [traced, reference] {
        for deck in DeckID.allCases {
            let generation = try core.load(
                PCMAsset(interleavedStereo: samples, sampleRate: 8000), deck: deck,
                grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000), keylock: true)
            core.processControlsWhileIdle()
            try core.play(deck: deck, generation: generation)
        }
        for _ in 0..<32 { _ = core.renderOffline(frames: 512) }
        #expect(core.snapshot()?.a.phase == .playing && core.snapshot()?.b.phase == .playing)
        try core.setMasterBPM(128)
        core.processControlsWhileIdle()
    }
    let began = metrics.begin()
    let actual = traced.renderOffline(frames: 512)
    metrics.end(began: began, frames: 512, sampleTime: 0, validTime: true)
    let expected = reference.renderOffline(frames: 512)
    #expect(actual.left == expected.left && actual.right == expected.right)
    let summary = metrics.summary()
    let probe = try #require(summary.keylockPrimeProbe)
    #expect(probe.events.count == 2 && Set(probe.events.map(\.deck)) == [0, 1])
    #expect(probe.events.allSatisfy { $0.callbackIndex == 1 && $0.threadCPUMicroseconds != nil })
    #expect(probe.eventsDropped == 0 && probe.invalidMeasurements == 0 && probe.unavailableCPUReadings == 0)
    for event in probe.events {
        #expect(
            event.beganMachTicks <= event.resetDoneMachTicks && event.resetDoneMachTicks <= event.historyDoneMachTicks
                && event.historyDoneMachTicks <= event.endedMachTicks)
        #expect(
            abs(
                event.totalMicroseconds - event.resetMicroseconds - event.historyMicroseconds
                    - event.prerollMicroseconds) < 0.000001)
    }
}

@Test func keylockPrimeProbeOwnerOutlivesItsExternalReference() throws {
    weak var retained: AudioCallbackMetrics?
    var core: SampleTransport?
    do {
        let metrics = try AudioCallbackMetrics(sampleRate: 8000, traceThreadCPU: true)
        retained = metrics
        core = try SampleTransport(sampleRate: 8000, keylockDiagnostics: metrics)
    }
    #expect(retained != nil && core != nil)
    core = nil
    #expect(retained == nil)
}

@Test(arguments: [128, 512])
func queuedSliceReturnsShareTheShortCallbackKeyLockBudget(blockSize: Int) throws {
    let sampleRate = 48000.0
    let metrics = try AudioCallbackMetrics(sampleRate: sampleRate, traceThreadCPU: true)
    let core = try SampleTransport(sampleRate: sampleRate, keylockDiagnostics: metrics)
    core.setBeatLockEnabled(false)
    let samples = (0..<480000).map { Float(sin(Double($0 / 2) * 0.017)) * 0.2 }
    let asset = try PCMAsset(interleavedStereo: samples, sampleRate: sampleRate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: sampleRate)
    let decks = [DeckID.a, .b]
    let generations = try decks.map {
        try core.load(asset, deck: $0, grid: grid, sourceFrame: 96000, keylock: true)
    }
    try core.setMasterBPM(150)
    for (deck, generation) in zip(decks, generations) {
        try core.play(deck: deck, generation: generation)
    }
    for _ in 0..<8 { _ = core.renderOffline(frames: 128) }
    let playing = try #require(core.snapshot())
    try #require(playing.a.phase == .playing && playing.b.phase == .playing)
    for (deck, generation) in zip(decks, generations) {
        try core.perform(.touch, deck: deck, generation: generation, value: 40000, end: 48000, touchRate: -0.5)
    }
    for _ in 0..<8 { _ = core.renderOffline(frames: 128) }
    for (deck, generation) in zip(decks, generations) {
        try core.perform(
            .touch, deck: deck, generation: generation, value: 90000, end: 100000, quantum: 0.25, touchRate: 1)
    }
    let switchFrame = 4800
    let callbackStart = switchFrame / blockSize * blockSize
    for _ in stride(from: 2048, to: callbackStart, by: blockSize) {
        _ = core.renderOffline(frames: blockSize)
    }

    for index in 0..<2 {
        let began = metrics.begin()
        _ = core.renderOffline(frames: blockSize)
        metrics.end(
            began: began, frames: UInt32(blockSize), sampleTime: Double(callbackStart + index * blockSize), validTime: true)
        let state = try #require(core.snapshot())
        let source = 90000 + Double(callbackStart + (index + 1) * blockSize - switchFrame) * 1.25
        #expect(state.a.sourceFrame == source && state.b.sourceFrame == source)
    }

    let probe = try #require(metrics.summary().keylockPrimeProbe)
    let returns = probe.events.filter { (90000..<96000).contains($0.sourceFrame) }
    #expect(returns.map(\.deck) == [0, 1])
    #expect(returns.map(\.callbackIndex) == (blockSize == 128 ? [1, 2] : [1, 1]))
    #expect(returns.map(\.sourceFrame) == (blockSize == 128 ? [90000, 90080] : [90000, 90000]))
}
