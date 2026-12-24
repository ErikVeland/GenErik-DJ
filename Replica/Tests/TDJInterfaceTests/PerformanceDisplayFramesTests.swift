import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@MainActor private final class DisplayFrameProbe: PerformanceDisplayFrameClient {
    private(set) var timestamps: [Double] = []
    var action: (() -> Void)?

    func displayFrame(at time: Double) {
        timestamps.append(time)
        action?()
    }
}

@Test @MainActor func oneDisplayTickUpdatesBothWaveformsAndTheLatestPanePosition() {
    let frames = PerformanceDisplayFrames()
    let a = WaveformDisplayClock()
    let b = WaveformDisplayClock()
    var positionA = 10_000.0
    var positionB = 90_000.0
    a.start(on: frames) { (positionA, 48_000, 0) }
    b.start(on: frames) { (positionB, 24_000, 0) }
    let drag = PanelDragFrames()
    var translations: [Double] = []
    drag.move(to: 4, on: frames) { translations.append($0) }
    drag.move(to: 15, on: frames) { translations.append($0) }
    drag.move(to: 23, on: frames) { translations.append($0) }
    #expect(translations == [4])

    frames.deliverFrame(at: 1)
    #expect(translations == [4, 23])
    positionA += 640
    positionB += 320
    frames.deliverFrame(at: 1.005)
    #expect(abs((a.frame ?? 0) - 10_240) < 1e-6)
    #expect(abs((b.frame ?? 0) - 90_120) < 1e-6)
    #expect(translations == [4, 23])
}

@Test @MainActor func paneReleaseClearsPendingWorkWithoutStoppingTheDecks() {
    let frames = PerformanceDisplayFrames()
    let a = DisplayFrameProbe()
    let b = DisplayFrameProbe()
    frames.add(a)
    frames.add(b)
    let drag = PanelDragFrames()
    var translations: [Double] = []
    let apply: (Double) -> Void = { translations.append($0) }
    drag.move(to: 8, on: frames, apply: apply)
    drag.move(to: 30, on: frames, apply: apply)
    drag.stop()
    apply(43)
    #expect(translations == [8, 43])
    frames.deliverFrame(at: 8)
    #expect(a.timestamps == [8] && b.timestamps == [8])
    #expect(translations == [8, 43])
}

@Test @MainActor func sceneSuspensionAndClientRemovalSkipOnlyTheAffectedUpdates() {
    let frames = PerformanceDisplayFrames()
    let a = DisplayFrameProbe()
    let b = DisplayFrameProbe()
    frames.add(a)
    frames.add(a)
    frames.add(b)
    frames.deliverFrame(at: 1)
    frames.setActive(false)
    frames.deliverFrame(at: 2)
    frames.remove(a)
    frames.setActive(true)
    frames.deliverFrame(at: 3)
    #expect(a.timestamps == [1])
    #expect(b.timestamps == [1, 3])
}

@Test @MainActor func displayTimingMeasuresArrivalsAndSkipsIdleGaps() {
    let frames = PerformanceDisplayFrames()
    let client = DisplayFrameProbe()
    frames.add(client)
    frames.deliverFrame(at: 1, deliveredAt: 0.98)
    frames.deliverFrame(at: 1.02, deliveredAt: 1.00)
    frames.deliverFrame(at: 1.04, deliveredAt: 1.10)
    frames.setActive(false)
    frames.setActive(true)
    frames.deliverFrame(at: 20, deliveredAt: 19.98)
    frames.remove(client)
    frames.add(client)
    frames.deliverFrame(at: 60, deliveredAt: 59.98)
    frames.deliverFrame(at: 60.02, deliveredAt: 60.00)

    #expect(frames.timing.intervals == 3)
    #expect(frames.timing.intervalsAtLeast50Milliseconds == 1)
    #expect(abs(frames.timing.totalIntervalSeconds - 0.14) < 1e-9)
    #expect(abs(frames.timing.maximumIntervalSeconds - 0.10) < 1e-9)
}

