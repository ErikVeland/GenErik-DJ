import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

@Test func s2MK2NegotiatesFourCalibrationBlocksAndACombinedInputReport() throws {
    var startup = S2MK2AccessoryProtocol.startup()
    let input = Z1AccessoryProtocol.Frame(reportID: 1, payload: .init(repeating: 0, count: 66))
    #expect(try startup.consume(input) == nil)
    #expect(!startup.ready)
    for id in UInt8(0xd0)...0xd3 {
        #expect(
            try startup.consume(.init(reportID: id, payload: .init(repeating: 0, count: 32)))
                == (id == 0xd3 ? 1 : id + 1))
    }
    #expect(!startup.ready)
    #expect(throws: TransportError.invalid) {
        try startup.consume(.init(reportID: 1, payload: .init(repeating: 0, count: 98)))
    }
    #expect(try startup.consume(input) == nil)
    #expect(startup.ready)
}

@Test func s2MK2ReadsBothDecksAndCalibratesTheMixer() {
    var controls = S2MK2Controls()
    for id in UInt8(0xd0)...0xd3 {
        var block = [UInt8](repeating: 0xff, count: 32)
        if id == 0xd3 { block.replaceSubrange(28..<32, with: [0x00, 0x02, 0x00, 0x0a]) }
        controls.addCalibration(.init(reportID: id, payload: block))
    }
    var bytes = [UInt8](repeating: 0, count: 66)
    bytes.replaceSubrange(20..<66, with: Array(repeating: 0xff, count: 46))
    bytes[20] = 0
    bytes[21] = 6
    bytes[10] = 1
    #expect(controls.consume(bytes) == [.pot(.crossfader, .a, 0.5)])
    bytes[10] = 0
    _ = controls.consume(bytes)
    bytes[8] = 4
    bytes[10] = 1
    bytes[11] = 8
    bytes[16] = 0x21
    let events = controls.consume(bytes)
    #expect(events.contains(.action(.playA, .a, 1)))
    #expect(events.contains(.action(.syncB, .b, 1)))
    #expect(events.contains(.native(.browser(.load(.a)))))
    #expect(events.contains(.native(.move(.a, 1, shifted: false))))
    #expect(events.contains(.native(.loopSize(.a, 2, shifted: false))))
    #expect(controls.consume(bytes).isEmpty)
}

@Test func s2MK2TempoFadersUseCalibratedRelativeMotion() {
    var controls = S2MK2Controls()
    var calibration = [UInt8](repeating: 0xff, count: 128)
    func write(_ value: Int, to bytes: inout [UInt8], at offset: Int) {
        bytes[offset] = UInt8(truncatingIfNeeded: value)
        bytes[offset + 1] = UInt8(value >> 8)
    }
    for (offset, value) in [(108, 200), (110, 3800), (112, 300), (114, 3700)] {
        write(value, to: &calibration, at: offset)
    }
    for index in 0..<4 {
        controls.addCalibration(.init(
            reportID: UInt8(0xd0 + index), payload: Array(calibration[index * 32..<(index + 1) * 32])))
    }
    var report = [UInt8](repeating: 0, count: 66)
    func move(_ left: Int, _ right: Int) -> [S4MK2Event] {
        write(left, to: &report, at: 22)
        write(right, to: &report, at: 24)
        return controls.consume(report).filter {
            switch $0 {
            case .tempoDelta, .pot(.tempoA, _, _), .pot(.tempoB, _, _): true
            default: false
            }
        }
    }
    #expect(move(0, 0).isEmpty)
    #expect(move(216, 316).isEmpty)
    #expect(move(2000, 2000) == [.tempoDelta(.a, -8), .tempoDelta(.b, -8)])
    #expect(move(2001, 2001).isEmpty)
    #expect(move(2002, 2002).count == 2)
    #expect(move(2000, 2000).count == 2)
    #expect(move(3800, 3700) == [.tempoDelta(.a, -8), .tempoDelta(.b, -8)])
    #expect(move(4095, 4095).isEmpty)
    #expect(move(2000, 316) == [.tempoDelta(.a, 8), .tempoDelta(.b, 16)])
}

