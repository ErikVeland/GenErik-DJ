import TDJCore

struct ScrollingWaveformTile {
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
    @Environment(\.isSceneCaptured) private var isSceneCaptured
    @Environment(\.performanceDisplayFrames) private var displayFrames
    @StateObject private var clock = WaveformDisplayClock()

    var body: some View {
        let frames = position.resolve(liveFrame: clock.frame)
        let center = frames.center
        let span = max(1, visibleSeconds * track.analysis.sampleRate)
        let tile = ScrollingWaveformTile(playhead: center, viewportSpan: span)
        let tileWidth = size.width * ScrollingWaveformTile.widthMultiplier
        let tileOffset = tile.offset(at: center, width: size.width)
        let tileGrid = grid.flatMap { grid in
            WaveformLayers.beatLinesFitTile(grid: grid, adaptiveMap: map, span: tile.span) ? grid : nil
        }
        ZStack {
            WaveformView(track: track, grid: tileGrid, centerFrame: tile.anchor,
                         visibleSeconds: tile.span / track.analysis.sampleRate,
                         adaptiveMap: tileGrid == nil ? nil : map, band: band,
                         sections: showsSectionColours ? sections : [])
                .equatable().frame(width: tileWidth, height: size.height)
                .overlay { WaveformLoopOverlay(loop: loop, span: tile.span, center: tile.anchor) }
                .offset(x: tileOffset)
            if tileGrid == nil, let grid {
                Canvas { context, bounds in
                    WaveformView.drawBeats(WaveformLayers.beatLines(
                        grid: grid, adaptiveMap: map, left: center - span / 2, span: span,
                        width: 1), in: &context, size: bounds)
                }
            }
            Rectangle().fill(PerformancePalette.red).frame(width: 2)
                .offset(x: (frames.playhead - center) / span * size.width)
            if let leadIn = frames.leadIn {
                Rectangle().fill(Color(white: 0.8)).frame(width: 1)
                    .offset(x: (leadIn - center) / span * size.width)
            }
            if model.editing.contains(deck) {
                ArrangementWaveformOverlay(model: model, deck: deck, track: track, center: center, span: span)
            } else if model.pendingNativeSelection[deck] == nil {
                if !sections.isEmpty {
                    ArrangementSectionRail(sections: sections, center: tile.anchor, span: tile.span, overview: false)
                        .equatable().frame(width: tileWidth, height: size.height).offset(x: tileOffset)
                }
                ArrangementWaveformHints(model: model, deck: deck, center: center, span: span)
                    .frame(width: size.width, height: size.height)
            }
            PerformanceOverlay(model: model, deck: deck, span: span, center: center)
        }.frame(width: size.width, height: size.height).clipped()
            .onChange(of: position.playingGeneration, initial: true) { _, generation in
                guard let generation else {
                    clock.stop()
                    return
                }
                let core = model.playback.core
                let frames = displayFrames ?? PerformanceDisplayFrames(isCaptured: isSceneCaptured)
                clock.start(on: frames) { [deck, generation] in
                    core.waveformDisplayPosition(deck: deck, generation: generation)
                }
            }
            .onChange(of: isSceneCaptured) { _, captured in
                if displayFrames == nil { clock.setCaptured(captured) }
            }
            .onDisappear { clock.stop() }
    }
}
#endif
