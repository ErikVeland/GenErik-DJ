import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

@Test(arguments: [false, true], [-1, 1])
func s4MK2StripeWheelSkipsTheCoastEndTick(right: Bool, direction: Int) {
    let deck: DeckID = right ? .b : .a
    let offset = right ? 4 : 0
    let start = ContinuousClock.now
    for alternate in [false, true] {
        for idle in [0, 29, 30] {
            var controls = S4MK2Controls()
            var report = [UInt8](repeating: 0, count: 98)
            report[19] = alternate ? 0x80 : 0
            var now = start
            func turn(_ position: Int, at timestamp: Int, held: Bool) -> [S4MK2Event] {
                let wheel = (400 + direction * position) & 1023 | timestamp << 10
                for byte in 0..<4 { report[offset + byte] = UInt8(truncatingIfNeeded: wheel >> (byte * 8)) }
                report[16] = held ? (right ? 2 : 1) : 0
                return controls.consume(report, navigatingStripeDecks: [deck], now: now).filter {
                    if case .stripeMove = $0 { return true }
                    return false
                }
            }
            _ = turn(0, at: 0, held: false)
            _ = turn(0, at: 0, held: true)
            for step in 1...5 {
                let held = turn(40 * step, at: 100 * step, held: true)
                #expect(held == [.stripeMove(deck, ticks: direction * 40, platterHeld: true)])
            }
            #expect(turn(200, at: 500, held: false).isEmpty)
            now = start.advanced(by: .milliseconds(idle))
            let released = S4MK2Event.stripeMove(deck, ticks: direction, platterHeld: false)
            for step in 1...4 {
                #expect(turn(200 + step, at: 500 + 1000 * step, held: false) == [released])
            }
            #expect(turn(205, at: 5500, held: false) == (idle == 30 ? [released] : []))
            #expect(turn(206, at: 6500, held: false) == [released])
        }
    }
}

@Test(arguments: [false, true])
func s4MK2StripeWheelUsesTheContactFromBeforeTheReport(right: Bool) {
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    let deck: DeckID = right ? .b : .a
    let offset = right ? 4 : 0
    let transport = right ? 11 : 12
    let touch: UInt8 = right ? 2 : 1
    let now = ContinuousClock.now
    var timestamp = 0
    func input(_ position: Int, contact: Bool, buttons: UInt8 = 0, navigating: Bool) -> [S4MK2Event] {
        let wheel = position | timestamp << 10
        timestamp += 1000
        for byte in 0..<4 { report[offset + byte] = UInt8(truncatingIfNeeded: wheel >> (byte * 8)) }
        report[16] = contact ? touch : 0
        report[transport] = buttons
        return controls.consume(report, navigatingStripeDecks: navigating ? [deck] : [], now: now) { $0 == deck }
    }
    func navigationEvents(_ events: [S4MK2Event]) -> [S4MK2Event] {
        events.filter {
            switch $0 {
            case .stripeBegin, .stripeMove, .action(.playA, _, _), .action(.playB, _, _): true
            default: false
            }
        }
    }
    _ = input(1022, contact: false, navigating: false)
    #expect(navigationEvents(input(1023, contact: true, buttons: 8, navigating: false)) == [.stripeBegin(deck)])
    #expect(navigationEvents(input(0, contact: true, buttons: 8, navigating: true))
        == [.stripeMove(deck, ticks: 1, platterHeld: true)])
    #expect(navigationEvents(input(1, contact: false, navigating: true))
        == [.stripeMove(deck, ticks: 1, platterHeld: true)])
    #expect(navigationEvents(input(513, contact: false, navigating: true))
        == [.stripeMove(deck, ticks: 512, platterHeld: false)])
    #expect(navigationEvents(input(1, contact: false, navigating: true))
        == [.stripeMove(deck, ticks: -512, platterHeld: false)])
    timestamp += 1000
    #expect(navigationEvents(input(1023, contact: false, buttons: 1, navigating: true))
        == [.stripeMove(deck, ticks: -2, platterHeld: false), .action(right ? .playB : .playA, deck, 1)])
}

@Test func s4MK2PlayLampLightsBeforeQueuedPlaybackStarts() throws {
    let core = try SampleTransport(sampleRate: 48_000)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.25, count: 480_000), sampleRate: 48_000)
    let reference = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let incoming = try BeatGrid(bpm: 128, anchorFrame: 0, sampleRate: 48_000)
    let a = try core.load(asset, deck: .a, grid: reference)
    let b = try core.load(asset, deck: .b, grid: incoming, sourceFrame: 1234.5)
    core.processControlsWhileIdle()
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 36_000)
    let controls = S4MK2Controls()
    let ready = try #require(core.snapshot())
    #expect(S4MK2Lights.report(snapshot: ready, controls: controls, feedback: .init())[92] == 6)

    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    let queued = try #require(core.snapshot())
    try #require(queued.b.phase == .queued)
    #expect(!queued.b.permitsS4GridWrite)
    #expect(S4MK2Lights.report(snapshot: queued, controls: controls, feedback: .init())[92] == 127)

    _ = core.renderOffline(frames: 64_000)
    let playing = try #require(core.snapshot())
    try #require(playing.b.phase == .playing)
    #expect(playing.b.permitsS4GridWrite)
    #expect(S4MK2Lights.report(snapshot: playing, controls: controls, feedback: .init())[92] == 127)
}

@Test(arguments: [0, 12_000, 24_000])
func s4MK2ShiftedPlatterCueUsesTheArchivedClock(loopLength: Int) throws {
    let core = try SampleTransport(sampleRate: 48_000)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.25, count: 192_000), sampleRate: 48_000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let loop: Range<Double>? = loopLength == 0 ? nil : 0..<Double(loopLength)
    let generation = try core.reserveLoad(asset, deck: .a, grid: grid, synced: false, loop: loop)
    try core.submitPreparedLoad(generation: generation)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 4096)
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    _ = controls.consume(report)
    let playing = try #require(core.snapshot())
    try core.perform(.touch, deck: .a, generation: generation, value: playing.a.sourceFrame, touchRate: 0)
    report[12] = 8
    report[16] = 1
    _ = controls.consume(report)
    report[12] = 0
    _ = controls.consume(report)
    _ = core.renderOffline(frames: 256)
    let early = try #require(core.snapshot())
    try #require(early.a.touchActive && early.a.touchWasPlaying && early.masterBeat < 0.5)
    try #require(early.a.loopEnabled == (loop != nil))
    let feedback = S4MK2Lights.Feedback(stripeNavigation: [.a])
    #expect(S4MK2Lights.report(snapshot: early, controls: controls, feedback: .init())[83] == 6)
    var lights = S4MK2Lights.report(snapshot: early, controls: controls, feedback: feedback)
    #expect(Array(lights[83...84]) == [54, 127])
    #expect(lights[91] == 6)

    _ = core.renderOffline(frames: 16_000)
    let late = try #require(core.snapshot())
    try #require(late.masterBeat > 0.5 && late.masterBeat < 1)
    try #require(late.a.loopEnabled == (loop != nil))
    try #require(grid.beat(atFrame: late.a.sourceFrame) < 0.5)
    lights = S4MK2Lights.report(snapshot: late, controls: controls, feedback: feedback)
    let lateCue: UInt8 = loopLength == 12_000 ? 6 : 54
    #expect(Array(lights[83...84]) == [lateCue, 127])

    report[12] = 2
    _ = controls.consume(report)
    lights = S4MK2Lights.report(snapshot: late, controls: controls, feedback: feedback)
    #expect(lights[83] == 127)
    report[12] = 0
    report[16] = 0
    _ = controls.consume(report)
    lights = S4MK2Lights.report(snapshot: early, controls: controls, feedback: feedback)
    #expect(lights[83] == 54)
    lights = S4MK2Lights.report(snapshot: early, controls: controls, feedback: .init())
    #expect(lights[83] == 6)
}

