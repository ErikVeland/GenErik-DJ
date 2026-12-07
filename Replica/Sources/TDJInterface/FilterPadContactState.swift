import Foundation

/// Contact bookkeeping does not affect the filter pane's appearance.
@MainActor final class FilterPadContactState {
    private var axes = TouchAxisSession()
    private(set) var point: SurfacePoint?
    var isTouching: Bool { point != nil }

    func update(_ event: SurfaceEvent) -> Bool {
        point = event.phase == .cancelled
            ? nil : event.points.lazy.filter { !event.ending.contains($0.id) }.max { $0.id < $1.id }
        return axes.updatesX(at: point)
    }
    func reset() {
        point = nil
        axes = TouchAxisSession()
    }
}
