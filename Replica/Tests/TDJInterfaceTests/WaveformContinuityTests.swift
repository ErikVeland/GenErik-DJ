import Combine
import Foundation
import CoreGraphics
import QuartzCore
import os
#if os(macOS)
    import AppKit
    import SwiftUI
#endif
@testable import TDJCore
import Testing

@testable import TDJInterface

private func displayAnalysis(
    count: Int, content: String = "same-audio", level: Float = 0.4, frameCount: Int64 = 48000 * 1200
) -> AudioAnalysis {
    AudioAnalysis(
        implementation: "test", configurationID: "opening", contentSHA256: content, sampleRate: 48000,
        frameCount: frameCount, channelCount: 2, waveformFramesPerBin: 480,
        waveform: Array(repeating: WaveformBin(minimum: -level, maximum: level, rms: level / 2), count: count),
        bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: [])
}

#if os(macOS)
    @Test @MainActor func emptyWaveformStillDrawsProgressBeatsAndThePlayhead() throws {
        var analysis = displayAnalysis(count: 0)
        analysis.waveformDecodedFrames = 48_000
        let track = try Track(title: "Opening", artist: "Fixture", mediaFilename: "opening.native", analysis: analysis)
        let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: analysis.sampleRate)
        let view = WaveformView(track: track, grid: grid, centerFrame: 48_000, visibleSeconds: 2, playheadFrame: 24_000)
            .frame(width: 240, height: 80).background(Color.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        func pixel(_ x: Int) throws -> NSColor {
            try #require(image.colorAt(x: x, y: 40)?.usingColorSpace(.deviceRGB))
        }
        let left = try pixel(30)
        let right = try pixel(150)
        let beat = try pixel(180)
        let playhead = try pixel(60)
        #expect(right.greenComponent > left.greenComponent)
        #expect(beat.greenComponent > right.greenComponent)
        #expect(playhead.redComponent > playhead.greenComponent)
    }

    @Test @MainActor func pendingOverviewWaitsForAnExactSavedIndex() async throws {
        let analysis = displayAnalysis(count: 800, content: UUID().uuidString, frameCount: 800 * 480)
        let track = try Track(title: "Saved waveform", mediaFilename: "opening.native", analysis: analysis)
        let view = WaveformView(
            track: track, grid: nil, centerFrame: Double(analysis.frameCount) / 2,
            visibleSeconds: analysis.duration, waitsForSavedIndex: true
        ).frame(width: 240, height: 64).background(Color.black)

        func hasWaveform() throws -> Bool {
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            let centre = try #require(image.colorAt(x: 120, y: 32)?.usingColorSpace(.deviceRGB))
            return max(centre.redComponent, centre.greenComponent, centre.blueComponent) > 0
        }

        #expect(try !hasWaveform())
        let other = displayAnalysis(count: 800, content: UUID().uuidString, frameCount: analysis.frameCount)
        _ = await WaveformIndexes.shared.load(other)
        #expect(try !hasWaveform())
        _ = await WaveformIndexes.shared.load(analysis)
        #expect(try hasWaveform())
    }
#endif

@Test func waveformMarginsKeepTheOriginalFilledPixels() throws {
    func pixels(_ path: CGPath, scale: Double) throws -> Data {
        let context = try #require(CGContext(data: nil, width: 256, height: 128, bitsPerComponent: 8,
            bytesPerRow: 256, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 256, height: 128))
        context.translateBy(x: 0.25, y: 0.5)
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(gray: 1, alpha: 1)
        context.addPath(path)
        context.fillPath()
        return Data(bytes: try #require(context.data), count: context.bytesPerRow * context.height)
    }
    let quiet = Array(repeating: 0.0, count: 32)
    let hits = [0.025, 19.0, 2.0, 0, 0, 0.1, 0, 7.125]
    for samples in [[], quiet, hits, quiet + hits, hits + quiet, quiet + hits + quiet, quiet + [0.125] + quiet] {
        for scale in [0.5, 1, 1.37, 2] {
            let whole = CGMutablePath()
            let middle = 23.75
            if !samples.isEmpty {
                let upper = samples.indices.map { CGPoint(x: Double($0) / scale, y: middle - samples[$0]) }
                let lower = samples.indices.reversed().map { CGPoint(x: Double($0) / scale, y: middle + samples[$0]) }
                whole.addLines(between: upper + lower)
                whole.closeSubpath()
            }
            let trimmed = WaveformSilhouette.path(samples, scale: scale, middle: middle)
            #expect(trimmed.isEmpty == samples.allSatisfy { $0 == 0 })
            #expect(try pixels(trimmed, scale: 2) == pixels(whole, scale: 2))
            if samples == quiet + hits + quiet {
                let bounds = trimmed.boundingBox
                let left = CGFloat(Double(quiet.count - 1) / scale)
                let right = CGFloat(Double(quiet.count + hits.count) / scale)
                #expect(bounds.minX == left, "Left baseline at \(bounds.minX), expected \(left)")
                #expect(bounds.maxX == right, "Right baseline at \(bounds.maxX), expected \(right)")
            }
        }
    }
}

#if os(macOS)
    @Test @MainActor func sectionDrawingPreservesEveryClippedPixel() throws {
        func pixels(_ path: CGPath, in rect: CGRect) throws -> Data {
            let view = Canvas { context, _ in
                context.translateBy(x: 0.125, y: 0.25)
                context.clip(to: Path(rect))
                context.fill(Path(path), with: .color(.white))
            }.frame(width: 256, height: 64)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            return try #require(renderer.cgImage?.dataProvider?.data) as Data
        }
        let hits = (0..<512).map { i in i % 19 < 6 ? 0.0 : Double(i * 113 % 499) / 18 }
        let layers = [hits, Array(hits.prefix(123)), []]
        for scale in [0.5, 1, 1.37, 2, 3] {
            let waveform = WaveformSilhouette(layers, scale: scale, middle: 30.5)
            for x in [0, 2.08, 58.25, 60.0, 122.4, 253.875] {
                for width in [0.14, 1, 13.625] {
                    let rect = CGRect(x: x, y: 0, width: width, height: 60)
                    let clips = waveform.sectionPaths(in: rect, count: 259)
                    #expect(clips.count == waveform.paths.count)
                    for (whole, part) in zip(waveform.paths, clips) {
                        let drawn = try pixels(part, in: rect)
                        let original = try pixels(whole, in: rect)
                        #expect(drawn == original, "Scale \(scale), clip \(rect)")
                        if scale != 1 && scale != 2 {
                            #expect(part == whole)
                        } else if !part.isEmpty {
                            #expect(part.boundingBox.width <= width + 4 / scale)
                        }
                    }
                }
            }
        }
    }
#endif

