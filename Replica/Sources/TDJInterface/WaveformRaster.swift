import CoreFoundation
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

struct WaveformRasterBitmap: Sendable {
    let image: CGImage
    /// The fraction of the full strip omitted from each vertical edge.
    let verticalInset: Double

    init(image: CGImage, verticalInset: Double = 0) {
        self.image = image
        self.verticalInset = verticalInset
    }
}

final class WaveformRasterPresentation {
    let tile: ScrollingWaveformTile
    let layout: WaveformRasterStripLayout
    let size: CGSize
    let strips: [(ScrollingWaveformTile, WaveformRasterBitmap?)]

    init(tile: ScrollingWaveformTile, layout: WaveformRasterStripLayout, size: CGSize,
         bitmap: (ScrollingWaveformTile) -> WaveformRasterBitmap?) {
        self.tile = tile
        self.layout = layout
        self.size = size
        strips = tile.presentationWindow.map { ($0, bitmap($0)) }
    }
}

@MainActor final class WaveformRasterLayers {
    let root = CALayer()
    private let slots = (0..<ScrollingWaveformTile.presentationSlotCount).map { _ in CALayer() }
    private var frames = [CGRect](repeating: .zero, count: ScrollingWaveformTile.presentationSlotCount)
    private var images = [CGImage?](repeating: nil, count: ScrollingWaveformTile.presentationSlotCount)
    private var current: WaveformRasterPresentation?
    private var horizontalTranslation = 0.0