@Test(arguments: [false, true], DeckID.primary)
func s2MK2ScratchUsesHardwareTimingAndFiveMovingSamples(alternate: Bool, deck: DeckID) {
    var controls = S2MK2Controls()
    var report = [UInt8](repeating: 0, count: 66)
    let epoch = ContinuousClock.now
    let offset = deck.leftSide ? 0 : 4
    let touch: ControllerAction = deck.leftSide ? .jogTouchA : .jogTouchB
    report[15] = alternate ? 0x80 : 0
    func send(_ position: Int, _ timestamp: Int, _ ms: Int, touched: Bool = true) -> [S4MK2Event] {
        report[9] = touched ? (deck.leftSide ? 1 : 2) : 0
        let word = (timestamp << 10) | position
        for byte in 0..<4 { report[offset + byte] = UInt8(truncatingIfNeeded: word >> (byte * 8)) }
        return controls.consume(report, now: epoch + .milliseconds(ms)).filter {
            switch $0 {
            case .scratchRate, .scratchRelease, .action(.jogTouchA, _, _), .action(.jogTouchB, _, _),
                .action(.wheelJogA, _, _), .action(.wheelJogB, _, _): true
            default: false
            }
        }
    }
    let scale = (alternate ? 96_000.0 : 88_200.0) / 555
    func expectRate(_ input: [S4MK2Event], _ rate: Double, encoderPosition: Int64) {
        #expect(input.count == 1)
        guard case .scratchRate(let actualDeck, let actualRate, coasting: false, encoderPosition: let count) = input.first else {
            Issue.record("Expected a scratch rate")
            return
        }
        #expect(actualDeck == deck)
        #expect(count == encoderPosition)
        #expect(abs(actualRate - rate * scale) < 1e-9)
    }
    let start = 0x3fff00
    #expect(send(1020, start, 0, touched: false).isEmpty)
    #expect(send(1020, start, 1) == [.action(touch, deck, 1)])
    expectRate(send(1022, 744, 2), 2 / 1000, encoderPosition: 2)
    #expect(send(1022, 1244, 3).isEmpty)
    expectRate(send(1, 1744, 4), (2.0 + 3) / 2000, encoderPosition: 5)
    expectRate(send(1022, 2744, 5), (2.0 + 3 - 3) / 3000, encoderPosition: 2)
    expectRate(send(1019, 3744, 6), (2.0 + 3 - 3 - 3) / 4000, encoderPosition: -1)
    expectRate(send(0, 4744, 7), (2.0 + 3 - 3 - 3 + 5) / 5000, encoderPosition: 4)
    expectRate(send(1, 5744, 8), (3.0 - 3 - 3 + 5 + 1) / 5000, encoderPosition: 5)
    expectRate(send(3, 6744, 38), 2 / 5000, encoderPosition: 7)
    let release = send(5, 7744, 39, touched: false)
    expectRate(Array(release.prefix(1)), 4 / 5000, encoderPosition: 9)
    guard case .scratchRelease(let releasedDeck, let releasedRate, encoderPosition: 9) = release.last else {
        Issue.record("Expected a scheduled scratch release")
        return
    }
    #expect(releasedDeck == deck)
    #expect(abs(releasedRate - 4 / 5000 * scale) < 1e-9)
    #expect(send(5, 7744, 40) == [.action(touch, deck, 1)])
    expectRate(send(7, 8744, 41), 2 / 1000, encoderPosition: 2)
    expectRate(send(8, 8744, 42), 2 / 1000, encoderPosition: 3)
}