@Test func partialWaveformStopsAfterTheLastDecodedPixel() {
    let index = WaveformRangeIndex([
        WaveformBin(minimum: -0.8, maximum: 0.3, rms: 0.2),
        WaveformBin(minimum: -0.4, maximum: 0.7, rms: 0.1),
    ])
    let starts: [(Double, Double)] = [
        (0, 171_300_286), (-960, 960_000), (-241.5, 144_000), (960, 960_000),
        (-55_125, 110_250), (-556, 1112), ((-556.0).nextUp, 1112), ((-556.0).nextDown, 1112),
        (-1112, 1112), ((-1112.0).nextUp, 1112), (-2224, 1112), (-0.25, 1112),
    ]
    for (left, span) in starts {
        let width = 2224
        let layers = WaveformLayers(index: index, framesPerBin: 480, left: left, span: span, width: width, height: 60)
        let compact = WaveformSilhouette.heights(layers, count: width)
        let step = span / Double(width)
        let pixels = (0..<width).filter { x in
            left + Double(x) * step < 960 && left + Double(x + 1) * step > 0
        }
        #expect(layers.columns.map(\.x) == pixels)
        #expect(compact.count == 3)
        let bands = [layers.columns.map(\.peak), layers.columns.map(\.body), layers.columns.map(\.core)]
        let expectedCount = pixels.last.map { min(width, $0 + 2) } ?? 0
        for (heights, values) in zip(compact, bands) {
            var original = [Double](repeating: 0, count: width)
            for (x, value) in zip(pixels, values) { original[x] = value }
            #expect(heights.count == expectedCount)
            let path = WaveformSilhouette.path(heights, scale: 2, middle: 30)
            #expect(path == WaveformSilhouette.path(original, scale: 2, middle: 30))
        }
    }
}

@Test func fallbackWaveformKeepsEveryLayerAtItsOriginalPixel() {
    let index = WaveformRangeIndex([
        WaveformBin(minimum: -0.85, maximum: 0.3, rms: 0.2),
        WaveformBin(minimum: 0, maximum: 0, rms: 0),
        WaveformBin(minimum: -0.1, maximum: 0.25, rms: 0.04),
    ])
    let layers = WaveformLayers(index: index, framesPerBin: 480, left: -480, span: 2400, width: 5, height: 100)
    #expect(layers.columns.map(\.x) == [1, 2, 3])
    let heights = WaveformSilhouette.heights(layers, count: 5)
    #expect(heights == [
        [0] + layers.columns.map(\.peak) + [0],
        [0] + layers.columns.map(\.body) + [0],
        [0] + layers.columns.map(\.core) + [0],
    ])
    let clipped = WaveformSilhouette.heights(layers, count: 3)
    #expect(clipped == heights.map { Array($0.prefix(3)) })
    #expect(WaveformSilhouette.heights(layers, count: 0) == [[], [], []])
}

@Test func fastWaveformDragKeepsItsContactAnchorThroughTheFileBoundary() {
    var drag = WaveformDragMotion(frame: 12_000, x: 0.25, time: 1, span: 96_000, limit: 200_000)
    drag.move(x: 0.75, time: 1.01)
    #expect(drag.frame == 0)
    drag.move(x: 0.5, time: 1.02)
    #expect(drag.frame == 0)
    drag.move(x: 0.25, time: 1.03)
    #expect(drag.frame == 12_000)
}

@Test func firstMoveUsesTheCurrentSourcePosition() {
    var drag = WaveformDragMotion(frame: 80_000, x: 0.5, time: 1, span: 20_000, limit: 200_000)
    drag.move(x: 0.5625, time: 1.08, liveAnchor: 84_000)
    #expect(drag.frame == 82_750)
    #expect(abs(drag.velocity + 15_625) < 0.001)
    drag.move(x: 0.25, time: 1.10)
    #expect(drag.frame == 89_000)
    #expect(drag.frame == 89_000)
}

@Test(arguments: [-1.0, 1.0]) func fastWaveformReleaseDecaysInTheThrownDirection(direction: Double) throws {
    var drag = WaveformDragMotion(frame: 100_000, x: 0.5, time: 1, span: 20_000, limit: 200_000)
    drag.move(x: 0.5 + direction * 0.05, time: 1.025)
    let coast = try #require(drag.throwCoast(releaseTime: 1.04, startTime: 5))
    let first = coast.sample(at: 5.02)
    let later = coast.sample(at: 5.25)
    #expect((first.frame - drag.frame) * direction < 0)
    #expect((later.frame - first.frame) * direction < 0)
    #expect(abs(later.velocity) < abs(first.velocity))
    #expect(coast.sample(at: 15).finished)
    #expect(drag.throwCoast(releaseTime: 1.20, startTime: 5) == nil)
    var slow = WaveformDragMotion(frame: 100_000, x: 0.5, time: 1, span: 20_000, limit: 200_000)
    slow.move(x: 0.51, time: 1.1)
    #expect(slow.throwCoast(releaseTime: 1.11, startTime: 5) == nil)
}

@Test func waveformThrowStopsAtFileBoundaries() throws {
    var nearStart = WaveformDragMotion(frame: 2_000, x: 0.5, time: 1, span: 20_000, limit: 200_000)
    nearStart.move(x: 0.55, time: 1.02)
    let coast = try #require(nearStart.throwCoast(releaseTime: 1.03, startTime: 5))
    let end = coast.sample(at: 5.2)
    #expect(end.finished && end.frame == 0 && end.velocity == 0)
}

@Test func scratchAudioBuildsSpeedAndCanReverseWithTheFinger() {
    var response = WaveformScratchResponse()
    let first = response.move(velocity: 960_000, elapsed: 0.01, sourceFramesPerSecond: 48_000)
    let second = response.move(velocity: 960_000, elapsed: 0.01, sourceFramesPerSecond: 48_000)
    let reverse = response.move(velocity: -960_000, elapsed: 0.02, sourceFramesPerSecond: 48_000)
    #expect(0 < first && first < second && second < 4)
    #expect(-4 < reverse && reverse < 0)
}

@Test func coldWaveformPreviewCapsBandColumnsWithoutChangingSourceAlignment() {
    let width = 1_596.75
    let display = WaveformDrawingResolution.display.sampling(width: width, displayScale: 2)
    let preview = WaveformDrawingResolution.preview.sampling(width: width, displayScale: 2)
    #expect(display.columns == 3_193 && display.scale == 2)
    #expect(preview.columns == 512)
    #expect(abs(Double(preview.columns) / preview.scale - width) < 1e-9)

    let narrow = WaveformDrawingResolution.preview.sampling(width: 460, displayScale: 1)
    #expect(narrow.columns == 460 && narrow.scale == 1)
}

@Test func retainedRasterLayersReuseFourSlotsAndCropOnlyTheBleed() {
    let first = ScrollingWaveformTile(playhead: -1, viewportSpan: 96_000)
    let next = ScrollingWaveformTile(playhead: 24_001, viewportSpan: 96_000)
    let layout = WaveformRasterStripLayout(tile: first, tileSize: CGSize(width: 1596.75, height: 180), scale: 2)
    let priorSlots = Dictionary(uniqueKeysWithValues: first.presentationWindow.map { ($0.presentationSlot, $0.index) })
    let nextSlots = Dictionary(uniqueKeysWithValues: next.presentationWindow.map { ($0.presentationSlot, $0.index) })

    #expect(priorSlots.count == 5 && nextSlots.count == 5)
    #expect(nextSlots.filter { priorSlots[$0.key] == $0.value }.count == 4)
    #expect(abs(layout.contentsRect.minX * Double(layout.bitmapPixels) - 1) < 1e-9)
    #expect(abs(layout.contentsRect.width * Double(layout.bitmapPixels) - Double(layout.pixels)) < 1e-9)
}

