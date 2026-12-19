import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@Test @MainActor func scrollingSectionRailKeepsBarEdgesAcrossTileChanges() {
    let width = 1064.5
    let span = 120_000.0
    let tileWidth = width * ScrollingWaveformTile.widthMultiplier
    let sections = [
        ArrangementSection(start: 0, end: 48_000),
        ArrangementSection(start: 48_000, end: 144_000, behaviour: .dropping),
        ArrangementSection(start: 144_000, end: 240_000, behaviour: .building),
    ]
    for center in [0.0, 29_999, 30_000, 30_001, 89_999, 90_000, 90_001, 96_000, 144_000, 239_999, 0] {
        let tile = ScrollingWaveformTile(playhead: center, viewportSpan: span)
        let rail = ArrangementSectionRail(sections: sections, center: tile.anchor, span: tile.span, overview: false)
        let shift = (width - tileWidth) / 2 + tile.offset(at: center, width: width)
        let tileRegions = rail.regions(width: tileWidth)
        let visible = tileRegions.compactMap { region -> CGRect? in
            let start = max(0, region.rect.minX + shift)
            let end = min(width, region.rect.maxX + shift)
            return end - start > 1e-9 ? CGRect(x: start, y: 0, width: end - start, height: 2) : nil
        }
        let direct = ArrangementColourRegion.visible(
            sections, left: center - span / 2, span: span, width: width, height: 2)
        #expect(visible.count == direct.count)
        for (actual, expected) in zip(visible, direct.map(\.rect)) {
            #expect(abs(actual.minX - expected.minX) < 1e-9)
            #expect(abs(actual.maxX - expected.maxX) < 1e-9)
        }
    }
}

@Test @MainActor func waveformPerformanceMarksReuseGeometryAcrossTwoDecksAndLoopWraps() throws {
    let size = CGSize(width: 1064.5, height: 143)
    let span = 120_000.0

    for loopStart in [8_000.0, 270_000] {
        let cache = WaveformPerformanceMarkCache()
        let bounds = WaveformLoopBounds(start: loopStart, end: loopStart + 72_000)
        let cues = [
            2: PerformanceCue(frame: loopStart + 14_000),
            0: PerformanceCue(frame: loopStart + 42_000, sectionName: "Drop"),
        ]
        let prepared = cache.prepare(loop: bounds, cues: cues, span: span, size: size)
        let loop = try #require(prepared.loop)
        #expect(prepared.cues.map(\.slot) == [0, 2])
        #expect(abs(loop.path.boundingRect.width - (72_000 / span) * size.width) < 1e-9)

        for tick in 0..<1440 {
            let center = loopStart + Double(tick % 180) * 400
            let left = center - span / 2
            let same = cache.prepare(loop: bounds, cues: cues, span: span, size: size)
            #expect(prepared === same)
            let start = same.x(for: loop.frame, centeredAt: center)
            let end = start + loop.path.boundingRect.width
            #expect(abs(start - (bounds.start - left) / span * size.width) < 1e-9)
            #expect(abs(end - (bounds.end - left) / span * size.width) < 1e-9)
            for cue in same.cues {
                let x = (cue.frame - left) / span * size.width
                let placement = same.place(cue, centeredAt: center)
                if x >= 0, x <= size.width {
                    #expect(placement?.stemX == x)
                    #expect(placement?.flagX == min(x, max(0, size.width - cue.width)))
                } else {
                    #expect(placement == nil)
                }
            }
        }
    }
}

@Test @MainActor func waveformPerformanceMarksClampCueFlagsAndRetainCueOrder() throws {
    let cache = WaveformPerformanceMarkCache()
    let named = String(repeating: "a", count: 24)
    let marks = cache.prepare(loop: nil, cues: [6: .init(frame: 200), 1: .init(frame: 100, sectionName: named)],
                              span: 200, size: CGSize(width: 200, height: 54))
    #expect(marks.cues.map(\.slot) == [1, 6])
    let namedCue = try #require(marks.cues.first)
    let numberedCue = try #require(marks.cues.last)
    #expect(namedCue.width == 128)
    #expect(numberedCue.width == 18)
    #expect(marks.place(namedCue, centeredAt: 100)?.flagX == 72)
    let right = try #require(marks.place(numberedCue, centeredAt: 100))
    #expect(right.stemX == 200 && right.flagX == 182)
    let left = try #require(marks.place(numberedCue, centeredAt: 300))
    #expect(left.stemX == 0 && left.flagX == 0)
    #expect(marks.place(numberedCue, centeredAt: 99) == nil)
    #expect(marks.place(numberedCue, centeredAt: 301) == nil)

    let narrow = cache.prepare(loop: nil, cues: [6: .init(frame: 200)], span: 200, size: CGSize(width: 10, height: 12))
    let flag = try #require(narrow.cues.first)
    #expect(narrow.place(flag, centeredAt: 100)?.flagX == 0)
    #expect(flag.flag.boundingRect.minY == 0)
}

