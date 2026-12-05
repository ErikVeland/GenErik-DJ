import SwiftUI

#if os(iOS)
    import CoreHaptics
    import UIKit
#endif

enum TactileFeedback {
    @MainActor static let isEnabled: Bool = {
        #if os(iOS)
            UIDevice.current.userInterfaceIdiom == .pad
        #else
            false
        #endif
    }()

    static func isAtFaderCentre(value: Double, travel: Double) -> Bool {
        travel > 0 && abs(value - 0.5) * travel <= 2
    }

    #if os(iOS)
        @MainActor private static let loaderImpact = hasHardwareHaptics ? UIImpactFeedbackGenerator(style: .rigid) : nil
        @MainActor private static let selectionFeedback = hasHardwareHaptics ? UISelectionFeedbackGenerator() : nil
        @MainActor private static let panelImpact = hasHardwareHaptics ? UIImpactFeedbackGenerator(style: .soft) : nil
    #endif

    @MainActor static let hasHardwareHaptics: Bool = {
        #if os(iOS)
            UIDevice.current.userInterfaceIdiom == .phone && CHHapticEngine.capabilitiesForHardware().supportsHaptics
        #else
            false
        #endif
    }()

    @MainActor static func prepareLoaderClick() {
        #if os(iOS)
            loaderImpact?.prepare()
        #endif
    }

    @MainActor static func playLoaderClick() {
        #if os(iOS)
            loaderImpact?.impactOccurred()
        #endif
    }

    @MainActor static func playSelection() {
        #if os(iOS)
            selectionFeedback?.selectionChanged()
        #endif
    }

    @MainActor static func playPanelStop() {
        #if os(iOS)
            panelImpact?.impactOccurred()
        #endif
    }

    @MainActor static func selection<Value: Equatable>(whenChanging value: @autoclosure () -> Value, _ change: () -> Void) {
        guard hasHardwareHaptics else {
            change()
            return
        }
        let previous = value()
        change()
        if value() != previous { playSelection() }
    }
}

struct CrossfaderDetent {
    private var previous: Double?
    private var seated = false

    mutating func shouldClick(at value: Double) -> Bool {
        guard value.isFinite else { return false }
        let distance = abs(value - 0.5)
        let crossed = previous.map { ($0 < 0.5) != (value < 0.5) } ?? false
        let clicked = !seated && (distance <= 0.015 || crossed)
        if distance >= 0.04 {
            seated = false
        } else if clicked {
            seated = true
        }
        previous = value
        return clicked
    }

    mutating func reset() { self = Self() }
}

private struct TactilePress: ViewModifier {
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let moves = TactileFeedback.isEnabled && !reduceMotion && pressed
        content.offset(y: moves ? 1.5 : 0)
    }
}

extension View {
    func tactilePress(_ pressed: Bool) -> some View {
        modifier(TactilePress(pressed: pressed))
    }

    @MainActor @ViewBuilder
    func tactilePadButtons() -> some View {
        if TactileFeedback.isEnabled {
            buttonStyle(TactilePadStyle())
        } else {
            self
        }
    }
}

private struct TactilePadStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.tactilePress(configuration.isPressed)
            .opacity(configuration.isPressed ? 0.78 : 1).contentShape(Rectangle())
    }
}
