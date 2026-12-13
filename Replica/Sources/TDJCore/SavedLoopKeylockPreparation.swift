import AudioToolbox
import CTDJTransport
import Foundation

enum SavedLoopPCMInput: Sendable {
    case native
    case nativeWave(URL)
    case referenceRateOnly
    case normalisedFile(URL, referenceRateCodecs: [AudioFormatID] = [])

    static func audioFile(_ url: URL) -> Self {
        switch url.pathExtension.lowercased() {
        case "wav": .nativeWave(url)
        case "aif", "aiff", "aifc", "caf", "caff": .normalisedFile(url, referenceRateCodecs: [kAudioFormatLinearPCM])
        case "mp3": .normalisedFile(url)
        case "m4a": .normalisedFile(url, referenceRateCodecs: [kAudioFormatMPEG4AAC, kAudioFormatAppleLossless])
        case "flac": .normalisedFile(url, referenceRateCodecs: [kAudioFormatFLAC])
        default: .referenceRateOnly
        }
    }
}

struct PreparedSavedLoopPCM: Sendable {
    enum Storage: Equatable, Sendable {
        case samples([Float])
        case packed([UInt8], format: UInt32)
    }

    let storage: Storage
    let frames: UInt32
}

struct SavedLoopKeylockPlan: Equatable, Sendable {
    private static let hop = UInt64(TDJ_KEYLOCK_CACHE_HOP)
    private static let overlap = UInt64(TDJ_KEYLOCK_CACHE_OVERLAP)
    private static let record = UInt64(TDJ_KEYLOCK_CACHE_RECORD)
    private static let capacity = UInt64(TDJ_SAVED_LOOP_CACHE_MAX_FRAMES)
    private static let postroll = Double(TDJ_KEYLOCK_CACHE_POSTROLL)

    let generation: UInt64
    let speed: Double
    private let sourceRate: Double
    private let cacheRate: Double
    private let nativeWave: URL?
    private let normalisedFile: URL?
    private let allowedCodecs: [AudioFormatID]
    let start: Double
    let end: Double
    let firstChunk: UInt64
    let frames: UInt64
    private let minimumFrames: UInt64
    private let wholeLoopFrames: UInt64
    private let loopPrefix: Bool
    private let packedFormat: UInt32
    private let fileFrames: UInt32?

