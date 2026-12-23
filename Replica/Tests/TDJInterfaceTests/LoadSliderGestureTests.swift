import CoreGraphics
import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@Test func loadSliderCancellationReleaseAndSecondContactStayIsolated() {
    var session = LoadSliderGestureSession()
    func event(_ phase: SurfaceEvent.Phase, _ y: Double, ending: Set<Int> = []) -> SurfaceEvent {
        .init(phase: phase, points: [.init(id: 1, x: 0.5, y: y)], ending: ending)
    }
    #expect(session.handle(event(.began, 0.5), height: 100) == nil)
    #expect(session.handle(event(.moved, 0), height: 100) == nil)
    #expect(session.offset == -18)
    #expect(session.handle(event(.cancelled, 0, ending: [1]), height: 100) == nil)
    #expect(session.offset == 0)
    _ = session.handle(event(.began, 0.5), height: 100)
    #expect(session.handle(event(.ended, 0, ending: [1]), height: 100) == .a)
    #expect(session.offset == 0)
    _ = session.handle(event(.began, 0.5), height: 100)
    #expect(session.handle(event(.ended, 1, ending: [1]), height: 100) == .b)
    _ = session.handle(event(.began, 0.5), height: 100)
    let second = SurfacePoint(id: 2, x: 0.5, y: 0.9)
    #expect(
        session.handle(.init(phase: .began, points: [.init(id: 1, x: 0.5, y: 0.5), second], ending: []), height: 100)
            == nil)
    #expect(session.offset == 0)
    #expect(
        session.handle(.init(phase: .ended, points: [.init(id: 1, x: 0.5, y: 0.5), second], ending: [1]), height: 100)
            == nil)
    #expect(session.handle(.init(phase: .ended, points: [second], ending: [2]), height: 100) == nil)
    #expect(session.offset == 0)
}

@Test(arguments: [-18.0, 18.0]) func loadSliderCommitsAtTheVisibleEndpoint(distance: Double) {
    var session = LoadSliderGestureSession()
    _ = session.handle(.init(phase: .began, points: [.init(id: 1, x: 0.5, y: 0.5)], ending: []), height: 100)
    let destination = session.handle(
        .init(phase: .ended, points: [.init(id: 1, x: 0.5, y: 0.5 + distance / 100)], ending: [1]), height: 100)
    #expect(destination == (distance < 0 ? .a : .b))
    #expect(session.offset == 0)
}

@Test(arguments: [0.12, 0.5, 0.88]) func compactLoaderOnlyLoadsWhenTappedAtADeckEdge(start: Double) {
    var session = LoadSliderGestureSession()
    let point = SurfacePoint(id: 1, x: 0.5, y: start)
    _ = session.handle(.init(phase: .began, points: [point], ending: []), height: 56, edgeTapThreshold: 0.25)
    let destination = session.handle(
        .init(phase: .ended, points: [point], ending: [1]), height: 56, edgeTapThreshold: 0.25)
    #expect(destination == (start < 0.25 ? .a : start > 0.75 ? .b : nil))
}

@Test(arguments: [56.0, TallLoadSliderMetrics.height + 8], [0.125, 0.875])
func iPadLoaderIgnoresTapsOutsideTheKnob(height: Double, position: Double) {
    var session = LoadSliderGestureSession()
    let point = SurfacePoint(id: 1, x: 0.5, y: position)
    _ = session.handle(.init(phase: .began, points: [point], ending: []),
        height: height, edgeTapThreshold: 0.25, requiresKnobContact: true)
    #expect(session.handle(.init(phase: .ended, points: [point], ending: [1]),
        height: height, edgeTapThreshold: 0.25, requiresKnobContact: true) == nil)
}

