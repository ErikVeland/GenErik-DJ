import SwiftUI

struct TouchFader: View {
    let value: Double
    let range: ClosedRange<Double>
    let reset: Double?
    var axis: FaderAxis = .horizontal
    var horizontalHeight: Double = 24
    var centreHaptics = false
    let readValue: () -> Double
    let change: (Double) -> Void
    @State private var gesture = FaderGestureSession()
    @State private var detent = CrossfaderDetent()
    var systemCancellation: TouchSurfaceSystemCancellation {
        axis == .vertical ? .releaseContacts : .cancelGesture
    }
    var body: some View {
        GeometryReader { geometry in
            let fraction = min(1, max(0, (value - range.lowerBound) / (range.upperBound - range.lowerBound)))
            ZStack {
                if axis == .horizontal {
                    Capsule().fill(.white.opacity(0.15)).frame(height: 4)
                    if reset != nil { Rectangle().fill(.white.opacity(0.4)).frame(width: 1, height: 16) }
                    Circle().fill(.white).frame(width: 12, height: 12).position(
                        x: 6 + max(0, geometry.size.width - 12) * fraction, y: geometry.size.height / 2)
                } else {
                    Path { path in
                        for tick in 0...8 {
                            let y = 6 + max(0, geometry.size.height - 12) * Double(tick) / 8
                            path.move(to: .init(x: 6, y: y))
                            path.addLine(to: .init(x: max(6, geometry.size.width - 6), y: y))
                        }
                    }.stroke(.white.opacity(0.08), lineWidth: 1)
                    if reset != nil { Rectangle().fill(.white.opacity(0.3)).frame(height: 1) }
                    RoundedRectangle(cornerRadius: 1).fill(PerformancePalette.cyan).frame(
                        width: max(8, geometry.size.width - 8), height: 12
                    ).overlay { Rectangle().fill(.black.opacity(0.25)).padding(.horizontal, 4).padding(.vertical, 4) }
                        .overlay { RoundedRectangle(cornerRadius: 1).stroke(PerformancePalette.cyan, lineWidth: 1) }
                        .position(x: geometry.size.width / 2, y: 6 + max(0, geometry.size.height - 12) * (1 - fraction))
                }
                TouchSurface(geometryPolicy: .retainContactSpace, systemCancellation: systemCancellation) { event in
                    let length = axis == .vertical ? geometry.size.height : geometry.size.width
                    handleTouch(event, length: Double(length), using: gesture)
                }
            }.frame(maxHeight: .infinity)
        }.frame(height: axis == .horizontal ? horizontalHeight : nil).onDisappear {
            if centreHaptics { detent.reset() }
            gesture.handle(
                .init(phase: .cancelled, points: [], ending: []), value: readValue(), range: range, reset: reset,
                axis: axis, change: change)
        }
    }
    func handleTouch(_ event: SurfaceEvent, length: Double, using session: FaderGestureSession) {
        let hasDetent = centreHaptics && TactileFeedback.hasHardwareHaptics
        let tracksDetent = hasDetent && event.points.count == 1 && (event.phase == .began || event.phase == .moved)
        if hasDetent && !tracksDetent { detent.reset() }
        session.handle(
            event, value: readValue(), range: range, reset: reset, axis: axis,
            insetFraction: min(0.49, 6 / max(1, length)), displayedValue: value
        ) { value in
            change(value)
            if tracksDetent && detent.shouldClick(at: value) { TactileFeedback.playSelection() }
        }
    }
}