@Test(arguments: DeckID.primary, [-1, 1])
func s2MK2FastLiftExtendsScratchUntilTheLastMotionDeadline(deck: DeckID, direction: Int) {
    var controls = S2MK2Controls()
    var report = [UInt8](repeating: 0, count: 66)
    let now = ContinuousClock.now
    let offset = deck.leftSide ? 0 : 4
    let touch: ControllerAction = deck.leftSide ? .jogTouchA : .jogTouchB
    let rim: ControllerAction = deck.leftSide ? .wheelJogA : .wheelJogB
    func send(_ position: Int, _ timestamp: Int, _ ms: Int, held: Bool) -> [S4MK2Event] {
        report[9] = held ? (deck.leftSide ? 1 : 2) : 0
        let word = (timestamp << 10) | (position & 1023)
        for byte in 0..<4 { report[offset + byte] = UInt8(truncatingIfNeeded: word >> (byte * 8)) }
        return controls.consume(report, now: now + .milliseconds(ms))
    }
    _ = send(0, 1000, 0, held: false)
    #expect(send(0, 1000, 1, held: true) == [.action(touch, deck, 1)])
    for index in 1...4 { _ = send(direction * 40 * index, 1000 + 1000 * index, index + 1, held: true) }
    let lift = send(direction * 200, 6000, 6, held: false)
    #expect(lift.count == 2)
    #expect(lift.last == .scratchLift(deck))
    let reverse = send(direction * 140, 7000, 20, held: false)
    guard case .scratchRate(deck, let rate, coasting: true, encoderPosition: let position) = reverse.first else {
        Issue.record("Expected post-lift platter motion")
        return
    }
    #expect(abs(rate - Double(direction) * 88_200 * 20 / 555_000) < 1e-9)
    #expect(position == Int64(direction * 140))
    #expect(send(direction * 140, 7500, 49, held: false).isEmpty)
    #expect(send(direction * 141, 8000, 50, held: false) ==
        [.scratchEnd(deck), .action(rim, deck, 0.5 + Double(direction) / 32)])
}

