import TDJCore

struct ScrollingWaveformTile {
    static let widthMultiplier = 1.5
    let index: Double
    let anchor: Double
    let span: Double
    private let viewportSpan: Double

    init(playhead: Double, viewportSpan: Double) {
        let viewportSpan = max(1, viewportSpan)
        self.init(index: (playhead / (viewportSpan / 2)).rounded(), viewportSpan: viewportSpan)
    }

    private init(index: Double, viewportSpan: Double) {
        self.index = index
        self.viewportSpan = viewportSpan
        anchor = index * (viewportSpan / 2)
        span = viewportSpan * Self.widthMultiplier
    }

    var stripSpan: Double { viewportSpan / 2 }

    var visibleStrips: [Self] { [-1, 0, 1].map(strip) }

    var presentationWindow: [Self] { (-2...2).map(strip) }

    var preparationWindow: [Self] { [0, 1, -1, 2, -2].map(strip) }

    private func strip(at offset: Int) -> Self {
        .init(index: index + Double(offset), viewportSpan: viewportSpan)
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
            ScrollingWaveformArtwork(track: track, grid: tileGrid, map: tileGrid == nil ? nil : map,
                                     band: band, sections: showsSectionColours ? sections : [], tile: tile,
                                     size: CGSize(width: tileWidth, height: size.height))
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

@MainActor private struct ScrollingWaveformArtwork: View, Equatable {
    let track: Track
    let grid: BeatGrid?
    let map: BeatGridMap?
    let band: BandWaveform?
    let sections: [ArrangementSection]
    let tile: ScrollingWaveformTile
    let size: CGSize
    @Environment(\.displayScale) private var displayScale
    @Environment(\.snapshotWaveformIndexes) private var snapshotIndexes
    @State private var cache = WaveformRasterWindow()

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.track.id == rhs.track.id && WaveformIndexKey(lhs.track.analysis) == WaveformIndexKey(rhs.track.analysis)
            && lhs.track.analysis.waveformDecodedFrames == rhs.track.analysis.waveformDecodedFrames
            && lhs.band?.maximum == rhs.band?.maximum && lhs.band?.frameCount == rhs.band?.frameCount
            && lhs.sections == rhs.sections && lhs.grid == rhs.grid && lhs.map == rhs.map && lhs.size == rhs.size
            && lhs.tile.index == rhs.tile.index && lhs.tile.span == rhs.tile.span
    }

    var body: some View {
        let analysis = track.analysis
        let usableBand = band.flatMap { $0.frameCount == analysis.frameCount ? $0 : nil }
        let configuration = WaveformRasterWindow.Configuration(
            analysis: WaveformIndexKey(analysis), decodedFrames: analysis.waveformDecodedFrames,
            bandMaximum: usableBand?.maximum, sections: sections, size: size, scale: max(1, displayScale), span: tile.span)
        let request = WaveformRasterWindow.Request(configuration: configuration, index: tile.index)
        let strip = WaveformRasterStripLayout(tile: tile, tileSize: size, scale: configuration.scale)
        ZStack {
            if snapshotIndexes.isEmpty, cache.coversViewport(of: tile, configuration: configuration) {
                ForEach(tile.presentationWindow, id: \.index) { candidate in
                    if let image = cache.image(for: candidate, configuration: configuration) {
                        Image(decorative: image, scale: configuration.scale, orientation: .up).resizable()
                            .frame(width: strip.bitmapSize.width, height: size.height)
                            .frame(width: strip.width, height: size.height).clipped()
                            .offset(x: (candidate.index - tile.index) * strip.width)
                    }
                }
                if let grid {
                    Canvas { context, bounds in
                        WaveformView.drawBeats(WaveformLayers.beatLines(
                            grid: grid, adaptiveMap: map, left: tile.anchor - tile.span / 2, span: tile.span,
                            width: 1), in: &context, size: bounds)
                    }
                }
            } else {
                WaveformView(track: track, grid: grid, centerFrame: tile.anchor,
                             visibleSeconds: tile.span / analysis.sampleRate, adaptiveMap: map,
                             band: band, sections: sections, resolution: snapshotIndexes.isEmpty ? .preview : .display)
                    .equatable()
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
            .task(id: request, priority: .utility) {
                guard snapshotIndexes.isEmpty else { return }
                let window = tile.preparationWindow
                cache.retain(window, configuration: configuration)
                let index = await WaveformIndexes.shared.load(analysis)
                let source = WaveformRasterSource(index: index, framesPerBin: analysis.waveformFramesPerBin,
                                                  band: usableBand, decodedFrames: analysis.waveformDecodedFrames,
                                                  sections: sections)
                for candidate in window {
                    guard !Task.isCancelled else { return }
                    if cache.image(for: candidate, configuration: configuration) != nil { continue }
                    let bitmap = await WaveformRasterWorker.shared.render(
                        source, left: strip.left(of: candidate), span: strip.bitmapSpan,
                        size: strip.bitmapSize, scale: configuration.scale, pixelWidth: strip.bitmapPixels)
                    guard !Task.isCancelled else { return }
                    if let bitmap { cache.store(bitmap, for: candidate, configuration: configuration) }
                }
            }
    }
}
#endif
