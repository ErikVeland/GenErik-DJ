import Foundation
import Observation
import TDJInterface
import TDJRuntimeChecks

#if canImport(UIKit)
    import UIKit
    import Darwin
#endif

@MainActor @Observable final class AudioCheckModel {
    enum Phase: Equatable { case ready, running, stopping, passed, failed, cancelled }
    private(set) var phase = Phase.ready
    private(set) var progress = "Choose a check to begin."
    private(set) var shareURLs: [URL] = []
    private(set) var runDirectory: URL?
    private(set) var liveReplica: ReplicaModel?
    private(set) var panelLayout = AudioCheckPanelLayout.fxAFilterB
    @ObservationIgnored private var displayObservationError: String?
    #if canImport(UIKit)
        @ObservationIgnored private var displayProbe: AudioCheckDisplayProbe?
    #endif
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var handledLaunchRequest = false

    var busy: Bool { phase == .running || phase == .stopping }

    func becameActive(arguments: [String] = ProcessInfo.processInfo.arguments) {
        guard !handledLaunchRequest else { return }
        handledLaunchRequest = true
        do {
            if let request = try AudioRuntimeCheckLaunch.parse(arguments: arguments) {
                start(
                    preset: request,
                    controlConfiguration: try AudioRuntimeControlConfiguration.parse(arguments: arguments))
            }
        } catch {
            phase = .failed
            progress = error.localizedDescription
        }
    }

    func start(preset: AudioRuntimeCheckLaunch, controlConfiguration: AudioRuntimeControlConfiguration = .init()) {
        let sequential = preset.sequential
        let liveInterface = preset.liveInterface
        guard !busy else { return }
        shareURLs = []
        displayObservationError = nil
        panelLayout = .fxAFilterB
        do {
            let parent = URL.documentsDirectory.appendingPathComponent("GenErikDJ-AudioChecks", isDirectory: true)
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            let directory = parent.appendingPathComponent(
                "run-\(Int(Date.now.timeIntervalSince1970))-\(UUID().uuidString)", isDirectory: true)
            // The runner creates this unique child. Never reuse or overwrite an earlier run.
            runDirectory = directory
            phase = .running
            progress = "Preparing the check…"
            #if canImport(UIKit)
                let previousIdleTimer = UIApplication.shared.isIdleTimerDisabled
                UIApplication.shared.isIdleTimerDisabled = true
            #endif
            task = Task(priority: .userInitiated) { @MainActor [weak self] in
                defer {
                    #if canImport(UIKit)
                        UIApplication.shared.isIdleTimerDisabled = previousIdleTimer
                    #endif
                    self?.task = nil
                }
                do {
                    let outcome = try await AudioRuntimeChecks.run(
                        outputDirectory: directory, seconds: preset.durationSeconds, sequential: sequential,
                        keylockStress: preset.keylockStress, fixtureSampleRate: preset.fixtureSampleRate,
                        searchCatalogTracks: 115219, controlConfiguration: controlConfiguration,
                        presentation: liveInterface
                            ? .init(modelReady: { [weak self] replica in
                                self?.displayReplica(replica, directory: directory, preset: preset)
                            }) : nil
                    ) { [weak self] update in self?.progress = String(update.prefix(320)) }
                    self?.shareURLs = Self.existing([
                        outcome.resultURL, outcome.recordingURL,
                        directory.appendingPathComponent("ui-frame-observations.json"),
                    ])
                    let observationsSaved = self?.displayObservationError == nil
                    self?.phase = outcome.passed && observationsSaved ? .passed : .failed
                    self?.progress =
                        !observationsSaved
                        ? "Audio finished, but screen timing could not be saved."
                        : outcome.passed
                            ? "The check passed. Results and recorded audio are ready to share."
                            : "The check found failures. Share the results and recording for review."
                } catch {
                    let cancelled = error is CancellationError || Task.isCancelled
                    self?.shareURLs = Self.existing([
                        directory.appendingPathComponent("failure.json"),
                        directory.appendingPathComponent("keylock-stress-configuration.json"),
                        directory.appendingPathComponent("fixture-source-configuration.json"),
                        directory.appendingPathComponent("ui-frame-observations.json"),
                    ])
                    self?.phase = cancelled ? .cancelled : .failed
                    self?.progress =
                        cancelled
                        ? "The check was cancelled. Any failure report is ready to share." : error.localizedDescription
                }
            }
        } catch {
            phase = .failed
            progress = error.localizedDescription
        }
    }