@Test(arguments: [false, true], [false, true])
func s4MK2ShiftPlayTogglesKeyLockOnTheSelectedLayer(left: Bool, outer: Bool) {
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    let own = left ? 12 : 11
    let peer = left ? 11 : 12
    let deck: DeckID = left ? (outer ? .c : .a) : (outer ? .d : .b)
    let play = S4MK2Event.action(left ? .playA : .playB, deck, 1)
    let keyLock = S4MK2Event.action(left ? .keylockA : .keylockB, deck, 1)
    func transportEvents() -> [S4MK2Event] {
        controls.consume(report).filter {
            switch $0 {
            case .action(.playA, _, _), .action(.playB, _, _),
                .action(.keylockA, _, _), .action(.keylockB, _, _), .cueLatch:
                true
            default:
                false
            }
        }
    }
    _ = transportEvents()
    if outer {
        report[left ? 14 : 9] = 0x20
        _ = transportEvents()
    }
    report[peer] = 8
    report[own] = 1
    #expect(transportEvents() == [play])
    report[own] = 0
    #expect(transportEvents().isEmpty)

    report[own] = 9
    #expect(transportEvents() == [play])
    report[own] = 8
    #expect(transportEvents().isEmpty)
    report[own] = 1
    #expect(transportEvents() == [keyLock])
    report[own] = 0
    #expect(transportEvents().isEmpty)

    report[own] = 2
    _ = transportEvents()
    report[own] = 3
    #expect(transportEvents() == [.cueLatch(deck)])
    report[own] = 10
    #expect(transportEvents().isEmpty)
    report[own] = 11
    #expect(transportEvents() == [keyLock])
    #expect(transportEvents().isEmpty)
    report[own] = 2
    #expect(transportEvents().isEmpty)
}

@Test(arguments: [false, true], [(false, false), (false, true), (true, false), (true, true)])
func s4MK2ShiftSyncUsesThePreviousReportDuringStripePreview(left: Bool, shifts: (Bool, Bool)) {
    let (previousShift, currentShift) = shifts
    let deck: DeckID = left ? .a : .b
    let offset = left ? 12 : 11
    var report = [UInt8](repeating: 0, count: 98)
    var controls = S4MK2Controls()
    report[offset] = previousShift ? 8 : 0
    _ = controls.consume(report, navigatingStripeDecks: [deck])

    func syncEvents() -> [S4MK2Event] {
        controls.consume(report, navigatingStripeDecks: [deck]).filter {
            switch $0 {
            case .action(.syncA, _, _), .action(.syncB, _, _), .gridToggle, .native(.gridEnd): true
            default: false
            }
        }
    }

    report[offset] = currentShift ? 12 : 4
    let expected: S4MK2Event = previousShift ? .gridToggle(deck) : .action(left ? .syncA : .syncB, deck, 1)
    #expect(syncEvents() == [expected])
    #expect(syncEvents().isEmpty)
    report[offset] = currentShift ? 8 : 0
    #expect(syncEvents().isEmpty)
    if previousShift {
        report[offset] = 8
        #expect(syncEvents().isEmpty)
        report[offset] = 12
        #expect(syncEvents() == [.native(.gridEnd(deck))])
    }
}

@Test(arguments: [false, true], [100, 400, 401, 800])
func s4MK2GridTapAndHoldUseTheArchivedReleaseBoundary(left: Bool, milliseconds: Int) {
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    let offset = left ? 12 : 11
    let deck: DeckID = left ? .a : .b
    let press = ContinuousClock.now
    report[offset] = 8
    _ = controls.consume(report, now: press)
    report[offset] = 12
    #expect(controls.consume(report, navigatingStripeDecks: [deck], now: press).contains(.gridToggle(deck)))
    #expect(controls.gridEditing.contains(deck))
    report[offset] = 4
    _ = controls.consume(report, now: press)
    report[offset] = 0
    let lift = press.advanced(by: .milliseconds(milliseconds))
    let release = controls.consume(report, now: lift)
    let end = S4MK2Event.native(.gridEnd(deck))
    if milliseconds > 400 {
        #expect(release.contains(end))
        #expect(!controls.gridEditing.contains(deck))
    } else {
        #expect(!release.contains(end))
        #expect(controls.gridEditing.contains(deck))
        report[offset] = 4
        let tap = controls.consume(report, now: lift)
        #expect(tap.contains(end))
        #expect(!tap.contains(.action(left ? .syncA : .syncB, deck, 1)))
    }
    report[offset] = 0
    #expect(!controls.consume(report, now: lift.advanced(by: .seconds(1))).contains(end))
    #expect(!controls.gridEditing.contains(deck))
}

@Test(arguments: [false, true], [(-1, false), (1, false), (-1, true), (1, true)])
func s4MK2WheelUsesTheModeFromBeforeTheSyncEdge(right: Bool, scenario: (Int, Bool)) {
    let (direction, releaseExit) = scenario
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    let deck: DeckID = right ? .b : .a
    let offset = right ? 4 : 0
    let transport = right ? 11 : 12
    let press = ContinuousClock.now
    var now = press

    func input(_ step: Int, buttons: UInt8, navigating: Bool) -> [S4MK2Event] {
        let wheel = (400 + direction * step) | (step * 1000) << 10
        for byte in 0..<4 { report[offset + byte] = UInt8(truncatingIfNeeded: wheel >> (byte * 8)) }
        report[transport] = buttons
        return controls.consume(report, navigatingStripeDecks: navigating ? [deck] : [], now: now).filter {
            switch $0 {
            case .stripeMove, .gridToggle, .gridMove, .native(.gridEnd),
                .action(.wheelJogA, _, _), .action(.wheelJogB, _, _):
                true
            default:
                false
            }
        }
    }

    let stripe = S4MK2Event.stripeMove(deck, ticks: direction, platterHeld: false)
    let grid = S4MK2Event.gridMove(deck, ticks: direction, platterHeld: false)
    #expect(input(0, buttons: 8, navigating: true).isEmpty)
    #expect(input(1, buttons: 12, navigating: true) == [stripe, .gridToggle(deck)])
    #expect(input(2, buttons: 12, navigating: false) == [grid])
    if releaseExit {
        now = press.advanced(by: .milliseconds(401))
    } else {
        now = press.advanced(by: .milliseconds(100))
        #expect(input(2, buttons: 0, navigating: false).isEmpty)
    }
    #expect(input(3, buttons: releaseExit ? 0 : 4, navigating: false) == [grid, .native(.gridEnd(deck))])
    #expect(input(4, buttons: 0, navigating: true) == [stripe])
}

@Test(arguments: [false, true])
func s4MK2GridPadsSendNumberedEditsOnUnshiftedPress(right: Bool) {
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    let transport = right ? 11 : 12
    let deck: DeckID = right ? .b : .a
    let now = ContinuousClock.now
    func input(_ buttons: UInt8) -> [S4MK2Event] {
        report[transport] = buttons
        return controls.consume(report, now: now).filter {
            if case .gridDownbeat = $0 { return true }
            return false
        }
    }
    _ = input(8)
    _ = input(12)
    #expect(input(12 | 0x40) == [.gridDownbeat(deck, 1)])
    #expect(input(12).isEmpty)
    _ = input(0)
    for index in 0..<4 {
        let mask = UInt8(0x80 >> index)
        #expect(input(mask | 8).isEmpty)
        #expect(input(0).isEmpty)
        #expect(input(mask) == [.gridDownbeat(deck, index)])
        #expect(input(mask).isEmpty)
        #expect(input(0).isEmpty)
    }
}

