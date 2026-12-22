import Foundation
import Observation
import Testing
@testable import TDJCore
@testable import TDJInterface

@Test func extendedWaveformCacheHasAByteBudget() async throws {
    func source(_ digit: Character) throws -> PCMCache.Identity {
        let analysis = AudioAnalysis(
            implementation: "Fixture", configurationID: "fixture", contentSHA256: String(repeating: digit, count: 64),
            sampleRate: 48000, frameCount: 4096, channelCount: 2, waveformFramesPerBin: 480, waveform: [],
            bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        return PCMCache.Identity(try Track(title: "Fixture", mediaFilename: "fixture.wav", analysis: analysis))
    }
    let samples = [Float](repeating: 0.1, count: 8192)
    let band = try samples.withUnsafeBufferPointer { try BandWaveform(interleavedStereo: $0, sampleRate: 48000) }
    let cache = BandWaveforms(byteBudget: 1020)
    await cache.retain(band, source: try source("1"))
    await cache.retain(band, source: try source("2"))
    #expect(await cache.cachedCount == 1)
    #expect(await cache.cachedBytes == 1020)
    let longer = try [Float](repeating: 0.1, count: 16384).withUnsafeBufferPointer {
        try BandWaveform(interleavedStereo: $0, sampleRate: 48000)
    }
    await cache.retain(longer, source: try source("3"))
    #expect(await cache.cachedCount == 1)
    #expect(await cache.cachedBytes == 1020)
    await cache.trimCache()
    #expect(await cache.cachedBytes == 0)
    #expect(await cache.cachedCount == 0)
}

@Test @MainActor func extendedPerformanceDoesNotNotifyUnchangedStatus() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.refreshPlayback()
    withObservationTracking {
        _ = model.isRecording
        _ = model.recordingFinishing
        _ = model.preparingSourceActions
        _ = model.viewport
    } onChange: {
        Issue.record("An unchanged status must not invalidate its observers.")
    }
    for _ in 0..<128 { model.refreshPlayback() }
}

