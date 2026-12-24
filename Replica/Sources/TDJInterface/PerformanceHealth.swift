import Darwin
import CTDJTransport
import Foundation
import TDJCore

struct PerformanceHealthReport: Encodable, Sendable {
    private static let resourceHourLimit = 24

    struct NativeLoad: Encodable, Sendable {
        let owner: UUID
        let deck: DeckID
        let peerPlaying: Bool
        var sourceIdentity: String?
        var audioFingerprint: String?
        var frameCount: Int64?
        var sampleRate: Double?
        var stages: [NativeLoadStage]
        var mainCPUToPendingMountSeconds: Double?
        var firstDisplayAfterPending: Double?
        var firstDisplayAfterWaveform: Double?
        var worstDisplayIntervalSeconds: Double?
        var worstDisplayIntervalEndUptimeSeconds: Double?
        var touchEvents = 0
        var worstTouchToHandlerSeconds: Double?
        var worstTouchToNextDisplaySeconds: Double?
        var slowestTouchToNextDisplay: TouchTiming?
    }

    struct TouchTiming: Encodable, Sendable {
        let inputUptimeSeconds: Double
        let handlerUptimeSeconds: Double
        let displayCallbackUptimeSeconds: Double
    }

    struct DisplayGap: Encodable, Sendable {
        let endUptimeSeconds: Double
        let intervalSeconds: Double
    }

    var nativeLoads: [NativeLoad] = []
    var olderNativeLoadsWithLongestDisplayGaps: [NativeLoad] = []
    var longestDisplayGaps: [DisplayGap] = []

    struct MusicCueTiming: Encodable, Sendable {
        let selectionUptimeNanoseconds: UInt64
        var playPressUptimeNanoseconds: UInt64?
        var outputAtPlayPress: String?
        var firstZ1CueRenderUptimeNanoseconds: UInt64?
        var selectionToPlayMilliseconds: Double?
        var playToZ1CueRenderMilliseconds: Double?
        var selectionToZ1CueRenderMilliseconds: Double?
    }
    struct AudioTiming: Encodable, Sendable {
        let referenceMachTicks: UInt64
        let referenceUnixSeconds: Double
        let nanosecondsPerTick: Double
        let events: [AudioCallbackTimingAnomaly]
        let eventsDropped: UInt64
        let lateTiming: AudioCallbackLateTiming?
        let threadCPUProbe: AudioCallbackCPUProbeSummary?

        init?(_ summary: AudioCallbackSummary) {
            guard let events = summary.timingAnomalies, !events.isEmpty else { return nil }
            var timebase = mach_timebase_info_data_t()
            guard mach_timebase_info(&timebase) == KERN_SUCCESS, timebase.denom > 0 else { return nil }
            referenceMachTicks = mach_absolute_time()
            referenceUnixSeconds = Date().timeIntervalSince1970
            nanosecondsPerTick = Double(timebase.numer) / Double(timebase.denom)
            self.events = events
            eventsDropped = summary.timingAnomaliesDropped ?? 0
            lateTiming = summary.lateTiming
            threadCPUProbe = summary.threadCPUProbe
        }
    }
    struct Audio: Codable, Sendable {
        let callbacks: UInt64
        let deadlineOverruns: UInt64
        let timestampGaps: UInt64
        let invalidTimestamps: UInt64
        let renderFailures: UInt64
        let maximumMicroseconds: Double
        let minimumFrames: UInt32
        let maximumFrames: UInt32
        init(_ value: AudioCallbackSummary) {
            callbacks = value.callbacks
            deadlineOverruns = value.deadlineOverruns
            timestampGaps = value.timestampGaps
            invalidTimestamps = value.invalidTimestamps
            renderFailures = value.renderFailures
            maximumMicroseconds = value.maximumMicroseconds
            minimumFrames = value.minimumFrames
            maximumFrames = value.maximumFrames
        }
    }
    struct Sample: Codable, Sendable {
        let elapsedSeconds: Double
        let footprintBytes: UInt64?
        let thermalState: Int
        let sampleRate: Double
        let audio: Audio?
        let streaming: PCMStreamingSummary
        let recordingCapturedFrames: UInt64
        let recordingDroppedFrames: UInt64
        let recording: Bool
        let output: String
        let controllers: [String]
        var display: PerformanceDisplayFrameTiming? = nil
        var displayByWaveforms: ScrollingWaveformTiming? = nil
        var displayPlaybackPhases: [PlaybackDisplayPhaseTiming]? = nil
    }
    struct ResourceHour: Encodable, Sendable {
        let startElapsedSeconds: Double
        let firstSampleElapsedSeconds: Double
        private(set) var lastSampleElapsedSeconds: Double
        private(set) var sampleCount = 0
        private(set) var footprintSampleCount = 0
        private(set) var minimumFootprintBytes: UInt64?
        private(set) var peakFootprintBytes: UInt64?
        private(set) var worstThermalState = 0