@Test(arguments: [false, true])
func s4MK2ShiftedTempoPadsFireOnlyOnPress(right: Bool) {
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    let transport = right ? 11 : 12
    let deck: DeckID = right ? .b : .a
    let now = ContinuousClock.now
    func input(_ buttons: UInt8) -> [S4MK2Event] {
        report[transport] = buttons
        return controls.consume(report, now: now).filter {
            switch $0 {
            case .gridTempoFactor, .gridDownbeat: true
            default: false
            }
        }
    }

    #expect(input(8).isEmpty)
    #expect(input(0x88).isEmpty)
    _ = input(8)
    _ = input(12)
    for slot in 0..<2 {
        let mask = UInt8(0x80 >> slot)
        #expect(input(12 | mask) == [.gridDownbeat(deck, slot)])
        #expect(input(12).isEmpty)
    }
    _ = input(8)
    for (slot, factor) in [Float(0.5), 2].enumerated() {
        let mask = UInt8(0x80 >> slot)
        #expect(input(8 | mask) == [.gridTempoFactor(deck, factor)])
        #expect(input(8 | mask).isEmpty)
        #expect(input(8).isEmpty)
    }
}

@Test(arguments: [false, true])
func s4MK2ShiftedThirdPadResetsOnlyOnPress(right: Bool) {
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    let transport = right ? 11 : 12
    let deck: DeckID = right ? .b : .a
    let now = ContinuousClock.now
    func input(_ buttons: UInt8) -> [S4MK2Event] {
        report[transport] = buttons
        return controls.consume(report, now: now).filter {
            switch $0 {
            case .gridReset, .gridDownbeat: true
            default: false
            }
        }
    }
    #expect(input(8).isEmpty)
    #expect(input(0x28).isEmpty)
    _ = input(8)
    _ = input(12)
    #expect(input(0x2C) == [.gridDownbeat(deck, 2)])
    #expect(input(12).isEmpty)
    _ = input(8)
    #expect(input(0x28) == [.gridReset(deck)])
    #expect(input(0x28).isEmpty)
    #expect(input(8).isEmpty)
}

@Test(arguments: [false, true])
func s4MK2ShiftedFourthPadTogglesGridLockOnlyOnPress(right: Bool) {
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    let transport = right ? 11 : 12
    let deck: DeckID = right ? .b : .a
    let now = ContinuousClock.now
    func input(_ buttons: UInt8) -> [S4MK2Event] {
        report[transport] = buttons
        return controls.consume(report, now: now).filter {
            if case .gridLockToggle = $0 { return true }
            return false
        }
    }
    #expect(input(8).isEmpty)
    #expect(input(0x18).isEmpty)
    _ = input(8)
    _ = input(12)
    #expect(input(0x1c).isEmpty)
    _ = input(0)
    #expect(input(0x18) == [.gridLockToggle(deck)])
    #expect(input(0x18).isEmpty)
    #expect(input(0).isEmpty)
    #expect(input(0x18) == [.gridLockToggle(deck)])
}

@Test(arguments: [false, true], [44_100.0, 48_000.0])
func s4MK2GridWheelUsesSourceTimeAndPriorPlatterContact(right: Bool, sampleRate: Double) throws {
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    let deck: DeckID = right ? .b : .a
    let offset = right ? 4 : 0
    let transport = right ? 11 : 12
    var timestamp = 0
    let now = ContinuousClock.now
    let grids = try [90.0, 120.0, 160.0].map {
        try BeatGrid(bpm: $0, anchorFrame: 2 * sampleRate, sampleRate: sampleRate, downbeatOffset: 2)
    }
    var contacts = grids.map { S2GridContact(generation: 1, original: $0, preview: $0, anchor: false) }

    func input(_ position: Int, buttons: UInt8, contact: Bool) throws -> [S4MK2Event] {
        let wheel = position | timestamp << 10
        timestamp += 1000
        for byte in 0..<4 { report[offset + byte] = UInt8(truncatingIfNeeded: wheel >> (byte * 8)) }
        report[16] = contact ? (right ? 2 : 1) : 0
        report[transport] = buttons
        let events = controls.consume(report, now: now)
        for case .gridMove(let target, let ticks, let held) in events {
            #expect(target == deck)
            for index in contacts.indices {
                try contacts[index].move(ticks: ticks, s4PlatterHeld: held)
            }
        }
        return events
    }

    _ = try input(400, buttons: 8, contact: false)
    #expect(try input(400, buttons: 12, contact: false).contains(.gridToggle(deck)))
    for (position, held, expectedTicks) in [
        (401, true, 3333), (402, true, 9999), (399, false, -10000), (397, false, -16666),
    ] {
        _ = try input(position, buttons: 12, contact: held)
        for contact in contacts {
            #expect(contact.s4PhaseTicks == Double(expectedTicks))
            let expectedFrame = contact.original.anchorFrame + Double(expectedTicks) / 10_000_000 * sampleRate
            #expect(abs(contact.preview.anchorFrame - expectedFrame) < 1e-8)
            #expect(contact.preview.bpm == contact.original.bpm)
            #expect(contact.preview.downbeatOffset == 2)
        }
    }
}

@Test(arguments: [false, true])
func s4MK2GridWritePollUsesTheModeClock(right: Bool) {
    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0, count: 98)
    let deck: DeckID = right ? .b : .a
    let transport = right ? 11 : 12
    let start = ContinuousClock.now
    func sync(_ value: UInt8, at milliseconds: Int) {
        report[transport] = value
        _ = controls.consume(report, now: start.advanced(by: .milliseconds(milliseconds)))
    }
    func poll(_ milliseconds: Int) -> [DeckID] {
        controls.pollGridWrites(now: start.advanced(by: .milliseconds(milliseconds)))
    }

    sync(8, at: 0)
    sync(12, at: 0)
    sync(8, at: 100)
    #expect(poll(100).isEmpty)
    #expect(poll(2100).isEmpty)
    #expect(poll(2101) == [deck])
    #expect(poll(4101).isEmpty)
    #expect(poll(4102) == [deck])
    sync(12, at: 4300)
    #expect(poll(4301).isEmpty)
    sync(8, at: 4400)
    sync(12, at: 4500)
    #expect(poll(6500).isEmpty)
    #expect(poll(8500).isEmpty)
    #expect(poll(8501) == [deck])
}

@Test(arguments: [-1, 1], [44_100.0, 48_000.0])
func s4MK2GridWritesSmallResidualOnExitAndKeepsNewTurns(direction: Int, rate: Double) throws {
    let original = try BeatGrid(bpm: 120, anchorFrame: 2 * rate, sampleRate: rate)
    var contact = S2GridContact(generation: 1, original: original, preview: original, anchor: false)
    #expect(contact.s4GridForWrite(periodic: false) == nil)
    try contact.move(ticks: direction, s4PlatterHeld: false)
    #expect(contact.s4GridForWrite(periodic: true) == nil)
    let smallExit = try #require(contact.s4GridForWrite(periodic: false))
    #expect(abs(smallExit.anchorFrame - (2 + Double(direction) * 15 / 44_100) * rate) < 1e-8)

    try contact.move(ticks: direction * 31, s4PlatterHeld: false)
    let saved = try #require(contact.s4GridForWrite(periodic: true))
    contact.beginS4GridWrite()
    try contact.move(ticks: direction * 2, s4PlatterHeld: true)
    let residual = contact.s4PhaseTicks
    contact.acceptS4GridWrite(saved)
    #expect(contact.original == saved)
    #expect(contact.s4PhaseTicks == residual)
    #expect(abs(contact.preview.anchorFrame - saved.anchorFrame - residual / 10_000_000 * rate) < 1e-8)
    #expect(contact.s4GridForWrite(periodic: true) == nil)
    #expect(contact.s4GridForWrite(periodic: false) != nil)
}

