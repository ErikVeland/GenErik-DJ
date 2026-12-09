import AVFoundation
import Dispatch
import Foundation
import Testing

@testable import TDJCore

@Test(arguments: [64, 128, 512]) @MainActor
func recordingStopKeepsBothBusesRunningWhileWriterWaits(block: Int) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let rate = 44_100.0
    let core = try SampleTransport(sampleRate: rate)
    let reference = try SampleTransport(sampleRate: rate)
    let masterSamples = (0..<8192).flatMap { index -> [Float] in
        let left = Float(0.125) + Float(index % 127) / 1024
        let right = -Float(0.125) - Float(index % 63) / 1024
        return [left, right]
    }
    let a = try PCMAsset(interleavedStereo: masterSamples, sampleRate: rate)
    let b = try PCMAsset(interleavedStereo: Array(repeating: [Float(0), 0.375], count: 8192).flatMap { $0 },
                         sampleRate: rate)
    for engine in [core, reference] {
        let master = try engine.load(a, deck: .a, grid: nil, synced: false, keylock: false)
        let cue = try engine.load(b, deck: .b, grid: nil, synced: false, keylock: false)
        try engine.setMixer(.crossfader, value: 0)
        try engine.setMixer(.master, value: 0.5)
        try engine.setMixer(.cueBlend, value: 0)
        try engine.setMixer(.cue, value: 1, deck: .b)
        try engine.play(deck: .a, generation: master)
        try engine.play(deck: .b, generation: cue)
        _ = engine.renderBusesOffline(frames: 512)
    }
    let queue = DispatchQueue(label: "test.recording-stop-with-busy-writer", qos: .utility)
    queue.suspend()
    var suspended = true
    defer { if suspended { queue.resume() } }
    let recorder = try SetRecorder(directory: root, sampleRate: rate, buffer: core.recording,
                                   location: "Two deck take", writerQueue: queue)

    func renderAndCompare(_ frames: Int) -> (left: [Float], right: [Float]) {
        let actual = core.renderBusesOffline(frames: frames)
        let expected = reference.renderBusesOffline(frames: frames)
        #expect(actual.left == expected.left && actual.right == expected.right)
        #expect(actual.cueLeft == expected.cueLeft && actual.cueRight == expected.cueRight)
        #expect(actual.cueLeft.allSatisfy { $0 == 0 } && actual.cueRight.allSatisfy { $0 > 0 })
        return (actual.left.map { 2 * $0 }, actual.right.map { 2 * $0 })
    }
    let first = renderAndCompare(block)
    let last = renderAndCompare(block - 1)
    let cut = 2 * block - 1
    for _ in 0..<127 { try core.setMixer(.high, value: 1) }
    #expect(throws: TransportError.queueFull) { try core.setMixer(.high, value: 1) }
    let (enqueued, signal) = AsyncStream<Void>.makeStream()
    let finalise = Task {
        try await recorder.finish(onWriterEnqueued: {
            signal.yield(())
            signal.finish()
        })
    }
    var events = enqueued.makeAsyncIterator()
    _ = await events.next()
    for _ in 0..<3 {
        _ = renderAndCompare(block)
        #expect(core.recording.capturedFrames == UInt64(cut) && core.recording.droppedFrames == 0)
    }
    #expect(core.snapshot()?.a == reference.snapshot()?.a && core.snapshot()?.b == reference.snapshot()?.b)
    queue.resume()
    suspended = false
    let url = try await finalise.value
    let file = try AVAudioFile(forReading: url)
    #expect(file.length == Int64(cut))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: UInt32(cut)))
    try file.read(into: buffer)
    let channels = try #require(buffer.floatChannelData)
    #expect(Array(UnsafeBufferPointer(start: channels[0], count: cut)) == first.left + last.left)
    #expect(Array(UnsafeBufferPointer(start: channels[1], count: cut)) == first.right + last.right)
}

@Test @MainActor func recordingFinalDrainPreservesBacklogLargerThanTwoNormalPasses() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let queue = DispatchQueue(label: "test.recording-held-writer", qos: .utility)
    queue.suspend()
    var suspended = true
    defer { if suspended { queue.resume() } }
    let ring = try RecordingBuffer(capacity: 1_500_000)
    let recorder = try SetRecorder(
        directory: root, sampleRate: 48000, buffer: ring, location: "Final drain regression", writerQueue: queue)
    let frames = 1_200_000
    let left = (0..<frames).map { Float($0 % 127) / 128 }
    let right = left.map { -$0 / 2 }
    left.withUnsafeBufferPointer { l in
        right.withUnsafeBufferPointer { r in
            ring.capture(frames: UInt32(frames), left: l.baseAddress!, right: r.baseAddress!)
        }
    }
    #expect(ring.capturedFrames == UInt64(frames) && ring.droppedFrames == 0)
    let (enqueued, signal) = AsyncStream<Void>.makeStream()
    let finalise = Task {
        try await recorder.finish(onWriterEnqueued: {
            signal.yield(())
            signal.finish()
        })
    }
    var events = enqueued.makeAsyncIterator()
    _ = await events.next()
    queue.resume()
    suspended = false
    let url = try await finalise.value
    let file = try AVAudioFile(forReading: url)
    #expect(
        file.length == Int64(ring.capturedFrames), "Finalisation must save every accepted frame after capture stops.")
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: UInt32(frames)))
    try file.read(into: buffer)
    #expect(buffer.frameLength == UInt32(frames))
    let channels = try #require(buffer.floatChannelData)
    #expect((0..<Int(buffer.frameLength)).allSatisfy { channels[0][$0] == left[$0] && channels[1][$0] == right[$0] })
    #expect(
        SetRecorder.savedRecordings(in: root).map { $0.resolvingSymlinksInPath() } == [url.resolvingSymlinksInPath()])
}

@Test func recordingImmediateStopKeepsStereoAndBitDepth() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let queue = DispatchQueue(label: "test.recording-immediate-stop", qos: .utility)
    queue.suspend()
    var suspended = true
    defer { if suspended { queue.resume() } }
    let ring = try RecordingBuffer(capacity: 480_000)
    let recorder = try SetRecorder(directory: root, sampleRate: 48_000, buffer: ring, location: "Short set",
                                   writerQueue: queue)
    let left: [Float] = (0..<640).map { Float($0 % 127) / 128 }
    let right = left.map { -$0 / 2 }
    left.withUnsafeBufferPointer { l in
        right.withUnsafeBufferPointer { r in
            ring.capture(frames: 320, left: l.baseAddress!, right: r.baseAddress!)
            ring.capture(frames: 320, left: l.baseAddress! + 320, right: r.baseAddress! + 320)
        }
    }
    let (enqueued, signal) = AsyncStream<Void>.makeStream()
    let finalise = Task {
        try await recorder.finish(onWriterEnqueued: {
            signal.yield(())
            signal.finish()
        })
    }
    var events = enqueued.makeAsyncIterator()
    _ = await events.next()
    queue.resume()
    suspended = false
    let url = try await finalise.value
    let file = try AVAudioFile(forReading: url)
    #expect(file.length == 640)
    #expect(file.fileFormat.settings[AVLinearPCMBitDepthKey] as? Int == 24)
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 640))
    try file.read(into: buffer)
    let channels = try #require(buffer.floatChannelData)
    #expect(Array(UnsafeBufferPointer(start: channels[0], count: 640)) == left)
    #expect(Array(UnsafeBufferPointer(start: channels[1], count: 640)) == right)
    #expect(ring.droppedFrames == 0)
}
