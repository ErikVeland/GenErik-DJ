#if os(macOS)
import AudioToolbox
import AVFoundation
import Darwin
import Foundation
import Testing
@testable import TDJCore

private func writePCM(to url: URL, frames: Int, at first: Int, rate: Double = 44_100, silentFrom: Int? = nil) throws {
    let format = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate,
                                           channels: 2, interleaved: true))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)))
    buffer.frameLength = buffer.frameCapacity
    let samples = try #require(buffer.floatChannelData?[0])
    for i in 0..<(frames * 2) {
        samples[i] = Float((2 * first + i) % 1009) / 1024
    }
    if let silentFrom {
        for i in (silentFrom * 2)..<(frames * 2) { samples[i] = 0 }
    }
    let file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: true)
    try file.write(from: buffer)
}

@Test func savedAACRequiresTheExactIntervalAndHash() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let saved = folder.appendingPathComponent("saved.caf")
    try writePCM(to: saved, frames: 70_001, at: 0)
    let expected = try await AnalysisWorker.shared.audioIdentity(url: saved)
    for (extra, offset) in [(63, 0), (65, 0), (64, 1), (64, 0)] {
        let decoded = folder.appendingPathComponent(UUID().uuidString + ".caf")
        try writePCM(to: decoded, frames: 70_001 + extra, at: offset)
        let original = try await AnalysisWorker.shared.audioIdentity(url: decoded)
        let recovered = try await MusicLibraryAudio.recoverSavedAACInterval(in: decoded, matching: expected)
        let shouldMatch = extra == 64 && offset == 0
        #expect(recovered == shouldMatch)
        let actual = try await AnalysisWorker.shared.audioIdentity(url: decoded)
        #expect(actual == (shouldMatch ? expected : original))
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 5)
}

@Test func savedAACLeavesOneTickAfterTheLastKnownFrame() {
    func limit(_ frames: Int64, rate: Double = 48_000, channels: Int = 2, name: String = "source.m4a") -> Double? {
        let expected = AnalysisAudioIdentity(
            sha256: String(repeating: "0", count: 64), sampleRate: rate, frameCount: frames, channels: channels)
        return MusicLibraryAudio.savedAACReadLimit(for: URL(fileURLWithPath: name), matching: expected)
    }
    #expect(limit(48_000) == 601.0 / 600)
    #expect(limit(48_001) == 602.0 / 600)
    #expect(limit(0) == nil)
    #expect(limit(48_000, rate: 44_100) == nil)
    #expect(limit(48_000, channels: 1) == nil)
    #expect(limit(48_000, name: "source.mp3") == nil)
    #expect(MusicLibraryAudio.savedAACReadLimit(for: URL(fileURLWithPath: "source.m4a"), matching: nil) == nil)
}

@Test func savedAACBoundsTheExtraPacketAt48kHz() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let saved = folder.appendingPathComponent("saved.caf")
    try writePCM(to: saved, frames: 70_001, at: 0, rate: 48_000)
    let expected = try await AnalysisWorker.shared.audioIdentity(url: saved)
    for (extra, offset) in [(-1, 0), (0, 0), (480, 0), (688, 0), (688, 1), (1024, 0), (1025, 0)] {
        let decoded = folder.appendingPathComponent(UUID().uuidString + ".caf")
        try writePCM(to: decoded, frames: 70_001 + extra, at: offset, rate: 48_000)
        let original = try await AnalysisWorker.shared.audioIdentity(url: decoded)
        let recovered = try await MusicLibraryAudio.recoverSavedAACInterval(in: decoded, matching: expected)
        let shouldMatch = (1...1024).contains(extra) && offset == 0
        #expect(recovered == shouldMatch)
        #expect(try await AnalysisWorker.shared.audioIdentity(url: decoded) == (shouldMatch ? expected : original))
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 8)
}