@Test @MainActor func waveformRasterLayersKeepTheSamePixelsDuringMotionAndLoopJumps() throws {
    let analysis = displayAnalysis(count: 240)
    let source = WaveformRasterSource(signal: .peaks(WaveformRangeIndex(analysis.waveform), framesPerBin: 480),
                                      decodedFrames: nil, sections: [])
    let size = CGSize(width: 1596.75, height: 180)
    let images = try (-2...10).map { index in
        try #require(source.rasterise(left: Double(index) * 48_000, span: 48_000,
                                      size: CGSize(width: 128, height: 80), scale: 2))
    }
    func window(_ center: Double, _ size: CGSize, omit: Double? = nil) -> WaveformRasterPresentation {
        let tile = ScrollingWaveformTile(playhead: center, viewportSpan: 96_000)
        let layout = WaveformRasterStripLayout(tile: tile, tileSize: size, scale: 2)
        return WaveformRasterPresentation(tile: tile, layout: layout, size: size) {
            $0.index == omit ? nil : images[Int($0.index) + 2]
        }
    }
    CATransaction.begin()
    CATransaction.setDisableActions(false)
    defer { CATransaction.commit() }
    let raster = WaveformRasterLayers()
    let root = raster.root
    let slots = try #require(root.sublayers)
    #expect(slots.count == 5)
    for key in ["sublayerTransform", "bounds"] {
        #expect(root.action(forKey: key) == nil)
    }
    for slot in slots {
        for key in ["bounds", "position", "contentsRect", "contents"] {
            #expect(slot.action(forKey: key) == nil)
        }
    }

    func check(_ next: WaveformRasterPresentation, _ center: Double) throws {
        raster.update(next, center: center)
        #expect(root.frame == CGRect(origin: .zero, size: next.size))
        #expect(root.animationKeys()?.isEmpty != false)
        #expect(root.sublayers == slots)
        for (strip, bitmap) in next.strips {
            let slot = slots[strip.presentationSlot]
            #expect(slot.contents as AnyObject? === bitmap?.image)
            #expect(slot.animationKeys()?.isEmpty != false)
            #expect(slot.contentsRect == next.layout.contentsRect)
            let inset = (bitmap?.verticalInset ?? 0) * next.layout.height
            // Core Animation stores layer geometry at single precision.
            #expect(Float(slot.frame.minY) == Float(inset))
            #expect(Float(slot.frame.width) == Float(next.layout.width))
            #expect(Float(slot.frame.height) == Float(next.layout.height - 2 * inset))
            let x = slot.frame.midX + root.sublayerTransform.m41
            let expected = next.size.width / 2 + (strip.anchor - center) / 96_000 * next.size.width / 1.5
            #expect(abs(x - expected) < 0.0001)
        }
    }

    let first = window(0, size)
    try check(first, 0)
    try check(first, 23_999)
    let next = window(24_001, size)
    try check(next, 24_001)
    let common = first.strips.filter { prior in next.strips.contains { $0.1?.image === prior.1?.image } }
    #expect(common.count == 4)
    try check(window(336_000, size), 336_000)
    try check(first, 0)
    let resized = CGSize(width: 1200, height: 120)
    try check(window(0, resized, omit: -2), 0)
    try check(window(0, resized), 0)
}

@Test func queuedWaveformFollowsItsFirstAudioPositionAndRemovesTheLeadIn() {
    let queued = DeckWaveformPosition.queued(generation: 7, center: 12_000, playhead: 12_500, leadIn: 11_000)
    let following = DeckWaveformPosition.following(generation: 7, initialFrame: 14_000)
    let beforeStart = queued.resolve(liveFrame: nil)
    let firstLive = queued.resolve(liveFrame: 13_000)

    #expect(queued.playingGeneration == following.playingGeneration)
    #expect(beforeStart.center == 12_000 && beforeStart.playhead == 12_500 && beforeStart.leadIn == 11_000)
    #expect(firstLive.center == 13_000 && firstLive.playhead == 13_000 && firstLive.leadIn == nil)
}

@Test func waveformRasterKeepsPreparedNeighboursAcrossATileChange() throws {
    let analysis = displayAnalysis(count: 240)
    let size = CGSize(width: 128, height: 80)
    let tile = ScrollingWaveformTile(playhead: 48_000, viewportSpan: 96_000)
    let configuration = WaveformRasterWindow.Configuration(
        analysis: WaveformIndexKey(analysis), decodedFrames: nil, bandMaximum: nil,
        sections: [], size: size, scale: 2, span: tile.span)
    let source = WaveformRasterSource(signal: .peaks(WaveformRangeIndex(analysis.waveform), framesPerBin: 480),
                                      decodedFrames: nil, sections: [])
    var cache = WaveformRasterWindow()
    let window = tile.preparationWindow
    let strip = WaveformRasterStripLayout(tile: tile, tileSize: size, scale: 2)
    cache.retain(window, configuration: configuration)
    for frame in window {
        let bitmap = try #require(source.rasterise(left: strip.left(of: frame), span: strip.bitmapSpan,
                                                   size: strip.bitmapSize, scale: 2, pixelWidth: strip.bitmapPixels))
        cache.store(bitmap, for: frame, configuration: configuration)
    }
    var looping = cache
    let end = ScrollingWaveformTile(playhead: 336_000, viewportSpan: 96_000)
    let retained = end.preparationWindow(loopStart: tile.anchor)
    #expect(retained.count == 8)
    #expect(tile.preparationWindow(loopStart: tile.anchor).count == 5)
    looping.retain(retained, configuration: configuration)
    #expect(looping.coversViewport(of: tile, configuration: configuration))
    for strip in tile.visibleStrips {
        #expect(looping.bitmap(for: strip, configuration: configuration)?.image
                === cache.bitmap(for: strip, configuration: configuration)?.image)
    }
    looping.retain(end.preparationWindow(loopStart: nil), configuration: configuration)
    #expect(!looping.coversViewport(of: tile, configuration: configuration))

    let forward = ScrollingWaveformTile(playhead: 72_001, viewportSpan: 96_000)
    let backward = ScrollingWaveformTile(playhead: 23_999, viewportSpan: 96_000)
    #expect(cache.coversViewport(of: forward, configuration: configuration))
    #expect(cache.coversViewport(of: backward, configuration: configuration))
    let distant = try #require(window.last)
    let stale = try #require(cache.bitmap(for: distant, configuration: configuration))
    cache.retain(forward.preparationWindow, configuration: configuration)
    cache.store(stale, for: distant, configuration: configuration)
    #expect(cache.coversViewport(of: forward, configuration: configuration))
    #expect(cache.bitmap(for: tile, configuration: configuration) != nil)
    #expect(cache.bitmap(for: distant, configuration: configuration) == nil)
}