@Test(arguments: [-1.0, 1.0]) func tallLoadSliderFollowsTheFingerUntilItsEndpoint(direction: Double) {
    var session = LoadSliderGestureSession()
    func event(_ phase: SurfaceEvent.Phase, distance: Double) -> SurfaceEvent {
        .init(phase: phase, points: [.init(id: 1, x: 0.5, y: 0.5 + distance / 178)], ending: phase == .ended ? [1] : [])
    }
    _ = session.handle(event(.began, distance: 0), height: 178, maximumTravel: 53)
    #expect(session.handle(event(.moved, distance: direction * 32), height: 178, maximumTravel: 53) == nil)
    #expect(session.offset == direction * 32)
    #expect(session.handle(event(.ended, distance: direction * 32), height: 178, maximumTravel: 53) == nil)
    #expect(session.offset == 0)
    _ = session.handle(event(.began, distance: 0), height: 178, maximumTravel: 53)
    #expect(session.handle(event(.moved, distance: direction * 60), height: 178, maximumTravel: 53) == nil)
    #expect(session.offset == direction * 53)
    #expect(
        session.handle(event(.ended, distance: direction * 53), height: 178, maximumTravel: 53)
            == (direction < 0 ? .a : .b))
}

@Test(arguments: [-1.0, 1.0]) func tallLoaderReachesBothDecksWithoutEnteringLabelAreas(direction: Double) {
    let travel = TallLoadSliderMetrics.maximumTravel
    #expect(travel >= 16)
    #expect(travel + TallLoadSliderMetrics.handleHeight / 2 <= TallLoadSliderMetrics.railHeight / 2)
    var session = LoadSliderGestureSession()
    let height = TallLoadSliderMetrics.height + 8
    _ = session.handle(
        .init(phase: .began, points: [.init(id: 1, x: 0.5, y: 0.5)], ending: []), height: height, maximumTravel: travel)
    let point = SurfacePoint(id: 1, x: 0.5, y: 0.5 + direction * travel / height)
    #expect(
        session.handle(.init(phase: .moved, points: [point], ending: []), height: height, maximumTravel: travel) == nil)
    #expect(session.armedDeck == (direction < 0 ? .a : .b))
    #expect(
        session.handle(.init(phase: .ended, points: [point], ending: [1]), height: height, maximumTravel: travel)
            == (direction < 0 ? .a : .b))
}

@Test func loadSliderWarningOnlyUsesArmedProtectedTarget() {
    let targets = LoadDeckTargets(upper: .c, lower: .d)
    #expect(targets.protectedLoadTarget(armedDirection: nil) { _ in .playing } == nil)
    #expect(targets.protectedLoadTarget(armedDirection: .a) { $0 == .c ? .playing : .paused } == .c)
    #expect(targets.protectedLoadTarget(armedDirection: .b) { $0 == .c ? .playing : .paused } == nil)
    #expect(targets.protectedLoadTarget(armedDirection: .b) { $0 == .d ? .queued : .empty } == .d)
    #expect(targets.protectedLoadTarget(armedDirection: .a) { $0 == .a ? .queued : .empty } == nil)
}

@Test(arguments: [18.0, TallLoadSliderMetrics.maximumTravel], [-1.0, 1.0])
func springLoaderResistsThenSeatsAndCanBackOut(travel: Double, direction: Double) {
    var session = LoadSliderGestureSession()
    let deck = direction < 0 ? DeckID.a : DeckID.b
    func event(_ phase: SurfaceEvent.Phase, distance: Double) -> SurfaceEvent {
        .init(phase: phase, points: [.init(id: 1, x: 0.5, y: 0.5 + direction * distance / 128)],
              ending: phase == .ended ? [1] : [])
    }

    _ = session.handle(event(.began, distance: 0), height: 128, maximumTravel: travel)
    _ = session.handle(event(.moved, distance: 8), height: 128, maximumTravel: travel)
    #expect(session.springOffset(maximumTravel: travel) == direction * 8)

    let approach = travel - 3
    _ = session.handle(event(.moved, distance: approach), height: 128, maximumTravel: travel)
    let resisted = abs(session.springOffset(maximumTravel: travel))
    #expect(resisted > 8)
    #expect(resisted < approach)
    #expect(session.armedDeck == nil)

    #expect(session.handle(event(.moved, distance: travel - 2), height: 128, maximumTravel: travel) == nil)
    #expect(session.springOffset(maximumTravel: travel) == direction * travel)
    #expect(session.armedDeck == deck)

    _ = session.handle(event(.moved, distance: approach), height: 128, maximumTravel: travel)
    #expect(session.springOffset(maximumTravel: travel) == direction * resisted)
    #expect(session.handle(event(.ended, distance: approach), height: 128, maximumTravel: travel) == nil)
    #expect(session.springOffset(maximumTravel: travel) == 0)
}

