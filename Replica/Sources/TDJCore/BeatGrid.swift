import Foundation

public struct BeatGrid: Codable, Equatable, Sendable {
    public private(set) var bpm: Double
    public private(set) var anchorFrame: Double
    public let sampleRate: Double
    public private(set) var downbeatOffset: Int
    public var framesPerBeat: Double { sampleRate * 60 / bpm }
    public init(bpm: Double, anchorFrame: Double, sampleRate: Double, downbeatOffset: Int = 0) throws {
        guard bpm.isFinite, bpm > 0, anchorFrame.isFinite, sampleRate.isFinite, sampleRate > 0,
            (sampleRate * 60 / bpm).isFinite, sampleRate * 60 / bpm > 0, (0..<4).contains(downbeatOffset)
        else { throw CoreError.invalidGrid }
        self.bpm = bpm
        self.anchorFrame = anchorFrame
        self.sampleRate = sampleRate
        self.downbeatOffset = downbeatOffset
    }
    private enum CodingKeys: String, CodingKey { case bpm, anchorFrame, sampleRate, downbeatOffset }
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            bpm: values.decode(Double.self, forKey: .bpm),
            anchorFrame: values.decode(Double.self, forKey: .anchorFrame),
            sampleRate: values.decode(Double.self, forKey: .sampleRate),
            downbeatOffset: values.decode(Int.self, forKey: .downbeatOffset))
    }
    public func frame(atBeat beat: Double) -> Double { anchorFrame + beat * framesPerBeat }
    public func beat(atFrame frame: Double) -> Double { (frame - anchorFrame) / framesPerBeat }
    public func isDownbeat(_ beat: Int) -> Bool { ((beat - downbeatOffset) % 4 + 4) % 4 == 0 }
    public mutating func setBPM(_ value: Double) throws {
        guard value.isFinite, value > 0, (sampleRate * 60 / value).isFinite else { throw CoreError.invalidGrid }
        bpm = value
    }
    public mutating func halveBPM() throws { try setBPM(bpm / 2) }
    public mutating func doubleBPM() throws { try setBPM(bpm * 2) }
    package func scaledBeatFixTempo(by factor: Float) -> BeatGrid? {
        let scaledTempo = Float(bpm) * factor
        var scaled = self
        guard scaledTempo > 40, scaledTempo < 250, (try? scaled.setBPM(Double(scaledTempo))) != nil else { return nil }
        return scaled
    }
    public mutating func shiftWaveform(bySourceFrames delta: Double) throws {
        guard delta.isFinite, (anchorFrame - delta).isFinite else { throw CoreError.invalidGrid }
        anchorFrame -= delta
    }
    public mutating func selectDownbeat(_ beatWithinBar: Int) throws {
        guard (0..<4).contains(beatWithinBar) else { throw CoreError.invalidGrid }
        downbeatOffset = beatWithinBar
    }
    public func fourBeatInspection(from frame: Double, direction: Int, endFrame: Double) -> Double {
        min(max(frame + Double(direction.signum()) * 4 * framesPerBeat, 0), max(0, endFrame))
    }

    /// Fit a bar to nearby attacks in the cached waveform. Keep the proposed grid if the attacks disagree.
    public func magneticFit(near frame: Double, analysis: AudioAnalysis) -> BeatGrid? {
        let binSize = Double(analysis.waveformFramesPerBin)
        let period = framesPerBeat
        let radius = period / 8
        let bins = analysis.waveform
        guard (40...250).contains(bpm), frame.isFinite, binSize > 0, binSize <= radius / 2, bins.count > 2,
            analysis.sampleRate == sampleRate
        else { return nil }

        let offset = Double(downbeatOffset)
        let firstBeat = ((beat(atFrame: frame) - offset - 1.5) / 4).rounded() * 4 + offset
        var attacks: [(beat: Double, frame: Double)] = []
        for index in 0..<4 {
            let beat = firstBeat + Double(index)
            let expected = self.frame(atBeat: beat)
            let lower = max(1, ceil((expected - radius) / binSize))
            let upper = min(Double(bins.count - 1), floor((expected + radius) / binSize))
            guard lower <= upper else { continue }
            let start = Int(lower)
            let end = Int(upper)
            let peak = bins[start...end].lazy.map(\.rms).max() ?? 0
            var strongestRise = max(0.005, peak * 0.25)
            var onset: Double?
            for bin in start...end {
                let rise = bins[bin].rms - bins[bin - 1].rms
                if rise > strongestRise {
                    strongestRise = rise
                    onset = Double(bin) * binSize
                }
            }
            if let onset { attacks.append((beat, onset)) }
        }
        guard attacks.count >= 3, let first = attacks.first, let last = attacks.last else { return nil }
        let fittedPeriod = (last.frame - first.frame) / (last.beat - first.beat)
        let fittedAnchor = attacks.reduce(0) { $0 + $1.frame - $1.beat * fittedPeriod } / Double(attacks.count)
        let fittedBPM = sampleRate * 60 / fittedPeriod
        guard (0.9...1.1).contains(fittedBPM / bpm), (40...250).contains(fittedBPM),
            attacks.allSatisfy({ abs($0.frame - (fittedAnchor + $0.beat * fittedPeriod)) <= radius / 2 })
        else { return nil }
        return try? BeatGrid(
            bpm: fittedBPM, anchorFrame: fittedAnchor, sampleRate: sampleRate, downbeatOffset: downbeatOffset)
    }
}

