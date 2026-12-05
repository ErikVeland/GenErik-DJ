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
