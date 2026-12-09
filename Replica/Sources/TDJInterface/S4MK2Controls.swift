import Foundation
import TDJCore

enum S4MK2AccessoryProtocol {
    static let identifier = "com.native-instruments.traktordj.kontrols4mk2"
    static let inputBytes = 98

    static func startup() -> NIControllerCalibrationStartup {
        .init(lastCalibration: 0xd5, inputBytes: inputBytes)
    }

    static func feedback(_ report: [UInt8]) throws -> [UInt8] {
        guard report.first == 0x83, report.count == 175 else { throw TransportError.invalid }
        return [0xb3, 0xc3, 0, 175, 0] + report
    }
}

struct NIControllerCalibrationStartup {
    let lastCalibration: UInt8
    let inputBytes: Int
    private var expected: UInt8 = 0xd0
    private(set) var ready = false

    init(lastCalibration: UInt8, inputBytes: Int) {
        self.lastCalibration = lastCalibration
        self.inputBytes = inputBytes
    }

    mutating func consume(_ frame: Z1AccessoryProtocol.Frame) throws -> UInt8? {
        switch frame.reportID {
        case 0xd0...lastCalibration:
            guard frame.payload.count == 32 else { throw TransportError.invalid }
            guard frame.reportID == expected else { return nil }
            expected = expected == lastCalibration ? 1 : expected + 1
            return expected
        case 1:
            guard frame.payload.count == inputBytes else { throw TransportError.invalid }
            ready = expected == 1
        default: break
        }
        return nil
    }
}

struct NIControllerPotCalibration {
    let minimum: Int
    let center: Int?
    let maximum: Int

    func position(_ value: Int) -> Double {
        let value = min(maximum, max(minimum, value))
        guard let center else { return Double(value - minimum) / Double(maximum - minimum) }
        return value < center
            ? Double(value - minimum) / Double(center - minimum) * 0.5
            : 0.5 + Double(value - center) / Double(maximum - center) * 0.5
    }

    func s4Position(_ value: Int, centered: Bool) -> Double {
        let lower = minimum + 16
        let upper = maximum - 16
        guard upper > lower else { return position(value) }
        let value = min(upper, max(lower, value))
        guard centered, let center, lower < center - 32, center + 32 < upper else {
            return Double(Float(value - lower) / Float(upper - lower))
        }
        if value < center - 32 {
            return Double(Float(value - lower) / Float(2 * (center - 32 - lower)))
        }
        if value > center + 32 {
            return Double(0.5 + Float(value - center - 32) / Float(2 * (upper - center - 32)))
        }
        return 0.5
    }
}

struct NIControllerTempoFader {
    private var lastRaw: Int?
    private var acceptedPosition: Float?

    mutating func delta(_ raw: Int, calibration: NIControllerPotCalibration?) -> Double? {
        guard raw <= 4095, raw != lastRaw else { return nil }
        let minimum = (calibration?.minimum ?? 0) + 16
        let maximum = (calibration?.maximum ?? 4095) - 16
        guard maximum > minimum else { return nil }
        lastRaw = raw
        let clipped = min(maximum, max(minimum, raw))
        let calibrated = Float(clipped - minimum) / Float(maximum - minimum)
        let position = -(2 * calibrated - 1)
        guard let previous = acceptedPosition else {
            acceptedPosition = position
            return nil
        }
        let change = position - previous
        guard abs(Double(change)) >= 0.001 else { return nil }
        acceptedPosition = position
        return Double(change) * 8
    }
}