@Test(arguments: [44_100.0, 48_000.0])
func savedMP3RestoresOnlyAnExactSilentTailOnTheTaggedDecode(rate: Double) async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let saved = folder.appendingPathComponent("saved.caf")
    try writePCM(to: saved, frames: 70_001, at: 0, rate: rate, silentFrom: 70_001 - 1058)
    let expected = try await AnalysisWorker.shared.audioIdentity(url: saved)
    for (missing, offset, silent) in [(528, 0, 530), (530, 0, 528), (529, 1, 529), (529, 0, 528), (529, 0, 529)] {
        let decoded = folder.appendingPathComponent(UUID().uuidString + ".caf")
        let count = 70_001 - missing
        try writePCM(to: decoded, frames: count, at: offset, rate: rate, silentFrom: count - silent)
        let original = try await AnalysisWorker.shared.audioIdentity(url: decoded)
        let recovered = try await MusicLibraryAudio.recoverSavedMP3Interval(in: decoded, matching: expected)
        let shouldMatch = missing == 529 && offset == 0 && silent == 529
        #expect(recovered == shouldMatch)
        #expect(try await AnalysisWorker.shared.audioIdentity(url: decoded) == (shouldMatch ? expected : original))
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 6)
}

@Test(arguments: [44_100.0, 48_000.0])
func savedMP3TrimsOnlyTheExactExtraEndingAt44100Hz(rate: Double) async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let saved = folder.appendingPathComponent("saved.caf")
    try writePCM(to: saved, frames: 70_001, at: 0, rate: rate)
    let expected = try await AnalysisWorker.shared.audioIdentity(url: saved)
    for (extra, offset) in [(528, 0), (530, 0), (529, 1), (529, 0)] {
        let decoded = folder.appendingPathComponent(UUID().uuidString + ".caf")
        try writePCM(to: decoded, frames: 70_001 + extra, at: offset, rate: rate)
        let original = try await AnalysisWorker.shared.audioIdentity(url: decoded)
        let recovered = try await MusicLibraryAudio.recoverSavedMP3Interval(in: decoded, matching: expected)
        let shouldMatch = rate == 44_100 && extra == 529 && offset == 0
        #expect(recovered == shouldMatch)
        #expect(try await AnalysisWorker.shared.audioIdentity(url: decoded) == (shouldMatch ? expected : original))
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 5)
}

@Test(arguments: [44_100.0, 48_000.0])
func savedMP3ChecksPacketEndingsForBlockAlignedMusicExports(rate: Double) async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let cases: [(frames: Int, extra: Int, offset: Int, matches: Bool)] = [
        (90_112, 273, 0, true),
        (77_824, 512, 0, true), (65_536, 2432, 0, true), (65_536, 2961, 0, true),
        (77_824, 512, 1, false), (77_824, 511, 0, false), (65_536, 2962, 0, false),
        (77_825, 511, 0, false), (77_824, 512 + 4 * 1152, 0, false)
    ]
    for test in cases {
        let saved = folder.appendingPathComponent(UUID().uuidString + ".caf")
        let decoded = folder.appendingPathComponent(UUID().uuidString + ".caf")
        try writePCM(to: saved, frames: test.frames, at: 0, rate: rate)
        try writePCM(to: decoded, frames: test.frames + test.extra, at: test.offset, rate: rate)
        let expected = try await AnalysisWorker.shared.audioIdentity(url: saved)
        let original = try await AnalysisWorker.shared.audioIdentity(url: decoded)
        let recovered = try await MusicLibraryAudio.recoverSavedMP3Interval(in: decoded, matching: expected)
        let shouldMatch = rate == 44_100 && test.matches
        #expect(recovered == shouldMatch)
        #expect(try await AnalysisWorker.shared.audioIdentity(url: decoded) == (shouldMatch ? expected : original))
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2 * cases.count)
}

