import Observation
import TDJCore

enum WaveformPreparation: Equatable {
    case audio, waveform
}

struct ArrangementSource: Hashable, Sendable {
    let trackID: String
    let audio: AnalysisAudioIdentity
}

extension Track {
    var arrangementSource: ArrangementSource? {
        guard nativeSourceNeedsAnalysis != true, !analysis.configurationID.hasPrefix("native-refresh-")
        else { return nil }
        return .init(trackID: id, audio: .init(analysis))
    }
}

/**
 * Shares section observation between decks with the same recording.
 */
@MainActor final class TrackArrangementValues {
    @Observable fileprivate final class Slot {
        var value: TrackArrangement?
    }
    private var slots: [ArrangementSource: Slot] = [:]
    var isEmpty: Bool { slots.isEmpty }

    private func slot(for source: ArrangementSource) -> Slot {
        if let existing = slots[source] { return existing }
        let added = Slot()
        slots[source] = added
        return added
    }

    subscript(_ source: ArrangementSource) -> TrackArrangement? {
        get { slot(for: source).value }
        set { slot(for: source).value = newValue }
    }

    subscript(_ track: Track) -> TrackArrangement? {
        get { track.arrangementSource.flatMap { self[$0] } }
        set {
            if let source = track.arrangementSource { self[source] = newValue }
        }
    }

    func remove(where shouldRemove: (ArrangementSource) -> Bool) -> [ArrangementSource] {
        let removed = slots.keys.filter(shouldRemove)
        for source in removed {
            slots.removeValue(forKey: source)?.value = nil
        }
        return removed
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
