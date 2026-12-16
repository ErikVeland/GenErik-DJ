import TDJCore

struct ScrollingWaveformTile: Equatable {
    static let widthMultiplier = 1.5
    let anchor: Double
    let span: Double
    private let viewportSpan: Double

    init(playhead: Double, viewportSpan: Double) {
        self.viewportSpan = max(1, viewportSpan)
        let step = self.viewportSpan / 2
        anchor = (playhead / step).rounded() * step
        span = self.viewportSpan * Self.widthMultiplier
    }

    func offset(at playhead: Double, width: Double) -> Double {
        (anchor - playhead) / viewportSpan * width
    }
}

enum DeckWaveformPosition {
    case following(generation: UInt64, initialFrame: Double)
    case parked(center: Double, playhead: Double, leadIn: Double?)

    var playingGeneration: UInt64? {
        if case .following(let generation, _) = self { return generation }
        return nil
    }

    func resolve(liveFrame: Double?) -> (center: Double, playhead: Double, leadIn: Double?) {
        switch self {
        case .following(_, let initialFrame):
            let frame = liveFrame ?? initialFrame
            return (frame, frame, nil)
        case .parked(let center, let playhead, let leadIn):
            return (center, playhead, leadIn)
        }
    }
}

#if os(iOS)
import SwiftUI
import UIKit

@MainActor struct ScrollingDeckWaveform: View {
    let model: ReplicaModel
    let deck: DeckID
    let track: Track
    let visibleSeconds: Double
    let grid: BeatGrid?
    let map: BeatGridMap?
    let band: BandWaveform?
    let sections: [ArrangementSection]
    let showsSectionColours: Bool
    let loop: WaveformLoopBounds?
    let position: DeckWaveformPosition
    let size: CGSize
    @State private var clock = WaveformDisplayClock()
    @Environment(\.snapshotWaveformIndexes) private var snapshotIndexes
    @AppStorage(DeckToolSettings.mixingHints) private var mixingHints = true

    var body: some View {
        let span = max(1, visibleSeconds * track.analysis.sampleRate)
        let tileGrid = grid.flatMap { grid in
            WaveformLayers.beatLinesFitTile(
                grid: grid, adaptiveMap: map, span: span * ScrollingWaveformTile.widthMultiplier) ? grid : nil
        }
        let artwork = WaveformTileArtwork(
            track: track, grid: tileGrid, map: tileGrid == nil ? nil : map, band: band,
            sections: showsSectionColours ? sections : [], loop: loop, span: span)
        let parked = position.resolve(liveFrame: nil)
        ZStack {
            if snapshotIndexes.isEmpty {
                RetainedWaveformTile(artwork: artwork, position: position, size: size, clock: clock)
                    .allowsHitTesting(false).accessibilityHidden(true)
            } else {
                let tile = ScrollingWaveformTile(playhead: parked.center, viewportSpan: span)
                artwork.at(tile).frame(width: size.width * ScrollingWaveformTile.widthMultiplier, height: size.height)
                    .offset(x: tile.offset(at: parked.center, width: size.width))
            }
            if tileGrid == nil, let grid {
                ScrollingWaveformMarks(clock: clock, position: position) { center in
                    Canvas { context, bounds in
                        WaveformView.drawBeats(WaveformLayers.beatLines(
                            grid: grid, adaptiveMap: map, left: center - span / 2, span: span,
                            width: 1), in: &context, size: bounds)
                    }
                }
            }
            Rectangle().fill(PerformancePalette.red).frame(width: 2)
                .offset(x: (parked.playhead - parked.center) / span * size.width)
            if let leadIn = parked.leadIn {
                Rectangle().fill(Color(white: 0.8)).frame(width: 1)
                    .offset(x: (leadIn - parked.center) / span * size.width)
            }
            if model.editing.contains(deck) {
                ArrangementWaveformOverlay(model: model, deck: deck, track: track, center: parked.center, span: span)
            } else if mixingHints, model.pendingNativeSelection[deck] == nil,
                let hints = model.controlDisplay[deck].waveformHints
            {
                ScrollingWaveformMarks(clock: clock, position: position) { center in
                    ArrangementHintMarkers(markers: hints, center: center, span: span, overview: false)
                        .frame(width: size.width, height: size.height)
                }
            }
            if model.frozen.contains(deck) || model.hotcuePadsVisible.contains(deck) {
                ScrollingWaveformMarks(clock: clock, position: position) { center in
                    PerformanceOverlay(model: model, deck: deck, span: span, center: center)
                }
            }
        }.frame(width: size.width, height: size.height).clipped()
            .onChange(of: position.playingGeneration, initial: true) { _, generation in
                guard let generation, let frames = model.performanceDisplayFrames else {
                    clock.stop()
                    return
                }
                let core = model.playback.core
                clock.start(on: frames, deck: deck) { [deck, generation] in
                    core.waveformDisplayPosition(deck: deck, generation: generation)
                }
            }
            .onDisappear { clock.stop() }
    }
}