@Test @MainActor func displayTimingSeparatesOneAndTwoScrollingWaveforms() {
    let frames = PerformanceDisplayFrames()
    let a = WaveformDisplayClock()
    let b = WaveformDisplayClock()
    let panel = DisplayFrameProbe()
    frames.add(panel)
    a.start(on: frames) { (0, 48_000, 0) }
    frames.deliverFrame(at: 1)
    frames.deliverFrame(at: 1.02)
    b.start(on: frames) { (0, 48_000, 0) }
    frames.deliverFrame(at: 4)
    frames.deliverFrame(at: 4.06)
    b.stop()
    frames.deliverFrame(at: 7)
    frames.deliverFrame(at: 7.02)
    a.stop()
    frames.deliverFrame(at: 10)
    frames.deliverFrame(at: 11)

    let timing = frames.waveformTiming
    #expect(timing.single.intervals == 2)
    #expect(abs(timing.single.totalIntervalSeconds - 0.04) < 1e-9)
    #expect(timing.multiple.intervals == 1)
    #expect(timing.multiple.intervalsAtLeast50Milliseconds == 1)
    #expect(abs(timing.multiple.totalIntervalSeconds - 0.06) < 1e-9)
    #expect(frames.timing.intervals == 7)
}

@Test @MainActor func displayTimingFollowsPlayingDecksThroughMissingWaveformClients() throws {
    let core = try SampleTransport(sampleRate: 48_000)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.15, count: 96_000), sampleRate: 48_000)
    let a = try core.load(asset, deck: .a, grid: nil)
    let b = try core.load(asset, deck: .b, grid: nil)
    try core.play(deck: .a, generation: a)
    _ = core.renderBusesOffline(frames: 512)

    let display = PerformanceDisplayFrames()
    display.observePlayback(try #require(core.snapshot()))
    display.deliverFrame(at: 1)
    display.deliverFrame(at: 1.02)
    #expect(display.playbackTiming.count == 1)
    #expect(display.playbackTiming.first?.playingDecks == [.a])
    #expect(display.playbackTiming.first?.arrivals.intervals == 1)
    #expect(display.playbackTiming.first?.intervalsWithAllWaveforms == 0)

    let left = WaveformDisplayClock()
    let right = WaveformDisplayClock()
    left.start(on: display, deck: .a) { core.waveformDisplayPosition(deck: .a, generation: a) }
    try core.play(deck: .b, generation: b)
    _ = core.renderBusesOffline(frames: 512)
    display.observePlayback(try #require(core.snapshot()))
    display.deliverFrame(at: 3)
    display.deliverFrame(at: 3.02)
    right.start(on: display, deck: .b) { core.waveformDisplayPosition(deck: .b, generation: b) }
    display.deliverFrame(at: 3.04)
    display.deliverFrame(at: 3.10)
    right.stop()
    display.deliverFrame(at: 3.12)

    let both = try #require(display.playbackTiming.last)
    #expect(display.playbackTiming.count == 2)
    #expect(display.playbackTiming.first?.endedAtUnixSeconds != nil)
    #expect(both.playingDecks == [.a, .b])
    #expect(both.arrivals.intervals == 4)
    #expect(both.arrivals.intervalsAtLeast50Milliseconds == 1)
    #expect(both.intervalsWithAllWaveforms == 1)

    display.setActive(false)
    display.deliverFrame(at: 10)
    display.setActive(true)
    display.deliverFrame(at: 20)
    display.deliverFrame(at: 20.02)
    #expect(display.playbackTiming.count == 3)
    #expect(display.playbackTiming.last?.arrivals.intervals == 1)
    #expect(display.longestGaps.count == 1)
    for second in 21...60 { display.deliverFrame(at: Double(second)) }
    display.deliverFrame(at: 162)
    #expect(display.longestGaps.count == 32)
    #expect(display.longestGaps.contains { $0.endUptimeSeconds == 162 && $0.intervalSeconds == 102 })
}

@Test @MainActor func queuedSyncWaveformStartsBeforeTheNextPlaybackMonitorRefresh() throws {
    let core = try SampleTransport(sampleRate: 8_000)
    core.setBeatLockEnabled(true)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.1, count: 256_000), sampleRate: 8_000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8_000)
    let a = try core.load(asset, deck: .a, grid: grid)
    let b = try core.load(asset, deck: .b, grid: grid)
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 4_000)
    try core.play(deck: .b, generation: b)
    core.processControlsWhileIdle()
    let queued = try #require(core.snapshot())
    #expect(queued.b.phase == .queued)

    let position = DeckWaveformPosition.queued(generation: b, center: 0, playhead: 0, leadIn: nil)
    let display = PerformanceDisplayFrames()
    let waveform = WaveformDisplayClock()
    display.observePlayback(queued)
    waveform.start(on: display, deck: .b) { core.waveformDisplayPosition(deck: .b, generation: b) }
    _ = core.renderOffline(frames: 12_000)
    display.deliverFrame(at: 1)
    #expect(waveform.frame == nil)
    #expect(position.resolve(liveFrame: waveform.frame).playhead == 0)

    _ = core.renderOffline(frames: 1)
    display.deliverFrame(at: 1 + 1.0 / 120)
    let started = try #require(core.snapshot())
    #expect(started.b.lastStartOutputFrame == 16_000)
    #expect(position.resolve(liveFrame: waveform.frame).playhead == 1)
    #expect(display.playbackTiming.last?.playingDecks == [.a])
}

