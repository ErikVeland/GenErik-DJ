import CoreGraphics
import QuartzCore
import TDJCore

enum WaveformDrawingResolution {
    case display, preview

    /**
     * Bounds synchronous drawing while the background worker prepares detailed strips.
     */
    func sampling(width: Double, displayScale: Double) -> (columns: Int, scale: Double) {
        let scale = max(1, displayScale)
        let columns = max(1, Int(width * scale))
        if self == .preview, columns > 512 {
            return (512, 512 / width)
        }
        return (columns, scale)
    }
}

struct WaveformSilhouette {
    private let heights: [[Double]]
    private let scale: Double
    private let middle: Double
    let paths: [CGPath]

    init(_ heights: [[Double]], scale: Double, middle: Double) {
        self.heights = heights
        self.scale = scale
        self.middle = middle
        paths = heights.map { Self.path($0, scale: scale, middle: middle) }
    }

    func sectionPaths(in rect: CGRect, count: Int) -> [CGPath] {
        // At 1x and 2x each column has an exact position in points. Keep the full paths at other scales.
        guard count > 3, scale == 1 || scale == 2 else { return paths }
        return heights.map { Self.path($0, scale: scale, middle: middle, clip: rect) }
    }

    static func path(_ heights: [Double], scale: Double, middle: Double, clip: CGRect? = nil) -> CGPath {
        let path = CGMutablePath()
        var range = heights.indices
        if let clip {
            // Keep a point beyond each edge. The original clip still sets the exact colour boundary.
            let start = max(0, floor(clip.minX * scale) - 1)
            let end = min(Double(heights.count), ceil(clip.maxX * scale) + 2)
            guard start < end else { return path }
            range = Int(start)..<Int(end)
        }
        let visible = heights[range]
        guard let first = visible.firstIndex(where: { $0 != 0 }),
            let last = visible.lastIndex(where: { $0 != 0 }) else { return path }
        // Keep a baseline point beside each outer hit so both slopes end at the same pixel.
        let columns = max(range.lowerBound, first - 1)...min(range.upperBound - 1, last + 1)
        var points: [CGPoint] = []
        points.reserveCapacity(2 * columns.count)
        for x in columns {
            points.append(CGPoint(x: Double(x) / scale, y: middle - heights[x]))
        }
        for x in columns.reversed() {
            points.append(CGPoint(x: Double(x) / scale, y: middle + heights[x]))
        }
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }

    static func heights(_ layers: WaveformLayers, count: Int) -> [[Double]] {
        // Keep one baseline point after the last decoded pixel. The rest of the path is empty.
        guard let last = layers.columns.last else { return [[], [], []] }
        let count = min(count, last.x + 2)
        var peak = [Double](repeating: 0, count: count)
        var body = [Double](repeating: 0, count: count)
        var core = [Double](repeating: 0, count: count)
        for column in layers.columns where column.x < count {
            peak[column.x] = column.peak
            body[column.x] = column.body
            core[column.x] = column.core
        }
        return [peak, body, core]
    }
}

struct WaveformLayerColour: Sendable {
    let red: Double
    let green: Double
    let blue: Double