@Test(arguments: [false, true], [false, true])
func s4MK2PlatterWriteUsesThePlayingDeckPhaseEdit(synced: Bool, loop: Bool) throws {
    let rate = 8000.0
    let samples = (0..<64_000).flatMap { frame in
        let value = Float(0.15 + 0.04 * sin(Double(frame) * 0.08))
        return [value, value]
    }
    let asset = try PCMAsset(interleavedStereo: samples, sampleRate: rate)
    let original = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
    func start() throws -> (SampleTransport, UInt64) {
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.load(asset, deck: .a, grid: original, sourceFrame: 20_000, synced: synced)
        if loop { try core.perform(.loop, deck: .a, generation: generation, value: 20_000, end: 24_000) }
        try core.submit(.play(.a, generation))
        _ = core.renderOffline(frames: 400)
        return (core, generation)
    }
    let (core, generation) = try start()
    let (control, _) = try start()
    let playing = try #require(core.snapshot()).a
    #expect(playing.phase == .playing && playing.permitsS4GridWrite)
    #expect(playing.loopEnabled == loop)
    var contact = S2GridContact(generation: generation, original: original, preview: original, anchor: false)
    try contact.move(ticks: 24, s4PlatterHeld: true)
    let grid = try #require(contact.s4GridForWrite(periodic: true))
    #expect(grid.anchorFrame > 0)
    #expect(core.renderOffline(frames: 128).left == control.renderOffline(frames: 128).left)
    let before = try #require(core.snapshot())
    #expect(before.a.grid == original)
    try core.submit(.grid(grid, .a, generation, edit: .phase))
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot()).a
    #expect(core.acknowledgements().allSatisfy { $0.error == nil })
    #expect(after.phase == .playing && after.grid == grid && after.synced == synced)
    #expect(after.loopEnabled == loop && after.lastStartOutputFrame == before.a.lastStartOutputFrame)
    let audible = core.renderOffline(frames: 256)
    if !synced || !loop {
        #expect(after.sourceFrame == before.a.sourceFrame)
        #expect(audible.left == control.renderOffline(frames: 256).left)
    }
    #expect(audible.left.allSatisfy { $0 > 0.05 && $0.isFinite })
}

@Test @MainActor func s4MK2ShiftPlayPreservesTransportThroughTheMappedAction() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "s4-fixture", configurationID: "fixture", contentSHA256: String(repeating: "a", count: 64),
        sampleRate: 48_000, frameCount: 96_000, channelCount: 2, waveformFramesPerBin: 80, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "S4 fixture", mediaFilename: "fixture.wav", analysis: analysis)
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let playback = try PlaybackController(offline: true)
    let model = try ReplicaModel(root: root, playback: playback, automaticTraktorSources: [])
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.25, count: 192_000), sampleRate: 48_000)
    try await playback.load(track: track, store: store, deck: .a, preparedAsset: asset)
    model.loaded[.a] = track.id
    model.refreshPlayback()

    var controls = S4MK2Controls()
    var bytes = [UInt8](repeating: 0, count: 98)
    var timestamp = 0
    func send(_ transport: UInt8, platter: UInt8 = 0, wheel: UInt8 = 0) -> [S4MK2Event] {
        bytes[12] = transport
        bytes[16] = platter
        let wheelWord = Int(wheel) | timestamp << 10
        timestamp += 1000
        for byte in 0..<4 { bytes[byte] = UInt8(truncatingIfNeeded: wheelWord >> (byte * 8)) }
        let snapshot = model.playbackSnapshot
        let events = controls.consume(bytes, navigatingStripeDecks: snapshot.map(model.activeS4StripeNavigation) ?? []) {
            guard let snapshot else { return false }
            return model.canStartS4StripeNavigation($0, state: snapshot[$0])
        }
        for event in events {
            switch event {
            case .action(let action, let deck, let value):
                model.applyController(action, value: value, targetDeck: deck)
            case .stripeBegin(let deck):
                model.beginS4StripeNavigation(deck)
            case .stripeMove(let deck, let ticks, let held):
                model.moveS4StripeNavigation(deck, ticks: ticks, platterHeld: held)
            default: break
            }
        }
        return events
    }

    let ready = try #require(model.playbackSnapshot).a
    #expect(ready.phase == .ready || ready.phase == .paused)
    _ = send(8)
    _ = send(9)
    await model.flushWrites()
    let parked = try #require(model.playbackSnapshot).a
    #expect(parked.phase == ready.phase && parked.sourceFrame == ready.sourceFrame)
    #expect(parked.keylock != ready.keylock)

    _ = send(0)
    _ = send(1)
    _ = model.playback.core.renderOffline(frames: 4096)
    model.refreshPlayback()
    let playing = try #require(model.playbackSnapshot).a
    #expect(playing.phase == .playing)
    _ = send(8)
    _ = send(9)
    _ = model.playback.core.renderOffline(frames: 4096)
    model.refreshPlayback()
    await model.flushWrites()
    let continued = try #require(model.playbackSnapshot).a
    #expect(continued.phase == .playing && continued.sourceFrame > playing.sourceFrame)
    #expect(continued.keylock == ready.keylock && continued.synced == ready.synced)

    #expect(send(8, platter: 1).contains(.stripeBegin(.a)))
    let anchor = try #require(model.viewport[.a])
    #expect(anchor == continued.waveformFrame)
    #expect(send(0, platter: 1, wheel: 2).contains(.stripeMove(.a, ticks: 2, platterHeld: true)))
    #expect(!send(0, wheel: 2).contains(.action(.jogTouchA, .a, 0)))
    #expect(send(0, wheel: 3).contains(.stripeMove(.a, ticks: 1, platterHeld: false)))
    let sampleRate = try #require(model.playback.core.asset(generation: continued.generation)).sampleRate
    let target = try #require(model.viewport[.a])
    #expect(abs(target - anchor - sampleRate * 0.11) < 1e-6)

    let audio = model.playback.core.renderOffline(frames: 1024)
    #expect(audio.left.allSatisfy { abs($0) > 0.01 })
    model.refreshPlayback()
    let moving = try #require(model.playbackSnapshot)
    #expect(!moving.a.touchActive && moving.a.sourceFrame > continued.sourceFrame)
    #expect(model.viewport[.a] == target)
    #expect(model.activeS4StripeNavigation(moving) == [.a])

    #expect(send(1, wheel: 3).contains(.action(.playA, .a, 1)))
    _ = model.playback.core.renderOffline(frames: 1024)
    model.refreshPlayback()
    let stopped = try #require(model.playbackSnapshot)
    #expect(!stopped.a.phase.active && !model.previewing.contains(.a))
    #expect(model.activeS4StripeNavigation(stopped).isEmpty)
    #expect(abs(stopped.a.sourceFrame - moving.a.sourceFrame) < 1024)
}