enum S4MK2Event: Equatable {
    case action(ControllerAction, DeckID, Double)
    case pot(ControllerAction, DeckID, Double)
    case micLevel(Double)
    case layer(DeckID)
    case bendEnd(DeckID)
    case stripeBegin(DeckID)
    case stripeMove(DeckID, ticks: Int, platterHeld: Bool)
    case native(NativeTraktorEvent)
    case gain(DeckID, Int?)
    case eq(DeckID, MixerEQUpdate)
    case filter(DeckID, Int?)
    case loopMark(DeckID, end: Bool)
    case loopRecall(DeckID, stop: Bool)
    case sliceMode(DeckID)
    case pad(DeckID, Int, held: Bool, shifted: Bool)
    case cue(DeckID, held: Bool)
    case cueLatch(DeckID)
    case masterTempo(Int)
    case gridToggle(DeckID)
    case gridMove(DeckID, ticks: Int, platterHeld: Bool)
    case gridDownbeat(DeckID, Int)
    case gridTempoFactor(DeckID, Float)
    case gridReset(DeckID)
    case gridLockToggle(DeckID)
    case loopSet(DeckID)
    case tempoReset(DeckID)
    case tempoPickup(DeckID, Double)
    case tempoDelta(DeckID, Double)
    case scratchRate(DeckID, Double, coasting: Bool, encoderPosition: Int64? = nil)
    case scratchLift(DeckID)
    case scratchRelease(DeckID, Double, encoderPosition: Int64)
    case scratchEnd(DeckID)
    case clockMaster(DeckID?)
    case browseMode(Bool)
    case copyTarget(S4MK1CopyTarget)
    case copyEnd
    case loopRecorder(PerformanceLoopRecorderAction)
    case fxMode(Int, snapshot: Bool)
    case fxSelect(Int, Int?)
    case record
    case preview
    case quantize
    case snap
    case fxAssign(Int, DeckID)
    case fxPanel(DeckPanelShortcut, DeckID)
    case fxEnable(Int, Int?)
    case fxPot(Int, Int, Double)
}

struct S4MK2Controls {
    private struct StripeWheelClock {
        private var timestamp = 0
        private var lastMotion: ContinuousClock.Instant?
        private var samples = SIMD8<Float>.zero
        private var sampleCount = 0
        private var rate: Float = 0
        private var coastArmed = false

        mutating func expire(at now: ContinuousClock.Instant, held: Bool) {
            guard let lastMotion, now - lastMotion >= .milliseconds(30) else { return }
            self.lastMotion = nil
            samples = .zero
            rate = 0
            if !held { coastArmed = false }
        }

        mutating func move(
            _ ticks: Int, timestamp: Int, alternateClock: Bool, at now: ContinuousClock.Instant, held: Bool
        ) -> Bool {
            let elapsed = timestamp - self.timestamp
            self.timestamp = timestamp
            lastMotion = now
            let period = alternateClock ? 1.0 / 96_000 : 1.0 / 88_200
            let reading = Float(ticks) / (Float(Double(elapsed) * period) * 555)
            samples = SIMD8(reading, samples[0], samples[1], samples[2], samples[3], 0, 0, 0)
            sampleCount = min(5, sampleCount + 1)
            rate = (samples[0] + samples[1] + samples[2] + samples[3] + samples[4]) / Float(sampleCount)
            if coastArmed && !held && abs(rate) <= 1 {
                coastArmed = false
                return false
            }
            return rate != 0
        }

        mutating func contactChanged(held: Bool) {
            if held || abs(rate) <= 3 { coastArmed = held }
        }
    }

    private static let calibrationOrder = [
        28, 29, 30, 31, 32, 33, 34, 35, 11, 15, 19, 23, 10, 14, 18, 22, 9, 13, 17, 21, 8, 12, 16, 20, 7,
    ]
    private static let linearCalibrationOrder = [24, 25, 26, 27, 1, 2, 0]
    private static let defaultCalibration = NIControllerPotCalibration(minimum: 16, center: 2048, maximum: 4080)
    private static let mixer: [(DeckID, Int, Int)] = [
        (.a, 0x37, 0x17), (.b, 0x39, 0x1f), (.c, 0x3b, 0x27), (.d, 0x3d, 0x2f),
    ]

