import CTDJTransport
import Foundation
import Testing

@testable import TDJCore

private func tonalAsset(
    rate: Double = 48000, seconds: Double = 4, left: Double = 440, right: Double = 660, polarity: Double = 1,
    streamURL: URL? = nil
) throws -> PCMAsset {
    var data = [Float](repeating: 0, count: Int(rate * seconds) * 2)
    for i in 0..<(data.count / 2) {
        data[i * 2] = Float(0.2 * sin(2 * .pi * left * Double(i) / rate))
        data[i * 2 + 1] = Float(polarity * 0.2 * sin(2 * .pi * right * Double(i) / rate))
    }
    if let streamURL {
        try data.withUnsafeBytes { try Data($0).write(to: streamURL) }
        return try PCMAsset(streamedFile: streamURL, frames: UInt64(data.count / 2), sampleRate: rate,
                            outputSampleRate: rate)
    }
    return try PCMAsset(interleavedStereo: data, sampleRate: rate)
}

private func measuredFrequency(_ samples: ArraySlice<Float>, rate: Double) -> Double {
    var crossings: [Double] = []
    for i in samples.indices.dropFirst() where samples[i - 1] <= 0 && samples[i] > 0 {
        crossings.append(Double(i - 1) + Double(-samples[i - 1]) / Double(samples[i] - samples[i - 1]))
    }
    guard crossings.count > 2 else { return 0 }
    return Double(crossings.count - 1) * rate / (crossings.last! - crossings.first!)
}

private func preparedTone(speed: Double, keylock: Bool, rate: Double = 48000, sourceRate: Double = 48000) throws -> (
    SampleTransport, UInt64
) {
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.load(
        tonalAsset(rate: sourceRate), deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: sourceRate),
        keylock: keylock)
    try core.setMasterBPM(120 * speed)
    try core.play(deck: .a, generation: generation)
    return (core, generation)
}

@Test func keylockPreservesPitchWhileUnlockedPlaybackChangesIt() throws {
    for speed in [0.8, 1.075, 1.25] {
        for enabled in [false, true] {
            let (core, _) = try preparedTone(speed: speed, keylock: enabled)
            let audio = core.renderOffline(frames: 96000)
            for (samples, frequency) in [(audio.left, 440.0), (audio.right, 660.0)] {
                let measured = measuredFrequency(samples[24000..<90000], rate: 48000)
                let expected = frequency * (enabled ? 1 : speed)
                #expect(abs(1200 * log2(measured / expected)) < 3)
                #expect(samples.allSatisfy { $0.isFinite })
            }
            #expect(abs(try #require(core.snapshot()?.a.sourceFrame) - 96000 * speed) < 0.001)
        }
    }
}

@Test func keylockUsesNativePitchAcrossSourceAndOutputSampleRates() throws {
    for (source, output) in [(44100.0, 48000.0), (48000, 44100), (44100, 96000)] {
        let (core, _) = try preparedTone(speed: 1.2, keylock: true, rate: output, sourceRate: source)
        let audio = core.renderOffline(frames: Int(output * 1.5))
        let frequency = measuredFrequency(audio.left[Int(output * 0.5)..<Int(output * 1.4)], rate: output)
        #expect(abs(1200 * log2(frequency / 440)) < 3)
        #expect(abs(try #require(core.snapshot()?.a.sourceFrame) - source * 1.8) < 0.001)
    }
}