    init?(state: DeckPlaybackSnapshot, asset: PCMAsset, padCue: Double? = nil) {
        guard state.keylock, !state.loopRolling, state.adaptiveMap == nil, state.grooveSync == nil,
            state.performanceRate == 1, !state.braking, !asset.hasStems,
            asset.frames < (1 << 50),
            (0.125...8).contains(state.speed)
        else { return nil }
        let rate = asset.sampleRate
        let normalisedFile: URL?
        var nativeWave: URL?
        var allowedCodecs: [AudioFormatID] = []
        switch asset.savedLoopPCMInput {
        case .native:
            normalisedFile = nil
        case .nativeWave(let url):
            nativeWave = url
            normalisedFile = nil
        case .referenceRateOnly:
            guard rate == 44100 else { return nil }
            normalisedFile = nil
        case .normalisedFile(let url, let referenceRateCodecs):
            if rate == 44100 { allowedCodecs = referenceRateCodecs }
            normalisedFile = rate != 44100 || !allowedCodecs.isEmpty ? url : nil
        }
        let stretch = Double(tdj_saved_loop_cache_rate(state.speed, normalisedFile == nil ? rate : 44100))
        guard (0.125...8).contains(stretch), rate != 44100 || stretch != 1 else { return nil }
        let start = padCue ?? state.loopStart
        let end = padCue == nil ? state.loopEnd : 0
        guard start >= 0, start < Double(asset.frames),
            padCue != nil || (state.loopEnabled && end - start >= 1 && end <= Double(asset.frames))
        else { return nil }
        let lead = tdj_prepared_hotcue_preroll(start, rate, state.speed, true)
        let cacheSpeed = (padCue == nil ? state.speed : Double(Float(state.speed))) * (rate / 44100)
        let cacheLead = lead / cacheSpeed
        let first = UInt64(padCue == nil ? cacheLead : cacheLead.rounded()) / Self.hop
        let requiredUntil = UInt64((max(start, end) / cacheSpeed).rounded(.up)) + 2
        let firstFrame = first * Self.hop
        guard requiredUntil > firstFrame else { return nil }
        let wholeLoop = requiredUntil - firstFrame
        let playableUntil = (Double(asset.frames) / (state.speed * (rate / 44100))).rounded(.up)
        let desired = UInt64(min(playableUntil, Double(requiredUntil)) + Self.postroll) - firstFrame
        var format: UInt32 = 0
        var capacity = Self.capacity
        if padCue == nil && stretch != 1 && wholeLoop > capacity {
            let packed24 = UInt64(tdj_keylock_cache_packed_capacity(3))
            let packed16 = UInt64(tdj_keylock_cache_packed_capacity(2))
            let compactFormat = UInt32(TDJ_KEYLOCK_CACHE_PACKED_12)
            let packed12 = UInt64(tdj_keylock_cache_packed_capacity(compactFormat))
            if desired <= packed24 {
                format = 3
                capacity = packed24
            } else if wholeLoop <= packed16 {
                format = 2
                capacity = packed16
            } else if wholeLoop <= packed12 {
                format = compactFormat
                capacity = packed12
            }
        }
        let prefix = padCue == nil && wholeLoop > capacity
        let openingUntil = UInt64((start / cacheSpeed + Self.postroll).rounded(.up)) + 2
        let minimum = (prefix ? openingUntil : requiredUntil) - firstFrame
        guard minimum <= capacity else { return nil }

        // Keep a full record between the cache fade and Loop Out.
        let maxChunks = (capacity - Self.overlap) / Self.hop - (prefix ? 1 : 0)
        let chunks = padCue == nil
            ? min(maxChunks, (max(minimum, desired) + Self.hop - 1) / Self.hop)
            : UInt64(TDJ_FREEZE_PAD_CACHE_CHUNKS)
        generation = state.generation
        speed = state.speed
        sourceRate = rate
        cacheRate = stretch
        self.nativeWave = nativeWave
        self.normalisedFile = normalisedFile
        self.allowedCodecs = allowedCodecs
        self.start = start
        self.end = end
        firstChunk = first
        frames = chunks * Self.hop + Self.overlap
        minimumFrames = minimum
        wholeLoopFrames = wholeLoop
        loopPrefix = prefix
        packedFormat = format
        fileFrames = prefix && stretch != 1
            ? UInt32(exactly: ((desired + Self.hop - 1) / Self.hop) * Self.hop + Self.overlap) : nil
    }

    func request(ticket: UInt64, usesFile: Bool = false) -> tdj_saved_loop_cache_request {
        .init(ticket: ticket, generation: generation, first_frame: firstChunk * Self.hop, speed: speed, loop_start: start,
              loop_end: end, source_rate: sourceRate, normalised_input: normalisedFile != nil,
              loop_prefix: loopPrefix && !usesFile)
    }

    func generate(asset: PCMAsset, check: () throws -> Void) throws -> PreparedSavedLoopPCM? {
        try withoutActuallyEscaping(check) { check in
            try withPCMSource(asset: asset, check: check) { frames, reader in
                try generateCache(sourceFrames: frames, reader: reader, check: check)
            }
        }
    }

    func publishFile(asset: PCMAsset, check: () throws -> Void, publish: (URL, UInt32) -> Bool) throws -> Bool {
        guard let fileFrames else { return false }
        return try withoutActuallyEscaping(check) { check in
            do {
                return try withPCMSource(asset: asset, check: check) { frames, reader in
                    try withPreparedFile(sourceFrames: frames, reader: reader, frames: UInt64(fileFrames),
                                         check: check, publish: publish)
                } ?? false
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try check()
                return false
            }
        }
    }

