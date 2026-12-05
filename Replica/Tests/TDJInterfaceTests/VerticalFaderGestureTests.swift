import Testing

@testable import TDJInterface

@Test @MainActor func verticalEQFaderUsesHeightAndKeepsItsUnityReset() {
    let session = FaderGestureSession()
    var value = 1.0
    for (x, y, expected) in [(0.1, 0.0, 2.0), (0.9, 1.0, 0.0), (0.9, 0.49, 1.0)] {
        session.handle(
            .init(phase: .began, points: [.init(id: 1, x: x, y: y)], ending: []), value: value, range: 0...2, reset: 1,
            axis: .vertical
        ) { value = $0 }
        #expect(value == expected)
        session.handle(
            .init(phase: .ended, points: [], ending: [1]), value: value, range: 0...2, reset: 1, axis: .vertical
        ) { value = $0 }
    }
}

@Test @MainActor func verticalFaderRestoresTheTemporarySecondFingerValueOnCancellation() {
    let session = FaderGestureSession()
    var value = 1.5
    let first = SurfacePoint(id: 1, x: 0.8, y: 0.25)
    let second = SurfacePoint(id: 2, x: 0.1, y: 0.75)
    session.handle(
        .init(phase: .began, points: [first, second], ending: []), value: value, range: 0...2, reset: 1, axis: .vertical
    ) { value = $0 }
    #expect(value == 0.5)
    session.handle(
        .init(phase: .cancelled, points: [], ending: []), value: value, range: 0...2, reset: 1, axis: .vertical
    ) { value = $0 }
    #expect(value == 1.5)
}

@Test @MainActor func faderThumbCentresReachTheDrawnEndpointsWithoutAValueJump() {
    for (axis, x, y, expected) in [
        (FaderAxis.vertical, 0.2, 0.06, 1.0), (.vertical, 0.8, 0.94, 0), (.horizontal, 0.06, 0.2, 0),
        (.horizontal, 0.94, 0.8, 1),
    ] {
        let session = FaderGestureSession()
        var value = expected
        session.handle(
            .init(phase: .began, points: [.init(id: 1, x: x, y: y)], ending: []), value: value, range: 0...1,
            reset: nil, axis: axis, insetFraction: 0.06
        ) { value = $0 }
        #expect(abs(value - expected) < 0.000001)
    }
}

@Test @MainActor func verticalEQTapsCentreButDragsThroughIt() {
    let session = FaderGestureSession()
    var value = 1.8
    func send(_ phase: SurfaceEvent.Phase, y: Double) {
        let point = SurfacePoint(id: 1, x: 0.5, y: y)
        session.handle(
            .init(phase: phase, points: [point], ending: phase == .ended ? [1] : []),
            value: value, range: 0...2, reset: 1, axis: .vertical
        ) { value = $0 }
    }

    send(.began, y: 0.56)
    #expect(value == 1)
    send(.ended, y: 0.56)
    #expect(value == 1)

    send(.began, y: 0.7)
    send(.moved, y: 0.52)
    #expect(abs(value - 0.96) < 0.000001)
    send(.moved, y: 0.48)
    #expect(abs(value - 1.04) < 0.000001)
    send(.ended, y: 0.48)
    #expect(abs(value - 1.04) < 0.000001)
}

@Test @MainActor func verticalEQGrabPreservesTheThumbOffset() {
    let session = FaderGestureSession()
    var value = 1.64
    func send(_ phase: SurfaceEvent.Phase, y: Double) {
        session.handle(
            .init(phase: phase, points: [.init(id: 1, x: 0.5, y: y)], ending: []),
            value: value, range: 0...2, reset: 1, axis: .vertical, insetFraction: 0.06, displayedValue: 1.6
        ) { value = $0 }
    }
    send(.began, y: 0.27)
    #expect(value == 1.64)
    send(.moved, y: 0.314)
    #expect(abs(value - 1.54) < 0.000001)
}

@Test(arguments: [true, false]) @MainActor
func verticalEQRestoresTheMovedFirstFingerOnReleaseOrCancellation(_ cancelled: Bool) {
    let session = FaderGestureSession()
    var value = 1.0
    var first = SurfacePoint(id: 1, x: 0.4, y: 0.25)
    let second = SurfacePoint(id: 2, x: 0.6, y: 0.9)
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending),
            value: value, range: 0...2, reset: 1, axis: .vertical) { value = $0 }
    }
    send(.began, [first])
    send(.began, [first, second])
    first.y = 0.125
    send(.moved, [first, second])
    #expect(abs(value - 0.2) < 0.000001)
    send(cancelled ? .cancelled : .ended, cancelled ? [] : [first, second], ending: [2])
    #expect(abs(value - 1.75) < 0.000001)
}

@Test @MainActor func verticalEQKeepsTheSecondFingerWhenTheFirstLifts() {
    let session = FaderGestureSession()
    var value = 1.0
    let first = SurfacePoint(id: 1, x: 0.4, y: 0.25)
    var second = SurfacePoint(id: 2, x: 0.6, y: 0.8)
    let extra = SurfacePoint(id: 3, x: 0.5, y: 0.05)
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        session.handle(.init(phase: phase, points: points, ending: ending),
            value: value, range: 0...2, reset: 1, axis: .vertical) { value = $0 }
    }
    send(.began, [first])
    send(.began, [first, second])
    send(.began, [first, second, extra])
    #expect(abs(value - 0.4) < 0.000001)
    send(.ended, [first, second, extra], ending: [1])
    #expect(abs(value - 0.4) < 0.000001)
    second.y = 0.7
    send(.moved, [second, extra])
    #expect(abs(value - 0.6) < 0.000001)
    send(.ended, [second, extra], ending: [2])
    send(.ended, [extra], ending: [3])
    #expect(abs(value - 0.6) < 0.000001)
}
