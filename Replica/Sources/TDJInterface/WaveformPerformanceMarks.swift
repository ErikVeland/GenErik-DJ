import SwiftUI
import TDJCore

struct WaveformLoopBounds: Equatable {
    let start: Double
    let end: Double
}

@MainActor struct WaveformLoopOverlay: View, Equatable {
    let loop: WaveformLoopBounds?
    let span: Double
    let center: Double
    @State private var cache = WaveformPerformanceMarkCache()

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.loop == rhs.loop && lhs.span == rhs.span && lhs.center == rhs.center
    }

    var body: some View {
        if let loop {
            Canvas { context, size in
                cache.prepare(loop: loop, cues: [:], span: span, size: size)
                    .drawLoop(centeredAt: center, in: context)
            }.clipped().allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

@MainActor final class WaveformPerformanceMarkCache {
    private struct Key: Equatable {
        let loop: WaveformLoopBounds?
        let cues: [Int: PerformanceCue]
        let span: Double
        let size: CGSize
    }

    private var current: (key: Key, marks: WaveformPerformanceMarks)?

    func prepare(loop: WaveformLoopBounds?, cues: [Int: PerformanceCue], span: Double, size: CGSize)
        -> WaveformPerformanceMarks
    {
        let key = Key(loop: loop, cues: cues, span: span, size: size)
        if let current, current.key == key { return current.marks }
        let marks = WaveformPerformanceMarks(loop: loop, cues: cues, span: span, size: size)
        current = (key, marks)
        return marks
    }
}

final class WaveformPerformanceMarks {
    struct LoopMark {
        let frame: Double
        let path: Path
    }

    struct CueMark {
        let slot: Int
        let frame: Double
        let width: Double
        let flag: Path
        let stemColour: Color
        let flagColour: Color
        let label: Text
        let symbolID: Int?

        init(slot: Int, cue: PerformanceCue, flagY: Double) {
            self.slot = slot
            frame = cue.frame
            width = cue.sectionName.map { min(128, Double($0.count) * 6 + 24) } ?? 18
            flag = Path(CGRect(x: 0, y: flagY, width: width, height: 18))
            let colour = cue.sectionColour.map { Color(arrangementHex: $0) }
                ?? (cue.category == .grid ? .white : cue.category == .loop ? .green : .cyan)
            stemColour = colour.opacity(0.65)
            flagColour = colour.opacity(0.8)
            if let name = cue.sectionName {
                label = Text("\(slot+1) \(name)").font(.system(size: 10, weight: .bold)).foregroundStyle(.black)
                symbolID = nil
            } else {
                label = Text("\(slot+1)").font(.caption.bold()).foregroundStyle(.black)
                symbolID = (0..<8).contains(slot) ? slot : nil
            }
        }
    }

    struct CuePlacement: Equatable {
        let stemX: Double
        let flagX: Double
    }

    let loop: LoopMark?
    let cues: [CueMark]
    private let span: Double
    private let size: CGSize
    private let cueStem: Path
    private let labelY: Double

    init(loop: WaveformLoopBounds?, cues: [Int: PerformanceCue], span: Double, size: CGSize) {
        self.span = span
        self.size = size
        self.loop = loop.map { bounds in
            let width = (bounds.end - bounds.start) / max(1, span) * size.width
            return LoopMark(frame: bounds.start, path: Path(CGRect(x: 0, y: 0, width: width, height: size.height)))
        }
        let flagY = max(0, size.height - 18)
        self.cues = cues.sorted { $0.key < $1.key }.map { CueMark(slot: $0.key, cue: $0.value, flagY: flagY) }
        labelY = flagY + 9
        cueStem = Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: 0, y: size.height))
        }
    }

    func x(for frame: Double, centeredAt center: Double) -> Double {
        (frame - (center - span / 2)) / max(1, span) * size.width
    }

    func place(_ cue: CueMark, centeredAt center: Double) -> CuePlacement? {
        let stemX = x(for: cue.frame, centeredAt: center)
        guard stemX >= 0, stemX <= size.width else { return nil }
        return CuePlacement(stemX: stemX, flagX: min(stemX, max(0, size.width - cue.width)))
    }

    func drawLoop(centeredAt center: Double, in context: GraphicsContext) {
        guard let loop else { return }
        var drawing = context
        drawing.translateBy(x: x(for: loop.frame, centeredAt: center), y: 0)
        drawing.fill(loop.path, with: .color(PerformancePalette.loopGreen.opacity(0.18)))
        drawing.clip(to: loop.path)
        drawing.stroke(loop.path, with: .color(PerformancePalette.loopGreen), lineWidth: 6)
    }

    func drawCues(centeredAt center: Double, in context: GraphicsContext) {
        for cue in cues {
            guard let position = place(cue, centeredAt: center) else { continue }
            var drawing = context
            drawing.translateBy(x: position.stemX, y: 0)
            drawing.stroke(cueStem, with: .color(cue.stemColour), lineWidth: 1)
            drawing.translateBy(x: position.flagX - position.stemX, y: 0)
            drawing.fill(cue.flag, with: .color(cue.flagColour))
            let labelCenter = CGPoint(x: cue.width / 2, y: labelY)
            if let symbolID = cue.symbolID, let symbol = drawing.resolveSymbol(id: symbolID) {
                drawing.draw(symbol, at: labelCenter)
            } else {
                drawing.draw(cue.label, at: labelCenter)
            }
        }
    }
}
