import QuartzCore
import SwiftUI

#if os(iOS)
import UIKit
#endif

enum WaveformDisplayCadence {
    static func range(isCaptured: Bool) -> CAFrameRateRange {
        let maximum: Float = isCaptured ? 60 : 120
        return .init(minimum: 30, maximum: maximum, preferred: maximum)
    }
}

@MainActor protocol PerformanceDisplayFrameClient: AnyObject {
    func displayFrame(at time: Double)
}

struct PerformanceDisplayFrameTiming: Codable, Sendable {
    private(set) var intervals = 0
    private(set) var totalIntervalSeconds = 0.0
    private(set) var maximumIntervalSeconds = 0.0
    private(set) var intervalsAtLeast50Milliseconds = 0

    mutating func record(_ interval: Double) {
        intervals += 1
        totalIntervalSeconds += interval
        maximumIntervalSeconds = max(maximumIntervalSeconds, interval)
        if interval >= 0.05 { intervalsAtLeast50Milliseconds += 1 }
    }
}

struct ScrollingWaveformTiming: Codable, Sendable {
    private(set) var single = PerformanceDisplayFrameTiming()
    private(set) var multiple = PerformanceDisplayFrameTiming()

    mutating func record(_ interval: Double, waveformCount: Int) {
        if waveformCount == 1 { single.record(interval) }
        if waveformCount > 1 { multiple.record(interval) }
    }
}

@MainActor final class PerformanceDisplayFrames {
    private final class Subscription {
        weak var client: (any PerformanceDisplayFrameClient)?
        init(_ client: any PerformanceDisplayFrameClient) { self.client = client }
    }

    private var subscriptions: [Subscription] = []
    private var isActive = true
    private var isCaptured: Bool
    private var lastDelivery: Double?
    private var lastWaveformCount = 0
    private(set) var timing = PerformanceDisplayFrameTiming()
    private(set) var waveformTiming = ScrollingWaveformTiming()

    #if os(iOS)
    private var link: CADisplayLink?

    @MainActor private final class DisplayLinkTarget: NSObject {
        weak var frames: PerformanceDisplayFrames?
        init(_ frames: PerformanceDisplayFrames) { self.frames = frames }

        @objc func tick(_ link: CADisplayLink) {
            if let frames { frames.deliverFrame(at: link.targetTimestamp, deliveredAt: CACurrentMediaTime()) }
            else { link.invalidate() }
        }
    }
    #endif

    init(isCaptured: Bool = false) { self.isCaptured = isCaptured }

    func add(_ client: any PerformanceDisplayFrameClient) {
        guard !subscriptions.contains(where: { $0.client === client }) else { return }
        subscriptions.append(Subscription(client))
        if client is WaveformDisplayClock { lastWaveformCount = 0 }
        updateLink()
    }

    func remove(_ client: any PerformanceDisplayFrameClient) {
        guard let index = subscriptions.firstIndex(where: { $0.client === client }) else { return }
        subscriptions.remove(at: index).client = nil
        if client is WaveformDisplayClock { lastWaveformCount = 0 }
        updateLink()
    }

    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        if active { subscriptions.removeAll { $0.client == nil } }
        updateLink()
    }

    func setCaptured(_ captured: Bool) {
        guard captured != isCaptured else { return }
        isCaptured = captured
        #if os(iOS)
        link?.preferredFrameRateRange = WaveformDisplayCadence.range(isCaptured: captured)
        #endif
    }

    func deliverFrame(at time: Double, deliveredAt: Double? = nil) {
        guard isActive, !subscriptions.isEmpty else { return }
        let delivery = deliveredAt ?? time
        let previousDelivery = lastDelivery
        lastDelivery = delivery
        var needsCleanup = false
        var waveformCount = 0
        for subscription in subscriptions {
            guard isActive else { break }
            if let client = subscription.client {
                if client is WaveformDisplayClock { waveformCount += 1 }
                client.displayFrame(at: time)
            } else { needsCleanup = true }
        }
        if let previousDelivery, delivery > previousDelivery {
            let interval = delivery - previousDelivery
            timing.record(interval)
            if lastWaveformCount == waveformCount {
                waveformTiming.record(interval, waveformCount: waveformCount)
            }
        }
        lastWaveformCount = waveformCount
        if needsCleanup {
            subscriptions.removeAll { $0.client == nil }
            updateLink()
        }
    }

    private func updateLink() {
        if !isActive || subscriptions.isEmpty { lastDelivery = nil }
        #if os(iOS)
        if isActive && !subscriptions.isEmpty {
            guard link == nil else { return }
            let target = DisplayLinkTarget(self)
            let link = CADisplayLink(target: target, selector: #selector(DisplayLinkTarget.tick(_:)))
            link.preferredFrameRateRange = WaveformDisplayCadence.range(isCaptured: isCaptured)
            self.link = link
            link.add(to: .main, forMode: .common)
        } else {
            link?.invalidate()
            link = nil
        }
        #endif
    }
}