@Test @MainActor func extendedHealthReportIsBoundedAndRetainsEarlierPeaks() throws {
    let health = PerformanceHealthRecorder(sampleLimit: 3, interval: 30)
    var captures = 0
    func capture(_ elapsed: Double, _ audio: PerformanceHealthReport.Audio?) -> PerformanceHealthReport.Sample {
        captures += 1
        return .init(elapsedSeconds: elapsed, footprintBytes: elapsed == 0 ? 1000 : 100,
                     thermalState: elapsed == 0 ? 3 : 0, sampleRate: 48000, audio: audio,
                     streaming: .init(), recordingCapturedFrames: 0, recordingDroppedFrames: 0,
                     recording: false, output: "test", controllers: [])
    }
    _ = health.observe(at: 100, capture: capture)
    for tick in 101..<130 { #expect(health.observe(at: Double(tick), capture: capture) == nil) }
    _ = health.observe(at: 130, capture: capture)
    _ = health.observe(at: 160, capture: capture)
    _ = health.observe(at: 190, capture: capture)
    #expect(captures == 4)
    #expect(health.report.totalSamples == 4)
    #expect(health.report.samples.count == 3)
    #expect(health.report.peakFootprintBytes == 1000)
    #expect(health.report.worstThermalState == 3)
    #expect(health.report.firstSample?.elapsedSeconds == 0)
    health.resetMonitorClock()
    _ = health.observe(at: 10000, force: true, capture: capture)
    #expect(health.report.maximumMonitorGapSeconds == 30)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("report.json")
    try health.report.write(to: url)
    let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let samples = try #require(object["samples"] as? [[String: Any]])
    #expect(samples.compactMap { $0["elapsedSeconds"] as? Double } == [60, 90, 9900])
}

@Test @MainActor func eightHourReportKeepsTheLatestSixHoursInOrder() throws {
    let health = PerformanceHealthRecorder()
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("report.json")
    for tick in 0...960 {
        let bytes: UInt64? = tick == 2 ? nil : tick == 1 ? 9_000 : UInt64(100 + tick)
        _ = health.observe(at: Double(tick * 30)) { elapsed, audio in
            .init(elapsedSeconds: elapsed, footprintBytes: bytes, thermalState: tick == 1 ? 3 : 0, sampleRate: 48000,
                  audio: audio, streaming: .init(), recordingCapturedFrames: 0, recordingDroppedFrames: 0,
                  recording: false, output: "test", controllers: [])
        }
        guard [0, 719, 720, 960].contains(tick) else { continue }
        try health.report.write(to: url)
        let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let samples = try #require(object["samples"] as? [[String: Any]])
        #expect(object["totalSamples"] as? Int == tick + 1)
        #expect(samples.compactMap { $0["elapsedSeconds"] as? Int } == (max(0, tick - 719)...tick).map { $0 * 30 })
        if tick == 960 {
            let hours = try #require(object["hourlyResources"] as? [[String: Any]])
            #expect(hours.compactMap { $0["startElapsedSeconds"] as? Int } == (0...8).map { $0 * 3600 })
            #expect(hours.compactMap { $0["sampleCount"] as? Int } == Array(repeating: 120, count: 8) + [1])
            let early = try #require(hours.first)
            #expect(early["firstSampleElapsedSeconds"] as? Int == 0)
            #expect(early["lastSampleElapsedSeconds"] as? Int == 3570)
            #expect(early["footprintSampleCount"] as? Int == 119)
            #expect(early["minimumFootprintBytes"] as? Int == 100)
            #expect(early["peakFootprintBytes"] as? Int == 9_000)
            #expect(early["worstThermalState"] as? Int == 3)
            #expect(samples.allSatisfy { ($0["footprintBytes"] as? Int ?? 0) < 9_000 })
        }
    }
}

@Test @MainActor func hourlyResourcesCountForcedSamplesAndSkipUnobservedHours() throws {
    let health = PerformanceHealthRecorder(sampleLimit: 2)
    func sample(_ elapsed: Double, bytes: UInt64? = nil, thermal: Int = 0) {
        _ = health.observe(at: elapsed, force: true) { time, audio in
            .init(elapsedSeconds: time, footprintBytes: bytes, thermalState: thermal, sampleRate: 48000,
                  audio: audio, streaming: .init(), recordingCapturedFrames: 0, recordingDroppedFrames: 0,
                  recording: false, output: "test", controllers: [])
        }
    }
    sample(0, thermal: 3)
    sample(1, bytes: 256)
    sample(2)
    sample(10800)

    let first = try #require(health.report.hourlyResources.first)
    let next = try #require(health.report.hourlyResources.last)
    #expect(health.report.samples.count == 2 && health.report.totalSamples == 4)
    #expect(health.report.hourlyResources.map(\.startElapsedSeconds) == [0, 10800])
    #expect(first.sampleCount == 3 && first.footprintSampleCount == 1)
    #expect(first.minimumFootprintBytes == 256 && first.peakFootprintBytes == 256)
    #expect(first.lastSampleElapsedSeconds == 2 && first.worstThermalState == 3)
    #expect(next.sampleCount == 1 && next.footprintSampleCount == 0)
    #expect(next.minimumFootprintBytes == nil && next.peakFootprintBytes == nil)

    for hour in 4...26 { sample(Double(hour) * 3600) }
    #expect(health.report.hourlyResources.map(\.startElapsedSeconds) == (3...26).map { Double($0) * 3600 })
    #expect(health.report.worstThermalState == 3 && health.report.peakFootprintBytes == 256)
}

@Test @MainActor func performanceReportKeepsOneBoundedAudioTimelineAcrossBufferWraps() throws {
    let health = PerformanceHealthRecorder(sampleLimit: 2)
    let metrics = try AudioCallbackMetrics(sampleRate: 48000)
    var reads = 0
    func read() -> AudioCallbackSummary {
        reads += 1
        return metrics.summary()
    }
    func observe(_ time: Double) {
        _ = health.observe(at: time, audio: read()) { elapsed, audio in
            .init(elapsedSeconds: elapsed, footprintBytes: nil, thermalState: 0, sampleRate: 48000,
                  audio: audio, streaming: .init(), recordingCapturedFrames: 0, recordingDroppedFrames: 0,
                  recording: false, output: "test", controllers: [])
        }
    }
    observe(0)
    #expect(health.report.audioTiming == nil)
    for second in 1..<30 { observe(Double(second)) }
    #expect(reads == 1)
    metrics.end(began: metrics.begin(), frames: 512, sampleTime: 0, validTime: true)
    metrics.end(began: metrics.begin(), frames: 512, sampleTime: 1536, validTime: true)
    for time in [-Double.greatestFiniteMagnitude, Double.greatestFiniteMagnitude] {
        metrics.end(began: metrics.begin(), frames: 512, sampleTime: time, validTime: true)
    }
    observe(30)
    let timing = try #require(health.report.audioTiming)
    let gap = try #require(timing.events.first { $0.callbackIndex == 2 })
    #expect(gap.sampleGapFrames == 1024)
    let extreme = try #require(timing.events.first { $0.callbackIndex == 4 })
    #expect(extreme.sampleGapFrames == nil)
    #expect(timing.referenceMachTicks >= gap.endedMachTicks && timing.nanosecondsPerTick > 0)
    for _ in 0..<80 { metrics.end(began: metrics.begin(), frames: 512, sampleTime: .nan, validTime: false) }
    metrics.end(began: metrics.begin(), frames: 512, sampleTime: 0, validTime: true)
    metrics.end(began: 0, frames: 512, sampleTime: 8192, validTime: true)
    observe(60)
    observe(90)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("report.json")
    try health.report.write(to: url)
    let report = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let timeline = try #require(report["audioTiming"] as? [String: Any])
    #expect((timeline["events"] as? [[String: Any]])?.count == 64)
    #expect(timeline["eventsDropped"] as? UInt64 == metrics.summary().timingAnomaliesDropped)
    let lateTiming = try #require(timeline["lateTiming"] as? [String: [String: Any]])
    #expect(lateTiming["largestSampleGap"]?["sampleGapFrames"] as? Int == 7680)
    #expect(lateTiming["worstDeadlineOverrun"]?["callbackIndex"] as? Int == 86)
    let samples = try #require(report["samples"] as? [[String: Any]])
    #expect(samples.count == 2)
    for sample in samples {
        let audio = try #require(sample["audio"] as? [String: Any])
        #expect(audio["events"] == nil)
        #expect(audio["lateTiming"] == nil)
        #expect(audio["invalidTimestamps"] as? Int == 80)
    }
}
