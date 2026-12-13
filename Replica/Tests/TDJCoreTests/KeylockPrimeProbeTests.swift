import Foundation
import Testing

@testable import TDJCore

@Test(arguments: [0.8, 1.25], [(64, false), (128, false), (64, true), (128, true)])
@MainActor func stretchedLoopOffUsesAPreparedVoiceAtTheCut(
    speed: Double, output: (block: Int, streamed: Bool)
) async throws {
    let (block, streamed) = output
    let rate = 44_100.0
    let loopIn = 44_100
    let metrics = try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true)
    let core = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    core.setBeatLockEnabled(false)
    try core.setMasterBPM(120 * speed)
    try core.setMixer(.crossfader, value: 0)
    try core.setMixer(.cueBlend, value: 0)
    try core.setMixer(.cue, value: 1, deck: .b)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let pcm: [Float] = (0..<110_250).flatMap { frame in
        frame < loopIn ? [0, Float(0.375)] : [Float(0.125), 0]
    }
    let peerPCM: [Float] = (0..<110_250).flatMap { _ in [Float(0), Float(0.25)] }
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm")
    defer { if streamed { try? FileManager.default.removeItem(at: file) } }
    let asset: PCMAsset
    if streamed {
        try pcm.withUnsafeBytes { try Data($0).write(to: file) }
        asset = try PCMAsset(streamedFile: file, frames: UInt64(pcm.count / 2), sampleRate: rate, outputSampleRate: rate)
    } else {
        asset = try PCMAsset(interleavedStereo: pcm, sampleRate: rate)
    }
    let loop = Double(loopIn)..<Double(loopIn + 11_025)
    let a = try core.reserveLoad(asset,
        deck: .a, grid: grid, sourceFrame: Double(loopIn), keylock: true,
        loop: loop)
    let loadTicket = streamed ? try await asset.prepareSources([
        .init(position: Double(loopIn), speed: speed, loopStart: loop.lowerBound, loopEnd: loop.upperBound, keylock: true)
    ], generation: a) : 0
    try core.submitPreparedLoad(generation: a, preparationTicket: loadTicket)
    let b = try core.load(PCMAsset(interleavedStereo: peerPCM, sampleRate: rate), deck: .b, grid: grid)
    try core.play(deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    for _ in 0..<8 { _ = core.renderBusesOffline(frames: 512) }
    let request = SourceControl.performance(.loop, .a, a, value: 0, end: 0, enabled: false, quantum: 1)
    let command: UInt64
    if streamed {
        let snapshot = try #require(core.snapshot())
        let targets = request.preparationTargets(snapshot: snapshot, deck: .a, frames: asset.frames)
        let ticket = try await asset.prepareSources(targets, generation: a)
        command = try core.submit(request, preparations: [.init(asset: asset, deck: .a, generation: a, ticket: ticket)])
    } else {
        command = try core.submit(request)
    }
    core.processControlsWhileIdle()
    let queued = try #require(core.snapshot())
    try #require(queued.a.jumpPending && queued.a.loopEnabled && queued.a.keylock)
    try #require(abs(queued.a.speed - speed) < 1e-7 && queued.a.pendingJumpFrame == Double(loopIn))
    #expect(core.prepareScheduledSplice(.a, commandID: command + 1) == nil)
    let warm = core.prepareScheduledSplice(.a, commandID: command)
    #expect(warm != nil)
    if let warm { #expect(await warm.value) }
    let before = try #require(metrics.summary().keylockPrimeProbe).events.count
    let untilBeat = Int(ceil((queued.a.pendingJumpBeat - queued.masterBeat) * (rate / 2) / speed - 1e-7))
    var right: [Float] = [], cue: [Float] = []
    while right.count < untilBeat + 512 {
        let began = metrics.begin()
        let rendered = core.renderBusesOffline(frames: block)
        metrics.end(began: began, frames: UInt32(block), sampleTime: Double(right.count), validTime: true)
        right += rendered.right
        cue += rendered.cueRight
    }
    #expect(right[untilBeat - 192] > 0.003 && right[untilBeat - 64] > right[untilBeat - 192])
    #expect(cue.allSatisfy { $0 > 0 && $0 == cue[0] })
    let after = try #require(core.snapshot())
    #expect(!after.a.loopEnabled && !after.a.jumpPending && after.a.phase == .playing && after.a.keylock)
    let cursor = Double(loopIn) + Double(right.count - untilBeat) * speed
    #expect(abs(after.a.sourceFrame - cursor) < speed + 1e-6)
    #expect(!core.streamingSummary().continuityFailed)
    let primes = try #require(metrics.summary().keylockPrimeProbe).events.dropFirst(before)
    let cutCallback = UInt64(untilBeat / block + 1)
    #expect(!primes.contains { $0.deck == 0 && (cutCallback...(cutCallback + 1)).contains($0.callbackIndex) })
}

@Test(arguments: [64, 128, 512], [(false, false), (true, false), (false, true), (true, true)])
func syncedLoopButtonCrossfadesBeforeTheBeat(block: Int, settings: (keylock: Bool, late: Bool)) throws {
    let (keylock, late) = settings
    let rate = 44_100.0
    let beatFrames = 22_050
    let loopIn = 44_100
    let lead = 255
    let core = try SampleTransport(sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    core.setBeatLockEnabled(false)
    try core.setMixer(.crossfader, value: 0)
    try core.setMixer(.cueBlend, value: 0)
    try core.setMixer(.cue, value: 1, deck: .b)
    let deckPCM: [Float] = (0..<110_250).flatMap { frame in
        let sample: Float = frame < loopIn ? 0.375 : 0.125
        return [sample, 0]
    }
    let peerPCM: [Float] = (0..<110_250).flatMap { _ in [Float(0), Float(0.25)] }
    let loop = Double(loopIn)..<Double(loopIn + beatFrames / 2)
    let playing = try core.reserveLoad(
        PCMAsset(interleavedStereo: deckPCM, sampleRate: rate), deck: .a, grid: grid,
        sourceFrame: Double(loopIn), keylock: keylock, loop: loop)
    try core.submitPreparedLoad(generation: playing)
    let peer = try core.load(PCMAsset(interleavedStereo: peerPCM, sampleRate: rate), deck: .b, grid: grid)
    try core.play(deck: .a, generation: playing)
    try core.play(deck: .b, generation: peer)
    let press = late ? beatFrames - 32 : 4096
    _ = core.renderOffline(frames: press)
    try core.perform(.loop, deck: .a, generation: playing, enabled: false, quantum: 1)
    core.processControlsWhileIdle()
    let waiting = try #require(core.snapshot())
    try #require(waiting.a.pendingJumpFrame == Double(loopIn) && waiting.a.jumpPending)
    let cut = press + Int(ceil((waiting.a.pendingJumpBeat - waiting.masterBeat) * Double(beatFrames) - 1e-7))

    var master: [Float] = [], cue: [Float] = []
    for _ in stride(from: press, to: cut + 128, by: block) {
        let audio = core.renderBusesOffline(frames: block)
        master += audio.left
        cue += audio.cueRight
    }
    #expect(cue.allSatisfy { $0 > 0 && $0 == cue[0] })
    #expect(master.allSatisfy { $0 > 0 })
    if late {
        #expect(master.allSatisfy { abs($0 - master[0]) < 1e-6 })
        return
    }
    let first = cut - lead - press
    let level = master[first - 1] / 0.125
    #expect(abs(level) > 0.01)
    let maximumError = (0..<lead).map { age in
        let fraction = Float(age) / 256
        let expected = level * (0.125 * (255.0 / 256 - fraction) + 0.375 * fraction)
        return abs(master[first + age] - expected)
    }.max() ?? .infinity
    #expect(maximumError < 1e-6)
    #expect(abs(master[first + lead] - level * 0.125 * (255.0 / 256)) < 1e-6)
    #expect(abs(master[first + lead + 1] - level * 0.125) < 1e-6)
}

@Test(arguments: [0.5, 1.0, 2.0], [false, true])
func syncedLoopButtonOutKeepsPlayingUntilTheNextBeat(length: Double, keylock: Bool) throws {
    let rate = 44_100.0
    let framesPerBeat = rate / 2
    let core = try SampleTransport(sampleRate: rate)
    let held = try SampleTransport(sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let pcm: [Float] = (0..<110_250).flatMap { frame in
        let sample: Float = frame < 88_200 ? 0.125 : 0.375
        return [sample, sample]
    }
    let asset = try PCMAsset(interleavedStereo: pcm, sampleRate: rate)
    for transport in [core, held] {
        transport.setBeatLockEnabled(false)
        let loopStart = 2 * framesPerBeat
        let generation = try transport.reserveLoad(asset, deck: .a, grid: grid, sourceFrame: loopStart,
            keylock: keylock, loop: loopStart..<(loopStart + length * framesPerBeat))
        try transport.submitPreparedLoad(generation: generation)
        try transport.play(deck: .a, generation: generation)
        _ = transport.renderOffline(frames: Int(framesPerBeat / 4))
    }
    let before = try #require(core.snapshot())
    let deadline = ceil(before.masterBeat)
    let landing = before.a.loopStart + (length < 1 ? 0 : framesPerBeat)
    try core.perform(.loop, deck: .a, generation: before.a.generation, enabled: false, quantum: 1)
    core.processControlsWhileIdle()
    let waiting = try #require(core.snapshot())
    #expect(waiting.a.loopEnabled && waiting.a.jumpPending && waiting.a.pendingJumpIsLoop)
    #expect(waiting.a.sourceFrame == before.a.sourceFrame)
    #expect(waiting.a.pendingJumpBeat == deadline && waiting.a.pendingLoopPosition == landing)
    let count = Int(ceil((deadline - before.masterBeat) * framesPerBeat - 1e-7))
    let preview = core.renderOffline(frames: count)
    let control = held.renderOffline(frames: count)
    #expect(preview.left.dropLast(255) == control.left.dropLast(255))
    #expect(preview.right.dropLast(255) == control.right.dropLast(255))
    #expect(core.snapshot()?.a.loopEnabled == true)
    let after = core.renderOffline(frames: 128)
    let released = try #require(core.snapshot())
    #expect(!released.a.loopEnabled && !released.a.jumpPending && released.a.phase == .playing && released.a.synced)
    #expect(abs(released.a.sourceFrame - (landing + 128)) < 1e-7)
    #expect(after.left.allSatisfy { $0 > 0 } && after.right.allSatisfy { $0 > 0 })
}

@Test(arguments: [64, 128, 512], [(0.8, false), (0.8, true), (1.25, false), (1.25, true)])
func simultaneousLoopOutSharesTheShortCallbackKeyLockBudget(
    blockSize: Int, settings: (speed: Double, flux: Bool)
) throws {
    let (speed, flux) = settings
    let rate = 44_100.0
    let metrics = try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true)
    let core = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    let control = try SampleTransport(sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let decks: [DeckID] = [.a, .b]
    let loop: Range<Double> = 0..<11_025
    var destinations: [Double] = []
    var warmEvents = 0
    for transport in [core, control] {
        transport.setBeatLockEnabled(false)
        try transport.setMasterBPM(120 * speed)
        try transport.setMixer(.crossfader, value: 0)
        try transport.setMixer(.cueBlend, value: 0)
        try transport.setMixer(.cue, value: 1, deck: .b)
        for deck in decks {
            let pcm: [Float] = (0..<44_100).flatMap { frame in
                let sample = 0.125 + Float(frame % 199) / 2048
                return deck == .a ? [sample, 0] : [0, sample]
            }
            let asset = try PCMAsset(interleavedStereo: pcm, sampleRate: rate)
            let generation = try transport.reserveLoad(asset, deck: deck, grid: grid,
                                                       keylock: true, loop: loop, fluxEnabled: flux)
            try transport.submitPreparedLoad(generation: generation)
            try transport.play(deck: deck, generation: generation)
        }
        for _ in 0..<40 { _ = transport.renderBusesOffline(frames: 512) }
        let before = try #require(transport.snapshot())
        let exits = decks.map { flux ? before[$0].continuingFrame : before[$0].sourceFrame }
        if transport === core {
            destinations = exits
            warmEvents = try #require(metrics.summary().keylockPrimeProbe).events.count
        } else if blockSize <= 128 {
            try transport.setKeylock(false, deck: .b, generation: before.b.generation)
        }
        for deck in decks {
            try #require(before[deck].phase == .playing && before[deck].synced && before[deck].loopEnabled)
            try #require(before[deck].continuingFrame >= loop.upperBound)
            try #require(loop.contains(before[deck].sourceFrame))
            try transport.perform(.loop, deck: deck, generation: before[deck].generation, enabled: false)
        }
        transport.processControlsWhileIdle()
        let accepted = try #require(transport.snapshot())
        #expect(accepted.masterBeat == before.masterBeat && accepted.outputFrame == before.outputFrame)
        for (deck, exit) in zip(decks, exits) {
            #expect(abs(accepted[deck].sourceFrame - exit) < 1e-7)
            #expect(accepted[deck].phase == .playing && !accepted[deck].loopEnabled && accepted[deck].synced)
            #expect(accepted[deck].lastStartOutputFrame == before[deck].lastStartOutputFrame)
        }
    }
    let generation = try #require(control.snapshot()?.b.generation)
    for index in 0..<2 {
        if index == 1 && blockSize <= 128 { try control.setKeylock(true, deck: .b, generation: generation) }
        let began = metrics.begin()
        let actual = core.renderBusesOffline(frames: blockSize)
        metrics.end(began: began, frames: UInt32(blockSize), sampleTime: Double(index * blockSize), validTime: true)
        let expected = control.renderBusesOffline(frames: blockSize)
        #expect(actual.left == expected.left && actual.right == expected.right)
        #expect(actual.cueLeft == expected.cueLeft && actual.cueRight == expected.cueRight)
        #expect(actual.left.allSatisfy { $0 > 0 } && actual.cueRight.allSatisfy { $0 > 0 })
        let state = try #require(core.snapshot())
        for (deck, exit) in zip(decks, destinations) {
            #expect(abs(state[deck].sourceFrame - exit - Double((index + 1) * blockSize) * speed) < 1e-7)
        }
    }
    let events = try #require(metrics.summary().keylockPrimeProbe).events.dropFirst(warmEvents)
    #expect(events.map(\.deck) == [0, 1])
    #expect(events.map(\.callbackIndex) == (blockSize <= 128 ? [1, 2] : [1, 1]))
    print("Loop Out \(blockSize) frames, speed \(speed), Flux \(flux), prime thread CPU µs:", events.map {
        [$0.callbackIndex, UInt64($0.threadCPUMicroseconds ?? 0)]
    })
}

@Test(arguments: [64, 128, 512], [(0.8, false), (0.8, true), (1.25, false), (1.25, true)])
func simultaneousPlayingHotcuesShareTheShortCallbackKeyLockBudget(
    blockSize: Int, settings: (speed: Double, looped: Bool)
) throws {
    let (speed, looped) = settings
    let rate = 44_100.0
    let metrics = try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true)
    let core = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    let control = try SampleTransport(sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let decks: [DeckID] = [.a, .b]
    let cues = [24_000.25, 32_000.5]
    let loop: Range<Double>? = looped ? 8000..<36_000 : nil
    for transport in [core, control] {
        transport.setBeatLockEnabled(false)
        try transport.setMasterBPM(120 * speed)
        try transport.setMixer(.crossfader, value: 0)
        try transport.setMixer(.cueBlend, value: 0)
        try transport.setMixer(.cue, value: 1, deck: .b)
        for deck in decks {
            let pcm: [Float] = (0..<44_100).flatMap { frame in
                let sample = 0.125 + Float(frame % 199) / 2048
                return deck == .a ? [sample, 0] : [0, sample]
            }
            let asset = try PCMAsset(interleavedStereo: pcm, sampleRate: rate)
            let generation = try transport.reserveLoad(asset, deck: deck, grid: grid, sourceFrame: 8000,
                                                       keylock: true, loop: loop)
            try transport.submitPreparedLoad(generation: generation)
            try transport.play(deck: deck, generation: generation)
        }
        for _ in 0..<16 { _ = transport.renderBusesOffline(frames: 512) }
        let before = try #require(transport.snapshot())
        if transport === control && blockSize <= 128 {
            try transport.setKeylock(false, deck: .b, generation: before.b.generation)
        }
        for (deck, cue) in zip(decks, cues) {
            try transport.submit(.playingHotcue(cue, deck, before[deck].generation))
        }
        transport.processControlsWhileIdle()
        let accepted = try #require(transport.snapshot())
        #expect(accepted.masterBeat == before.masterBeat && accepted.outputFrame == before.outputFrame)
        for (deck, cue) in zip(decks, cues) {
            #expect(accepted[deck].sourceFrame == cue && accepted[deck].phase == .playing)
            #expect(accepted[deck].lastStartOutputFrame == before[deck].lastStartOutputFrame)
            #expect(accepted[deck].loopEnabled == looped)
        }
    }
    let generation = try #require(control.snapshot()?.b.generation)
    for index in 0..<2 {
        if index == 1 && blockSize <= 128 { try control.setKeylock(true, deck: .b, generation: generation) }
        let began = metrics.begin()
        let actual = core.renderBusesOffline(frames: blockSize)
        metrics.end(began: began, frames: UInt32(blockSize), sampleTime: Double(index * blockSize), validTime: true)
        let expected = control.renderBusesOffline(frames: blockSize)
        #expect(actual.left == expected.left && actual.right == expected.right)
        #expect(actual.cueLeft == expected.cueLeft && actual.cueRight == expected.cueRight)
        #expect(actual.left.allSatisfy { $0 > 0 } && actual.cueRight.allSatisfy { $0 > 0 })
        let state = try #require(core.snapshot())
        for (deck, cue) in zip(decks, cues) {
            let source = max(cue, cue - 254 + Double((index + 1) * blockSize) * speed)
            #expect(abs(state[deck].sourceFrame - source) < 1e-7)
        }
    }
    let events = try #require(metrics.summary().keylockPrimeProbe).events.filter { $0.sourceFrame >= cues[0] - 254 }
    #expect(events.map(\.deck) == [0, 1])
    #expect(events.map(\.callbackIndex) == (blockSize <= 128 ? [1, 2] : [1, 1]))
    print("Playing Hotcue \(blockSize) frames, speed \(speed), looped \(looped), prime thread CPU µs:", events.map {
        [$0.callbackIndex, UInt64($0.threadCPUMicroseconds ?? 0)]
    })
}

@Test(arguments: [64, 128, 512], [(false, 0), (true, 0), (false, 17), (true, 17)])
func simultaneousScheduledJumpsShareTheShortCallbackKeyLockBudget(
    blockSize: Int, scenario: (overview: Bool, lead: Int)
) throws {
    let (overview, lead) = scenario
    let rate = 44_100.0
    let metrics = try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true)
    let core = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    let control = try SampleTransport(sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let decks: [DeckID] = [.a, .b]
    let destinations = [176_400.0, 264_600.0]
    let controls = [core, control]
    for transport in controls {
        transport.setBeatLockEnabled(false)
        try transport.setMasterBPM(150)
        try transport.setMixer(.crossfader, value: 0)
        try transport.setMixer(.cueBlend, value: 0)
        try transport.setMixer(.cue, value: 1, deck: .b)
        for (index, deck) in decks.enumerated() {
            let samples: [Float] = (0..<330_750).flatMap { frame in
                let sample: Float = frame < Int(destinations[index]) - 4000 ? 0.125 : 0.25
                return deck == .a ? [sample, 0] : [0, sample]
            }
            let generation = try transport.load(
                PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: deck, grid: grid, keylock: true)
            try transport.play(deck: deck, generation: generation)
        }
    }
    for _ in 0..<8 {
        for transport in controls { _ = transport.renderBusesOffline(frames: 512) }
    }
    let before = try #require(core.snapshot())
    for transport in controls {
        for (deck, destination) in zip(decks, destinations) {
            let generation = before[deck].generation
            if overview {
                try transport.submit(.stripePreviewJump(destination + 100, deck, generation, barQuantized: true))
            } else {
                try transport.perform(.jump, deck: deck, generation: generation, value: destination, end: 4)
            }
        }
        transport.processControlsWhileIdle()
        let waiting = try #require(transport.snapshot())
        for deck in decks {
            #expect(waiting[deck].jumpPending && waiting[deck].pendingJumpBeat == 4)
            #expect(waiting[deck].sourceFrame == before[deck].sourceFrame)
        }
    }
    let boundary = 70_560
    let callbackStart = boundary - lead
    for frame in stride(from: Int(before.outputFrame), to: callbackStart, by: blockSize) {
        let count = min(callbackStart - frame, blockSize)
        _ = core.renderBusesOffline(frames: count)
        _ = control.renderBusesOffline(frames: count)
    }
    let waiting = try #require(core.snapshot())
    try #require(waiting.a.jumpPending && waiting.b.jumpPending && waiting.outputFrame == UInt64(callbackStart))
    for index in 0..<2 {
        let began = metrics.begin()
        let actual = core.renderBusesOffline(frames: blockSize)
        metrics.end(began: began, frames: UInt32(blockSize), sampleTime: Double(index * blockSize), validTime: true)
        let split = index == 0 && blockSize <= 128 ? lead : 0
        let prefix = split > 0 ? control.renderBusesOffline(frames: split)
            : (left: [], right: [], cueLeft: [], cueRight: [])
        if blockSize <= 128 { try control.setKeylock(index == 1, deck: .b, generation: before.b.generation) }
        let expected = control.renderBusesOffline(frames: blockSize - split)
        #expect(actual.left == prefix.left + expected.left && actual.right == prefix.right + expected.right)
        #expect(actual.cueLeft == prefix.cueLeft + expected.cueLeft && actual.cueRight == prefix.cueRight + expected.cueRight)
        #expect(actual.left.allSatisfy { $0 > 0 } && actual.cueRight.allSatisfy { $0 > 0 })
        let state = try #require(core.snapshot())
        for (deck, destination) in zip(decks, destinations) {
            #expect(state[deck].phase == .playing && state[deck].synced && !state[deck].jumpPending)
            #expect(state[deck].sourceFrame == destination + Double((index + 1) * blockSize - lead) * 1.25)
        }
    }
    let events = try #require(metrics.summary().keylockPrimeProbe).events.filter { $0.sourceFrame >= destinations[0] }
    #expect(events.map(\.deck) == [0, 1])
    #expect(events.map(\.callbackIndex) == (blockSize <= 128 ? [1, 2] : [1, 1]))
    print("Scheduled jump \(blockSize) frames, overview \(overview), lead \(lead), prime thread CPU µs:", events.map {
        [$0.callbackIndex, UInt64($0.threadCPUMicroseconds ?? 0)]
    })
}

@Test(arguments: [64, 128, 512], [0.8, 1.25])
func simultaneousWaveformDropsShareTheShortCallbackKeyLockBudget(blockSize: Int, speed: Double) throws {
    let rate = 44_100.0
    let metrics = try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true)
    let core = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    let control = try SampleTransport(sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let decks: [DeckID] = [.a, .b]
    let destinations = [20_007.25, 27_355.5]
    for transport in [core, control] {
        transport.setBeatLockEnabled(false)
        try transport.setMasterBPM(120 * speed)
        try transport.setMixer(.crossfader, value: 0)
        try transport.setMixer(.cueBlend, value: 0)
        try transport.setMixer(.cue, value: 1, deck: .b)
        for deck in decks {
            let samples: [Float] = (0..<44_100).flatMap { frame in
                let signal: Float = frame < 18_000 ? 0.125 : 0.25
                return deck == .a ? [signal, 0] : [0, signal]
            }
            let asset = try PCMAsset(interleavedStereo: samples, sampleRate: rate)
            let generation = try transport.load(asset, deck: deck, grid: grid, sourceFrame: 6000, keylock: true)
            try transport.play(deck: deck, generation: generation)
        }
        for _ in 0..<8 { _ = transport.renderBusesOffline(frames: 512) }
        let before = try #require(transport.snapshot())
        if transport === control && blockSize <= 128 {
            try transport.setKeylock(false, deck: .b, generation: before.b.generation)
        }
        for (deck, destination) in zip(decks, destinations) {
            try transport.submit(.dropWaveform(at: destination, snap: false, deck: deck,
                                               generation: before[deck].generation))
        }
        transport.processControlsWhileIdle()
        let accepted = try #require(transport.snapshot())
        #expect(accepted.outputFrame == before.outputFrame && accepted.masterBeat == before.masterBeat)
        for (deck, destination) in zip(decks, destinations) {
            #expect(accepted[deck].phase == .playing && accepted[deck].synced)
            #expect(accepted[deck].sourceFrame == destination)
            #expect(accepted[deck].lastStartOutputFrame == before[deck].lastStartOutputFrame)
        }
    }
    let generation = try #require(control.snapshot()?.b.generation)
    for index in 0..<2 {
        if index == 1 && blockSize <= 128 { try control.setKeylock(true, deck: .b, generation: generation) }
        let began = metrics.begin()
        let actual = core.renderBusesOffline(frames: blockSize)
        metrics.end(began: began, frames: UInt32(blockSize), sampleTime: Double(index * blockSize), validTime: true)
        let expected = control.renderBusesOffline(frames: blockSize)
        #expect(actual.left == expected.left && actual.right == expected.right)
        #expect(actual.cueLeft == expected.cueLeft && actual.cueRight == expected.cueRight)
        #expect(actual.left.allSatisfy { $0 > 0 } && actual.cueRight.allSatisfy { $0 > 0 })
    }
    let after = try #require(core.snapshot())
    for (deck, destination) in zip(decks, destinations) {
        #expect(abs(after[deck].sourceFrame - destination - Double(2 * blockSize) * speed) < 1e-7)
    }
    let events = try #require(metrics.summary().keylockPrimeProbe).events.filter { $0.sourceFrame >= 18_000 }
    #expect(events.map(\.deck) == [0, 1])
    #expect(events.map(\.callbackIndex) == (blockSize <= 128 ? [1, 2] : [1, 1]))
    print("Waveform drop \(blockSize) frames, speed \(speed), prime thread CPU µs:", events.map {
        [$0.callbackIndex, UInt64($0.threadCPUMicroseconds ?? 0)]
    })
}

@Test(arguments: [64, 128, 512], [(false, false), (true, false), (true, true)]) @MainActor
func simultaneousPlayStartsShareTheShortCallbackKeyLockBudget(
    blockSize: Int, scenario: (recording: Bool, streamed: Bool)
) async throws {
    let (recording, streamed) = scenario
    let rate = 44_100.0
    let metrics = try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true)
    let core = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    let control = try SampleTransport(sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    if streamed { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false) }
    defer { if streamed { try? FileManager.default.removeItem(at: directory) } }
    for transport in [core, control] {
        transport.setBeatLockEnabled(false)
        try transport.setMasterBPM(150)
        try transport.setMixer(.crossfader, value: 0)
        try transport.setMixer(.cueBlend, value: 0)
        try transport.setMixer(.cue, value: 1, deck: .b)
        for deck in [DeckID.a, .b] {
            let frame: [Float] = deck == .a ? [0.125, 0] : [0, 0.25]
            let pcm = Array(repeating: frame, count: 44_100).flatMap { $0 }
            let asset: PCMAsset
            if streamed && transport === core {
                let file = directory.appendingPathComponent(deck.rawValue)
                try pcm.withUnsafeBytes { try Data($0).write(to: file) }
                asset = try PCMAsset(streamedFile: file, frames: 44_100, sampleRate: rate, outputSampleRate: rate)
            } else {
                asset = try PCMAsset(interleavedStereo: pcm, sampleRate: rate)
            }
            let locked = transport === core || deck == .a || blockSize > 128
            let generation = try transport.reserveLoad(asset, deck: deck, grid: grid, sourceFrame: 6000,
                                                       keylock: locked)
            let ticket = try await asset.prepareSource(.init(position: 6000, speed: 1.25, keylock: locked),
                                                       generation: generation)
            try transport.submitPreparedLoad(generation: generation, preparationTicket: ticket)
            transport.processControlsWhileIdle()
            #expect(transport.snapshot()?[deck].generation == generation)
        }
        _ = transport.renderBusesOffline(frames: 512)
        let state = try #require(transport.snapshot())
        if recording { transport.recording.start() }
        try transport.play(deck: .a, generation: state.a.generation)
        try transport.play(deck: .b, generation: state.b.generation)
    }
    let before = try #require(core.snapshot())
    let controlGeneration = try #require(control.snapshot()?.b.generation)
    for index in 0..<2 {
        if index == 1 && blockSize <= 128 { try control.setKeylock(true, deck: .b, generation: controlGeneration) }
        let began = metrics.begin()
        let buses = core.renderBusesOffline(frames: blockSize)
        metrics.end(began: began, frames: UInt32(blockSize), sampleTime: Double(index * blockSize), validTime: true)
        #expect(buses.left.dropFirst().allSatisfy { $0 > 0 })
        #expect(buses.cueRight.dropFirst().allSatisfy { $0 > 0 })
        let expected = control.renderBusesOffline(frames: blockSize)
        #expect(buses.left == expected.left && buses.right == expected.right)
        #expect(buses.cueLeft == expected.cueLeft && buses.cueRight == expected.cueRight)
    }
    let after = try #require(core.snapshot())
    let expected = 6000 + Double(blockSize * 2) * 1.25
    #expect(after.a.phase == .playing && after.b.phase == .playing)
    #expect(after.a.lastStartOutputFrame == before.outputFrame && after.b.lastStartOutputFrame == before.outputFrame)
    #expect(after.a.sourceFrame == expected && after.b.sourceFrame == expected)
    #expect(core.recording.capturedFrames == (recording ? UInt64(2 * blockSize) : 0))
    #expect(core.recording.droppedFrames == 0)
    #expect(!core.streamingSummary().continuityFailed)
    if recording {
        core.recording.stop()
        control.recording.stop()
    }
    let events = try #require(metrics.summary().keylockPrimeProbe).events
    #expect(events.map(\.deck) == [0, 1])
    #expect(events.map(\.callbackIndex) == (blockSize <= 128 ? [1, 2] : [1, 1]))
    print("Play \(blockSize) frames, recording \(recording), streamed \(streamed), prime thread CPU µs:", events.map {
        [$0.callbackIndex, UInt64($0.threadCPUMicroseconds ?? 0)]
    })
}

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

@Test(arguments: [64, 128, 512], [(false, false), (true, false), (false, true)])
@MainActor
func simultaneousKeyLockEnablesShareTheShortCallbackBudget(blockSize: Int, scenario: (Bool, Bool)) async throws {
    let (streamed, cancelSecond) = scenario
    let rate = 44100.0
    let metrics = try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true)
    let actual = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    let control = try SampleTransport(sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let decks: [DeckID] = [.a, .b]
    let frames = Int(rate * 3)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    if streamed { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false) }
    defer { if streamed { try? FileManager.default.removeItem(at: directory) } }
    let sources = try decks.enumerated().map { index, _ in
        let samples = (0..<frames * 2).map { offset -> Float in
            guard offset % 2 == index else { return 0 }
            return Float(0.1 * sin(Double(offset / 2) * (index == 0 ? 0.079 : 0.113)))
        }
        let file = directory.appendingPathComponent(String(index))
        if streamed { try samples.withUnsafeBytes { try Data($0).write(to: file) } }
        return (samples, file)
    }

    for core in [actual, control] {
        core.setBeatLockEnabled(false)
        try core.setMasterBPM(150)
        try core.setMixer(.crossfader, value: 0)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .b)
        for (deck, source) in zip(decks, sources) {
            let asset = try streamed
                ? PCMAsset(streamedFile: source.1, frames: UInt64(frames), sampleRate: rate, outputSampleRate: rate)
                : PCMAsset(interleavedStereo: source.0, sampleRate: rate)
            let generation = try core.reserveLoad(asset, deck: deck, grid: grid, sourceFrame: 44100, keylock: false)
            let target = PCMSourceTarget(position: 44100, speed: 1.25, keylock: true)
            let ticket = try await asset.prepareSource(target, generation: generation)
            try core.submitPreparedLoad(generation: generation, preparationTicket: ticket)
            core.processControlsWhileIdle()
            try core.play(deck: deck, generation: generation)
        }
        for _ in 0..<8 { _ = core.renderOffline(frames: 128) }
        let state = try #require(core.snapshot())
        try core.setKeylock(true, deck: .a, generation: state.a.generation)
    }

    let before = try #require(actual.snapshot())
    let controlBefore = try #require(control.snapshot())
    try actual.setKeylock(true, deck: .b, generation: before.b.generation)
    if blockSize > 128 {
        if cancelSecond {
            try actual.setKeylock(false, deck: .b, generation: before.b.generation)
        } else {
            try control.setKeylock(true, deck: .b, generation: controlBefore.b.generation)
        }
    }
    for index in 0..<2 {
        if index == 1 && blockSize <= 128 {
            if cancelSecond {
                try actual.setKeylock(false, deck: .b, generation: before.b.generation)
            } else {
                try control.setKeylock(true, deck: .b, generation: controlBefore.b.generation)
            }
        }
        let began = metrics.begin()
        let result = actual.renderBusesOffline(frames: blockSize)
        metrics.end(began: began, frames: UInt32(blockSize), sampleTime: Double(index * blockSize), validTime: true)
        let expected = control.renderBusesOffline(frames: blockSize)
        #expect(result.left == expected.left && result.right == expected.right)
        #expect(result.cueLeft == expected.cueLeft && result.cueRight == expected.cueRight)
        #expect(result.cueRight.contains { abs($0) > 0.01 })
        let state = try #require(actual.snapshot())
        let advance = Double((index + 1) * blockSize) * 1.25
        #expect(state.a.sourceFrame == before.a.sourceFrame + advance)
        #expect(state.b.sourceFrame == before.b.sourceFrame + advance)
        #expect(state.a.keylock && state.a.synced && state.b.synced)
        #expect(state.b.keylock == (!cancelSecond || (index == 0 && blockSize <= 128)))
    }
    let probe = try #require(metrics.summary().keylockPrimeProbe)
    #expect(probe.events.map(\.deck) == (cancelSecond ? [0] : [0, 1]))
    let expectedCallbacks: [UInt64] = cancelSecond ? [1] : blockSize <= 128 ? [1, 2] : [1, 1]
    #expect(probe.events.map(\.callbackIndex) == expectedCallbacks)
    #expect(probe.events.allSatisfy { $0.threadCPUMicroseconds != nil })
    #expect(!actual.streamingSummary().continuityFailed)
    print("Key Lock \(blockSize) frame callbacks and prime CPU µs:", probe.events.map {
        [$0.callbackIndex, UInt64($0.threadCPUMicroseconds ?? 0)]
    })
}