@Test(arguments: [false, true]) @MainActor
func s2MK2ScratchSourceRateIsIndependentOfDeckTempo(synced: Bool) async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "scratch-rate-fixture", configurationID: "fixture", contentSHA256: try AudioAnalyzer.sha256(url: source),
        sampleRate: 44_100, frameCount: 705_600, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Scratch fixture", mediaFilename: "source.wav", analysis: analysis)
    try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent(track.mediaFilename))
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()

    try model.playback.setSync(synced, deck: .a)
    if synced {
        try model.playback.setMasterBPM(150)
    } else {
        try model.playback.setFreeRate(1.25, deck: .a)
    }
    try model.playback.play(.a)
    _ = model.playback.core.renderOffline(frames: 4096)
    model.refreshPlayback()
    #expect(abs(try #require(model.playbackSnapshot).a.speed - 1.25) < 1e-9)
    func scratchEntry(from position: Double, rate: Double) -> Double {
        let whole = position.rounded(.towardZero)
        let phase = Float(position - whole)
        let step = Float(rate * track.analysis.sampleRate / model.playback.core.sampleRate)
        return whole + Double((0..<128).reduce(phase) { cursor, _ in cursor + step })
    }
    let beforePress = try #require(model.playbackSnapshot).a.sourceFrame
    #expect(model.handleS2MK2Scratch(.action(.jogTouchA, .a, 1), now: .now))
    let pressed = try #require(model.playback.core.snapshot()).a
    #expect(pressed.touchActive && pressed.touchWasPlaying)
    let framesPerTick = 44_100.0 / 8192
    let pressEntry = ((beforePress / framesPerTick).rounded() * framesPerTick).rounded() - 255
    #expect(pressed.sourceFrame == max(0, pressEntry))
    for rate in [0.5, -0.5] {
        model.applyControllerScratchRate(rate, deck: .a)
        let before = try #require(model.playback.core.snapshot()).a
        _ = model.playback.core.renderOffline(frames: 128)
        let after = try #require(model.playback.core.snapshot()).a
        #expect(after.touchActive)
        #expect(abs(after.sourceFrame - scratchEntry(from: before.sourceFrame, rate: max(0, rate))) < 1e-8)
        model.refreshPlayback()
    }
    let moving = try #require(model.playback.core.snapshot()).a
    model.armS2MK2ScratchIdle(.a, deadline: .now + S2MK2Controls.scratchIdle, generation: moving.generation)
    await model.s2MK2ScratchTasks[.a]?.value
    _ = model.playback.core.renderOffline(frames: 128)
    let idle = try #require(model.playback.core.snapshot()).a
    #expect(idle.touchActive)
    #expect(idle.sourceFrame == moving.sourceFrame)
    model.finishControllerJogTouch(.a)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.synced == synced)

    if synced {
        _ = model.playback.core.renderOffline(frames: 16_000)
        model.refreshPlayback()
    }
    let now = ContinuousClock.now
    #expect(model.handleS2MK2Scratch(.action(.jogTouchA, .a, 1), now: now))
    #expect(model.handleS2MK2Scratch(.scratchRate(.a, 3.5, coasting: false), now: now))
    #expect(model.handleS2MK2Scratch(.scratchLift(.a), now: now))
    #expect(model.s2MK2Coasting.contains(.a))
    #expect(model.handleS2MK2Scratch(.scratchRate(.a, 1.5, coasting: true), now: now))
    let coasting = try #require(model.playback.core.snapshot()).a
    _ = model.playback.core.renderOffline(frames: 128)
    let later = try #require(model.playback.core.snapshot()).a
    #expect(later.touchActive)
    let sourceFrames = 128 * track.analysis.sampleRate / model.playback.core.sampleRate
    #expect(abs(later.sourceFrame - scratchEntry(from: coasting.sourceFrame, rate: 1.5)) < 1e-8)
    model.refreshPlayback()
    if !synced {
        try model.playback.setKeylock(false, deck: .a)
        model.perform(.flux, deck: .a)
    }
    let beforeLift = try #require(model.playback.core.snapshot())
    #expect(model.handleS2MK2Scratch(.scratchRate(.a, -1, coasting: true), now: now))
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: later.generation, outgoingRate: -1, snapshot: beforeLift)
    guard case .controllerScratchResume(_, _, let resumeFrame?, _, let deadline, let resumeSynced, _) = release else {
        Issue.record("Expected a scheduled scratch release")
        return
    }
    #expect(resumeSynced == synced)
    if deadline > beforeLift.outputFrame {
        #expect(model.playbackSnapshot?.a.touchActive == true)
        _ = model.playback.core.renderOffline(frames: Int(deadline - beforeLift.outputFrame))
        #expect(model.playback.core.snapshot()?.a.touchActive == true)
        _ = model.playback.core.renderOffline(frames: 1)
        model.refreshPlayback()
    }
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.phase == .playing)
    #expect(!model.s2MK2Coasting.contains(.a))
    #expect(model.s2MK2ScratchTasks[.a] == nil)
    _ = model.handleS2MK2Scratch(.scratchRate(.a, 0.5, coasting: true), now: now)
    let released = try #require(model.playback.core.snapshot()).a
    let firstSample = deadline > beforeLift.outputFrame
        ? 1.25 * track.analysis.sampleRate / model.playback.core.sampleRate : 0
    #expect(abs(released.sourceFrame - resumeFrame - firstSample) < 1e-8)
    if !synced {
        #expect(released.fluxEnabled)
        let report = try #require(beforeLift.a.scratchReportFrame)
        let projected = (report + 512) / framesPerTick
        let cue = (projected.rounded() * framesPerTick).rounded()
        #expect(abs(released.sourceFrame - (cue - 204) - firstSample) < 1e-8)
    }
    _ = model.playback.core.renderOffline(frames: 128)
    let resumed = try #require(model.playback.core.snapshot()).a
    #expect(abs(resumed.sourceFrame - released.sourceFrame - 1.25 * sourceFrames) < 1e-8)
    model.refreshPlayback()

    model.applyController(.jogTouchA, value: 1)
    let restart = ContinuousClock.now
    _ = model.handleS2MK2Scratch(.scratchRate(.a, -3.5, coasting: false), now: restart)
    _ = model.handleS2MK2Scratch(.scratchLift(.a), now: restart)
    #expect(model.handleS2MK2Scratch(.action(.jogTouchA, .a, 1), now: restart))
    #expect(!model.s2MK2Coasting.contains(.a))
    #expect(model.playbackSnapshot?.a.touchActive == true)
    #expect(model.handleS2MK2Scratch(.scratchEnd(.a), now: restart))
    #expect(model.playbackSnapshot?.a.touchActive == true)
    _ = model.handleS2MK2Scratch(.scratchLift(.a), now: restart)
    model.pressPlay(deck: .a, vinylStop: false)
    _ = model.handleS2MK2Scratch(.scratchRate(.a, -2, coasting: true), now: restart)
    #expect(model.playbackSnapshot?.a.phase == .paused)
    #expect(model.playbackSnapshot?.a.touchActive == false)

    model.applyController(.jogTouchA, value: 1)
    let beforeWaveform = ContinuousClock.now
    _ = model.handleS2MK2Scratch(.scratchRate(.a, 3.5, coasting: false), now: beforeWaveform)
    _ = model.handleS2MK2Scratch(.scratchLift(.a), now: beforeWaveform)
    #expect(model.s2MK2Coasting.contains(.a))
    _ = model.handleS2MK2Scratch(.scratchRate(.a, 0.5, coasting: true), now: beforeWaveform)
    #expect(model.s2MK2Coasting.contains(.a))
    #expect(model.playbackSnapshot?.a.touchWasPlaying == false)
    let position = try #require(model.playbackSnapshot).a.sourceFrame
    model.perform(.touch, deck: .a, value: position, touchRate: 0)
    #expect(!model.s2MK2Coasting.contains(.a))
    _ = model.handleS2MK2Scratch(.scratchEnd(.a), now: beforeWaveform)
    #expect(model.playbackSnapshot?.a.touchActive == true)
    model.perform(.touch, deck: .a, enabled: false)
    if !synced {
        try model.playback.setFreeRate(1, deck: .a)
        try model.playback.play(.a)
        for rate in [0.0, -0.5, 1.5] {
            _ = model.playback.core.renderOffline(frames: 1024)
            try model.playback.perform(.jump, deck: .a, value: 0)
            model.refreshPlayback()
            #expect(model.handleS2MK2Scratch(.action(.jogTouchA, .a, 1), now: .now))
            let pressed = try #require(model.playback.core.snapshot())
            #expect(pressed.a.sourceFrame == 0)
            #expect(pressed.a.touchActive && pressed.a.touchWasPlaying)
            let release = SourceControl.releaseControllerScratch(
                deck: .a, generation: pressed.a.generation, outgoingRate: rate, snapshot: pressed, encoderPosition: 0)
            guard case .controllerScratchResume(_, _, let entry?, _, let deadline, false, _) = release else {
                Issue.record("Expected a scheduled lift from the file start")
                return
            }
            let delay = Int(deadline - pressed.outputFrame)
            #expect(delay > 0)
            #expect(model.handleS2MK2Scratch(.scratchRelease(.a, rate, encoderPosition: 0), now: .now))
            #expect(model.playback.core.snapshot()?.a.touchActive == true)
            _ = model.playback.core.renderOffline(frames: delay)
            #expect(model.playback.core.snapshot()?.a.touchActive == true)
            _ = model.playback.core.renderOffline(frames: 1)
            let resumed = try #require(model.playback.core.snapshot()).a
            #expect(!resumed.touchActive)
            #expect(resumed.phase == .playing)
            #expect(abs(resumed.sourceFrame - entry - track.analysis.sampleRate / model.playback.core.sampleRate) < 1e-8)
        }
        _ = model.playback.core.renderOffline(frames: 1024)
        try model.playback.perform(.jump, deck: .a, value: 0)
        model.refreshPlayback()
        #expect(model.handleS2MK2Scratch(.action(.jogTouchA, .a, 1), now: .now))
        model.applyControllerScratchRate(-0.5, deck: .a)
        let outputRate = model.playback.core.sampleRate
        let segmentFrames = Int((128 * outputRate / 44_100).rounded())
        let sourceStep = track.analysis.sampleRate / outputRate
        for _ in 0..<2 { _ = model.playback.core.renderOffline(frames: segmentFrames) }
        let reverse = try #require(model.playback.core.snapshot())
        #expect(reverse.a.sourceFrame == 0)
        #expect(reverse.a.scratchReportFrame == -272)
        let release = SourceControl.releaseControllerScratch(
            deck: .a, generation: reverse.a.generation, outgoingRate: -0.5, snapshot: reverse, encoderPosition: 0)
        guard case .controllerScratchResume(_, _, let entry?, _, let deadline, false, _) = release else {
            Issue.record("Expected a scheduled lift from the signed scratch report")
            return
        }
        #expect(entry == -13)
        #expect(model.handleS2MK2Scratch(.scratchRelease(.a, -0.5, encoderPosition: 0), now: .now))
        _ = model.playback.core.renderOffline(frames: Int(deadline - reverse.outputFrame))
        _ = model.playback.core.renderOffline(frames: segmentFrames)
        #expect(model.playback.core.snapshot()?.a.touchActive == false)
        #expect(model.playback.core.snapshot()?.a.sourceFrame == 0)
        _ = model.playback.core.renderOffline(frames: 1)
        let resumed = try #require(model.playback.core.snapshot()).a
        #expect(abs(resumed.sourceFrame - (Double(segmentFrames + 1) * sourceStep + entry)) < 1e-8)
    }
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true]) @MainActor
func mk2TempoMovementAccumulatesAfterAPlayingHotcue(synced: Bool, s4: Bool) async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent("source.wav"))
    let digest = try AudioAnalyzer.sha256(url: source)
    let playback = try PlaybackController(offline: true)
    defer { playback.stopAudio() }
    let fixtureDecks: [(DeckID, Double)] = [(.a, 120), (.b, 128)]
    for (deck, bpm) in fixtureDecks {
        let analysis = AudioAnalysis(
            implementation: "relative-tempo-fixture", configurationID: "fixture", contentSHA256: digest,
            sampleRate: 44100, frameCount: 705600, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
            bpm: bpm, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        let track = try Track(title: "Fader fixture", mediaFilename: "source.wav", analysis: analysis)
        try await playback.load(track: track, store: store, deck: deck)
    }
    try playback.setSync(synced, deck: .a)
    try playback.setSync(true, deck: .b)
    try playback.setMasterBPM(150)
    if !synced { try playback.setFreeRate(1.25, deck: .a) }
    try playback.play(.a)
    _ = playback.core.renderOffline(frames: 512)
    try playback.jumpToPlayingHotcue(88_200, deck: .a)

    for _ in 0..<127 { try playback.core.setMixer(.master, value: 0.5) }
    #expect(throws: TransportError.queueFull) { try playback.core.setMixer(.master, value: 0.5) }
    let movements: [Double]
    if s4 {
        var controls = S4MK2Controls()
        var report = [UInt8](repeating: 0, count: 98)
        movements = [0, 788, 1040].flatMap { raw -> [Double] in
            report[28] = UInt8(truncatingIfNeeded: raw)
            report[29] = UInt8(raw >> 8)
            return controls.consume(report).compactMap { event in
                if case .tempoDelta(.a, let delta) = event { return delta }
                return nil
            }
        }
    } else {
        movements = [-3, -1]
    }
    #expect(movements.count == 2)
    #expect(abs(movements.reduce(0, +) + 4) < 0.002)
    for movement in movements { try playback.adjustTempo(by: movement, deck: .a) }
    let expectedRate = 1.25 + movements.reduce(0, +) / 100
    let final = try #require(playback.core.snapshot())
    #expect(final.a.phase == .playing)
    #expect(abs(final.a.speed - expectedRate) < 1e-9)
    #expect(abs(final.masterBPM - (synced ? 120 * expectedRate : 150)) < 1e-9)
    #expect(abs(final.b.speed - final.masterBPM / 128) < 1e-9)
}

