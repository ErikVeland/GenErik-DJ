import Accelerate
import Foundation

final class MagneticTransientDetector {
    enum InputError: Error {
        case cannotAllocateFFT
        case incompleteStereoFrame
        case alreadyFinished
    }

    static let inputBlockFrames = 8192
    private static let analysisRate: Float = 22_050
    private static let fftSize = 512
    private static let hop = 64
    private static let longHop = 8
    private static let envelopeLength = 43
    private static let binCount = 80
    private static let coarseTick = 256 / analysisRate

    private static let window: [Float] = {
        let step = (2 * Float.pi) / Float(fftSize - 1)
        return (0..<fftSize).map { Float(0.25 * (1 - cos(Double(Float($0) * step)))) }
    }()

    private let fft: FFTSetup
    private var downsampler = HalfRateFilter()
    private var preparedBlock: [Float] = []
    private var inputGroup = [Float](repeating: 0, count: fftSize)
    private var inputCount = 0
    private var samples = [Float](repeating: 0, count: fftSize)
    private var windowed = [Float](repeating: 0, count: fftSize)
    private var real = [Float](repeating: 0, count: fftSize / 2)
    private var imaginary = [Float](repeating: 0, count: fftSize / 2)
    private var magnitudes = [Float](repeating: 0, count: binCount)
    private var shortSpectrum = [Float](repeating: 0, count: binCount)
    private var longSpectrum = [Float](repeating: 0, count: binCount)
    private var increases = [Float](repeating: 0, count: binCount)
    private var shortChanges: [Float] = []
    private var longEnvelope: [Float] = []
    private var previousLongChange: Float = 0
    private var peakWindow = [Float](repeating: 0, count: 7)
    private var firstEnvelopeIndex = 0
    private var candidates: [MagneticGridFit.Event] = []
    private var finalEvents: [MagneticGridFit.Event]?

    init() throws {
        guard let setup = vDSP_create_fftsetup(9, FFTRadix(kFFTRadix2)) else { throw InputError.cannotAllocateFFT }
        fft = setup
        preparedBlock.reserveCapacity(Self.inputBlockFrames / 2)
        shortChanges.reserveCapacity(Self.envelopeLength * Self.longHop)
        longEnvelope.reserveCapacity(Self.envelopeLength)
    }

    deinit { vDSP_destroy_fftsetup(fft) }

    func consume(_ stereo: UnsafeBufferPointer<Int16>) throws {
        try Task.checkCancellation()
        guard finalEvents == nil else { throw InputError.alreadyFinished }
        guard stereo.count.isMultiple(of: 2) else { throw InputError.incompleteStereoFrame }
        downsampler.prepare(stereo, into: &preparedBlock)
        for sample in preparedBlock {
            inputGroup[inputCount] = sample
            inputCount += 1
            if inputCount == Self.fftSize {
                for start in stride(from: 0, to: inputCount, by: Self.hop) { analyzeHop(start) }
                inputCount = 0
            }
        }
    }

    func finish() throws -> [MagneticGridFit.Event] {
        try Task.checkCancellation()
        if let finalEvents { return finalEvents }
        flushEnvelope()
        guard let strongest = candidates.lazy.map(\.weight).max(), strongest > 0 else {
            finalEvents = []
            return []
        }
        let scale = 1 / strongest
        candidates.sort { $0.seconds < $1.seconds }
        var events: [MagneticGridFit.Event] = []
        events.reserveCapacity(candidates.count)
        for candidate in candidates where events.last?.seconds != candidate.seconds {
            events.append(.init(seconds: candidate.seconds, weight: candidate.weight * scale))
        }
        candidates.removeAll()
        finalEvents = events
        return events
    }

