import TDJCore

/// The first endpoint class that can deliver every mapped action without the UI.
struct ControllerMIDICueRoute: Sendable {
    struct Input: Hashable, Sendable {
        let group: UInt8
        let channel: UInt8
        let number: UInt8

        init(group: UInt8, channel: UInt8, number: UInt8) {
            self.group = group
            self.channel = channel
            self.number = number
        }

        init?(_ message: ControllerMIDIMessage) {
            guard message.kind == .note, message.parameter == nil, message.noteNumber == nil,
                message.group < 16, message.channel < 16, message.number < 128,
                message.maximum == 127 || message.maximum == 65535,
                (0...message.maximum).contains(message.value) else { return nil }
            self.init(group: message.group, channel: message.channel, number: message.number)
        }
    }

    private let decks: [Input: DeckID]
    private var pressed: Set<Input> = []

    init?(bindings: [ControllerBinding]) {
        guard !bindings.isEmpty else { return nil }
        var decks: [Input: DeckID] = [:]
        for binding in bindings {
            guard let input = Self.input(for: binding), decks[input] == nil else { return nil }
            decks[input] = binding.action.deck
        }
        self.decks = decks
    }

    static func input(for binding: ControllerBinding) -> Input? {
        guard binding.action == .cueA || binding.action == .cueB,
            binding.kind == .note, binding.mode == .absolute,
            binding.umpGroup < 16, binding.channel < 16, binding.number < 128,
            binding.parameter == nil, binding.noteNumber == nil, binding.targetDeck == nil,
            binding.inverted != true, !binding.isShifted, binding.layerIndependent != true,
            binding.anyChannel != true, binding.argument == nil, binding.releaseOnly != true,
            binding.requiredMode == nil, binding.shiftChannel == nil, binding.shiftInput == nil,
            binding.holdInput == nil, binding.lowNumber == nil, binding.pulse != true,
            binding.requiresTouch != true, binding.directionStep == nil, binding.deckBank == nil
        else { return nil }
        return .init(group: binding.umpGroup, channel: binding.channel, number: binding.number)
    }

    /// Receipt indices are scoped to this exact decoded frame. Even a held or
    /// released note gets a receipt, so the UI must never emit a second toggle.
    /// Rejected commands are reported by the ingress and never replayed by UI.
    /// A new command requires a new release-to-press edge.
    mutating func consume(_ messages: [ControllerMIDIMessage], submit: (DeckID) throws -> Void) -> [Int: DeckID] {
        var receipts: [Int: DeckID] = [:]
        for (index, message) in messages.enumerated() {
            guard let input = Input(message), let deck = decks[input] else { continue }
            if message.isNoteOff {
                pressed.remove(input)
            } else if !pressed.contains(input) {
                pressed.insert(input)
                do {
                    try submit(deck)
                } catch {
                    // The ingress independently reports rejection. Consume the
                    // edge even on failure, so neither a held note nor the UI
                    // can replay the rejected press.
                }
            }
            receipts[index] = deck
        }
        return receipts
    }
}
