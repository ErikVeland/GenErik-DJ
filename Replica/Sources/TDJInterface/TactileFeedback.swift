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
        @MainActor private static let loaderImpact: UIImpactFeedbackGenerator? = {
            guard UIDevice.current.userInterfaceIdiom == .phone,
                CHHapticEngine.capabilitiesForHardware().supportsHaptics
            else { return nil }
            return UIImpactFeedbackGenerator(style: .rigid)
        }()
    #endif

    @MainActor static var hasLoaderHaptics: Bool {
        #if os(iOS)
            loaderImpact != nil
        #else
            false
        #endif
    }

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