    func cancel() {
        guard phase == .running else { return }
        phase = .stopping
        progress = "Stopping audio and saving available results…"
        task?.cancel()
    }

    private func displayReplica(_ replica: ReplicaModel?, directory: URL, preset: AudioRuntimeCheckLaunch) {
        if let replica {
            liveReplica = replica
            #if canImport(UIKit)
                if ProcessInfo.processInfo.arguments.contains("--count-subscriptions") {
                    Task { @MainActor [weak replica, weak self] in
                        for index in 1...8 {
                            try await Task.sleep(for: .seconds(8))
                            guard let replica, self?.liveReplica === replica else { return }
                            let values = SubscriptionCounts.read(replica)
                            let url = directory.appendingPathComponent("subscriptions-\(index).json")
                            try await Task.detached { try JSONEncoder().encode(values).write(to: url, options: .atomic) }.value
                        }
                    }
                }
            #endif
            #if canImport(UIKit)
                displayProbe = AudioCheckDisplayProbe(
                    panelMotion: preset.panelMotion, updatePanels: { [weak self] layout in self?.panelLayout = layout }
                ) { [weak replica] in replica?.playbackSnapshot?.outputFrame }
                if displayProbe?.panelMotionClockValid == false {
                    displayObservationError = "Panel-motion clock is unavailable."
                }
            #endif
        } else {
            #if canImport(UIKit)
                if let displayProbe {
                    let report = AudioCheckDisplayReport(
                        preset: preset.rawValue, metrics: displayProbe.finish(),
                        panelMotion: displayProbe.panelMotionSummary, stallSamples: displayProbe.stallSamples)
                    do {
                        let encoder = JSONEncoder()
                        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                        try encoder.encode(report).write(
                            to: directory.appendingPathComponent("ui-frame-observations.json"), options: .atomic)
                        if report.metrics.callbacks == 0 {
                            displayObservationError = "No display callbacks were measured."
                        }
                    } catch { displayObservationError = error.localizedDescription }
                }
                displayProbe = nil
            #endif
            liveReplica = nil
        }
    }

    private static func existing(_ urls: [URL]) -> [URL] {
        urls.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    deinit { task?.cancel() }
}

#if canImport(UIKit)

    private final class DisplayStallSampler: @unchecked Sendable {
        struct Sample: Encodable {
            let lastDisplayTicks: UInt64
            let sampledTicks: UInt64
            let frames: [String]
        }

        private let thread: mach_port_t
        private let stackTop: UInt64
        private let stackBottom: UInt64
        private let threshold: UInt64
        private let lock = NSLock()
        private var lastDisplay = mach_absolute_time()
        private let queue = DispatchQueue(label: "AudioCheck.displayStalls", qos: .utility)
        private let timer: DispatchSourceTimer
        private var samples: [Sample] = []

        @MainActor init(scale: Double) {
            thread = mach_thread_self()
            let current = pthread_self()
            stackTop = UInt64(UInt(bitPattern: pthread_get_stackaddr_np(current)))
            stackBottom = stackTop - UInt64(pthread_get_stacksize_np(current))
            threshold = UInt64(250_000_000 / scale)
            timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + .milliseconds(250), repeating: .milliseconds(100))
            timer.setEventHandler { [weak self] in self?.sample() }
            timer.resume()
        }

        deinit {
            timer.cancel()
            mach_port_deallocate(mach_task_self_, thread)
        }

        func display(_ ticks: UInt64) {
            lock.withLock { lastDisplay = ticks }
        }

        func finish() -> [Sample] {
            timer.cancel()
            return queue.sync { samples }
        }

