import Foundation
import Observation
import OSLog
import TDJCore

/**
 * Separates vocal audio on the preparation worker.
 */
protocol LiveVocalSeparating {
    func vocals(in input: [Float]) throws -> [Float]
}

/**
 * Supplies playback and metrics without owning output setup.
 */
@MainActor protocol LiveStemPlayback: AnyObject, Sendable {
    var core: SampleTransport { get }
    var callbackSummary: AudioCallbackSummary? { get }
}

extension SpleeterVocalMask: LiveVocalSeparating {}
extension PlaybackController: LiveStemPlayback {}

// One model and serial inference on a worker, so enabling both decks does not
// create competing Core ML models or run inference in the audio callback.
private actor SharedLiveVocalInference {
    static let shared = SharedLiveVocalInference()
    private var separator: SpleeterVocalMask?
    private var clients = 0

    func acquire() { clients += 1 }
    func release() {
        clients = max(0, clients - 1)
        if clients == 0 { separator = nil }
    }

    func vocals(in input: [Float]) throws -> [Float] {
        try Task.checkCancellation()
        if separator == nil { separator = try SpleeterVocalMask() }
        guard let separator else { throw TransportError.invalid }
        return try separator.vocals(in: input)
    }
}

@MainActor final class LiveStemSessions {
    private let sessions = Dictionary(uniqueKeysWithValues: DeckID.allCases.map { ($0, LiveStemExperiment()) })

    subscript(_ deck: DeckID) -> LiveStemExperiment { sessions[deck]! }

    func setEnabled(_ enabled: Bool, playback: any LiveStemPlayback) {
        for session in sessions.values { session.setEnabled(enabled, playback: playback) }
    }

    func reconcile(_ snapshot: PlaybackSnapshot?, playback: any LiveStemPlayback) {
        guard let snapshot else { return }
        for session in sessions.values { session.reconcile(snapshot, playback: playback) }
    }

    func finish(playback: any LiveStemPlayback) async {
        setEnabled(false, playback: playback)
        for session in sessions.values { await session.waitForWorker() }
    }
}

@MainActor @Observable final class LiveStemExperiment {
    enum Mode: Int32, CaseIterable {
        case mix, vocal, instrumental
        var title: String {
            switch self {
            case .mix: "Mix"
            case .vocal: "Vocal"
            case .instrumental: "Inst"
            }
        }
    }

    nonisolated private static let log = Logger(subsystem: "org.generikdj.replica", category: "LiveStems")
    private(set) var deck: DeckID?
    private(set) var mode: Mode = .mix
    private(set) var status = ""
    private(set) var first: UInt64 = 0
    private(set) var end: UInt64 = 0
    private(set) var generation: UInt64 = 0
    private(set) var isEnabled = false
    private(set) var isSeparating = false
    private(set) var isStopping = false
    @ObservationIgnored private var separationTask: Task<Void, Never>?
    @ObservationIgnored private var request: UUID?
    @ObservationIgnored private var pendingSelection: (Mode, DeckID)?
    @ObservationIgnored private let makeSeparator: (@Sendable () throws -> any LiveVocalSeparating)?
    @ObservationIgnored private let windowFrames: UInt64

    init(makeSeparator: (@Sendable () throws -> any LiveVocalSeparating)? = nil,
         windowFrames: UInt64 = UInt64(90 * SpleeterVocalMask.sampleRate)) {
        self.makeSeparator = makeSeparator
        self.windowFrames = max(8192, min(windowFrames, UInt64(90 * SpleeterVocalMask.sampleRate)))
    }

    deinit { separationTask?.cancel() }

    func setEnabled(_ enabled: Bool, playback: any LiveStemPlayback) {
        isEnabled = enabled
        if !enabled { stop(playback: playback) }
    }

    func canSelect(_ mode: Mode, deck: DeckID) -> Bool {
        guard isEnabled, self.deck == nil || self.deck == deck else { return false }
        return mode == .mix || !isStopping
    }

    private func stop(playback: any LiveStemPlayback, preservePending: Bool = false) {
        if !preservePending { pendingSelection = nil }
        mode = .mix
        if let deck { playback.core.setLiveVocalMode(0, deck: deck) }
        separationTask?.cancel()
        isStopping = separationTask != nil
        status = isStopping ? "Stopping separation" : "Original mix"
    }

    func reconcile(_ snapshot: PlaybackSnapshot, playback: any LiveStemPlayback) {
        guard let deck, generation != 0 else { return }
        let state = snapshot[deck]
        if state.generation != generation {
            stop(playback: playback)
            first = 0
            end = 0
            generation = 0
        } else if isEnabled, mode != .mix, separationTask == nil, !isCovered(in: snapshot),
            state.phase != .empty, state.phase != .ended,
            state.sourceFrame.isFinite,
            let asset = playback.core.asset(generation: generation),
            state.sourceFrame + 4096 < Double(asset.frames)
        {
            // Seeking out of a completed final window starts preparation again automatically.
            select(mode, deck: deck, playback: playback)
        }
    }

