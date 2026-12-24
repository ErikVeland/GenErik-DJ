import AVFoundation
import Foundation

/// Streams a private playback cache. Original media and NI exports are never rewritten.
public enum PCMCache {
    /// Identifies the PCM source independently of waveform and grid edits.
    package struct Identity: Hashable, Sendable {
        private let trackID: String
        private let frameCount: Int64
        private let sampleRate: Double
        private let source: Source

        private enum Source: Hashable, Sendable {
            case managed
            case analysed(String)
            case native(revision: String, fingerprint: String)
        }

        package init(_ track: Track) {
            self.init(track, useAnalysedSource: false)
        }

        fileprivate init(_ track: Track, useAnalysedSource: Bool) {
            trackID = track.id
            frameCount = track.analysis.frameCount
            sampleRate = track.analysis.sampleRate
            if !useAnalysedSource, track.nativeLibraryOnly == true, let revision = track.nativePlaybackIdentity,
                let fingerprint = track.nativeAudioFingerprint
            {
                source = .native(revision: revision, fingerprint: fingerprint)
            } else if track.nativeLibraryOnly == true || track.nativePlaybackIdentity != nil {
                source = .analysed(track.analysis.contentSHA256)
            } else {
                source = .managed
            }
        }

        package func url(in store: WorkspaceStore) -> URL {
            let name: String
            switch source {
            case .managed:
                name = trackID
            case .analysed(let digest):
                name = trackID + "-analysed-" + digest
            case .native(let revision, let fingerprint):
                let digest = analysisDigest(Data((revision + "|" + fingerprint).utf8))
                name = trackID + "-native-" + digest
            }
            return store.root.appendingPathComponent("PlaybackCache", isDirectory: true)
                .appendingPathComponent(name + "-stereo-f32-v1.pcm")
        }
    }

    private static let cacheWorker = AnalysisWorker(label: "org.generikdj.playback-cache")
    private static let localStreamWorker = AnalysisWorker(label: "org.generikdj.playback-open", qos: .userInitiated)
    private static let nativeStreamWorker = AnalysisWorker(label: "org.generikdj.native-playback-open")

    /**
     * Opens streamed sources independently of whole-file cache writes.
     */
    public static func prepareAsync(
        track: Track, store: WorkspaceStore, streamed: Bool = false, outputSampleRate: Double = 48000,
        maximumOutputFrames: UInt32 = 4096, sourceURL: URL? = nil, compactPool: Bool = false,
        verifiedExport: VerifiedMusicExport? = nil, temporaryExportDirectory: URL? = nil,
        reportStage: (@Sendable (NativeLoadStage) -> Void)? = nil,
        checkWorkAllowed: @escaping @Sendable () throws -> Void = {}
    ) async throws -> PCMAsset {
        let worker: AnalysisWorker
        if streamed {
            worker = sourceURL == nil ? localStreamWorker : nativeStreamWorker
        } else {
            worker = cacheWorker
        }
        for attempt in 0..<40 {
            do {
                return try await worker.run { check in
                    reportStage?(NativeLoadStage("transportAssetWorkerStarted"))
                    defer { reportStage?(NativeLoadStage("transportAssetWorkerFinished")) }
                    return try prepare(
                        track: track, store: store, streamed: streamed, outputSampleRate: outputSampleRate,
                        maximumOutputFrames: maximumOutputFrames, sourceURL: sourceURL, compactPool: compactPool,
                        verifiedExport: verifiedExport, temporaryExportDirectory: temporaryExportDirectory,
                        reportStage: reportStage,
                        checkCancellation: {
                            try check()
                            try checkWorkAllowed()
                        })
                }
            } catch PCMStreamingError.capacity where streamed && attempt < 39 {
                try Task.checkCancellation()
                try await Task.sleep(for: .milliseconds(50))
            }
        }
        throw PCMStreamingError.capacity
    }

