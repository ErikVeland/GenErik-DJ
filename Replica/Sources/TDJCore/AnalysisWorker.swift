import AVFoundation
import Foundation

/// One low-priority analysis job at a time across library services.
public final class AnalysisWorker: Sendable {
    public static let shared = AnalysisWorker()
    private let queue: DispatchQueue
    private let queueQoS: DispatchQoS?
    public convenience init() { self.init(label: "org.generikdj.analysis") }
    init(label: String, qos: DispatchQoS? = nil) {
        queueQoS = qos
        queue = DispatchQueue(label: label, qos: qos ?? .background)
    }
    public func analyze(url: URL, configuration: AnalysisConfiguration = .init()) async throws -> AudioAnalysis {
        try await run { check in
            try AudioAnalyzer.analyze(url: url, configuration: configuration, checkCancellation: check)
        }
    }
    public func waveformOnly(url: URL) async throws -> AudioAnalysis {
        try await run { check in try AudioAnalyzer.waveformOnly(url: url, checkCancellation: check) }
    }
    public func audioIdentity(url: URL) async throws -> AnalysisAudioIdentity {
        try await run { check in
            let hash = try AudioAnalyzer.sha256(url: url, checkCancellation: check)
            let audio = try AVAudioFile(forReading: url)
            return AnalysisAudioIdentity(sha256: hash, sampleRate: audio.processingFormat.sampleRate,
                frameCount: audio.length, channels: Int(audio.processingFormat.channelCount))
        }
    }
    public func detectBeatGrid(
        pcm: URL, matching analysis: AudioAnalysis, configuration: AnalysisConfiguration = .init()
    ) async throws -> BeatGridDetection? {
        try await run { check in
            try AudioAnalyzer.detectBeatGrid(
                pcm: pcm, matching: analysis, configuration: configuration, checkCancellation: check)
        }
    }
    public func rebuildWaveform(url: URL, matching analysis: AudioAnalysis) async throws -> AudioAnalysis {
        try await run { check in
            try AudioAnalyzer.rebuildWaveform(url: url, matching: analysis, checkCancellation: check)
        }
    }

    package func rebuildWaveformIfSourceMatches(url: URL, matching analysis: AudioAnalysis) async throws -> AudioAnalysis? {
        try await run { check in
            try AudioAnalyzer.rebuildWaveformIfSourceMatches(url: url, matching: analysis, checkCancellation: check)
        }
    }

    func run<T: Sendable>(
        checkAfterWork: Bool = true, _ work: @escaping @Sendable (@Sendable () throws -> Void) throws -> T
    ) async throws -> T {
        let cancellation = AnalysisCancellation()
        let measurement = AnalysisMeasurement.current
        let foreground = AnalysisExecution.foregroundLibrary
        #if os(macOS)
            let offline = AnalysisExecution.offlineBatch
            let qualityOfService: DispatchQoS =
                offline ? .userInitiated : AnalysisExecution.utilityPriorityForValidation ? .utility : .background
        #else
            let offline = false
            let qualityOfService: DispatchQoS = .background
        #endif
        let progress = AnalysisWorkProgress.observer
        let wait = AnalysisMeasurement.begin("analysisQueueWait")
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                queue.async(qos: queueQoS ?? qualityOfService, flags: .enforceQoS) {
                    wait?.finish()
                    do {
                        try cancellation.check()
                        let value = try AnalysisMeasurement.$current.withValue(measurement) {
                            try AnalysisExecution.$foregroundLibrary.withValue(foreground) {
                                try AnalysisExecution.$offlineBatch.withValue(offline) {
                                    try AnalysisWorkProgress.$observer.withValue(progress) {
                                        try work { try cancellation.check() }
                                    }
                                }
                            }
                        }
                        if checkAfterWork { try cancellation.check() }
                        continuation.resume(returning: value)
                    } catch { continuation.resume(throwing: error) }
                }
            }
        } onCancel: {
            measurement?.requestCancellation()
            cancellation.cancel()
        }
    }
}

package final class AnalysisCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    package init() {}
    package func cancel() { lock.withLock { cancelled = true } }
    package func check() throws { if lock.withLock({ cancelled }) { throw CancellationError() } }
}
