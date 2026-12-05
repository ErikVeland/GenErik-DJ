import Foundation

enum FaderAxis: Equatable { case horizontal, vertical }

@MainActor final class FaderGestureSession {
    private var held: Double?
    private var contactInsets: [Int: Double] = [:]
    private struct VerticalContact {
        let id: Int
        let inset: Double
        var position: Double
        var offset = 0.0
        var target: Double

        init(_ point: SurfacePoint, inset: Double, range: ClosedRange<Double>) {
            id = point.id
            self.inset = inset
            position = Self.position(point, inset: inset, range: range)
            target = min(range.upperBound, max(range.lowerBound, position))
        }

        func hitsThumb(_ value: Double, range: ClosedRange<Double>) -> Bool {
            let halfThumb = inset * (range.upperBound - range.lowerBound) / (1 - 2 * inset)
            return abs(position - value) <= halfThumb
        }

        mutating func anchor(_ value: Double) {
            offset = value - position
            target = value
        }

        mutating func move(in points: [SurfacePoint], range: ClosedRange<Double>) {
            guard let point = points.first(where: { $0.id == id }) else { return }
            let next = Self.position(point, inset: inset, range: range)
            guard next != position else { return }
            position = next
            target = min(range.upperBound, max(range.lowerBound, position + offset))
        }

        private static func position(_ point: SurfacePoint, inset: Double, range: ClosedRange<Double>) -> Double {
            let fraction = (1 - point.y - inset) / (1 - 2 * inset)
            return range.lowerBound + fraction * (range.upperBound - range.lowerBound)
        }
    }

    private var primary: VerticalContact?
    private var temporary: VerticalContact?

    private func handleVertical(
        _ event: SurfaceEvent, value: () -> Double, displayedValue: Double?, range: ClosedRange<Double>,
        reset: Double?, inset: Double, change: (Double) -> Void
    ) {
        if event.phase == .cancelled {
            if temporary != nil, let primary { change(primary.target) }
            primary = nil
            temporary = nil
            contactInsets.removeAll()
            return
        }

        let remaining = event.remaining
        let previous = temporary?.target ?? primary?.target
        switch event.phase {
        case .began:
            let arrivals = remaining.filter { contactInsets[$0.id] == nil }
            for point in arrivals { contactInsets[point.id] = inset }
            guard let first = arrivals.first else { return }
            if primary == nil {
                let visible = displayedValue ?? value()
                var contact = VerticalContact(first, inset: inset, range: range)
                if arrivals.count > 1 {
                    contact.anchor(visible)
                } else if contact.hitsThumb(visible, range: range) {
                    contact.anchor(displayedValue == nil ? visible : value())
                } else {
                    if let reset, abs(contact.position - reset) < (range.upperBound - range.lowerBound) * 0.075 {
                        contact.target = reset
                    }
                    change(contact.target)
                }
                primary = contact
            }
            if temporary == nil, let primary, let second = arrivals.first(where: { $0.id != primary.id }) {
                self.primary?.anchor(value())
                let override = VerticalContact(second, inset: inset, range: range)
                temporary = override
                change(override.target)
            }
            return
        case .ended:
            for id in event.ending { contactInsets[id] = nil }
            if remaining.isEmpty { contactInsets.removeAll() }
            fallthrough
        case .moved:
            primary?.move(in: remaining, range: range)
            temporary?.move(in: remaining, range: range)
        case .cancelled:
            return
        }

        let target: Double?
        if event.phase == .ended, let primary {
            let primaryStayed = remaining.contains { $0.id == primary.id }
            let survivor = temporary.flatMap { contact in
                remaining.contains { $0.id == contact.id } ? contact : nil
            }
            self.primary = primaryStayed ? primary : survivor
            target = survivor?.target ?? (primaryStayed || temporary != nil ? primary.target : nil)
            temporary = primaryStayed ? survivor : nil
        } else {
            target = temporary?.target ?? primary?.target
        }
        if let target, target != previous { change(target) }
    }

    func handle(
        _ event: SurfaceEvent, value: @autoclosure () -> Double, range: ClosedRange<Double>, reset: Double?,
        axis: FaderAxis = .horizontal, insetFraction: Double = 0, displayedValue: Double? = nil, change: (Double) -> Void
    ) {
        if axis == .vertical {
            handleVertical(
                event, value: value, displayedValue: displayedValue, range: range, reset: reset,
                inset: min(0.49, max(0, insetFraction)), change: change)
            return
        }
        if event.phase == .cancelled {
            if let held { change(held) }
            held = nil
            contactInsets.removeAll()
            return
        }
        for point in event.points where contactInsets[point.id] == nil { contactInsets[point.id] = insetFraction }
        defer {
            for id in event.ending { contactInsets[id] = nil }
            if event.phase == .ended && event.remaining.isEmpty { contactInsets.removeAll() }
        }
        if event.points.count > 1 && held == nil && event.phase != .ended { held = value() }
        if event.phase == .ended {
            if event.remaining.count <= 1, let held {
                change(held)
                self.held = nil
                return
            }
            if event.remaining.isEmpty { return }
        }
        guard let point = event.remaining.last else { return }
        let inset = min(0.49, max(0, contactInsets[point.id] ?? insetFraction))
        let fraction = min(1, max(0, (point.x - inset) / (1 - 2 * inset)))
        let target = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
        change(reset != nil && abs(fraction - 0.5) < 0.035 ? reset! : target)
    }
}

@MainActor final class CrossfaderGestureSession {
    private struct Contact {
        let id: Int
        let height: Double
        let inset: Double
        var lastValue: Double?
    }

    private var contact: Contact?

    func handle(_ event: SurfaceEvent, height: Double, inset: Double, change: (Double) -> Void) {
        if event.phase == .cancelled {
            contact = nil
            return
        }
        defer {
            if event.remaining.isEmpty { contact = nil }
        }
        if event.phase == .began, contact == nil, let first = event.remaining.first {
            contact = Contact(id: first.id, height: height, inset: inset)
        }
        guard var owner = contact, let point = event.points.first(where: { $0.id == owner.id }) else { return }
        let value = Self.value(y: point.y * owner.height, height: owner.height, inset: owner.inset)
        if value != owner.lastValue {
            owner.lastValue = value
            contact = owner
            change(value)
        }
    }

    static func value(y: Double, height: Double, inset: Double) -> Double {
        min(1, max(0, (y - inset) / max(1, height - inset * 2)))
    }
}
