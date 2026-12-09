import Foundation
import TDJCore

/// Contact bookkeeping does not affect the filter pane's appearance.
@MainActor final class FilterPadContactState {
    static let systemCancellation = TouchSurfaceSystemCancellation.releaseContacts

    private var axes = TouchAxisSession()
    private(set) var point: SurfacePoint?
    var isTouching: Bool { point != nil }

    func update(_ event: SurfaceEvent) -> Bool {
        point = event.phase == .cancelled
            ? nil : event.points.lazy.filter { !event.ending.contains($0.id) }.max { $0.id < $1.id }
        return axes.updatesX(at: point)
    }
    func handle(_ event: SurfaceEvent, model: ReplicaModel, deck: DeckID) {
        let previous = point
        let updateX = update(event)
        if event.phase == .cancelled || (event.phase == .ended && !isTouching) {
            model.releaseFilter(deck: deck)
        } else if let point, event.phase != .moved || point != previous {
            model.filterTouch(x: point.x, y: point.y, deck: deck, updateX: updateX)
        }
    }
    func reset() {
        point = nil
        axes = TouchAxisSession()
    }
}