        init(startElapsedSeconds: Double, sample: Sample) {
            self.startElapsedSeconds = startElapsedSeconds
            firstSampleElapsedSeconds = sample.elapsedSeconds
            lastSampleElapsedSeconds = sample.elapsedSeconds
            record(sample)
        }

        mutating func record(_ sample: Sample) {
            lastSampleElapsedSeconds = sample.elapsedSeconds
            sampleCount += 1
            worstThermalState = max(worstThermalState, sample.thermalState)
            if let bytes = sample.footprintBytes {
                footprintSampleCount += 1
                minimumFootprintBytes = min(minimumFootprintBytes ?? bytes, bytes)
                peakFootprintBytes = max(peakFootprintBytes ?? bytes, bytes)
            }
        }
    }
    let format = "generik-dj.performance-health/v1"
    let id: String
    let build: String
    let createdAt: Date
    let system: String
    let scope = "Process audio counters and display callback timing. Playback phases use the deck state from the audio engine. Callback timing does not measure presented frames."
    var totalSamples = 0
    var peakFootprintBytes: UInt64?
    var worstThermalState = 0
    var maximumMonitorGapSeconds = 0.0
    var audioTiming: AudioTiming?
    var firstSample: Sample?
    var samples: [Sample] = []
    private(set) var hourlyResources: [ResourceHour] = []
    var musicCueTimings: [MusicCueTiming] = []

    /**
     * Keeps resource ranges by elapsed hour as the sample buffer wraps.
     */
    mutating func recordHourlyResources(_ sample: Sample) {
        let elapsed = sample.elapsedSeconds
        guard elapsed.isFinite, elapsed >= (hourlyResources.last?.lastSampleElapsedSeconds ?? 0) else { return }
        let start = (elapsed / 3600).rounded(.down) * 3600
        if hourlyResources.last?.startElapsedSeconds == start {
            hourlyResources[hourlyResources.count - 1].record(sample)
        } else {
            if hourlyResources.count == Self.resourceHourLimit { hourlyResources.removeFirst() }
            hourlyResources.append(.init(startElapsedSeconds: start, sample: sample))
        }
    }

    func write(to url: URL) throws {
        var ordered = self
        // After the buffer fills, the next write replaces the oldest sample.
        if !samples.isEmpty {
            let oldest = totalSamples % samples.count
            if oldest != 0 {
                ordered.samples = Array(samples[oldest...] + samples[..<oldest])
            }
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(ordered).write(to: url, options: .atomic)
    }

    static func footprintBytes() -> UInt64? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : nil
    }
}

#if os(macOS)
    enum ReplayLoadAnchor: String {
        case loadRequested, transportCommitted
    }
#endif

@MainActor final class PerformanceHealthRecorder {
    private static let nativeLoadHistoryLimit = 16

    private(set) var report: PerformanceHealthReport
    private let sampleLimit: Int
    private let interval: Double
    private var started: Double?
    private var lastTick: Double?
    private var nextSample = 0.0
    private var musicCueOwner: UUID?
    private var musicCueGeneration: UInt64?
    private var musicCueChanged = false
    #if os(macOS)
        var replayLoadAnchor: (stage: ReplayLoadAnchor, publish: @MainActor (UUID, NativeLoadStage) -> Void)?
    #endif
    var filename: String { "performance-\(report.build)-\(report.id).json" }

    init(sampleLimit: Int = 720, interval: Double = 30) {
        self.sampleLimit = max(1, sampleLimit)
        self.interval = max(1, interval)
        report = .init(id: UUID().uuidString,
                       build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "host",
                       createdAt: Date(), system: ProcessInfo.processInfo.operatingSystemVersionString)
    }

    func resetMonitorClock() { lastTick = nil }

    static func musicCueClock() -> UInt64 { tdj_cue_timing_now_ns() }

