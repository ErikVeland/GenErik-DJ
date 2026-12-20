import AVFoundation
import Foundation
import os
import Testing

@testable import TDJCore

private func analysisFixture(_ name: String) -> URL {
    var workspace = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { workspace.deleteLastPathComponent() }
    return workspace.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/\(name).wav")
}

// Stop at the first read or halfway through the second pass over the same 32,768 frames.
@Test(arguments: [false, true], [1, 49])
func cancellationStopsBeforeTheFirstAudioBufferFinishes(waveformOnly: Bool, stopAt: Int) async throws {
    let worker = AnalysisWorker()
    let url = analysisFixture("clock-a-120")
    let progress = OSAllocatedUnfairLock(initialState: (hashed: false, checks: 0, completedBuffer: false))
    let started = AsyncStream<Void>.makeStream()
    let resume = DispatchSemaphore(value: 0)
    let task = Task {
        defer { started.continuation.finish() }
        return try await worker.run { check in
            let observer: @Sendable (Double) -> Void = { fraction in
                progress.withLock { state in
                    // Hashing ends at 28 percent. The decoder reports after each complete buffer.
                    if fraction >= 0.28 { state.hashed = true }
                    if fraction > 0.28 { state.completedBuffer = true }
                }
            }
            return try AnalysisWorkProgress.$observer.withValue(observer) {
                @Sendable func checkpoint() throws {
                    try check()
                    let stop = progress.withLock { state in
                        guard state.hashed && !state.completedBuffer else { return false }
                        state.checks += 1
                        return state.checks == stopAt
                    }
                    if stop {
                        started.continuation.yield(())
                        _ = resume.wait(timeout: .now() + 5)
                    }
                }
                return try waveformOnly
                    ? AudioAnalyzer.waveformOnly(url: url, checkCancellation: checkpoint)
                    : AudioAnalyzer.analyze(url: url, checkCancellation: checkpoint)
            }
        }
    }
    var iterator = started.stream.makeAsyncIterator()
    try #require(await iterator.next() != nil)
    task.cancel()
    let start = DispatchTime.now().uptimeNanoseconds
    resume.signal()
    do {
        _ = try await task.value
        Issue.record("Analysis continued after cancellation.")
    } catch is CancellationError {}
    let elapsed = DispatchTime.now().uptimeNanoseconds - start
    print("Stopped analysis waveformOnly=\(waveformOnly) ns=\(elapsed) check=\(stopAt)")
    #expect(!progress.withLock { $0.completedBuffer })
    #expect(try await worker.run { _ in 1 } == 1)
}

@Test func audioIdentityReadsExactBytesAndDimensionsWithoutAnalysis() async throws {
    let url = analysisFixture("routing-left440-right880")
    let identity = try await AnalysisWorker.shared.audioIdentity(url: url)
    let audio = try AVAudioFile(forReading: url)
    let hash = try AudioAnalyzer.sha256(url: url)
    #expect(identity.sha256 == hash)
    #expect(identity.frameCount == audio.length)
    #expect(identity.sampleRate == audio.processingFormat.sampleRate)
    #expect(identity.channels == Int(audio.processingFormat.channelCount))
}

private final class WorkerProbe: @unchecked Sendable {
    let lock = NSLock()
    var active = 0
    var maximum = 0
    func begin() {
        lock.withLock {
            active += 1
            maximum = max(maximum, active)
        }
    }
    func end() { lock.withLock { active -= 1 } }
}

@Test func backgroundAnalysisSerializesConcurrentRequestsAndCancelsRunningWork() async throws {
    let worker = AnalysisWorker()
    let probe = WorkerProbe()
    try await withThrowingTaskGroup(of: Int.self) { group in
        for index in 0..<8 {
            group.addTask {
                try await worker.run { check in
                    probe.begin()
                    defer { probe.end() }
                    try check()
                    Thread.sleep(forTimeInterval: 0.005)
                    return index
                }
            }
        }
        var values = Set<Int>()
        for try await value in group { values.insert(value) }
        #expect(values.count == 8)
    }
    #expect(probe.maximum == 1)
    let started = AsyncStream<Void>.makeStream()
    let task = Task {
        try await worker.run { check in
            started.continuation.yield(())
            for _ in 0..<2000 {
                try check()
                Thread.sleep(forTimeInterval: 0.001)
            }
            return 1
        }
    }
    var iterator = started.stream.makeAsyncIterator()
    _ = await iterator.next()
    task.cancel()
    do {
        _ = try await task.value
        Issue.record("Cancelled analysis completed successfully.")
    } catch is CancellationError {}
    let next = try await worker.run { _ in 2 }
    #expect(next == 2)
}