@Test func s4MK2TransportLightsMatchArchivedSteadyAndHeldStates() throws {
    let core = try SampleTransport(sampleRate: 48_000)
    var controls = S4MK2Controls()
    var buttons = [UInt8](repeating: 0, count: 98)
    _ = controls.consume(buttons)

    func lights() throws -> [[UInt8]] {
        let snapshot = try #require(core.snapshot())
        let report = S4MK2Lights.report(snapshot: snapshot, controls: controls, feedback: .init())
        let packet = try S4MK2AccessoryProtocol.feedback(report)
        #expect(packet[47] == 127)
        return [Array(packet[86..<90]), Array(packet[94..<98])]
    }

    #expect(try lights() == [[6, 6, 6, 6], [6, 6, 6, 6]])
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.25, count: 96_000), sampleRate: 48_000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let a = try core.load(asset, deck: .a, grid: grid)
    let b = try core.load(asset, deck: .b, grid: grid)
    try core.setSync(false, deck: .a, generation: a)
    try core.setSync(true, deck: .b, generation: b)
    try core.setKeylock(false, deck: .a, generation: a)
    try core.setKeylock(true, deck: .b, generation: b)
    _ = core.renderOffline(frames: 1)
    #expect(try lights() == [[6, 6, 54, 6], [127, 127, 54, 6]])

    buttons[11] = 8
    buttons[12] = 2
    _ = controls.consume(buttons)
    #expect(try lights() == [[6, 6, 127, 6], [127, 127, 54, 127]])

    buttons[11] = 0
    buttons[12] = 0
    _ = controls.consume(buttons)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 256)
    #expect(try lights() == [[6, 6, 6, 127], [127, 127, 54, 6]])

    buttons[12] = 8
    _ = controls.consume(buttons)
    #expect(try lights() == [[127, 6, 6, 6], [127, 127, 54, 6]])
}

@Test func s4MK2UnshiftedFXAssignButtonsArePanelShortcuts() {
    var controls = S4MK2Controls()
    var bytes = [UInt8](repeating: 0, count: 98)
    _ = controls.consume(bytes)
    bytes[17] = 2
    bytes[15] = 0x40
    let events = controls.consume(bytes)
    #expect(events.contains(.fxPanel(.effects, .a)))
    #expect(events.contains(.fxPanel(.equalizer, .b)))
    #expect(!events.contains(.fxAssign(0, .a)))
    #expect(!events.contains(.fxAssign(1, .b)))

    func shortcuts(_ events: [S4MK2Event]) -> [S4MK2Event] {
        events.filter {
            switch $0 {
            case .fxPanel, .fxAssign: true
            default: false
            }
        }
    }

    bytes[0] = 1
    #expect(shortcuts(controls.consume(bytes)).isEmpty)
    bytes[17] = 0
    bytes[15] = 0
    bytes[12] = 0x08
    #expect(shortcuts(controls.consume(bytes)).isEmpty)
    bytes[17] = 1
    bytes[15] = 0x80
    #expect(shortcuts(controls.consume(bytes)) == [.fxAssign(1, .a), .fxPanel(.effects, .b)])
}

@Test func s4MK2FXDepthMovesOnlyTheSelectedSlotOnEachAssignedDeck() {
    var unit = S4MK2FXUnit()
    unit.decks = [.a, .b]
    let group: [EffectControl] = [
        .init(x: 0.2, y: 0.3, enabled: true),
        .init(x: 0.4, y: 0.5, enabled: true),
        .init(x: 0.6, y: 0.7, enabled: true),
    ]
    unit.recall(group)
    func values(_ deck: DeckID) -> [EffectControl] {
        (0..<3).map { unit.effectForSlot($0, deck: deck, previous: .fresh) }
    }

    #expect(unit.moveKnob(0, value: 0.9, selections: [.a: 0, .b: 2]) == [.a: 0, .b: 2])
    #expect(values(.a).map(\.y) == [0.9, 0.5, 0.7])
    #expect(values(.b).map(\.y) == [0.3, 0.5, 0.9])
    #expect(values(.a).map(\.x) == group.map(\.x))

    #expect(unit.moveKnob(2, value: 0.25, selections: [.a: 0, .b: 2]) == [.a: 1, .b: 1])
    #expect(values(.a).map(\.y) == [0.9, 0.9, 0.7])
    #expect(values(.b).map(\.y) == [0.3, 0.9, 0.9])
    #expect(values(.a).map(\.x) == [0.2, 0.25, 0.6])

    unit.enabled = false
    #expect(values(.a).allSatisfy { !$0.enabled })
    unit.recall(group)
    #expect(values(.a) == group && values(.b) == group)
}

@Test func s4MK2FXKnobsUseCentredCalibrationOnBothUnits() {
    var controls = S4MK2Controls()
    var bytes = [UInt8](repeating: 0xff, count: 98)
    func report(_ knobs: [Int]) -> [S4MK2Event] {
        for (index, raw) in knobs.enumerated() {
            bytes[82 + index * 2] = UInt8(truncatingIfNeeded: raw)
            bytes[83 + index * 2] = UInt8(raw >> 8)
        }
        return controls.consume(bytes).filter {
            if case .fxPot = $0 { return true }
            return false
        }
    }
    let positions = [32, 1024, 2016, 3072, 4064, 2080, 3072, 1024]
    #expect(report(positions) == [
        .fxPot(0, 0, 0), .fxPot(0, 1, 0.25), .fxPot(0, 2, 0.5), .fxPot(0, 3, 0.75),
        .fxPot(1, 0, 1), .fxPot(1, 1, 0.5), .fxPot(1, 2, 0.75), .fxPot(1, 3, 0.25),
    ])
    #expect(report([16, 1024, 2080, 3072, 4080, 2016, 3072, 1024]).isEmpty)
    #expect(report([32, 1024, 4064, 3072, 4064, 2080, 32, 1024]) == [
        .fxPot(0, 2, 1), .fxPot(1, 2, 0),
    ])
}

@Test func s4MK2CueMixUsesTheDefaultCentredKnobCalibration() {
    var controls = S4MK2Controls()
    var bytes = [UInt8](repeating: 0xff, count: 98)
    func mix(_ raw: Int) -> [Double] {
        bytes[32] = UInt8(truncatingIfNeeded: raw)
        bytes[33] = UInt8(raw >> 8)
        return controls.consume(bytes).compactMap {
            if case .pot(.cueMix, .a, let position) = $0 { return position }
            return nil
        }
    }
    #expect(mix(32) == [0])
    #expect(mix(16).isEmpty)
    #expect(mix(1024) == [0.25])
    #expect(mix(2016) == [0.5])
    #expect(mix(2080).isEmpty)
    #expect(mix(3072) == [0.75])
    #expect(mix(4064) == [1])
    #expect(mix(4080).isEmpty)
}

@Test @MainActor func s4MK2CueMixReportsChangeHeadphonesAndKeepTheMasterMix() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), deferWorkspaceLoad: true)
    let core = model.playback.core
    let main = try PCMAsset(interleavedStereo: [Float](repeating: 0.125, count: 16_384), sampleRate: 48_000)
    let cue = try PCMAsset(interleavedStereo: [Float](repeating: 0.03125, count: 16_384), sampleRate: 48_000)
    let a = try core.load(main, deck: .a, grid: nil, synced: false)
    let b = try core.load(cue, deck: .b, grid: nil, synced: false)
    try core.setMixer(.volume, value: 0, deck: .b)
    try core.setMixer(.cue, value: 1, deck: .b)
    try core.setMixer(.master, value: 1)
    try core.setMixer(.monitor, value: 1)
    try core.play(deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    _ = core.renderBusesOffline(frames: 512)

    var controls = S4MK2Controls()
    var report = [UInt8](repeating: 0xff, count: 98)
    for (raw, position) in [(32, 0.0), (1024, 0.25), (2048, 0.5), (3072, 0.75), (4064, 1)] {
        report[32] = UInt8(truncatingIfNeeded: raw)
        report[33] = UInt8(raw >> 8)
        let values = controls.consume(report).compactMap { event -> Double? in
            if case .pot(.cueMix, .a, let value) = event { return value }
            return nil
        }
        let value = try #require(values.first)
        #expect(value == position)
        model.applyController(.cueMix, value: value, refreshMixer: false)
        _ = core.renderBusesOffline(frames: 128)
        let settled = core.renderBusesOffline(frames: 64)
        let expected = Float(0.125 * min(1, 2 * position) + 0.03125 * 0.85 * min(1, 2 * (1 - position)))
        #expect(settled.left.allSatisfy { abs($0 - 0.125) < 0.000001 })
        #expect(settled.right.allSatisfy { abs($0 - 0.125) < 0.000001 })
        #expect(settled.cueLeft.allSatisfy { abs($0 - expected) < 0.000001 })
        #expect(settled.cueRight.allSatisfy { abs($0 - expected) < 0.000001 })
    }
}

