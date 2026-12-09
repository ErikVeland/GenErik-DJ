import TDJCore

struct MixerEQUpdate: Equatable {
    var low: Double?
    var mid: Double?
    var high: Double?

    var isEmpty: Bool { low == nil && mid == nil && high == nil }

    func replacing(_ earlier: MixerEQUpdate) -> MixerEQUpdate {
        .init(low: low ?? earlier.low, mid: mid ?? earlier.mid, high: high ?? earlier.high)
    }
}

/// Accepted fader targets can precede both audio snapshots and screen updates.
@MainActor final class MixerFaderInputValues {
    private struct Values {
        var volume: Double?, low: Double?, mid: Double?, high: Double?, gain: Double?
        func value(_ parameter: MixerParameter) -> Double? {
            switch parameter {
            case .volume: volume
            case .low: low
            case .mid: mid
            case .high: high
            case .gain: gain
            default: nil
            }
        }
        mutating func accept(_ parameter: MixerParameter, value: Double) {
            switch parameter {
            case .volume: volume = value
            case .low: low = value
            case .mid: mid = value
            case .high: high = value
            case .gain: gain = value
            default: break
            }
        }
    }
    private var a = Values(), b = Values()
    private(set) var crossfader: Double?
    func accept(_ parameter: MixerParameter, value: Double, deck: DeckID) {
        let upper: Double
        switch parameter {
        case .volume, .crossfader: upper = 1
        case .low, .mid, .high: upper = 2
        case .gain: upper = 4
        default: return
        }
        guard value.isFinite, (0...upper).contains(value) else { return }
        if parameter == .crossfader {
            crossfader = value
            return
        }
        switch deck {
        case .a: a.accept(parameter, value: value)
        case .b: b.accept(parameter, value: value)
        case .c: c.accept(parameter, value: value)
        case .d: d.accept(parameter, value: value)
        }
    }
    private var c = Values()
    private var d = Values()

    func value(_ parameter: MixerParameter, deck: DeckID) -> Double? {
        switch deck {
        case .a: a.value(parameter)
        case .b: b.value(parameter)
        case .c: c.value(parameter)
        case .d: d.value(parameter)
        }
    }
}

extension ReplicaModel {
    func applyS4MK2Gain(deck: DeckID, detents: Int?) {
        guard let detents else {
            submitMixer(.gain, value: 1, deck: deck)
            return
        }
        let current = mixerFaderInputs.value(.gain, deck: deck) ?? playback.core.snapshot()?[deck].mixer.gain ?? 1
        let step: Float = detents > 0 ? 0.1 : -0.1
        submitMixer(.gain, value: Double(min(4, max(0, Float(current) + step))), deck: deck)
    }

    func mixerFaderValue(_ parameter: MixerParameter, deck: DeckID) -> Double? {
        if parameter == .crossfader { return mixerFaderInputs.crossfader ?? controlDisplay.crossfader }
        if let value = mixerFaderInputs.value(parameter, deck: deck) { return value }
        let display = controlDisplay[deck].mixer
        switch parameter {
        case .volume: return display.volume
        case .low: return display.low
        case .mid: return display.mid
        case .high: return display.high
        default: return nil
        }
    }
}