    private func analyzeHop(_ start: Int) {
        let retained = Self.fftSize - Self.hop
        for index in 0..<retained { samples[index] = samples[index + Self.hop] }
        for index in 0..<Self.hop { samples[retained + index] = inputGroup[start + index] }
        vDSP_vmul(samples, 1, Self.window, 1, &windowed, 1, vDSP_Length(Self.fftSize))
        real.withUnsafeMutableBufferPointer { re in
            imaginary.withUnsafeMutableBufferPointer { im in
                var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                windowed.withUnsafeBufferPointer { input in
                    let pairs = Self.fftSize / 2
                    input.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: pairs) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(pairs))
                    }
                }
                vDSP_fft_zrip(fft, &split, 1, 9, FFTDirection(FFT_FORWARD))
                // The packed imaginary DC slot contains Nyquist.
                im[0] = 0
                vDSP_vdist(re.baseAddress!, 1, im.baseAddress!, 1, &magnitudes, 1, vDSP_Length(Self.binCount))
            }
        }
        for index in magnitudes.indices { magnitudes[index] = Self.compress(magnitudes[index]) }

        let useLongChange = shortChanges.count.isMultiple(of: Self.longHop)
        shortChanges.append(spectralChange(from: &shortSpectrum))
        if useLongChange {
            let change = spectralChange(from: &longSpectrum)
            longEnvelope.append(0.5 * (change + previousLongChange))
            previousLongChange = change
        }
        if shortChanges.count == Self.envelopeLength * Self.longHop { flushEnvelope() }
    }

    private static func compress(_ magnitude: Float) -> Float {
        let bits = (1 + magnitude).bitPattern
        let exponent = Float(Int(bits >> 23) - 127)
        let fraction = Float(bitPattern: (bits & 0x007F_FFFF) | 0x3F80_0000) - 1
        let slope = 1.34625 - fraction * 0.346247
        return (exponent + fraction * slope) * 0.30103
    }

    private func spectralChange(from previous: inout [Float]) -> Float {
        for index in magnitudes.indices {
            increases[index] = max(0, magnitudes[index] - previous[index])
            previous[index] = magnitudes[index]
        }
        var sum: Float = 0
        vDSP_sve(increases, 1, &sum, vDSP_Length(Self.binCount))
        return sum
    }

    private func flushEnvelope() {
        guard !longEnvelope.isEmpty else { return }
        let complete = longEnvelope.count == Self.envelopeLength
        let threshold = -1.25 * longEnvelope.reduce(0, +) / Float(longEnvelope.count)
        for (index, value) in longEnvelope.enumerated() {
            let coarseIndex = firstEnvelopeIndex + index - (complete ? 5 : 4)
            let peak = peakWindow[3]
            if coarseIndex >= -1, peak > peakWindow[0], peak > peakWindow[1], peak > peakWindow[2],
                peak > peakWindow[4], peak > peakWindow[5], peak > peakWindow[6]
            {
                let recentRise = peak - peakWindow[2]
                let middleRise = peakWindow[2] - peakWindow[1]
                let earlyRise = peakWindow[1] - peakWindow[0]
                let retreat = earlyRise > max(recentRise, middleRise) ? 2 : (middleRise > recentRise ? 1 : 0)
                let coarse = Float(coarseIndex - retreat) * Self.coarseTick
                let time = complete ? refine(coarse) : coarse
                candidates.append(.init(seconds: Double(time), weight: peak))
            }
            peakWindow.removeFirst()
            peakWindow.append(max(0, value + threshold))
        }
        firstEnvelopeIndex += longEnvelope.count
        longEnvelope.removeAll(keepingCapacity: true)
        shortChanges.removeAll(keepingCapacity: true)
    }

    private func refine(_ coarse: Float) -> Float {
        let coarseIndex = Int((Double(coarse) * (Double(Self.analysisRate) / 256)).rounded())
        let center = (coarseIndex % Self.envelopeLength) * Self.longHop
        let lower = max(0, center - 12)
        let upper = min(shortChanges.count - 1, center + 12)
        var strongest = center
        var maximum: Float = 0
        if lower < upper {
            for index in lower..<upper where shortChanges[index] > maximum {
                strongest = index
                maximum = shortChanges[index]
            }
        }
        let offset = Float((strongest - center - 3) * Self.hop) / Self.analysisRate
        return max(0, 2 * (Float(coarseIndex) * Self.coarseTick + offset))
    }
}

private struct HalfRateFilter {
    private static let pcmScale: Float = 1 / 32767
    private static let taps: [Float] = [
        -0.007650871761, 0.002313421341, -0.000407422893, 0.019536720589,
        -0.185852244496, 0.087595216930, -0.042913053185, 0.627376139164,
        0.087595216930, -0.185852244496, 0.627376139164, -0.042913053185,
        0.002313421341, -0.007650871761, 0.019536720589, -0.000407422893,
    ]

    private var delay = [Float](repeating: 0, count: 8)
    private var history = [Float](repeating: 0, count: 16)
    private var delayHead = 0
    private var historyHead = 0
    private var evenFirst = true

    mutating func prepare(_ stereo: UnsafeBufferPointer<Int16>, into output: inout [Float]) {
        output.removeAll(keepingCapacity: true)
        let outputCount = stereo.count / 4
        guard outputCount > 0 else { return }
        if !evenFirst { output.append(0) }
        // The pending contribution belongs to this input block.
        var pending: Float = 0
        var even = evenFirst
        for index in stride(from: 0, to: stereo.count, by: 2) {
            let mono = 0.5 * (Float(stereo[index]) * Self.pcmScale + Float(stereo[index + 1]) * Self.pcmScale)
            if even {
                let delayed = delay[delayHead]
                delay[delayHead] = mono
                delayHead = (delayHead + 1) & 7
                if output.count < outputCount { output.append(0.5 * (delayed + pending)) }
            } else {
                for tap in Self.taps.indices {
                    history[(historyHead + tap) & 15] += Self.taps[tap] * mono
                }
                pending = history[historyHead]
                history[historyHead] = 0
                historyHead = (historyHead + 1) & 15
            }
            even.toggle()
        }
        evenFirst = evenFirst && stereo.count.isMultiple(of: 4)
    }
}
