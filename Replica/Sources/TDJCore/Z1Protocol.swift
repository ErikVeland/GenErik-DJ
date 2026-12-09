import Foundation

/// Original Z1 (17cc:1210) HID report facts, independently encoded from the Mixxx protocol notes.
/// This does not establish TDJ1's analogue response, takeover or iPad accessory protocol.
public struct Z1InputReport: Equatable, Sendable {
    public let controls: [UInt16]
    public let buttons: UInt8
    public init(bytes: [UInt8]) throws {
        guard bytes.count == 30, bytes[0] == 1 else { throw TransportError.invalid }
        controls = stride(from: 1, to: 29, by: 2).map { UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8 }
        guard controls.allSatisfy({ $0 <= 4095 }), bytes[29] & ~0x1f == 0 else { throw TransportError.invalid }
        buttons = bytes[29]
    }
    public var mode: Bool { buttons & 2 != 0 }
}

public struct Z1CrossfaderCalibration: Equatable, Sendable {
    public let minimum: UInt16
    public let maximum: UInt16
    public init(minimum: UInt16, maximum: UInt16) throws {
        guard minimum < maximum, maximum <= 4095 else { throw TransportError.invalid }
        self.minimum = minimum
        self.maximum = maximum
    }
    /// D2 payload is 32 bytes without its report ID. Last two words describe crossfader endpoints.
    public init(featureD2: [UInt8]) throws {
        guard featureD2.count == 32 else { throw TransportError.invalid }
        try self.init(
            minimum: UInt16(featureD2[28]) | UInt16(featureD2[29]) << 8,
            maximum: UInt16(featureD2[30]) | UInt16(featureD2[31]) << 8)
    }
    public func normalise(_ raw: UInt16) -> Double {
        min(1, max(0, (Double(raw) - Double(minimum)) / Double(maximum - minimum)))
    }
}

struct Z1MixerCalibration: Sendable {
    private struct Axis: Sendable {
        let lower: Int
        let upper: Int
        let centre: Int?

        func normalise(_ raw: UInt16) -> Double {
            let position = min(upper, max(lower, Int(raw)))
            guard let centre else {
                return Double(Float(position - lower) / Float(upper - lower))
            }
            let lowerDetent = centre - 32
            let upperDetent = centre + 32
            if position < lowerDetent {
                return Double(Float(position - lower) / Float(2 * (lowerDetent - lower)))
            }
            if position > upperDetent {
                return Double(0.5 + Float(position - upperDetent) / Float(2 * (upper - upperDetent)))
            }
            return 0.5
        }
    }

    private let axes: [Axis]

    init(_ bytes: [UInt8]) {
        axes = (0..<14).map { index in
            let offset = index < 11 ? 18 + 6 * index : 84 + 4 * (index - 11)
            let lower = (Self.word(bytes, at: offset) ?? 16) + 16
            let upper = (Self.word(bytes, at: offset + (index < 11 ? 4 : 2)) ?? 4080) - 16
            let hasDetent = index < 11 && index != 0 && index != 5
            let centre = hasDetent ? Self.word(bytes, at: offset + 2) ?? 2048 : nil
            if lower >= upper || centre.map({ $0 - 32 <= lower || $0 + 32 >= upper }) == true {
                return Axis(lower: 32, upper: 4064, centre: hasDetent ? 2048 : nil)
            }
            return Axis(lower: lower, upper: upper, centre: centre)
        }
    }

    static func word(_ bytes: [UInt8], at offset: Int) -> Int? {
        let word = Int(bytes[offset]) | Int(bytes[offset + 1]) << 8
        return word <= 4095 ? word : nil
    }

    func normalise(_ raw: UInt16, index: Int) -> Double {
        axes[index].normalise(raw)
    }
}

public enum Z1Action: Equatable, Sendable {
    case mixer(MixerParameter, Double, DeckID)
    case nativeEQ(DeckID, low: Double?, mid: Double?, high: Double?)
    case play(DeckID)
    case cue(DeckID)
    case filter(DeckID)
    case fxMode(DeckID)
    case nativeFilterFX(DeckID, position: Double, changesMode: Bool)
    case effectParameter(Double, DeckID)
    case effectToggle(DeckID)
}