    private func withPCMSource<Result>(asset: PCMAsset, check: @escaping () throws -> Void,
                                       prepare: (UInt64, TransportPCMReader) throws -> Result?) throws -> Result? {
        try check()
        if let normalisedFile {
            let atReferenceRate = sourceRate == ReferenceSavedLoopPCMReader.rate
            do {
                let source = try ReferenceSavedLoopPCMReader(url: normalisedFile, sourceRate: sourceRate,
                                                             sourceFrames: asset.frames, allowedCodecs: allowedCodecs,
                                                             check: check)
                let cache = try prepare(source.frames, TransportPCMReader(read: source.read))
                if cache != nil || !atReferenceRate { return cache }
            } catch is PCMStreamingError where atReferenceRate {
                // The existing playback PCM has the same clock at this rate.
            }
            try check()
        }
        return try prepare(asset.frames, nativeReader(asset))
    }

    private func nativeReader(_ asset: PCMAsset) throws -> TransportPCMReader {
        let reader = try TransportPCMReader(asset)
        guard let nativeWave else { return reader }
        return reader.referenceWave(url: nativeWave, rate: sourceRate)
    }

    private func withPreparedFile(sourceFrames: UInt64, reader: TransportPCMReader, frames: UInt64,
                                  check: () throws -> Void, publish: (URL, UInt32) -> Bool) throws -> Bool? {
        let manager = FileManager.default
        let file = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".loop.partial")
        guard manager.createFile(atPath: file.path, contents: nil) else { return nil }
        defer { try? manager.removeItem(at: file) }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        guard let written = try writePreparedFile(handle, sourceFrames: sourceFrames, reader: reader,
                                                   frames: frames, check: check) else { return nil }
        try handle.close()
        try check()
        return publish(file, written)
    }

    private func writePreparedFile(_ handle: FileHandle, sourceFrames: UInt64, reader: TransportPCMReader,
                                   frames: UInt64, check: () throws -> Void) throws -> UInt32? {
        guard let worker = tdj_keylock_cache_create(sourceFrames, firstChunk, cacheRate) else { return nil }
        defer { tdj_keylock_cache_destroy(worker) }
        let context = Unmanaged.passRetained(reader)
        defer { context.release() }
        var pcm = [Float](repeating: 0, count: Int(Self.record * 2))
        var written: UInt64 = 0
        while written + Self.record <= frames {
            try check()
            let result = pcm.withUnsafeMutableBufferPointer {
                tdj_keylock_cache_step(worker, TransportPCMReader.copy, context.toOpaque(), $0.baseAddress!)
            }
            if result == TDJ_KEYLOCK_CACHE_END { break }
            if result == TDJ_KEYLOCK_CACHE_RETRY || result == TDJ_KEYLOCK_CACHE_INVALID { return nil }
            if result == TDJ_KEYLOCK_CACHE_READY {
                try pcm.withUnsafeBytes { try handle.write(contentsOf: Data($0.prefix(Int(Self.hop * 8)))) }
                written += Self.hop
            }
        }
        try check()
        guard written > 0, written + Self.overlap >= wholeLoopFrames else { return nil }
        try pcm.withUnsafeBytes { try handle.write(contentsOf: Data($0.suffix(Int(Self.overlap * 8)))) }
        return UInt32(written + Self.overlap)
    }

    private func generateCache(sourceFrames: UInt64, reader: TransportPCMReader,
                               check: () throws -> Void) throws -> PreparedSavedLoopPCM? {
        if cacheRate == 1 {
            return try generateUnity(sourceFrames: sourceFrames, reader: reader, check: check)
        }
        guard let worker = tdj_keylock_cache_create(sourceFrames, firstChunk, cacheRate) else { return nil }
        defer { tdj_keylock_cache_destroy(worker) }
        let context = Unmanaged.passRetained(reader)
        defer { context.release() }
        let format = packedFormat
        let recordBytes = tdj_keylock_cache_packed_size(UInt32(Self.record), format)
        var packed = [UInt8](repeating: 0, count: tdj_keylock_cache_packed_size(UInt32(frames), format))
        var pcm = [Float](repeating: 0, count: format == 0 ? Int(frames * 2) : 0)
        var filled: UInt64 = 0
        while filled + Self.record <= frames {
            try check()
            let result: tdj_keylock_cache_status
            if format != 0 {
                let bytes = tdj_keylock_cache_packed_size(UInt32(filled + Self.record), format)
                result = packed.withUnsafeMutableBufferPointer {
                    tdj_keylock_cache_step_packed(worker, TransportPCMReader.copy, context.toOpaque(),
                                                  $0.baseAddress! + (bytes - recordBytes), recordBytes, format)
                }
            } else {
                result = pcm.withUnsafeMutableBufferPointer {
                    tdj_keylock_cache_step(worker, TransportPCMReader.copy, context.toOpaque(),
                                           $0.baseAddress! + Int(filled * 2))
                }
            }
            if result == TDJ_KEYLOCK_CACHE_END { break }
            if result == TDJ_KEYLOCK_CACHE_RETRY || result == TDJ_KEYLOCK_CACHE_INVALID {
                try check()
                return nil
            }
            if result == TDJ_KEYLOCK_CACHE_READY { filled += Self.hop }
        }
        try check()
        let written = filled + Self.overlap
        guard filled > 0, written >= minimumFrames else { return nil }
        if format != 0 {
            let size = tdj_keylock_cache_packed_size(UInt32(written), format)
            packed.removeLast(packed.count - size)
            return .init(storage: .packed(packed, format: format), frames: UInt32(written))
        }
        return .init(storage: .samples(pcm), frames: UInt32(written))
    }

    private func generateUnity(sourceFrames: UInt64, reader: TransportPCMReader,
                               check: () throws -> Void) throws -> PreparedSavedLoopPCM? {
        let first = firstChunk * Self.hop
        guard first < sourceFrames else { return nil }
        let remaining = sourceFrames - first
        let written = min(frames, ((remaining + Self.hop + 1) / Self.hop) * Self.hop)
        guard written >= minimumFrames else { return nil }
        let available = min(written, remaining)
        var pcm = [Float](repeating: 0, count: Int(written * 2))
        for offset in stride(from: 0, to: Int(available), by: 2048) {
            try check()
            try pcm.withUnsafeMutableBufferPointer {
                try reader.read(first + UInt64(offset), min(2048, Int(available) - offset),
                                $0.baseAddress! + offset * 2)
            }
        }
        try check()
        return .init(storage: .samples(pcm), frames: UInt32(written))
    }
}

