#if os(macOS)
import AVFoundation
import Foundation
import Testing
@testable import TDJCore

private func writePCM(to url: URL, frames: Int, at first: Int) throws {
    let format = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100,
                                           channels: 2, interleaved: true))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)))
    buffer.frameLength = buffer.frameCapacity
    let samples = try #require(buffer.floatChannelData?[0])
    for i in 0..<(frames * 2) {
        samples[i] = Float((2 * first + i) % 1009) / 1024
    }
    let file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: true)
    try file.write(from: buffer)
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