    static let low = Self(red: 0.2, green: 0.36, blue: 0.62)
    static let mid = Self(red: 0.55, green: 0.89, blue: 0.91)
    static let high = Self(red: 0.9, green: 0.98, blue: 1)
    static let bandOpacity = [0.92, 0.95, 0.9]
    static let sectionOpacity = [0.62, 0.83, 1.0]

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(sectionHex: UInt32) {
        let hex = ArrangementSection.displayColour(for: sectionHex)
        self.init(red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }

    func fill(in context: CGContext, alpha: Double) {
        context.setFillColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}

struct WaveformRasterStripLayout {
    let width: Double
    let span: Double
    let height: Double
    let pixels: Int

    init(tile: ScrollingWaveformTile, tileSize: CGSize, scale: Double) {
        span = tile.stripSpan
        width = tileSize.width * (tile.stripSpan / tile.span)
        height = tileSize.height
        pixels = max(1, Int(exactly: (width * scale).rounded()) ?? 1)
    }

    var bitmapPixels: Int { pixels + 2 }
    var bitmapSpan: Double { span + 2 * span / Double(pixels) }
    var bitmapSize: CGSize { CGSize(width: width + 2 * width / Double(pixels), height: height) }
    var contentsRect: CGRect {
        CGRect(x: 1 / Double(bitmapPixels), y: 0, width: Double(pixels) / Double(bitmapPixels), height: 1)
    }

    func left(of tile: ScrollingWaveformTile) -> Double { tile.anchor - span / 2 - span / Double(pixels) }
}

final class WaveformRasterPresentation {
    let tile: ScrollingWaveformTile
    let layout: WaveformRasterStripLayout
    let size: CGSize
    let strips: [(ScrollingWaveformTile, CGImage?)]

    init(tile: ScrollingWaveformTile, layout: WaveformRasterStripLayout, size: CGSize,
         image: (ScrollingWaveformTile) -> CGImage?) {
        self.tile = tile
        self.layout = layout
        self.size = size
        strips = tile.presentationWindow.map { ($0, image($0)) }
    }
}

@MainActor final class WaveformRasterLayers {
    let root = CALayer()
    private let slots = (0..<ScrollingWaveformTile.presentationSlotCount).map { _ in CALayer() }
    private var images = [CGImage?](repeating: nil, count: ScrollingWaveformTile.presentationSlotCount)
    private var current: WaveformRasterPresentation?
    private var horizontalTranslation = 0.0

    init() {
        // Keep strip changes in the display transaction. Do not animate a loop jump.
        root.actions = ["sublayerTransform": NSNull(), "bounds": NSNull()]
        root.anchorPoint = .zero
        for slot in slots {
            slot.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull(), "contentsRect": NSNull()]
            root.addSublayer(slot)
        }
    }

    func update(_ next: WaveformRasterPresentation, center: Double) {
        let layout = next.layout
        let translation = next.tile.offset(at: center, width: layout.width * 2)
        if horizontalTranslation != translation {
            horizontalTranslation = translation
            root.sublayerTransform = CATransform3DMakeTranslation(translation, 0, 0)
        }
        guard current !== next else { return }
        if current?.size != next.size {
            root.bounds = CGRect(origin: .zero, size: next.size)
        }
        current = next
        let crop = layout.contentsRect
        let origin = (next.size.width - layout.width) / 2
        for (candidate, image) in next.strips {
            let index = candidate.presentationSlot
            let strip = slots[index]
            let frame = CGRect(x: origin + (candidate.index - next.tile.index) * layout.width,
                               y: 0, width: layout.width, height: layout.height)
            if strip.frame != frame { strip.frame = frame }
            if strip.contentsRect != crop { strip.contentsRect = crop }
            if images[index] !== image {
                images[index] = image
                strip.contents = image
            }
        }
    }
}

struct WaveformRasterWindow {
    struct Configuration: Equatable {
        let analysis: WaveformIndexKey
        let decodedFrames: Int64?
        let bandMaximum: BandWaveform.Bin?
        let sections: [ArrangementSection]
        var size: CGSize
        let scale: Double
        let span: Double

        func matchesExceptHeight(_ other: Self) -> Bool {
            var resized = other
            resized.size.height = size.height
            return resized == self
        }
    }

    struct Request: Equatable {
        let configuration: Configuration
        let index: Double
        let loopStart: Double?
        let keepsPreviousHeight: Bool
    }

    private static let previousHeightBudget = 8 * 1024 * 1024
    private var configuration: Configuration?
    private var images: [Double: CGImage] = [:]
    private var retainedIndices: Set<Double> = []
    private var previousHeight: (configuration: Configuration, images: [Double: CGImage])?

    func image(for tile: ScrollingWaveformTile, configuration: Configuration) -> CGImage? {
        if configuration == self.configuration { return images[tile.index] }
        guard let previousHeight, previousHeight.configuration == configuration else { return nil }
        return previousHeight.images[tile.index]
    }

    func coversViewport(of tile: ScrollingWaveformTile, configuration: Configuration) -> Bool {
        tile.visibleStrips.allSatisfy { image(for: $0, configuration: configuration) != nil }
    }

    mutating func retain(_ tiles: [ScrollingWaveformTile], configuration: Configuration, keepsPreviousHeight: Bool = false) {
        if !keepsPreviousHeight { discardPreviousHeight() }
        if self.configuration != configuration {
            let saved = previousHeight
            let restored = saved.flatMap { $0.configuration == configuration ? $0.images : nil }
            previousHeight = nil
            if keepsPreviousHeight, let previous = self.configuration, previous.matchesExceptHeight(configuration) {
                // Keep the visible strips first and use any remaining space for lookahead.
                var retained: [Double: CGImage] = [:]
                var remainingBytes = Self.previousHeightBudget
                for tile in tiles {
                    guard let image = images[tile.index] else { continue }
                    let bytes = image.bytesPerRow * image.height
                    guard bytes <= remainingBytes else { break }
                    retained[tile.index] = image
                    remainingBytes -= bytes
                }
                if !retained.isEmpty {
                    previousHeight = (previous, retained)
                } else if let saved, saved.configuration != configuration {
                    previousHeight = saved
                }
            }
            images = restored ?? [:]
        }
        self.configuration = configuration
        retainedIndices = Set(tiles.map(\.index))
        images = images.filter { retainedIndices.contains($0.key) }
    }

