import TDJCore

struct ScrollingWaveformTile {
    static let widthMultiplier = 1.5
    static let presentationSlotCount = 5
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

    var presentationSlot: Int {
        let count = Self.presentationSlotCount
        let slot = Int(index.truncatingRemainder(dividingBy: Double(count)))
        return (slot + count) % count
    }

    var preparationWindow: [Self] { [0, 1, -1, 2, -2].map(strip) }

    func preparationWindow(loopStart: Double?) -> [Self] {
        var window = preparationWindow
        guard let loopStart else { return window }
        let entry = Self(playhead: loopStart, viewportSpan: viewportSpan)
        for strip in entry.visibleStrips where abs(strip.index - index) > 2 {
            window.append(strip)
        }
        return window
    }

    private func strip(at offset: Int) -> Self {
        .init(index: index + Double(offset), viewportSpan: viewportSpan)
    }

    func offset(at playhead: Double, width: Double) -> Double {
        (anchor - playhead) / viewportSpan * width
    }
}

enum DeckWaveformPosition {
    case following(generation: UInt64, initialFrame: Double)
    case queued(generation: UInt64, center: Double, playhead: Double, leadIn: Double?)
    case parked(center: Double, playhead: Double, leadIn: Double?)

    var playingGeneration: UInt64? {
        switch self {
        case .following(let generation, _), .queued(let generation, _, _, _): generation
        case .parked: nil
        }
    }

    func resolve(liveFrame: Double?) -> (center: Double, playhead: Double, leadIn: Double?) {
        switch self {
        case .following(_, let initialFrame):
            let frame = liveFrame ?? initialFrame
            return (frame, frame, nil)
        case .queued(_, let center, let playhead, let leadIn):
            if let liveFrame { return (liveFrame, liveFrame, nil) }
            return (center, playhead, leadIn)
        case .parked(let center, let playhead, let leadIn):
            return (center, playhead, leadIn)
        }
    }
}

// The parent observes deck changes. A clock tick only moves the prepared overlay values.
struct ScrollingOverlayState: Equatable {
    let editing: Bool
    let pending: Bool
    let frozen: Bool
    let hints: ArrangementWaveformMarkers?
    let cues: [Int: PerformanceCue]

    @MainActor init(model: ReplicaModel, deck: DeckID, trackID: String, mixingHints: Bool) {
        editing = model.editing.contains(deck)
        pending = model.pendingNativeSelection[deck] != nil
        frozen = model.frozen.contains(deck)
        hints = mixingHints && !pending && !editing ? model.controlDisplay[deck].waveformHints : nil
        cues = !frozen && model.hotcuePadsVisible.contains(deck) ? model.performance.cues[trackID] ?? [:] : [:]
    }
}

#if os(iOS)
import SwiftUI
import UIKit

private struct WaveformCenterKey: EnvironmentKey {
    static let defaultValue = 0.0
}

private extension EnvironmentValues {
    var waveformCenter: Double {
        get { self[WaveformCenterKey.self] }
        set { self[WaveformCenterKey.self] = newValue }
    }
}

private struct WaveformTileOffset: ViewModifier {
    let tile: ScrollingWaveformTile
    let width: Double
    @Environment(\.waveformCenter) private var center