@Test func s2MK2ShiftedTransportAndJogReleaseDoNotLeakUnshiftedActions() {
    var controls = S2MK2Controls()
    var bytes = [UInt8](repeating: 0, count: 66)
    _ = controls.consume(bytes)
    bytes[10] = 9
    #expect(controls.consume(bytes) == [.action(.keylockA, .a, 1)])
    bytes[10] = 0
    bytes[9] = 2
    #expect(controls.consume(bytes) == [.action(.jogTouchB, .b, 1)])
    bytes[4] = 1
    bytes[9] = 0
    #expect(controls.consume(bytes) == [
        .scratchRate(.b, 0, coasting: false, encoderPosition: 1),
        .scratchRelease(.b, 0, encoderPosition: 1),
    ])
}

@Test func s2MK2SendsBlueAndAmberToPadFourAndRestoresItsCueColor() throws {
    let core = try SampleTransport(sampleRate: 48_000)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.25, count: 96_000), sampleRate: 48_000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let generation = try core.load(asset, deck: .a, grid: grid)
    let initial = try #require(core.snapshot())
    var feedback = S4MK2Lights.Feedback()
    let idle = S2MK2Lights.report(
        snapshot: initial, controls: .init(), feedback: feedback, cueKinds: [.a: [2: .grid, 3: .loop]])
    #expect(Array(idle[44...46]) == [48, 48, 48])
    #expect(Array(idle[47...49]) == [0, 48, 0])
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 256)
    let snapshot = try #require(core.snapshot())
    feedback.frames[.a] = 48_000 * 60
    let blue = S2MK2Lights.report(snapshot: snapshot, controls: .init(), feedback: feedback)
    #expect(blue[47] == 0 && blue[48] == 0 && blue[49] > 80)
    #expect(Array(blue[59...61]) == [0, 0, 0])
    feedback.frames[.a] = 48_000
    let amber = S2MK2Lights.report(snapshot: snapshot, controls: .init(), feedback: feedback)
    #expect(amber[47] > amber[48] && amber[48] > 0 && amber[49] == 0)
    let framed = try S2MK2AccessoryProtocol.feedback(amber)
    #expect(framed.count == 75)
    #expect(Array(framed.prefix(6)) == [0xb3, 0xc3, 0, 70, 0, 0x83])
}