@Test func waveformRasterReusesTheExactHeightAfterBrowserDismissal() throws {
    let tile = ScrollingWaveformTile(playhead: 48_000, viewportSpan: 96_000)
    let analysis = displayAnalysis(count: 240)
    let closed = WaveformRasterWindow.Configuration(
        analysis: WaveformIndexKey(analysis), decodedFrames: nil, bandMaximum: nil,
        sections: [], size: CGSize(width: 128, height: 80), scale: 2, span: tile.span)
    var open = closed
    open.size.height = 40
    var intermediate = closed
    intermediate.size.height = 60
    var differentWidth = closed
    differentWidth.size.width = 130
    let differentSource = WaveformRasterWindow.Configuration(
        analysis: WaveformIndexKey(displayAnalysis(count: 240, content: "other-audio")),
        decodedFrames: nil, bandMaximum: nil, sections: [], size: closed.size, scale: closed.scale, span: closed.span)
    let source = WaveformRasterSource(signal: .peaks(WaveformRangeIndex(analysis.waveform), framesPerBin: 480),
                                      decodedFrames: nil, sections: [])
    var cache = WaveformRasterWindow()

    func prepare(_ configuration: WaveformRasterWindow.Configuration) throws -> CGImage {
        let strip = WaveformRasterStripLayout(tile: tile, tileSize: configuration.size, scale: configuration.scale)
        cache.retain(tile.preparationWindow, configuration: configuration, keepsPreviousHeight: true)
        for candidate in tile.visibleStrips {
            let image = try #require(source.rasterise(left: strip.left(of: candidate), span: strip.bitmapSpan,
                                                     size: strip.bitmapSize, scale: configuration.scale,
                                                     pixelWidth: strip.bitmapPixels))
            cache.store(image, for: candidate, configuration: configuration)
        }
        return try #require(cache.bitmap(for: tile, configuration: configuration)).image
    }

    let closedImage = try prepare(closed)
    cache.retain(tile.preparationWindow, configuration: intermediate, keepsPreviousHeight: true)
    #expect(!cache.coversViewport(of: tile, configuration: intermediate))
    let openImage = try prepare(open)
    #expect(openImage.height < closedImage.height)
    #expect(cache.coversViewport(of: tile, configuration: closed))
    #expect(cache.bitmap(for: tile, configuration: closed)?.image === closedImage)
    #expect(!cache.coversViewport(of: tile, configuration: differentWidth))
    #expect(!cache.coversViewport(of: tile, configuration: differentSource))

    cache.retain(tile.preparationWindow, configuration: closed, keepsPreviousHeight: true)
    #expect(cache.coversViewport(of: tile, configuration: closed))
    #expect(cache.bitmap(for: tile, configuration: open)?.image === openImage)
    cache.discardPreviousHeight()
    #expect(cache.bitmap(for: tile, configuration: closed)?.image === closedImage)
    #expect(cache.bitmap(for: tile, configuration: open) == nil)

    cache.retain(tile.preparationWindow, configuration: open, keepsPreviousHeight: true)
    #expect(cache.bitmap(for: tile, configuration: closed)?.image === closedImage)
    var widthChanged = cache
    widthChanged.retain(tile.preparationWindow, configuration: differentWidth, keepsPreviousHeight: true)
    #expect(widthChanged.bitmap(for: tile, configuration: closed) == nil)
    var sourceChanged = cache
    sourceChanged.retain(tile.preparationWindow, configuration: differentSource, keepsPreviousHeight: true)
    #expect(sourceChanged.bitmap(for: tile, configuration: closed) == nil)
    cache.retain(tile.preparationWindow, configuration: open)
    #expect(cache.bitmap(for: tile, configuration: closed) == nil)
}

@Test func waveformRasterKeepsPreviousHeightWithinItsByteBudget() throws {
    let tile = ScrollingWaveformTile(playhead: 48_000, viewportSpan: 96_000)
    let window = tile.preparationWindow
    let closed = WaveformRasterWindow.Configuration(
        analysis: WaveformIndexKey(displayAnalysis(count: 240)), decodedFrames: nil, bandMaximum: nil,
        sections: [], size: CGSize(width: 3072, height: 1024), scale: 1, span: tile.span)
    var open = closed
    open.size.height /= 2
    let context = try #require(CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                                         bytesPerRow: 4096, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let bitmap = try #require(context.makeImage())
    var cache = WaveformRasterWindow()
    cache.retain(window, configuration: closed, keepsPreviousHeight: true)
    for strip in window {
        cache.store(.init(image: bitmap), for: strip, configuration: closed)
    }
    cache.retain(window, configuration: open, keepsPreviousHeight: true)
    #expect(window.prefix(2).allSatisfy { cache.bitmap(for: $0, configuration: closed)?.image === bitmap })
    #expect(window.dropFirst(2).allSatisfy { cache.bitmap(for: $0, configuration: closed) == nil })
    #expect(!cache.coversViewport(of: tile, configuration: closed))
}

@Test(arguments: [false, true])
func waveformRasterReservesLoopReturnWhenBothViewportsFit(fits: Bool) throws {
    let tail = ScrollingWaveformTile(playhead: 191_999, viewportSpan: 96_000)
    let entry = ScrollingWaveformTile(playhead: 0, viewportSpan: 96_000)
    let height = fits ? 300 : 400
    let closed = WaveformRasterWindow.Configuration(
        analysis: WaveformIndexKey(displayAnalysis(count: 640)), decodedFrames: nil, bandMaximum: nil,
        sections: [], size: CGSize(width: 3072, height: height), scale: 1, span: tail.span)
    var open = closed
    open.size.height /= 2
    let context = try #require(CGContext(data: nil, width: 1024, height: height, bitsPerComponent: 8,
                                         bytesPerRow: 4096, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let image = try #require(context.makeImage())
    let window = tail.preparationWindow(loopStart: 0)
    var cache = WaveformRasterWindow()
    cache.retain(window, configuration: closed, keepsPreviousHeight: true)
    for strip in window {
        cache.store(.init(image: image), for: strip, configuration: closed)
    }
    var baseline = cache
    baseline.retain(window, configuration: open, keepsPreviousHeight: true)
    #expect(!baseline.coversViewport(of: entry, configuration: closed))

    cache.retain(window, configuration: open, keepsPreviousHeight: true) {
        tail.visibleStripsWithLoopReturn(loopStart: 0)
    }
    #expect(cache.coversViewport(of: tail, configuration: closed))
    #expect(cache.coversViewport(of: entry, configuration: closed) == fits)
    let retained = window.filter { cache.bitmap(for: $0, configuration: closed)?.image === image }
    #expect(retained.count * image.bytesPerRow * image.height <= 8 * 1024 * 1024)
    if !fits {
        #expect(retained.map(\.index) == window.filter { baseline.bitmap(for: $0, configuration: closed) != nil }.map(\.index))
    }
}