enum LiveKeyLockStart: CaseIterable {
    case masterTempo, restoreSync, sync, freeRate

    var startsSynced: Bool { self == .masterTempo }
    var endsSynced: Bool { self != .freeRate }
    var usesSharedTempo: Bool { self == .restoreSync || self == .sync }

    func submit(to core: SampleTransport, state: PlaybackSnapshot, bpm: Double) throws {
        if self == .masterTempo {
            try core.setMasterBPM(bpm)
            return
        }
        for deck: DeckID in [.a, .b] {
            let generation = state[deck].generation
            switch self {
            case .masterTempo: break
            case .restoreSync: try core.submit(.restoreSync(deck, generation, bar: true))
            case .sync: try core.setSync(true, deck: deck, generation: generation)
            case .freeRate: try core.setFreeRate(bpm / 120, deck: deck, generation: generation)
            }
        }
    }
}

@Test(arguments: [64, 128, 512], [false, true])
func stutterColumnChangesShareTheKeyLockStartBudget(blockSize: Int, queued: Bool) throws {
    let rate = 44100.0
    let metrics = try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true)
    let actual = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    let solo = try SampleTransport(sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let sequence = try #require(StutterSequence([12000..<13920, 24000..<25920]))
    for core in [actual, solo] {
        core.setBeatLockEnabled(false)
        try core.setMasterBPM(150)
        try core.setMixer(.crossfader, value: 0)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .b)
        let decks: [DeckID] = core === actual ? [.a, .b] : [.a]
        for deck in decks {
            let channel = deck == .a ? 0 : 1
            let samples: [Float] = (0..<88200).map { offset in
                guard offset % 2 == channel else { return 0 }
                let level: Float = offset / 2 < 20000 ? 0.15 : 0.25
                return deck == .a ? level : -level
            }
            let generation = try core.load(
                PCMAsset(interleavedStereo: samples, sampleRate: rate), deck: deck, grid: grid,
                sourceFrame: 4000, keylock: true)
            try core.play(deck: deck, generation: generation)
        }
        for _ in 0..<4 { _ = core.renderBusesOffline(frames: 128) }
        let before = try #require(core.snapshot())
        for deck in decks {
            try core.submit(.performance(
                .touch, deck, before[deck].generation, value: 12000, end: 25920,
                enabled: true, quantum: queued ? 0.25 : 0, touchRate: 1, stutter: sequence))
        }
        core.processControlsWhileIdle()
        if queued {
            let pending = try #require(core.snapshot())
            try #require(pending.a.jumpPending)
            let beats = pending.a.pendingJumpBeat - pending.masterBeat
            var remaining = Int(ceil(beats * 60 * rate / pending.masterBPM - 0.000001))
            while remaining > 0 {
                let count = min(remaining, blockSize)
                _ = core.renderBusesOffline(frames: count)
                remaining -= count
            }
        }
    }

    let columnFrames = 1536
    let starts = [12000.0, 24000.0, 12000.0]
    for offset in stride(from: 0, to: 2 * columnFrames + 2 * blockSize, by: blockSize) {
        let began = metrics.begin()
        let result = actual.renderBusesOffline(frames: blockSize)
        metrics.end(began: began, frames: UInt32(blockSize), sampleTime: Double(offset), validTime: true)
        let expected = solo.renderBusesOffline(frames: blockSize)
        let masterMatches = result.left == expected.left && result.right == expected.right
        #expect(masterMatches)
        #expect(result.left.allSatisfy { $0 > 0.01 } && result.cueRight.allSatisfy { $0 < -0.01 })
        let end = offset + blockSize
        let expectedSource = starts[end / columnFrames] + Double(end % columnFrames) * 1.25
        let state = try #require(actual.snapshot())
        #expect(state.a.touchActive && state.b.touchActive && state.a.keylock && state.b.keylock)
        #expect(state.a.sourceFrame == expectedSource && state.b.sourceFrame == expectedSource)
        #expect(state.a.phase == .playing && state.b.phase == .playing)
    }
    let events = try #require(metrics.summary().keylockPrimeProbe).events.filter { $0.sourceFrame >= 12000 }
    let startsByDeck = events.map(\.deck)
    let callbackIndices = events.map(\.callbackIndex)
    let edgeCallbacks = [1, 1 + columnFrames / blockSize, 1 + 2 * columnFrames / blockSize]
    let expected = edgeCallbacks.flatMap { [UInt64($0), UInt64($0 + (blockSize <= 128 ? 1 : 0))] }
    #expect(startsByDeck == [0, 1, 0, 1, 0, 1])
    #expect(callbackIndices == expected)
    #expect(events.allSatisfy { $0.threadCPUMicroseconds != nil })
    print("Stutter \(blockSize) frames, queued \(queued), prime thread CPU µs:", events.map {
        [$0.callbackIndex, UInt64($0.threadCPUMicroseconds ?? 0)]
    })
}

