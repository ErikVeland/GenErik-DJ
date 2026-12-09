import AVFoundation
import Foundation

package enum MagneticGridGuide: Sendable {
    private static let clockRate = 10_000_000.0
    case waveform(leftTicks: Double, rightTicks: Double, edit: BeatGridEdit)
    case taps([Float])

    package init(leftTicks: Double, rightTicks: Double, edit: BeatGridEdit) {
        self = .waveform(leftTicks: leftTicks, rightTicks: rightTicks, edit: edit)
    }

    package init(start: Double, end: Double, sampleRate: Double, edit: BeatGridEdit) {
        let ticksPerFrame = Self.clockRate / sampleRate
        self.init(leftTicks: (start * ticksPerFrame).rounded(.towardZero),
            rightTicks: (end * ticksPerFrame).rounded(.towardZero), edit: edit)
    }

    func marks() -> [Float] {
        switch self {
        case .taps(let positions):
            return positions
        case let .waveform(leftTicks, rightTicks, edit):
            let first = leftTicks / Self.clockRate
            let last = rightTicks / Self.clockRate
            let period = (last - first) / 4
            return (0..<4).map { index in
                let offset = edit == .tempoFit ? Double(Float(index) * Float(period)) : Double(index) * period
                return Float(first + offset)
            }
        }
    }
}

public struct PreparedMagneticGridEvents: Codable, Sendable {
    let events: [MagneticGridFit.Event]

    private static let fitWorker = AnalysisWorker(label: "org.generikdj.magnetic-grid-fit")

    package func fit(guide: MagneticGridGuide, preview: BeatGrid, saved: BeatGrid) async throws -> BeatGrid? {
        try await Self.fitWorker.run { check in
            try Self.fittedGrid(events, guide: guide, preview: preview, saved: saved, check: check)
        }
    }

    package static func fitWithoutEvents(guide: MagneticGridGuide, preview: BeatGrid, saved: BeatGrid) -> BeatGrid? {
        try? fittedGrid([], guide: guide, preview: preview, saved: saved, check: {})
    }

    private static func fittedGrid(
        _ events: [MagneticGridFit.Event], guide: MagneticGridGuide, preview: BeatGrid, saved: BeatGrid,
        check: () throws -> Void
    ) throws -> BeatGrid? {
        let ticksPerFrame = 44_100 / preview.sampleRate
        let beatOne = saved.frame(atBeat: Double(saved.downbeatOffset))
        guard let ticks = Int64(exactly: (beatOne * ticksPerFrame).rounded(.towardZero)) else { return nil }
        let savedFit = MagneticGridFit.Result(bpm: Float(saved.bpm), anchorTicks: ticks)
        guard let fit = try MagneticGridFit.fit(events, guide: guide.marks(), saved: savedFit, checkCancellation: check)
        else { return nil }
        if fit == savedFit { return saved }

        let fittedBeatOne = Double(fit.anchorTicks) / ticksPerFrame
        let fittedPeriod = preview.sampleRate * 60 / Double(fit.bpm)
        let bar = 4 * fittedPeriod
        // Keep the existing bar numbering when converting the archive's anchor.
        let previewBeatOne = preview.frame(atBeat: Double(preview.downbeatOffset))
        let bars = ((previewBeatOne - fittedBeatOne) / bar).rounded()
        let anchor = fittedBeatOne + bars * bar - Double(preview.downbeatOffset) * fittedPeriod
        return try BeatGrid(bpm: Double(fit.bpm), anchorFrame: anchor, sampleRate: preview.sampleRate,
            downbeatOffset: preview.downbeatOffset)
    }
}

public enum MagneticGridEventCache {
    private static let worker = AnalysisWorker(label: "org.generikdj.magnetic-grid-events")
    private static let cacheReader = AnalysisWorker(label: "org.generikdj.magnetic-grid-cache-reader")

    public static func cached(track: Track, store: WorkspaceStore) async throws -> PreparedMagneticGridEvents? {
        try await cacheReader.run { _ in
            guard let destination = destination(track: track, store: store) else { return nil }
            return read(destination, duration: track.analysis.duration)
        }
    }