@Test(arguments: [44_100.0, 48_000.0])
func savedMP3RequiresSilenceBeforeAShortPacketBoundary(rate: Double) async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let frames = 90_112
    for (missing, silent, offset) in [(255, 529, 0), (257, 529, 0), (256, 528, 0), (256, 529, 1), (256, 529, 0)] {
        let saved = folder.appendingPathComponent(UUID().uuidString + ".caf")
        let decoded = folder.appendingPathComponent(UUID().uuidString + ".caf")
        let end = frames - missing
        try writePCM(to: saved, frames: frames, at: 0, rate: rate, silentFrom: end - silent)
        try writePCM(to: decoded, frames: end, at: offset, rate: rate, silentFrom: end - silent)
        let expected = try await AnalysisWorker.shared.audioIdentity(url: saved)
        let original = try await AnalysisWorker.shared.audioIdentity(url: decoded)
        let recovered = try await MusicLibraryAudio.recoverSavedMP3Interval(in: decoded, matching: expected)
        let shouldMatch = rate == 44_100 && missing == 256 && silent == 529 && offset == 0
        #expect(recovered == shouldMatch)
        #expect(try await AnalysisWorker.shared.audioIdentity(url: decoded) == (shouldMatch ? expected : original))
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 10)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_SAVED_AAC_FIXTURE"] != nil))
func savedAACMatchesTheCompleteLocalRecording() async throws {
    struct Inventory: Decodable {
        struct Item: Decodable { let expected: Track }
        let items: [Item]
    }
    let path = try #require(ProcessInfo.processInfo.environment["TDJ_SAVED_AAC_FIXTURE"])
    let folder = URL(fileURLWithPath: path, isDirectory: true)
    let data = try Data(contentsOf: folder.appendingPathComponent("manifest.json"))
    let inventory = try JSONDecoder().decode(Inventory.self, from: data)
    let item = try #require(inventory.items.first)
    let expected = AnalysisAudioIdentity(item.expected.analysis)
    let source = folder.appendingPathComponent("decoded.caf")
    let copy = folder.appendingPathComponent(UUID().uuidString + ".caf")
    try #require(clonefile(source.path, copy.path, 0) == 0)
    defer { try? FileManager.default.removeItem(at: copy) }
    let before = try await AnalysisWorker.shared.audioIdentity(url: copy)
    try #require(before.frameCount == expected.frameCount + 64 && before.sha256 != expected.sha256)
    try #require(try await MusicLibraryAudio.recoverSavedAACInterval(in: copy, matching: expected))
    #expect(try await AnalysisWorker.shared.audioIdentity(url: copy) == expected)
    #expect(try AVAudioFile(forReading: source).length == before.frameCount)
}

@Test func savedMP3ExtractionRetainsTheExactStereoRange() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let raw = folder.appendingPathComponent("raw.caf")
    let expected = folder.appendingPathComponent("expected.caf")
    let output = folder.appendingPathComponent("output.caf")
    try writePCM(to: expected, frames: 70_001, at: 1056)
    try writePCM(to: raw, frames: 70_001 + 1056 + 529, at: 0)
    let identity = try await AnalysisWorker.shared.audioIdentity(url: expected)
    let result = try SavedMP3Audio.extract(raw, start: 1056, expected: identity, to: output,
                                           maximumTail: 4608, check: {})
    #expect(result == .written)
    #expect(try await AnalysisWorker.shared.audioIdentity(url: output) == identity)
    let another = folder.appendingPathComponent("other.caf")
    let short = try SavedMP3Audio.extract(raw, start: 1056 + 529 * 2, expected: identity, to: another,
                                           maximumTail: 4608, check: {})
    #expect(short == .shortTail)
    let missing = try SavedMP3Audio.extract(raw, start: 1056 + 530, expected: identity, to: another,
                                           maximumTail: 4608, check: {})
    #expect(missing == .incompatible)
    #expect(throws: CancellationError.self) {
        try SavedMP3Audio.extract(raw, start: 1056, expected: identity, to: another,
                                      maximumTail: 4608, check: { throw CancellationError() })
    }
    #expect(!FileManager.default.fileExists(atPath: another.path))
    let whole = try await AnalysisWorker.shared.audioIdentity(url: raw)
    let fromStart = try SavedMP3Audio.extract(raw, start: 0, expected: whole, to: another,
                                           maximumTail: 4608, check: {})
    #expect(fromStart == .written)
    #expect(try await AnalysisWorker.shared.audioIdentity(url: another) == whole)
    let occupied = try await SavedMP3Audio.recover(source: folder.appendingPathComponent("missing.mp3"),
                                                   destination: output, matching: identity)
    #expect(!occupied)
    #expect(try await AnalysisWorker.shared.audioIdentity(url: output) == identity)
}

@Test func savedMP3RetriesOnlyTheObserved48kHzShortRead() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let output = folder.appendingPathComponent("output.caf")
    for rate in [44_100.0, 48_000.0] {
        let raw = folder.appendingPathComponent("input-\(Int(rate)).caf")
        try writePCM(to: raw, frames: 4608, at: 0, rate: rate)
        for (start, missing) in [(0, 511), (0, 512), (0, 513), (1152, 512)] {
            let identity = AnalysisAudioIdentity(sha256: "", sampleRate: rate,
                frameCount: Int64(4608 - start + missing), channels: 2)
            let result = try SavedMP3Audio.extract(raw, start: Int64(start), expected: identity, to: output,
                                                   maximumTail: 4608, check: {})
            let retry = rate == 48_000 && start == 0 && missing == 512
            #expect(result == (retry ? .shortTail : .incompatible))
            #expect(!FileManager.default.fileExists(atPath: output.path))
        }
    }
}