@Test(arguments: [-1.0, 1.0]) func loaderClicksOnceAtTheDetentAndSilentlyReleases(direction: Double) {
    var slider = LoadSliderGestureSession()
    var detent = LoadSliderDetent()
    func touch(_ phase: SurfaceEvent.Phase, _ distance: Double) -> Bool {
        let point = SurfacePoint(id: 1, x: 0.5, y: 0.5 + direction * distance / 128)
        let event = SurfaceEvent(phase: phase, points: [point], ending: phase == .ended ? [1] : [])
        let destination = slider.handle(event, height: 128)
        return detent.shouldClick(at: destination ?? slider.armedDeck, offset: slider.offset, maximumTravel: 18)
    }
    #expect(!touch(.began, 0))
    #expect(touch(.moved, 16))
    #expect(!touch(.moved, 17))
    #expect(!touch(.moved, 15))
    #expect(!touch(.moved, 16))
    #expect(!touch(.moved, 8))
    #expect(touch(.moved, 16))
    #expect(!touch(.ended, 16))
}

@Test(arguments: [0.125, 0.5, 0.875]) func loaderEdgeTapClicksOnRelease(start: Double) {
    var slider = LoadSliderGestureSession()
    var detent = LoadSliderDetent()
    let point = SurfacePoint(id: 1, x: 0.5, y: start)
    let began = slider.handle(.init(phase: .began, points: [point], ending: []), height: 56, edgeTapThreshold: 0.25)
    let clickedOnTouchDown = detent.shouldClick(at: began, offset: slider.offset, maximumTravel: 18)
    #expect(!clickedOnTouchDown)
    let destination = slider.handle(
        .init(phase: .ended, points: [point], ending: [1]), height: 56, edgeTapThreshold: 0.25)
    let clickedOnRelease = detent.shouldClick(at: destination, offset: slider.offset, maximumTravel: 18)
    #expect(clickedOnRelease == (start != 0.5))
}

@Test(arguments: [false, true]) func loadSliderCancelsWhenTheSongChanges(requiresKnob: Bool) {
    var slider = LoadSliderGestureSession()
    func touch(_ phase: SurfaceEvent.Phase, _ id: String?, _ y: Double) -> DeckID? {
        slider.handle(
            .init(phase: phase, points: [.init(id: 1, x: 0.5, y: y)], ending: phase == .ended ? [1] : []),
            height: 100, requiresKnobContact: requiresKnob, selectionID: id)
    }
    #expect(touch(.began, "first", 0.5) == nil)
    #expect(touch(.moved, "first", 0.1) == nil)
    #expect(slider.armedDeck == .a)
    #expect(touch(.ended, "other", 0.1) == nil)
    #expect(slider.armedDeck == nil)
    #expect(touch(.began, "first", 0.5) == nil)
    #expect(touch(.moved, "first", 0.9) == nil)
    #expect(slider.armedDeck == .b)
    #expect(touch(.moved, nil, 0.9) == nil)
    #expect(slider.armedDeck == nil)
    #expect(slider.offset == 0)
    #expect(touch(.moved, "first", 0.9) == nil)
    #expect(touch(.ended, "first", 0.9) == nil)
    #expect(touch(.began, "other", 0.5) == nil)
    #expect(touch(.ended, "other", 0.9) == .b)
}