public struct TapTempo: Sendable {
    private var times: [Double] = []
    public init() {}
    public mutating func tap(atMonotonicSeconds time: Double) throws -> Double? {
        guard time.isFinite, times.last.map({ time > $0 }) ?? true else { throw CoreError.insufficientTaps }
        times.append(time)
        if times.count > 8 { times.removeFirst() }
        guard times.count >= 3 else { return nil }
        let intervals = zip(times.dropFirst(), times).map { $0 - $1 }.sorted()
        let mid = intervals.count / 2
        let interval = intervals.count.isMultiple(of: 2) ? (intervals[mid - 1] + intervals[mid]) / 2 : intervals[mid]
        return 60 / interval
    }
}

package struct BeatFixTapSequence: Sendable {
    package private(set) var marks: [Float] = []

    package init() {}

    package var canApply: Bool {
        guard marks.count >= 4, marks.count.isMultiple(of: 4), let first = marks.first, let last = marks.last
        else { return false }
        return last > first
    }

    package mutating func tap(sourceSeconds: Double) {
        let mark = Float(sourceSeconds)
        guard mark.isFinite, mark >= 0 else { return }
        if let last = marks.last, !(0...1.5).contains(mark - last) {
            clear()
        }
        marks.append(mark)
    }

    package mutating func clear() { marks.removeAll(keepingCapacity: true) }
}

public struct GridDrag: Sendable {
    public let originalGrid: BeatGrid
    public let originalViewportFrame: Double
    public let framesPerPoint: Double
    public init(grid: BeatGrid, viewportFrame: Double, framesPerPoint: Double) {
        originalGrid = grid
        originalViewportFrame = viewportFrame
        self.framesPerPoint = framesPerPoint
    }
    public func preview(translationPoints: Double) throws -> (grid: BeatGrid, viewportFrame: Double) {
        let delta = translationPoints * framesPerPoint
        var grid = originalGrid
        try grid.shiftWaveform(bySourceFrames: delta)
        return (grid, originalViewportFrame - delta)
    }

    /// Keep the inspection point in the file without limiting the grid phase.
    public func inspectionPreview(translationPoints: Double, lastFrame: Double) throws
        -> (grid: BeatGrid, viewportFrame: Double)
    {
        let result = try preview(translationPoints: translationPoints)
        return (result.grid, max(0, min(lastFrame, result.viewportFrame)))
    }
}

public enum BarStartAnalysis { public static let version = 2 }

public enum AutomaticGridPolicy {
    public static func mayRefresh(
        isManual: Bool, wasEditedByUser: Bool, isLocked: Bool, hasAdaptiveMap: Bool, current: BeatGrid?,
        imported: BeatGrid?, importIsUnlocked: Bool
    ) -> Bool {
        guard !wasEditedByUser, !isLocked, !hasAdaptiveMap else { return false }
        if imported != nil && !importIsUnlocked { return false }
        if isManual { return imported != nil && current == imported }
        return true
    }
}
