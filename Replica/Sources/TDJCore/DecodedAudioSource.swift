import Accelerate
import AVFoundation
import CTDJTransport
import CoreMedia
import CryptoKit
import Foundation

private final class DecodedSourceLease: @unchecked Sendable {
    let close: @Sendable () -> Void
    init(_ close: @escaping @Sendable () -> Void) { self.close = close }
    deinit { close() }
}

private final class DecoderInput: @unchecked Sendable {
    let url: URL
    let asset: AVURLAsset?
    let track: AVAssetTrack?
    let rate: Double
    let frames: Int64
    let channels: Int
    let lease: DecodedSourceLease
    init(
        url: URL, asset: AVURLAsset? = nil, track: AVAssetTrack? = nil, rate: Double, frames: Int64, channels: Int,
        lease: DecodedSourceLease
    ) {
        self.url = url
        self.asset = asset
        self.track = track
        self.rate = rate
        self.frames = frames
        self.channels = channels
        self.lease = lease
    }
}

/// Only the opening producer and then one serial read-ahead worker use a decoder.
final class DecodedAudioSource: @unchecked Sendable {
    private let input: DecoderInput
    private var file: AVAudioFile?
    private var fileBuffer: AVAudioPCMBuffer?
    private var reader: AVAssetReader?
    private var output: AVAssetReaderTrackOutput?
    private var pending = [Float]()
    private var pendingOffset = 0
    private var openingPCM = [Float]()
    private(set) var position: Int64 = -1
    var rate: Double { input.rate }
    var frames: Int64 { input.frames }
    var channels: Int { input.channels }
    var savedLoopPCMInput: SavedLoopPCMInput {
        input.asset == nil ? .audioFile(input.url) : .referenceRateOnly
    }

