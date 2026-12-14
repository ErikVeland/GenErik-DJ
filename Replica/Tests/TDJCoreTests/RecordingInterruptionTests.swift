import AVFoundation
import Foundation
import Testing

@testable import TDJCore

@Test(arguments: [44_100.0, 48_000.0])
func recoverInterruptedAIFFPreservesTheExactSavedStereoFrames(sampleRate: Double) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let ring = try RecordingBuffer(capacity: 8192)
    let recorder = try SetRecorder(directory: root, sampleRate: sampleRate, buffer: ring)
    let frames: UInt32 = 4093
    let left = (0..<Int(frames)).map { Float($0 % 17) / 32 }
    let right = (0..<Int(frames)).map { -Float($0 % 13) / 16 }
    left.withUnsafeBufferPointer { l in
        right.withUnsafeBufferPointer { r in ring.capture(frames: frames, left: l.baseAddress!, right: r.baseAddress!) }
    }
    let reference = try await recorder.finish()
    let partial = root.appendingPathComponent("Interrupted.incomplete.aiff")
    let original = try Data(contentsOf: reference)
    var unclosed = original
    let common = try #require(unclosed.range(of: Data("COMM".utf8)))
    let sound = try #require(unclosed.range(of: Data("SSND".utf8)))
    let dataStart = original.count - Int(frames) * 6
    let staleSize = UInt32(dataStart - 8).bigEndian
    withUnsafeBytes(of: staleSize) { unclosed.replaceSubrange(4..<8, with: $0) }
    unclosed.replaceSubrange((common.lowerBound + 10)..<(common.lowerBound + 14), with: [0, 0, 0, 0])
    unclosed.replaceSubrange((sound.lowerBound + 4)..<(sound.lowerBound + 8), with: [0, 0, 0, 8])
    unclosed.append(contentsOf: [1, 2, 3])
    try unclosed.write(to: partial)

    #expect(try AVAudioFile(forReading: partial).length == 0)
    #expect(SetRecorder.savedRecordingSnapshot(in: root).interrupted.map(\.lastPathComponent) == [partial.lastPathComponent])
    var recoveryChecks = 0
    #expect(throws: CancellationError.self) {
        try SetRecorder.recoverInterruptedRecording(partial) {
            recoveryChecks += 1
            if recoveryChecks == 3 { throw CancellationError() }
        }
    }
    #expect(SetRecorder.savedRecordings(in: root).map(\.lastPathComponent) == [reference.lastPathComponent])
    #expect(!(try FileManager.default.contentsOfDirectory(atPath: root.path)).contains {
        $0.hasPrefix(".recording-recovery-")
    })

    let output = try SetRecorder.recoverInterruptedRecording(partial)
    let recovered = try #require(output)
    let audio = try AVAudioFile(forReading: recovered)
    #expect(audio.length == Int64(frames) && audio.processingFormat.sampleRate == sampleRate)
    #expect(try Data(contentsOf: recovered).suffix(Int(frames) * 6) == original.suffix(Int(frames) * 6))
    #expect(try Data(contentsOf: partial) == unclosed)
    #expect(SetRecorder.savedRecordingSnapshot(in: root).interrupted.isEmpty)
    #expect(try SetRecorder.recoverInterruptedRecording(partial) == nil)
}
