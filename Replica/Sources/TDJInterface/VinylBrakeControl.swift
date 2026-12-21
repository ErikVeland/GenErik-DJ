import Foundation
import SwiftUI
import TDJCore
#if os(iOS)
    import UIKit
#endif

enum VinylBrakeSettings {
    static func duration(in defaults: UserDefaults = .standard) -> Double {
        guard defaults.object(forKey: DeckToolSettings.vinylStopDuration) != nil else { return 1 }
        let value = defaults.double(forKey: DeckToolSettings.vinylStopDuration)
        return value.isFinite ? min(5, max(0.2, value)) : 1
    }
}

/// Contact release leaves the sample-clock slowdown running.
@MainActor final class VinylBrakeGestureSession {
    private var owner: Int?
    private var origin = 0.0
    private var lastStrength = 1.0
    func handle(_ event: SurfaceEvent, height: Double, begin: () -> Void, shape: (Double) -> Void) {
        if event.phase == .cancelled {
            owner = nil
            return
        }
        if owner == nil {
            guard event.phase == .began, let point = event.remaining.first else { return }
            owner = point.id
            origin = point.y
            lastStrength = 1
            begin()
        }
        guard let point = event.points.first(where: { $0.id == owner }) else { return }
        if event.ending.contains(point.id) {
            owner = nil
            return
        }
        let travel = (point.y - origin) * height
        let strength = min(4, max(0.25, pow(2, travel / 50)))
        if abs(strength - lastStrength) > 0.005 {
            lastStrength = strength
            shape(strength)
        }
    }
}

extension ReplicaModel {
    public func beginBrake(deck: DeckID, duration: Double = 1) {
        guard !preparingPlayback.contains(deck) else { return }
        do {
            try playback.brake(.begin, value: duration, deck: deck)
            refreshPlayback()
        } catch { status = error.localizedDescription }
    }
    public func shapeBrake(deck: DeckID, strength: Double) {
        do {
            try playback.brake(.strength, value: strength, deck: deck)
            refreshPlayback()
        } catch { status = error.localizedDescription }
    }
    public func resumeBrake(deck: DeckID) {
        do {
            try playback.brake(.resume, deck: deck)
            refreshPlayback()
        } catch { status = error.localizedDescription }
    }
}

struct DeckPlaybackButton: View {
    struct Presentation {
        enum Action: String {
            case play = "Play"
            case cancelQueuedPlay = "Cancel queued play"
            case stop = "Stop"
        }

        let action: Action
        let highlighted: Bool
        let showsStopOutsideIPad: Bool

        func symbol(usesIPadPlayIndicator: Bool) -> String {
            showsStopOutsideIPad && !usesIPadPlayIndicator ? "stop.fill" : "play.fill"
        }
    }

    @Bindable var model: ReplicaModel
    let deck: DeckID
    var usesDockLoadingRing = false
    @AppStorage(DeckToolSettings.vinylStop) private var vinylStop = false

    private var usesIPadPlayIndicator: Bool {
        #if os(iOS)
            UIDevice.current.userInterfaceIdiom == .pad
        #else
            false
        #endif
    }

    var presentation: Presentation {
        let control = model.controlDisplay[deck]
        let preparing = model.isPreparingTrack(deck)
        let padPreview = model.hotcuePreviewContacts[deck].map {
            !$0.promoted && $0.generation == model.playback.generations[deck]
        } ?? false
        let preview = padPreview || control.isWaveformAudition
        let playIntent = control.phase.active || control.slicePlayPromoted
        let showsStop = !preview && !preparing && playIntent && !control.braking
        let queued = model.hasPendingPlay(deck) || (!preview && !preparing && control.phase == .queued)
        let action: Presentation.Action = if queued {
            .cancelQueuedPlay
        } else if showsStop {
            .stop
        } else {
            .play
        }
        return .init(action: action, highlighted: queued || (!preview && playIntent), showsStopOutsideIPad: showsStop)
    }

    var body: some View {
        let presentation = presentation
        let preparing = model.isPreparingTrack(deck)
        Button {
            model.pressPlay(deck: deck, vinylStop: vinylStop)
        } label: {
            ZStack {
                Image(systemName: presentation.symbol(usesIPadPlayIndicator: usesIPadPlayIndicator)).foregroundStyle(
                    presentation.highlighted ? PerformancePalette.syncGreen : Color(white: 0.65))
                if usesDockLoadingRing {
                    ProgressView().controlSize(.small).progressViewStyle(DockLoadProgressStyle(isLoading: preparing))
                        .accessibilityHidden(!preparing)
                } else if preparing {
                    ProgressView().controlSize(.small)
                }
            }
        }.disabled(model.track(deck) == nil && !preparing).accessibilityLabel(
            "\(presentation.action.rawValue) deck \(deck.rawValue.uppercased())"
        )
    }
}
