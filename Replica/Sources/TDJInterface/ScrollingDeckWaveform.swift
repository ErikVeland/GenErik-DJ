import QuartzCore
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

enum WaveformDisplayCadence {
    static func range(isCaptured: Bool) -> CAFrameRateRange {
        let maximum: Float = isCaptured ? 60 : 120
        return .init(minimum: 30, maximum: maximum, preferred: maximum)
    }
}

#if os(iOS)
import SwiftUI
import UIKit

@MainActor private final class WaveformDisplayClock: NSObject, ObservableObject {
    @Published private(set) var frame: Double?
    private var link: CADisplayLink?
    private var read: (() -> (frame: Double, framesPerSecond: Double)?)?
    private var previousTime: Double?

    func start(isCaptured: Bool, read: @escaping () -> (frame: Double, framesPerSecond: Double)?) {
        stop()
        self.read = read
        frame = read()?.frame
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        self.link = link
        updateCadence(isCaptured: isCaptured)
        link.add(to: .main, forMode: .common)
    }

    func updateCadence(isCaptured: Bool) {
        link?.preferredFrameRateRange = WaveformDisplayCadence.range(isCaptured: isCaptured)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.targetTimestamp
        defer { previousTime = now }
        guard let sample = read?() else { return }
        var next = sample.frame
        if let frame, let previousTime {
            let elapsed = now - previousTime
            let distance = sample.frame - frame
            let step = elapsed * sample.framesPerSecond
            // Advance between audio buffers. A wrap or seek takes effect immediately.
            if elapsed > 0, elapsed < 0.05, step * distance > 0,
               abs(distance) <= abs(sample.framesPerSecond) * 0.05 {
                next = frame + (abs(step) < abs(distance) ? step : distance)
            }
        }
        if frame != next { frame = next }
    }

    func stop() {
        link?.invalidate()
        link = nil
        previousTime = nil
        read = nil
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
    let generation: UInt64
    let initialFrame: Double
    let size: CGSize
    @Environment(\.isSceneCaptured) private var isSceneCaptured
    @StateObject private var clock = WaveformDisplayClock()

    var body: some View {
        let center = clock.frame ?? initialFrame
        let span = max(1, visibleSeconds * track.analysis.sampleRate)
        let tile = ScrollingWaveformTile(playhead: center, viewportSpan: span)
        let tileGrid = grid.flatMap { grid in
            WaveformLayers.beatLinesFitTile(grid: grid, adaptiveMap: map, span: tile.span) ? grid : nil
        }
        ZStack {
            WaveformView(track: track, grid: tileGrid, centerFrame: tile.anchor,
                         visibleSeconds: tile.span / track.analysis.sampleRate,
                         adaptiveMap: tileGrid == nil ? nil : map, band: band, sections: sections)
                .equatable().frame(width: size.width * ScrollingWaveformTile.widthMultiplier, height: size.height)
                .offset(x: tile.offset(at: center, width: size.width))
            if tileGrid == nil, let grid {
                Canvas { context, bounds in
                    WaveformView.drawBeats(WaveformLayers.beatLines(
                        grid: grid, adaptiveMap: map, left: center - span / 2, span: span,
                        width: 1), in: &context, size: bounds)
                }
            }
            Rectangle().fill(PerformancePalette.red).frame(width: 2)
            ArrangementWaveformOverlay(model: model, deck: deck, track: track, center: center, span: span)
            PerformanceOverlay(model: model, deck: deck, span: span, center: center)
        }.frame(width: size.width, height: size.height).clipped()
            .onAppear {
                let core = model.playback.core
                clock.start(isCaptured: isSceneCaptured) { [deck, generation] in
                    core.waveformPosition(deck: deck, generation: generation)
                }
            }
            .onChange(of: isSceneCaptured) { _, captured in clock.updateCadence(isCaptured: captured) }
            .onDisappear { clock.stop() }
    }
}
#endif