@Test(.serialized, arguments: [0.8, 1.25], [512, 128, 32])
@MainActor func spectralStripeJumpUsesThePreparedVoiceBeforeTheBar(speed: Double, remaining: Int) async throws {
    let rate = 44_100.0
    let destination = 6 * rate
    let core = try SampleTransport(sampleRate: rate)
    let samples = (0..<Int(9 * rate)).flatMap { frame -> [Float] in
        frame < Int(4 * rate) ? [0.25, 0] : [0, 0.25]
    }
    let asset = try PCMAsset(interleavedStereo: samples, sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let generation = try core.load(asset, deck: .a, grid: grid, sourceFrame: rate, keylock: true)
    let peer = try PCMAsset(interleavedStereo: Array(repeating: [Float(0.125), 0], count: Int(3 * rate)).flatMap { $0 },
                            sampleRate: rate)
    let peerID = try core.load(peer, deck: .b, grid: nil, synced: false, keylock: false)
    core.setBeatLockEnabled(false)
    try core.setMasterBPM(120 * speed)
    try core.play(deck: .b, generation: peerID)
    try core.play(deck: .a, generation: generation)
    try core.setMixer(.cueBlend, value: 0)
    try core.setMixer(.cue, value: 1, deck: .b)
    core.processControlsWhileIdle()
    let initial = try #require(core.snapshot())
    let bar = initial.masterBeat + 4
    let untilTap = Int((2 * rate / speed).rounded()) - remaining - 128
    for start in stride(from: 0, to: untilTap, by: 512) {
        _ = core.renderOffline(frames: min(512, untilTap - start))
    }
    let steady = core.renderBusesOffline(frames: 128)
    let peerLevel = try #require(steady.cueLeft.last)
    let level = try #require(steady.left.last)
    let before = try #require(core.snapshot())
    try #require(before.a.phase == .playing && before.a.synced && before.a.keylock && before.a.speed == speed)
    let incomingFloor = try #require(steady.right.last)
    try #require(abs(incomingFloor) < 0.001 && peerLevel > 0 && level > 0)
    try #require(abs((bar - before.masterBeat) * rate / (2 * speed) - Double(remaining)) < 0.001)

    let command = try core.submit(.stripePreviewJump(destination, .a, generation, barQuantized: true,
                                                     requestBeat: before.masterBeat))
    core.processControlsWhileIdle()
    let queued = try #require(core.snapshot())
    try #require(queued.a.jumpPending && queued.a.pendingJumpBeat == bar && queued.a.pendingJumpFrame == destination)
    if let prepared = core.prepareScheduledGridReset(.a, commandID: command) {
        #expect(await prepared.value)
    }
    let preBar = core.renderBusesOffline(frames: remaining)
    #expect(preBar.right.contains { $0 > 0.01 } == (remaining >= 128))
    #expect(preBar.cueLeft.allSatisfy { $0 == peerLevel })
    // The reference stretch has a different gain for the constant signal.
    let levelFloor = (remaining >= 128 ? 0.7 : 0.99) * level
    #expect((zip(preBar.left, preBar.right).map { $0 + $1 }.min() ?? 0) > levelFloor)
    #expect(core.snapshot()?.a.jumpPending == true)

    let landing = core.renderBusesOffline(frames: 1)
    let landed = try #require(core.snapshot())
    #expect(!landed.a.jumpPending && abs(landed.a.sourceFrame - destination - speed) < 0.001)
    #expect(landing.cueLeft == [peerLevel] && landing.left[0] + landing.right[0] > levelFloor)
}

@Test(.serialized, arguments: [0.8, 1.25], [44_100.0, 48_000.0])
@MainActor func spectralStripeJumpKeepsReferencePCMAtTheBar(speed: Double, outputRate: Double) async throws {
    let rate = 44_100.0
    let destination = 4 * rate
    let asset = try tonalAsset(rate: rate, seconds: 6)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let core = try SampleTransport(sampleRate: outputRate, outputGain: 1)
    let generation = try core.load(asset, deck: .a, grid: grid, sourceFrame: rate, keylock: true)
    let peer = try core.load(asset, deck: .b, grid: nil, synced: false, keylock: false)
    core.setBeatLockEnabled(false)
    try core.setMasterBPM(120 * speed)
    try core.setMixer(.volume, value: 0, deck: .b)
    try core.play(deck: .b, generation: peer)
    try core.play(deck: .a, generation: generation)
    core.processControlsWhileIdle()
    let untilBar = Int((outputRate * 2 / speed).rounded(.up))
    for start in stride(from: 0, to: untilBar - 512, by: 512) {
        _ = core.renderOffline(frames: min(512, untilBar - 512 - start))
    }
    let before = try #require(core.snapshot())
    let command = try core.submit(.stripePreviewJump(destination, .a, generation, barQuantized: true,
                                                     requestBeat: before.masterBeat))
    core.processControlsWhileIdle()
    let queued = try #require(core.snapshot())
    try #require(queued.a.jumpPending && queued.a.pendingJumpFrame == destination)
    let remaining = Int(ceil((queued.a.pendingJumpBeat - queued.masterBeat) * 60 * outputRate / queued.masterBPM - 1e-6))
    try #require((256...1024).contains(remaining))
    let worker = try #require(core.prepareScheduledGridReset(.a, commandID: command))
    try #require(await worker.value)
    _ = core.renderOffline(frames: remaining)
    var audio = core.renderOffline(frames: 256)
    let landed = try #require(core.snapshot())
    #expect(!landed.a.jumpPending && abs(landed.a.sourceFrame - destination - 256 * speed * rate / outputRate) < 0.001)

    let next = try core.submit(.stripePreviewJump(destination + rate, .a, generation, barQuantized: true,
                                                  requestBeat: landed.masterBeat))
    core.processControlsWhileIdle()
    let nextWorker = try #require(core.prepareScheduledGridReset(.a, commandID: next))
    #expect(await nextWorker.value)
    let continuation = core.renderOffline(frames: 256)
    audio.left.append(contentsOf: continuation.left)
    audio.right.append(contentsOf: continuation.right)

    let hop = UInt64(TDJ_KEYLOCK_CACHE_HOP)
    let atBar = destination / speed
    let chunk = UInt64(atBar) / hop
    let cache = try #require(tdj_keylock_cache_create(asset.frames, chunk - 3, speed))
    defer { tdj_keylock_cache_destroy(cache) }
    let reader = try TransportPCMReader(asset)
    let context = Unmanaged.passUnretained(reader).toOpaque()
    var reference = [Float](repeating: 0, count: 2 * Int(TDJ_KEYLOCK_CACHE_RECORD))
    var records = 0
    while records < 4 {
        let status = reference.withUnsafeMutableBufferPointer {
            tdj_keylock_cache_step(cache, TransportPCMReader.copy, context, $0.baseAddress!)
        }
        try #require(status == TDJ_KEYLOCK_CACHE_WORK || status == TDJ_KEYLOCK_CACHE_READY)
        if status == TDJ_KEYLOCK_CACHE_READY { records += 1 }
    }
    var error: Double = 0
    var power: Double = 0
    for frame in audio.left.indices {
        let coordinate = atBar - Double(chunk * hop) + Double(frame) * rate / outputRate
        let first = Int(coordinate)
        let phase = Float(coordinate - Double(first))
        for (channel, sample) in [audio.left[frame], audio.right[frame]].enumerated() {
            let a = reference[2 * first + channel]
            let b = reference[2 * (first + 1) + channel]
            let expected = Double(a + (b - a) * phase)
            let residual = Double(sample) - expected
            error += residual * residual
            power += expected * expected
        }
    }
    #expect(sqrt(error / power) < 0.001)

    let position = core.snapshot()?.a.sourceFrame
    try core.stopAll()
    core.processControlsWhileIdle()
    let tail = core.renderOffline(frames: Int(outputRate * 0.003))
    #expect(tail.left.first == audio.left.last && tail.right.first == audio.right.last)
    #expect(tail.left.last == 0 && tail.right.last == 0)
    #expect(core.snapshot()?.a.sourceFrame == position)
}

@Test(arguments: [0.8, 1.25], [(false, false), (true, false), (false, true), (true, true)])
@MainActor func freezePadKeyLockUsesThePreparedLiftVoice(speed: Double, settings: (streamed: Bool, late: Bool)) async throws {
    let rate = 44100.0
    let cue = 132_300.0
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { if settings.streamed { try? FileManager.default.removeItem(at: file) } }
    let asset = try tonalAsset(rate: rate, seconds: 5, streamURL: settings.streamed ? file : nil)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let metrics = try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true)
    let core = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    let generation = try core.reserveLoad(asset, deck: .a, grid: grid, sourceFrame: cue, synced: false, keylock: true)
    let ticket = try await asset.prepareSource(.init(position: cue, speed: max(1, speed), keylock: true),
                                               generation: generation)
    try core.submitPreparedLoad(generation: generation, preparationTicket: ticket)
    core.processControlsWhileIdle()
    try core.setFreeRate(speed, deck: .a, generation: generation)
    try core.submit(.cueRecall(.a, generation, frame: cue, loopEnd: nil, quantum: 0, preview: true))
    let preview = core.renderOffline(frames: 4096)
    #expect(abs(measuredFrequency(preview.left[512...], rate: rate) - 440) < 1)
    #expect(abs(measuredFrequency(preview.right[512...], rate: rate) - 660) < 1)

    try core.submit(.performance(.touch, .a, generation, value: SourceControl.beginPadPreviewDragValue,
                                 end: 0, enabled: false, quantum: 0))
    let drag = core.renderOffline(frames: 3584)
    #expect(abs(measuredFrequency(drag.left[512...], rate: rate) - 440 * speed) < 1)
    #expect(abs(measuredFrequency(drag.right[512...], rate: rate) - 660 * speed) < 1)
    let lift = try core.submit(.performance(.touch, .a, generation, value: SourceControl.restartPadPreviewValue,
                                            end: 0, enabled: false, quantum: 0))
    core.processControlsWhileIdle()
    let primes = try #require(metrics.summary().keylockPrimeProbe).events.count
    let early = settings.late ? core.renderOffline(frames: 320) : (left: [Float](), right: [Float]())
    let prepared = try #require(core.prepareScheduledGridReset(.a, commandID: lift))
    #expect(await prepared.value)
    let remaining = core.renderOffline(frames: 4096 - early.left.count)
    for (samples, frequency) in [(early.left + remaining.left, 440.0), (early.right + remaining.right, 660.0)] {
        #expect(abs(measuredFrequency(samples[1024...], rate: rate) - frequency) < 1)
        for start in stride(from: 0, to: samples.count, by: 64) {
            #expect(samples[start..<start + 64].contains { abs($0) > 0.005 })
        }
    }
    let finalPrimes = try #require(metrics.summary().keylockPrimeProbe).events.count
    #expect(finalPrimes == primes + (settings.late ? 1 : 0))
    #expect(core.snapshot()?.a.keylock == true)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(!core.streamingSummary().continuityFailed)
}

