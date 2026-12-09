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
        if let target, target != previous || (event.phase == .ended && self.primary != nil && target != value()) {
            change(target)
        }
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
    static let systemCancellation = TouchSurfaceSystemCancellation.releaseContacts

    private struct Contact {
        let id: Int
        let height: Double
        let inset: Double
        var y: Double

        var point: Double { y * height }
        var travel: Double { max(1, height - inset * 2) }
        var target: Double {
            let offset = (point - inset) / travel - 0.5
            let magnitude = 0.7 * max(0, abs(offset) - 0.1) / 0.4
            return min(1, max(0, 0.5 + (offset < 0 ? -magnitude : magnitude)))
        }

        func displacement(from previous: Contact) -> Double {
            (y - previous.y) * height / travel
        }
    }

    private struct MissedContact {
        var contact: Contact
        let time: TimeInterval
    }

    private var contacts: [Contact] = []
    private var missed: MissedContact?
    private var lastTarget: Double?
    private var centreDisplacement = 0.0

    func handle(
        _ event: SurfaceEvent, height: Double, inset: Double, current: @autoclosure () -> Double? = nil,
        displayed: Double? = nil, time: TimeInterval = ProcessInfo.processInfo.systemUptime,
        change: (Double) -> Void
    ) {
        switch event.phase {
        case .began:
            for point in event.points where !contacts.contains(where: { $0.id == point.id }) {
                guard event.changed?.contains(point.id) != false, missed?.contact.id != point.id else { continue }
                let contact = Contact(id: point.id, height: height, inset: inset, y: point.y)
                if !contacts.isEmpty {
                    contacts.append(contact)
                    anchor(contact.target, change: change)
                    continue
                }
                let start = current() ?? lastTarget ?? 0.5
                admit(contact, current: start, displayed: displayed ?? start, time: time, change: change)
            }
        case .moved:
            if let id = missed?.contact.id, event.changed?.contains(id) != false,
                let point = event.points.first(where: { $0.id == id })
            {
                missed?.contact.y = point.y
            }
            guard let previous = contacts.last else { return }
            for point in event.points where event.changed?.contains(point.id) != false {
                if let index = contacts.firstIndex(where: { $0.id == point.id }) { contacts[index].y = point.y }
            }
            guard let owner = contacts.last, owner.y != previous.y else { return }
            let start = current() ?? lastTarget ?? 0.5
            if start != lastTarget { centreDisplacement = 0 }
            let offset = start - 0.5 + centreDisplacement + owner.displacement(from: previous)
            let atCentre = abs(offset) < 0.04
            centreDisplacement = atCentre ? offset : 0
            let target = atCentre ? 0.5 : min(1, max(0, 0.5 + offset))
            lastTarget = target
            if target != start { change(target) }
        case .ended:
            let count = contacts.count
            contacts.removeAll { event.ending.contains($0.id) }
            if contacts.count < count, let target = contacts.last?.target { anchor(target, change: change) }
        case .cancelled:
            contacts.removeAll(keepingCapacity: true)
            missed = nil
        }
    }

    private func admit(_ contact: Contact, current: Double, displayed: Double, time: TimeInterval, change: (Double) -> Void) {
        let thumb = contact.inset + displayed * contact.travel
        let onThumb = abs(Float(contact.point) - Float(thumb)) < 22
        let quickRecontact = missed.map {
            time - $0.time < 0.245 && abs(Float(contact.point) - Float($0.contact.point)) < 22
        } ?? false
        guard onThumb || quickRecontact else {
            missed = MissedContact(contact: contact, time: time)
            return
        }
        missed = nil
        contacts.append(contact)
        lastTarget = current
        centreDisplacement = 0
        if quickRecontact { anchor(contact.target, change: change) }
    }

    private func anchor(_ target: Double, change: (Double) -> Void) {
        lastTarget = target
        centreDisplacement = 0
        change(target)
    }

    nonisolated static func value(y: Double, height: Double, inset: Double) -> Double {
        min(1, max(0, (y - inset) / max(1, height - inset * 2)))
    }
}