@Test(arguments: [false, true], [120.0, 150.0].flatMap { bpm in
    [false, true].flatMap { flux in
        [false, true].flatMap { streamed in
            [false, true].map { retarget in (bpm, flux, streamed, retarget) }
        }
    }
}) @MainActor
func playingStutterKeepsItsAudioWhenSharedTempoChanges(keylock: Bool, timing: (Double, Bool, Bool, Bool)) async throws {
    let (startingBPM, flux, streamed, retarget) = timing
    let sampleRate = 44100.0
    let startingSpeed = startingBPM / 120
    let nextTempo = startingBPM == 120 ? 150.0 : 90.0
    let nextSpeed = nextTempo / 120
    let actual = try SampleTransport(sampleRate: sampleRate)
    let control = try SampleTransport(sampleRate: sampleRate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: sampleRate)
    let sequence = try #require(StutterSequence([12000..<13920, 24000..<25920]))
    let audio = (0..<88200).map { 0.18 + 0.1 * Float(sin(Double($0 / 2) * 0.037)) }
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    if streamed { try audio.withUnsafeBytes { try Data($0).write(to: file) } }
    defer { if streamed { try? FileManager.default.removeItem(at: file) } }
    var firstGeneration: UInt64 = 0
    var firstAsset: PCMAsset?
    for core in [actual, control] {
        core.setBeatLockEnabled(false)
        try core.setMasterBPM(startingBPM)
        try core.setMixer(.crossfader, value: 0)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .b)
        for deck in [DeckID.a, .b] {
            let asset = try streamed
                ? PCMAsset(streamedFile: file, frames: UInt64(audio.count / 2), sampleRate: sampleRate,
                           outputSampleRate: sampleRate)
                : PCMAsset(interleavedStereo: audio, sampleRate: sampleRate)
            let generation = try core.reserveLoad(asset, deck: deck, grid: grid, sourceFrame: 4000,
                                                  synced: true, keylock: keylock, fluxEnabled: deck == .a && flux)
            let target = PCMSourceTarget(position: 4000, speed: 1.25, loopStart: 0, loopEnd: 44100, keylock: keylock)
            let ticket = try await asset.prepareSource(target, generation: generation)
            try core.submitPreparedLoad(generation: generation, preparationTicket: ticket)
            core.processControlsWhileIdle()
            if deck == .a && core === actual {
                firstGeneration = generation
                firstAsset = asset
            }
            try core.play(deck: deck, generation: generation)
        }
        _ = core.renderBusesOffline(frames: 128)
        try core.submit(.performance(.touch, .a, firstGeneration, value: 12000, end: 25920,
                                     enabled: true, quantum: 0, touchRate: 1, stutter: sequence))
        _ = core.renderBusesOffline(frames: 128)
    }
    let before = try #require(actual.snapshot())
    #expect(before.a.sourceFrame == 12000 + 128 * startingSpeed)
    try actual.setMasterBPM(nextTempo)
    var identicalAudio = true
    var identicalPositions = true
    var audibleCue = true
    for _ in 0..<40 {
        let mixed = actual.renderBusesOffline(frames: 128)
        let steady = control.renderBusesOffline(frames: 128)
        let state = try #require(actual.snapshot())
        let reference = try #require(control.snapshot())
        identicalAudio = identicalAudio && mixed.left == steady.left && mixed.right == steady.right
        identicalPositions = identicalPositions && state.a.sourceFrame == reference.a.sourceFrame
        audibleCue = audibleCue && mixed.cueRight.allSatisfy { $0 > 0.01 }
    }
    #expect(identicalAudio)
    #expect(identicalPositions)
    #expect(audibleCue)
    let held = try #require(actual.snapshot())
    #expect(held.a.continuingFrame == before.a.continuingFrame + 5120 * nextSpeed)
    #expect(held.b.sourceFrame == before.b.sourceFrame + 5120 * nextSpeed)

    if retarget {
        let replacement = try #require(StutterSequence([16000..<17440, 29000..<30440]))
        try actual.submit(.performance(.touch, .a, firstGeneration, value: 16000, end: 30440,
                                       enabled: true, quantum: 0, touchRate: 1, stutter: replacement))
        _ = actual.renderBusesOffline(frames: 128)
    }
    let beforeRelease = try #require(actual.snapshot())
    if retarget {
        #expect(beforeRelease.a.sourceFrame == 16000 + 128 * nextSpeed)
    }
    let release = SourceControl.performance(.touch, .a, firstGeneration, value: 0, end: 0, enabled: false, quantum: 0)
    if streamed && !retarget {
        let asset = try #require(firstAsset)
        let targets = release.preparationTargets(snapshot: beforeRelease, deck: .a, frames: asset.frames)
        let ticket = try await asset.prepareSources(targets, generation: firstGeneration)
        try actual.submit(release, preparations: [.init(asset: asset, deck: .a, generation: firstGeneration, ticket: ticket)])
    } else {
        try actual.submit(release)
    }
    _ = actual.renderBusesOffline(frames: 128)
    let released = try #require(actual.snapshot())
    #expect(!released.a.touchActive)
    let resumeFrame = flux ? beforeRelease.a.continuingFrame : beforeRelease.a.sourceFrame
    #expect(released.a.sourceFrame == resumeFrame + 128 * nextSpeed)
    #expect(!actual.streamingSummary().continuityFailed)
}