@Test func savedMP3DistinguishesAPartialSilentTailFromMissingAudio() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let output = folder.appendingPathComponent("output.caf")
    let raw = folder.appendingPathComponent("raw.caf")
    let reference = folder.appendingPathComponent("reference.caf")
    let start = 1056
    let end = 60 * 1152 + 512
    let length = end - start + 17
    try writePCM(to: reference, frames: length, at: start, silentFrom: end - start - 529)
    let identity = try await AnalysisWorker.shared.audioIdentity(url: reference)
    try writePCM(to: raw, frames: end, at: 0, silentFrom: end - 529)
    for offset in [start - 1, start, start + 1] {
        let result = try SavedMP3Audio.extract(raw, start: Int64(offset), expected: identity,
                                               to: output, maximumTail: 4608, check: {})
        #expect(result == (offset == start ? .shortTail : .incompatible))
    }
    let active = folder.appendingPathComponent("active.caf")
    try writePCM(to: active, frames: end, at: 0, silentFrom: end - 528)
    let refused = try SavedMP3Audio.extract(active, start: Int64(start), expected: identity, to: output,
                                           maximumTail: 4608, restoreSilentTail: true, check: {})
    #expect(refused == .incompatible)
    #expect(!FileManager.default.fileExists(atPath: output.path))
    let result = try SavedMP3Audio.extract(raw, start: Int64(start), expected: identity, to: output,
                                          maximumTail: 4608, restoreSilentTail: true, check: {})
    try #require(result == .written)
    #expect(try await AnalysisWorker.shared.audioIdentity(url: output) == identity)
}

@Test func savedMP3OnlyRestoresAVerifiedSilentEnding() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    for (rate, missing) in [(44_100.0, 529), (48_000.0, 512)] {
        let raw = folder.appendingPathComponent("short-\(missing).caf")
        let active = folder.appendingPathComponent("active-\(missing).caf")
        let full = folder.appendingPathComponent("full-\(missing).caf")
        let output = folder.appendingPathComponent("candidate-\(missing).caf")
        let end = 70_001
        try writePCM(to: raw, frames: end, at: 0, rate: rate, silentFrom: end - missing)
        try writePCM(to: active, frames: end, at: 0, rate: rate, silentFrom: end - missing + 1)
        try writePCM(to: full, frames: end + missing, at: 0, rate: rate, silentFrom: end - missing)
        let identity = try await AnalysisWorker.shared.audioIdentity(url: full)
        let refused = try SavedMP3Audio.extract(active, start: 0, expected: identity, to: output,
                                                maximumTail: 4608, restoreSilentTail: true, check: {})
        #expect(refused == .incompatible)
        #expect(!FileManager.default.fileExists(atPath: output.path))
        let result = try SavedMP3Audio.extract(raw, start: 0, expected: identity, to: output,
                                               maximumTail: 4608, restoreSilentTail: true, check: {})
        try #require(result == .written)
        #expect(try await AnalysisWorker.shared.audioIdentity(url: output) == identity)
    }
}

