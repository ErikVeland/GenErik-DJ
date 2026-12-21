import SwiftUI
import TDJCore

@MainActor struct PerformanceDock: View {
    @Bindable var model: ReplicaModel
    let panelsA: DeckPanelPresentation
    let panelsB: DeckPanelPresentation
    var deckA = DeckID.a
    var deckB = DeckID.b
    let geometry: PerformanceDockGeometry
    @Environment(\.displayScale) private var displayScale
    private var grouped: Bool { geometry.edgeAligned }

    var body: some View {
        ScrollView(.vertical) {
            ZStack(alignment: .topLeading) {
                stack(deck: deckA, panels: panelsA, buttons: geometry.aButtons)
                CrossfaderView(
                    model: model, width: geometry.crossfader.width, showsDeckLabels: false, verticalPadding: 0
                ).frame(height: geometry.crossfader.height).position(
                    x: localX(geometry.crossfader), y: geometry.crossfader.midY)
                stack(deck: deckB, panels: panelsB, buttons: geometry.bButtons)
            }.frame(width: PerformanceDockGeometry.dockWidth, height: geometry.contentHeight).overlay {
                if grouped { panelBorders.allowsHitTesting(false).accessibilityHidden(true) }
            }
        }.scrollDisabled(geometry.fits).scrollIndicators(.hidden).frame(
            width: PerformanceDockGeometry.dockWidth, height: geometry.workArea.height
        ).background(PerformancePalette.frame)
    }

    private func stack(deck: DeckID, panels: DeckPanelPresentation, buttons: [CGRect]) -> some View {
        ZStack(alignment: .topLeading) {
            Button("FX") {
                TactileFeedback.selection(whenChanging: panels.effectsVisible) { panels.toggleEffects() }
            }.foregroundStyle(
                panels.effectsVisible ? Color.orange : PerformancePalette.secondaryText
            ).overlay(alignment: .topLeading) {
                Text(deck.rawValue.uppercased()).font(.system(size: 11, weight: .bold)).padding(4).allowsHitTesting(
                    false
                ).accessibilityHidden(true)
            }.accessibilityLabel("Effects for deck \(deck.rawValue.uppercased())").dockTarget(
                buttons[0], originX: geometry.workArea.width)
            Button("EQ") {
                TactileFeedback.selection(whenChanging: panels.mixerVisible) { panels.toggleMixer() }
            }.foregroundStyle(
                panels.mixerVisible ? PerformancePalette.cyan : PerformancePalette.secondaryText
            ).accessibilityLabel("EQ and filter for deck \(deck.rawValue.uppercased())").dockTarget(
                buttons[1], originX: geometry.workArea.width)
            Button {
                model.toggleLoopFromButton(deck: deck, syncedExit: true)
            } label: {
                Image(systemName: "repeat")
            }.foregroundStyle(
                model.controlDisplay[deck].loopEnabled
                    ? PerformancePalette.syncGreen : PerformancePalette.text
            ).disabled(model.track(deck) == nil).accessibilityLabel("Loop on deck \(deck.rawValue.uppercased())")
                .dockTarget(buttons[2], originX: geometry.workArea.width)
            DeckPlaybackButton(model: model, deck: deck)
                .progressViewStyle(DockLoadProgressStyle())
                .dockTarget(buttons[3], originX: geometry.workArea.width)
        }.font(.system(size: 22, weight: .heavy)).buttonStyle(DeckRailButtonStyle(grouped: grouped))
    }

    private var panelBorders: some View {
        let rowWidth = geometry.crossfader.width
        let left = localX(geometry.crossfader) - rowWidth / 2
        let pixel = 1 / displayScale
        let ink = PerformancePalette.secondaryText.opacity(0.45)
        let seams = geometry.aButtons.dropFirst().map(\.minY)
            + [geometry.crossfader.minY] + geometry.bButtons.map(\.minY)

        return ZStack(alignment: .topLeading) {
            Rectangle().strokeBorder(ink, lineWidth: pixel).frame(
                width: rowWidth, height: geometry.contentHeight
            ).offset(x: left)
            Path { path in
                for y in seams {
                    path.addRect(CGRect(x: left, y: floor(y * displayScale) / displayScale, width: rowWidth, height: pixel))
                }
            }.fill(ink)
        }
    }

    private func localX(_ rectangle: CGRect) -> CGFloat { rectangle.midX - geometry.workArea.width }
}

private struct DockLoadProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        Ring().allowsHitTesting(false)
    }

    private struct Ring: View {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var spinning = false

        var body: some View {
            Circle().trim(from: 0, to: 0.75)
                .stroke(PerformancePalette.cyan, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .frame(width: 36, height: 36)
                .rotationEffect(.degrees(spinning ? 360 : 0))
                .onChange(of: reduceMotion, initial: true) { _, reduce in
                    if reduce {
                        spinning = false
                    } else {
                        withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { spinning = true }
                    }
                }
        }
    }
}

extension View {
    fileprivate func dockTarget(_ rectangle: CGRect, originX: CGFloat) -> some View {
        frame(width: rectangle.width, height: rectangle.height).position(x: rectangle.midX - originX, y: rectangle.midY)
    }
}
