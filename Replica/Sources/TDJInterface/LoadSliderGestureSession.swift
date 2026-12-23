import TDJCore

struct TallLoadSliderMetrics {
    static let height = 170.0
    static let labelHeight = 36.0
    static let handleHeight = 52.0
    static let railHeight = height - 2 * labelHeight
    static let maximumTravel = (railHeight - handleHeight) / 2
}

struct LoadSliderDetent {
    private var clickedDeck: DeckID?

    mutating func shouldClick(at deck: DeckID?, offset: Double, maximumTravel: Double) -> Bool {
        guard let deck else {
            if abs(offset) <= maximumTravel / 2 { clickedDeck = nil }
            return false
        }
        guard deck != clickedDeck else { return false }
        clickedDeck = deck
        return true
    }
}

/// Keeps a cancelled load gesture from leaving an offset or loading a deck.
struct LoadSliderGestureSession {
    private var owner: Int?
    private var originalSelectionID: String?
    private var originY = 0.0
    private var canDrag = false
    private var waitingForRelease = false
    private(set) var offset = 0.0
    private(set) var armedDeck: DeckID?

    func springOffset(maximumTravel: Double) -> Double {
        let travel = max(2, maximumTravel)
        if let armedDeck { return armedDeck == .a ? -travel : travel }

        // Build resistance over the last six points before the switch seats.
        let resistanceStart = max(0, travel - 8)
        let approach = max(0, abs(offset) - resistanceStart)
        let resistedOffset = abs(offset) - approach * approach / 12
        return offset < 0 ? -resistedOffset : resistedOffset
    }

    mutating func handle(
        _ event: SurfaceEvent, height: Double, maximumTravel: Double = 18, edgeTapThreshold: Double? = nil,
        edgeTapMovementTolerance: Double = 10, requiresKnobContact: Bool = false, selectionID: String? = nil
    ) -> DeckID? {
        if event.phase == .cancelled {
            self = Self()
            return nil
        }
        if waitingForRelease {
            if event.remaining.isEmpty { self = Self() }
            return nil
        }
        // A held contact belongs to the song selected at touch down.
        if owner != nil, selectionID != originalSelectionID {
            self = Self()
            waitingForRelease = !event.remaining.isEmpty
            return nil
        }
        if owner == nil, event.phase == .began, let point = event.remaining.first {
            owner = point.id
            originalSelectionID = selectionID
            originY = point.y
            let knobHalfHeight = height >= TallLoadSliderMetrics.height ? TallLoadSliderMetrics.handleHeight / 2 : 20
            canDrag = !requiresKnobContact || abs((point.y - 0.5) * height) < knobHalfHeight
        }
        guard let owner, let point = event.points.first(where: { $0.id == owner }) else { return nil }
        let distance = (point.y - originY) * height
        let travel = max(2, maximumTravel)
        if canDrag {
            // Relative motion preserves the direction from every point on the handle.
            let position = distance
            offset = min(travel, max(-travel, position))
            if requiresKnobContact {
                // Keep the archived detent distance, but measure from the initial touch.
                let threshold = max(0, travel - 10)
                armedDeck = position < -threshold ? .a : position > threshold ? .b : nil
            } else {
                let threshold = travel - 2
                armedDeck = position <= -threshold ? .a : position >= threshold ? .b : nil
            }
        }
        guard event.phase == .ended, event.ending.contains(owner) else { return nil }
        let edgeTap = (requiresKnobContact ? nil : edgeTapThreshold).flatMap { threshold -> DeckID? in
            guard abs(distance) <= edgeTapMovementTolerance else { return nil }
            if originY <= threshold { return .a }
            if originY >= 1 - threshold { return .b }
            return nil
        }
        let destination = armedDeck ?? edgeTap
        self = Self()
        waitingForRelease = !event.remaining.isEmpty
        return destination
    }
}


/// A native loader retains the geometry and logical selection from touch down.
struct NativeLoadSliderContact {
    let targets: LoadDeckTargets
    let selectionID: String?
    let revision: UInt64?
    let height: Double
    let maximumTravel: Double
    let edgeTapThreshold: Double
    let requiresKnobContact: Bool
    private(set) var gesture = LoadSliderGestureSession()

    mutating func handle(_ event: SurfaceEvent, currentID: String?, currentRevision: UInt64?) -> DeckID? {
        guard selectionID == currentID, revision == currentRevision else {
            gesture = .init()
            return nil
        }
        let destination = gesture.handle(event, height: height, maximumTravel: maximumTravel,
                                         edgeTapThreshold: edgeTapThreshold,
                                         requiresKnobContact: requiresKnobContact, selectionID: selectionID)
        return destination.map { targets.deck(for: $0) }
    }
}