    func waitForWorker() async { await separationTask?.value }

    func select(_ mode: Mode, deck: DeckID, playback: any LiveStemPlayback) {
        guard isEnabled, self.deck == nil || self.deck == deck else { return }
        if mode == .mix { stop(playback: playback); return }
        let core = playback.core
        guard let snapshot = core.snapshot(), snapshot[deck].phase != .empty,
            snapshot[deck].phase != .ended, snapshot[deck].generation != 0
        else {
            status = "Load a track"
            return
        }
        let selectedGeneration = snapshot[deck].generation
        guard let asset = core.asset(generation: selectedGeneration), !asset.hasStems,
            asset.sampleRate == Double(SpleeterVocalMask.sampleRate)
        else {
            status = "Use a 44.1 kHz track"
            return
        }

        if let _ = separationTask {
            if self.generation == selectedGeneration && !isStopping {
                self.mode = mode
                core.setLiveVocalMode(mode.rawValue, deck: deck)
            } else {
                pendingSelection = (mode, deck)
                stop(playback: playback, preservePending: true)
            }
            return
        }
        if generation == selectedGeneration && isCovered(in: snapshot) && end == asset.frames {
            self.mode = mode
            core.setLiveVocalMode(mode.rawValue, deck: deck)
            status = "Prepared"
            return
        }

        self.deck = deck
        self.mode = mode
        if generation != selectedGeneration {
            first = 0
            end = 0
        }
        generation = selectedGeneration
        core.setLiveVocalMode(mode.rawValue, deck: deck)
        status = "Preparing stems"
        let request = UUID()
        self.request = request
        let before = playback.callbackSummary
        let began = ProcessInfo.processInfo.systemUptime
        let makeSeparator = self.makeSeparator
        let capacityLimit = windowFrames
        isSeparating = true
        separationTask = Task.detached(priority: .utility) { [weak self] in
            if makeSeparator == nil { await SharedLiveVocalInference.shared.acquire() }
            do {
                try Task.checkCancellation()
                let separator = try makeSeparator?()
                let read = try asset.liveVocalReader()
                let sampleRate = UInt64(SpleeterVocalMask.sampleRate)
                let lookahead = min(15 * sampleRate, capacityLimit / 3)
                let back = min(sampleRate, capacityLimit / 8)
                let overlap = 2048
                let stride = SpleeterVocalMask.outputFrames - overlap
                var input = [Float](repeating: 0, count: 2 * SpleeterVocalMask.inputFrames)
                windows: while true {
                    let position = try Self.playhead(core, deck: deck, generation: selectedGeneration)
                    guard position < asset.frames else { throw TransportError.invalid }
                    let first = position > back ? position - back : 0
                    let capacity = min(capacityLimit, asset.frames - first)
                    var offset: UInt64 = 0
                    var previousTail: [Float] = []
                    while offset < capacity {
                        let playhead = try Self.playhead(core, deck: deck, generation: selectedGeneration)
                        // Seek or loop outside the window; re-anchor to the actual track position.
                        if playhead < first || playhead >= first + capacity
                            || playhead > first + offset + lookahead {
                            continue windows
                        }
                        if first + offset > playhead + lookahead {
                            try await Task.sleep(for: .milliseconds(150))
                            continue
                        }
                        let blockBegan = ProcessInfo.processInfo.systemUptime
                        let inputStart = Int64(first + offset) - Int64(SpleeterVocalMask.context * SpleeterVocalMask.hop)
                        try input.withUnsafeMutableBufferPointer { buffer in
                            let destination = buffer.baseAddress!
                            destination.update(repeating: 0, count: buffer.count)
                            let begin = max(0, inputStart)
                            let end = min(Int64(asset.frames), inputStart + Int64(SpleeterVocalMask.inputFrames))
                            var frame = begin
                            while frame < end {
                                try Task.checkCancellation()
                                let count = Int(min(32768, end - frame))
                                try read(UInt64(frame), count, destination.advanced(by: Int(frame - inputStart) * 2))
                                frame += Int64(count)
                            }
                        }
                        var vocals: [Float]
                        if let separator { vocals = try separator.vocals(in: input) }
                        else { vocals = try await SharedLiveVocalInference.shared.vocals(in: input) }
                        guard vocals.count == 2 * SpleeterVocalMask.outputFrames else { throw TransportError.invalid }
                        for index in 0..<previousTail.count {
                            let fade = Float(index / 2) / Float(overlap)
                            vocals[index] = previousTail[index] * (1 - fade) + vocals[index] * fade
                        }
                        let count = Int(min(UInt64(stride), capacity - offset))
                        previousTail = Array(vocals[(2 * stride)...])
                        let current = try Self.playhead(core, deck: deck, generation: selectedGeneration)
                        guard current >= first && current < first + capacity else { continue windows }
                        try Task.checkCancellation()
                        let valid = vocals.withUnsafeBufferPointer { values in
                            let samples = UnsafeBufferPointer(start: values.baseAddress, count: 2 * count)
                            // Publish only after the first chunk is ready. Until then the previous
                            // window stays audible, and the unprepared source uses the original mix.
                            if offset == 0 {
                                return core.publishLiveVocal(deck: deck, generation: selectedGeneration,
                                                             first: first, capacity: capacity, samples: samples)
                            }
                            return core.appendLiveVocal(deck: deck, generation: selectedGeneration,
                                                        first: first, samples: samples)
                        }
                        guard valid else { throw TransportError.invalid }
                        offset += UInt64(count)
                        let blockTime = ProcessInfo.processInfo.systemUptime - blockBegan
                        let elapsed = ProcessInfo.processInfo.systemUptime - began
                        await self?.published(request: request, first: first, end: first + offset,
                                              blockTime: blockTime, elapsed: elapsed)
                    }
                    if first + capacity == asset.frames {
                        break windows
                    }
                    // Bound memory, not track duration. Prepare a new overlapping window
                    // as the playhead approaches the current window's end.
                    while true {
                        let current = try Self.playhead(core, deck: deck, generation: selectedGeneration)
                        if current < first || current >= first + capacity
                            || current + lookahead >= first + capacity { break }
                        try await Task.sleep(for: .milliseconds(150))
                    }
                }
                try Task.checkCancellation()
                await self?.finish(request: request, "Prepared", playback: playback, baseline: before)
            } catch is CancellationError {
                if let self {
                    await self.finish(request: request, "Original mix", playback: playback, baseline: before, reset: true)
                } else { core.setLiveVocalMode(0, deck: deck) }
            } catch {
                Self.log.error("Separation stopped: \(String(describing: error), privacy: .public)")
                let thermal = ProcessInfo.processInfo.thermalState
                let message = thermal == .serious || thermal == .critical ? "Stopped · iPad hot" : "Stopped · original mix"
                if let self {
                    await self.finish(request: request, message, playback: playback, baseline: before, reset: true)
                } else { core.setLiveVocalMode(0, deck: deck) }
            }
            if makeSeparator == nil { await SharedLiveVocalInference.shared.release() }
        }
    }

