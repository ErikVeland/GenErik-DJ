import CoreGraphics
import Foundation
import Testing

@testable import TDJInterface

@Test func utilityStripUsesTheScrollViewOnlyWhenControlsNeedMoreRoom() {
    for (cue, headphone, minimum) in [
        (false, false, 450.0), (true, false, 504.0), (false, true, 504.0), (true, true, 558.0)
    ] {
        #expect(!DeckUtilityStripGeometry.fits(width: minimum - 0.5, cue: cue, headphone: headphone))
        #expect(DeckUtilityStripGeometry.fits(width: minimum, cue: cue, headphone: headphone))
    }
}

@Test func deckExpansionHasNoGeometryJumpAtTheFormerLayoutThreshold() {
    var previous = AdaptiveDeckGeometry(height: 44)
    for height in 45...700 {
        let current = AdaptiveDeckGeometry(height: Double(height))
        #expect(abs(current.headerHeight - previous.headerHeight) <= 1)
        #expect(abs(current.overviewHeight - previous.overviewHeight) <= 1)
        #expect(abs(current.waveformHeight - previous.waveformHeight) <= 1.00001)
        #expect(abs(current.transportWidth - previous.transportWidth) <= 1)
        previous = current
    }
}

@Test(arguments: [300.0, 619, 800, 1024]) func draggingToTheEndMatchesTheCollapsedLibraryHeight(height: Double) {
    let dragged = AdaptivePerformanceLayout.deckHeight(available: height, browserVisible: true, share: 1)
    let collapsed = AdaptivePerformanceLayout.deckHeight(available: height, browserVisible: false, share: 0.28)
    #expect(dragged == collapsed)
    #expect(height - collapsed == AdaptivePerformanceLayout.dividerHeight)
}

@Test(arguments: [300.0, 619, 800, 1024]) func explicitLibraryOpenUsesTheMinimumDeckStripHeight(height: Double) {
    let decks = AdaptivePerformanceLayout.deckHeight(available: height, browserVisible: true, share: 0)
    #expect(decks == AdaptivePerformanceLayout.minimumDeckHeight)
    #expect(height - decks - AdaptivePerformanceLayout.dividerHeight > 0)
}

@Test func fourDeckGridRequiresRoomForTwoFullRowsAndColumns() {
    let width = 2 * WideDeckLayout.minimumDeckWidth + WideDeckLayout.gap
    let height = 2 * WideDeckLayout.minimumDeckHeight + WideDeckLayout.gap
    #expect(WideDeckLayout.fits(width: width, height: height))
    #expect(!WideDeckLayout.fits(width: width - 1, height: height))
    #expect(!WideDeckLayout.fits(width: width, height: height - 1))
    #expect(!WideDeckLayout.fits(width: .infinity, height: height))
    #expect(!WideDeckLayout.fits(width: width, height: .nan))
}

@Test(arguments: [320.0, 466, 599, 600, 619, 744, 834])
func phonePresentationKeepsTheDuoInsideAndShowsTwoDecksInLandscape(shortEdge: Double) {
    let upright = BrowserPresentation.select(isPhone: true, windowWidth: shortEdge, windowHeight: 900)
    let sideways = BrowserPresentation.select(isPhone: true, windowWidth: 900, windowHeight: shortEdge)
    #expect(upright == (shortEdge >= 600 ? .innerPhone : .frontPhone))
    #expect(sideways == (shortEdge >= 600 ? .innerPhone : .standard))

    let tablet = BrowserPresentation.select(isPhone: false, windowWidth: shortEdge, windowHeight: 900)
    #expect(tablet == .standard)
}

@Test(arguments: [0.0, -1, .infinity, .nan])
func invalidPhoneGeometryUsesTheStandardPresentation(invalidEdge: Double) {
    let phone = BrowserPresentation.select(isPhone: true, windowWidth: 900, windowHeight: invalidEdge)
    #expect(phone == .standard)
}

@Test func frontDeckSlideCanReachCAndDAndKeepsTheEndsBounded() {
    var slide = FrontDeckSlideState()
    for (start, expected) in [(0, 1), (1, 2), (2, 3), (3, 3)] {
        let beganSlide = slide.begin(selected: start, deckCount: 4, width: 375)
        #expect(beganSlide)
        slide.update(horizontal: -375, vertical: 0)
        let settlement = UUID()
        slide.end(velocity: 0, settlementID: settlement)
        #expect(slide.complete(settlementID: settlement) == expected)
    }

    let beganReturn = slide.begin(selected: 2, deckCount: 4, width: 375)
    #expect(beganReturn)
    slide.update(horizontal: 175, vertical: 0)
    #expect(abs(slide.offset(deck: 2, width: 375) - 175) < 0.000_001)
    let settlement = UUID()
    slide.end(velocity: 0, settlementID: settlement)
    slide.reset(selected: 0)
    #expect(slide.complete(settlementID: settlement) == nil)
    #expect(slide.position == 0)
    let beganInvalidSlide = slide.begin(selected: 2, deckCount: 2, width: 375)
    #expect(!beganInvalidSlide)
}