    func body(content: Content) -> some View {
        content.offset(x: tile.offset(at: center, width: width / ScrollingWaveformTile.widthMultiplier))
    }
}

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
    let overlays: ScrollingOverlayState
    @State private var cueCache = WaveformPerformanceMarkCache()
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
                                     band: band, sections: showsSectionColours ? sections : [], tile: tile, loopStart: loop?.start,
                                     size: CGSize(width: tileWidth, height: size.height))
                .equatable().frame(width: tileWidth, height: size.height)
                .environment(\.waveformCenter, center)
                .overlay {
                    if let loop {
                        WaveformLoopOverlay(loop: loop, span: tile.span, center: tile.anchor)
                            .equatable().offset(x: tileOffset)
                    }
                }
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
            if overlays.editing {
                ArrangementWaveformOverlay(model: model, deck: deck, track: track, center: center, span: span)
            } else if !overlays.pending {
                if !sections.isEmpty {
                    ArrangementSectionRail(sections: sections, center: tile.anchor, span: tile.span, overview: false)
                        .equatable().frame(width: tileWidth, height: size.height).offset(x: tileOffset)
                }
                if let hints = overlays.hints {
                    ArrangementHintMarkers(markers: hints, center: center, span: span, overview: false)
                        .frame(width: size.width, height: size.height)
                }
            }
            if overlays.frozen {
                PerformanceOverlay(model: model, deck: deck, span: span, center: center)
            } else if !overlays.cues.isEmpty {
                Canvas { context, bounds in
                    cueCache.prepare(loop: nil, cues: overlays.cues, span: span, size: bounds)
                        .drawCues(centeredAt: center, in: context)
                }.clipped().allowsHitTesting(false)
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

@MainActor private struct ScrollingWaveformArtwork: View, Equatable {
    let track: Track
    let grid: BeatGrid?
    let map: BeatGridMap?
    let band: BandWaveform?
    let sections: [ArrangementSection]
    let tile: ScrollingWaveformTile
    let loopStart: Double?
    let size: CGSize
    @Environment(\.displayScale) private var displayScale
    @Environment(\.snapshotWaveformIndexes) private var snapshotIndexes
    @State private var cache = WaveformRasterWindow()

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.track.id == rhs.track.id && WaveformIndexKey(lhs.track.analysis) == WaveformIndexKey(rhs.track.analysis)
            && lhs.track.analysis.waveformDecodedFrames == rhs.track.analysis.waveformDecodedFrames
            && lhs.band?.maximum == rhs.band?.maximum && lhs.band?.frameCount == rhs.band?.frameCount
            && lhs.sections == rhs.sections && lhs.grid == rhs.grid && lhs.map == rhs.map && lhs.size == rhs.size
            && lhs.loopStart == rhs.loopStart && lhs.tile.index == rhs.tile.index && lhs.tile.span == rhs.tile.span
    }

    var body: some View {
        let analysis = track.analysis
        let usableBand = band.flatMap { $0.frameCount == analysis.frameCount ? $0 : nil }
        let configuration = WaveformRasterWindow.Configuration(
            analysis: WaveformIndexKey(analysis), decodedFrames: analysis.waveformDecodedFrames,
            bandMaximum: usableBand?.maximum, sections: sections, size: size, scale: max(1, displayScale), span: tile.span)
        let request = WaveformRasterWindow.Request(configuration: configuration, index: tile.index, loopStart: loopStart)
        let strip = WaveformRasterStripLayout(tile: tile, tileSize: size, scale: configuration.scale)
        ZStack {
            if snapshotIndexes.isEmpty, cache.coversViewport(of: tile, configuration: configuration) {
                WaveformRasterSurface(tile: tile, layout: strip, size: size, strips: tile.presentationWindow.map {
                    ($0, cache.image(for: $0, configuration: configuration))
                })
                if let grid {
                    Canvas { context, bounds in
                        WaveformView.drawBeats(WaveformLayers.beatLines(
                            grid: grid, adaptiveMap: map, left: tile.anchor - tile.span / 2, span: tile.span,
                            width: 1), in: &context, size: bounds)
                    }.modifier(WaveformTileOffset(tile: tile, width: size.width))
                }
            } else {
                WaveformView(track: track, grid: grid, centerFrame: tile.anchor,
                             visibleSeconds: tile.span / analysis.sampleRate, adaptiveMap: map,
                             band: band, sections: sections, resolution: snapshotIndexes.isEmpty ? .preview : .display)
                    .equatable().modifier(WaveformTileOffset(tile: tile, width: size.width))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
            .task(id: request, priority: .utility) {
                guard snapshotIndexes.isEmpty else { return }
                let window = tile.preparationWindow(loopStart: loopStart)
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

@MainActor private struct WaveformRasterSurface: UIViewRepresentable {
    let tile: ScrollingWaveformTile
    let layout: WaveformRasterStripLayout
    let size: CGSize
    let strips: [(ScrollingWaveformTile, CGImage?)]
    @Environment(\.waveformCenter) private var center

    func makeUIView(context: Context) -> Surface { Surface(frame: .zero) }

    func updateUIView(_ view: Surface, context: Context) {
        let crop = layout.contentsRect
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Move all strips together. Replace images and reset their positions in this transaction.
        let translation = tile.offset(at: center, width: layout.width * 2)
        view.layer.sublayerTransform = CATransform3DMakeTranslation(translation, 0, 0)
        for (candidate, image) in strips {
            let frame = CGRect(x: (size.width - layout.width) / 2 + (candidate.index - tile.index) * layout.width,
                               y: 0, width: layout.width, height: layout.height)
            view.update(slot: candidate.presentationSlot, frame: frame, crop: crop,
                        image: image)
        }
        CATransaction.commit()
    }

    final class Surface: UIView {
        private let slots = (0..<ScrollingWaveformTile.presentationSlotCount).map { _ in CALayer() }
        private var images = [CGImage?](repeating: nil, count: ScrollingWaveformTile.presentationSlotCount)

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            clipsToBounds = false
            for slot in slots { layer.addSublayer(slot) }
        }

        required init?(coder: NSCoder) { nil }

        func update(slot: Int, frame: CGRect, crop: CGRect, image: CGImage?) {
            let strip = slots[slot]
            if strip.frame != frame { strip.frame = frame }
            if strip.contentsRect != crop { strip.contentsRect = crop }
            if images[slot] !== image {
                images[slot] = image
                strip.contents = image
            }
        }
    }
}
#endif