    nonisolated private static func playhead(_ core: SampleTransport, deck: DeckID, generation: UInt64) throws -> UInt64 {
        try Task.checkCancellation()
        let thermal = ProcessInfo.processInfo.thermalState
        guard thermal != .serious && thermal != .critical,
            let snapshot = core.snapshot(), snapshot[deck].generation == generation,
            snapshot[deck].phase != .empty, snapshot[deck].phase != .ended,
            snapshot[deck].sourceFrame.isFinite
        else { throw CancellationError() }
        return UInt64(max(0, snapshot[deck].sourceFrame))
    }

    private func published(request: UUID, first: UInt64, end: UInt64, blockTime: Double, elapsed: Double) {
        guard self.request == request, isEnabled, !isStopping else { return }
        self.first = first
        self.end = end
        status = String(format: "Chunk %.1fs", blockTime)
        Self.log.info("Processed chunk in \(blockTime, privacy: .public)s, elapsed \(elapsed, privacy: .public)s")
    }

    private func finish(
        request: UUID, _ message: String, playback: any LiveStemPlayback, baseline: AudioCallbackSummary?,
        reset: Bool = false
    ) {
        guard self.request == request else { return }
        if reset {
            mode = .mix
            if let deck { playback.core.setLiveVocalMode(0, deck: deck) }
        }
        self.request = nil
        separationTask = nil
        isSeparating = false
        isStopping = false
        status = message
        if let baseline, let now = playback.callbackSummary {
            Self.log.info("""
                Callback changes: overruns \(now.deadlineOverruns &- baseline.deadlineOverruns), timestamp gaps \(now.timestampGaps &- baseline.timestampGaps), render failures \(now.renderFailures &- baseline.renderFailures)
                """)
        }
        if let pending = pendingSelection {
            pendingSelection = nil
            if isEnabled { select(pending.0, deck: pending.1, playback: playback) }
        }
    }

    func isCovered(in snapshot: PlaybackSnapshot?) -> Bool {
        guard let deck, let current = snapshot?[deck], current.generation == generation else { return false }
        return current.sourceFrame >= Double(first) && current.sourceFrame + 4096 < Double(end)
    }
}