@Test(arguments: [false, true])
func compactWaveformKeepsBothLoopViewportsAcrossAHeightChange(opening: Bool) throws {
    let analysis = displayAnalysis(count: opening ? 50 : 640, level: 0.6)
    let index = WaveformRangeIndex(analysis.waveform)
    let decodedFrames: Int64? = opening ? 24_000 : nil
    let source = WaveformRasterSource(signal: .peaks(index, framesPerBin: 480), decodedFrames: decodedFrames,
                                      sections: [])
    let tail = ScrollingWaveformTile(playhead: 191_999, viewportSpan: 120_000)
    let entry = ScrollingWaveformTile(playhead: 0, viewportSpan: 120_000)
    let closed = WaveformRasterWindow.Configuration(
        analysis: WaveformIndexKey(analysis), decodedFrames: decodedFrames, bandMaximum: nil,
        sections: [], size: CGSize(width: 1506, height: 259), scale: 2, span: tail.span)
    var open = closed
    open.size.height = 86
    let window = tail.preparationWindow(loopStart: 0)
    let layout = WaveformRasterStripLayout(tile: tail, tileSize: closed.size, scale: closed.scale)

    var cache = WaveformRasterWindow()
    cache.retain(window, configuration: closed, keepsPreviousHeight: true)
    for tile in window {
        let bitmap = try #require(source.rasterise(left: layout.left(of: tile), span: layout.bitmapSpan,
                                                   size: layout.bitmapSize, scale: closed.scale, pixelWidth: layout.bitmapPixels))
        cache.store(bitmap, for: tile, configuration: closed)
    }
    let original = try #require(cache.bitmap(for: entry, configuration: closed)?.image)
    cache.retain(window, configuration: open, keepsPreviousHeight: true)
    cache.retain(entry.preparationWindow(loopStart: 0), configuration: open, keepsPreviousHeight: true)
    #expect(cache.coversViewport(of: tail, configuration: closed))
    #expect(cache.coversViewport(of: entry, configuration: closed))
    #expect(cache.bitmap(for: entry, configuration: closed)?.image === original)
}

@Test func waveformStripsKeepTheirPositionAndPixelSpacingAcrossAWindowChange() throws {
    let width = 1064.5
    let span = 120_000.0
    let current = ScrollingWaveformTile(playhead: 29_999, viewportSpan: span)
    let next = ScrollingWaveformTile(playhead: 30_001, viewportSpan: span)
    let strip = WaveformRasterStripLayout(
        tile: current, tileSize: CGSize(width: width * ScrollingWaveformTile.widthMultiplier, height: 180), scale: 2)

    #expect(strip.width == width / 2)
    #expect(strip.span == span / 2)
    let boundary = 30_000.0
    let shared = Set(current.presentationWindow.map(\.index)).intersection(next.presentationWindow.map(\.index))
    #expect(shared.count == 4)
    for index in shared {
        let oldX = current.offset(at: boundary, width: width) + (index - current.index) * strip.width
        let newX = next.offset(at: boundary, width: width) + (index - next.index) * strip.width
        #expect(abs(oldX - newX) < 1e-9)
    }
    let frameStep = strip.bitmapSpan / Double(strip.bitmapPixels)
    let sharedStart = strip.left(of: next) + frameStep
    let precedingEnd = strip.left(of: current) + Double(strip.pixels + 1) * frameStep
    #expect(abs(sharedStart - precedingEnd) < 1e-9)
}

@Test func waveformStripsFollowThePlayheadAcrossLoopWraps() {
    let width = 1064.5
    let span = 120_000.0
    for center in [329_999.0, 330_001, 30_001, 29_999] {
        let tile = ScrollingWaveformTile(playhead: center, viewportSpan: span)
        for strip in tile.visibleStrips {
            let x = strip.offset(at: center, width: width)
            let expected = tile.offset(at: center, width: width) + (strip.index - tile.index) * width / 2
            #expect(abs(x - expected) < 1e-9)
        }
    }
}

@Test func waveformRasterKeepsSectionBoundaryAndHeadroom() throws {
    let analysis = displayAnalysis(count: 240)
    let source = WaveformRasterSource(
        signal: .peaks(WaveformRangeIndex(analysis.waveform), framesPerBin: 480), decodedFrames: nil,
        sections: [.init(start: 0, end: 48_000, behaviour: .dropping)])
    let image = try #require(source.rasterise(
        left: 0, span: 96_000, size: CGSize(width: 128, height: 80), scale: 2, compact: false)).image
    let data = try #require(image.dataProvider?.data)
    let bytes = try #require(CFDataGetBytePtr(data))
    func pixel(_ x: Int, _ y: Int) -> [UInt8] {
        let start = y * image.bytesPerRow + x * 4
        return Array(UnsafeBufferPointer(start: bytes.advanced(by: start), count: 4))
    }
    #expect(image.width == 256 && image.height == 160)
    #expect(pixel(127, 56) != pixel(128, 56))
    #expect(pixel(127, 56) == pixel(32, 56))
    #expect(pixel(128, 56) == pixel(220, 56))
    #expect(pixel(32, 10)[3] == 0)
}

private enum RasterStripCoverage: CaseIterable {
    case complete, decoded, frontier, pending
}

@Test(arguments: [1.0, 2.0, 3.0], RasterStripCoverage.allCases)
private func compactWaveformPreservesFullStripPixels(scale: Double, coverage: RasterStripCoverage) throws {
    let decodedFrames: Int64? = switch coverage {
    case .complete: nil
    case .decoded: 96_000
    case .frontier, .pending: 57_600
    }
    let analysis = displayAnalysis(count: Int((decodedFrames ?? 57_600) / 480))
    let source = WaveformRasterSource(
        signal: .peaks(WaveformRangeIndex(analysis.waveform), framesPerBin: 480),
        decodedFrames: decodedFrames, sections: [.init(start: 0, end: 48_000, behaviour: .dropping)])
    let size = CGSize(width: 128, height: 81.25)
    let left = coverage == .pending ? 96_000.0 : 0
    let full = try #require(source.rasterise(left: left, span: 96_000, size: size, scale: scale, compact: false)).image
    let compact = try #require(source.rasterise(left: left, span: 96_000, size: size, scale: scale))
    let colourSpace = try #require(full.colorSpace)
    let context = try #require(CGContext(data: nil, width: full.width, height: full.height, bitsPerComponent: 8,
                                         bytesPerRow: full.bytesPerRow, space: colourSpace,
                                         bitmapInfo: full.bitmapInfo.rawValue))
    let inset = Double(full.height) * compact.verticalInset
    context.draw(compact.image, in: CGRect(x: 0, y: inset, width: Double(full.width), height: Double(full.height) - 2 * inset))
    let rebuilt = try #require(context.makeImage())
    #expect((compact.image.height < full.height) == (coverage != .frontier))
    #expect(try #require(rebuilt.dataProvider?.data) as Data == #require(full.dataProvider?.data) as Data)
}