extension TransportPCMReader {
    func referenceWave(url: URL, rate: Double) -> TransportPCMReader {
        var packed24: Bool?
        return TransportPCMReader { [self] first, count, stereo in
            if packed24 == nil { packed24 = Self.isPacked24BitWave(url, rate: rate) }
            try read(first, count, stereo)
            guard packed24 == true else { return }
            // TDJ1 keeps the high 16 bits of each packed WAV sample.
            for index in 0..<(count * 2) {
                stereo[index] = (stereo[index] * 32768).rounded(.down) / 32768
            }
        }
    }

    private static func isPacked24BitWave(_ url: URL, rate: Double) -> Bool {
        var handle: AudioFileID?
        guard AudioFileOpenURL(url as CFURL, .readPermission, kAudioFileWAVEType, &handle) == noErr,
              let handle else { return false }
        defer { AudioFileClose(handle) }
        var fileType: AudioFileTypeID = 0
        var size = UInt32(MemoryLayout<AudioFileTypeID>.size)
        guard AudioFileGetProperty(handle, kAudioFilePropertyFileFormat, &size, &fileType) == noErr,
              fileType == kAudioFileWAVEType else { return false }
        var format = AudioStreamBasicDescription()
        size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard AudioFileGetProperty(handle, kAudioFilePropertyDataFormat, &size, &format) == noErr else { return false }
        let signedPacked = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked
        return format.mFormatID == kAudioFormatLinearPCM && format.mSampleRate == rate
            && format.mFormatFlags & signedPacked == signedPacked && format.mBitsPerChannel == 24
            && (1...2).contains(format.mChannelsPerFrame) && format.mBytesPerFrame == 3 * format.mChannelsPerFrame
    }
}
