import Observation
import TDJCore

enum WaveformPreparation: Equatable {
    case audio, waveform
}

/// Both decks can display sections for the same recording.
@MainActor final class TrackArrangementValues {
    @Observable fileprivate final class Slot {
        var value: TrackArrangement?
    }
    private var slots: [String: Slot] = [:]

    private func slot(for id: String) -> Slot {
        if let existing = slots[id] { return existing }
        let added = Slot()
        slots[id] = added
        return added
    }

    subscript(_ id: String) -> TrackArrangement? {
        get { slot(for: id).value }
        set { slot(for: id).value = newValue }
    }
}

/// Each deck has its own observation key. Reading one value does not subscribe to the other decks.
@MainActor public final class DeckLoadValues<Value> {
    @Observable fileprivate final class Slot {
        var value: Value?
    }
    private let slots = Dictionary(uniqueKeysWithValues: DeckID.allCases.map { ($0, Slot()) })
    private let same: ((Value, Value) -> Bool)?
    private let changed: ((DeckID) -> Void)?

    init(same: ((Value, Value) -> Bool)? = nil, changed: ((DeckID) -> Void)? = nil) {
        self.same = same
        self.changed = changed
    }

    public internal(set) subscript(_ deck: DeckID) -> Value? {
        get { slots[deck]?.value }
        set {
            guard let slot = slots[deck] else { return }
            if newValue == nil && slot.value == nil { return }
            if let same, let old = slot.value, let newValue, same(old, newValue) { return }
            slot.value = newValue
            changed?(deck)
        }
    }

    public var isEmpty: Bool { slots.values.allSatisfy { $0.value == nil } }
    var values: [Value] { slots.values.compactMap(\.value) }
    func removeAll() {
        for deck in DeckID.allCases { self[deck] = nil }
    }
}