@Test @MainActor func frameDeliverySkipsClientsRemovedDuringTheTickAndDoesNotRetainThem() throws {
    let frames = PerformanceDisplayFrames()
    let first = DisplayFrameProbe()
    var second: DisplayFrameProbe? = DisplayFrameProbe()
    weak var weakSecond = second
    frames.add(first)
    frames.add(try #require(second))
    first.action = { [weak frames, weak second] in
        if let second { frames?.remove(second) }
    }
    frames.deliverFrame(at: 9)
    #expect(first.timestamps == [9])
    #expect(second?.timestamps.isEmpty == true)
    second = nil
    #expect(weakSecond == nil)
    first.action = nil
    var abandoned: DisplayFrameProbe? = DisplayFrameProbe()
    weak var weakAbandoned = abandoned
    frames.add(try #require(abandoned))
    abandoned = nil
    #expect(weakAbandoned == nil)
    frames.deliverFrame(at: 10)
    #expect(first.timestamps == [9, 10])
}

@Test @MainActor func waveformClockJumpsToWrapsAndDoesNotReadAfterRemoval() {
    let frames = PerformanceDisplayFrames()
    let waveform = WaveformDisplayClock()
    let other = DisplayFrameProbe()
    frames.add(other)
    var frame = 20_000.0
    var reads = 0
    waveform.start(on: frames) {
        reads += 1
        return (frame, 48_000, 0)
    }
    frames.deliverFrame(at: 1)
    frame = 250
    frames.deliverFrame(at: 1.005)
    #expect(waveform.frame == 250)
    waveform.stop()
    let completedReads = reads
    frames.deliverFrame(at: 1.01)
    #expect(reads == completedReads)
    #expect(other.timestamps == [1, 1.005, 1.01])
}

@Test @MainActor func retainedWaveformClockClearsPausedPositionBeforeResuming() {
    let display = PerformanceDisplayFrames()
    let clock = WaveformDisplayClock()
    var frame = 100.0
    var reads = 0
    let read = { () -> (Double, Double, UInt64)? in
        reads += 1
        return (frame, 48_000, 0)
    }
    clock.start(on: display, read: read)
    #expect(clock.frame == 100)

    clock.stop()
    display.deliverFrame(at: 1)
    #expect(clock.frame == nil)
    #expect(reads == 1)

    frame = 300
    clock.start(on: display, read: read)
    #expect(clock.frame == 300)
    #expect(reads == 2)
}

@Test func sharedDisplayFrameCadenceUsesTheExistingCaptureLimit() {
    let live = WaveformDisplayCadence.range(isCaptured: false)
    let captured = WaveformDisplayCadence.range(isCaptured: true)
    #expect(live.minimum == 30 && live.maximum == 120 && live.preferred == 120)
    #expect(captured.minimum == 30 && captured.maximum == 60 && captured.preferred == 60)
}

@Test @MainActor func nearbyLiveHotcueMovesOnlyItsOwnWaveformOnTheNextDisplayTick() throws {
    let core = try SampleTransport(sampleRate: 48_000)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.15, count: 96_000), sampleRate: 48_000)
    let a = try core.load(asset, deck: .a, grid: nil, sourceFrame: 4_000, synced: false)
    let b = try core.load(asset, deck: .b, grid: nil, sourceFrame: 8_000, synced: false)
    try core.play(deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    _ = core.renderBusesOffline(frames: 512)

    let display = PerformanceDisplayFrames()
    let left = WaveformDisplayClock()
    let right = WaveformDisplayClock()
    left.start(on: display) { core.waveformDisplayPosition(deck: .a, generation: a) }
    right.start(on: display) { core.waveformDisplayPosition(deck: .b, generation: b) }
    display.deliverFrame(at: 1)
    let peer = try #require(left.frame)
    let original = try #require(right.frame)

    try core.submit(.playingHotcue(original + 1_440, .b, b))
    display.deliverFrame(at: 1.001)
    #expect(right.frame == original)
    let rendered = core.renderBusesOffline(frames: 512)
    let landed = try #require(core.waveformPosition(deck: .b, generation: b)?.frame)
    #expect(landed - original > 1_000 && landed - original < 2_400)
    display.deliverFrame(at: 1 + 1.0 / 120)

    #expect(right.frame == landed)
    #expect(abs((left.frame ?? 0) - peer - 352) < 1e-8)
    #expect(rendered.left.allSatisfy { $0.isFinite && abs($0) > 0.001 })
}

@Test @MainActor func nativeLoadMeasuresInputAndDisplayUntilFirstFrameAfterCompletion() throws {
    let health = PerformanceHealthRecorder()
    let frames = PerformanceDisplayFrames()
    let client = DisplayFrameProbe()
    frames.add(client)
    let start = NativeLoadStage("selection")
    let cpu = try #require(PerformanceHealthRecorder.mainThreadCPUNanoseconds())
    let t = start.uptimeSeconds
    let owner = UUID()
    frames.deliverFrame(at: t - 0.01)
    health.beginLoad(owner, deck: .b, peerPlaying: true, stage: start, selectionCPUNanoseconds: cpu)
    frames.loadRecorder = health
    health.markLoad(owner, "pendingMounted")
    let pendingCPU = try #require(health.report.nativeLoads.last?.mainCPUToPendingMountSeconds)
    health.markLoad(owner, "pendingMounted")
    frames.deliverFrame(at: t + 0.02)
    health.acceptedTouch(at: t - 2, handledAt: t + 1)
    health.acceptedTouch(at: t + 0.03, handledAt: t + 1)
    health.acceptedTouch(at: t + 0.05, handledAt: t + 1)
    health.finishLoad(owner, deck: .b)
    frames.deliverFrame(at: t + 13.02)
    frames.deliverFrame(at: t + 35)
    let load = try #require(health.report.nativeLoads.last)
    #expect(frames.loadRecorder == nil)
    #expect(load.touchEvents == 2)
    #expect(load.mainCPUToPendingMountSeconds == pendingCPU)
    #expect(load.firstDisplayAfterPending == t + 0.02)
    #expect(abs((load.worstDisplayIntervalSeconds ?? 0) - 13) < 0.0001)
    #expect(load.worstDisplayIntervalEndUptimeSeconds == t + 13.02)
    #expect(abs((load.worstTouchToHandlerSeconds ?? 0) - 0.97) < 0.0001)
    #expect(abs((load.worstTouchToNextDisplaySeconds ?? 0) - 12.99) < 0.0001)
}

@Test @MainActor func olderNativeLoadGapsSurviveHistoryRolloverAndReportExport() throws {
    let health = PerformanceHealthRecorder()
    let start = NativeLoadStage("selection")
    let loads = ([13.23, 0.016] + (1...24).map { Double($0) * 0.1 }).map { (owner: UUID(), gap: $0) }
    let dismissalStages = ["browserDismissalStarted", "browserPanelClosed", "browserSearchReleaseStarted",
                           "browserDismissalReturned"]
    for load in loads {
        health.beginLoad(load.owner, deck: .a, peerPlaying: true, stage: start)
        if load.gap == 13.23 {
            for stage in dismissalStages { health.markLoad(load.owner, stage) }
        }
        health.markLoad(load.owner, "pendingMounted")
        health.finishLoad(load.owner, deck: .a)
        #expect(!health.deliveredDuringLoad(at: start.uptimeSeconds + load.gap, previous: start.uptimeSeconds))
    }
    for _ in 0..<16 { health.beginLoad(UUID(), deck: .a, peerPlaying: true, stage: start) }

    let expected = Array(loads.sorted { $0.gap > $1.gap }.prefix(16))
    let report = health.report
    #expect(report.nativeLoads.count == 16)
    #expect(report.nativeLoads.allSatisfy { $0.worstDisplayIntervalSeconds == nil })
    #expect(report.olderNativeLoadsWithLongestDisplayGaps.map(\.owner) == expected.map(\.owner))
    let worst = try #require(report.olderNativeLoadsWithLongestDisplayGaps.first)
    let stageNames = ["selection"] + dismissalStages + ["pendingMounted"]
    #expect(worst.stages.map(\.name) == stageNames)
    #expect(worst.stages.first?.thread == start.thread)
    #expect(worst.worstDisplayIntervalEndUptimeSeconds == start.uptimeSeconds + 13.23)

    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("health.json")
    try report.write(to: url)
    let exported = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let archived = try #require(exported["olderNativeLoadsWithLongestDisplayGaps"] as? [[String: Any]])
    #expect(archived.count == 16)
    #expect(archived.first?["owner"] as? String == worst.owner.uuidString)
    let exportedStages = try #require(archived.first?["stages"] as? [[String: Any]])
    #expect(exportedStages.compactMap { $0["name"] as? String } == stageNames)
}

@Test @MainActor func nativeLoadKeepsTheHandlerForTheTouchWithTheLongestDisplayWait() throws {
    let health = PerformanceHealthRecorder()
    let start = NativeLoadStage("selection")
    let t = start.uptimeSeconds
    let owner = UUID()
    let waveform = UUID()
    health.beginLoad(owner, deck: .a, peerPlaying: true, stage: start)
    health.bindWaveform(waveform, deck: .a, owner: owner)
    health.markLoad(owner, "pendingMounted")
    health.waveformMounted(UUID(), deck: .a)
    health.acceptedTouch(at: t + 0.01, handledAt: t + 0.02)
    health.acceptedTouch(at: t + 0.03, handledAt: t + 0.07)
    #expect(health.deliveredDuringLoad(at: t + 0.10, previous: t))
    #expect(health.report.nativeLoads.last?.firstDisplayAfterWaveform == nil)
    health.waveformMounted(waveform, deck: .a)
    health.acceptedTouch(at: t + 0.11, handledAt: t + 0.16)
    #expect(health.deliveredDuringLoad(at: t + 0.17, previous: t + 0.10))
    health.finishLoad(owner, deck: .a)
    #expect(!health.deliveredDuringLoad(at: t + 0.18, previous: t + 0.17))

    let load = try #require(health.report.nativeLoads.last)
    let slowest = try #require(load.slowestTouchToNextDisplay)
    #expect(load.touchEvents == 3)
    #expect(abs((load.worstTouchToHandlerSeconds ?? 0) - 0.05) < 0.0001)
    #expect(abs((load.worstTouchToNextDisplaySeconds ?? 0) - 0.09) < 0.0001)
    #expect(slowest.inputUptimeSeconds == t + 0.01)
    #expect(slowest.handlerUptimeSeconds == t + 0.02)
    #expect(slowest.displayCallbackUptimeSeconds == t + 0.10)
    #expect(load.worstDisplayIntervalEndUptimeSeconds == t + 0.10)
    #expect(load.firstDisplayAfterPending == t + 0.10)
    #expect(load.firstDisplayAfterWaveform == t + 0.17)
}
