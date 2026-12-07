import CoreGraphics
import Foundation

enum FrontDeckSwipeDirection { case previous, next }

enum FrontDeckSwipePolicy {
    static func direction(horizontal: Double, vertical: Double, velocity: Double) -> FrontDeckSwipeDirection? {
        guard horizontal.isFinite, vertical.isFinite, velocity.isFinite, abs(horizontal) > abs(vertical) * 1.4,
            abs(horizontal) >= 60 || (abs(horizontal) >= 16 && velocity * horizontal > 0 && abs(velocity) >= 600)
        else { return nil }
        return horizontal < 0 ? .next : .previous
    }

    static func allowsStart(at point: CGPoint, bounds: CGRect, protected regions: [CGRect]) -> Bool {
        bounds.contains(point) && !regions.contains { !$0.isEmpty && $0.contains(point) }
    }
}

struct FrontDeckSlideState {
    private(set) var position = 0.0
    private(set) var isDragging = false
    private(set) var isSettling = false
    private(set) var sessionID = UUID()
    private var origin = 0
    private var deckCount = 2
    private var width = 0.0
    private var horizontal = 0.0
    private var vertical = 0.0
    var blocksDeckInput: Bool { isDragging || isSettling }

    mutating func begin(selected: Int, deckCount: Int, width: Double) -> Bool {
        guard !blocksDeckInput, width.isFinite, width > 0, selected >= 0, selected < deckCount else { return false }
        origin = selected
        self.deckCount = deckCount
        self.width = width
        horizontal = 0
        vertical = 0
        position = Double(selected)
        isDragging = true
        return true
    }

    mutating func update(horizontal: Double, vertical: Double) {
        guard isDragging, horizontal.isFinite, vertical.isFinite else { return }
        self.horizontal = horizontal
        self.vertical = vertical
        position = min(Double(neighbour(1)), max(Double(neighbour(-1)), Double(origin) - horizontal / width))
    }

    mutating func end(velocity: Double, settlementID: UUID) {
        guard isDragging else { return }
        let direction = FrontDeckSwipePolicy.direction(horizontal: horizontal, vertical: vertical, velocity: velocity)
        let reversed = velocity.isFinite && abs(velocity) >= 600 && velocity * horizontal < 0
        let target = reversed ? origin : direction.map { neighbour($0 == .next ? 1 : -1) } ?? origin
        settle(on: target, settlementID: settlementID)
    }

    mutating func settle(on deck: Int, settlementID: UUID) {
        sessionID = settlementID
        position = Double(deck)
        isDragging = false
        isSettling = true
    }

    mutating func complete(settlementID: UUID) -> Int? {
        guard sessionID == settlementID, isSettling else { return nil }
        isSettling = false
        return Int(position)
    }

    mutating func reset(selected: Int) {
        sessionID = UUID()
        position = Double(selected)
        isDragging = false
        isSettling = false
    }

    func offset(deck: Int, width: Double) -> Double {
        guard width.isFinite, width > 0 else { return 0 }
        return (Double(deck) - position) * width
    }

    private func neighbour(_ step: Int) -> Int { min(deckCount - 1, max(0, origin + step)) }
}
