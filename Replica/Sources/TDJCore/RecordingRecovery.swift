import AudioToolbox
import Foundation

extension SetRecorder {
    package static let recoveredRecordingSuffix = "-recovered"
    private static let interruptedSuffix = ".incomplete.aiff"

    static func interruptedRecordingURLs(in files: [URL]) -> [URL] {
        let names = Set(files.map(\.lastPathComponent))
        return files.filter { url in
            guard url.lastPathComponent.hasSuffix(interruptedSuffix),
                !names.contains(recoveryDestination(for: url).lastPathComponent),
                let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            else { return false }
            return values.isRegularFile == true && values.isSymbolicLink != true && (values.fileSize ?? 0) > 54
        }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private static func recoveryDestination(for source: URL) -> URL {
        let name = source.lastPathComponent.dropLast(interruptedSuffix.count)
        return source.deletingLastPathComponent().appendingPathComponent(name + recoveredRecordingSuffix + ".aiff")
    }

    /// Rebuild a playable header around the complete PCM frames already on disk.
    package static func recoverInterruptedRecording(_ source: URL, check: () throws -> Void = {}) throws -> URL? {
        try check()
        guard source.lastPathComponent.hasSuffix(interruptedSuffix) else { return nil }
        let destination = recoveryDestination(for: source)
        let manager = FileManager.default
        guard !manager.fileExists(atPath: destination.path), let payload = InterruptedRecordingPayload(source) else {
            return nil
        }

        let staging = source.deletingLastPathComponent().appendingPathComponent(".recording-recovery-\(UUID()).aiff")
        defer { try? manager.removeItem(at: staging) }
        try payload.copy(to: staging, from: source, check: check)
        if let creationDate = try? source.resourceValues(forKeys: [.creationDateKey]).creationDate {
            try? manager.setAttributes([.creationDate: creationDate], ofItemAtPath: staging.path)
        }
        try check()
        try manager.moveItem(at: staging, to: destination)
        return destination
    }
}

private struct InterruptedRecordingPayload {
    var format = AudioStreamBasicDescription()
    var offset: Int64 = 0
    let byteCount: Int64

    init?(_ source: URL) {
        guard let values = try? source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
            values.isRegularFile == true, values.isSymbolicLink != true, let size = values.fileSize
        else { return nil }
        var reader: AudioFileID?
        guard AudioFileOpenURL(source as CFURL, .readPermission, kAudioFileAIFFType, &reader) == noErr, let reader
        else { return nil }
        defer { AudioFileClose(reader) }

        var type: AudioFileTypeID = 0
        var typeSize = UInt32(MemoryLayout.size(ofValue: type))
        var formatSize = UInt32(MemoryLayout.size(ofValue: format))
        var offsetSize = UInt32(MemoryLayout.size(ofValue: offset))
        var declared: UInt64 = 0
        var declaredSize = UInt32(MemoryLayout.size(ofValue: declared))
        guard AudioFileGetProperty(reader, kAudioFilePropertyFileFormat, &typeSize, &type) == noErr,
            type == kAudioFileAIFFType,
            AudioFileGetProperty(reader, kAudioFilePropertyDataFormat, &formatSize, &format) == noErr,
            AudioFileGetProperty(reader, kAudioFilePropertyDataOffset, &offsetSize, &offset) == noErr,
            AudioFileGetProperty(reader, kAudioFilePropertyAudioDataByteCount, &declaredSize, &declared) == noErr
        else { return nil }
        let flags = kAudioFormatFlagIsBigEndian | kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked
        guard format.mFormatID == kAudioFormatLinearPCM, format.mFormatFlags & flags == flags,
            format.mChannelsPerFrame == 2, format.mBitsPerChannel == 24, format.mBytesPerFrame == 6,
            format.mFramesPerPacket == 1, format.mSampleRate.isFinite, format.mSampleRate > 0,
            offset > 0, offset < size
        else { return nil }
        let available = Int64(size) - offset
        guard available <= Int64(UInt32.max) - 4096 else { return nil }
        // Core Audio can leave the frame and sound chunk lengths at zero until close.
        let bytes = declared == 0 ? available : Int64(min(declared, UInt64(available)))
        byteCount = bytes - bytes % 6
        guard byteCount > 0 else { return nil }
    }

    func copy(to staging: URL, from source: URL, check: () throws -> Void) throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        try input.seek(toOffset: UInt64(offset))
        var output: AudioFileID?
        var description = format
        try requireSuccess(AudioFileCreateWithURL(staging as CFURL, kAudioFileAIFFType, &description, [], &output))
        guard let writer = output else { throw CocoaError(.fileWriteUnknown) }
        defer { if let output { AudioFileClose(output) } }
        var position: Int64 = 0
        while position < byteCount {
            try check()
            let count = Int(min(96 * 1024, byteCount - position))
            guard let bytes = try input.read(upToCount: count), bytes.count == count else {
                throw CocoaError(.fileReadCorruptFile)
            }
            var written = UInt32(count)
            try bytes.withUnsafeBytes { data in
                try requireSuccess(AudioFileWriteBytes(writer, false, position, &written, data.baseAddress!))
            }
            guard written == count else { throw CocoaError(.fileWriteOutOfSpace) }
            position += Int64(written)
        }
        output = nil
        try requireSuccess(AudioFileClose(writer))
    }

    private func requireSuccess(_ status: OSStatus) throws {
        guard status == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}