    init() {
        // Keep strip changes in the display transaction. Do not animate a loop jump.
        root.actions = ["sublayerTransform": NSNull(), "bounds": NSNull()]
        root.anchorPoint = .zero
        for slot in slots {
            slot.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull(), "contentsRect": NSNull()]
            slot.anchorPoint = .zero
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
        for (candidate, bitmap) in next.strips {
            let index = candidate.presentationSlot
            let strip = slots[index]
            let inset = (bitmap?.verticalInset ?? 0) * layout.height
            let frame = CGRect(x: origin + (candidate.index - next.tile.index) * layout.width,
                               y: inset, width: layout.width, height: layout.height - 2 * inset)
            if frames[index] != frame {
                frames[index] = frame
                strip.frame = frame
            }
            if strip.contentsRect != crop { strip.contentsRect = crop }
            let image = bitmap?.image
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
    private var bitmaps: [Double: WaveformRasterBitmap] = [:]
    private var retainedIndices: Set<Double> = []
    private var previousHeight: (configuration: Configuration, bitmaps: [Double: WaveformRasterBitmap])?

    func bitmap(for tile: ScrollingWaveformTile, configuration: Configuration) -> WaveformRasterBitmap? {
        if configuration == self.configuration { return bitmaps[tile.index] }
        guard let previousHeight, previousHeight.configuration == configuration else { return nil }
        return previousHeight.bitmaps[tile.index]
    }

    func coversViewport(of tile: ScrollingWaveformTile, configuration: Configuration) -> Bool {
        tile.visibleStrips.allSatisfy { bitmap(for: $0, configuration: configuration) != nil }
    }

    mutating func retain(
        _ tiles: [ScrollingWaveformTile], configuration: Configuration, keepsPreviousHeight: Bool = false,
        visibleLoopStrips: () -> [ScrollingWaveformTile] = { [] }
    ) {
        if !keepsPreviousHeight { discardPreviousHeight() }
        if self.configuration != configuration {
            let saved = previousHeight
            let restored = saved.flatMap { $0.configuration == configuration ? $0.bitmaps : nil }
            previousHeight = nil
            if keepsPreviousHeight, let previous = self.configuration, previous.matchesExceptHeight(configuration) {
                let retained = previousHeightBitmaps(tiles, visibleLoopStrips: visibleLoopStrips)
                if !retained.isEmpty {
                    previousHeight = (previous, retained)
                } else if let saved, saved.configuration != configuration {
                    previousHeight = saved
                }
            }
            bitmaps = restored ?? [:]
        }
        self.configuration = configuration
        retainedIndices = Set(tiles.map(\.index))
        bitmaps = bitmaps.filter { retainedIndices.contains($0.key) }
    }

    private func previousHeightBitmaps(
        _ tiles: [ScrollingWaveformTile], visibleLoopStrips: () -> [ScrollingWaveformTile]
    ) -> [Double: WaveformRasterBitmap] {
        let baseline = boundedBitmaps(tiles)
        guard baseline.reachedBudget else { return baseline.bitmaps }
        let required = Set(visibleLoopStrips().map(\.index))
        guard !required.allSatisfy({ baseline.bitmaps[$0] != nil }) else { return baseline.bitmaps }
        let visible = tiles.filter { required.contains($0.index) }
        let lookahead = tiles.filter { !required.contains($0.index) }
        let prioritised = boundedBitmaps(visible + lookahead).bitmaps
        // Give up lookahead only when both positions can draw their entire viewport.
        return required.allSatisfy { prioritised[$0] != nil } ? prioritised : baseline.bitmaps
    }

    private func boundedBitmaps(
        _ tiles: [ScrollingWaveformTile]
    ) -> (bitmaps: [Double: WaveformRasterBitmap], reachedBudget: Bool) {
        var retained: [Double: WaveformRasterBitmap] = [:]
        var remainingBytes = Self.previousHeightBudget
        for tile in tiles {
            guard let bitmap = bitmaps[tile.index] else { continue }
            let bytes = bitmap.image.bytesPerRow * bitmap.image.height
            guard bytes <= remainingBytes else { return (retained, true) }
            retained[tile.index] = bitmap
            remainingBytes -= bytes
        }
        return (retained, false)
    }

    mutating func discardPreviousHeight() { previousHeight = nil }

    mutating func store(_ bitmap: WaveformRasterBitmap, for tile: ScrollingWaveformTile, configuration: Configuration) {
        guard self.configuration == configuration, retainedIndices.contains(tile.index) else { return }
        bitmaps[tile.index] = bitmap
    }
}

actor WaveformRasterWorker {
    static let shared = WaveformRasterWorker()

    func render(
        _ source: WaveformRasterSource, left: Double, span: Double, size: CGSize, scale: Double, pixelWidth: Int
    ) -> WaveformRasterBitmap? {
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

    func rasterise(
        left: Double, span: Double, size: CGSize, scale: Double, pixelWidth: Int? = nil, compact: Bool = true
    ) -> WaveformRasterBitmap? {
        guard !Task.isCancelled, left.isFinite, span.isFinite, span > 0, scale.isFinite, scale > 0,
            size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
            size.width * scale <= 8192, size.height * scale <= 8192
        else { return nil }
        let width = pixelWidth ?? max(1, Int(size.width * scale))
        let height = max(1, Int(size.height * scale))
        guard (1...8192).contains(width), width * height <= 3_000_000 else { return nil }
        let horizontalScale = Double(width) / size.width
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
        let verticalScale = Double(height) / size.height
        let flat = compact && paths.allSatisfy(\.isEmpty)
        let pendingTintStart = decodedFrames.flatMap { frames -> Double? in
            let x = max(0, (Double(frames) - left) / span * size.width)
            return x < size.width ? x : nil
        }
        var trim = 0
        if compact, !flat, pendingTintStart == nil {
            // Keep one transparent row beside the waveform for texture interpolation.
            let peak = heights.reduce(0.0) { max($0, $1.max() ?? 0) }
            let firstRow = ((size.height / 2 - peak) * verticalScale).rounded(.down)
            if firstRow > 1 { trim = Int(firstRow) - 1 }
        }
        let bitmapHeight = flat ? 1 : height
        guard let colourSpace = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(data: nil, width: width, height: bitmapHeight, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: colourSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: horizontalScale, y: flat ? 1 / size.height : verticalScale)
        let bounds = CGRect(origin: .zero, size: size)
        if let x = pendingTintStart {
            context.setFillColor(gray: 0.5, alpha: 0.10)
            context.fill(CGRect(x: x, y: 0, width: size.width - x, height: size.height))
        }
        if flat { return context.makeImage().map { .init(image: $0) } }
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
        // Copy complete pixel rows so cropping keeps the original antialiasing.
        let stride = context.bytesPerRow
        let retainedHeight = height - 2 * trim
        if trim > 0,
            let pixels = context.data?.assumingMemoryBound(to: UInt8.self),
            let rows = CFDataCreate(nil, pixels.advanced(by: trim * stride), retainedHeight * stride),
            let provider = CGDataProvider(data: rows),
            let image = CGImage(width: width, height: retainedHeight, bitsPerComponent: 8, bitsPerPixel: 32,
                                bytesPerRow: stride, space: colourSpace, bitmapInfo: context.bitmapInfo,
                                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        {
            return .init(image: image, verticalInset: Double(trim) / Double(height))
        }
        return context.makeImage().map { .init(image: $0) }
    }
}