    private init(input: DecoderInput, file: AVAudioFile? = nil) {
        self.input = input
        self.file = file
    }
    private static func audioFile(at url: URL) throws -> AVAudioFile {
        try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    }
    static func file(url: URL) throws -> DecodedAudioSource {
        try file(url: url, lease: DecodedSourceLease({}))
    }
    private static func file(url: URL, lease: DecodedSourceLease) throws -> DecodedAudioSource {
        let file = try audioFile(at: url)
        return DecodedAudioSource(
            input: DecoderInput(
                url: url, rate: file.processingFormat.sampleRate, frames: file.length,
                channels: Int(file.processingFormat.channelCount), lease: lease),
            file: file)
    }
    static func open(url: URL, cleanup: @escaping @Sendable () -> Void) async throws -> DecodedAudioSource {
        let lease = DecodedSourceLease(cleanup)
        try Task.checkCancellation()
        if url.isFileURL {
            do { return try file(url: url, lease: lease) }
            catch let decoderError {
                return try withExtendedLifetime(lease) {
                    do { _ = try url.checkResourceIsReachable() }
                    catch let fileError as CocoaError
                        where fileError.code == .fileReadNoSuchFile || fileError.code == .fileNoSuchFile
                    { throw MusicLibraryError.missingAudio }
                    catch {}
                    throw decoderError
                }
            }
        }
        guard url.scheme?.lowercased() == "ipod-library" else { throw MusicLibraryError.missingAudio }
        return try await asset(url: url, lease: lease)
    }
    static func asset(url: URL, cleanup: @escaping @Sendable () -> Void = {}) async throws -> DecodedAudioSource {
        try await asset(url: url, lease: DecodedSourceLease(cleanup))
    }
    private static func asset(url: URL, lease: DecodedSourceLease) async throws -> DecodedAudioSource {
        let asset = AVURLAsset(url: url)
        guard try await !asset.load(.hasProtectedContent) else { throw MusicLibraryError.protected }
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw MusicLibraryError.missingAudio
        }
        return try await assetTrack(url: url, asset: asset, track: track, lease: lease)
    }

    static func stemTracks(url: URL) async throws -> [DecodedAudioSource] {
        let asset = AVURLAsset(url: url)
        guard try await !asset.load(.hasProtectedContent) else { throw MusicLibraryError.protected }
        let tracks = try await asset.loadTracks(withMediaType: .audio).sorted { $0.trackID < $1.trackID }
        guard tracks.count == 5 else { throw PCMStreamingError.unsupported }
        let lease = DecodedSourceLease({})
        var sources: [DecodedAudioSource] = []
        for track in tracks {
            let start = try await track.load(.timeRange).start.seconds
            guard abs(start) < 0.001 else { throw PCMStreamingError.unsupported }
            sources.append(try await assetTrack(url: url, asset: asset, track: track, lease: lease))
        }
        return sources
    }

    private static func assetTrack(
        url: URL, asset: AVURLAsset, track: AVAssetTrack, lease: DecodedSourceLease
    ) async throws -> DecodedAudioSource {
        guard let format = try await track.load(.formatDescriptions).first,
            let description = CMAudioFormatDescriptionGetStreamBasicDescription(format)
        else { throw MusicLibraryError.missingAudio }
        let rate = description.pointee.mSampleRate
        let channels = Int(description.pointee.mChannelsPerFrame)
        let duration = try await track.load(.timeRange).duration.seconds
        guard rate.isFinite, rate > 0, duration.isFinite, duration > 0, duration * rate < Double(Int64.max / 8) else {
            throw PCMStreamingError.invalid
        }
        return DecodedAudioSource(
            input: DecoderInput(
                url: url, asset: asset, track: track, rate: rate, frames: Int64((duration * rate).rounded()),
                channels: channels, lease: lease))
    }
    private func reset(to first: Int64) throws {
        pending.removeAll(keepingCapacity: true)
        pendingOffset = 0
        reader?.cancelReading()
        reader = nil
        output = nil
        guard let asset = input.asset, let track = input.track else { throw PCMStreamingError.invalid }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
            ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw PCMStreamingError.unsupported }
        reader.add(output)
        reader.timeRange = CMTimeRange(
            start: CMTime(value: first, timescale: Int32(rate.rounded())),
            duration: CMTime(value: frames - first, timescale: Int32(rate.rounded())))
        guard reader.startReading() else { throw reader.error ?? PCMStreamingError.readFailed }
        self.reader = reader
        self.output = output
        position = first
    }
    /**
     * Retains the validated preview samples for the playback worker.
     */
    func readOpening() throws -> [Float] {
        let count = Int(min(frames, min(32768, Int64(rate / 2))))
        var samples = [Float](repeating: 0, count: count * 2)
        try samples.withUnsafeMutableBufferPointer {
            try read(first: 0, count: count, into: $0.baseAddress!)
        }
        openingPCM = samples
        return samples
    }

    func read(first: Int64, count: Int, into stereo: UnsafeMutablePointer<Float>, validateSamples: Bool = true) throws {
        guard first >= 0, count > 0, count <= 32768, first <= frames - Int64(count), (1...2).contains(channels) else {
            throw PCMStreamingError.invalid
        }
        let openingFrames = Int64(openingPCM.count / 2)
        let cachedFrames = Int(max(0, min(Int64(count), openingFrames - first)))
        if cachedFrames > 0 {
            openingPCM.withUnsafeBufferPointer { buffer in
                stereo.update(from: buffer.baseAddress!.advanced(by: Int(first) * 2), count: cachedFrames * 2)
            }
        }
        if cachedFrames < count {
            try readDecoded(
                first: first + Int64(cachedFrames), count: count - cachedFrames,
                into: stereo.advanced(by: cachedFrames * 2), validateSamples: validateSamples)
        }
    }

    private func readDecoded(first: Int64, count: Int, into stereo: UnsafeMutablePointer<Float>, validateSamples: Bool) throws {
        if let file {
            if file.framePosition != first { file.framePosition = first }
            let requested = AVAudioFrameCount(count)
            if (fileBuffer?.frameCapacity ?? 0) < requested {
                fileBuffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: requested)
            }
            guard let buffer = fileBuffer else { throw TransportError.allocation }
            try file.read(into: buffer, frameCount: requested)
            guard buffer.frameLength == requested, let data = buffer.floatChannelData else {
                throw PCMStreamingError.readFailed
            }
            vDSP_mmov(data[0], stereo, 1, vDSP_Length(count), 1, 2)
            vDSP_mmov(data[channels - 1], stereo.advanced(by: 1), 1, vDSP_Length(count), 1, 2)
        } else {
            if position != first { try reset(to: first) }
            var copied = 0
            while copied < count {
                if pendingOffset >= pending.count {
                    guard let sample = output?.copyNextSampleBuffer() else {
                        if reader?.status == .completed, first + Int64(copied) >= frames - 4096 {
                            stereo.advanced(by: copied * 2).update(repeating: 0, count: (count - copied) * 2)
                            position = first + Int64(count)
                            return
                        }
                        throw reader?.error ?? PCMStreamingError.readFailed
                    }
                    try autoreleasepool {
                        let length = CMSampleBufferGetNumSamples(sample)
                        guard length > 0, length <= 32768,
                            let format = AVAudioFormat(
                                commonFormat: .pcmFormatFloat32, sampleRate: rate,
                                channels: AVAudioChannelCount(channels), interleaved: true),
                            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length))
                        else { throw PCMStreamingError.invalid }
                        buffer.frameLength = AVAudioFrameCount(length)
                        guard
                            CMSampleBufferCopyPCMDataIntoAudioBufferList(
                                sample, at: 0, frameCount: Int32(length), into: buffer.mutableAudioBufferList) == noErr
                        else { throw PCMStreamingError.readFailed }
                        let data = buffer.floatChannelData![0]
                        pending = [Float](repeating: 0, count: length * 2)
                        for n in 0..<length {
                            pending[2 * n] = data[n * channels]
                            pending[2 * n + 1] = data[n * channels + (channels == 1 ? 0 : 1)]
                        }
                        pendingOffset = 0
                    }
                }
                let available = min(count - copied, (pending.count - pendingOffset) / 2)
                pending.withUnsafeBufferPointer { buffer in
                    stereo.advanced(by: copied * 2).update(
                        from: buffer.baseAddress!.advanced(by: pendingOffset), count: available * 2)
                }
                copied += available
                pendingOffset += available * 2
                position += Int64(available)
            }
        }
        if validateSamples {
            for n in 0..<count * 2 where !stereo[n].isFinite { throw PCMStreamingError.readFailed }
        }
    }
    func duplicate() throws -> DecodedAudioSource {
        let file = input.asset == nil ? try Self.audioFile(at: input.url) : nil
        return DecodedAudioSource(input: input, file: file)
    }
    deinit { reader?.cancelReading() }
}