    mutating func discardPreviousHeight() { previousHeight = nil }

    mutating func store(_ image: CGImage, for tile: ScrollingWaveformTile, configuration: Configuration) {
        guard self.configuration == configuration, retainedIndices.contains(tile.index) else { return }
        images[tile.index] = image
    }
}

actor WaveformRasterWorker {
    static let shared = WaveformRasterWorker()

    func render(
        _ source: WaveformRasterSource, left: Double, span: Double, size: CGSize, scale: Double, pixelWidth: Int
    ) -> CGImage? {
        source.rasterise(left: left, span: span, size: size, scale: scale, pixelWidth: pixelWidth)
    }
}

struct WaveformRasterSource: Sendable {
    enum Signal: Sendable {
        case bands(BandWaveform)
        case peaks(WaveformRangeIndex, framesPerBin: Int)
    }

    let signal: Signal
    let decodedFrames: Int64?
    let sections: [ArrangementSection]

    @MainActor static func prepare(
        track: Track, band: BandWaveform?, sections: [ArrangementSection], indexes: WaveformIndexes = .shared
    ) async -> Self {
        let analysis = track.analysis
        let signal: Signal
        if let band {
            signal = .bands(band)
        } else {
            let index = await indexes.load(analysis, nativeFingerprint: track.nativeAudioFingerprint)
            signal = .peaks(index, framesPerBin: analysis.waveformFramesPerBin)
        }
        return .init(signal: signal, decodedFrames: analysis.waveformDecodedFrames, sections: sections)
    }

    func rasterise(left: Double, span: Double, size: CGSize, scale: Double, pixelWidth: Int? = nil) -> CGImage? {
        guard !Task.isCancelled, left.isFinite, span.isFinite, span > 0, scale.isFinite, scale > 0,
            size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
            size.width * scale <= 8192, size.height * scale <= 8192
        else { return nil }
        let width = pixelWidth ?? max(1, Int(size.width * scale))
        let height = max(1, Int(size.height * scale))
        guard (1...8192).contains(width), width * height <= 3_000_000,
            let colourSpace = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: colourSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let horizontalScale = Double(width) / size.width
        context.scaleBy(x: horizontalScale, y: Double(height) / size.height)
        let bounds = CGRect(origin: .zero, size: size)
        if let decodedFrames {
            let x = min(size.width, max(0, (Double(decodedFrames) - left) / span * size.width))
            context.setFillColor(gray: 0.5, alpha: 0.10)
            context.fill(CGRect(x: x, y: 0, width: size.width - x, height: size.height))
        }

        let heights: [[Double]]
        let banded: Bool
        switch signal {
        case .bands(let band):
            let columns = BandWaveformColumns(band, left: left, span: span, pixelWidth: width, height: size.height)
            heights = [columns.low, columns.mid, columns.high]
            banded = true
        case .peaks(let index, let framesPerBin):
            let columns = WaveformLayers(index: index, framesPerBin: framesPerBin, left: left, span: span,
                                        width: width, height: size.height)
            heights = WaveformSilhouette.heights(columns, count: width)
            banded = false
        }
        guard !Task.isCancelled else { return nil }
        let paths = heights.map { WaveformSilhouette.path($0, scale: horizontalScale, middle: size.height / 2) }
        let regions = sections.compactMap { section -> (CGRect, WaveformLayerColour)? in
            let start = max(0, (section.start - left) / span * size.width)
            let end = min(size.width, (section.end - left) / span * size.width)
            guard end > start else { return nil }
            return (CGRect(x: start, y: 0, width: end - start, height: size.height), .init(sectionHex: section.colourHex))
        }
        context.saveGState()
        context.addRect(bounds)
        for (rect, _) in regions { context.addRect(rect) }
        context.clip(using: .evenOdd)
        for (i, colour) in [WaveformLayerColour.low, .mid, .high].enumerated() {
            colour.fill(in: context, alpha: banded ? WaveformLayerColour.bandOpacity[i] : 1)
            context.addPath(paths[i])
            context.fillPath()
        }
        context.restoreGState()
        for (rect, colour) in regions {
            guard !Task.isCancelled else { return nil }
            context.saveGState()
            context.clip(to: rect)
            for (path, opacity) in zip(paths, WaveformLayerColour.sectionOpacity) {
                colour.fill(in: context, alpha: opacity)
                context.addPath(path)
                context.fillPath()
            }
            context.restoreGState()
        }
        return context.makeImage()
    }
}