@Test func s4MK2TempoFadersUseRelativeMotionAndReanchorOnLayerChange() {
    var controls = S4MK2Controls()
    var calibration = [UInt8](repeating: 255, count: 192)
    var bytes = [UInt8](repeating: 0, count: 98)
    func write(_ value: Int, to report: inout [UInt8], at offset: Int) {
        report[offset] = UInt8(truncatingIfNeeded: value)
        report[offset + 1] = UInt8(value >> 8)
    }
    for (offset, value) in [(180, 200), (182, 3800), (184, 300), (186, 3700)] {
        write(value, to: &calibration, at: offset)
    }
    for block in 0..<6 {
        controls.addCalibration(.init(reportID: 0xD0 + UInt8(block), payload: Array(calibration[block * 32..<(block + 1) * 32])))
    }
    func move(_ left: Int, _ right: Int) -> [S4MK2Event] {
        write(left, to: &bytes, at: 28)
        write(right, to: &bytes, at: 30)
        return controls.consume(bytes).filter {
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
    #expect(move(4095, 4095) == [.tempoDelta(.a, -8), .tempoDelta(.b, -8)])
    bytes[14] = 0x20
    #expect(move(216, 4095).isEmpty)
    #expect(move(2000, 2000) == [.tempoDelta(.c, -8), .tempoDelta(.b, 8)])
    bytes[14] = 0
    #expect(move(2000, 2000).isEmpty)
    bytes[14] = 0x20
    #expect(move(216, 2000).isEmpty)
    #expect(move(2000, 2000) == [.tempoDelta(.a, -8)])
}

@Test func s4MK2FadersReachTheirStopsBeforeTheRawEndpoints() {
    var controls = S4MK2Controls()
    var calibration = [UInt8](repeating: 255, count: 192)
    var bytes = [UInt8](repeating: 0, count: 98)
    func store(_ first: Int, _ second: Int, at offset: Int) {
        calibration[offset] = UInt8(truncatingIfNeeded: first)
        calibration[offset + 1] = UInt8(first >> 8)
        calibration[offset + 2] = UInt8(truncatingIfNeeded: second)
        calibration[offset + 3] = UInt8(second >> 8)
    }
    store(512, 2560, at: 188)
    store(200, 3800, at: 164)
    store(320, 3804, at: 168)
    for block in 0..<6 {
        controls.addCalibration(.init(reportID: 0xD0 + UInt8(block), payload: Array(calibration[block * 32..<(block + 1) * 32])))
    }
    func report(crossfader: Int, a: Int, b: Int) -> [S4MK2Event] {
        for (offset, value) in [(26, crossfader), (74, a), (76, b)] {
            bytes[offset] = UInt8(truncatingIfNeeded: value)
            bytes[offset + 1] = UInt8(value >> 8)
        }
        return controls.consume(bytes).filter {
            switch $0 {
            case .pot(.crossfader, .a, _), .pot(.levelA, .a, _), .pot(.levelB, .b, _): true
            default: false
            }
        }
    }
    #expect(report(crossfader: 528, a: 3784, b: 336) == [
        .pot(.levelA, .a, 1), .pot(.levelB, .b, 0), .pot(.crossfader, .a, 0),
    ])
    #expect(report(crossfader: 512, a: 3800, b: 320).isEmpty)
    #expect(report(crossfader: 1536, a: 2000, b: 2062) == [
        .pot(.levelA, .a, 0.5), .pot(.levelB, .b, 0.5), .pot(.crossfader, .a, 0.5),
    ])
    #expect(report(crossfader: 2544, a: 216, b: 3788) == [
        .pot(.levelA, .a, 0), .pot(.levelB, .b, 1), .pot(.crossfader, .a, 1),
    ])
}

@Test @MainActor func s4MK2EQAppliesThreeBandsWithOneCommandSlot() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), deferWorkspaceLoad: true)
    let core = model.playback.core
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    for _ in 0..<4 {
        for _ in 0..<127 { try core.setMixer(.volume, value: 1, deck: .b) }
        core.processControlsWhileIdle()
    }
    for _ in 0..<2 { try core.setMixer(.volume, value: 1, deck: .b) }
    core.processControlsWhileIdle()
    for _ in 0..<126 { try core.setMixer(.volume, value: 1, deck: .b) }

    #expect(model.submitEQ(.init(low: 0.4, mid: 1.2, high: 1.6), deck: .a))
    #expect(throws: TransportError.queueFull) { try core.setMixer(.volume, value: 1, deck: .b) }
    #expect(core.acknowledgements().count == 510)
    core.processControlsWhileIdle()
    let applied = try #require(core.snapshot())
    #expect(applied.a.mixer.low == 0.4)
    #expect(applied.a.mixer.mid == 1.2)
    #expect(applied.a.mixer.high == 1.6)
    #expect(applied.b.mixer.low == 1 && applied.b.mixer.mid == 1 && applied.b.mixer.high == 1)
    model.playback.stopAudio()
}

@Test @MainActor func s4MK2PendingEQKeepsLatestBandValuesFromTouchAndController() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), deferWorkspaceLoad: true)
    let core = model.playback.core
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    for _ in 0..<127 { try core.setMixer(.volume, value: 1, deck: .b) }

    #expect(model.submitEQ(.init(low: 0.2, mid: 0.6), deck: .a))
    #expect(model.submitMixer(.low, value: 0.7, deck: .a))
    #expect(model.submitEQ(.init(mid: 1.3, high: 1.7), deck: .b))
    #expect(model.submitEQ(.init(high: 1.4), deck: .a))
    #expect(model.mixerFaderValue(.low, deck: .a) == 0.7)
    #expect(core.snapshot()?.a.mixer.low == 1)

    model.playback.maintainControlState()
    let applied = try #require(core.snapshot())
    #expect(applied.a.mixer.low == 0.7 && applied.a.mixer.mid == 0.6 && applied.a.mixer.high == 1.4)
    #expect(applied.b.mixer.low == 1 && applied.b.mixer.mid == 1.3 && applied.b.mixer.high == 1.7)
    let acknowledgements = core.acknowledgements()
    #expect(acknowledgements.count == 2 && acknowledgements.allSatisfy { $0.error == nil })
    model.playback.stopAudio()
}

@Test func s4MK2EQKnobsHoldUnityThroughTheCentreAndKeepTheirBandOrder() {
    var controls = S4MK2Controls()
    let knobOffsets = [42, 44, 46, 50, 52, 54]
    var bytes = [UInt8](repeating: 0, count: 98)
    func report(_ positions: [Int]) -> [S4MK2Event] {
        for (offset, value) in zip(knobOffsets, positions) {
            bytes[offset] = UInt8(truncatingIfNeeded: value)
            bytes[offset + 1] = UInt8(value >> 8)
        }
        return controls.consume(bytes).filter {
            switch $0 {
            case .eq(.a, _), .eq(.b, _): true
            default: false
            }
        }
    }
    #expect(report([2016, 2080, 2047, 2049, 2048, 2017]) == [
        .eq(.a, .init(low: 1, mid: 1, high: 1)), .eq(.b, .init(low: 1, mid: 1, high: 1)),
    ])
    #expect(report([2080, 2016, 2050, 2046, 2047, 2079]).isEmpty)
    #expect(report([16, 4079, 2070, 4079, 16, 2050]) == [
        .eq(.a, .init(mid: 2, high: 0)), .eq(.b, .init(mid: 0, high: 2)),
    ])
    #expect(report([16, 4079, 2015, 4079, 16, 2081]) == [
        .eq(.a, .init(low: 2 * Double(Float(1983) / 3968))),
        .eq(.b, .init(low: 2 * Double(0.5 + Float(1) / 3968))),
    ])
}