@Test(arguments: [50.0, 76, 150, 200]) func duoPreviewStripsShareTheShorterDeckLimit(lower: Double) {
    let upper = 310.0
    let cap = AdaptiveDeckGeometry.pairedPreviewHeight(upper: upper, lower: lower)
    let taller = AdaptiveDeckGeometry(
        height: upper - 2 * AdaptiveDeckGeometry.inset, hotcues: true, previewStripHeight: cap)
    let shorter = AdaptiveDeckGeometry(height: lower - 2 * AdaptiveDeckGeometry.inset, previewStripHeight: cap)
    #expect(taller.footerHeight == shorter.footerHeight)
    #expect(cap <= 36)
    #expect(cap <= (lower - 2 * AdaptiveDeckGeometry.inset) * 0.35)
}

@Test(arguments: [0.0, 160, 310]) func duoInnerDecksAndLibraryMeetWithoutAHandleRow(libraryExtent: Double) {
    let height = 566.0
    let layout = PerformanceWorkspaceGeometry(width: 890, height: height, libraryExtent: libraryExtent, handleExtent: 0)
    #expect(layout.deckArea.maxY == layout.libraryArea.minY)
    #expect(Double(layout.libraryArea.maxY) == height)
    #expect(Double(layout.deckArea.height) == height - libraryExtent)
}

@Test func duoToolbarClearsOnlyOcclusionsThatOverlapItsControls() {
    let band = CGRect(x: 0, y: 8, width: 466, height: 44)
    let left = CGRect(x: -9, y: 0, width: 45, height: 38)
    let right = CGRect(x: 395, y: 3, width: 78, height: 44)
    let below = CGRect(x: 300, y: 52, width: 150, height: 40)
    let above = CGRect(x: 334, y: -16, width: 132, height: 22)

    let clearance = HorizontalOcclusionInsets(band: band, frames: [left, right, below, above])
    #expect(clearance.leading == 36)
    #expect(clearance.trailing == 71)

    let clear = HorizontalOcclusionInsets(band: band, frames: [below, above])
    #expect(clear.leading == 0)
    #expect(clear.trailing == 0)
}

@Test(arguments: [380.0, 440, 669]) func duoDockStacksControlsAlongTheEdge(height: Double) {
    let dock = PerformanceDockGeometry(width: 951, height: height, deckBoundary: height / 2, edgeAligned: true)
    #expect(dock.fits == (height >= 440))
    #expect(dock.crossfader.height >= 88)
    #expect(dock.crossfader.maxX == 951)
    for buttons in [dock.aButtons, dock.bButtons] {
        #expect(buttons.allSatisfy { $0.width == 96 && $0.height >= 44 && $0.minX == dock.crossfader.minX })
        for index in 1..<buttons.count {
            #expect(abs(buttons[index].minY - buttons[index - 1].maxY) < 0.000001)
        }
    }
    #expect(dock.aButtons[0].minY == 0)
    #expect(abs(Double(dock.bButtons.last!.maxY) - dock.contentHeight) < 0.000001)
    let standard = PerformanceDockGeometry(width: 951, height: height)
    #expect(standard.aButtons[0].width == 80)
}

@Test(arguments: [320.0, 466, 678], [44.0, 78])
func duoFrontControlRowMeetsTheDisplayEdges(width: Double, controlsHeight: Double) {
    let height = 570.0
    for browserExtent in [0.0, 175, 600] {
        let layout = FrontWorkspaceGeometry(
            width: width, height: height, browserExtent: browserExtent, controlsHeight: controlsHeight)
        #expect(layout.controls.minX == 0)
        #expect(Double(layout.controls.maxX) == width)
        #expect(Double(layout.controls.maxY) == height)
        #expect(Double(layout.controls.height) == controlsHeight)
        #expect(layout.handle.minX == layout.controls.minX)
        #expect(layout.handle.maxX == layout.controls.maxX)
        #expect(layout.library.maxY == layout.controls.minY)
    }
}

@Test func expandedLibraryCanKeepTheHiddenDeckLayoutWithoutCoveringTheBrowser() {
    let closed = PerformanceWorkspaceGeometry(width: 1112, height: 834, libraryExtent: 0)
    let expanded = PerformanceWorkspaceGeometry(width: 1112, height: 834, libraryExtent: 790)
    let partial = PerformanceWorkspaceGeometry(width: 1112, height: 834, libraryExtent: 320)
    #expect(expanded.deckArea.height == 0)
    #expect(expanded.libraryArea.height == 790)
    #expect(expanded.deckLayoutHeight(keepHiddenLayout: true) == closed.deckArea.height)
    #expect(expanded.deckLayoutHeight(keepHiddenLayout: false) == 0)
    #expect(partial.deckLayoutHeight(keepHiddenLayout: true) == partial.deckArea.height)
}