    private var calibrationBytes: [UInt8] = []
    private var calibration: [Int: NIControllerPotCalibration] = [:]
    private var previous: [UInt8]?
    private var stripeWheelClocks = [StripeWheelClock(), StripeWheelClock()]
    private var tempoFaders = [NIControllerTempoFader(), NIControllerTempoFader()]
    private(set) var layers = DeckID.primary
    private var cueHeld: Set<DeckID> = []
    private(set) var touched: Set<DeckID> = []
    private(set) var bent: Set<DeckID> = []
    private(set) var shifts: Set<DeckID> = []
    private(set) var gridEditing: Set<DeckID> = []
    private var gridSyncPresses: [DeckID: ContinuousClock.Instant] = [:]
    private var gridPolls: [DeckID: ContinuousClock.Instant] = [:]

    func cueButtonHeld(on side: Int) -> Bool {
        previous.map { $0[side == 0 ? 12 : 11] & 2 != 0 } ?? false
    }

    mutating func addCalibration(_ frame: Z1AccessoryProtocol.Frame) {
        guard (0xd0...0xd5).contains(frame.reportID), frame.payload.count == 32,
            Int(frame.reportID - 0xd0) * 32 == calibrationBytes.count
        else { return }
        calibrationBytes.append(contentsOf: frame.payload)
        guard frame.reportID == 0xd5 else { return }

        func valid(_ minimum: Int, _ maximum: Int) -> Bool { minimum < maximum && maximum <= 4095 }
        for (index, pot) in Self.calibrationOrder.enumerated() {
            let offset = 14 + index * 6
            let minimum = Self.word(calibrationBytes, offset)
            let center = Self.word(calibrationBytes, offset + 2)
            let maximum = Self.word(calibrationBytes, offset + 4)
            if valid(minimum, maximum) {
                calibration[pot] = .init(
                    minimum: minimum, center: minimum < center && center < maximum ? center : nil, maximum: maximum)
            }
        }
        for (index, pot) in Self.linearCalibrationOrder.enumerated() {
            let offset = 164 + index * 4
            let minimum = Self.word(calibrationBytes, offset)
            let maximum = Self.word(calibrationBytes, offset + 2)
            if valid(minimum, maximum) { calibration[pot] = .init(minimum: minimum, center: nil, maximum: maximum) }
        }
        tempoFaders = [NIControllerTempoFader(), NIControllerTempoFader()]
        calibrationBytes.removeAll()
    }

    mutating func pollGridWrites(now: ContinuousClock.Instant = .now) -> [DeckID] {
        layers.filter { deck in
            guard gridEditing.contains(deck) else { return false }
            guard let last = gridPolls[deck] else {
                gridPolls[deck] = now
                return false
            }
            guard last.duration(to: now) > .seconds(2) else { return false }
            gridPolls[deck] = now
            return true
        }
    }

