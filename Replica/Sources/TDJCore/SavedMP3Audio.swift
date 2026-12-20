#if os(macOS)
import AudioToolbox
import AVFoundation
import Foundation

extension MusicLibraryAudio {
    package static func savedAACReadLimit(for source: URL, matching expected: AnalysisAudioIdentity?) -> Double? {
        guard source.isFileURL, source.pathExtension.lowercased() == "m4a",
            let expected, expected.sampleRate == 48_000, expected.channels == 2,
            (1...48_000 * 86_400).contains(expected.frameCount)
        else { return nil }
        // The reader uses 600 ticks per second. One extra tick keeps the final packet in the read.
        return (ceil(Double(expected.frameCount) * 600 / expected.sampleRate) + 1) / 600
    }

    public static func recoverSavedAACInterval(in decoded: URL, matching expected: AnalysisAudioIdentity) async throws -> Bool {
        try await recoverSavedInterval(in: decoded, matching: expected, mp3: false)
    }

    package static func recoverSavedMP3Interval(in decoded: URL, matching expected: AnalysisAudioIdentity) async throws -> Bool {
        try await recoverSavedInterval(in: decoded, matching: expected, mp3: true)
    }

    /// Use only a private decode. Keep the original on any identity mismatch.
    private static func recoverSavedInterval(
        in decoded: URL, matching expected: AnalysisAudioIdentity, mp3: Bool
    ) async throws -> Bool {
        try Task.checkCancellation()
        guard decoded.isFileURL, decoded.pathExtension.lowercased() == "caf",
            expected.sampleRate == 44_100 || expected.sampleRate == 48_000, expected.channels == 2,
            expected.frameCount > 0, expected.frameCount <= Int64(expected.sampleRate) * 86_400
        else { return false }
        let folder = decoded.deletingLastPathComponent()
        let candidate = folder.appendingPathComponent(UUID().uuidString + ".caf")
        let files = FileManager.default
        defer { try? files.removeItem(at: candidate) }
        let worker = AnalysisWorker.shared
        let written = try await worker.run { check in
            let input = try AVAudioFile(forReading: decoded)
            let extraFrames = input.length - expected.frameCount
            if mp3 {
                // Some Music exports end on a 4096-frame boundary. The decoder can finish
                // the last MP3 packet and include another 529 frames.
                let packetRemainder = input.length % 1152
                let packetTail = expected.frameCount.isMultiple(of: 4096)
                    && (1...4 * 1152).contains(extraFrames)
                    && (packetRemainder == 0 || packetRemainder == 529)
                guard extraFrames == -529 || (expected.sampleRate == 44_100 && (extraFrames == 529 || packetTail))
                    || SavedMP3Audio.endsBeforeSavedBlock(input.length, expected: expected)
                else { return false }
            } else if expected.sampleRate == 44_100 {
                guard extraFrames == 64 else { return false }
            } else {
                // A 48 kHz decode can include part of one extra AAC packet.
                guard (1...1024).contains(extraFrames) else { return false }
            }
            let available = try folder.resourceValues(forKeys: [.volumeAvailableCapacityKey])
            guard let free = available.volumeAvailableCapacity,
                Int64(free) > expected.frameCount * 8 + (5 << 30)
            else { return false }
            return try SavedMP3Audio.extract(
                decoded, start: 0, expected: expected, to: candidate, maximumTail: max(0, extraFrames),
                restoreSilentTail: mp3, check: check
            ) == .written
        }
        guard written, try await worker.audioIdentity(url: candidate) == expected else { return false }
        try Task.checkCancellation()
        _ = try files.replaceItemAt(decoded, withItemAt: candidate)
        return true
    }
}

