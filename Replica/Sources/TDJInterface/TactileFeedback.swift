import SwiftUI

#if os(iOS)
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