@MainActor private struct ScrollingWaveformMarks<Content: View>: View {
    @ObservedObject var clock: WaveformDisplayClock
    let position: DeckWaveformPosition
    @ViewBuilder let content: (Double) -> Content

    var body: some View { content(position.resolve(liveFrame: clock.frame).center) }
}

@MainActor private struct WaveformTileArtwork {
    let track: Track
    let grid: BeatGrid?
    let map: BeatGridMap?
    let band: BandWaveform?
    let sections: [ArrangementSection]
    let loop: WaveformLoopBounds?
    let span: Double

    func matches(_ other: Self) -> Bool {
        track.id == other.track.id && loop == other.loop && waveform(at: 0) == other.waveform(at: 0)
    }

    private func waveform(at center: Double) -> WaveformView {
        WaveformView(track: track, grid: grid, centerFrame: center,
                     visibleSeconds: span * ScrollingWaveformTile.widthMultiplier / track.analysis.sampleRate,
                     adaptiveMap: map, band: band, sections: sections)
    }

    func at(_ tile: ScrollingWaveformTile) -> some View {
        waveform(at: tile.anchor).equatable()
            .overlay { WaveformLoopOverlay(loop: loop, span: tile.span, center: tile.anchor) }
            .overlay {
                if !sections.isEmpty {
                    ArrangementSectionRail(sections: sections, center: tile.anchor, span: tile.span, overview: false)
                        .equatable()
                }
            }
    }
}

@MainActor private struct RetainedWaveformTile: UIViewControllerRepresentable {
    let artwork: WaveformTileArtwork
    let position: DeckWaveformPosition
    let size: CGSize
    let clock: WaveformDisplayClock

    func makeUIViewController(context: Context) -> WaveformTileController { WaveformTileController() }

    func updateUIViewController(_ controller: WaveformTileController, context: Context) {
        controller.update(artwork: artwork, position: position, size: size, clock: clock)
    }

    static func dismantleUIViewController(_ controller: WaveformTileController, coordinator: ()) {
        controller.detach()
    }
}

@MainActor private final class WaveformTileController: UIViewController, WaveformPositionSink {
    private let host = UIHostingController<AnyView>(rootView: AnyView(EmptyView()))
    private var artwork: WaveformTileArtwork?
    private var tile: ScrollingWaveformTile?
    private var size: CGSize = .zero
    private var isFollowing = false
    private weak var clock: WaveformDisplayClock?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.clipsToBounds = true
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        addChild(host)
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    func update(artwork: WaveformTileArtwork, position: DeckWaveformPosition, size: CGSize, clock: WaveformDisplayClock) {
        loadViewIfNeeded()
        if self.artwork?.matches(artwork) != true || self.size != size { tile = nil }
        self.artwork = artwork
        self.size = size
        isFollowing = position.playingGeneration != nil
        if self.clock !== clock {
            detach()
            self.clock = clock
            clock.attachPositionSink(self)
        }
        present(position.resolve(liveFrame: clock.frame).center)
    }

    func moveWaveform(to frame: Double) {
        if isFollowing { present(frame) }
    }

    func detach() {
        clock?.detachPositionSink(self)
        clock = nil
    }

    private func present(_ frame: Double) {
        guard let artwork, size.width > 0, size.height > 0 else { return }
        let next = ScrollingWaveformTile(playhead: frame, viewportSpan: artwork.span)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if tile != next {
            tile = next
            let width = size.width * ScrollingWaveformTile.widthMultiplier
            host.rootView = AnyView(artwork.at(next).frame(width: width, height: size.height))
            host.view.bounds = CGRect(x: 0, y: 0, width: width, height: size.height)
            host.view.center = CGPoint(x: size.width / 2, y: size.height / 2)
            host.view.layoutIfNeeded()
        }
        host.view.layer.setAffineTransform(CGAffineTransform(translationX: next.offset(at: frame, width: size.width), y: 0))
        CATransaction.commit()
    }
}
#endif