        private func sample() {
            let last = lock.withLock { lastDisplay }
            let now = mach_absolute_time()
            guard now >= last, now - last >= threshold else { return }
            var state = arm_thread_state64_t()
            var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: state) / 4)
            let code = withUnsafeMutablePointer(to: &state) { pointer in
                pointer.withMemoryRebound(to: natural_t.self, capacity: Int(count)) {
                    thread_get_state(thread, thread_state_flavor_t(ARM_THREAD_STATE64), $0, &count)
                }
            }
            guard code == KERN_SUCCESS else { return }
            // The main thread keeps running. Stop if its frame chain changes during the sample.
            var frames = [state.__pc, state.__lr]
            var fp = state.__fp
            while frames.count < 32, fp >= stackBottom, fp <= stackTop - 16, fp % 16 == 0 {
                var pair: (UInt64, UInt64) = (0, 0)
                var bytes: vm_size_t = 0
                let result = withUnsafeMutablePointer(to: &pair) {
                    vm_read_overwrite(mach_task_self_, UInt(fp), 16, UInt(bitPattern: $0), &bytes)
                }
                guard result == KERN_SUCCESS, bytes == 16, pair.0 > fp else { break }
                frames.append(pair.1)
                fp = pair.0
            }
            guard lock.withLock({ lastDisplay == last }) else { return }
            let sample = Sample(lastDisplayTicks: last, sampledTicks: now, frames: frames.map(Self.symbol))
            if samples.count < 256 {
                samples.append(sample)
            } else if let index = samples.indices.min(by: { duration($0) < duration($1) }),
                      now - last > duration(index) {
                samples[index] = sample
            }
        }

        private func duration(_ index: Int) -> UInt64 {
            samples[index].sampledTicks - samples[index].lastDisplayTicks
        }

        private static func symbol(_ address: UInt64) -> String {
            var info = Dl_info()
            guard let pointer = UnsafeRawPointer(bitPattern: UInt(address)), dladdr(pointer, &info) != 0,
                  let path = info.dli_fname, let base = info.dli_fbase else { return "unknown" }
            let image = URL(fileURLWithPath: String(cString: path)).lastPathComponent
            let offset = address - UInt64(UInt(bitPattern: base))
            return image + "+" + String(offset, radix: 16) + " " + (info.dli_sname.map { String(cString: $0) } ?? "")
        }
    }

    @MainActor private enum SubscriptionCounts {
        static func read(_ model: ReplicaModel) -> [String: Int] {
            var counts: [String: Int] = [:]
            func inspect(_ object: Any, _ path: String, depth: Int) {
                for field in Mirror(reflecting: object).children {
                    guard let label = field.label else { continue }
                    let name = path + "." + label
                    if let registrar = field.value as? ObservationRegistrar {
                        var current: Any = registrar
                        for key in ["extent", "context", "state", "buffer"] {
                            if let next = Mirror(reflecting: current).descendant(key) { current = next }
                        }
                        let mirror = Mirror(reflecting: current)
                        guard let header = mirror.superclassMirror?.descendant("header") ?? mirror.descendant("header")
                        else { counts[name] = -1; continue }
                        let state = Mirror(reflecting: header)
                        if let entries = state.descendant("observations") {
                            counts[name] = Mirror(reflecting: entries).children.count
                        }
                        if let table = state.descendant("lookups") {
                            for entry in Mirror(reflecting: table).children {
                                let pair = Mirror(reflecting: entry.value)
                                if let key = pair.descendant("key"), let value = pair.descendant("value") {
                                    let n = Mirror(reflecting: value).children.count
                                    if n >= 5 { counts[name + "." + String(describing: key)] = n }
                                }
                            }
                        }
                    } else if depth < 3 && (field.value is any Observable || label == "controlDisplay") {
                        inspect(field.value, name, depth: depth + 1)
                    }
                }
            }
            inspect(model, "model", depth: 0)
            return counts
        }
    }

    private struct AudioCheckDisplayReport: Encodable {
        let format = "generik-dj.live-interface-observations/v1"
        let sourceFingerprint =
            Bundle.main.object(forInfoDictionaryKey: "TDJValidationSourceSHA256") as? String ?? "unrecorded"
        let operatingSystem = ProcessInfo.processInfo.operatingSystemVersionString
        let hardwareOutputSilenced = true
        let layout =
            "ReplicaView with read-only controls. Static ui60 shows FX on A and filter on B; panelMotion records the requested drawer sequence in the explicit panel modes."
        let preset: String
        let metrics: AudioCheckDisplayMetrics
        let panelMotion: AudioCheckPanelMotionMetrics?
        let stallSamples: [DisplayStallSampler.Sample]?
    }

    @MainActor private final class AudioCheckDisplayTarget: NSObject {
        weak var owner: AudioCheckDisplayProbe?
        @objc func tick(_ link: CADisplayLink) {
            guard let owner else {
                link.invalidate()
                return
            }
            owner.observe(link)
        }
    }

    @MainActor private final class AudioCheckDisplayProbe {
        private let target = AudioCheckDisplayTarget()
        private var link: CADisplayLink?
        private let sampler: DisplayStallSampler?
        private(set) var stallSamples: [DisplayStallSampler.Sample]?
        private var observations: AudioCheckDisplayAccumulator
        private var motion: AudioCheckPanelMotionAccumulator?
        private let motionRequested: Bool
        private let startedMachTicks: UInt64
        private let nanosecondsPerMachTick: Double?
        private let updatePanels: @MainActor (AudioCheckPanelLayout) -> Void
        private let readOutputFrame: @MainActor () -> UInt64?
        init(
            panelMotion: Bool, updatePanels: @escaping @MainActor (AudioCheckPanelLayout) -> Void,
            readOutputFrame: @escaping @MainActor () -> UInt64?
        ) {
            var timebase = mach_timebase_info_data_t()
            let status = mach_timebase_info(&timebase)
            let scale =
                status == KERN_SUCCESS && timebase.denom > 0 ? Double(timebase.numer) / Double(timebase.denom) : nil
            let validScale = scale.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            nanosecondsPerMachTick = validScale
            sampler = ProcessInfo.processInfo.arguments.contains("--sample-display-stalls")
                ? validScale.map { DisplayStallSampler(scale: $0) } : nil
            observations = AudioCheckDisplayAccumulator(nanosecondsPerMachTick: validScale)
            motion = panelMotion ? AudioCheckPanelMotionAccumulator() : nil
            motionRequested = panelMotion
            startedMachTicks = mach_absolute_time()
            self.updatePanels = updatePanels
            self.readOutputFrame = readOutputFrame
            target.owner = self
            let link = CADisplayLink(target: target, selector: #selector(AudioCheckDisplayTarget.tick(_:)))
            self.link = link
            link.add(to: .main, forMode: .common)
        }
        func observe(_ link: CADisplayLink) {
            let arrivalMachTicks = mach_absolute_time()
            sampler?.display(arrivalMachTicks)
            observations.observe(
                timestamp: link.timestamp, expectedInterval: link.targetTimestamp - link.timestamp,
                outputFrame: readOutputFrame(), arrivalMachTicks: arrivalMachTicks)
            if motionRequested, let scale = nanosecondsPerMachTick, arrivalMachTicks >= startedMachTicks {
                let elapsed = Double(arrivalMachTicks - startedMachTicks) * scale / 1_000_000_000
                if let layout = motion?.observe(elapsedSeconds: elapsed, arrivalMachTicks: arrivalMachTicks) {
                    updatePanels(layout)
                }
            }
        }
        var panelMotionClockValid: Bool { !motionRequested || nanosecondsPerMachTick != nil }
        var panelMotionSummary: AudioCheckPanelMotionMetrics? { motion?.summary }
        func finish() -> AudioCheckDisplayMetrics {
            link?.invalidate()
            link = nil
            stallSamples = sampler?.finish()
            return observations.summary
        }
    }
#endif