@Test(arguments: [56.0, 178.0], [DeckID.a, .b])
func nativeLoaderKeepsTouchSpaceDuringKeyboardResize(height: Double, deck: DeckID) throws {
    let viewport = TouchSurfaceViewport(size: .init(width: 1112, height: 834), orientation: 2, interruption: UUID())
    let start = CGRect(x: 950, y: 180, width: 96, height: height)
    let resized = CGRect(x: 950, y: 450, width: 64, height: 56)
    var geometry = TouchContactGeometry(policy: .retainContactSpace)
    let began = geometry.begin(id: 5, frame: start, viewport: viewport)
    try #require(began)
    let travel = height > 100 ? TallLoadSliderMetrics.maximumTravel : 18
    var capture = NativeLoadSliderContact(targets: .init(), selectionID: "selected", revision: 4,
                                          height: height, maximumTravel: travel, edgeTapThreshold: 0.25,
                                          requiresKnobContact: true)
    let center = CGPoint(x: start.midX, y: start.midY)
    let begin = try #require(geometry.point(id: 5, location: center, frame: start))
    #expect(capture.handle(.init(phase: .began, points: [begin], ending: []), currentID: "selected", currentRevision: 4) == nil)
    #expect(!geometry.requiresCancellation(frame: resized, viewport: viewport))
    let end = try #require(geometry.point(id: 5, location: .init(x: center.x, y: center.y + (deck == .a ? -travel : travel)), frame: resized))
    _ = capture.handle(.init(phase: .moved, points: [end], ending: []), currentID: "selected", currentRevision: 4)
    #expect(capture.gesture.armedDeck == deck)
    #expect(capture.handle(.init(phase: .ended, points: [end], ending: [5]), currentID: "selected", currentRevision: 4) == deck)
}

@Test func nativeLoaderRejectsAReopenedSelectionEvenWithSameTrackID() {
    var capture = NativeLoadSliderContact(targets: .init(), selectionID: "same", revision: 1,
                                          height: 56, maximumTravel: 18, edgeTapThreshold: 0.25,
                                          requiresKnobContact: true)
    _ = capture.handle(.init(phase: .began, points: [.init(id: 1, x: 0.5, y: 0.5)], ending: []), currentID: "same", currentRevision: 1)
    #expect(capture.handle(.init(phase: .ended, points: [.init(id: 1, x: 0.5, y: 0.1)], ending: [1]), currentID: "same", currentRevision: 3) == nil)
}

@Test(arguments: [56.0, 178.0], [-1.0, 1.0])
func iPadLoaderUsesSwipeDirectionFromOffCentreHandleContact(height: Double, direction: Double) {
    // Start on the opposite part of the visible handle; a 14-point swipe must not be lost.
    var loader = LoadSliderGestureSession()
    let origin = 0.5 - direction * 18 / height
    let travel = height > 100 ? TallLoadSliderMetrics.maximumTravel : 18
    func event(_ phase: SurfaceEvent.Phase, _ distance: Double) -> SurfaceEvent {
        .init(phase: phase, points: [.init(id: 7, x: 0.5, y: origin + direction * distance / height)],
              ending: phase == .ended ? [7] : [])
    }
    _ = loader.handle(event(.began, 0), height: height, maximumTravel: travel, requiresKnobContact: true)
    #expect(loader.armedDeck == nil && loader.offset == 0)
    _ = loader.handle(event(.moved, 14), height: height, maximumTravel: travel, requiresKnobContact: true)
    #expect(loader.armedDeck == (direction < 0 ? .a : .b))
    #expect(loader.handle(event(.ended, 14), height: height, maximumTravel: travel, requiresKnobContact: true)
        == (direction < 0 ? .a : .b))
}