    mutating func consume(
        _ bytes: [UInt8], navigatingStripeDecks: Set<DeckID> = [], now: ContinuousClock.Instant = .now,
        canStartStripe: (DeckID) -> Bool = { _ in false }
    ) -> [S4MK2Event] {
        guard bytes.count == S4MK2AccessoryProtocol.inputBytes else { return [] }
        let last = previous
        previous = bytes
        guard last != bytes else { return [] }
        var events: [S4MK2Event] = []

        func held(_ offset: Int, _ mask: UInt8) -> Bool { bytes[offset - 1] & mask != 0 }
        func pressed(_ offset: Int, _ mask: UInt8) -> Bool {
            guard let last else { return false }
            return held(offset, mask) && last[offset - 1] & mask == 0
        }
        func encoder(_ offset: Int, _ shift: Int) -> Int {
            guard let last else { return 0 }
            let index = offset + 19
            return Self.delta(Int(bytes[index] >> shift & 15), Int(last[index] >> shift & 15), modulus: 16)
        }
        func calibratedPot(_ offset: Int, centered: Bool = true) -> Double? {
            let index = offset + 19
            let raw = Self.word(bytes, index)
            let previousRaw = last.map { Self.word($0, index) }
            guard raw <= 4095, raw != previousRaw else { return nil }
            let range = calibration[(offset - 7) / 2] ?? Self.defaultCalibration
            let value = range.s4Position(raw, centered: centered)
            if let previousRaw, previousRaw <= 4095, range.s4Position(previousRaw, centered: centered) == value {
                return nil
            }
            return value
        }
        var wheelTicks = SIMD2<Int>.zero
        for (side, deck) in layers.enumerated() {
            let mask: UInt8 = side == 0 ? 1 : 2
            let wasHeld = (last?[16] ?? 0) & mask != 0
            let isHeld = bytes[16] & mask != 0
            stripeWheelClocks[side].expire(at: now, held: wasHeld)
            if let last {
                let wheel = Self.wheel(bytes, side * 4)
                let before = Self.wheel(last, side * 4)
                let movement = (wheel & 1023) - (before & 1023)
                let ticks = abs(movement) <= 512 ? movement : Self.delta(wheel & 1023, before & 1023, modulus: 1024)
                if ticks != 0 {
                    let send = stripeWheelClocks[side].move(
                        ticks, timestamp: wheel >> 10, alternateClock: bytes[19] & 0x80 != 0, at: now, held: wasHeld)
                    if gridEditing.contains(deck) {
                        if send { events.append(.gridMove(deck, ticks: ticks, platterHeld: wasHeld)) }
                    } else if navigatingStripeDecks.contains(deck) {
                        if send { events.append(.stripeMove(deck, ticks: ticks, platterHeld: wasHeld)) }
                    } else {
                        wheelTicks[side] = ticks
                    }
                }
            }
            if wasHeld != isHeld { stripeWheelClocks[side].contactChanged(held: isHeld) }
        }

        shifts.removeAll(keepingCapacity: true)
        for side in layers.indices {
            let left = side == 0
            let channel = left ? 0x0f : 0x0a
            let transport = left ? 0x0d : 0x0c
            let remix = left ? 0x0e : 0x0b
            let touch: ControllerAction = left ? .jogTouchA : .jogTouchB
            let old = layers[side]
            let switched = pressed(channel, 0x20)
            if switched {
                if cueHeld.remove(old) != nil { events.append(.cue(old, held: false)) }
                if touched.remove(old) != nil { events.append(.action(touch, old, 0)) }
                if bent.remove(old) != nil { events.append(.bendEnd(old)) }
                gridSyncPresses[old] = nil
                gridPolls[old] = nil
                if gridEditing.remove(old) != nil { events.append(.native(.gridEnd(old))) }
                layers[side] = left ? (old == .a ? .c : .a) : (old == .b ? .d : .b)
                events.append(.layer(layers[side]))
                tempoFaders[side] = NIControllerTempoFader()
            }
            let deck = layers[side]
            let shifted = held(transport, 0x08)
            let transportShifted = last.map { $0[transport - 1] & 8 != 0 } ?? false
            let navigating = !switched && navigatingStripeDecks.contains(deck)
            if shifted { shifts.insert(deck) }

            let tempoCalibration = calibration[side + 1] ?? Self.defaultCalibration
            if let delta = tempoFaders[side].delta(Self.word(bytes, 28 + side * 2), calibration: tempoCalibration) {
                events.append(.tempoDelta(deck, delta))
            }
            if pressed(channel, 0x10) {
                events.append(.native(shifted ? .eject(deck) : .browser(.load(deck))))
            }
            if pressed(transport, 2) {
                if shifted {
                    events.append(.native(.park(deck, atCue: false)))
                } else {
                    cueHeld.insert(deck)
                    events.append(.cue(deck, held: true))
                }
            }
            let playPressed = pressed(transport, 1)
            if playPressed {
                // TDJ1 reads Shift after Play and Sync in the same report.
                if transportShifted {
                    events.append(.action(left ? .keylockA : .keylockB, deck, 1))
                } else {
                    events.append(!navigating && cueHeld.contains(deck)
                        ? .cueLatch(deck) : .action(left ? .playA : .playB, deck, 1))
                }
            }
            if !held(transport, 2), cueHeld.remove(deck) != nil { events.append(.cue(deck, held: false)) }
            if pressed(transport, 4) {
                if gridEditing.remove(deck) != nil {
                    gridSyncPresses[deck] = nil
                    gridPolls[deck] = nil
                    events.append(.native(.gridEnd(deck)))
                } else if transportShifted {
                    if touched.remove(deck) != nil { events.append(.action(touch, deck, 0)) }
                    if bent.remove(deck) != nil { events.append(.bendEnd(deck)) }
                    gridEditing.insert(deck)
                    gridSyncPresses[deck] = now
                    events.append(.gridToggle(deck))
                } else {
                    events.append(.action(left ? .syncA : .syncB, deck, 1))
                }
            }
            if !held(transport, 4), let press = gridSyncPresses.removeValue(forKey: deck),
                press.duration(to: now) > .milliseconds(400), gridEditing.remove(deck) != nil
            {
                gridPolls[deck] = nil
                events.append(.native(.gridEnd(deck)))
            }
            let editing = gridEditing.contains(deck)
            if pressed(remix, 1) { events.append(.action(left ? .keylockA : .keylockB, deck, 1)) }
            if pressed(remix, 2) { events.append(.native(.flux(deck))) }
            if pressed(remix, 4) { events.append(.loopMark(deck, end: false)) }
            if pressed(remix, 8) { events.append(.loopMark(deck, end: true)) }
            if pressed(0x13, left ? 0x02 : 0x10) {
                events.append(shifted ? .tempoReset(deck) : .loopSet(deck))
            }
            if pressed(0x13, left ? 0x01 : 0x08) {
                events.append(shifted ? .loopRecall(deck, stop: true) : .sliceMode(deck))
            }
            if let last, !switched {
                for slot in 0..<8 {
                    let offset = slot < 4 ? transport : remix
                    let mask = UInt8(0x80 >> (slot % 4))
                    let down = held(offset, mask)
                    guard down != (last[offset - 1] & mask != 0) else { continue }
                    if editing, slot < 4 {
                        if down, !shifted || held(transport, 4) {
                            events.append(.gridDownbeat(deck, slot))
                        } else if down, slot < 2 {
                            events.append(.gridTempoFactor(deck, slot == 0 ? 0.5 : 2))
                        } else if down, slot == 2 {
                            events.append(.gridReset(deck))
                        } else if down, slot == 3 {
                            events.append(.gridLockToggle(deck))
                        }
                    } else {
                        events.append(.pad(deck, slot, held: down, shifted: shifted))
                    }
                }
            }
            let move = encoder(left ? 1 : 2, left ? 0 : 4)
            let size = encoder(left ? 1 : 3, left ? 4 : 0)
            if move != 0 { events.append(.native(.move(deck, move, shifted: shifted))) }
            if size != 0 { events.append(.native(.loopSize(deck, size, shifted: shifted))) }

            let touchMask: UInt8 = left ? 1 : 2
            let release = touched.contains(deck) && !held(0x11, touchMask)
            var startedStripe = false
            if release {
                touched.remove(deck)
                events.append(.action(touch, deck, 0))
            } else if pressed(0x11, touchMask), !switched, !editing, !navigating {
                if shifted && !playPressed && canStartStripe(deck) {
                    if bent.remove(deck) != nil { events.append(.bendEnd(deck)) }
                    events.append(.stripeBegin(deck))
                    startedStripe = true
                } else {
                    touched.insert(deck)
                    events.append(.action(touch, deck, 1))
                }
            }
            guard let last, !release, !switched, !editing, !navigating, !startedStripe else { continue }
            let ticks = wheelTicks[side]
            guard ticks != 0 else { continue }
            if touched.contains(deck) {
                let wheel = Self.wheel(bytes, side * 4)
                let before = Self.wheel(last, side * 4)
                let elapsed = ((wheel >> 10) - (before >> 10)) & 0x3fffff
                if (1...25_000).contains(elapsed) {
                    let rate = min(4, max(-4, Double(ticks) * 300 / Double(elapsed)))
                    events.append(.action(left ? .jogA : .jogB, deck, 0.5 + rate / 8))
                }
            } else if !held(0x11, touchMask) {
                bent.insert(deck)
                events.append(.action(left ? .wheelJogA : .wheelJogB, deck, min(1, max(0, 0.5 + Double(ticks) / 32))))
            }
        }

        let gainButtons: [UInt8] = [0x20, 0x40, 0x10, 0x80]
        for (index, (deck, _, _)) in Self.mixer.enumerated() where pressed(0x11, gainButtons[index]) {
            events.append(.gain(deck, nil))
        }
        for (index, (deck, fader, eq)) in Self.mixer.enumerated() {
            let left = deck.leftSide
            if let value = calibratedPot(fader, centered: false) {
                events.append(.pot(left ? .levelA : .levelB, deck, value))
            }
            let bands = MixerEQUpdate(
                low: calibratedPot(eq + 4).map { 2 * $0 },
                mid: calibratedPot(eq + 2).map { 2 * $0 },
                high: calibratedPot(eq).map { 2 * $0 })
            if !bands.isEmpty { events.append(.eq(deck, bands)) }
            if let value = calibratedPot(eq + 6) { events.append(.pot(left ? .filterA : .filterB, deck, value)) }
            let outer = index >= 2
            if pressed(left ? 0x0f : 0x0a, outer ? 0x80 : 0x40) {
                events.append(.action(left ? .cueA : .cueB, deck, 1))
            }
            let gain = encoder([3, 4, 4, 5][index], index.isMultiple(of: 2) ? 4 : 0)
            if gain != 0 {
                events.append(.gain(deck, gain == -8 ? 8 : gain))
            }
            for unit in 0..<2
            where pressed(left ? 0x12 : 0x10, [[2, 1], [0x80, 0x40], [8, 4], [0x20, 0x10]][index][unit]) {
                if shifts.contains(layers[left ? 0 : 1]) {
                    events.append(.fxAssign(unit, deck))
                } else {
                    events.append(.fxPanel(unit == 0 ? .effects : .equalizer, deck))
                }
            }
        }
        if let value = calibratedPot(0x07, centered: false) { events.append(.pot(.crossfader, .a, value)) }
        if let value = calibratedPot(0x0d) { events.append(.pot(.cueMix, .a, value)) }
        // NI's factory PotiMicVol is analog control 4.
        if let value = calibratedPot(0x0f) { events.append(.micLevel(value)) }
        let browse = encoder(2, 0)
        if browse != 0 {
            events.append(
                held(0x0f, 2) ? .masterTempo(browse) : .native(.browser(.move(browse, groups: !shifts.isEmpty))))
        }
        if pressed(0x13, 4) { events.append(.native(.browserView)) }
        if pressed(0x0f, 1) { events.append(.preview) }
        if pressed(0x0f, 4) { events.append(.record) }
        if pressed(0x0a, 8) { events.append(.quantize) }
        if pressed(0x0a, 2) { events.append(.snap) }

        for unit in 0..<2 {
            let buttons = unit == 0 ? 0x12 : 0x10
            let mask: UInt8 = unit == 0 ? 0x80 : 8
            if pressed(0x11, unit == 0 ? 0x08 : 0x04) {
                events.append(.fxMode(unit, snapshot: shifts.contains(layers[unit])))
            }
            if pressed(buttons, mask) { events.append(.fxEnable(unit, nil)) }
            for slot in 0..<3 where pressed(buttons, mask >> (slot + 1)) { events.append(.fxEnable(unit, slot)) }
            for knob in 0..<4 {
                if let value = calibratedPot(0x3f + unit * 8 + knob * 2) {
                    events.append(.fxPot(unit, knob, value))
                }
            }
        }
        return events
    }

    private static func word(_ bytes: [UInt8], _ index: Int) -> Int {
        Int(bytes[index]) | Int(bytes[index + 1]) << 8
    }

    private static func wheel(_ bytes: [UInt8], _ index: Int) -> Int {
        word(bytes, index) | word(bytes, index + 2) << 16
    }

    private static func delta(_ value: Int, _ previous: Int, modulus: Int) -> Int {
        ((value - previous + modulus / 2) & (modulus - 1)) - modulus / 2
    }
}