@Test(arguments: [0.8, 1.25], [(64, 1024), (128, 1024), (256, 1024), (64, 1041), (128, 1041), (256, 1041)])
@MainActor func preparedFreezePadFadesTheLiveWaveform(speed: Double, timing: (block: Int, lead: Int)) async throws {
    let rate = 44100.0
    let cue = 132300.0
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    var samples = [Float](repeating: 0, count: 5 * Int(rate) * 2)
    for frame in 0..<Int(rate * 2) {
        samples[2 * frame] = Float(0.2 * sin(2 * .pi * 440 * Double(frame) / rate))
        samples[2 * frame + 1] = Float(0.1 * sin(2 * .pi * 660 * Double(frame) / rate))
    }
    let asset = try PCMAsset(interleavedStereo: samples, sampleRate: rate)

    func transport() throws -> (SampleTransport, UInt64) {
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.load(asset, deck: .a, grid: grid, synced: false, keylock: true)
        try core.setFreeRate(speed, deck: .a, generation: generation)
        core.processControlsWhileIdle()
        return (core, generation)
    }

    let (core, generation) = try transport()
    let (reference, referenceGeneration) = try transport()
    core.prepareFreezePadCaches(deck: .a, cues: [0: cue], snapshot: try #require(core.snapshot()))
    let cache = try #require(core.freezePadCachePreparation(deck: .a, pad: 0))
    try #require(await cache.value)

    for (player, token) in [(core, generation), (reference, referenceGeneration)] {
        try player.submit(.ordinaryFreeze(rate / 2, .a, token, subdivision: 0, quantum: 0))
        player.processControlsWhileIdle()
        let pressed = try #require(player.snapshot()?.a)
        let archivedRead = speed == 0.8 ? 27_244 * Double(Float(0.8)) : 21_795
        #expect(pressed.sourceFrame == archivedRead)
        #expect(pressed.touchStart == rate / 2 && pressed.continuingFrame == rate / 2)
        for first in stride(from: 0, to: timing.lead, by: timing.block) {
            _ = player.renderOffline(frames: min(timing.block, timing.lead - first))
        }
    }
    try core.submit(.cueRecall(.a, generation, frame: cue, loopEnd: nil, quantum: 0, preview: true))
    var error: Float = 0
    var level: Float = 0
    for first in stride(from: 0, to: 512, by: timing.block) {
        let result = core.renderOffline(frames: timing.block)
        let old = reference.renderOffline(frames: timing.block)
        for index in result.left.indices {
            let gain = Float(max(0, 255 - first - index)) / 256
            let left = old.left[index] * gain
            let right = old.right[index] * gain
            error = max(error, abs(result.left[index] - left), abs(result.right[index] - right))
            level = max(level, abs(left), abs(right))
        }
    }
    #expect(level > 0.04)
    #expect(error < 0.001)
}

@Test(arguments: [44100.0, 48000.0], [44100.0, 48000.0])
@MainActor func parkedSavedLoopPreparationKeepsItsLaunchClock(outputRate: Double, sourceRate: Double) async throws {
    let asset = try tonalAsset(rate: sourceRate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: sourceRate)
    let loop = sourceRate..<(sourceRate * 1.5)

    func parkedTransport() throws -> (SampleTransport, UInt64) {
        let core = try SampleTransport(sampleRate: outputRate)
        let generation = try core.reserveLoad(
            asset, deck: .a, grid: grid, synced: false, keylock: true, loop: loop, fluxEnabled: true)
        try core.submitPreparedLoad(generation: generation)
        try core.setFreeRate(0.8, deck: .a, generation: generation)
        core.processControlsWhileIdle()
        return (core, generation)
    }

    let (warm, warmGeneration) = try parkedTransport()
    let (cold, coldGeneration) = try parkedTransport()
    let original = try #require(warm.snapshot())
    let superseded = try #require(warm.prepareSavedLoopCache(deck: .a, snapshot: original))
    for (core, generation) in [(warm, warmGeneration), (cold, coldGeneration)] {
        try core.setFreeRate(0.625, deck: .a, generation: generation)
        core.processControlsWhileIdle()
    }
    let changed = try #require(warm.snapshot())
    #expect(SavedLoopKeylockPlan(state: changed.a, asset: asset)?.firstChunk == 31)
    let preparation = try #require(warm.prepareSavedLoopCache(deck: .a, snapshot: changed))
    let supersededResult = await superseded.value
    let preparedResult = await preparation.value
    #expect(!supersededResult)
    #expect(preparedResult)

    func preview(_ core: SampleTransport, _ generation: UInt64) throws -> [Float] {
        try core.submit(.cueRecall(.a, generation, frame: loop.lowerBound, loopEnd: nil, quantum: 0, preview: true))
        return core.renderOffline(frames: 2048).left
    }

    let prepared = try preview(warm, warmGeneration)
    let fallback = try preview(cold, coldGeneration)
    #expect(prepared != fallback)
    #expect(warm.snapshot()?.a.lastStartOutputFrame == cold.snapshot()?.a.lastStartOutputFrame)
    #expect(warm.snapshot()?.a.sourceFrame == cold.snapshot()?.a.sourceFrame)

    for (core, generation) in [(warm, warmGeneration), (cold, coldGeneration)] {
        try core.submit(.promoteHotcue(.a, generation, frame: loop.lowerBound, quantum: 0))
        try core.submit(.releasePromotedHotcue(.a, generation, loopStart: loop.lowerBound, loopEnd: loop.upperBound))
    }
    let preparedRelease = warm.renderOffline(frames: 3072).left
    let fallbackRelease = cold.renderOffline(frames: 3072).left
    #expect(Array(preparedRelease.suffix(256)) != Array(fallbackRelease.suffix(256)))
    #expect(preparedRelease.allSatisfy { $0.isFinite })
    #expect(warm.snapshot()?.a.loopEnabled == false)
    #expect(warm.snapshot()?.a.sourceFrame == cold.snapshot()?.a.sourceFrame)
}

@Test(arguments: [false, true])
@MainActor func parkedSavedLoopPreparationRetriesAfterSourceReadFailure(shortRead: Bool) async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let source = directory.appendingPathComponent("source.pcm")
    let displaced = directory.appendingPathComponent("displaced.pcm")
    let rate = 44100.0
    let loop = rate..<(rate * 1.5)
    let asset = try tonalAsset(rate: rate, streamURL: source)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.reserveLoad(
        asset, deck: .a, grid: grid, synced: false, keylock: true, loop: loop, fluxEnabled: true)
    let sourceTicket = try await asset.prepareSource(.init(position: 0, speed: 1, keylock: true), generation: generation)
    try core.submitPreparedLoad(generation: generation, preparationTicket: sourceTicket)
    try core.setFreeRate(0.625, deck: .a, generation: generation)
    core.processControlsWhileIdle()
    let parked = try #require(core.snapshot())
    try #require(parked.a.generation == generation && parked.a.loopEnabled && parked.a.speed == 0.625)

    try FileManager.default.moveItem(at: source, to: displaced)
    if shortRead { try Data().write(to: source) }
    let failed = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: parked))
    try #require(await failed.value == false)
    if shortRead { try FileManager.default.removeItem(at: source) }
    try FileManager.default.moveItem(at: displaced, to: source)

    let beforeRetry = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: parked))
    #expect(await beforeRetry.value == false)
    try await Task.sleep(for: .seconds(1))
    core.performanceWorkGate.setProtected(true)
    #expect(core.prepareSavedLoopCache(deck: .a, snapshot: parked) == nil)
    core.performanceWorkGate.setProtected(false)
    let retry = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: parked))
    try #require(await retry.value)
    let ready = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: parked))
    #expect(await ready.value)
}