@Test @MainActor func waveformPerformanceMarksRefreshOnLoopCueZoomAndSizeChanges() throws {
    let cache = WaveformPerformanceMarkCache()
    let size = CGSize(width: 200, height: 90)
    let loop = WaveformLoopBounds(start: 100, end: 200)
    let moved = WaveformLoopBounds(start: 150, end: 350)
    var cues = [0: PerformanceCue(frame: 120, sectionName: "Intro")]
    let original = cache.prepare(loop: loop, cues: cues, span: 500, size: size)
    let movedLoop = cache.prepare(loop: moved, cues: cues, span: 500, size: size)
    #expect(movedLoop !== original)
    #expect(movedLoop.loop?.frame == 150)
    #expect(movedLoop.loop?.path.boundingRect.width == 80)

    cues[0] = PerformanceCue(frame: 270, sectionName: "End of break", sectionColour: 0x57CF7E)
    let editedCue = cache.prepare(loop: moved, cues: cues, span: 500, size: size)
    #expect(editedCue !== movedLoop)
    #expect(editedCue.cues.first?.frame == 270)
    #expect(editedCue.cues.first?.width == 96)
    let zoomed = cache.prepare(loop: moved, cues: cues, span: 1000, size: size)
    #expect(zoomed !== editedCue)
    #expect(zoomed.loop?.path.boundingRect.width == 40)
    let resized = cache.prepare(loop: moved, cues: cues, span: 1000, size: CGSize(width: 260, height: 43))
    #expect(resized !== zoomed)
    #expect(resized.loop?.path.boundingRect.height == 43)
    let deleted = cache.prepare(loop: nil, cues: [:], span: 1000, size: size)
    #expect(deleted.loop == nil && deleted.cues.isEmpty)
}

@Test @MainActor func waveformPerformanceMarksUseExactLoopEdgesAtEveryZoom() throws {
    let cache = WaveformPerformanceMarkCache()
    let size = CGSize(width: 300, height: 56)
    let narrow = cache.prepare(loop: .init(start: 399, end: 400), cues: [:], span: 800, size: size)
    #expect(narrow.loop?.path.boundingRect.width == 0.375)
    let wide = cache.prepare(loop: .init(start: 0, end: 2400), cues: [:], span: 400, size: size)
    let range = try #require(wide.loop)
    let start = wide.x(for: range.frame, centeredAt: 1200)
    #expect(start < 0 && start + range.path.boundingRect.width > size.width)
}

@Test @MainActor func scrollingLoopMarksStayOnTheSameFramesAsTheWaveformTile() throws {
    let viewportSpan = 120_000.0
    let viewportWidth = 1064.5
    let tileWidth = viewportWidth * ScrollingWaveformTile.widthMultiplier
    let margin = (tileWidth - viewportWidth) / 2
    let loop = WaveformLoopBounds(start: 26_500, end: 98_500)
    let cache = WaveformPerformanceMarkCache()

    for center in [26_500.0, 29_999, 30_001, 89_999, 90_001, 98_499, 26_500] {
        let tile = ScrollingWaveformTile(playhead: center, viewportSpan: viewportSpan)
        let marks = cache.prepare(loop: loop, cues: [:], span: tile.span, size: .init(width: tileWidth, height: 143))
        let mark = try #require(marks.loop)
        let start = marks.x(for: mark.frame, centeredAt: tile.anchor) - margin
            + tile.offset(at: center, width: viewportWidth)
        let end = start + mark.path.boundingRect.width
        let visibleLeft = center - viewportSpan / 2
        #expect(abs(start - (loop.start - visibleLeft) / viewportSpan * viewportWidth) < 1e-9)
        #expect(abs(end - (loop.end - visibleLeft) / viewportSpan * viewportWidth) < 1e-9)
    }
}

@Test @MainActor func scrollingOverlayKeepsDeckAndCueStateIndependentOfFrameChanges() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    func overlay(_ deck: DeckID) -> ScrollingOverlayState {
        .init(model: model, deck: deck, trackID: "mix", mixingHints: true)
    }
    let cue = PerformanceCue(frame: 1024)
    model.performance.cues["mix"] = [1: cue]
    #expect(overlay(.a).cues.isEmpty)
    model.hotcuePadsVisible.insert(.a)
    let live = overlay(.a)
    #expect(live.cues == [1: cue] && overlay(.b).cues.isEmpty)
    for frame in 0..<120 {
        model.viewport[.a] = Double(frame * 512)
        #expect(overlay(.a) == live)
    }
    model.performance.cues["mix"] = [:]
    #expect(live.cues == [1: cue] && overlay(.a).cues.isEmpty)
    model.frozen.insert(.a)
    model.editing.insert(.b)
    #expect(overlay(.a).frozen && !overlay(.a).editing)
    #expect(!overlay(.b).frozen && overlay(.b).editing)
    await model.finishForShutdown()
}