@Test func growingWaveformKeepsItsLastDrawingUntilTheReplacementIsReady() {
    let first = displayAnalysis(count: 400)
    let prepared = (WaveformIndexKey(first), WaveformRangeIndex(first.waveform))
    var next = displayAnalysis(count: 800)
    let growing = WaveformIndexes.visible(next, prepared: prepared)
    #expect(growing.count == 400)
    #expect(growing.extent(from: 0, to: 400).maximum == 0.4)
    next = next.replacingWaveform(next.waveform, configurationID: "opening-waveform", frameCount: next.frameCount, decodedFrames: nil)
    #expect(WaveformIndexes.visible(next, prepared: prepared).count == 400)
    let ready = WaveformIndexes.visible(next, prepared: (WaveformIndexKey(next), WaveformRangeIndex(next.waveform)))
    #expect(ready.count == 800)
}

@Test func waveformPositionKeepsTheParkedCursorAndLeadInIndependentOfTheLiveClock() {
    let queued = DeckWaveformPosition.parked(center: 4_000, playhead: 4_100, leadIn: 3_500)
    let parked = queued.resolve(liveFrame: 9_000)
    #expect(queued.playingGeneration == nil)
    #expect(parked.center == 4_000 && parked.playhead == 4_100 && parked.leadIn == 3_500)

    let playing = DeckWaveformPosition.following(generation: 2, initialFrame: 4_100)
    let start = playing.resolve(liveFrame: nil)
    let live = playing.resolve(liveFrame: 4_500)
    #expect(playing.playingGeneration == 2)
    #expect(start.center == 4_100 && start.playhead == 4_100 && start.leadIn == nil)
    #expect(live.center == 4_500 && live.playhead == 4_500 && live.leadIn == nil)
}

#if os(macOS)
    @Test @MainActor func colourDetailLeavesThePeakIndexForTheOverview() async throws {
        let analysis = displayAnalysis(count: 100, frameCount: 48_000)
        let track = try Track(title: "Colour detail", mediaFilename: "detail.native", analysis: analysis)
        var samples = [Float](repeating: 0, count: 96_000)
        for frame in stride(from: 0, to: 48_000, by: 80) {
            samples[2 * frame] = 0.8
            samples[2 * frame + 1] = 0.8
        }
        let band = samples.withUnsafeBufferPointer {
            BandWaveform(interleavedStereo: $0, sampleRate: 48_000, checkCancellation: {})
        }
        let size = CGSize(width: 128, height: 80)
        let sections = [ArrangementSection(start: 0, end: 24_000, role: .intro)]
        let indexes = WaveformIndexes()
        let source = await WaveformRasterSource.prepare(track: track, band: band, sections: sections, indexes: indexes)
        #expect(await indexes.cachedBytes == 0)
        let image = try #require(source.rasterise(left: 0, span: 48_000, size: size, scale: 2)).image
        let expected = WaveformRasterSource(signal: .bands(band), decodedFrames: nil, sections: sections)
        let reference = try #require(expected.rasterise(left: 0, span: 48_000, size: size, scale: 2)).image
        let pixels = try #require(image.dataProvider?.data) as Data
        #expect(try #require(reference.dataProvider?.data) as Data == pixels)

        let detail = WaveformView(track: track, grid: nil, centerFrame: 0, visibleSeconds: 2.5, band: band)
        let overview = WaveformView(track: track, grid: nil, centerFrame: 24_000, visibleSeconds: 1)
        #expect(detail.indexRequest == nil)
        #expect(overview.indexRequest == WaveformIndexKey(track))
        let peak = await WaveformRasterSource.prepare(track: track, band: nil, sections: sections, indexes: indexes)
        #expect(await indexes.cachedBytes > 0)
        let fallback = try #require(peak.rasterise(left: 0, span: 48_000, size: size, scale: 2)).image
        #expect(try #require(fallback.dataProvider?.data) as Data != pixels)
    }

    @Test @MainActor func pendingOpeningUsesOnlyTheBinsNeededAtTheCurrentZoom() throws {
        var bins = displayAnalysis(count: 400).waveform
        for i in bins.indices {
            let level = Float(i % 9) / 10
            bins[i] = WaveformBin(minimum: -level, maximum: level, rms: level / 2)
        }
        let analysis = displayAnalysis(count: 0).replacingWaveform(bins)
        let track = try Track(title: "Opening", mediaFilename: "mix.native", analysis: analysis)
        func view(_ seconds: Double, center: Double = 0, pending: Bool = true) -> WaveformView {
            WaveformView(track: track, grid: nil, centerFrame: center, visibleSeconds: seconds, pendingOpening: pending)
        }
        let full = WaveformRangeIndex(bins)
        let opening = WaveformIndexes.visible(analysis, prepared: nil)
        func columns(_ index: WaveformRangeIndex, _ seconds: Double, _ width: Int) -> WaveformLayers {
            let span = seconds * analysis.sampleRate
            return WaveformLayers(index: index, framesPerBin: analysis.waveformFramesPerBin,
                                  left: -span / 2, span: span, width: width, height: 203)
        }
        for seconds in [0.5, 2.5, 2.54] {
            #expect(view(seconds).indexRequest == nil)
            for width in [61, 904, 1808, 2732] {
                #expect(columns(opening, seconds, width) == columns(full, seconds, width))
            }
        }
        let key = WaveformIndexKey(analysis)
        #expect(columns(opening, 2.56, 1808) != columns(full, 2.56, 1808))
        #expect(view(2.56).indexRequest == key)
        #expect(view(2.5, center: 480).indexRequest == key)
        #expect(view(2.5, pending: false).indexRequest == key)
        #expect(view(2.5) != view(2.5, pending: false))
    }

    @Test @MainActor func overviewKeepsOnlyMatchingWaveformAndSectionData() throws {
        func overview(_ analysis: AudioAnalysis, title: String = "Mix", sections: [ArrangementSection] = []) throws
            -> WaveformView
        {
            let track = try Track(title: title, mediaFilename: "mix.native", analysis: analysis)
            return WaveformView(track: track, grid: nil, centerFrame: Double(analysis.frameCount) / 2,
                                visibleSeconds: analysis.duration, sections: sections)
        }
        let source = displayAnalysis(count: 400)
        let first = try overview(source)
        #expect(try first == overview(source, title: "New title"))
        #expect(try first != overview(displayAnalysis(count: 400, content: "other")))
        #expect(try first != overview(displayAnalysis(count: 800)))
        var opening = source
        opening.waveformDecodedFrames = 192_000
        #expect(try first != overview(opening))
        let section = ArrangementSection(start: 0, end: 48_000, role: .intro)
        let prepared = try overview(source, sections: [section])
        #expect(first != prepared)
        #expect(try prepared == overview(source, sections: [section]))
        var adjusted = section
        adjusted.end += 5
        #expect(try prepared != overview(source, sections: [adjusted]))
    }
#endif

