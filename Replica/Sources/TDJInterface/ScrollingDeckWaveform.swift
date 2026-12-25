import SwiftUI
import TDJCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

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

    func visibleStripsWithLoopReturn(loopStart: Double?) -> [Self] {
        guard let loopStart else { return [] }
        let entry = Self(playhead: loopStart, viewportSpan: viewportSpan)
        return visibleStrips + entry.visibleStrips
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
        cues = !frozen && model.hotcuePadsVisible.contains(deck) ? model.controlDisplay[deck].cues(for: trackID) : [:]
    }
}

#if os(macOS)
private struct ReplayScrollingWaveformsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var replayScrollingWaveforms: Bool {
        get { self[ReplayScrollingWaveformsKey.self] }
        set { self[ReplayScrollingWaveformsKey.self] = newValue }
    }
}
#endif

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
    let rasterCache: DeckWaveformRasterCache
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
        let keepsPreviousHeight = position.playingGeneration != nil || model.controlDisplay.hasActiveDeck
        ZStack {
            ScrollingWaveformArtwork(track: track, grid: tileGrid, map: tileGrid == nil ? nil : map,
                                     band: band, sections: showsSectionColours ? sections : [], tile: tile, loopStart: loop?.start,
                                     keepsPreviousHeight: keepsPreviousHeight,
                                     size: CGSize(width: tileWidth, height: size.height), rasterCache: rasterCache)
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

/**
 * Retains exact strips when the deck shows a pending preview between loaded views.
 */
@MainActor final class DeckWaveformRasterCache {
    var window: WaveformRasterWindow?
}

@MainActor private struct ScrollingWaveformArtwork: View, Equatable {
    let track: Track
    let grid: BeatGrid?
    let map: BeatGridMap?
    let band: BandWaveform?
    let sections: [ArrangementSection]
    let tile: ScrollingWaveformTile
    let loopStart: Double?
    let keepsPreviousHeight: Bool
    let size: CGSize
    let rasterCache: DeckWaveformRasterCache
    @Environment(\.displayScale) private var displayScale
    @Environment(\.snapshotWaveformIndexes) private var snapshotIndexes
    @State private var activeWindow: WaveformRasterWindow?

    private var cache: WaveformRasterWindow {
        get { activeWindow ?? rasterCache.window ?? WaveformRasterWindow() }
        nonmutating set { activeWindow = newValue }
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.rasterCache === rhs.rasterCache && lhs.track.id == rhs.track.id
            && WaveformIndexKey(lhs.track) == WaveformIndexKey(rhs.track)
            && lhs.track.analysis.waveformDecodedFrames == rhs.track.analysis.waveformDecodedFrames
            && lhs.band?.maximum == rhs.band?.maximum && lhs.band?.frameCount == rhs.band?.frameCount
            && lhs.sections == rhs.sections && lhs.grid == rhs.grid && lhs.map == rhs.map && lhs.size == rhs.size
            && lhs.loopStart == rhs.loopStart && lhs.keepsPreviousHeight == rhs.keepsPreviousHeight
            && lhs.tile.index == rhs.tile.index && lhs.tile.span == rhs.tile.span
    }

    var body: some View {
        let analysis = track.analysis
        let usableBand = band.flatMap { $0.frameCount == analysis.frameCount ? $0 : nil }
        let configuration = WaveformRasterWindow.Configuration(
            analysis: WaveformIndexKey(track), decodedFrames: analysis.waveformDecodedFrames,
            bandMaximum: usableBand?.maximum, sections: sections, size: size, scale: max(1, displayScale), span: tile.span)
        let request = WaveformRasterWindow.Request(configuration: configuration, index: tile.index, loopStart: loopStart,
                                                   keepsPreviousHeight: keepsPreviousHeight)
        let strip = WaveformRasterStripLayout(tile: tile, tileSize: size, scale: configuration.scale)
        ZStack {
            if snapshotIndexes.isEmpty, cache.coversViewport(of: tile, configuration: configuration) {
                WaveformRasterSurface(presentation: WaveformRasterPresentation(tile: tile, layout: strip, size: size) {
                    cache.bitmap(for: $0, configuration: configuration)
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
            .onDisappear {
                if let activeWindow { rasterCache.window = activeWindow }
            }
            #if os(iOS)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                activeWindow?.discardPreviousHeight()
                rasterCache.window = nil
            }
            #endif
            .task(id: request, priority: .utility) {
                guard snapshotIndexes.isEmpty, !Task.isCancelled else { return }
                let window = tile.preparationWindow(loopStart: loopStart)
                var retained = cache
                rasterCache.window = nil
                retained.retain(window, configuration: configuration, keepsPreviousHeight: keepsPreviousHeight) {
                    tile.visibleStripsWithLoopReturn(loopStart: loopStart)
                }
                cache = retained
                let source = await WaveformRasterSource.prepare(track: track, band: usableBand, sections: sections)
                for candidate in window {
                    guard !Task.isCancelled else { return }
                    if cache.bitmap(for: candidate, configuration: configuration) != nil { continue }
                    let bitmap = await WaveformRasterWorker.shared.render(
                        source, left: strip.left(of: candidate), span: strip.bitmapSpan,
                        size: strip.bitmapSize, scale: configuration.scale, pixelWidth: strip.bitmapPixels)
                    guard !Task.isCancelled else { return }
                    if let bitmap { cache.store(bitmap, for: candidate, configuration: configuration) }
                }
            }
    }
}

@MainActor struct WaveformRasterSurface {
    let presentation: WaveformRasterPresentation
    @Environment(\.waveformCenter) private var center
}

#if os(macOS)
extension WaveformRasterSurface: NSViewRepresentable {
    func makeNSView(context: Context) -> Surface { Surface(frame: .zero) }

    func updateNSView(_ view: Surface, context: Context) {
        view.raster.update(presentation, center: center)
    }

    final class Surface: NSView {
        let raster = WaveformRasterLayers()

        override init(frame: CGRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.addSublayer(raster.root)
        }

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        required init?(coder: NSCoder) { nil }
    }
}
#else
extension WaveformRasterSurface: UIViewRepresentable {

    func makeUIView(context: Context) -> Surface { Surface(frame: .zero) }

    func updateUIView(_ view: Surface, context: Context) {
        view.raster.update(presentation, center: center)
    }

    final class Surface: UIView {
        let raster = WaveformRasterLayers()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            clipsToBounds = false
            layer.addSublayer(raster.root)
        }

        required init?(coder: NSCoder) { nil }
    }
}
#endif
