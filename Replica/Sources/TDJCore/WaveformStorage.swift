import CryptoKit
import Foundation

package struct DamagedWaveformCache: LocalizedError {
    package var errorDescription: String? {
        CoreError.invalidWorkspace("Waveform data is damaged or does not match the track. Original audio was retained.")
            .localizedDescription
    }
}

/// Immutable per-track waveform payloads keep the library index small.
enum WaveformStorage {
    private static let magic = Data("TDJWFM01".utf8)
    private static let worker = AnalysisWorker()
    private static let hexDigits = Array("0123456789abcdef".utf8)

    static func filename(_ analysis: AudioAnalysis) -> String {
        let digest = SHA256.hash(data: Data(analysis.configurationID.utf8))
        var configuration = [UInt8]()
        configuration.reserveCapacity(SHA256.Digest.byteCount * 2)
        for byte in digest {
            configuration.append(hexDigits[Int(byte >> 4)])
            configuration.append(hexDigits[Int(byte & 0x0f)])
        }
        return analysis.contentSHA256 + "-" + String(decoding: configuration, as: UTF8.self) + ".tdjwave"
    }
    static func validReference(_ analysis: AudioAnalysis) -> Bool {
        analysis.waveformReference.map { $0 == filename(analysis) } ?? true
    }
    static func metadata(_ snapshot: LibrarySnapshot, directory: URL) throws -> LibrarySnapshot {
        var result = snapshot
        for index in result.tracks.indices {
            let analysis = result.tracks[index].analysis
            guard !analysis.waveform.isEmpty else { continue }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let name = filename(analysis)
            let url = directory.appendingPathComponent(name)
            if analysis.waveformReference == nil || !FileManager.default.fileExists(atPath: url.path) {
                try write(analysis, to: url)
            }
            var compact = analysis.replacingWaveform([])
            compact.waveformReference = name
            compact.cachedEnergyLevel = PerformerSuggestions.energyLevel(analysis)
            result.tracks[index].analysis = compact
        }
        return result
    }
    static func hydrate(_ track: Track, directory: URL, checkCancellation: () throws -> Void = {}) throws -> Track {
        try checkCancellation()
        guard track.analysis.waveform.isEmpty, let reference = track.analysis.waveformReference else { return track }
        guard track.id.count == 64, track.id.allSatisfy(\.isHexDigit), validReference(track.analysis) else {
            throw CoreError.invalidWorkspace("Invalid waveform reference. Original files were retained.")
        }
        var hydrated = track
        hydrated.analysis = track.analysis.replacingWaveform(
            try read(from: directory.appendingPathComponent(reference), analysis: track.analysis,
                     checkCancellation: checkCancellation))
        return hydrated
    }
    static func readAsync(_ track: Track, directory: URL) async throws -> Track {
        try await worker.run { check in
            try hydrate(track, directory: directory, checkCancellation: check)
        }
    }
    static func hydrateAsync(_ track: Track, directory: URL, preparedSource: URL? = nil) async throws -> Track {
        guard track.analysis.waveform.isEmpty, let reference = track.analysis.waveformReference else { return track }
        do {
            return try await readAsync(track, directory: directory)
        } catch is CancellationError { throw CancellationError() } catch {
            // A native registration can keep its library ID when the full analysis supplies the audio hash.
            let expected = track.analysis
            let validNativeID = track.nativePlaybackIdentity.map { $0.count == 64 && $0.allSatisfy(\.isHexDigit) } ?? false
            guard validReference(expected), track.id.count == 64, track.id.allSatisfy(\.isHexDigit),
                track.id == expected.contentSHA256 || validNativeID,
                track.mediaFilename == (track.mediaFilename as NSString).lastPathComponent, track.mediaFilename != ".",
                track.mediaFilename != "..", !track.mediaFilename.isEmpty
            else { throw error }
            let source = preparedSource ?? directory.deletingLastPathComponent().appendingPathComponent("Media", isDirectory: true)
                .appendingPathComponent(track.mediaFilename)
            let rebuilt = try await AnalysisWorker.shared.rebuildWaveform(url: source, matching: expected)
            guard AnalysisAudioIdentity(rebuilt) == AnalysisAudioIdentity(expected),
                rebuilt.configurationID == expected.configurationID, rebuilt.implementation == expected.implementation,
                rebuilt.waveformFramesPerBin == expected.waveformFramesPerBin
            else {
                throw CoreError.invalidWorkspace(
                    "The waveform cache cannot be rebuilt with this analysis version. Original audio and preparation were retained."
                )
            }
            return try await worker.run { check in
                try check()
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try write(rebuilt, to: directory.appendingPathComponent(reference))
                var result = track
                result.analysis = expected.replacingWaveform(rebuilt.waveform)
                return result
            }
        }
    }
    static func repairSavedCache(
        _ analysis: AudioAnalysis, directory: URL, checkWorkAllowed: @escaping @Sendable () throws -> Void
    ) async throws {
        let bin = Int64(analysis.waveformFramesPerBin)
        guard let reference = analysis.waveformReference, validReference(analysis),
              analysis.contentSHA256.count == 64, analysis.contentSHA256.allSatisfy(\.isHexDigit),
              analysis.waveformDecodedFrames == nil, analysis.frameCount > 0, bin > 0,
              analysis.waveform.count == 1 + (analysis.frameCount - 1) / bin
        else { throw DamagedWaveformCache() }
        let url = directory.appendingPathComponent(reference)
        try await worker.run { check in
            func permit() throws {
                try check()
                try checkWorkAllowed()
            }
            try permit()
            guard analysis.waveform.allSatisfy({ $0.minimum.isFinite && $0.maximum.isFinite && $0.rms.isFinite })
            else { throw DamagedWaveformCache() }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try write(analysis, to: url, checkWorkAllowed: permit)
        }
    }