    public static func prepare(
        track: Track, store: WorkspaceStore, sourceURL: URL? = nil,
        checkWorkAllowed: @escaping @Sendable () throws -> Void = {}
    ) async throws -> PreparedMagneticGridEvents? {
        try await worker.run { cancelled in
            guard let destination = destination(track: track, store: store) else { return nil }
            if let cached = read(destination, duration: track.analysis.duration) { return cached }
            guard let source = sourceURL ?? (track.nativeLibraryOnly == true ? nil
                : store.mediaDirectory.appendingPathComponent(track.mediaFilename))
            else { return nil }
            try cancelled()
            try checkWorkAllowed()
            let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
            let before = try source.resourceValues(forKeys: keys)
            let hash = try AudioAnalyzer.sha256(url: source) {
                try cancelled()
                try checkWorkAllowed()
            }
            guard hash == track.analysis.contentSHA256.lowercased() else { throw TransportError.nativeSourceChanged }
            let result = try decode(source, matching: track.analysis) {
                try cancelled()
                try checkWorkAllowed()
            }
            let after = try source.resourceValues(forKeys: keys)
            guard before.fileSize == after.fileSize, before.contentModificationDate == after.contentModificationDate
            else { throw TransportError.nativeSourceChanged }
            try cancelled()
            try checkWorkAllowed()
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(result).write(to: destination, options: .atomic)
            return result
        }
    }

    private static func destination(track: Track, store: WorkspaceStore) -> URL? {
        let identity = track.analysis.contentSHA256.lowercased()
        guard track.nativeSourceNeedsAnalysis != true, track.nativePlaybackIdentity?.lowercased() != identity,
            track.analysis.duration.isFinite, track.analysis.duration > 0, identity.utf8.count == 64,
            identity.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { return nil }
        return store.root.appendingPathComponent("MagneticGridEvents", isDirectory: true)
            .appendingPathComponent(identity + "-v1.json")
    }

    private static func read(_ url: URL, duration: Double) -> PreparedMagneticGridEvents? {
        guard let data = try? Data(contentsOf: url),
            let cached = try? JSONDecoder().decode(PreparedMagneticGridEvents.self, from: data),
            Double(cached.events.count) <= duration * 44 + 2
        else { return nil }
        var previous = -Double.infinity
        for event in cached.events {
            guard event.seconds > previous, event.seconds >= -0.1, event.seconds <= duration + 0.01,
                event.weight.isFinite, (0...1.000001).contains(event.weight)
            else { return nil }
            previous = event.seconds
        }
        return cached
    }

    private static func decode(
        _ source: URL, matching analysis: AudioAnalysis, check: @Sendable () throws -> Void
    ) throws -> PreparedMagneticGridEvents {
        let file = try AVAudioFile(forReading: source, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        let sourceFrames = file.length
        guard format.sampleRate == analysis.sampleRate, sourceFrames == analysis.frameCount,
            format.channelCount == analysis.channelCount
        else { throw TransportError.nativeSourceChanged }
        let block = MagneticTransientDetector.inputBlockFrames
        guard (1...2).contains(format.channelCount),
            let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 44100, channels: 2, interleaved: true),
            let converter = AVAudioConverter(from: format, to: target),
            let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(block)),
            let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(block))
        else { throw CoreError.invalidAudio("Cannot prepare audio for magnetic beatgrid snapping.") }
        converter.channelMap = format.channelCount == 1 ? [0, 0] : [0, 1]
        converter.dither = false

        let detector = try MagneticTransientDetector()
        let blockSamples = block * 2
        var pending: [Int16] = []
        pending.reserveCapacity(blockSamples)
        var inputError: Error?
        while true {
            try check()
            let before = file.framePosition
            var conversionError: NSError?
            let status = converter.convert(to: output, error: &conversionError) { requested, state in
                do {
                    try check()
                    let count = AVAudioFrameCount(min(Int64(min(input.frameCapacity, requested)), sourceFrames - file.framePosition))
                    if count > 0 {
                        try file.read(into: input, frameCount: count)
                        guard input.frameLength > 0 else { throw TransportError.nativeSourceChanged }
                        state.pointee = .haveData
                        return input
                    }
                } catch { inputError = error }
                state.pointee = .endOfStream
                return nil
            }
            if let inputError { throw inputError }
            if status == .error { throw conversionError ?? CoreError.invalidAudio("Cannot resample audio for magnetic beatgrid snapping.") }
            if let samples = output.int16ChannelData?[0], output.frameLength > 0 {
                let buffer = UnsafeBufferPointer(start: samples, count: Int(output.frameLength) * 2)
                let firstCount = min(blockSamples - pending.count, buffer.count)
                pending.append(contentsOf: buffer.prefix(firstCount))
                if pending.count == blockSamples {
                    try pending.withUnsafeBufferPointer { try detector.consume($0) }
                    pending.removeAll(keepingCapacity: true)
                }
                pending.append(contentsOf: buffer.dropFirst(firstCount))
            }
            if status == .endOfStream { break }
            if output.frameLength == 0, file.framePosition == before {
                throw CoreError.invalidAudio("The decoder stopped before magnetic beatgrid preparation finished.")
            }
        }
        try check()
        try pending.withUnsafeBufferPointer { try detector.consume($0) }
        return try .init(events: detector.finish())
    }
}
