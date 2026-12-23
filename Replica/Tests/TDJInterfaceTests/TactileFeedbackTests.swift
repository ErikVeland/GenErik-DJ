import Testing

@testable import TDJInterface

@Test func crossfaderCentreCueUsesScreenDistance() {
    #expect(TactileFeedback.isAtFaderCentre(value: 0.5, travel: 160))
    #expect(TactileFeedback.isAtFaderCentre(value: 0.49, travel: 160))
    #expect(TactileFeedback.isAtFaderCentre(value: 0.51, travel: 160))
    #expect(!TactileFeedback.isAtFaderCentre(value: 0.48, travel: 160))
    #expect(!TactileFeedback.isAtFaderCentre(value: 0.52, travel: 160))
    #expect(!TactileFeedback.isAtFaderCentre(value: 0.49, travel: 320))
    #expect(!TactileFeedback.isAtFaderCentre(value: 0.5, travel: 0))
}

@Test func librarySeatsOnlyAtAnOpenOrClosedStop() {
    var panel = LibraryPanelState()
    #expect(!panel.isAtStop)
    panel.updateViewport(width: 1024, height: 768, presented: false)
    #expect(panel.isAtStop)
    panel.setPresented(true)
    #expect(!panel.isAtStop)
    panel.beginDrag()
    panel.updateDrag(translation: 768)
    #expect(panel.isAtStop)
    panel.cancelDrag()
    #expect(!panel.isAtStop)
    panel.present(fullyExpanded: true)
    #expect(panel.isAtStop)
}

@Test func sidePaneShowsAStopDuringItsOwnDrag() {
    var panels = DeckPanelsState(extraVisible: false, adaptiveDefaults: true, overlayControls: true)
    panels.configure(width: 1024, portrait: false)
    panels.begin(.effects)
    panels.update(.effects, translation: 40)
    #expect(!panels.isAtStop(.effects))
    panels.update(.effects, translation: 1024)
    #expect(panels.isAtStop(.effects))
    #expect(!panels.isAtStop(.mixer))
    panels.end(.effects, velocity: 0)
    #expect(!panels.isAtStop(.effects))
}

@Test func crossfaderDetentCatchesFastCrossingsWithoutRepeatingNearCentre() {
    var detent = CrossfaderDetent()
    let ticks = [0.2, 0.51, 0.49, 0.5, 0.58, 0.2, 0.85].map { detent.shouldClick(at: $0) }
    #expect(ticks == [false, true, false, false, false, true, true])
    detent.reset()
    let newTouch = detent.shouldClick(at: 0.1)
    #expect(!newTouch)
    detent.reset()
    let centreTap = detent.shouldClick(at: 0.5)
    #expect(centreTap)
}

@Test func panelHapticRequiresACommittedChangeToAnEndStop() {
    var panel = TouchPanelState(minimumExtent: 100, initialExtent: 200)
    panel.beginDrag()
    panel.updateDrag(translation: 30, maximumExtent: 500)
    let partial = panel.endDrag(velocity: 0, maximumExtent: 500)
    #expect(!partial)
    panel.beginDrag()
    panel.updateDrag(translation: 500, maximumExtent: 500)
    let opened = panel.endDrag(velocity: 0, maximumExtent: 500)
    #expect(opened)
    panel.beginDrag()
    panel.updateDrag(translation: 10, maximumExtent: 500)
    let alreadyOpen = panel.endDrag(velocity: 0, maximumExtent: 500)
    #expect(!alreadyOpen)
    panel.beginDrag()
    panel.updateDrag(translation: -500, maximumExtent: 500)
    panel.cancelDrag()
    let cancelled = panel.endDrag(velocity: 0, maximumExtent: 500)
    #expect(!cancelled)
    panel.beginDrag()
    panel.updateDrag(translation: -20, maximumExtent: 500)
    let flickClosed = panel.endDrag(velocity: -700, maximumExtent: 500)
    #expect(flickClosed)
}

@Test func tabletLibraryRetainsLayoutAcrossSwitches() {
    var panel = LibraryPanelState()
    panel.updateViewport(width: 1112, height: 760, presented: false)
    #expect(panel.tabletContentHeight == 0)
    panel.setPresented(true)
    let height = panel.extent
    #expect(height > 132)
    for _ in 0..<10 {
        panel.setPresented(false)
        #expect(panel.extent == 0)
        #expect(!panel.acceptsContentInput)
        #expect(panel.tabletContentHeight == height)
        panel.beginDrag()
        panel.updateDrag(translation: 80)
        #expect(panel.extent == 80)
        #expect(panel.tabletContentHeight == height)
        panel.cancelDrag()
        panel.setPresented(true)
        #expect(panel.extent == height)
    }
    panel.present(fullyExpanded: true)
    panel.setPresented(false)
    panel.updateViewport(width: 1112, height: 540, presented: false)
    #expect(panel.tabletContentHeight == panel.maximumExtent)
    panel.updateViewport(width: 760, height: 1112, presented: false)
    #expect(panel.tabletContentHeight == 0)
}

@Test func expandedBrowserPreservesItsStopAcrossKeyboardResize() {
    var panel = LibraryPanelState()
    panel.updateViewport(width: 1112, height: 774, presented: false)
    panel.present(fullyExpanded: true)
    let full = panel.extent
    panel.updateViewport(width: 1112, height: 430, presented: true)
    #expect(panel.extent == panel.maximumExtent && panel.extent < full)
    panel.updateViewport(width: 1112, height: 774, presented: true)
    #expect(panel.extent == full)
    panel.updateViewport(width: 1112, height: 430, presented: true)
    panel.setPresented(false)
    panel.updateViewport(width: 1112, height: 774, presented: false)
    #expect(panel.extent == 0)
}