@Test func s4MK2FilterReportsUseTheCalibratedCentreAndEndpointMargins() throws {
    var controls = S4MK2Controls()
    var calibration = [UInt8](repeating: 255, count: 192)
    func store(_ value: Int, in bytes: inout [UInt8], at offset: Int) {
        bytes[offset] = UInt8(truncatingIfNeeded: value)
        bytes[offset + 1] = UInt8(value >> 8)
    }
    for (index, value) in [200, 2048, 3750, 300, 2000, 3900].enumerated() {
        store(value, in: &calibration, at: 62 + index * 2)
    }
    for block in 0..<6 {
        controls.addCalibration(.init(reportID: 0xD0 + UInt8(block), payload: Array(calibration[block * 32..<(block + 1) * 32])))
    }
    var bytes = [UInt8](repeating: 0, count: 98)
    func filterReport(_ a: Int, _ b: Int) -> [S4MK2Event] {
        store(a, in: &bytes, at: 48)
        store(b, in: &bytes, at: 56)
        return controls.consume(bytes).filter {
            switch $0 {
            case .pot(.filterA, .a, _), .pot(.filterB, .b, _): true
            default: false
            }
        }
    }
    #expect(filterReport(216, 3884) == [.pot(.filterA, .a, 0), .pot(.filterB, .b, 1)])
    #expect(filterReport(2016, 2032) == [.pot(.filterA, .a, 0.5), .pot(.filterB, .b, 0.5)])
    #expect(filterReport(2080, 1968).isEmpty)
    #expect(filterReport(2015, 2033) == [
        .pot(.filterA, .a, Double(Float(1799) / 3600)),
        .pot(.filterB, .b, Double(Float(0.5) + Float(1) / 3704)),
    ])
}

@Test @MainActor func s4MK2FilterUpdatesCutoffAndBypassTogether() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), deferWorkspaceLoad: true)
    try model.playback.setFilter(deck: .a, y: 0.7)
    for (position, expected) in [(0.44, true), (0.440001, false), (0.5, false), (0.559999, false), (0.56, true), (0.5, false)] {
        model.applyS4MK2Filter(deck: .a, position: position)
        let snapshot = try #require(model.playback.core.snapshot())
        #expect(snapshot.a.mixer.filterEnabled == expected)
        #expect(snapshot.a.mixer.filterX == 2 * position - 1)
        #expect(snapshot.a.mixer.filterY == 0.7)
        #expect(!snapshot.b.mixer.filterEnabled && snapshot.b.mixer.filterX == 0)
    }
}

@Test func s4MK2GainReportsUseClockwiseTieAndResetBeforeTurn() {
    var controls = S4MK2Controls()
    var bytes = [UInt8](repeating: 0, count: 98)
    _ = controls.consume(bytes)
    bytes[22] = 0x80
    bytes[23] = 0x08
    bytes[16] = 0x60
    let gains = controls.consume(bytes).filter {
        if case .gain = $0 { return true }
        return false
    }
    #expect(gains == [.gain(.a, nil), .gain(.b, nil), .gain(.a, 8), .gain(.b, 8)])
    bytes[16] = 0
    bytes[22] = 0
    bytes[23] = 0
    #expect(controls.consume(bytes).filter {
        if case .gain = $0 { return true }
        return false
    } == [.gain(.a, 8), .gain(.b, 8)])
    #expect(!controls.consume(bytes).contains(.gain(.a, nil)))
}

@Test @MainActor func s4MK2GainAppliesOneLinearStepPerReportAndClamps() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true), deferWorkspaceLoad: true)
    try model.playback.core.prepareExtraDecks()
    func gain(_ deck: DeckID) throws -> Double {
        try #require(model.playback.core.snapshot()?[deck].mixer.gain)
    }
    model.applyS4MK2Gain(deck: .a, detents: 7)
    model.applyS4MK2Gain(deck: .a, detents: 1)
    #expect(try gain(.a) == Double(Float(1.1) + 0.1))
    #expect(try gain(.b) == 1)
    #expect(model.submitMixer(.gain, value: 0.04, deck: .a))
    model.applyS4MK2Gain(deck: .a, detents: -1)
    #expect(try gain(.a) == 0)
    #expect(model.submitMixer(.gain, value: 3.96, deck: .b))
    model.applyS4MK2Gain(deck: .b, detents: 1)
    #expect(try gain(.b) == 4)
    model.applyS4MK2Gain(deck: .b, detents: nil)
    model.applyS4MK2Gain(deck: .b, detents: -6)
    #expect(try gain(.b) == Double(Float(0.9)))
    let asset = try PCMAsset(interleavedStereo: [0, 0], sampleRate: 48_000)
    _ = try model.playback.core.load(asset, deck: .c, grid: nil)
    model.playback.core.processControlsWhileIdle()
    model.applyS4MK2Gain(deck: .c, detents: 6)
    #expect(try gain(.c) == Double(Float(1.1)))
}

@Test func s4MK2NegotiatesSixCalibrationReportsAndUsesOneFeedbackReport() throws {
    var startup = S4MK2AccessoryProtocol.startup()
    let buttons = Z1AccessoryProtocol.Frame(reportID: 1, payload: .init(repeating: 0, count: 98))
    #expect(try startup.consume(buttons) == nil)
    #expect(!startup.ready)
    for id in UInt8(0xd0)...0xd5 {
        let frame = Z1AccessoryProtocol.Frame(reportID: id, payload: .init(repeating: 0xff, count: 32))
        #expect(try startup.consume(frame) == (id == 0xd5 ? 1 : id + 1))
    }
    #expect(!startup.ready)
    #expect(try startup.consume(buttons) == nil)
    #expect(startup.ready)
    let report = try S4MK2AccessoryProtocol.feedback([0x83] + .init(repeating: 0, count: 174))
    #expect(Array(report.prefix(6)) == [0xb3, 0xc3, 0, 175, 0, 0x83])
    #expect(report.count == 180)
}

@Test func s4MK2SwitchesTheDeckSurfaceButKeepsMixerChannelsFixed() {
    var controls = S4MK2Controls()
    var bytes: [UInt8] = .init(repeating: 0, count: 98)
    func report() -> [S4MK2Event] { controls.consume(bytes) }
    bytes[12] = 1
    #expect(!report().contains(.action(.playA, .a, 1)))
    bytes[12] = 0
    bytes[14] = 0x20
    bytes[9] = 0x20
    #expect(report().contains(.layer(.c)))
    #expect(controls.layers == [.c, .d])
    bytes[12] = 1
    bytes[11] = 4
    bytes[14] = 0x40
    bytes[9] = 0x80
    bytes[0x3b + 19] = 0xf0
    bytes[0x3b + 20] = 0x0f
    let events = report()
    #expect(events.contains(.action(.playA, .c, 1)))
    #expect(events.contains(.action(.syncB, .d, 1)))
    #expect(events.contains(.action(.cueA, .a, 1)))
    #expect(events.contains(.action(.cueB, .d, 1)))
    #expect(events.contains(.pot(.levelA, .c, 1)))
}