@Test @MainActor func s2MK2SelectsSplitAudioAndRestoresTheSavedRouteOnDisconnect() throws {
    let controller = try PlaybackController(offline: true)
    controller.updateOutputDevice([.init(name: "Traktor Kontrol S2 MK2", wired: true)])
    #expect(controller.automaticOutputDevice == "S2 Mk2")
    #expect(controller.outputRoute == .masterAndHeadphones)
    try controller.setOutputRoute(.stereoMaster)
    #expect(controller.outputRoute == .masterAndHeadphones)
    controller.updateOutputDevice([])
    #expect(controller.outputRoute == .stereoMaster)
}

@Test func s2MK2RoutesGridPadsAndBothEffectsSections() {
    var controls = S2MK2Controls()
    var bytes: [UInt8] = .init(repeating: 0, count: 66)
    _ = controls.consume(bytes)
    bytes[10] = 0x0c
    #expect(controls.consume(bytes) == [.gridToggle(.a)])
    bytes[10] = 0x20
    bytes[12] = 0x0c
    bytes[13] = 0x88
    let events = controls.consume(bytes)
    #expect(events.contains(.gridDownbeat(.a, 2)))
    #expect(events.contains(.fxAssign(0, .a)))
    #expect(events.contains(.fxEnable(0, 0)))
    #expect(events.contains(.fxEnable(1, nil)))
    #expect(events.contains(.fxEnable(1, 2)))
    #expect(!events.contains(.pad(.a, 2, held: true, shifted: false)))
}

