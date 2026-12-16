import Foundation

/// Positions use source frames. Contact X uses the retained surface width.
struct WaveformDragMotion {
    private(set) var frame: Double
    private(set) var velocity = 0.0
    private(set) var lastMovement: TimeInterval
    private var anchorFrame: Double
    private let anchorX: Double
    private var lastTime: TimeInterval
    let span: Double
    let limit: Double

    init(frame: Double, x: Double, time: TimeInterval, span: Double, limit: Double) {
        self.frame = frame
        anchorFrame = frame
        anchorX = x
        lastTime = time
        lastMovement = time
        self.span = span
        self.limit = limit
    }
    mutating func move(x: Double, time: TimeInterval, liveAnchor: Double? = nil) {
        if let liveAnchor, liveAnchor.isFinite {
            anchorFrame = liveAnchor
            frame = liveAnchor
        }
        let next = position(at: x)
        velocity = (next - frame) / max(0.001, time - lastTime)
        frame = next
        lastTime = time
        lastMovement = time
    }

    mutating func finish(x: Double, followsLift: Bool) {
        if followsLift { frame = position(at: x) }
    }

    private func position(at x: Double) -> Double {
        min(limit, max(0, anchorFrame - (x - anchorX) * span))
    }
}