@Test(
    arguments: [64, 128, 512],
    LiveKeyLockStart.allCases.flatMap { change in
        [(96.0, false, change), (150.0, false, change), (150.0, true, change)]
    }
) @MainActor
func liveRateChangesShareTheKeyLockStartBudget(
    blockSize: Int, scenario: (Double, Bool, LiveKeyLockStart)
) async throws {
    let (bpm, streamed, change) = scenario
    let rate = 44100.0
    let metrics = try AudioCallbackMetrics(sampleRate: rate, traceThreadCPU: true)
    let actual = try SampleTransport(sampleRate: rate, keylockDiagnostics: metrics)
    let control = try SampleTransport(sampleRate: rate)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    let decks: [DeckID] = [.a, .b]
    let frames = Int(2 * rate)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    if streamed { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false) }
    defer { if streamed { try? FileManager.default.removeItem(at: directory) } }
    let sources = try decks.indices.map { channel in
        let samples: [Float] = (0..<(frames * 2)).map { offset in
            guard offset % 2 == channel else { return 0 }
            let frame = Double(offset / 2)
            let envelope = 0.05 + 0.15 * exp(-Double((offset / 2) % 181) / 30)
            return Float(envelope * sin(frame * (channel == 0 ? 0.079 : 0.113)))
        }
        let file = directory.appendingPathComponent(String(channel))
        if streamed { try samples.withUnsafeBytes { try Data($0).write(to: file) } }
        return (samples, file)
    }
    for core in [actual, control] {
        core.setBeatLockEnabled(false)
        try core.setMasterBPM(change.usesSharedTempo ? bpm : 120)
        try core.setMixer(.crossfader, value: 0)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .b)
        if change == .restoreSync {
            let reference = try PCMAsset(interleavedStereo: .init(repeating: 0, count: frames * 2), sampleRate: rate)
            let generation = try core.load(reference, deck: .c, grid: grid, synced: true)
            try core.play(deck: .c, generation: generation)
        }
        for (deck, source) in zip(decks, sources) {
            let asset = try streamed
                ? PCMAsset(streamedFile: source.1, frames: UInt64(frames), sampleRate: rate, outputSampleRate: rate)
                : PCMAsset(interleavedStereo: source.0, sampleRate: rate)
            let generation = try core.reserveLoad(
                asset, deck: deck, grid: grid, sourceFrame: rate / 2, synced: change.startsSynced,
                keylock: core === actual || deck == .a || blockSize > 128)
            let target = PCMSourceTarget(position: rate / 2, speed: max(1, bpm / 120), keylock: true)
            let ticket = try await asset.prepareSource(target, generation: generation)
            try core.submitPreparedLoad(generation: generation, preparationTicket: ticket)
            core.processControlsWhileIdle()
            try core.play(deck: deck, generation: generation)
        }
        for _ in 0..<4 { _ = core.renderBusesOffline(frames: 128) }
        let dry = core.renderBusesOffline(frames: 128)
        #expect(dry.right.allSatisfy { $0 == 0 } && dry.cueLeft.allSatisfy { $0 == 0 })
    }
    let before = try #require(actual.snapshot())
    let controlBefore = try #require(control.snapshot())
    try #require(before.a.phase == .playing && before.b.phase == .playing)
    try change.submit(to: actual, state: before, bpm: bpm)
    try change.submit(to: control, state: controlBefore, bpm: bpm)
    actual.processControlsWhileIdle()
    control.processControlsWhileIdle()
    let accepted = try #require(actual.snapshot())
    let expectedAccepted = try #require(control.snapshot())
    #expect(accepted.masterBeat == before.masterBeat && accepted.outputFrame == before.outputFrame)
    #expect(accepted.a.sourceFrame == expectedAccepted.a.sourceFrame && accepted.b.sourceFrame == expectedAccepted.b.sourceFrame)
    if change != .restoreSync {
        #expect(accepted.a.sourceFrame == before.a.sourceFrame && accepted.b.sourceFrame == before.b.sourceFrame)
    }

    for index in 0..<2 {
        if index == 1 && blockSize <= 128 {
            try control.setKeylock(true, deck: .b, generation: controlBefore.b.generation)
        }
        let began = metrics.begin()
        let buses = actual.renderBusesOffline(frames: blockSize)
        metrics.end(began: began, frames: UInt32(blockSize), sampleTime: Double(index * blockSize), validTime: true)
        let expected = control.renderBusesOffline(frames: blockSize)
        let sameMaster = buses.left == expected.left && buses.right == expected.right
        let sameCue = buses.cueLeft == expected.cueLeft && buses.cueRight == expected.cueRight
        #expect(sameMaster && sameCue)
        #expect(buses.left.contains { abs($0) > 0.01 } && buses.cueRight.contains { abs($0) > 0.01 })
        let state = try #require(actual.snapshot())
        let advance = Double((index + 1) * blockSize) * bpm / 120
        #expect(abs(state.a.sourceFrame - accepted.a.sourceFrame - advance) < 0.000001)
        #expect(abs(state.b.sourceFrame - accepted.b.sourceFrame - advance) < 0.000001)
        #expect(state.a.keylock && state.b.keylock)
        #expect(state.a.synced == change.endsSynced && state.b.synced == change.endsSynced)
    }
    let events = try #require(metrics.summary().keylockPrimeProbe).events
    #expect(events.map(\.deck) == [0, 1])
    #expect(events.map(\.callbackIndex) == (blockSize <= 128 ? [1, 2] : [1, 1]))
    #expect(events.allSatisfy { $0.threadCPUMicroseconds != nil })
    #expect(!actual.streamingSummary().continuityFailed)
    print("\(change), BPM \(bpm), \(blockSize) frames, streamed \(streamed), prime thread CPU µs:", events.map {
        [$0.callbackIndex, UInt64($0.threadCPUMicroseconds ?? 0)]
    })
}