public struct Z1ControlMapper: Sendable {
    public var calibration: Z1CrossfaderCalibration?
    private let mixerCalibration: Z1MixerCalibration?
    private var previous: Z1InputReport?
    public private(set) var fxDecks: Set<DeckID> = []
    public init(calibration: Z1CrossfaderCalibration? = nil) {
        self.calibration = calibration
        mixerCalibration = nil
    }
    init(mixerCalibration: Z1MixerCalibration?, crossfader: Z1CrossfaderCalibration?) {
        self.mixerCalibration = mixerCalibration
        calibration = crossfader
    }
    public mutating func reset() {
        previous = nil
        fxDecks = []
    }
    public mutating func consume(_ report: Z1InputReport) -> [Z1Action] {
        var actions: [Z1Action] = []
        var eq: [DeckID: (low: Double?, mid: Double?, high: Double?)] = [:]
        let rising = previous.map { report.buttons & ~$0.buttons } ?? 0
        if report.mode, mixerCalibration == nil {
            for (mask, deck) in [(UInt8(4), DeckID.a), (UInt8(8), DeckID.b)] where rising & mask != 0 {
                toggleFXMode(deck)
            }
        }
        for index in report.controls.indices where previous?.controls[index] != report.controls[index] {
            let raw = report.controls[index]
            let value: Double
            if let mixerCalibration {
                value = mixerCalibration.normalise(raw, index: index)
                if let previous, value == mixerCalibration.normalise(previous.controls[index], index: index) {
                    continue
                }
            } else {
                value = Double(raw) / 4095
            }
            let deck: DeckID = index < 5 ? .a : .b
            switch index {
            case 0, 5:
                let gain = mixerCalibration == nil ? pow(4, 2 * value - 1) : 2 * value
                actions.append(.mixer(.gain, gain, deck))
            case 1, 6:
                if mixerCalibration == nil { actions.append(.mixer(.high, 2 * value, deck)) }
                else { eq[deck, default: (nil, nil, nil)].high = 2 * value }
            case 2, 7:
                if mixerCalibration == nil { actions.append(.mixer(.mid, 2 * value, deck)) }
                else { eq[deck, default: (nil, nil, nil)].mid = 2 * value }
            case 3, 8:
                if mixerCalibration == nil { actions.append(.mixer(.low, 2 * value, deck)) }
                else { eq[deck, default: (nil, nil, nil)].low = 2 * value }
            case 4, 9:
                actions.append(
                    fxDecks.contains(deck) ? .effectParameter(value, deck) : .mixer(.filterX, 2 * value - 1, deck))
            case 10: actions.append(.mixer(.cueBlend, value, .a))
            case 11: actions.append(.mixer(.volume, value, .a))
            case 12: actions.append(.mixer(.volume, value, .b))
            case 13:
                if mixerCalibration != nil {
                    actions.append(.mixer(.crossfader, value, .a))
                } else if let calibration {
                    actions.append(.mixer(.crossfader, calibration.normalise(raw), .a))
                }
            default: break
            }
        }
        for deck in DeckID.primary {
            if let bands = eq[deck] {
                actions.append(.nativeEQ(deck, low: bands.low, mid: bands.mid, high: bands.high))
            }
        }
        // Connection establishes button state without firing buttons already held.
        if previous != nil {
            for (mask, deck) in [(UInt8(0x10), DeckID.a), (UInt8(1), DeckID.b)] where rising & mask != 0 {
                actions.append(report.mode ? .play(deck) : .cue(deck))
            }
            for (mask, deck) in [(UInt8(4), DeckID.a), (UInt8(8), DeckID.b)] where rising & mask != 0 {
                if let mixerCalibration {
                    if report.mode { toggleFXMode(deck) }
                    let index = deck == .a ? 4 : 9
                    let position = mixerCalibration.normalise(report.controls[index], index: index)
                    actions.append(.nativeFilterFX(deck, position: position, changesMode: report.mode))
                } else {
                    actions.append(
                        report.mode ? .fxMode(deck) : fxDecks.contains(deck) ? .effectToggle(deck) : .filter(deck))
                }
            }
        }
        previous = report
        return actions
    }

    private mutating func toggleFXMode(_ deck: DeckID) {
        if fxDecks.contains(deck) { fxDecks.remove(deck) } else { fxDecks.insert(deck) }
    }
}