@Test func savedMP3RecountsPacketsWhenTheDurationTagIncludesAnOldEnding() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let input = folder.appendingPathComponent("source.caf")
    try writePCM(to: input, frames: 88_200, at: 0)
    let export = try RecordingExport.run(
        source: input, format: .mp3, metadata: .init(fields: [:], tracklist: "Test", artwork: Data([1])),
        directory: folder)
    let data = try Data(contentsOf: export.audio)
    var handle: AudioFileID?
    try #require(AudioFileOpenURL(export.audio as CFURL, .readPermission, kAudioFileMP3Type, &handle) == noErr)
    let file = try #require(handle)
    defer { AudioFileClose(file) }
    var offset: Int64 = 0
    var size = UInt32(MemoryLayout.size(ofValue: offset))
    try #require(AudioFileGetProperty(file, kAudioFilePropertyDataOffset, &size, &offset) == noErr)
    // Retain 70 whole packets of the 320 kbps export. Leave its original length in the header.
    var end = Int(offset)
    for _ in 0..<70 {
        try #require(end + 2 < data.count)
        let padding = Int((data[end + 2] >> 1) & 1)
        end += 144 * 320_000 / 44_100 + padding
    }
    try #require(end < data.count)
    let shortened = folder.appendingPathComponent("shortened.mp3")
    let packets = folder.appendingPathComponent("stream.mp3")
    try data.prefix(end).write(to: shortened)
    try data[Int(offset)..<end].write(to: packets)
    let raw = folder.appendingPathComponent("raw.caf")
    try await MusicLibraryAudio.decodeMP3Packets(url: packets, destination: raw)
    let reference = folder.appendingPathComponent("reference.caf")
    let range = AnalysisAudioIdentity(sha256: "", sampleRate: 44_100, frameCount: 68 * 1152, channels: 2)
    let extracted = try SavedMP3Audio.extract(raw, start: 1152, expected: range, to: reference,
                                              maximumTail: 4 * 1152, check: {})
    try #require(extracted == .written)
    let expected = try await AnalysisWorker.shared.audioIdentity(url: reference)
    let output = folder.appendingPathComponent("recovered.caf")
    let matched = try await SavedMP3Audio.recover(source: shortened, destination: output, matching: expected)
    try #require(matched)
    #expect(try await AnalysisWorker.shared.audioIdentity(url: output) == expected)

    let untagged = folder.appendingPathComponent("untagged.caf")
    try FileManager.default.removeItem(at: output)
    let intervals = [
        (extra: 1152, start: 0, matches: true), (2304, 0, true), (3456, 0, false),
        (1608, 528, true), (4470, 528, true), (1608, 527, false), (4609, 528, false)
    ]
    for (extra, start, matches) in intervals {
        let shorter = AnalysisAudioIdentity(sha256: "", sampleRate: 44_100,
                                             frameCount: Int64(70 * 1152 - extra), channels: 2)
        let result = try SavedMP3Audio.extract(raw, start: Int64(start), expected: shorter, to: untagged,
                                               maximumTail: 4608, check: {})
        try #require(result == .written)
        let original = try await AnalysisWorker.shared.audioIdentity(url: untagged)
        try FileManager.default.removeItem(at: untagged)
        let recovered = try await SavedMP3Audio.recover(source: packets, destination: output, matching: original)
        #expect(recovered == matches)
        if recovered {
            #expect(try await AnalysisWorker.shared.audioIdentity(url: output) == original)
            try FileManager.default.removeItem(at: output)
        } else {
            #expect(!FileManager.default.fileExists(atPath: output.path))
        }
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_MP3_RECOVERY_REPLAY"] != nil))
func savedMP3MatchesOnlyCompleteSavedIdentities() async throws {
    struct Candidate: Decodable {
        let id: String
        let file: String
        let hash: String
        let rate: Double
        let frames: Int64
        let channels: Int
    }
    let path = try #require(ProcessInfo.processInfo.environment["TDJ_MP3_RECOVERY_REPLAY"])
    let sources = try JSONDecoder().decode([Candidate].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    try #require(!sources.isEmpty)
    let files = FileManager.default
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try files.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: folder) }
    let output = folder.appendingPathComponent("verified.caf")
    for (index, item) in sources.enumerated() {
        let url = URL(fileURLWithPath: item.file)
        let identity = AnalysisAudioIdentity(sha256: item.hash, sampleRate: item.rate,
                                             frameCount: item.frames, channels: item.channels)
        if index == 0 {
            let other = AnalysisAudioIdentity(sha256: String(repeating: "0", count: 64), sampleRate: item.rate,
                                              frameCount: item.frames, channels: item.channels)
            #expect(try await !SavedMP3Audio.recover(source: url, destination: output, matching: other))
            #expect(try files.contentsOfDirectory(atPath: folder.path).isEmpty)
        }
        let matched = try await SavedMP3Audio.recover(source: url, destination: output, matching: identity)
        print("MP3 match=\(matched) id=\(item.id) frames=\(item.frames)")
        #expect(matched)
        if matched {
            #expect(try await AnalysisWorker.shared.audioIdentity(url: output) == identity)
            try files.removeItem(at: output)
        }
        #expect(try files.contentsOfDirectory(atPath: folder.path).isEmpty)
    }
}
#endif