private struct PerformanceDisplayFramesKey: EnvironmentKey {
    static let defaultValue: PerformanceDisplayFrames? = nil
}

extension EnvironmentValues {
    var performanceDisplayFrames: PerformanceDisplayFrames? {
        get { self[PerformanceDisplayFramesKey.self] }
        set { self[PerformanceDisplayFramesKey.self] = newValue }
    }
}

@MainActor final class WaveformDisplayClock: ObservableObject, PerformanceDisplayFrameClient {
    @Published private(set) var frame: Double?
    private var frames: PerformanceDisplayFrames?
    private var read: (() -> (frame: Double, framesPerSecond: Double, jumpRevision: UInt64)?)?
    private var previousTime: Double?
    private var previousJumpRevision: UInt64?

    func start(
        on frames: PerformanceDisplayFrames, read: @escaping () -> (frame: Double, framesPerSecond: Double, jumpRevision: UInt64)?
    ) {
        disconnect()
        self.frames = frames
        self.read = read
        let sample = read()
        frame = sample?.frame
        previousJumpRevision = sample?.jumpRevision
        frames.add(self)
    }

    func setCaptured(_ captured: Bool) {
        frames?.setCaptured(captured)
    }

    func displayFrame(at time: Double) {
        defer { previousTime = time }
        guard let sample = read?() else { return }
        var next = sample.frame
        if sample.jumpRevision == previousJumpRevision, let frame, let previousTime {
            let elapsed = time - previousTime
            let distance = sample.frame - frame
            let step = elapsed * sample.framesPerSecond
            // Advance between audio buffers. Apply a wrap or seek immediately.
            if elapsed > 0, elapsed < 0.05, step * distance > 0,
               abs(distance) <= abs(sample.framesPerSecond) * 0.05 {
                next = frame + (abs(step) < abs(distance) ? step : distance)
            }
        }
        previousJumpRevision = sample.jumpRevision
        if frame != next { frame = next }
    }

    func stop() {
        disconnect()
        if frame != nil { frame = nil }
    }

    private func disconnect() {
        frames?.remove(self)
        frames = nil
        previousTime = nil
        previousJumpRevision = nil
        read = nil
    }
}

@MainActor final class PanelDragFrames: PerformanceDisplayFrameClient {
    private var frames: PerformanceDisplayFrames?
    private var pending: Double?
    private var apply: ((Double) -> Void)?

    func move(to position: Double, on sharedFrames: PerformanceDisplayFrames?, apply: @escaping (Double) -> Void) {
        guard let displayFrames = sharedFrames ?? frames ?? standaloneFrames else {
            apply(position)
            return
        }
        if frames === displayFrames {
            self.apply = apply
            pending = position
        } else {
            stop()
            self.apply = apply
            frames = displayFrames
            displayFrames.add(self)
            apply(position)
        }
    }

    func displayFrame(at time: Double) {
        guard let position = pending else { return }
        pending = nil
        apply?(position)
    }

    func stop() {
        frames?.remove(self)
        frames = nil
        pending = nil
        apply = nil
    }

    private var standaloneFrames: PerformanceDisplayFrames? {
        #if os(iOS)
            UIDevice.current.userInterfaceIdiom == .pad ? PerformanceDisplayFrames() : nil
        #else
            nil
        #endif
    }
}