    public static func prepare(
        track: Track, store: WorkspaceStore, streamed: Bool = false, outputSampleRate: Double = 48000,
        maximumOutputFrames: UInt32 = 4096, sourceURL: URL? = nil, compactPool: Bool = false,
        verifiedExport: VerifiedMusicExport? = nil, temporaryExportDirectory: URL? = nil,
        reportStage: (@Sendable (NativeLoadStage) -> Void)? = nil,
        checkCancellation: @Sendable () throws -> Void = { try Task.checkCancellation() }
    ) throws -> PCMAsset {
        try checkCancellation()
        // An export can still match older analysis while a Music replacement awaits analysis.
        let cache = Identity(track, useAnalysedSource: sourceURL != nil && track.nativeSourceNeedsAnalysis == true)
            .url(in: store)
        let directory = cache.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let frames = track.analysis.frameCount
        guard frames > 0, frames <= Int64.max / 8 else { throw TransportError.invalid }
        var verification: VerifiedMusicExport?
        if streamed, let sourceURL, let verifiedExport, verifiedExport.matches(track.analysis, at: sourceURL),
            verifiedExport.isUnchanged()
        {
            verification = verifiedExport
        } else {
            verification = nil
        }
        let reusesVerification = verification != nil
        if let sourceURL, verification == nil {
            reportStage?(NativeLoadStage("transportSourceVerificationStarted"))
            if streamed, let temporaryExportDirectory, let checked = try VerifiedMusicExport.verify(
                url: sourceURL, temporaryDirectory: temporaryExportDirectory, checkCancellation: checkCancellation)
            {
                guard checked.matches(track.analysis, at: sourceURL) else {
                    throw VerifiedMusicExport.RecordingMismatch(checkedExport: checked)
                }
                verification = checked
            } else {
                try verifyNativeSource(
                    sourceURL, identity: track.analysis.contentSHA256, checkCancellation: checkCancellation)
            }
            reportStage?(NativeLoadStage("transportSourceVerified"))
        }
        let source = sourceURL ?? store.mediaDirectory.appendingPathComponent(track.mediaFilename)
        let expectedBytes = frames * 8
        if let size = try? cache.resourceValues(forKeys: [.fileSizeKey]).fileSize, Int64(size) == expectedBytes {
            if let verification {
                try verification.checkUnchanged()
                if reusesVerification { reportStage?(NativeLoadStage("transportSourceVerificationReused")) }
            }
            return try asset(
                cache: cache, frames: UInt64(frames), sampleRate: track.analysis.sampleRate, streamed: streamed,
                outputSampleRate: outputSampleRate, maximumOutputFrames: maximumOutputFrames, compactPool: compactPool,
                savedLoopPCMInput: .audioFile(source))
        }
        if streamed {
            let decoder = try DecodedAudioSource.file(url: source)
            guard decoder.frames == frames, decoder.rate == track.analysis.sampleRate else {
                throw TransportError.nativeSourceChanged
            }
            if let verification {
                try verification.checkUnchanged()
                guard decoder.channels == track.analysis.channelCount else { throw TransportError.nativeSourceChanged }
                if reusesVerification { reportStage?(NativeLoadStage("transportSourceVerificationReused")) }
            }
            return try PCMAsset(
                decoder: decoder, outputSampleRate: outputSampleRate, maximumOutputFrames: maximumOutputFrames, compactPool: compactPool)
        }
        let temporary = directory.appendingPathComponent(UUID().uuidString + ".partial")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try writeStereoPCM(source: source, destination: temporary, matching: track.analysis, checkCancellation: checkCancellation)
        if let sourceURL {
            try verifyNativeSource(
                sourceURL, identity: track.analysis.contentSHA256, checkCancellation: checkCancellation)
        }
        if FileManager.default.fileExists(atPath: cache.path) {
            // Only a cache owned by this build is replaceable.
            _ = try FileManager.default.replaceItemAt(cache, withItemAt: temporary)
        } else {
            try FileManager.default.moveItem(at: temporary, to: cache)
        }
        return try asset(
            cache: cache, frames: UInt64(frames), sampleRate: track.analysis.sampleRate, streamed: streamed,
            outputSampleRate: outputSampleRate, maximumOutputFrames: maximumOutputFrames, compactPool: compactPool,
            savedLoopPCMInput: .audioFile(source))
    }
    public static func writeStructurePCM(source: URL, destination: URL, matching analysis: AudioAnalysis) async throws {
        try await AnalysisWorker.shared.run { check in
            let files = FileManager.default
            let temporary = destination.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".partial")
            defer { try? files.removeItem(at: temporary) }
            try verifyNativeSource(source, identity: analysis.contentSHA256, checkCancellation: check)
            try writeStereoPCM(source: source, destination: temporary, matching: analysis,
                expectedChannels: analysis.channelCount, checkCancellation: check)
            try verifyNativeSource(source, identity: analysis.contentSHA256, checkCancellation: check)
            try check()
            if files.fileExists(atPath: destination.path) {
                _ = try files.replaceItemAt(destination, withItemAt: temporary)
            } else {
                try files.moveItem(at: temporary, to: destination)
            }
        }
    }

    private static func writeStereoPCM(
        source: URL, destination: URL, matching: AudioAnalysis, expectedChannels: Int? = nil,
        checkCancellation: @Sendable () throws -> Void
    ) throws {
        let frames = matching.frameCount
        let file = try AVAudioFile(forReading: source, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        let channels = Int(format.channelCount)
        guard format.sampleRate == matching.sampleRate, file.length == frames, (1...2).contains(channels),
            expectedChannels.map({ channels == $0 }) ?? true,
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32768)
        else { throw TransportError.cache("This decoder format needs a reference-compatible mapping.") }
        guard FileManager.default.createFile(atPath: destination.path, contents: nil) else {
            throw TransportError.allocation
        }
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }
        var interleaved = [Float](repeating: 0, count: 32768 * 2)
        var position: Int64 = 0
        var progress = AnalysisWorkProgress.Step(0.20...0.40)
        while position < frames {
            try checkCancellation()
            try file.read(into: buffer, frameCount: AVAudioFrameCount(min(32768, frames - position)))
            let count = Int(buffer.frameLength)
            guard count > 0, let channels = buffer.floatChannelData else {
                throw TransportError.cache("Unexpected decoder end.")
            }
            let right = format.channelCount == 2 ? 1 : 0
            for frame in 0..<count {
                let l = channels[0][frame]
                let r = channels[right][frame]
                guard l.isFinite, r.isFinite else { throw TransportError.cache("Non-finite PCM data.") }
                interleaved[2 * frame] = l
                interleaved[2 * frame + 1] = r
            }
            try interleaved.withUnsafeBytes {
                try handle.write(contentsOf: $0.prefix(count * 2 * MemoryLayout<Float>.size))
            }
            position += Int64(count)
            progress.advance(position, of: frames)
        }
        try handle.synchronize()
        try handle.close()
    }

    private static func verifyNativeSource(
        _ source: URL, identity: String, checkCancellation: @Sendable () throws -> Void
    ) throws {
        guard try AudioAnalyzer.sha256(url: source, checkCancellation: checkCancellation) == identity else {
            throw TransportError.nativeSourceChanged
        }
    }
    private static func asset(
        cache: URL, frames: UInt64, sampleRate: Double, streamed: Bool, outputSampleRate: Double,
        maximumOutputFrames: UInt32, compactPool: Bool, savedLoopPCMInput: SavedLoopPCMInput
    ) throws -> PCMAsset {
        if streamed {
            return try PCMAsset(
                streamedFile: cache, frames: frames, sampleRate: sampleRate, outputSampleRate: outputSampleRate,
                maximumOutputFrames: maximumOutputFrames, compactPool: compactPool,
                savedLoopPCMInput: savedLoopPCMInput)
        }
        return try PCMAsset(mappedFile: cache, frames: frames, sampleRate: sampleRate,
                            savedLoopPCMInput: savedLoopPCMInput)
    }
}