@Test @MainActor func heldSavedLoopUsesBothRatesPreparedWhileParked() async throws {
    let rate = 44100.0
    let loop = rate..<(rate * 1.5)
    let asset = try tonalAsset(rate: rate, seconds: 3)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)

    func preview(prepareAlternate: Bool) async throws -> (SampleTransport, UInt64, [Float]) {
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.reserveLoad(
            asset, deck: .a, grid: grid, synced: false, keylock: true, loop: loop, fluxEnabled: true)
        try core.submitPreparedLoad(generation: generation)
        for speed in prepareAlternate ? [1.25, 0.8] : [0.8] {
            try core.setFreeRate(speed, deck: .a, generation: generation)
            core.processControlsWhileIdle()
            let state = try #require(core.snapshot())
            let work = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: state))
            try #require(await work.value)
        }
        try core.submit(.cueRecall(.a, generation, frame: loop.lowerBound, loopEnd: nil, quantum: 0, preview: true))
        return (core, generation, core.renderOffline(frames: 1536).left)
    }

    let (warm, warmGeneration, warmBefore) = try await preview(prepareAlternate: true)
    let (cold, coldGeneration, coldBefore) = try await preview(prepareAlternate: false)
    #expect(warmBefore == coldBefore)
    for (core, generation) in [(warm, warmGeneration), (cold, coldGeneration)] {
        try core.setFreeRate(1.25, deck: .a, generation: generation)
        _ = core.renderOffline(frames: 640)
    }
    let prepared = warm.renderOffline(frames: 128).left
    let fallback = cold.renderOffline(frames: 128).left
    #expect(prepared != fallback)
    #expect(warm.snapshot()?.a.sourceFrame == cold.snapshot()?.a.sourceFrame)
    let active = try #require(warm.snapshot())
    #expect(warm.prepareSavedLoopCache(deck: .a, snapshot: active) == nil)
}

@Test(arguments: [44_100.0, 48_000.0])
@MainActor func longSavedLoopReadsBothPreparedRatesMidLoop(outputRate: Double) async throws {
    let rate = 44_100.0
    let loop = rate..<(rate * 9)
    let asset = try tonalAsset(rate: rate, seconds: 10)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)

    func replay(prepareAlternate: Bool) async throws -> ([Float], [Float], Double) {
        let core = try SampleTransport(sampleRate: outputRate)
        let generation = try core.reserveLoad(
            asset, deck: .a, grid: grid, synced: false, keylock: true, loop: loop)
        try core.submitPreparedLoad(generation: generation)
        for speed in prepareAlternate ? [0.5, 0.625] : [0.625] {
            try core.setFreeRate(speed, deck: .a, generation: generation)
            core.processControlsWhileIdle()
            let state = try #require(core.snapshot())
            let work = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: state))
            try #require(await work.value)
        }
        try core.submit(.cueRecall(.a, generation, frame: loop.lowerBound, loopEnd: nil, quantum: 0, preview: true))
        for _ in 0..<1024 { _ = core.renderOffline(frames: 128) }
        func switchRate(_ speed: Double) throws -> [Float] {
            try core.setFreeRate(speed, deck: .a, generation: generation)
            for _ in 0..<8 { _ = core.renderOffline(frames: 128) }
            return core.renderOffline(frames: 256).left
        }
        let changed = try switchRate(0.5)
        let returned = try switchRate(0.625)
        let state = try #require(core.snapshot()?.a)
        #expect(state.loopEnabled && state.phase == .playing)
        return (changed, returned, state.sourceFrame)
    }

    let warm = try await replay(prepareAlternate: true)
    let cold = try await replay(prepareAlternate: false)
    #expect(warm.0 != cold.0)
    #expect(warm.1 == cold.1)
    #expect(warm.2 == cold.2)
}

@Test @MainActor func longSyncedLoopReturnUsesArchivedTick() async throws {
    let rate = 44_100.0
    let loop = rate..<(rate * 9)
    let core = try SampleTransport(sampleRate: rate)
    let asset = try tonalAsset(rate: rate, seconds: 11)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let generation = try core.reserveLoad(
        asset, deck: .a, grid: grid, synced: true, keylock: true, loop: loop, fluxEnabled: true)
    try core.submitPreparedLoad(generation: generation)
    for bpm in [60.0, 75.0] {
        try core.setMasterBPM(bpm)
        core.processControlsWhileIdle()
        let parked = try #require(core.snapshot())
        let work = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: parked))
        try #require(await work.value)
    }
    let peer = try tonalAsset(rate: rate, seconds: 24)
    let peerGrid = try BeatGrid(bpm: 75, anchorFrame: 0, sampleRate: rate)
    try core.play(deck: .b, generation: core.load(peer, deck: .b, grid: peerGrid, synced: false))

    func advance(_ frames: Int) {
        for offset in stride(from: 0, to: frames, by: 128) {
            _ = core.renderOffline(frames: min(frames - offset, 128))
        }
    }

    advance(70_048)
    try core.submit(.cueRecall(.a, generation, frame: loop.lowerBound, loopEnd: nil, quantum: 1, preview: true))
    advance(564_992)
    try core.setMasterBPM(60)
    advance(4096)
    try core.setMasterBPM(75)
    advance(4096)

    let state = try #require(core.snapshot()?.a)
    #expect(state.loopEnabled && state.phase == .playing)
    #expect(state.sourceFrame == 48_384.375)
}

