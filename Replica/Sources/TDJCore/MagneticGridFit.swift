import Foundation

enum MagneticGridFit {
    struct Event: Codable, Sendable {
        let seconds: Double
        let weight: Float
    }

    struct Result: Codable, Equatable, Sendable {
        let bpm: Float
        let anchorTicks: Int64
    }

    private static let ticksPerSecond = 44_100.0
    private static let phaseBinCount = 128

    static func fit(
        _ events: [Event], guide: [Float], saved: Result?, checkCancellation: () throws -> Void = { try Task.checkCancellation() }
    ) throws -> Result? {
        try checkCancellation()
        guard guide.count >= 4, guide.count.isMultiple(of: 4), let first = guide.first, let last = guide.last,
            last > first, guide.allSatisfy(\.isFinite),
            events.allSatisfy({ Float($0.seconds).isFinite && $0.weight.isFinite && $0.weight >= 0 })
        else { return nil }

        let intervals = guide.count - 1
        let guideTempo: Float = 60 / ((last - first) / Float(intervals))
        let guideBar = (Double(last) - Double(first)) * (4 / Double(intervals))
        guard guideTempo.isFinite, guideTempo > 0, guideBar.isFinite else { return nil }
        var bpm = guideTempo
        var phase: Float = 0
        let hasFit = events.count >= 3
        if hasFit {
            var orderedPhases = [Float](repeating: 0, count: events.count)
            try tempoPass(events, phases: &orderedPhases, bpm: &bpm, radius: 25, count: 501, checkCancellation: checkCancellation)
            try tempoPass(events, phases: &orderedPhases, bpm: &bpm, radius: 1.25, count: 101, checkCancellation: checkCancellation)
            try tempoPass(events, phases: &orderedPhases, bpm: &bpm, radius: 0.05, count: 101, checkCancellation: checkCancellation)
            let period: Float = 60 / bpm
            guard period.isFinite, period > 0,
                let fittedPhase = fitPhase(events, guide: guide, first: first, period: period)
            else { return nil }
            phase = fittedPhase
        }

        let guideBPM = 60 / (guideBar / 4)
        let ratio = guideBPM / Double(bpm)
        if ratio <= 0.9 || ratio >= 1.1 {
            let anchor = Double(first) - (Double(first) / guideBar).rounded(.towardZero) * guideBar
            return makeResult(bpm: Float(guideBPM), ticks: anchor * ticksPerSecond)
        }

        guard let saved, saved.bpm.isFinite, saved.bpm > 0 else { return nil }
        let beat = 60 / Double(bpm)
        guard let alignedPhase = alignToBar(Double(phase), near: Double(first), beat: beat) else { return nil }
        let ticks = Double(Float(alignedPhase) * Float(ticksPerSecond))
        if bpm > 40 && bpm < 250 {
            return makeResult(bpm: bpm, ticks: ticks)
        }
        return hasFit ? makeResult(bpm: saved.bpm, ticks: ticks) : saved
    }

    private static func tempoPass(
        _ events: [Event], phases: inout [Float], bpm: inout Float,
        radius: Float, count: Int, checkCancellation: () throws -> Void
    ) throws {
        let lower = bpm - radius
        let upper = bpm + radius
        let step = (upper - lower) / Float(count - 1)
        let eventIntervals = Float(events.count - 1)
        let rankStep = 1 / eventIntervals
        let eventCount = Float(events.count)
        var bestVariance: Float = 0
        for candidate in 0..<count {
            if candidate.isMultiple(of: 32) { try checkCancellation() }
            let targetBPM = lower + Float(candidate) * step
            guard targetBPM > 0 else { continue }
            let period: Float = 60 / targetBPM
            guard period.isFinite else { continue }
            let widePeriod = Double(period)
            for index in events.indices {
                let remainder = events[index].seconds.truncatingRemainder(dividingBy: widePeriod)
                phases[index] = Float(remainder) / period
            }
            phases.sort()
            var sum: Float = 0
            var squareSum: Float = 0
            for index in phases.indices {
                let residual = phases[index] - Float(index) * rankStep
                sum += residual
                squareSum += residual * residual
            }
            let mean = sum / eventCount
            let variance = (squareSum - mean * (mean * eventCount)) / eventIntervals
            if variance > bestVariance {
                bestVariance = variance
                bpm = targetBPM
            }
        }
    }