    static func mainThreadCPUNanoseconds() -> UInt64? {
        let elapsed = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        return elapsed > 0 ? elapsed : nil
    }

    private struct Window {
        let owner: UUID
        let selectionCPUNanoseconds: UInt64?
        var pendingMounted = false
        var waveformMounted = false
        var ending = false
        var earliestTouch: (input: Double, handler: Double)?
    }

    private var windows: [DeckID: Window] = [:]

    func finishLoad(_ owner: UUID, deck: DeckID) {
        guard windows[deck]?.owner == owner else { return }
        windows[deck]?.ending = true
    }

    func acceptedTouch(at timestamp: Double, handledAt: Double) {
        guard timestamp.isFinite, handledAt.isFinite, handledAt >= timestamp else { return }
        for (deck, window) in windows {
            guard let i = report.nativeLoads.lastIndex(where: { $0.owner == window.owner }),
                  let start = report.nativeLoads[i].stages.first?.uptimeSeconds, timestamp >= start else { continue }
            report.nativeLoads[i].touchEvents += 1
            let prior = report.nativeLoads[i].worstTouchToHandlerSeconds ?? 0
            report.nativeLoads[i].worstTouchToHandlerSeconds = max(prior, handledAt - timestamp)
            if timestamp < (window.earliestTouch?.input ?? .infinity) {
                windows[deck]?.earliestTouch = (timestamp, handledAt)
            }
        }
    }

    func deliveredDuringLoad(at time: Double, previous: Double?) -> Bool {
        for (deck, window) in windows {
            guard let i = report.nativeLoads.lastIndex(where: { $0.owner == window.owner }) else {
                windows[deck] = nil
                continue
            }
            if let previous, time - previous > (report.nativeLoads[i].worstDisplayIntervalSeconds ?? 0) {
                report.nativeLoads[i].worstDisplayIntervalSeconds = time - previous
                report.nativeLoads[i].worstDisplayIntervalEndUptimeSeconds = time
            }
            if window.pendingMounted, report.nativeLoads[i].firstDisplayAfterPending == nil {
                report.nativeLoads[i].firstDisplayAfterPending = time
            }
            if window.waveformMounted, report.nativeLoads[i].firstDisplayAfterWaveform == nil {
                report.nativeLoads[i].firstDisplayAfterWaveform = time
            }
            if let touch = window.earliestTouch, time >= touch.handler {
                let elapsed = time - touch.input
                if elapsed > (report.nativeLoads[i].worstTouchToNextDisplaySeconds ?? -1) {
                    report.nativeLoads[i].worstTouchToNextDisplaySeconds = elapsed
                    report.nativeLoads[i].slowestTouchToNextDisplay = .init(
                        inputUptimeSeconds: touch.input, handlerUptimeSeconds: touch.handler,
                        displayCallbackUptimeSeconds: time)
                }
                windows[deck]?.earliestTouch = nil
            }
            if window.ending { windows[deck] = nil }
        }
        return !windows.isEmpty
    }

    private var waveformOwners: [DeckID: (load: UUID, owner: UUID)] = [:]

    func beginLoad(
        _ owner: UUID, deck: DeckID, peerPlaying: Bool, stage: NativeLoadStage, selectionCPUNanoseconds: UInt64? = nil
    ) {
        waveformOwners[deck] = nil
        windows[deck] = Window(owner: owner, selectionCPUNanoseconds: selectionCPUNanoseconds)
        archiveOldestNativeLoadIfNeeded()
        report.nativeLoads.append(.init(owner: owner, deck: deck, peerPlaying: peerPlaying, stages: [stage]))
    }

    /**
     * Keeps the longest display gaps with their load stages after the recent history fills.
     */
    private func archiveOldestNativeLoadIfNeeded() {
        let limit = Self.nativeLoadHistoryLimit
        guard report.nativeLoads.count == limit,
            let index = report.nativeLoads.firstIndex(where: { load in
                windows[load.deck]?.owner != load.owner && waveformOwners[load.deck]?.owner != load.owner
            })
        else { return }
        let expired = report.nativeLoads.remove(at: index)
        guard let gap = expired.worstDisplayIntervalSeconds, gap >= PerformanceDisplayFrameTiming.longIntervalSeconds
        else { return }

        let rank = report.olderNativeLoadsWithLongestDisplayGaps.firstIndex {
            ($0.worstDisplayIntervalSeconds ?? 0) < gap
        } ?? report.olderNativeLoadsWithLongestDisplayGaps.count
        guard rank < limit else { return }
        if report.olderNativeLoadsWithLongestDisplayGaps.count == limit {
            report.olderNativeLoadsWithLongestDisplayGaps.removeLast()
        }
        report.olderNativeLoadsWithLongestDisplayGaps.insert(expired, at: rank)
    }