@Test(arguments: [(16_000.0, 48_708.0), (24_000, 48_697), (32_000, 48_708), (48_000, 48_708), (96_000, 48_708)])
@MainActor func longSavedLoopTempoReturnKeepsFluxDestination(outputRate: Double, referenceExit: Double) async throws {
    let result = try await renderLongSavedLoopTempoReturn(outputRate: outputRate)
    #expect(result.exit == referenceExit)
}

@Test @MainActor func longSavedLoopTempoReturnKeepsPreparedPhaseAtHalfReferenceRate() async throws {
    let reference = try await renderLongSavedLoopTempoReturn(outputRate: 44_100)
    let halfRate = try await renderLongSavedLoopTempoReturn(outputRate: 22_050)
    #expect(halfRate.exit == reference.exit)
    for (full, half) in [(reference.left, halfRate.left), (reference.right, halfRate.right)] {
        let downsampled = stride(from: 0, to: full.count, by: 2).map { full[$0] }
        try #require(half.count == downsampled.count)
        let power = downsampled.reduce(Float(0)) { $0 + $1 * $1 }
        let error = zip(half, downsampled).reduce(Float(0)) { sum, pair in
            let difference = pair.0 - pair.1
            return sum + difference * difference
        }
        #expect(power > 0 && error < power * 0.0004)
    }
}

@MainActor private func renderLongSavedLoopTempoReturn(outputRate: Double) async throws
    -> (exit: Double, left: [Float], right: [Float])
{
    let rate = 44_100.0
    let loop = rate..<(rate * 9)
    let core = try SampleTransport(sampleRate: outputRate)
    let asset = try tonalAsset(rate: rate, seconds: 11)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let generation = try core.reserveLoad(
        asset, deck: .a, grid: grid, synced: false, keylock: true, loop: loop, fluxEnabled: true)
    try core.submitPreparedLoad(generation: generation)
    for speed in [0.5, 0.625] {
        try core.setFreeRate(speed, deck: .a, generation: generation)
        core.processControlsWhileIdle()
        let parked = try #require(core.snapshot())
        let work = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: parked))
        try #require(await work.value)
    }
    let peer = try tonalAsset(rate: rate, seconds: 24)
    try core.play(deck: .b, generation: core.load(peer, deck: .b, grid: grid, synced: false))

    var left = [Float]()
    var right = [Float]()
    func advance(from start: Int, to end: Int, capture: Bool = false) {
        let first = Int((Double(start) * outputRate / rate).rounded())
        let last = Int((Double(end) * outputRate / rate).rounded())
        for offset in stride(from: first, to: last, by: 128) {
            let pcm = core.renderOffline(frames: min(last - offset, 128))
            if capture {
                left.append(contentsOf: pcm.left)
                right.append(contentsOf: pcm.right)
            }
        }
    }

    try core.submit(.cueRecall(.a, generation, frame: loop.lowerBound, loopEnd: nil, quantum: 0, preview: true))
    advance(from: 0, to: 564_736)
    try core.setFreeRate(0.5, deck: .a, generation: generation)
    advance(from: 564_736, to: 568_832)
    try core.setFreeRate(0.625, deck: .a, generation: generation)
    advance(from: 568_832, to: 572_416)
    advance(from: 572_416, to: 572_928, capture: true)

    try core.submit(.promoteHotcue(.a, generation, frame: loop.lowerBound, quantum: 0))
    try core.submit(.releasePromotedHotcue(.a, generation, loopStart: loop.lowerBound, loopEnd: loop.upperBound))
    core.processControlsWhileIdle()

    let state = try #require(core.snapshot()?.a)
    try #require(state.jumpPending)
    return (try #require(state.pendingLoopPosition), left, right)
}

@Test(arguments: [false, true])
@MainActor func savedLoopRecallUsesTheMatchingParkedCacheWhileThePeerPlays(synced: Bool) async throws {
    let rate = 44_100.0
    let loop = rate..<(rate * 1.5)
    let asset = try tonalAsset(rate: rate, seconds: 4)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)

    func recall(preparedRates: [Double]) async throws -> (audio: [[Float]], launch: UInt64, settled: Double) {
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.reserveLoad(
            asset, deck: .a, grid: grid, synced: synced, keylock: true, loop: loop, fluxEnabled: true)
        try core.submitPreparedLoad(generation: generation)
        let reference = try core.load(asset, deck: .b, grid: grid, synced: false)

        func setRate(_ speed: Double) throws {
            if synced {
                try core.setMasterBPM(120 * speed)
            } else {
                try core.setFreeRate(speed, deck: .a, generation: generation)
            }
        }

        for speed in preparedRates {
            try setRate(speed)
            core.processControlsWhileIdle()
            let parked = try #require(core.snapshot())
            try #require(parked.a.speed == speed)
            let work = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: parked))
            try #require(await work.value)
        }

        try setRate(1.25)
        try core.play(deck: .b, generation: reference)
        _ = core.renderOffline(frames: 1024)
        let active = try #require(core.snapshot())
        try #require(active.b.phase == .playing && active.a.speed == 1.25)
        #expect(core.prepareSavedLoopCache(deck: .a, snapshot: active) == nil)

        try setRate(0.8)
        let quantum = synced ? 1.0 : 0
        try core.submit(.cueRecall(.a, generation, frame: loop.lowerBound, loopEnd: nil, quantum: quantum, preview: true))
        let preview = core.renderOffline(frames: 30_720)
        let playing = try #require(core.snapshot()?.a)
        try #require(playing.phase == .playing && playing.speed == 0.8)

        try core.submit(.promoteHotcue(.a, generation, frame: loop.lowerBound, quantum: quantum))
        try core.submit(.releasePromotedHotcue(.a, generation, loopStart: loop.lowerBound, loopEnd: loop.upperBound))
        let release = core.renderOffline(frames: 30_720)
        let settled = try #require(core.snapshot()?.a)
        try #require(!settled.loopEnabled && !settled.jumpPending)
        return ([preview.left, preview.right, release.left, release.right],
                playing.lastStartOutputFrame, settled.sourceFrame)
    }

    let matching = try await recall(preparedRates: [0.8])
    let cold = try await recall(preparedRates: [])
    try #require(matching.audio != cold.audio)
    for rates in [[0.8, 1.25], [1.25, 0.8, 1.25]] {
        let warmed = try await recall(preparedRates: rates)
        let usesPreparedAudio = warmed.audio == matching.audio
        #expect(usesPreparedAudio)
        #expect(warmed.launch == matching.launch && warmed.settled == matching.settled)
    }
}

@Test(arguments: [(0.5, 4.0), (0.625, 4.0), (0.5, 6.0), (0.625, 6.0), (0.5, 8.0), (0.625, 8.0), (0.5, 12.0)],
      [44_100.0, 48_000.0])
