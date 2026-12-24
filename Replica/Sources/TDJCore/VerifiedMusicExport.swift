import AVFoundation
import Darwin
import Foundation

/**
 * Carries the full-file verification of one read-only Music export to its stream opening.
 */
public struct VerifiedMusicExport: Sendable {
    package struct RecordingMismatch: Error {
        package let checkedExport: VerifiedMusicExport
    }

    private let url: URL
    private let file: FileHandle
    private let stamp: FileStamp
    private let identity: AnalysisAudioIdentity

    private struct FileStamp: Equatable, Sendable {
        let device: dev_t
        let inode: ino_t
        let size: off_t
        let modifiedSeconds: Int
        let modifiedNanoseconds: Int
        let changedSeconds: Int
        let changedNanoseconds: Int

        init?(_ status: stat) {
            guard status.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), status.st_nlink == 1,
                status.st_uid == geteuid(), status.st_mode & 0o222 == 0
            else { return nil }
            device = status.st_dev
            inode = status.st_ino
            size = status.st_size
            modifiedSeconds = status.st_mtimespec.tv_sec
            modifiedNanoseconds = status.st_mtimespec.tv_nsec
            changedSeconds = status.st_ctimespec.tv_sec
            changedNanoseconds = status.st_ctimespec.tv_nsec
        }
    }

    static func analyse(
        url: URL, temporaryDirectory: URL, checkedExport: VerifiedMusicExport? = nil,
        savedWaveform: (String) throws -> AudioAnalysis? = { _ in nil },
        checkCancellation: @Sendable () throws -> Void
    ) throws -> (AudioAnalysis, VerifiedMusicExport?) {
        try checkCancellation()
        let source = url.standardizedFileURL
        if let checkedExport {
            let analysis = try AudioAnalyzer.waveformOnly(
                url: source, sourceFile: nil, verifiedExport: checkedExport, savedWaveform: savedWaveform,
                checkCancellation: checkCancellation)
            guard checkedExport.matches(analysis, at: source) else { throw TransportError.nativeSourceChanged }
            try checkedExport.checkUnchanged()
            return (analysis, checkedExport)
        }
        guard let (file, stamp) = openReadOnly(source, in: temporaryDirectory)
        else { return (try AudioAnalyzer.waveformOnly(url: url, checkCancellation: checkCancellation), nil) }
        let analysis = try AudioAnalyzer.waveformOnly(
            url: source, sourceFile: file, savedWaveform: savedWaveform, checkCancellation: checkCancellation)
        let verified = Self(url: source, file: file, stamp: stamp, identity: AnalysisAudioIdentity(analysis))
        try verified.checkUnchanged()
        return (analysis, verified)
    }

    /// Checks a private PCM export before the stream opens.
    static func verify(
        url: URL, temporaryDirectory: URL, checkCancellation: @Sendable () throws -> Void
    ) throws -> Self? {
        try checkCancellation()
        let source = url.standardizedFileURL
        guard source.pathExtension.lowercased() == "caf",
              let (file, stamp) = openReadOnly(source, in: temporaryDirectory),
              let audio = try? AVAudioFile(forReading: source, commonFormat: .pcmFormatFloat32, interleaved: false),
              audio.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatLinearPCM,
              audio.length > 0
        else { return nil }
        let hash = try AudioAnalyzer.sha256(handle: file, url: source, checkCancellation: checkCancellation)
        let identity = AnalysisAudioIdentity(
            sha256: hash, sampleRate: audio.processingFormat.sampleRate, frameCount: audio.length,
            channels: Int(audio.processingFormat.channelCount))
        let verified = Self(url: source, file: file, stamp: stamp, identity: identity)
        try verified.checkUnchanged()
        return verified
    }

    private static func openReadOnly(_ url: URL, in directory: URL) -> (FileHandle, FileStamp)? {
        guard url.isFileURL, directory.isFileURL,
              url.deletingLastPathComponent().path == directory.standardizedFileURL.path else { return nil }
        let parent = open(directory.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_DIRECTORY)
        guard parent >= 0 else { return nil }
        defer { close(parent) }
        let descriptor = openat(parent, url.lastPathComponent, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var status = stat()
        guard fstat(descriptor, &status) == 0, status.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
            status.st_nlink == 1, status.st_uid == geteuid(), fchmod(descriptor, mode_t(S_IRUSR)) == 0,
            fstat(descriptor, &status) == 0, let stamp = FileStamp(status),
            lstat(url.path, &status) == 0, FileStamp(status) == stamp
        else { return nil }
        return (file, stamp)
    }

    func matches(_ analysis: AudioAnalysis, at source: URL) -> Bool {
        url == source.standardizedFileURL && identity == AnalysisAudioIdentity(analysis)
    }

    func checkedDigest(for source: URL) throws -> String {
        guard url == source.standardizedFileURL else { throw TransportError.nativeSourceChanged }
        try checkUnchanged()
        return identity.sha256
    }

    func isUnchanged() -> Bool {
        var status = stat()
        return fstat(file.fileDescriptor, &status) == 0 && FileStamp(status) == stamp
            && lstat(url.path, &status) == 0 && FileStamp(status) == stamp
    }

    func checkUnchanged() throws {
        guard isUnchanged() else { throw TransportError.nativeSourceChanged }
    }
}