    func markLoad(_ owner: UUID, _ name: String) {
        guard let index = report.nativeLoads.lastIndex(where: { $0.owner == owner }),
              !report.nativeLoads[index].stages.contains(where: { $0.name == name }) else { return }
        report.nativeLoads[index].stages.append(NativeLoadStage(name))
        let deck = report.nativeLoads[index].deck
        if name == "pendingMounted", let window = windows[deck], window.owner == owner {
            windows[deck]?.pendingMounted = true
            if let start = window.selectionCPUNanoseconds, let end = Self.mainThreadCPUNanoseconds(), end >= start {
                report.nativeLoads[index].mainCPUToPendingMountSeconds = Double(end - start) / 1e9
            }
        }
        #if os(macOS)
            if let replayLoadAnchor, name == replayLoadAnchor.stage.rawValue,
                let stage = report.nativeLoads[index].stages.last
            {
                replayLoadAnchor.publish(owner, stage)
            }
        #endif
    }

    func recordLoadStages(_ stages: [NativeLoadStage], owner: UUID) {
        guard let index = report.nativeLoads.lastIndex(where: { $0.owner == owner }) else { return }
        // The deck can mount while the provider and decoder run on other threads.
        report.nativeLoads[index].stages.append(contentsOf: stages)
        report.nativeLoads[index].stages.sort { $0.uptimeSeconds < $1.uptimeSeconds }
    }

    func opened(_ opening: NativePlaybackOpening, owner: UUID) {
        guard let index = report.nativeLoads.lastIndex(where: { $0.owner == owner }) else { return }
        report.nativeLoads[index].sourceIdentity = opening.analysis.contentSHA256
        report.nativeLoads[index].audioFingerprint = opening.audioFingerprint
        report.nativeLoads[index].frameCount = opening.analysis.frameCount
        report.nativeLoads[index].sampleRate = opening.analysis.sampleRate
        recordLoadStages(opening.stages, owner: owner)
        markLoad(owner, "openingReturned")
    }

    func bindWaveform(_ load: UUID, deck: DeckID, owner: UUID) {
        waveformOwners[deck] = (load, owner)
    }

    enum WaveformCoverage: Equatable {
        case unreported, awaitingFullWaveform, complete
    }

    func waveformMounted(_ load: UUID?, deck: DeckID, coverage: WaveformCoverage = .unreported) {
        guard let pending = waveformOwners[deck], pending.load == load else { return }
        if coverage != .awaitingFullWaveform { waveformOwners[deck] = nil }
        markLoad(pending.owner, "waveformMounted")
        if coverage == .complete { markLoad(pending.owner, "fullWaveformMounted") }
        if windows[deck]?.owner == pending.owner { windows[deck]?.waveformMounted = true }
    }

    func recordMusicSelection(owner: UUID, at time: UInt64) {
        musicCueOwner = owner
        musicCueGeneration = nil
        if report.musicCueTimings.count == 16 { report.musicCueTimings.removeFirst() }
        report.musicCueTimings.append(.init(selectionUptimeNanoseconds: time))
    }

    func acceptMusicCueLoad(owner: UUID, generation: UInt64) {
        if musicCueOwner == owner { musicCueGeneration = generation }
    }

    func cancelMusicCueLoad() {
        musicCueOwner = nil
        musicCueGeneration = nil
    }

    func recordMusicPlayPress(output: String) {
        guard musicCueOwner != nil, let index = report.musicCueTimings.indices.last,
            report.musicCueTimings[index].playPressUptimeNanoseconds == nil else { return }
        let now = Self.musicCueClock()
        let selection = report.musicCueTimings[index].selectionUptimeNanoseconds
        guard now >= selection else { return }
        report.musicCueTimings[index].playPressUptimeNanoseconds = now
        report.musicCueTimings[index].outputAtPlayPress = output
        report.musicCueTimings[index].selectionToPlayMilliseconds = Double(now - selection) / 1_000_000
        musicCueChanged = true
    }