    private static func write(
        _ analysis: AudioAnalysis, to url: URL, checkWorkAllowed: () throws -> Void = {}
    ) throws {
        var data = magic
        func append(_ value: UInt64) {
            var word = value.littleEndian
            withUnsafeBytes(of: &word) { data.append(contentsOf: $0) }
        }
        append(analysis.sampleRate.bitPattern)
        append(UInt64(analysis.frameCount))
        append(UInt64(analysis.waveformFramesPerBin))
        append(UInt64(analysis.waveform.count))
        var words: [UInt32] = []
        words.reserveCapacity(analysis.waveform.count * 3)
        for bin in analysis.waveform {
            words.append(bin.minimum.bitPattern.littleEndian)
            words.append(bin.maximum.bitPattern.littleEndian)
            words.append(bin.rms.bitPattern.littleEndian)
        }
        words.withUnsafeBytes { data.append(contentsOf: $0) }
        data.append(contentsOf: SHA256.hash(data: data))
        try checkWorkAllowed()
        try data.write(to: url, options: .atomic)
        AnalysisMeasurement.current?.count("waveformBytesWritten", Int64(data.count))
    }
    private static func read(
        from url: URL, analysis: AudioAnalysis, checkCancellation: () throws -> Void
    ) throws -> [WaveformBin] {
        let data: Data
        do { data = try Data(contentsOf: url) } catch {
            throw CoreError.invalidWorkspace("Cannot read waveform data for this track: \(error.localizedDescription)")
        }
        return try decode(data, analysis: analysis, checkCancellation: checkCancellation)
    }
    static func decode(
        _ data: Data, analysis: AudioAnalysis, checkCancellation: () throws -> Void = {}
    ) throws -> [WaveformBin] {
        try checkCancellation()
        guard data.count >= 72, data.prefix(8) == magic else { throw DamagedWaveformCache() }
        func word(_ offset: Int) -> UInt64 {
            data.withUnsafeBytes { UInt64(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt64.self)) }
        }
        let count = word(32)
        guard analysis.frameCount > 0, analysis.waveformFramesPerBin > 0, word(8) == analysis.sampleRate.bitPattern,
            word(16) == UInt64(analysis.frameCount), word(24) == UInt64(analysis.waveformFramesPerBin),
            count <= UInt64((Int.max - 72) / 12), data.count == 72 + Int(count) * 12,
            count
                == (UInt64(analysis.waveformDecodedFrames ?? analysis.frameCount)
                    + UInt64(analysis.waveformFramesPerBin) - 1) / UInt64(analysis.waveformFramesPerBin),
            data.suffix(32).elementsEqual(SHA256.hash(data: data.prefix(data.count - 32)))
        else { throw DamagedWaveformCache() }
        try checkCancellation()
        let binCount = Int(count)
        return try data.withUnsafeBytes { raw in
            try [WaveformBin](unsafeUninitializedCapacity: binCount) { bins, initializedCount in
                for index in 0..<binCount {
                    let offset = 40 + index * 12
                    func sample(_ delta: Int) -> Float {
                        Float(
                            bitPattern: UInt32(
                                littleEndian: raw.loadUnaligned(fromByteOffset: offset + delta, as: UInt32.self)))
                    }
                    let low = sample(0)
                    let high = sample(4)
                    let rms = sample(8)
                    guard low.isFinite, high.isFinite, rms.isFinite else {
                        initializedCount = index
                        throw DamagedWaveformCache()
                    }
                    bins.initializeElement(at: index, to: .init(minimum: low, maximum: high, rms: rms))
                }
                initializedCount = binCount
            }
        }
    }
}

extension WorkspaceStore {
    public var waveformDirectory: URL { root.appendingPathComponent("Waveforms", isDirectory: true) }
    public func hydrate(_ track: Track) throws -> Track {
        try WaveformStorage.hydrate(track, directory: waveformDirectory)
    }
    public func hydrateAsync(_ track: Track) async throws -> Track {
        try await WaveformStorage.hydrateAsync(track, directory: waveformDirectory)
    }
    package func readSavedWaveform(_ track: Track) async throws -> Track {
        try await WaveformStorage.readAsync(track, directory: waveformDirectory)
    }
    package func repairSavedWaveformCache(
        _ analysis: AudioAnalysis, checkWorkAllowed: @escaping @Sendable () throws -> Void
    ) async throws {
        try await WaveformStorage.repairSavedCache(
            analysis, directory: waveformDirectory, checkWorkAllowed: checkWorkAllowed)
    }
    package func waveformCacheIsDamaged(_ track: Track) async throws -> Bool {
        do {
            _ = try await WaveformStorage.readAsync(track, directory: waveformDirectory)
            return false
        } catch is DamagedWaveformCache {
            return true
        }
    }
    package func restoreNativeWaveform(_ track: Track, from source: URL) async throws {
        guard track.nativeLibraryOnly == true, track.analysis.waveformDecodedFrames == nil,
            CloudPreparationArchive.hasAudioIdentity(track) else { return }
        _ = try await WaveformStorage.hydrateAsync(track, directory: waveformDirectory, preparedSource: source)
    }
}