@Test func waveformDrawingNeverReusesAnotherSourcesIndexOrStartsBlank() {
    let first = displayAnalysis(count: 400)
    let prepared = (WaveformIndexKey(first), WaveformRangeIndex(first.waveform))
    let replacement = displayAnalysis(count: 800, content: "other-audio", level: 0.2)
    let initial = WaveformIndexes.visible(replacement, prepared: prepared)
    #expect(initial.count == 128)
    #expect(initial.extent(from: 0, to: 128).maximum == 0.2)
    #expect(WaveformIndexes.visible(first, prepared: nil).count == 128)
    let differentLength = first.replacingWaveform(first.waveform, configurationID: first.configurationID, frameCount: 48000, decodedFrames: nil)
    #expect(WaveformIndexes.visible(differentLength, prepared: prepared).count == 128)
}

@Test func waveformDrawingUsesAnExactReadyIndexOnItsFirstDraw() async {
    let indexes = WaveformIndexes()
    let opening = displayAnalysis(count: 400)
    let prepared = (WaveformIndexKey(opening), WaveformRangeIndex(opening.waveform))
    let full = displayAnalysis(count: 800, level: 0.8)
    let original = await indexes.load(full)
    let firstDraw = WaveformIndexes.visible(full, prepared: prepared, readyIndexes: indexes)
    #expect(firstDraw.count == 800)
    #expect(firstDraw.extent(from: 395, to: 800) == original.extent(from: 395, to: 800))

    let replacement = displayAnalysis(count: 800, content: "another-recording", level: 0.2)
    let fallback = WaveformIndexes.visible(replacement, prepared: prepared, readyIndexes: indexes)
    #expect(fallback.count == 128 && fallback.extent(from: 0, to: 128).maximum == 0.2)

    await indexes.trimCache()
    #expect(WaveformIndexes.visible(full, prepared: prepared, readyIndexes: indexes).count == 400)
    #expect(firstDraw.count == 800)
}

@Test func savedWaveformPreviewRequiresCompleteBinsFromTheExactIndex() async throws {
    let indexes = WaveformIndexes()
    let fixture = displayAnalysis(count: 800, content: String(repeating: "a", count: 64), frameCount: 800 * 480 - 1)
    var saved = fixture.replacingWaveform(
        fixture.waveform, configurationID: "native-test", frameCount: fixture.frameCount, decodedFrames: nil)
    saved.waveformReference = "saved.tdjwave"
    var compact = try Track(title: "Saved", mediaFilename: "saved.native", analysis: saved.replacingWaveform([]))
    compact.nativeAudioFingerprint = "original"

    #expect(indexes.savedPreview(for: compact) == nil)
    var partial = saved
    partial.waveformDecodedFrames = saved.frameCount - 1
    _ = await indexes.load(partial, nativeFingerprint: compact.nativeAudioFingerprint)
    #expect(indexes.savedPreview(for: compact) == nil)

    await indexes.trimCache()
    _ = await indexes.load(saved, nativeFingerprint: compact.nativeAudioFingerprint)
    let preview = try #require(indexes.savedPreview(for: compact))
    #expect(preview.analysis == saved)
    #expect(preview.id == compact.id && preview.timing == compact.timing)

    var differentReference = compact
    differentReference.analysis.waveformReference = "another.tdjwave"
    #expect(indexes.savedPreview(for: differentReference) == nil)
    var changedSource = compact
    changedSource.nativeAudioFingerprint = "changed"
    #expect(indexes.savedPreview(for: changedSource) == nil)

    await indexes.trimCache()
    #expect(indexes.savedPreview(for: compact) == nil)
}

@Test @MainActor func waveformDrawingRetainsTheReadyIndexWithoutPublishingItAgain() async throws {
    let indexes = WaveformIndexes()
    let saved = displayAnalysis(count: 800, level: 0.8)
    let key = WaveformIndexKey(saved)
    _ = await indexes.load(saved)
    let ready = try #require(indexes.readyIndex(for: key))
    let drawing = WaveformDrawingIndex()
    let changes = OSAllocatedUnfairLock(initialState: 0)
    let subscription = drawing.objectWillChange.sink { changes.withLock { $0 += 1 } }
    defer { subscription.cancel() }

    drawing.retain((key, ready))
    await indexes.trimCache()
    let pinned = try #require(drawing.prepared)
    #expect(changes.withLock { $0 } == 0)
    #expect(indexes.readyIndex(for: key) == nil)
    let retained = WaveformIndexes.visible(saved, prepared: pinned, readyIndexes: indexes)
    #expect(retained.extent(from: 512, to: 800) == ready.extent(from: 512, to: 800))

    let replacement = displayAnalysis(count: 1_200, content: "another-source", level: 0.2)
    #expect(WaveformIndexes.visible(replacement, prepared: pinned, readyIndexes: indexes).count == 128)
    let prepared = await indexes.load(replacement)
    drawing.retain((WaveformIndexKey(replacement), prepared), redraw: true)
    #expect(changes.withLock { $0 } == 1)
    #expect(drawing.prepared?.index.count == 1_200)
}

@Test func waveformDrawsTheVisiblePassageBeforeTheFullIndexIsReady() {
    let binCount = 1_200
    let analysis = displayAnalysis(count: 0, frameCount: Int64(binCount * 480))
        .replacingWaveform((0..<binCount).map { index in
            let level = Float((index * 13) % 97) / 100
            return WaveformBin(minimum: -level, maximum: level * 0.9, rms: level / 2)
        })
    let full = WaveformRangeIndex(analysis.waveform)
    let partial = (WaveformIndexKey(analysis.replacingWaveform(Array(analysis.waveform.prefix(200)))),
                   WaveformRangeIndex(Array(analysis.waveform.prefix(200))))
    for left in [-60_000.0, 959.5, 213_216.25, Double(analysis.frameCount) - 60_000] {
        let span = 120_000.0
        for stored in [nil, partial] {
            let preview = WaveformIndexes.visible(analysis, prepared: stored, viewport: (left, span))
            #expect(preview.count <= 512)
            for width in [73, 1504] {
                let pending = WaveformLayers(index: preview, framesPerBin: analysis.waveformFramesPerBin,
                                             left: left, span: span, width: width, height: 96)
                let exact = WaveformLayers(index: full, framesPerBin: analysis.waveformFramesPerBin,
                                           left: left, span: span, width: width, height: 96)
                #expect(pending == exact, "Visible from frame \(left), width \(width)")
            }
        }
    }
    let overview = WaveformIndexes.visible(analysis, prepared: nil, viewport: (0, Double(analysis.frameCount)))
    #expect(overview.count == 128)
}