    func cancelQueuedMusicPlay() {
        guard musicCueOwner != nil, let index = report.musicCueTimings.indices.last else { return }
        report.musicCueTimings[index].playPressUptimeNanoseconds = nil
        report.musicCueTimings[index].outputAtPlayPress = nil
        report.musicCueTimings[index].selectionToPlayMilliseconds = nil
        musicCueChanged = true
    }

    func observeZ1Cue(_ deck: DeckPlaybackSnapshot) {
        guard musicCueGeneration == deck.generation, let now = deck.firstZ1CueRenderUptimeNanoseconds,
            let index = report.musicCueTimings.indices.last,
            let pressed = report.musicCueTimings[index].playPressUptimeNanoseconds, now >= pressed else { return }
        let selection = report.musicCueTimings[index].selectionUptimeNanoseconds
        report.musicCueTimings[index].firstZ1CueRenderUptimeNanoseconds = now
        report.musicCueTimings[index].playToZ1CueRenderMilliseconds = Double(now - pressed) / 1_000_000
        report.musicCueTimings[index].selectionToZ1CueRenderMilliseconds = Double(now - selection) / 1_000_000
        musicCueChanged = true
        cancelMusicCueLoad()
    }

    func observe(at uptime: Double, force: Bool = false,
                 audio: @autoclosure () -> AudioCallbackSummary? = nil,
                 capture: (Double, PerformanceHealthReport.Audio?) -> PerformanceHealthReport.Sample) -> PerformanceHealthReport? {
        if let lastTick, uptime >= lastTick {
            report.maximumMonitorGapSeconds = max(report.maximumMonitorGapSeconds, uptime - lastTick)
        }
        lastTick = uptime
        guard force || musicCueChanged || uptime >= nextSample else { return nil }
        musicCueChanged = false
        if started == nil { started = uptime }
        nextSample = uptime + interval
        let summary = audio()
        if let summary { report.audioTiming = PerformanceHealthReport.AudioTiming(summary) }
        let sample = capture(max(0, uptime - (started ?? uptime)), summary.map(PerformanceHealthReport.Audio.init))
        if report.firstSample == nil { report.firstSample = sample }
        if let bytes = sample.footprintBytes { report.peakFootprintBytes = max(report.peakFootprintBytes ?? 0, bytes) }
        report.worstThermalState = max(report.worstThermalState, sample.thermalState)
        report.recordHourlyResources(sample)
        if report.samples.count < sampleLimit {
            report.samples.append(sample)
        } else {
            report.samples[report.totalSamples % sampleLimit] = sample
        }
        report.totalSamples += 1
        return report
    }
}

extension ReplicaModel {
    public var performanceReportURL: URL {
        store.root.appendingPathComponent("PerformanceReports").appendingPathComponent(performanceHealth.filename)
    }

    func savePerformanceHealth(force: Bool = false) {
        guard !playback.offline, playback.core.performanceWorkGate.isProtected || force else { return }
        guard var report = performanceHealth.observe(at: ProcessInfo.processInfo.systemUptime, force: force,
                                                audio: playback.callbackSummary, capture: { elapsed, audio in
            .init(elapsedSeconds: elapsed, footprintBytes: PerformanceHealthReport.footprintBytes(),
                  thermalState: ProcessInfo.processInfo.thermalState.rawValue, sampleRate: playback.core.sampleRate,
                  audio: audio,
                  streaming: playback.core.streamingSummary(),
                  recordingCapturedFrames: playback.core.recording.capturedFrames,
                  recordingDroppedFrames: playback.core.recording.droppedFrames,
                  recording: playback.isRecording, output: playback.automaticOutputDevice ?? playback.outputRoute.rawValue,
                  controllers: connectedControllerLights(), display: performanceDisplayFrames?.timing,
                  displayByWaveforms: performanceDisplayFrames?.waveformTiming,
                  displayPlaybackPhases: performanceDisplayFrames?.playbackTiming)
        }) else { return }
        report.longestDisplayGaps = performanceDisplayFrames?.longestGaps ?? []
        let url = performanceReportURL
        performanceHealthWriter.enqueue(report, write: { [weak self] report in
            try report.write(to: url)
            Task { @MainActor [weak self] in
                if self?.performanceReportAvailable == false { self?.performanceReportAvailable = true }
                if self?.performanceReportError.isEmpty == false { self?.performanceReportError = "" }
            }
        }, reportError: { [weak self] error in
            self?.performanceReportError = error
        })
    }
}
