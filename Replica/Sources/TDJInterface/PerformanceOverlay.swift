import SwiftUI
import TDJCore

@MainActor struct PerformanceOverlay: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let span: Double
    var center: Double? = nil
    @AppStorage(BrowserSettings.superSlicerKey) private var superSlicerEnabled = true
    @State private var markCache = WaveformPerformanceMarkCache()

    var body: some View {
        let state = model.playbackSnapshot?[deck]
        let loop = state.flatMap {
            $0.loopEnabled ? WaveformLoopBounds(start: $0.loopStart, end: $0.loopEnd) : nil
        }
        let cues: [Int: PerformanceCue] = model.hotcuePadsVisible.contains(deck)
            ? model.track(deck).flatMap { model.performance.cues[$0.id] } ?? [:]
            : [:]
        let isFrozen = model.frozen.contains(deck)
        let showsEffectRows = isFrozen && !model.editing.contains(deck)
            && model.usesSuperSlicer(deck: deck, enabled: superSlicerEnabled)
        let activeRow = showsEffectRows ? model.superSlicerRows[deck] : nil
        let centerFrame = center ?? model.viewport[deck] ?? 0

        if loop != nil || !cues.isEmpty || isFrozen {
            Canvas { context, size in
                if loop != nil || !cues.isEmpty {
                    markCache.prepare(loop: loop, cues: cues, span: span, size: size)
                        .draw(centeredAt: centerFrame, in: context)
                }
                if isFrozen {
                    let left = centerFrame - span / 2
                    if showsEffectRows {
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.green.opacity(0.04)))
                        if activeRow != nil, let state = model.playbackSnapshot?[deck],
                            state.touchActive && state.touchEnd > state.touchStart
                        {
                            let start = (state.touchStart - left) / max(1, span) * size.width
                            let end = (state.touchEnd - left) / max(1, span) * size.width
                            let held = CGRect(x: start, y: 0, width: max(1, end - start), height: size.height)
                            context.fill(Path(held), with: .color(.cyan.opacity(0.12)))
                            context.stroke(Path(held), with: .color(.cyan.opacity(0.8)), lineWidth: 1)
                        }
                        for row in 0..<3 {
                            if row > 0 {
                                var boundary = Path()
                                let y = Double(row) * size.height / 3
                                boundary.move(to: .init(x: 0, y: y))
                                boundary.addLine(to: .init(x: size.width, y: y))
                                context.stroke(boundary, with: .color(.green.opacity(0.6)), lineWidth: 1)
                            }
                            if let symbol = context.resolveSymbol(id: 16 + row) {
                                context.draw(symbol, at: .init(x: size.width / 2, y: (Double(row) + 0.5) * size.height / 3))
                            }
                        }
                    }
                    for slice in 0..<8 {
                        let rect = CGRect(
                            x: Double(slice) * size.width / 8, y: 0, width: size.width / 8, height: size.height)
                        context.stroke(Path(rect), with: .color(.cyan.opacity(0.6)), lineWidth: 1)
                        if let symbol = context.resolveSymbol(id: 8 + slice) {
                            context.draw(symbol, at: .init(x: rect.midX, y: 12))
                        }
                    }
                }
            } symbols: {
                if !cues.isEmpty {
                    ForEach(0..<8, id: \.self) { slot in
                        Text("\(slot+1)").font(.caption.bold()).foregroundStyle(.black).tag(slot)
                    }
                }
                if isFrozen {
                    ForEach(8..<16, id: \.self) { symbolID in
                        let slice = symbolID - 8
                        Text("\(slice+1)").font(.caption).foregroundStyle(.cyan).tag(symbolID)
                    }
                }
                if showsEffectRows {
                    ForEach(16..<19, id: \.self) { symbolID in
                        let row = symbolID - 16
                        if let label = model.superSlicerFamily(deck: deck).label(row: row) {
                            Text(label)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(activeRow == row ? Color.black : Color.green)
                                .padding(.horizontal, 4).padding(.vertical, 2)
                                .background(activeRow == row ? Color.cyan : Color.clear, in: Capsule())
                                .tag(symbolID)
                        }
                    }
                }
            }.clipped().allowsHitTesting(false)
        }
    }
}

struct OverviewCueFlags: View {
    @Bindable var model: ReplicaModel
    let track: Track
    var body: some View {
        Canvas { context, size in
            let cues = model.performance.cues[track.id] ?? [:]
            for slot in cues.keys.sorted() {
                guard let cue = cues[slot] else { continue }
                let x = cue.frame / max(1, Double(track.analysis.frameCount)) * size.width
                let colour =
                    cue.sectionColour.map { Color(arrangementHex: $0) }
                    ?? (cue.category == .grid ? Color.white : Color.cyan)
                let box = CGRect(
                    x: min(max(0, x), max(0, size.width - 12)), y: max(0, size.height - 12), width: 12, height: 12)
                context.fill(Path(box), with: .color(colour.opacity(0.9)))
                context.draw(
                    Text("\(slot+1)").font(.system(size: 8, weight: .bold)).foregroundStyle(.black),
                    at: .init(x: box.midX, y: box.midY))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
