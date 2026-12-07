import Foundation

/// A vertical touch move must not overwrite an X value changed by hardware in the meantime.
struct TouchAxisSession {
    private var previous: SurfacePoint?
    mutating func updatesX(_ event: SurfaceEvent) -> Bool {
        updatesX(at: event.phase == .cancelled ? nil : event.remaining.first)
    }

    mutating func updatesX(at point: SurfacePoint?) -> Bool {
        let changed = point != nil && (previous?.id != point?.id || previous?.x != point?.x)
        previous = point
        return changed
    }
}