@MainActor func longSavedLoopUsesPackedAudioWhenTheWholeLoopFits(scenario: (Double, Double), outputRate: Double) async throws {
    let (speed, beats) = scenario
    let rate = 44_100.0
    let asset = try tonalAsset(rate: rate, seconds: beats == 12 ? 7 : 5)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)

    func preview(beats: Double, prepare: Bool) async throws -> (SampleTransport, [Float], [Float]) {
        let core = try SampleTransport(sampleRate: outputRate)
        let loop = rate..<(rate + beats * rate / 2)
        let generation = try core.reserveLoad(asset, deck: .a, grid: grid, synced: false, keylock: true, loop: loop)
        try core.submitPreparedLoad(generation: generation)
        try core.setFreeRate(speed, deck: .a, generation: generation)
        core.processControlsWhileIdle()
        if prepare {
            let parked = try #require(core.snapshot())
            let plan = try #require(SavedLoopKeylockPlan(state: parked.a, asset: asset))
            let packed = (4...8).contains(beats)
            #expect(plan.request(ticket: 1).loop_prefix == (beats > 8))
            #expect((plan.frames > UInt64(TDJ_SAVED_LOOP_CACHE_MAX_FRAMES)) == packed)
            let work = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: parked))
            try #require(await work.value)
        }
        try core.submit(.cueRecall(.a, generation, frame: rate, loopEnd: nil, quantum: 0, preview: true))
        let output = core.renderOffline(frames: 2048)
        return (core, output.left, output.right)
    }

    let (prepared, preparedLeft, preparedRight) = try await preview(beats: beats, prepare: true)
    let (_, expectedLeft, expectedRight) = try await preview(beats: 1, prepare: true)
    let (cold, coldLeft, _) = try await preview(beats: beats, prepare: false)
    let errors = zip(preparedLeft, expectedLeft).map { abs($0 - $1) }
        + zip(preparedRight, expectedRight).map { abs($0 - $1) }
    let tolerance: Float = beats == 8 ? 1e-4 : 2e-5
    #expect(try #require(errors.max()) < tolerance)
    let differsFromCold = preparedLeft != coldLeft
    #expect(differsFromCold)
    var continuous = true
    let afterWrap = Int((beats / (2 * speed) + 0.1) * outputRate)
    for start in stride(from: 2048, to: afterWrap, by: 128) {
        let count = min(128, afterWrap - start)
        let samples = prepared.renderOffline(frames: count)
        _ = cold.renderOffline(frames: count)
        continuous = continuous && samples.left.allSatisfy(\.isFinite) && samples.right.allSatisfy(\.isFinite)
            && zip(samples.left, samples.right).allSatisfy { $0.0 != 0 || $0.1 != 0 }
    }
    #expect(continuous)
    let position = try #require(prepared.snapshot()?.a)
    #expect(position.phase == .playing && position.loopEnabled)
    #expect(position.sourceFrame == cold.snapshot()?.a.sourceFrame)
}

@Test(arguments: [44_100.0, 48_000.0])
@MainActor func sixteenBeatSavedLoopRetainsPreparedAudioAfterWrap(outputRate: Double) async throws {
    let rate = 44_100.0
    let speed = 0.625
    let loop = rate..<(9 * rate)
    let asset = try tonalAsset(rate: rate, seconds: 10)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let core = try SampleTransport(sampleRate: outputRate)
    let generation = try core.reserveLoad(asset, deck: .a, grid: grid, synced: false, keylock: true, loop: loop)
    try core.submitPreparedLoad(generation: generation)
    try core.setFreeRate(speed, deck: .a, generation: generation)
    core.processControlsWhileIdle()
    let snapshot = try #require(core.snapshot())
    let work = try #require(core.prepareSavedLoopCache(deck: .a, snapshot: snapshot))
    try #require(await work.value)
    try core.submit(.cueRecall(.a, generation, frame: loop.lowerBound, loopEnd: nil, quantum: 0, preview: true))

    func advance(_ frames: Int) {
        for offset in stride(from: 0, to: frames, by: 128) {
            _ = core.renderOffline(frames: min(128, frames - offset))
        }
    }

    advance(4096)
    let before = core.renderOffline(frames: 256)
    let period = Int((8 / speed * outputRate).rounded())
    advance(period - 256)
    let after = core.renderOffline(frames: 256)
    let error = zip(before.left, after.left).map { abs($0 - $1) }
        + zip(before.right, after.right).map { abs($0 - $1) }
    #expect(try #require(error.max()) < 0.001)
    #expect(core.snapshot()?.a.loopEnabled == true)
}

@Test(arguments: [0.8, 1.25], [44100.0, 48000.0])
func parkedSavedLoopCacheRetainsTheFileEndTail(speed: Double, rate: Double) throws {
    let asset = try tonalAsset(rate: rate, seconds: 1.5)
    let end = Double(asset.frames)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let core = try SampleTransport(sampleRate: rate)
    let generation = try core.reserveLoad(
        asset, deck: .a, grid: grid, synced: false, keylock: true, loop: rate..<end, fluxEnabled: true)
    try core.submitPreparedLoad(generation: generation)
    try core.setFreeRate(speed, deck: .a, generation: generation)
    core.processControlsWhileIdle()
    let state = try #require(core.snapshot()?.a)
    let plan = try #require(SavedLoopKeylockPlan(state: state, asset: asset))
    let cache = try #require(plan.generate(asset: asset) {})
    let firstFrame = Int(plan.request(ticket: 1).first_frame)
    let fileEnd = Int((end * 44100 / rate / state.speed).rounded(.up)) - firstFrame
    #expect(Int(cache.frames) >= fileEnd + 4096)
    #expect(Int(cache.frames) < fileEnd + 4096 + 2455)
    let tail = (fileEnd + 255)..<(fileEnd + 512)
    try #require(tail.upperBound <= cache.frames)
    guard case .samples(let pcm) = cache.storage else {
        Issue.record("The short loop did not return float PCM.")
        return
    }
    #expect(pcm[(tail.lowerBound * 2)..<(tail.upperBound * 2)].contains { abs($0) > 1e-5 })
}