public enum Z1OutputReport {
    /// Meter thresholds are a development choice; report positions are protocol facts.
    public static func bytes(
        snapshot: PlaybackSnapshot, mode: Bool, fxDecks: Set<DeckID> = [], enabledEffects: Set<DeckID> = [],
        sourceFrames: (a: UInt64?, b: UInt64?) = (nil, nil), lighting: ControllerPlaybackLights.Options = .init()
    ) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 22)
        bytes[0] = 0x80
        for (index, deck) in [DeckID.a, .b].enumerated() {
            let state = snapshot[deck].mixer
            let decibels = 20 * log10(max(1e-12, state.peak))
            for (segment, threshold) in [-30.0, -20, -12, -6, -3, 0, 3].enumerated() {
                bytes[1 + index * 7 + segment] = decibels >= threshold ? 0x7f : 0
            }
            bytes[15 + index] = state.cue ? 0x7f : 0x0a
            if fxDecks.contains(deck) {
                bytes[index == 0 ? 17 : 20] = enabledEffects.contains(deck) ? 0x7f : 0x0a
            } else {
                bytes[index == 0 ? 18 : 21] = state.filterEnabled ? 0x7f : 0x0a
            }
            applyPlaybackLights(
                to: &bytes, state: snapshot[deck], frameCount: index == 0 ? sourceFrames.a : sourceFrames.b,
                amberIndex: index == 0 ? 17 : 20, blueIndex: index == 0 ? 18 : 21, lighting: lighting)
        }
        bytes[19] = mode ? 0x7f : 0x0a
        return bytes
    }

    private static func applyPlaybackLights(
        to bytes: inout [UInt8], state: DeckPlaybackSnapshot, frameCount: UInt64?, amberIndex: Int, blueIndex: Int,
        lighting: ControllerPlaybackLights.Options
    ) {
        guard let lights = ControllerPlaybackLights.levels(state: state, frameCount: frameCount, options: lighting) else { return }
        let blueBase = bytes[blueIndex] == 0x7f ? 0x50 : Double(bytes[blueIndex])
        let bluePeak = bytes[blueIndex] == 0x7f ? 0x7f : blueBase + 0x30
        if let amber = lights.amber {
            let amberBase = bytes[amberIndex] == 0x7f ? 0x20 : Double(bytes[amberIndex])
            bytes[amberIndex] = brightness(base: amberBase, peak: 0x7f, pulse: amber)
            if lighting.pulse { bytes[blueIndex] = brightness(base: 0, peak: 0x18, pulse: lights.blue) }
        } else {
            bytes[blueIndex] = brightness(base: blueBase, peak: bluePeak, pulse: lights.blue)
        }
    }

    private static func brightness(base: Double, peak: Double, pulse: Double) -> UInt8 {
        UInt8((base + (peak - base) * pulse).rounded())
    }
}


// The transport supplies phase and remaining time to each controller's light encoder.
public enum ControllerPlaybackLights {
    public struct Options: Codable, Equatable, Sendable {
        public var pulse: Bool
        public var warning: Bool

        public init(pulse: Bool = true, warning: Bool = true) {
            self.pulse = pulse
            self.warning = warning
        }
    }

    public static func levels(
        state: DeckPlaybackSnapshot, frameCount: UInt64?, options: Options = .init()
    ) -> (blue: Double, amber: Double?)? {
        guard options.pulse || options.warning, state.phase == .playing, !state.touchActive, !state.braking, state.performanceRate == 1,
            state.speed.isFinite, state.speed > 0, let timing = state.timing
        else { return nil }
        let beat = timing.beat(atFrame: state.sourceFrame)
        guard beat.isFinite else { return nil }

        let beatRemaining = 1 - (beat - floor(beat))
        let blue = beatRemaining * (0.25 + 0.75 * beatRemaining)
        let normal: (blue: Double, amber: Double?)? = options.pulse ? (blue, nil) : nil
        guard options.warning, !state.loopEnabled, let frameCount, frameCount > 0 else { return normal }
        let remaining: Double
        if state.synced, state.adaptiveMap != nil {
            remaining = (timing.beat(atFrame: Double(frameCount)) - beat) * 60 / (state.sourceBPM * state.speed)
        } else {
            remaining = (Double(frameCount) - state.sourceFrame) / (timing.fixed.sampleRate * state.speed)
        }
        guard remaining.isFinite, remaining > 0, remaining <= 30 else { return normal }
        let beatsPerPulse = remaining <= 10 ? 1.0 : 4.0
        let amber = pulse(phase: (beat - Double(timing.downbeatOffset)) / beatsPerPulse, width: 0.5)
        if !options.pulse { return amber > 0.03 ? (0, amber) : nil }
        return (pulse(phase: beat, width: 0.2), amber)
    }

    private static func pulse(phase: Double, width: Double) -> Double {
        let position = phase - floor(phase)
        guard position < width else { return 0 }
        return 0.5 * (1 + cos(.pi * position / width))
    }
}