@Test func s2MK2SliceBankSpansTheEntireLoopWithFourPads() throws {
    let timing = BeatTiming(fixed: try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000))
    let bank = try #require(
        S4MK2SliceBank(
            timing: timing, origin: 0, beats: 4, frames: 240_000, looping: true, count: 4))
    #expect(bank.range(slot: 3) == 72_000..<96_000)
    #expect(bank.range(slot: 4) == nil)
    #expect(bank.moved(groups: 1)?.range(slot: 0) == 96_000..<120_000)
}

@Test func s2MK2MicEngageTogglesOnlyOnTheDocumentedPressEdge() {
    var controls = S2MK2Controls()
    var bytes: [UInt8] = .init(repeating: 0, count: 66)
    func micEvents() -> [S4MK2Event] { controls.consume(bytes).filter { $0 == .native(.mic) } }

    bytes[9] = 0x08
    #expect(micEvents().isEmpty)
    bytes[9] = 0
    #expect(micEvents().isEmpty)
    bytes[9] = 0x04
    #expect(micEvents().isEmpty)
    bytes[9] = 0x08
    #expect(micEvents() == [.native(.mic)])
    #expect(micEvents().isEmpty)
    bytes[9] = 0
    #expect(micEvents().isEmpty)
    bytes[9] = 0x08
    #expect(micEvents() == [.native(.mic)])
}