public struct NativeLoadStage: Encodable, Sendable {
    public let name: String
    public let uptimeSeconds: Double
    public let thread: UInt32
    public let mainThread: Bool

    public init(_ name: String) {
        uptimeSeconds = ProcessInfo.processInfo.systemUptime
        thread = pthread_mach_thread_np(pthread_self())
        mainThread = Thread.isMainThread
        self.name = name
    }
}

public struct NativePlaybackOpening: Sendable {
    public let stages: [NativeLoadStage]
    private let decoder: DecodedAudioSource
    public let analysis: AudioAnalysis
    public let audioFingerprint: String
    public func matchesRegisteredSource(of track: Track) -> Bool {
        track.nativeLibraryOnly == true && track.analysis.sampleRate == analysis.sampleRate
            && track.nativePlaybackIdentity == analysis.contentSHA256 && track.nativeAudioFingerprint == audioFingerprint
    }
    static func revisionID(
        source: String, url: URL, rate: Double, frames: Int64, size: Int = 0, modified: Double = 0
    ) -> String {
        let revision = source + "|" + url.absoluteString + "|\(rate)|\(frames)|\(size)|\(modified)"
        return SHA256.hash(data: Data(revision.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    package func matchesLinkedMusic(
        of track: Track, item: MusicLibraryItem, catalog: MusicLibraryCatalog?
    ) -> Bool {
        Self.matchesLinkedRevision(track: track, item: item, catalog: catalog, rate: analysis.sampleRate,
            frames: analysis.frameCount, fingerprint: audioFingerprint, revision: analysis.contentSHA256)
    }

    static func matchesLinkedRevision(
        track: Track, item: MusicLibraryItem, catalog: MusicLibraryCatalog?, rate: Double, frames: Int64,
        fingerprint: String, revision: String
    ) -> Bool {
        guard let catalog, track.nativeLibraryOnly == true, let saved = track.nativePlaybackIdentity,
            track.nativeAudioFingerprint == fingerprint, track.analysis.sampleRate == rate,
            let sources = track.musicLibrarySources, sources.count > 1, sources.contains(item.source),
            item.source.platform == .iosMusic, let url = item.assetURL, url.scheme == "ipod-library",
            Self.revisionID(source: item.id, url: url, rate: rate, frames: frames)
                == revision else { return false }
        return sources.contains { other in
            guard other != item.source, other.platform == .iosMusic,
                let peer = catalog.firstDownload(matching: [other]),
                let peerURL = peer.assetURL, peerURL.scheme == "ipod-library" else { return false }
            return Self.revisionID(source: peer.id, url: peerURL, rate: rate,
                                   frames: frames) == saved
        }
    }

    public static func open(url: URL, sourceIdentity: String, cleanup: @escaping @Sendable () -> Void = {}) async throws
        -> Self
    {
        // Open the file on the decoder executor. The catalogue queue can be busy for an entire library refresh.
        let access = NativeLoadStage("sourceAccessStart")
        let scoped = url.isFileURL && url.startAccessingSecurityScopedResource()
        let start = NativeLoadStage("decoderStart")
        let decoder = try await DecodedAudioSource.open(url: url) {
            if scoped { url.stopAccessingSecurityScopedResource() }
            cleanup()
        }
        let opened = NativeLoadStage("decoderReady")
        let worker = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            guard decoder.frames > 0, decoder.rate >= 8000, decoder.rate <= 384000, (1...2).contains(decoder.channels)
            else { throw PCMStreamingError.unsupported }
            let reading = NativeLoadStage("readStart")
            let data = try decoder.readOpening()
            let decoded = NativeLoadStage("readEnd")
            var audioHash = SHA256()
            data.withUnsafeBytes { audioHash.update(bufferPointer: $0) }
            let audioFingerprint = audioHash.finalize().map { String(format: "%02x", $0) }.joined()
            let stamp =
                url.isFileURL ? try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) : nil
            let identity = revisionID(
                source: sourceIdentity, url: url, rate: decoder.rate, frames: decoder.frames,
                size: stamp?.fileSize ?? 0, modified: stamp?.contentModificationDate?.timeIntervalSince1970 ?? 0)
            let binFrames = max(1, Int((decoder.rate / 100).rounded()))
            let bins = waveformBins(data, binFrames: binFrames)
            var analysis = AudioAnalysis(
                implementation: "Native playback identity; full content analysis is pending.",
                configurationID: "native-opening-1", contentSHA256: identity, sampleRate: decoder.rate,
                frameCount: decoder.frames, channelCount: decoder.channels, waveformFramesPerBin: binFrames,
                waveform: bins, bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0,
                chroma: [], timbre: [])
            analysis.musicalAnalysisDeferred = true
            analysis.waveformDecodedFrames = Int64(data.count / 2)
            return Self(stages: [access, start, opened, reading, decoded, NativeLoadStage("previewReady")],
                        decoder: decoder, analysis: analysis, audioFingerprint: audioFingerprint)
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }
    public func asset(
        outputSampleRate: Double = 48000, maximumOutputFrames: UInt32 = 4096, compactPool: Bool = false
    ) throws -> PCMAsset {
        try PCMAsset(
            decoder: decoder, outputSampleRate: outputSampleRate, maximumOutputFrames: maximumOutputFrames,
            compactPool: compactPool)
    }
    public func waveform(
        cache: URL?, matching initial: AudioAnalysis,
        includeWaveform: Bool = true,
        waitUntilIdle: @escaping @Sendable () async throws -> Void = {},
        progress: @escaping @Sendable (AudioAnalysis) -> Void
    ) async throws -> AudioAnalysis {
        let worker = Task.detached(priority: .background) {
            try Task.checkCancellation()
            try await waitUntilIdle()
            let source = try decoder.duplicate()
            guard includeWaveform || (source.frames == initial.frameCount && source.rate == initial.sampleRate)
            else { throw PCMStreamingError.invalid }
            let temporary = cache.map {
                $0.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".partial")
            }
            defer { if let temporary { try? FileManager.default.removeItem(at: temporary) } }
            let handle: FileHandle?
            if let temporary {
                try FileManager.default.createDirectory(
                    at: temporary.deletingLastPathComponent(), withIntermediateDirectories: true)
                FileManager.default.createFile(atPath: temporary.path, contents: nil)
                handle = try FileHandle(forWritingTo: temporary)
            } else {
                handle = nil
            }
            defer { try? handle?.close() }
            let bin = initial.waveformFramesPerBin
            let chunk = max(bin, (16384 / bin) * bin)
            var position: Int64 = 0
            var bins = [WaveformBin]()
            var lastReport = Date.distantPast
            while position < source.frames {
                try Task.checkCancellation()
                try await waitUntilIdle()
                let count = Int(min(Int64(chunk), source.frames - position))
                var data = [Float](repeating: 0, count: count * 2)
                try data.withUnsafeMutableBufferPointer {
                    try source.read(first: position, count: count, into: $0.baseAddress!)
                }
                if includeWaveform { bins.append(contentsOf: waveformBins(data, binFrames: bin)) }
                try await waitUntilIdle()
                if let handle { try data.withUnsafeBytes { try handle.write(contentsOf: $0) } }
                position += Int64(count)
                if includeWaveform, position >= (initial.waveformDecodedFrames ?? 0),
                    Date().timeIntervalSince(lastReport) >= 0.1
                {
                    var value = initial.replacingWaveform(bins)
                    value.waveformDecodedFrames = position
                    try await waitUntilIdle()
                    try Task.checkCancellation()
                    progress(value)
                    lastReport = Date()
                }
                try await Task.sleep(for: .milliseconds(1))
            }
            try await waitUntilIdle()
            try Task.checkCancellation()
            try handle?.close()
            if let cache, let temporary {
                if FileManager.default.fileExists(atPath: cache.path) {
                    _ = try FileManager.default.replaceItemAt(cache, withItemAt: temporary)
                } else {
                    try FileManager.default.moveItem(at: temporary, to: cache)
                }
            }
            guard includeWaveform else { return initial }
            return initial.replacingWaveform(
                bins, configurationID: initial.configurationID + "-waveform", frameCount: source.frames,
                decodedFrames: nil)
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }
}

private func waveformBins(_ data: [Float], binFrames: Int) -> [WaveformBin] {
    let frames = data.count / 2
    var result = [WaveformBin]()
    for first in stride(from: 0, to: frames, by: binFrames) {
        let end = min(frames, first + binFrames)
        var low: Float = 0
        var high: Float = 0
        var power = 0.0
        for n in first..<end {
            let left = data[n * 2]
            let right = data[n * 2 + 1]
            low = min(low, left, right)
            high = max(high, left, right)
            power += (Double(left) * Double(left) + Double(right) * Double(right)) * 0.5
        }
        result.append(WaveformBin(minimum: low, maximum: high, rms: Float(sqrt(power / Double(end - first)))))
    }
    return result
}

extension PCMAsset {
    convenience init(
        decoder: DecodedAudioSource, outputSampleRate: Double, maximumOutputFrames: UInt32, compactPool: Bool = false
    ) throws {
        var config = tdj_stream_config()
        config.output_rate = outputSampleRate
        config.forward_seconds = 2
        config.backward_seconds = 1
        config.max_output_frames = maximumOutputFrames
        config.reserved = compactPool ? TDJ_STREAM_COMPACT_POOL : 0
        let ownership = Unmanaged.passRetained(decoder)
        var status = Int32(TDJ_STREAM_INVALID.rawValue)
        let pointer = tdj_asset_open_decoder(
            UInt64(decoder.frames), decoder.rate, &config,
            { context, first, count, stereo in
                guard let context, let stereo else { return Int32(TDJ_STREAM_INVALID.rawValue) }
                do {
                    // The stream worker checks PCM before it marks a cache block ready.
                    try Unmanaged<DecodedAudioSource>.fromOpaque(context).takeUnretainedValue().read(
                        first: Int64(first), count: Int(count), into: stereo, validateSamples: false)
                    return Int32(TDJ_STREAM_READY.rawValue)
                } catch { return Int32(TDJ_STREAM_IO_ERROR.rawValue) }
            }, { context in if let context { Unmanaged<DecodedAudioSource>.fromOpaque(context).release() } },
            ownership.toOpaque(), &status)
        guard let pointer else {
            ownership.release()
            try PCMStreamingError.check(status)
            throw TransportError.allocation
        }
        self.init(streamPointer: pointer, frames: UInt64(decoder.frames), sampleRate: decoder.rate,
                  savedLoopPCMInput: decoder.savedLoopPCMInput) { rate, maximum, compact in
            try PCMAsset(
                decoder: decoder.duplicate(), outputSampleRate: rate, maximumOutputFrames: maximum, compactPool: compact)
        }
        liveVocalDecoder = { try decoder.duplicate() }
    }
}

// Prepare a short resident clip away from the audio callback.
extension PCMAsset {
    public static func preparePadClip(url: URL) async throws -> PCMAsset {
        let source = try await DecodedAudioSource.open(url: url, cleanup: {})
        guard (8000...96000).contains(source.rate), (1...2).contains(source.channels) else {
            throw PCMStreamingError.unsupported
        }
        let count = Int(min(source.frames, Int64(source.rate * 4)))
        guard count > 0 else { throw PCMStreamingError.invalid }
        var samples = [Float](repeating: 0, count: count * 2)
        var first = 0
        while first < count {
            try Task.checkCancellation()
            let chunk = min(count - first, 8192)
            try samples.withUnsafeMutableBufferPointer {
                try source.read(first: Int64(first), count: chunk, into: $0.baseAddress!.advanced(by: first * 2))
            }
            first += chunk
            await Task.yield()
        }
        return try PCMAsset(interleavedStereo: samples, sampleRate: source.rate)
    }
}


extension SampleTransport {
    public func feedPreview(
        url: URL, position: Double, generation: UInt64,
        opened: @Sendable (Int64, Int64) async -> Void
    ) async throws {
        let source = try await DecodedAudioSource.open(url: url, cleanup: {})
        guard (8000...192000).contains(source.rate), (1...2).contains(source.channels), source.frames > 0 else {
            throw PCMStreamingError.unsupported
        }
        let start = Int64(Double(source.frames - 1) * min(1, max(0, position)))
        var frame = start
        await opened(source.frames, start)
        var samples = [Float](repeating: 0, count: 2048 * 2)
        while frame < source.frames, previewGeneration == generation {
            try Task.checkCancellation()
            let count = Int(min(2048, source.frames - frame))
            try samples.withUnsafeMutableBufferPointer {
                try source.read(first: frame, count: count, into: $0.baseAddress!)
            }
            while previewGeneration == generation {
                try Task.checkCancellation()
                if pushPreview(samples, frames: count, sampleRate: source.rate, generation: generation) { break }
                try await Task.sleep(for: .milliseconds(12))
            }
            frame += Int64(count)
            await Task.yield()
        }
    }
}