@Test func nativeWAVCacheAtEffectiveUnityUsesRawStereo() throws {
    let rate = 48000.0
    let asset = try tonalAsset(rate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let core = try SampleTransport(sampleRate: 44100)
    let generation = try core.reserveLoad(asset, deck: .a, grid: grid, synced: false, keylock: true)
    try core.submitPreparedLoad(generation: generation)
    try core.setFreeRate(44100 / rate, deck: .a, generation: generation)
    core.processControlsWhileIdle()
    let state = try #require(core.snapshot()?.a)
    let plan = try #require(SavedLoopKeylockPlan(state: state, asset: asset, padCue: rate))
    let cache = try #require(plan.generate(asset: asset) {})
    let first = plan.request(ticket: 1).first_frame
    #expect(first == 46200)
    let reader = try asset.liveVocalReader()
    var source = [Float](repeating: 0, count: Int(cache.frames) * 2)
    try source.withUnsafeMutableBufferPointer { try reader(first, Int(cache.frames), $0.baseAddress!) }
    let matches = cache.storage == .samples(source)
    #expect(matches)
}

@Test func unityKeylockBypassIsSampleIdentical() throws {
    let (locked, _) = try preparedTone(speed: 1, keylock: true)
    let (unlocked, _) = try preparedTone(speed: 1, keylock: false)
    let a = locked.renderOffline(frames: 10001)
    let b = unlocked.renderOffline(frames: 10001)
    #expect(a.left == b.left)
    #expect(a.right == b.right)
}

@Test func keylockKeepsStereoPolarityAndChannelIsolation() throws {
    let core = try SampleTransport()
    let generation = try core.load(
        tonalAsset(left: 440, right: 440, polarity: -1), deck: .a,
        grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000), keylock: true)
    try core.setMasterBPM(150)
    try core.play(deck: .a, generation: generation)
    let audio = core.renderOffline(frames: 48000)
    let maximumResidual = zip(audio.left, audio.right).map { abs($0 + $1) }.max() ?? 0
    #expect(maximumResidual < 1e-5)
    #expect(audio.left[24000...].contains { abs($0) > 0.05 })
}

@Test func lockedQueuedPlayHasNoAddedSchedulerDelay() throws {
    let core = try SampleTransport()
    let referenceOnly = try SampleTransport()
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000)
    let reference = try tonalAsset(left: 440, right: 0)
    let a = try core.load(reference, deck: .a, grid: grid, keylock: true)
    let referenceA = try referenceOnly.load(reference, deck: .a, grid: grid, keylock: true)
    let b = try core.load(tonalAsset(left: 0, right: 660), deck: .b, grid: grid, keylock: true)
    try core.setMasterBPM(150)
    try core.play(deck: .a, generation: a)
    try referenceOnly.setMasterBPM(150)
    try referenceOnly.play(deck: .a, generation: referenceA)
    _ = core.renderOffline(frames: 30000)
    _ = referenceOnly.renderOffline(frames: 30000)
    try core.play(deck: .b, generation: b)
    let wait = core.renderOffline(frames: 46800)
    let baseline = referenceOnly.renderOffline(frames: 46800)
    #expect(wait.left == baseline.left)
    #expect(wait.right == baseline.right)
    #expect(core.snapshot()?.b.sourceFrame == 0)
    let start = core.renderOffline(frames: 12000)
    #expect(core.snapshot()?.b.lastStartOutputFrame == 76800)
    #expect(start.right.prefix(240).contains { abs($0) > 1e-4 })
    #expect(abs(measuredFrequency(start.right[4800...], rate: 48000) - 660) < 1)
}

@Test func keylockBlockPartitionDoesNotMoveOrChangeAudio() throws {
    let (reference, _) = try preparedTone(speed: 1.075, keylock: true)
    let expected = reference.renderOffline(frames: 24000)
    for block in [7, 127, 256, 4096] {
        let (core, _) = try preparedTone(speed: 1.075, keylock: true)
        var left: [Float] = []
        var right: [Float] = []
        while left.count < 24000 {
            let next = core.renderOffline(frames: min(block, 24000 - left.count))
            left += next.left
            right += next.right
        }
        #expect(left == expected.left)
        #expect(right == expected.right)
    }
}

@Test func keylockToggleDoesNotChangeSyncPositionOrPlaybackState() throws {
    let (core, generation) = try preparedTone(speed: 1.1, keylock: true)
    _ = core.renderOffline(frames: 24000)
    let before = try #require(core.snapshot())
    try core.setKeylock(false, deck: .a, generation: generation)
    core.processControlsWhileIdle()
    let off = try #require(core.snapshot())
    #expect(off.a.keylock == false)
    #expect(off.a.synced == before.a.synced)
    #expect(off.a.sourceFrame == before.a.sourceFrame)
    #expect(off.masterBeat == before.masterBeat)
    #expect(off.a.phase == .playing)
    _ = core.renderOffline(frames: 24000)
    try core.setKeylock(true, deck: .a, generation: generation)
    let on = core.renderOffline(frames: 48000)
    #expect(abs(measuredFrequency(on.left[12000...], rate: 48000) - 440) < 1)
    #expect(core.snapshot()?.a.keylock == true)
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
}

@Test(arguments: [false, true], [(64, false), (64, true), (128, false), (128, true)])
@MainActor
func keyLockToggleSmoothsLoopOut(enable: Bool, scenario: (Int, Bool)) async throws {
    let (blockSize, streamed) = scenario
    let rate = 44100.0
    let speed = 1.25
    let loop = 44100.0..<66150.0
    let frames = 88200
    let untilWrap = enable ? 32 : 144
    let warmup = 4096
    let start = loop.upperBound - Double(warmup + untilWrap) * speed
    let samples = (0..<frames).flatMap { frame -> [Float] in
        let sample = Float(max(-0.18, min(0.18, (Double(frame) - 55000) * 0.00008)))
        return [sample, -sample]
    }
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { if streamed { try? FileManager.default.removeItem(at: file) } }
    if streamed { try samples.withUnsafeBytes { try Data($0).write(to: file) } }
    let asset = try streamed
        ? PCMAsset(streamedFile: file, frames: UInt64(frames), sampleRate: rate, outputSampleRate: rate)
        : PCMAsset(interleavedStereo: samples, sampleRate: rate)
    let reference = try SampleTransport(sampleRate: rate)
    let transport = try SampleTransport(sampleRate: rate)
    let peer = try tonalAsset(rate: rate, left: 375, right: 690)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    for core in [reference, transport] {
        core.setBeatLockEnabled(false)
        try core.setMasterBPM(150)
        try core.setMixer(.crossfader, value: 0)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .b)
        let b = try core.load(peer, deck: .b, grid: grid)
        try core.play(deck: .b, generation: b)
    }
    let a = try transport.reserveLoad(asset, deck: .a, grid: grid, sourceFrame: start, keylock: !enable, loop: loop)
    let target = PCMSourceTarget(position: start, speed: speed, loopStart: loop.lowerBound, loopEnd: loop.upperBound,
                                 keylock: true)
    let ticket = try await asset.prepareSource(target, generation: a)
    try transport.submitPreparedLoad(generation: a, preparationTicket: ticket)
    try transport.play(deck: .a, generation: a)
    for _ in stride(from: 0, to: warmup, by: blockSize) {
        _ = transport.renderBusesOffline(frames: blockSize)
        _ = reference.renderBusesOffline(frames: blockSize)
    }
    let before = try #require(transport.snapshot())
    #expect(before.a.loopEnabled && before.a.sourceFrame == loop.upperBound - Double(untilWrap) * speed)
    try transport.setKeylock(enable, deck: .a, generation: a)
    var left: [Float] = []
    var right: [Float] = []
    for _ in 0..<4 {
        let audio = transport.renderBusesOffline(frames: blockSize)
        let peerOnly = reference.renderBusesOffline(frames: blockSize)
        #expect(audio.cueLeft == peerOnly.cueLeft && audio.cueRight == peerOnly.cueRight)
        left += audio.left
        right += audio.right
    }
    #expect(left[untilWrap] == left[untilWrap - 1] && right[untilWrap] == right[untilWrap - 1])
    let seamWindow = untilWrap..<(untilWrap + Int(ceil(rate * 0.002)))
    let peakStep = seamWindow.map { frame in
        max(abs(left[frame] - left[frame - 1]), abs(right[frame] - right[frame - 1]))
    }.max() ?? 0
    print("Key Lock Loop Out enable=\(enable) block=\(blockSize) streamed=\(streamed) peak step=\(peakStep)")
    #expect(peakStep < 0.025)
    let after = try #require(transport.snapshot())
    #expect(after.a.keylock == enable && after.a.synced && after.a.loopEnabled)
    #expect(after.a.sourceFrame == loop.lowerBound + Double(4 * blockSize - untilWrap) * speed)
    #expect(after.b.sourceFrame == before.b.sourceFrame + Double(4 * blockSize) * speed)
    #expect(!transport.streamingSummary().continuityFailed)
}