@Test func waveformIndexTrimKeepsTheDrawingWithoutRefillingTheCache() async throws {
    let queue = DispatchQueue(label: "test.waveform-index")
    let indexes = WaveformIndexes(worker: queue)
    let analysis = displayAnalysis(count: 388_443)
    let work: Task<WaveformRangeIndex, Never>
    do {
        queue.suspend()
        defer { queue.resume() }
        work = Task { await indexes.load(analysis) }
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while await indexes.pendingCount == 0 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        try #require(await indexes.pendingCount == 1)
        await indexes.trimCache()
        await indexes.trimCache()
    }
    let result = await work.value
    #expect(result.count == analysis.waveform.count)
    #expect(await indexes.pendingCount == 0)
    let retained = await indexes.cachedBytes
    #expect(retained == 0)
    let fresh = await indexes.load(analysis)
    #expect(fresh.storageBytes > 0)
    #expect(await indexes.cachedBytes == fresh.storageBytes)
    await indexes.trimCache()
    #expect(await indexes.cachedBytes == 0)
}

@Test @MainActor func bandWaveformTrimKeepsBothReadersWithoutRefillingTheCache() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.2, count: 48000 * 4), sampleRate: 48000)
    let generation = try core.load(asset, deck: .b, grid: nil)
    try core.play(deck: .b, generation: generation)
    _ = core.renderOffline(frames: 128)
    let bands = BandWaveforms()
    let first = Task { await bands.load(track: track, store: model.store, core: core) }
    let second = Task { await bands.load(track: track, store: model.store, core: core) }
    defer {
        first.cancel()
        second.cancel()
    }
    let deadline = ContinuousClock.now.advanced(by: .seconds(3))
    while await bands.pendingReaderCount < 2 && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(1))
    }
    try #require(await bands.pendingReaderCount == 2)
    await bands.trimCache()
    try core.play(deck: .b, generation: generation)
    core.processControlsWhileIdle()
    #expect(await first.value?.frameCount == Int(track.analysis.frameCount))
    #expect(await second.value?.frameCount == Int(track.analysis.frameCount))
    #expect(await bands.pendingReaderCount == 0)
    let retained = await bands.cachedBytes
    #expect(retained == 0)
    #expect(await bands.cachedCount == 0)
    let fresh = await bands.load(track: track, store: model.store, core: core)
    #expect(fresh?.frameCount == Int(track.analysis.frameCount))
    #expect(await bands.cachedBytes > 0)
    #expect(await bands.cachedCount == 1)
    await model.finishForShutdown()
}

@Test @MainActor func bandWaveformWaitsForPlaybackBeforePreparingItsPCMCache() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.2, count: 48000 * 4), sampleRate: 48000)
    let generation = try core.load(asset, deck: .b, grid: nil)
    try core.play(deck: .b, generation: generation)
    _ = core.renderOffline(frames: 128)
    let cache = BandWaveforms.cacheURL(track: track, store: model.store)
    let bands = BandWaveforms()
    let work = Task { await bands.load(track: track, store: model.store, core: core) }
    try await Task.sleep(for: .milliseconds(150))
    #expect(!FileManager.default.fileExists(atPath: cache.path))
    try core.play(deck: .b, generation: generation)
    core.processControlsWhileIdle()
    let result = await work.value
    #expect(result?.frameCount == Int(track.analysis.frameCount))
    #expect(FileManager.default.fileExists(atPath: cache.path))
    await model.finishForShutdown()
}

@Test @MainActor func cancelledBandWaveformDoesNotResumeUnneededWorkAfterPlayback() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.2, count: 48000 * 4), sampleRate: 48000)
    let generation = try core.load(asset, deck: .b, grid: nil)
    try core.play(deck: .b, generation: generation)
    _ = core.renderOffline(frames: 128)
    let bands = BandWaveforms()
    let work = Task { await bands.load(track: track, store: model.store, core: core) }
    try await Task.sleep(for: .milliseconds(50))
    work.cancel()
    #expect(await work.value == nil)
    #expect(core.snapshot()?.b.phase == .playing)
    try core.play(deck: .b, generation: generation)
    core.processControlsWhileIdle()
    #expect(!FileManager.default.fileExists(atPath: BandWaveforms.cacheURL(track: track, store: model.store).path))
    let replacement = await bands.load(track: track, store: model.store, core: core)
    #expect(replacement?.frameCount == Int(track.analysis.frameCount))
    await model.finishForShutdown()
}

@Test @MainActor func cancellingOneBandWaveformReaderKeepsTheOtherDecksRequest() async throws {
    let (model, root, track) = try await loadPlayheadFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.2, count: 48000 * 4), sampleRate: 48000)
    let generation = try core.load(asset, deck: .b, grid: nil)
    try core.play(deck: .b, generation: generation)
    _ = core.renderOffline(frames: 128)
    let bands = BandWaveforms()
    let first = Task { await bands.load(track: track, store: model.store, core: core) }
    let second = Task { await bands.load(track: track, store: model.store, core: core) }
    try await Task.sleep(for: .milliseconds(50))
    first.cancel()
    try core.play(deck: .b, generation: generation)
    core.processControlsWhileIdle()
    #expect(await first.value == nil)
    #expect(await second.value?.frameCount == Int(track.analysis.frameCount))
    await model.finishForShutdown()
}

@Test func scrollingWaveformTileKeepsFixedAndAdaptiveBeatsAligned() throws {
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000, downbeatOffset: 1)
    let adaptive = BeatGridMap(
        anchors: [.init(beat: 0, frame: 0), .init(beat: 4, frame: 96000), .init(beat: 8, frame: 176000)],
        sampleRate: 48000, downbeatOffset: 2)
    let maps: [BeatGridMap?] = [nil, adaptive]
    let span = 120000.0
    let width = 1064.5
    let tileWidth = width * ScrollingWaveformTile.widthMultiplier
    let margin = (tileWidth - width) / 2

    for map in maps {
        for playhead in [-30001.0, -30000, -29999, 29999, 30000, 30001, 89999, 90000, 90001, 176000] {
            let tile = ScrollingWaveformTile(playhead: playhead, viewportSpan: span)
            let shift = tile.offset(at: playhead, width: width)
            let expected = WaveformLayers.beatLines(
                grid: grid, adaptiveMap: map, left: playhead - span / 2, span: span, width: 1)
            let tileLines = WaveformLayers.beatLines(
                grid: grid, adaptiveMap: map, left: tile.anchor - tile.span / 2, span: tile.span, width: 1)
            let visible = tileLines.compactMap { line -> (x: Double, downbeat: Bool)? in
                let x = line.x * tileWidth - margin + shift
                return x >= -1e-9 && x <= width + 1e-9 ? (x, line.downbeat) : nil
            }
            #expect(visible.map(\.downbeat) == expected.map(\.downbeat))
            for (projected, direct) in zip(visible, expected) {
                #expect(abs(projected.x - direct.x * width) < 1e-9)
            }
        }
    }
}

@Test func sharedWaveformTranslationMatchesSourcePositionsAfterSeeksAndWraps() {
    let span = 120_000.0
    let width = 1023.5
    for frame in [-31000.0, 0, 29999, 30001, 169344000, 24000] {
        let tile = ScrollingWaveformTile(playhead: frame, viewportSpan: span)
        for strip in tile.presentationWindow {
            let x = tile.offset(at: frame, width: width) + (strip.index - tile.index) * width / 2
            #expect(abs(x - strip.offset(at: frame, width: width)) < 1e-8)
        }
    }
}