    private static func fitPhase(_ events: [Event], guide: [Float], first: Float, period: Float) -> Float? {
        let phases = events.map { Float($0.seconds).truncatingRemainder(dividingBy: period) / period }
        let bins = phaseBins(phases, events: events)
        var phase: Float
        if let winner = preferredBin(bins, guide: guide, first: first, period: period) {
            guard let guideBeat = Int(exactly: (first / period).rounded(.down)) else { return nil }
            let beatInBar = Float(guideBeat % 4)
            phase = period * (beatInBar + Float(winner) / Float(phaseBinCount))
        } else {
            phase = phaseSeed(events, period: period)
        }
        var fractionalPhase = phase / period
        var residualSum: Float = 0
        var weightSum: Float = 0
        for eventPhase in phases {
            var distance = eventPhase - fractionalPhase
            if distance < -0.5 { distance += 1 }
            if distance >= 0.5 { distance -= 1 }
            let preference = 1 - min(1, abs(distance) * 64)
            let weight = preference * preference
            residualSum += distance * weight
            weightSum += weight
        }
        if weightSum > 0 { fractionalPhase += residualSum / weightSum }
        return period * fractionalPhase
    }

    private static func phaseBins(_ phases: [Float], events: [Event]) -> [Float] {
        var bins = [Float](repeating: 0, count: phaseBinCount)
        for (phase, event) in zip(phases, events) {
            let center = min(phaseBinCount - 1, max(0, Int(phase * Float(phaseBinCount))))
            for offset in -4...4 {
                let index = (center + offset + phaseBinCount) % phaseBinCount
                let strength = 1 - Float(abs(offset)) / 5
                bins[index] += event.weight * strength
            }
        }
        return bins
    }

    private static func preferredBin(_ bins: [Float], guide: [Float], first: Float, period: Float) -> Int? {
        var predicted = first
        var residualSum: Float = 0
        for mark in guide.dropFirst() {
            predicted += period
            residualSum += mark - predicted
        }
        var estimatedPhase = (first + residualSum / Float(guide.count)).truncatingRemainder(dividingBy: period)
        if estimatedPhase < 0 { estimatedPhase += period }
        let scaledPhase = estimatedPhase / period * Float(phaseBinCount)
        guard let center = Int(exactly: scaledPhase.rounded(.towardZero)) else { return nil }
        var winner: Int?
        var bestScore: Float = 0
        for index in bins.indices {
            var distance = Float(center - index) / Float(phaseBinCount)
            if distance >= 0.5 { distance -= 1 }
            if distance < -0.5 { distance += 1 }
            let preference = max(0, 1 - 4 * abs(distance))
            let score = bins[index] * (preference * preference)
            if score > bestScore {
                bestScore = score
                winner = index
            }
        }
        return winner
    }

    private static func phaseSeed(_ events: [Event], period: Float) -> Float {
        let phases = events.map { Float($0.seconds.truncatingRemainder(dividingBy: Double(period))) / period }
            .sorted()
        let width = phases.count / 8
        let padded = phases + phases.prefix(width)
        var bestSpan: Float = 10_000_000
        var center: Float = 0
        for index in phases.indices {
            let span = padded[index + width] - phases[index]
            if span < bestSpan {
                bestSpan = span
                center = padded[index + width / 2].truncatingRemainder(dividingBy: 1)
            }
        }
        return period * center
    }

    private static func alignToBar(_ phase: Double, near guide: Double, beat: Double) -> Double? {
        let bar = 4 * beat
        let guidePhase = guide - (guide / bar).rounded(.towardZero) * bar
        let fitPhase = phase - (phase / bar).rounded(.towardZero) * bar
        let distance = guidePhase - fitPhase
        let step = distance > 0 ? beat : -beat
        var offset = 0.0
        for _ in 0...8 {
            if abs(guidePhase - (fitPhase + offset)) <= beat / 2 { return phase + offset }
            offset += step
        }
        return nil
    }

    private static func makeResult(bpm: Float, ticks: Double) -> Result? {
        guard let anchor = Int64(exactly: ticks.rounded(.towardZero)) else { return nil }
        return Result(bpm: bpm, anchorTicks: anchor)
    }
}