@Test func tempoAutomationRetainsPitchAndTheSourceTimeline() throws {
    let (core, _) = try preparedTone(speed: 0.9, keylock: true)
    _ = core.renderOffline(frames: 24000)
    let beat = core.snapshot()?.masterBeat
    try core.setMasterBPM(150)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.masterBeat == beat)
    let audio = core.renderOffline(frames: 48000)
    #expect(abs(measuredFrequency(audio.left[12000...], rate: 48000) - 440) < 1)
    let sourceFrame = try #require(core.snapshot()?.a.sourceFrame)
    let expectedFrame = 24000.0 * 0.9 + 48000.0 * 1.25
    #expect(abs(sourceFrame - expectedFrame) < 0.001)
    #expect(audio.left.allSatisfy { $0.isFinite && abs($0) <= 0.3 })
}

@Test func pendingAndStaleKeylockActionsCannotChangeTheWrongSource() throws {
    let (core, a) = try preparedTone(speed: 1.1, keylock: true)
    let b = try core.load(
        tonalAsset(), deck: .b, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000), keylock: true)
    _ = core.renderOffline(frames: 10000)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    try core.setKeylock(false, deck: .b, generation: b)
    try core.setKeylock(false, deck: .a, generation: a + 100)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().map(\.error) == [.unresolved, .stale])
    #expect(core.snapshot()?.b.phase == .queued)
    #expect(core.snapshot()?.a.keylock == true)
    #expect(core.snapshot()?.b.keylock == true)
}

@Test func lockedEndOfFileStopsWithoutReadingPastTheSource() throws {
    let core = try SampleTransport()
    let a = try core.load(
        tonalAsset(seconds: 0.1), deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000),
        sourceFrame: 4000.5, keylock: true)
    try core.setMasterBPM(96)
    try core.play(deck: .a, generation: a)
    let audio = core.renderOffline(frames: 48000)
    #expect(audio.left.allSatisfy { $0.isFinite })
    #expect(audio.left.suffix(40000).allSatisfy { $0 == 0 })
    #expect(core.snapshot()?.a.sourceFrame == 4800)
    #expect(core.snapshot()?.a.phase == .ended)
}

@Test func unsupportedKeylockRatiosAreRejectedWithoutChangingTempoOrSource() throws {
    let (core, generation) = try preparedTone(speed: 1.1, keylock: true)
    _ = core.renderOffline(frames: 1000)
    _ = core.acknowledgements()
    let before = try #require(core.snapshot())
    try core.setMasterBPM(1000)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().last?.error == .keylockRate)
    #expect(core.snapshot()?.masterBPM == before.masterBPM)
    #expect(core.snapshot()?.a.sourceFrame == before.a.sourceFrame)
    try core.setKeylock(false, deck: .a, generation: generation)
    try core.setMasterBPM(1000)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    try core.setKeylock(true, deck: .a, generation: generation)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().last?.error == .keylockRate)
    #expect(core.snapshot()?.a.keylock == false)
}

@Test func keylockRejectsUnsafeOutputRateBeforeFFTConfiguration() {
    for rate in [0.0, Double.nan, Double.infinity, Double.greatestFiniteMagnitude, 1, 1_000_000] {
        #expect(throws: TransportError.self) { try SampleTransport(sampleRate: rate) }
    }
}

@Test func keylockRetainsTheComponentsOfAPolyphonicChord() throws {
    let frequencies = [220.0, 277.18263098, 329.62755691]
    var samples = [Float](repeating: 0, count: 48000 * 4 * 2)
    for i in 0..<(samples.count / 2) {
        let value = frequencies.reduce(0.0) { $0 + 0.06 * sin(2 * .pi * $1 * Double(i) / 48000) }
        samples[2 * i] = Float(value)
        samples[2 * i + 1] = Float(value)
    }
    let core = try SampleTransport()
    let a = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: 48000), deck: .a,
        grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000), keylock: true)
    try core.setMasterBPM(150)
    try core.play(deck: .a, generation: a)
    let output = core.renderOffline(frames: 96000).left
    func amplitude(_ frequency: Double) -> Double {
        var real = 0.0
        var imaginary = 0.0
        for i in 48000..<96000 {
            let phase = 2 * .pi * frequency * Double(i) / 48000
            real += Double(output[i]) * cos(phase)
            imaginary += Double(output[i]) * sin(phase)
        }
        return 2 * hypot(real, imaginary) / 48000
    }
    for frequency in frequencies {
        #expect(amplitude(frequency) > 0.02)
        #expect(amplitude(frequency * 1.25) < 0.003)
    }
}

@Test func rapidTempoChangesKeepEveryWetSampleAndCrossUnityWithoutPhaseResets() throws {
    let core = try SampleTransport()
    let a = try core.load(
        tonalAsset(seconds: 8), deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000), keylock: true)
    try core.play(deck: .a, generation: a)
    var audio: [Float] = []
    var call = 0
    while audio.count < 48000 * 6 {
        let phase = call % 97
        let bpm = 108 + (phase <= 48 ? phase / 2 : (96 - phase) / 2)
        try core.setMasterBPM(Double(bpm))
        audio += core.renderOffline(frames: min(127, 48000 * 6 - audio.count)).left
        _ = core.acknowledgements()
        call += 1
    }
    var maximumStep: Float = 0
    for i in 24001..<audio.count { maximumStep = max(maximumStep, abs(audio[i] - audio[i - 1])) }
    #expect(maximumStep < 0.01)
    for start in stride(from: 24000, through: audio.count - 24000, by: 24000) {
        let frequency = measuredFrequency(audio[start..<start + 24000], rate: 48000)
        #expect(abs(1200 * log2(frequency / 440)) < 3)
    }
}
