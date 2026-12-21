import QuartzCore
import SwiftUI
import TDJCore
#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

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
            DeckPlaybackButton(model: model, deck: deck, usesDockLoadingRing: true)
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

struct DockLoadProgressStyle: ProgressViewStyle {
    let isLoading: Bool

    func makeBody(configuration: Configuration) -> some View {
        Ring(isLoading: isLoading).opacity(isLoading ? 1 : 0).allowsHitTesting(false)
    }

    private struct Ring: View {
        let isLoading: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            DockLoadRing(rotates: isLoading && !reduceMotion)
                .frame(width: DockLoadRing.diameter, height: DockLoadRing.diameter)
        }
    }
}

@MainActor struct DockLoadRing {
    static let diameter: CGFloat = 38
    static let rotationKey = "transform.rotation.z"
    #if os(macOS)
        private static let clockwiseTurn = -2 * Double.pi
    #else
        private static let clockwiseTurn = 2 * Double.pi
    #endif
    let rotates: Bool
    @Environment(\.displayScale) private var displayScale

    func makeCoordinator() -> CAShapeLayer {
        let ring = CAShapeLayer()
        ring.frame = CGRect(x: 0, y: 0, width: Self.diameter, height: Self.diameter)
        let arc = Circle().trim(from: 0, to: 0.75).path(in: ring.bounds.insetBy(dx: 1, dy: 1))
        ring.fillColor = nil
        #if os(macOS)
            let flip = CGAffineTransform(translationX: 0, y: Self.diameter).scaledBy(x: 1, y: -1)
            ring.path = arc.applying(flip).cgPath
            ring.strokeColor = NSColor(PerformancePalette.cyan).cgColor
        #else
            ring.path = arc.cgPath
            ring.strokeColor = UIColor(PerformancePalette.cyan).cgColor
        #endif
        ring.lineWidth = 2
        ring.lineCap = .round
        return ring
    }

    /**
     * Keeps the ring rotation on its layer across repeated view updates.
     */
    func update(_ ring: CAShapeLayer, displayScale: CGFloat) {
        if ring.contentsScale != displayScale { ring.contentsScale = displayScale }
        let key = Self.rotationKey
        guard rotates else {
            ring.removeAnimation(forKey: key)
            return
        }
        guard ring.animation(forKey: key) == nil else { return }
        let rotation = CABasicAnimation(keyPath: key)
        rotation.fromValue = 0.0
        rotation.toValue = Self.clockwiseTurn
        rotation.duration = 1
        rotation.timingFunction = CAMediaTimingFunction(name: .linear)
        rotation.repeatCount = .greatestFiniteMagnitude
        ring.add(rotation, forKey: key)
    }
}

#if os(macOS)
    extension DockLoadRing: NSViewRepresentable {
        func makeNSView(context: Context) -> NSView {
            let view = NSView(frame: context.coordinator.frame)
            view.layer = context.coordinator
            view.wantsLayer = true
            return view
        }

        func updateNSView(_ view: NSView, context: Context) { update(context.coordinator, displayScale: displayScale) }
        static func dismantleNSView(_ view: NSView, coordinator: CAShapeLayer) {
            coordinator.removeAnimation(forKey: rotationKey)
        }
    }
#else
    extension DockLoadRing: UIViewRepresentable {
        func makeUIView(context: Context) -> UIView {
            let view = UIView(frame: context.coordinator.frame)
            view.isUserInteractionEnabled = false
            view.layer.addSublayer(context.coordinator)
            return view
        }

        func updateUIView(_ view: UIView, context: Context) { update(context.coordinator, displayScale: displayScale) }
        static func dismantleUIView(_ view: UIView, coordinator: CAShapeLayer) {
            coordinator.removeAnimation(forKey: rotationKey)
        }
    }
#endif

extension View {
    fileprivate func dockTarget(_ rectangle: CGRect, originX: CGFloat) -> some View {
        frame(width: rectangle.width, height: rectangle.height).position(x: rectangle.midX - originX, y: rectangle.midY)
    }
}