/// Recover a saved Music preparation after the normal Mac decode failed its identity check.
public enum SavedMP3Audio {
    public static func recover(source: URL, destination: URL, matching expected: AnalysisAudioIdentity) async throws -> Bool {
        try Task.checkCancellation()
        let files = FileManager.default
        guard source.isFileURL, source.pathExtension.lowercased() == "mp3", destination.isFileURL,
            !files.fileExists(atPath: destination.path), expected.frameCount > 0,
            expected.sampleRate.isFinite, (8_000...384_000).contains(expected.sampleRate),
            (1...2).contains(expected.channels), expected.frameCount <= Int64(expected.sampleRate * 86_400)
        else { return false }
        let folder = destination.deletingLastPathComponent().appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: folder) }
        let packets = folder.appendingPathComponent("packets.mp3", isDirectory: false)
        let raw = folder.appendingPathComponent("raw.caf", isDirectory: false)
        let candidate = folder.appendingPathComponent("candidate.caf", isDirectory: false)
        let worker = AnalysisWorker.shared
        guard let range = try await worker.run({ check in
            try copyPackets(source, to: packets, matching: expected, check: check)
        }) else { return false }

        // Limit every read to the saved interval plus two packets for the decoder's final buffer.
        let seconds = Double(range.start + expected.frameCount + 2 * range.framesPerPacket) / expected.sampleRate
        let attempts = 3
        for attempt in 0..<attempts {
            try Task.checkCancellation()
            if attempt == 0 {
                try await MusicLibraryAudio.decodeMP3Packets(url: packets, destination: raw, maximumSeconds: seconds)
            } else {
                try await MusicLibraryAudio.decodeAsset(url: packets, destination: raw, maximumSeconds: seconds)
            }
            let result = try await worker.run { check in
                try extract(raw, start: range.start, expected: expected, to: candidate,
                            maximumTail: 4 * range.framesPerPacket, restoreSilentTail: attempt == attempts - 1,
                            check: check)
            }
            switch result {
            case .shortTail:
                try files.removeItem(at: raw)
            case .incompatible:
                return false
            case .written:
                guard try await worker.audioIdentity(url: candidate) == expected else { return false }
                try Task.checkCancellation()
                try files.moveItem(at: candidate, to: destination)
                return true
            }
        }
        return false
    }

    private static func packetFrameCount(_ file: AudioFileID, framesPerPacket: Int64) -> Int64? {
        var count: UInt64 = 0
        var size = UInt32(MemoryLayout.size(ofValue: count))
        guard AudioFileGetProperty(file, kAudioFilePropertyAudioDataPacketCount, &size, &count) == noErr,
            count > 0, count <= UInt64((Int64.max - 529) / framesPerPacket) else { return nil }
        return Int64(count) * framesPerPacket
    }

    private static func copyPackets(
        _ source: URL, to url: URL, matching expected: AnalysisAudioIdentity, check: @Sendable () throws -> Void
    ) throws -> (start: Int64, framesPerPacket: Int64)? {
        var handle: AudioFileID?
        guard AudioFileOpenURL(source as CFURL, .readPermission, kAudioFileMP3Type, &handle) == noErr,
            let handle else { return nil }
        defer { AudioFileClose(handle) }
        var offset: Int64 = 0
        var size = UInt32(MemoryLayout.size(ofValue: offset))
        guard AudioFileGetProperty(handle, kAudioFilePropertyDataOffset, &size, &offset) == noErr,
            offset >= 0 else { return nil }
        var format = AudioStreamBasicDescription()
        size = UInt32(MemoryLayout.size(ofValue: format))
        guard AudioFileGetProperty(handle, kAudioFilePropertyDataFormat, &size, &format) == noErr,
            format.mFormatID == kAudioFormatMPEGLayer3, format.mFramesPerPacket > 0,
            format.mSampleRate == expected.sampleRate, Int(format.mChannelsPerFrame) == expected.channels
        else { return nil }
        let framesPerPacket = Int64(format.mFramesPerPacket)
        guard let packetFrames = packetFrameCount(handle, framesPerPacket: framesPerPacket) else { return nil }
        let start: Int64
        var staleDuration: Int64?
        let extra = expected.frameCount - packetFrames
        if extra == 0 || extra == 529 || (extra == 512 && expected.sampleRate == 48_000) {
            start = 0
        } else {
            var table = AudioFilePacketTableInfo()
            size = UInt32(MemoryLayout.size(ofValue: table))
            let hasTable = AudioFileGetProperty(handle, kAudioFilePropertyPacketTableInfo, &size, &table) == noErr
            if hasTable, table.mNumberValidFrames > 0, (1...framesPerPacket).contains(Int64(table.mPrimingFrames)) {
                // Some Music exports skip the priming interval twice. The complete file must still match.
                start = 2 * Int64(table.mPrimingFrames)
                if abs(table.mNumberValidFrames - expected.frameCount) > 4 * framesPerPacket {
                    guard offset > 0 else { return nil }
                    staleDuration = table.mNumberValidFrames
                }
            } else if !hasTable, expected.sampleRate == 44_100, expected.channels == 2,
                      framesPerPacket == 1152, extra % framesPerPacket != 0,
                      (528...4 * framesPerPacket).contains(-extra) {
                // Some Music copies lose the packet table. Try the priming interval from the tagged copy.
                start = 528
            } else {
                // For whole packets, keep the original start and allow up to two extra packets.
                guard extra == -framesPerPacket || extra == -2 * framesPerPacket else { return nil }
                start = 0
            }
        }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let length = try input.seekToEnd()
        let available = try url.deletingLastPathComponent().resourceValues(forKeys: [.volumeAvailableCapacityKey])
        let pcmBytes = expected.frameCount * Int64(expected.channels) * 4
        guard length > UInt64(offset), let free = available.volumeAvailableCapacity,
            Double(free) > Double(length) + Double(2 * pcmBytes) + 5 * 1024 * 1024 * 1024
        else { return nil }
        try input.seek(toOffset: UInt64(offset))
        try Data().write(to: url, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: url)
        defer { try? output.close() }
        while try autoreleasepool(invoking: {
            try check()
            guard let data = try input.read(upToCount: 1_048_576), !data.isEmpty else { return false }
            try output.write(contentsOf: data)
            return true
        }) {}
        if let staleDuration {
            // A short tag and a longer stream can put the saved ending between the two estimates.
            try check()
            var stream: AudioFileID?
            guard AudioFileOpenURL(url as CFURL, .readPermission, kAudioFileMP3Type, &stream) == noErr,
                let stream else { return nil }
            defer { AudioFileClose(stream) }
            guard let frames = packetFrameCount(stream, framesPerPacket: framesPerPacket) else { return nil }
            let available = frames - start
            guard abs(available - expected.frameCount) <= 4 * framesPerPacket
                || (staleDuration < expected.frameCount && available > expected.frameCount) else { return nil }
        }
        return (start, framesPerPacket)
    }

    enum Extraction { case incompatible, shortTail, written }

    fileprivate static func endsBeforeSavedBlock(_ frames: Int64, expected: AnalysisAudioIdentity) -> Bool {
        expected.sampleRate == 44_100 && expected.channels == 2 && expected.frameCount.isMultiple(of: 4096)
            && frames.isMultiple(of: 1152) && expected.frameCount - frames == 256
    }

    static func extract(_ source: URL, start: Int64, expected: AnalysisAudioIdentity, to destination: URL,
                        maximumTail: Int64, restoreSilentTail: Bool = false,
                        check: @Sendable () throws -> Void) throws -> Extraction {
        let input = try AVAudioFile(forReading: source, commonFormat: .pcmFormatFloat32, interleaved: true)
        let format = input.processingFormat
        guard format.sampleRate == expected.sampleRate, Int(format.channelCount) == expected.channels,
            start >= 0, input.length > start, expected.frameCount > 0 else { return .incompatible }
        let available = input.length - start
        let missing = expected.frameCount - available
        guard available - expected.frameCount <= maximumTail else { return .incompatible }
        // Check 529 frames of silence before either partial ending.
        let partialTail = (missing == 17 && start == 1056 && expected.sampleRate == 44_100
            && input.length % 1152 == 512) || (start == 0 && endsBeforeSavedBlock(available, expected: expected))
        let silence = partialTail ? 529 : missing
        if missing > 0 {
            guard partialTail || missing == 529 || (missing == 512 && start == 0 && expected.sampleRate == 48_000)
            else { return .incompatible }
            guard restoreSilentTail else { return .shortTail }
            guard available >= silence else { return .incompatible }
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32768)
        else { return .incompatible }
        // Some saved preparations include the decoder's silent tail. Verify the preceding interval first.
        if missing > 0 {
            try check()
            input.framePosition = input.length - silence
            try input.read(into: buffer, frameCount: AVAudioFrameCount(silence))
            guard buffer.frameLength == silence, let samples = buffer.floatChannelData?[0],
                UnsafeBufferPointer(start: samples, count: Int(silence) * expected.channels).allSatisfy({ $0 == 0 })
            else { return .incompatible }
        }
        try check()
        input.framePosition = start
        let output = try AVAudioFile(forWriting: destination, settings: format.settings,
                                     commonFormat: .pcmFormatFloat32, interleaved: true)
        var remaining = min(available, expected.frameCount)
        while remaining > 0 {
            try check()
            let count = AVAudioFrameCount(min(Int64(buffer.frameCapacity), remaining))
            try input.read(into: buffer, frameCount: count)
            // The first read after a seek can stop at an internal packet boundary.
            let received = buffer.frameLength
            guard received > 0, received <= count else { return .incompatible }
            try output.write(from: buffer)
            remaining -= Int64(received)
        }
        if missing > 0 {
            // Only the complete saved file hash can authorise this private candidate.
            try check()
            buffer.frameLength = AVAudioFrameCount(missing)
            guard let samples = buffer.floatChannelData?[0] else { return .incompatible }
            samples.update(repeating: 0, count: Int(missing) * expected.channels)
            try output.write(from: buffer)
        }
        return .written
    }
}
#endif