@Test func s4MK2CalibratesTheCrossfaderAndReleasesAPlatterOnLayerChange() {
    var controls = S4MK2Controls()
    for id in UInt8(0xd0)...0xd5 {
        var block = [UInt8](repeating: 0xff, count: 32)
        if id == 0xd5 {
            block.replaceSubrange(28..<32, with: [0x00, 0x02, 0x00, 0x0a])
        }
        controls.addCalibration(.init(reportID: id, payload: block))
    }
    var bytes: [UInt8] = .init(repeating: 0, count: 98)
    bytes[27] = 6
    #expect(controls.consume(bytes).contains(.pot(.crossfader, .a, 0.5)))
    bytes[16] = 1
    #expect(controls.consume(bytes).contains(.action(.jogTouchA, .a, 1)))
    bytes[14] = 0x20
    #expect(controls.consume(bytes).contains(.action(.jogTouchA, .a, 0)))
    #expect(controls.touched.isEmpty)
    bytes[12] = 0x08
    _ = controls.consume(bytes)
    bytes[12] = 0x0c
    #expect(controls.consume(bytes).contains(.gridToggle(.c)))
    bytes[12] = 0x80
    #expect(controls.consume(bytes).contains(.gridDownbeat(.c, 0)))
}

@Test func s4MK2ShowsTheBluePulseAndAmberWarningForTheSelectedOuterDeck() throws {
    let core = try SampleTransport(sampleRate: 48_000)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.25, count: 96_000), sampleRate: 48_000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let generation = try core.load(asset, deck: .c, grid: grid)
    try core.play(deck: .c, generation: generation)
    _ = core.renderOffline(frames: 256)
    let snapshot = try #require(core.snapshot())
    var controls = S4MK2Controls()
    var bytes = [UInt8](repeating: 0, count: 98)
    _ = controls.consume(bytes)
    bytes[14] = 0x20
    _ = controls.consume(bytes)

    var feedback = S4MK2Lights.Feedback()
    feedback.frames[.c] = 48_000 * 60
    let blue = S4MK2Lights.report(snapshot: snapshot, controls: controls, feedback: feedback)
    #expect(blue[62] == 0 && blue[63] == 0 && blue[64] > 80)
    #expect(blue[74] == 0 && blue[75] == 0 && blue[76] == 0)
    feedback.frames[.c] = 48_000
    let amber = S4MK2Lights.report(snapshot: snapshot, controls: controls, feedback: feedback)
    #expect(amber[62] > amber[63] && amber[63] > 0 && amber[64] == 0)
}

@Test @MainActor func s4MK2SelectsSplitOutputWithoutChangingTheSavedChoice() throws {
    let controller = try PlaybackController(offline: true)
    controller.updateOutputDevice([.init(name: "Traktor Kontrol S4 MK2", wired: true)])
    #expect(controller.automaticOutputDevice == "S4 Mk2")
    #expect(controller.outputRoute == .masterAndHeadphones)
    try controller.setOutputRoute(.stereoMaster)
    #expect(controller.outputRoute == .masterAndHeadphones)
    controller.updateOutputDevice([])
    #expect(controller.outputRoute == .stereoMaster)
}

@Test func s4MK2DecodesMovePadEdgesAndCueOwnershipAcrossLayers() {
    var controls = S4MK2Controls()
    var bytes = [UInt8](repeating: 0, count: 98)
    func report() -> [S4MK2Event] { controls.consume(bytes) }
    _ = report()
    bytes[18] = 1
    #expect(report().contains(.sliceMode(.a)))
    bytes[18] = 0
    bytes[12] = 0x82
    bytes[13] = 0x10
    let pressed = report()
    #expect(pressed.contains(.cue(.a, held: true)))
    #expect(pressed.contains(.pad(.a, 0, held: true, shifted: false)))
    #expect(pressed.contains(.pad(.a, 7, held: true, shifted: false)))
    bytes[12] = 0x02
    #expect(report().contains(.pad(.a, 0, held: false, shifted: false)))
    bytes[14] = 0x20
    #expect(report().contains(.cue(.a, held: false)))
    bytes[12] = 0
    #expect(!report().contains(.cue(.c, held: false)))
}

@Test func s4MK2UsesEightGridSlicesWithTrackAndLoopBoundaries() throws {
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let timing = BeatTiming(fixed: grid)
    let freeze = try #require(S4MK2SliceBank(timing: timing, origin: 2, beats: 4, frames: 144_000, looping: false))
    #expect(freeze.range(slot: 0) == 48_000..<60_000)
    #expect(freeze.range(slot: 7) == 132_000..<144_000)
    #expect(freeze.moved(groups: 1)?.range(slot: 0) == 48_000..<60_000)
    let loop = try #require(S4MK2SliceBank(timing: timing, origin: 1, beats: 2, frames: 144_000, looping: true))
    #expect(loop.range(slot: 7) == 66_000..<72_000)
}

@Test func s4MK2CueReleaseParksAndPlayKeepsTheDeckGoing() throws {
    let core = try SampleTransport(sampleRate: 48_000)
    let asset = try PCMAsset(interleavedStereo: .init(repeating: 0.2, count: 192_000), sampleRate: 48_000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let generation = try core.load(asset, deck: .c, grid: grid, synced: true)
    let start = SourceControl.performance(
        .touch, .c, generation, value: 24_000, end: 0, enabled: true, quantum: 0, touchRate: 1,
        followsPosition: true)
    try core.submit(start)
    _ = core.renderOffline(frames: 512)
    #expect(core.snapshot()?[.c].touchActive == true)
    try core.submit(.finishCueContact(deck: .c, generation: generation, cue: 24_000, continuePlaying: false))
    _ = core.renderOffline(frames: 512)
    let parked = try #require(core.snapshot()?[.c])
    #expect(parked.phase == .paused && parked.sourceFrame == 24_000 && parked.synced && !parked.touchActive)

    try core.submit(start)
    _ = core.renderOffline(frames: 512)
    try core.submit(.finishCueContact(deck: .c, generation: generation, cue: 24_000, continuePlaying: true))
    _ = core.renderOffline(frames: 512)
    let playing = try #require(core.snapshot()?[.c])
    #expect(playing.phase == .playing && playing.sourceFrame > 24_000 && playing.synced && !playing.touchActive)
}

@Test func s4MK2SliceFeedbackDistinguishesFreezeAndLoopAndShowsTheHeldPad() throws {
    let core = try SampleTransport(sampleRate: 48_000)
    let snapshot = try #require(core.snapshot())
    var feedback = S4MK2Lights.Feedback()
    feedback.sliceModes = [.a: false, .b: true]
    feedback.heldSlices = [.a: 1, .b: 6]
    let lights = S4MK2Lights.report(snapshot: snapshot, controls: .init(), feedback: feedback)
    #expect(lights[53] == 0 && lights[54] == 0 && lights[55] == 0x30)
    #expect(lights[58] == 0x7f)
    #expect(lights[65] == 0 && lights[66] == 0x30 && lights[67] == 0)
    #expect(lights[52 + 0x21 + 2] == 0x7f)
}

@Test func s4MK2MicVolumeUsesOnlyTheFactoryAnalogWord() {
    var controls = S4MK2Controls()
    var bytes = [UInt8](repeating: 0xff, count: 98)
    func levels() -> [Double] {
        controls.consume(bytes).compactMap { event in
            if case .micLevel(let level) = event { return level }
            return nil
        }
    }

    #expect(levels().isEmpty)
    bytes[34] = 0x00
    bytes[35] = 0x08
    #expect(levels() == [0.5])
    bytes[34] = 0x20
    #expect(levels().isEmpty)
    bytes[32] = 16
    bytes[33] = 0
    bytes[36] = 16
    bytes[37] = 0
    #expect(levels().isEmpty)
    bytes[34] = 16
    bytes[35] = 0
    #expect(levels() == [0])
    bytes[34] = 0xf0
    bytes[35] = 0x0f
    #expect(levels() == [1])
    #expect(levels().isEmpty)

    controls = .init()
    #expect(levels() == [1])
}
