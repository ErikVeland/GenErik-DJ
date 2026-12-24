import AVFoundation
import CTDJAudioSource
import Foundation
import os
import TDJCore
#if os(iOS)
    import UIKit
#endif

public enum AudioOutputRoute: String, CaseIterable, Sendable {
    case stereoMaster, masterAndHeadphones

    func format(sampleRate: Double, device: String? = nil) throws -> AVAudioFormat {
        switch self {
        case .stereoMaster:
            guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
                throw TransportError.invalid
            }
            return format
        case .masterAndHeadphones:
            if device == "Z1" {
                let labels = [kAudioChannelLabel_Left, kAudioChannelLabel_Right,
                              kAudioChannelLabel_Discrete_2, kAudioChannelLabel_Discrete_3]
                let channels = AudioChannelLayout.allocate(maximumDescriptions: labels.count)
                defer { free(channels.unsafeMutablePointer) }
                channels.unsafeMutablePointer.pointee.mChannelLayoutTag = kAudioChannelLayoutTag_UseChannelDescriptions
                channels.unsafeMutablePointer.pointee.mNumberChannelDescriptions = UInt32(labels.count)
                for (index, label) in labels.enumerated() {
                    channels[index] = AudioChannelDescription(mChannelLabel: label, mChannelFlags: [], mCoordinates: (0, 0, 0))
                }
                return AVAudioFormat(standardFormatWithSampleRate: sampleRate,
                                     channelLayout: AVAudioChannelLayout(layout: channels.unsafePointer))
            }
            guard let layout = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | 4) else {
                throw TransportError.invalid
            }
            return AVAudioFormat(standardFormatWithSampleRate: sampleRate, channelLayout: layout)
        }
    }
}

@MainActor public final class PlaybackController {
    public let core: SampleTransport
    var recoveryRevisions: [DeckID: UInt64] = [:]
    var recoveryAwaitedCommands: Set<UInt64> = []
    var recoveryAcknowledgements: [UInt64: TransportAcknowledgement] = [:]
    public private(set) var generations: [DeckID: UInt64] = [:]
    private var primaryKeylockDefault = true
    private var keylockPreference: [DeckID: Bool] = [:]
    private var ejectCommits: [UInt64: (DeckID, () -> Void)] = [:]
    private var pendingKeylock: [UInt64: (DeckID, Bool)] = [:]
    private var latestKeylock: [DeckID: UInt64] = [:]
    private enum CueSelection {
        case set(Bool), toggle
    }
    private enum ControlValue {
        case mixer(MixerParameter, Double, DeckID)
        case cue(DeckID, CueSelection)
        case eq(DeckID, MixerEQUpdate)
        case filter(DeckID, x: Double?, y: Double?, enabled: Bool?)
        case effect(Int, Int, Double, Double, Bool, DeckID, synced: Bool, dottedDelay: Bool)
        case gridMetronome(Double?, DeckID, UInt64)

        enum Lane: Equatable {
            case mixer(MixerParameter, DeckID?)
            case cue(DeckID)
            case eq(DeckID)
            case filter(DeckID)
            case effect(Int, DeckID)
            case gridMetronome(DeckID)
        }

        var lane: Lane {
            switch self {
            case .mixer(let parameter, _, let deck):
                switch parameter {
                case .crossfader, .master, .monitor, .cueBlend: return .mixer(parameter, nil)
                default: return .mixer(parameter, deck)
                }
            case .cue(let deck, _): return .cue(deck)
            case .eq(let deck, _): return .eq(deck)
            case .filter(let deck, _, _, _): return .filter(deck)
            case .effect(_, let slot, _, _, _, let deck, _, _): return .effect(slot, deck)
            case .gridMetronome(_, let deck, _): return .gridMetronome(deck)
            }
        }

        func replacing(_ earlier: ControlValue) -> ControlValue? {
            switch (self, earlier) {
            case (.cue(let deck, .toggle), .cue(_, .set(let selected))):
                return .cue(deck, .set(!selected))
            case (.cue(_, .toggle), .cue(_, .toggle)):
                return nil
            case (.eq(let deck, let eq), .eq(_, let previous)):
                return .eq(deck, eq.replacing(previous))
            case (.filter(let deck, let x, let y, let enabled), .filter(_, let previousX, let previousY, let previousEnabled)):
                return .filter(deck, x: x ?? previousX, y: y ?? previousY, enabled: enabled ?? previousEnabled)
            default:
                return self
            }
        }

        func submit(to core: SampleTransport) throws {
            switch self {
            case .mixer(let parameter, let value, let deck):
                try core.setMixer(parameter, value: value, deck: deck)
            case .cue(let deck, .set(let selected)):
                try core.setMixer(.cue, value: selected ? 1 : 0, deck: deck)
            case .cue(let deck, .toggle):
                try core.toggleHeadphoneCue(deck: deck)
            case .eq(let deck, let eq):
                try core.setEQ(deck: deck, low: eq.low, mid: eq.mid, high: eq.high)
            case .filter(let deck, let x, let y, let enabled):
                try core.setFilter(deck: deck, x: x, y: y, enabled: enabled)
            case .effect(let kind, let slot, let x, let y, let enabled, let deck, let synced, let dottedDelay):
                try core.setEffect(
                    kind, slot: slot, x: x, y: y, enabled: enabled, deck: deck, synced: synced, dottedDelay: dottedDelay)
            case .gridMetronome(let offset, let deck, let generation):
                guard core.snapshot()?[deck].generation == generation else { return }
                try core.setGridMetronome(offset: offset, deck: deck, generation: generation)
            }
        }
    }
    private var crossfaderAssignments: [DeckID: CrossfaderAssignment] = [:]
    private var pendingControlValues: [ControlValue] = []
    private var pendingTransport: [SourceLane: TrackedSource] = [:]
    private var touchAfterRelease: [DeckID: SourceControl] = [:]
    private struct SliceSource {
        let generation: UInt64
        let ordinaryFreeze: Bool
        var liftedDuringFreezePlay = false
    }
    private var preparingSliceSources: [DeckID: SliceSource] = [:]
    private var slicePreparationPlays: [DeckID: UInt64] = [:]
    public private(set) var outputActive = false
    var headphoneCueReadback: ((UInt32) -> Void)?
    #if os(macOS)
        private var timingActivity: PlaybackTimingActivity?

        func setClockedReplayOutput(_ active: Bool) {
            precondition(offline && engine == nil && nativeSource == nil)
            outputActive = active
        }
    #endif
    public var playbackTimingActivityActive: Bool? {
        #if os(macOS)
            timingActivity != nil
        #else
            nil
        #endif
    }
    public let offline: Bool
    private let validationMode: Bool
    private let callbackMetrics: AudioCallbackMetrics?
    public var callbackSummary: AudioCallbackSummary? { callbackMetrics?.summary() }
    public var sourceThreadCPUTracing: Bool { callbackMetrics?.tracesThreadCPU == true }
    public private(set) var outputRoute: AudioOutputRoute = .stereoMaster
    public private(set) var automaticOutputDevice: String?
    private var originalZ1OutputID: String?
    private var requestedOutputRoute: AudioOutputRoute = .stereoMaster
    var s4MK3DirectAudioEnabled = false {
        didSet {
            #if os(iOS)
                if !offline { updateOutputDevice(Self.currentAudioOutputs) }
            #endif
        }
    }

    private func automaticAudioDevice(_ outputs: [AudioOutputDevice]) -> String? {
        guard outputs.count == 1, let device = outputs.first else { return nil }
        if s4MK3DirectAudioEnabled, device.isS4MK3Direct { return "S4 Mk3" }
        return device.automaticSplitOutputName
    }

    func updateOutputDevice(_ outputs: [AudioOutputDevice]) {
        automaticOutputDevice = automaticAudioDevice(outputs)
        originalZ1OutputID = Self.originalZ1OutputID(in: outputs)
        outputRoute = automaticOutputDevice != nil ? .masterAndHeadphones : requestedOutputRoute
    }

    private static func originalZ1OutputID(in outputs: [AudioOutputDevice]) -> String? {
        guard outputs.count == 1, let output = outputs.first, output.automaticSplitOutputName == "Z1"
        else { return nil }
        return output.uid ?? ""
    }
    public func setOutputRoute(_ route: AudioOutputRoute) throws {
        guard automaticOutputDevice == nil else { return }
        guard route != outputRoute else { return }
        guard recorder == nil, recordingStartTask == nil else {
            throw TransportError.cache("Stop recording before changing audio routing.")
        }
        let state = core.snapshot()
        guard !outputActive, outputStartTask == nil, state?.anyDeckActive != true else {
            throw TransportError.cache("Stop playback before changing audio routing.")
        }
        stopAudio()
        discardOutputGraph()
        requestedOutputRoute = route
        outputRoute = route
    }
    private var recorder: SetRecorder?
    private var recordingRegisteredGenerations: Set<String> = []
    private struct RecordingTrackMetadata {
        let deck: DeckID
        let generation: UInt64
        let artist: String
        let title: String
        let guid: UInt64?
        var key: String { "\(deck.rawValue):\(generation)" }
    }
    private var latestRecordingTracks: [DeckID: RecordingTrackMetadata] = [:]
    private var startingRecordingTracks: [String: RecordingTrackMetadata] = [:]
    private var recordingStartTask: Task<Void, Error>?
    private var recordingStartShouldStop = false
    var recordingPreparedCheckpoint: (() async -> Void)?
    private var recordingFinishTask: Task<Void, Never>?
    public private(set) var recordingFinishing = false
    public private(set) var recordingError: String?
    public var isRecording: Bool { recorder != nil && !recordingFinishing }

    public func startRecording(directory: URL, location: String = "") async throws {
        if let recordingStartTask {
            try await recordingStartTask.value
            return
        }
        guard recorder == nil, !recordingFinishing else { return }
        recordingError = nil
        recordingRegisteredGenerations.removeAll()
        startingRecordingTracks = Dictionary(uniqueKeysWithValues: latestRecordingTracks.values.map { ($0.key, $0) })
        recordingStartShouldStop = false
        let ring = core.recording
        ring.armStart()
        let sampleRate = core.sampleRate
        let task = Task {
            let prepared = try await Task.detached(priority: .utility) {
                try SetRecorder(directory: directory, sampleRate: sampleRate, buffer: ring, location: location,
                                startArmed: true)
            }.value
            await recordingPreparedCheckpoint?()
            self.recorder = prepared
            for metadata in startingRecordingTracks.values { enqueueRecordingTrack(metadata, recorder: prepared) }
            startingRecordingTracks.removeAll()
            do { if !offline && !recordingStartShouldStop { try startOutput() } } catch {
                _ = try? await prepared.finish()
                self.recorder = nil
                throw error
            }
        }
        recordingStartTask = task
        defer {
            if recorder == nil { ring.requestStop() }
            recordingStartTask = nil
            startingRecordingTracks.removeAll()
        }
        try await task.value
    }
    func setRecordingLocation(_ location: String) -> Bool {
        guard let recorder, recordingStartTask == nil, !recordingFinishing else { return false }
        recorder.setLocation(location)
        return true
    }
    public func registerRecordingTrack(deck: DeckID, generation: UInt64, artist: String, title: String, guid: UInt64? = nil) {
        let metadata = RecordingTrackMetadata(deck: deck, generation: generation, artist: artist, title: title, guid: guid)
        latestRecordingTracks[deck] = metadata
        if recordingStartTask != nil, recorder == nil { startingRecordingTracks[metadata.key] = metadata }
        guard let recorder, !recordingFinishing else { return }
        enqueueRecordingTrack(metadata, recorder: recorder)
    }
    private func enqueueRecordingTrack(_ metadata: RecordingTrackMetadata, recorder: SetRecorder) {
        guard recordingRegisteredGenerations.insert(metadata.key).inserted else { return }
        recorder.registerTrack(
            deck: UInt32(metadata.deck.transportIndex), generation: metadata.generation, artist: metadata.artist,
            title: metadata.title, guid: metadata.guid)
    }
    public func finishRecording() async {
        if let recordingStartTask {
            recordingStartShouldStop = true
            core.recording.requestStop()
            _ = try? await recordingStartTask.value
        }
        if let recordingFinishTask {
            await recordingFinishTask.value
            return
        }
        guard let recorder else { return }
        recorder.stopCapture()
        recordingFinishing = true
        let task = Task {
            do {
                _ = try await recorder.finish()
            } catch RecordingError.empty {
            } catch {
                recordingError = error.localizedDescription
            }
            self.recorder = nil
            recordingFinishing = false
            recordingFinishTask = nil
        }
        recordingFinishTask = task
        await task.value
    }
    private var outputStartTask: Task<Void, Never>?
    private var outputStartIdentity: UInt64 = 0
    private var outputRetryAt: ContinuousClock.Instant?
    private var outputRetries = 0
    private var outputWatchdog = OutputProgressWatchdog()
    private var reportedBusyRenderer = false
    private var engine: AVAudioEngine?
    private var source: AVAudioSourceNode?
    private var nativeSource: TDJNativeAudioSource?
    private var mainCompressorEnabled = true

    func setMainCompressorEnabled(_ enabled: Bool) {
        mainCompressorEnabled = enabled
        nativeSource?.setMainCompressorEnabled(enabled)
    }
    private var engineObserver: NSObjectProtocol?
    private var sessionObservers: [NSObjectProtocol] = []
    private var outputGraphIdentity: UInt64 = 0
    private var interrupted = false
    private var mediaServicesUnavailable = false
    private var resumeRequiresPlay = false
    private(set) var outputRecoveryPending = false
    #if os(iOS)
        private var outputPortIDs: Set<String> = []
    #endif
    private enum LoadResult {
        case waiting, accepted
        case rejected(TransportError)
    }
    private let streamingPlayback: Bool
    private var adaptiveResults: [UInt64: LoadResult] = [:]
    private var loadResults: [UInt64: LoadResult] = [:]
    private var loadCommits: [UInt64: (deck: DeckID, accepted: (UInt64) -> Void)] = [:]
    private struct GridCommit {
        let deck: DeckID
        let generation: UInt64
        let grid: BeatGrid
        let accepted: () -> Void
    }
    private var gridCommits: [UInt64: GridCommit] = [:]
    private var pendingGridCommits: [UInt64: GridCommit] = [:]
    private var messages: [TransportAcknowledgement] = []
    static let maximumPendingMessages = 256
    private var controlMaintenanceTimer: ControlMaintenanceTimer?
    private var nextSourceIdentity: UInt64 = 0
    private var latestSources: [SourceLane: UInt64] = [:]
    private var pendingTempoTargets: [SourceLane: Double] = [:]
    private var sentSources: [UInt64: TrackedSource] = [:]
    private var preparationTasks: [SourceLane: Task<Void, Never>] = [:]
    private var preparationIdentities: [SourceLane: UInt64] = [:]
    public private(set) var sourcePreparationFailures = 0
    public private(set) var sourcePreparationRequests = 0
    public private(set) var rejectedCommandCount: UInt64 = 0

    public init(
        offline: Bool = false, sampleRate: Double = 48000, validationMode: Bool = false, streamingPlayback: Bool? = nil
    ) throws {
        #if os(iOS)
            let measureLiveStems = UIDevice.current.userInterfaceIdiom == .pad && !offline
        #else
            let measureLiveStems = false
        #endif
        let metrics =
            validationMode || measureLiveStems
            ? try AudioCallbackMetrics(
                sampleRate: sampleRate,
                traceThreadCPU: ProcessInfo.processInfo.environment["TDJ_DIAGNOSE_AUDIO_CPU"] == "1") : nil
        callbackMetrics = metrics
        core = try SampleTransport(sampleRate: sampleRate, keylockDiagnostics: metrics)
        self.offline = offline
        self.streamingPlayback = streamingPlayback ?? !offline
        self.validationMode = validationMode
        #if os(iOS)
            if !offline {
                updateOutputDevice(Self.currentAudioOutputs)
                observeAudioSession()
            }
        #endif
    }
    deinit {
        outputStartTask?.cancel()
        for task in preparationTasks.values { task.cancel() }
    }
    enum LoadCheckpoint {
        case decoded
        case submitted(UInt64)
        case accepted(UInt64)
    }
    var loadCheckpoint: ((LoadCheckpoint) async throws -> Void)?
    var sourcePreparedCheckpoint: ((SourceControl) -> Void)?

    public func load(
        track: Track, store: WorkspaceStore, deck: DeckID, sourceURL: URL? = nil, preparedAsset: PCMAsset? = nil,
        opening: NativePlaybackOpening? = nil, verifiedExport: VerifiedMusicExport? = nil,
        temporaryExportDirectory: URL? = nil, synced: Bool = true,
        cloneSource: PCMAsset? = nil, sourceFrame: Double = 0,
        loop: Range<Double>? = nil, armLoop: Bool = true, recalledKeylock: Bool? = nil, fluxEnabled: Bool = false,
        reportStages: (([NativeLoadStage]) -> Void)? = nil,
        committed: @escaping (UInt64) -> Void = { _ in }
    ) async throws {
        guard core.snapshot()?[deck].phase.active != true else { throw TransportError.protectedDeck }
        invalidateRecovery(deck: deck)
        cancelSourcePreparations(deck: deck)
        let asset: PCMAsset
        if let cloneSource {
            let rate = core.sampleRate
            let maximum = core.configuredMaximumOutputFrames == 0 ? 4096 : core.configuredMaximumOutputFrames
            asset = try await Task.detached(priority: .userInitiated) {
                try cloneSource.copyForDeck(
                    outputSampleRate: rate, maximumOutputFrames: maximum, compactPool: deck.transportIndex >= 2)
            }.value
        } else if let url = sourceURL ?? (track.nativeLibraryOnly == true
            ? nil : store.mediaDirectory.appendingPathComponent(track.mediaFilename)),
            url.isFileURL, url.lastPathComponent.lowercased().hasSuffix(".stem.mp4")
        {
            let core = core
            let task = Task.detached(priority: .utility) {
                try await StemPCM.prepare(url: url) { core.snapshot()?.anyDeckActive != true }
            }
            asset = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: { task.cancel() }
        } else if let preparedAsset {
            asset = preparedAsset
        } else if let opening {
            let rate = core.sampleRate
            let maximum = core.configuredMaximumOutputFrames == 0 ? 4096 : core.configuredMaximumOutputFrames
            let traceOpening = reportStages != nil
            let (result, stages) = await Task.detached(priority: .userInitiated) {
                let started = traceOpening ? NativeLoadStage("transportAssetWorkerStarted") : nil
                let result = Result {
                    try opening.asset(
                        outputSampleRate: rate, maximumOutputFrames: maximum, compactPool: deck.transportIndex >= 2)
                }
                let stages = started.map { [$0, NativeLoadStage("transportAssetWorkerFinished")] } ?? []
                return (result, stages)
            }.value
            reportStages?(stages)
            asset = try result.get()
        } else {
            let stages = reportStages.map { _ in OSAllocatedUnfairLock(initialState: [NativeLoadStage]()) }
            let capture: (@Sendable (NativeLoadStage) -> Void)? = if let stages {
                { stage in stages.withLock { $0.append(stage) } }
            } else {
                nil
            }
            defer {
                if let stages { reportStages?(stages.withLock { $0 }) }
            }
            asset = try await PCMCache.prepareAsync(
                track: track, store: store, streamed: streamingPlayback, outputSampleRate: core.sampleRate,
                maximumOutputFrames: core.configuredMaximumOutputFrames == 0
                    ? 4096 : core.configuredMaximumOutputFrames, sourceURL: sourceURL, compactPool: deck.transportIndex >= 2,
                verifiedExport: verifiedExport, temporaryExportDirectory: temporaryExportDirectory, reportStage: capture)
        }
        reportStages?([NativeLoadStage("transportAssetReady")])
        try Task.checkCancellation()
        if deck.transportIndex >= 2 || asset.hasStems {
            let core = core
            let hasStems = asset.hasStems
            try await Task.detached(priority: .utility) {
                if deck.transportIndex >= 2 { try core.prepareExtraDecks() }
                if hasStems { try core.prepareStemSends(deck) }
            }.value
            try Task.checkCancellation()
        }
        if let loadCheckpoint { try await loadCheckpoint(.decoded) }
        // The output route can change while the decoder is working. A cold LOAD
        // updates the asset's bound; prepare it again before retrying ownership.
        for attempt in 0..<3 {
            do {
                try await submitLoad(
                    asset: asset, track: track, deck: deck, synced: synced, sourceFrame: sourceFrame,
                    loop: loop, armLoop: armLoop, recalledKeylock: recalledKeylock, fluxEnabled: fluxEnabled,
                    openingFrames: opening?.analysis.waveformDecodedFrames,
                    reportStages: reportStages, committed: committed)
                return
            } catch TransportError.sourceCold where attempt < 2 { try Task.checkCancellation() }
        }
    }
    private func submitLoad(
        asset: PCMAsset, track: Track, deck: DeckID, synced: Bool, sourceFrame: Double,
        loop: Range<Double>?, armLoop: Bool, recalledKeylock: Bool?, fluxEnabled: Bool,
        openingFrames: Int64?, reportStages: (([NativeLoadStage]) -> Void)?,
        committed: @escaping (UInt64) -> Void
    ) async throws {
        let snapshot = core.snapshot()
        guard snapshot?[deck].phase.active != true else { throw TransportError.protectedDeck }
        let keylock = recalledKeylock ?? requestedKeylock(deck)
        let sourceFrame = recalledKeylock == nil ? sourceFrame : min(sourceFrame, Double(asset.frames).nextDown)
        let loop = loop.flatMap { $0.upperBound <= Double(asset.frames) ? $0 : nil }
        let grid = track.grid
        let map = track.adaptiveMap
        let generation = try core.reserveLoad(
            asset, deck: deck, grid: grid, sourceFrame: sourceFrame, synced: synced, keylock: keylock, adaptiveMap: map,
            resetMasterTempoWhenIdle: true, loop: loop, armLoop: armLoop, fluxEnabled: fluxEnabled)
        let activeLoop = armLoop ? loop : nil
        var submitted = false
        var ownedTicket: UInt64 = 0
        defer {
            if ownedTicket != 0 { asset.releaseSourcePreparation(ownedTicket) }
            if !submitted { core.cancelReservedLoad(generation: generation) }
        }
        var preloadSpeed = 1.0
        if synced, let grid {
            let master = max(snapshot?.masterBPM ?? grid.bpm, grid.bpm)
            preloadSpeed = master / grid.bpm
            if let map {
                for (start, end) in zip(map.anchors, map.anchors.dropFirst()) {
                    let bpm = 60 * map.sampleRate * (end.beat - start.beat) / (end.frame - start.frame)
                    preloadSpeed = max(preloadSpeed, master / bpm)
                }
            }
            if keylock { preloadSpeed = min(8, preloadSpeed) }
        }
        let target = PCMSourceTarget(
            position: sourceFrame, speed: preloadSpeed, loopStart: activeLoop?.lowerBound ?? 0,
            loopEnd: activeLoop?.upperBound ?? 0, keylock: keylock, reserveContinuing: fluxEnabled && activeLoop != nil)
        reportStages?([NativeLoadStage("transportSourceRequested")])
        let openingReserve = sourceFrame == 0 && activeLoop == nil && snapshot?[deck.opposite].phase == .playing
            ? openingFrames : nil
        let ready = try await asset.prepareLoadSource(
            target, generation: generation, decodedFrames: openingReserve, traceReady: reportStages != nil)
        ownedTicket = ready.ticket
        if let reportStages {
            let observed = NativeLoadStage("transportSourceReady")
            reportStages(ready.workerReady.map { [$0, observed] } ?? [observed])
        }
        let deadline = ContinuousClock.now + .seconds(2)
        while true {
            try Task.checkCancellation()
            guard core.snapshot()?[deck].phase.active != true else { throw TransportError.protectedDeck }
            cancelSourcePreparations(deck: deck)
            if core.canSubmitStandardCommand { break }
            if !outputActive {
                collectMessages()
                core.processControlsWhileIdle()
                collectMessages()
                if core.canSubmitStandardCommand { continue }
            }
            guard ContinuousClock.now < deadline else { throw TransportError.queueFull }
            try await Task.sleep(for: .milliseconds(5))
        }
        let ticket = ownedTicket
        ownedTicket = 0
        loadCommits[generation] = (deck, { [weak self] generation in
            if let recalledKeylock { self?.keylockPreference[deck] = recalledKeylock }
            committed(generation)
        })
        do { try core.submitPreparedLoad(generation: generation, preparationTicket: ticket) } catch {
            loadCommits[generation] = nil
            throw error
        }
        submitted = true
        loadResults[generation] = .waiting
        reportStages?([NativeLoadStage("transportCommandSubmitted")])
        defer { loadResults[generation] = nil }
        if let loadCheckpoint { try await loadCheckpoint(.submitted(generation)) }
        if !outputActive { core.processControlsWhileIdle() }
        for _ in 0..<200 {
            collectMessages()
            switch loadResults[generation] {
            case .accepted:
                generations[deck] = generation
                if let loadCheckpoint { try await loadCheckpoint(.accepted(generation)) }
                return
            case .rejected(let error): throw error
            default: break
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw TransportError.cache("The audio renderer did not acknowledge the load.")
    }
    public func brake(_ action: VinylBrakeAction, value: Double = 1, deck: DeckID) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        if action == .begin { cancelPerformancePreparations(deck: deck) }
        try submitSource(.brake(action, value, deck, generation))
        if !outputActive { core.processControlsWhileIdle() }
    }
    private struct StoppedPreviewSeek {
        let generation: UInt64
        let frame: Double
        var settled: () -> Void
        var beforeFreeze: Bool
        var freezeExited = false
        var playAfterSeek = false
        var freezeTouch: SourceControl?
        var freezeTouchLifted = false
    }
    private var stoppedPreviewSeeks: [DeckID: StoppedPreviewSeek] = [:]
    private struct GridPlayIntent {
        let deck: DeckID
        let generation: UInt64
    }
    private var magneticGridFits: [DeckID: Set<DeckID>] = [:]
    private var playAfterGrid: [GridPlayIntent] = []
    private var playAfterLoop: [DeckID: UInt64] = [:]
    private var beatLockEnabled = true
    var playAfterStoppedPreview: Set<DeckID> {
        Set(stoppedPreviewSeeks.compactMap { $0.value.playAfterSeek ? $0.key : nil })
            .union(slicePreparationPlays.keys)
    }
    var deferredPlayDecks: Set<DeckID> {
        playAfterStoppedPreview.union(playAfterGrid.map(\.deck)).union(playAfterLoop.keys)
    }

    func setBeatLockEnabled(_ enabled: Bool) {
        beatLockEnabled = enabled
        core.setBeatLockEnabled(enabled)
    }

    func beginMagneticGridFit(deck: DeckID, destinations: Set<DeckID>) {
        magneticGridFits[deck] = destinations
    }

    func endMagneticGridFit(deck: DeckID, grid: BeatGrid?) {
        guard let destinations = magneticGridFits.removeValue(forKey: deck) else { return }
        if let grid, core.snapshot()?[deck].grid == grid || gridCommandPending(for: [deck]) {
            continuePlayAfterGrid()
        } else {
            cancelPlayAfterGrid(affectedBy: destinations)
        }
    }
    func pendingFreezeCue(_ deck: DeckID) -> (frame: Double, generation: UInt64)? {
        guard let seek = stoppedPreviewSeeks[deck], seek.beforeFreeze else { return nil }
        return (seek.frame, seek.generation)
    }

    func resumePendingFreezeCue(_ deck: DeckID, generation: UInt64) -> Double? {
        guard let cue = pendingFreezeCue(deck), cue.generation == generation else { return nil }
        stoppedPreviewSeeks[deck]?.freezeExited = false
        return cue.frame
    }

    func exitFreezeDuringStoppedPreview(_ deck: DeckID) {
        guard var seek = stoppedPreviewSeeks[deck], seek.beforeFreeze else { return }
        seek.freezeExited = true
        seek.freezeTouchLifted = true
        if !seek.playAfterSeek { seek.freezeTouch = nil }
        stoppedPreviewSeeks[deck] = seek
    }

    func seekStoppedPreview(
        to frame: Double, deck: DeckID, generation: UInt64, beforeFreeze: Bool = false, settled: @escaping () -> Void
    ) throws {
        guard generations[deck] == generation, let state = core.snapshot()?[deck],
              state.generation == generation, state.phase == .ready || state.phase == .paused,
              !state.touchActive, latestSources[.play(deck)] == nil
        else { throw TransportError.stale }
        if beforeFreeze, var pending = stoppedPreviewSeeks[deck],
            pending.generation == generation, pending.frame == frame
        {
            pending.beforeFreeze = true
            pending.freezeExited = false
            let previous = pending.settled
            pending.settled = {
                previous()
                settled()
            }
            stoppedPreviewSeeks[deck] = pending
            return
        }
        try submitSource(.seek(frame, deck, generation, stoppedPreview: true))
        stoppedPreviewSeeks[deck] = .init(
            generation: generation, frame: frame, settled: settled, beforeFreeze: beforeFreeze)
        if !outputActive { core.processControlsWhileIdle() }
    }

    public func play(_ deck: DeckID) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        if playAfterLoop.removeValue(forKey: deck) != nil { return }
        if let index = playAfterGrid.firstIndex(where: { $0.deck == deck }),
            playAfterGrid.remove(at: index).generation == generation { return }
        if var seek = stoppedPreviewSeeks[deck], seek.generation == generation {
            seek.playAfterSeek.toggle()
            if seek.freezeTouchLifted && !seek.playAfterSeek { seek.freezeTouch = nil }
            stoppedPreviewSeeks[deck] = seek
            return
        }
        if try resumeOutputIfNeeded(deck: deck) { return }
        let snapshot = core.snapshot()
        let state = snapshot?[deck]
        if let state, state.generation == generation, !state.phase.active, !state.touchActive,
            let pending = preparingSliceSources[deck], pending.generation == generation,
            state.loopEnabled || pending.ordinaryFreeze
        {
            let enabled = slicePreparationPlays[deck] == nil && !state.ordinaryFreezePlayPending
            try submitSource(.slicePreparationPlay(deck, generation, enabled: enabled, cancelAudition: !enabled),
                             canPrepare: false)
            slicePreparationPlays[deck] = enabled ? generation : nil
            if !enabled {
                invalidateSource(.performance(deck, PerformanceAction.touch.rawValue), keepingSlicePlay: true)
            }
            if !outputActive { core.processControlsWhileIdle() }
            return
        }
        let lane = SourceLane.play(deck)
        let loopLane = SourceLane.performance(deck, PerformanceAction.loop.rawValue)
        if let state, state.generation == generation, [.ready, .paused, .ended].contains(state.phase),
            !state.touchActive, let loop = latestSources[loopLane],
            outputActive || preparationTasks[loopLane] != nil || pendingTransport[loopLane] != nil
        {
            playAfterLoop[deck] = loop
            startControlMaintenance()
            return
        }
        if let pending = pendingTransport[lane] {
            if !pending.stopsTransport { invalidateSource(lane) }
            return
        }
        let pending = latestSources[lane] != nil || latestSources[.recall(deck)] != nil
        let warming = preparationTasks[lane] != nil || preparationTasks[.recall(deck)] != nil
        cancelPerformancePreparations(deck: deck, keepingTouch: state?.isWaveformAudition == true)
        if pending {
            invalidateSource(lane)
            if warming { return }
        }
        if !pending, let snapshot, let state, state.generation == generation, state.synced,
            [.ready, .paused, .ended].contains(state.phase), !state.touchActive,
            gridWorkPending(for: playGridDependencies(deck, snapshot: snapshot))
        {
            playAfterGrid.append(.init(deck: deck, generation: generation))
            return
        }
        if !offline { try startOutput(userInitiated: true) }
        let cancelQueued = state?.generation == generation && state?.phase == .queued
        let stopsPendingSlice = state?.phase.active == false && state?.slicePlayPromoted == true &&
            state?.jumpPending == true && state?.pendingJumpIsLoop == false
        let stopsPlaying = !pending && state?.generation == generation &&
            (stopsPendingSlice || (state?.phase == .playing && state?.isWaveformAudition == false))
        let control: SourceControl = stopsPlaying ? .stop(deck, generation) : .play(deck, generation, cancelQueued: cancelQueued)
        try submitSource(control, canPrepare: !pending && !cancelQueued && !stopsPlaying)
        if !outputActive { core.processControlsWhileIdle() }
    }
    public func recallCue(_ cue: PerformanceCue, deck: DeckID, quantum: Double, preview: Bool = false) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        if cue.loopEnd != nil {
            invalidateSource(.performance(deck, PerformanceAction.loop.rawValue))
            invalidateSource(.performance(deck, PerformanceAction.jump.rawValue))
            if preview {
                invalidateSource(.performance(deck, PerformanceAction.touch.rawValue))
                invalidateSource(.performance(deck, PerformanceAction.rate.rawValue))
            }
        }
        if !offline { try startOutput() }
        try submitSource(.cueRecall(
            deck, generation, frame: cue.frame, loopEnd: cue.loopEnd, quantum: quantum, preview: preview))
        if !outputActive { core.processControlsWhileIdle() }
    }
    func cancelHotcuePreparation(deck: DeckID) {
        invalidateSource(.recall(deck))
    }
    func updateHeldPadPreviewDrag(deck: DeckID, generation: UInt64, lifted: Bool) throws {
        guard generations[deck] == generation else { return }
        let value = lifted ? SourceControl.restartPadPreviewValue : SourceControl.beginPadPreviewDragValue
        try submitSource(.performance(.touch, deck, generation, value: value, end: 0, enabled: false, quantum: 0))
        if !outputActive { core.processControlsWhileIdle() }
    }
    func finishCueContact(
        deck: DeckID, generation: UInt64, cue: Double, continuePlaying: Bool, previewOnly: Bool = false
    ) throws {
        guard generations[deck] == generation else { return }
        if continuePlaying, !offline { try startOutput(userInitiated: true) }
        try finishContact(
            .finishCueContact(deck: deck, generation: generation, cue: cue, continuePlaying: continuePlaying,
                              previewOnly: previewOnly), deck: deck)
    }
    func promoteHotcue(deck: DeckID, generation: UInt64, cue: Double, quantum: Double, loopEnd: Double? = nil) throws {
        guard generations[deck] == generation else { return }
        if !offline { try startOutput(userInitiated: true) }
        try finishContact(.promoteHotcue(deck, generation, frame: cue, quantum: quantum, loopEnd: loopEnd), deck: deck)
    }
    func parkSlicingHotcue(deck: DeckID, generation: UInt64, cue: Double, loopEnd: Double) throws {
        try finishContact(.parkSlicingHotcue(deck, generation, frame: cue, loopEnd: loopEnd), deck: deck)
    }
    func parkMemoryMark(_ mark: PerformanceCue, deck: DeckID, generation: UInt64) throws {
        guard generations[deck] == generation else { throw TransportError.stale }
        invalidateSource(.play(deck))
        cancelPerformancePreparations(deck: deck)
        try submitSource(.parkMemoryMark(deck, generation, frame: mark.frame, loopEnd: mark.loopEnd), canPrepare: false)
        if !outputActive { core.processControlsWhileIdle() }
    }
    func releasePromotedHotcue(deck: DeckID, generation: UInt64, loop: Range<Double>, keepLoop: Bool = false) throws {
        try submitSource(.releasePromotedHotcue(
            deck, generation, loopStart: loop.lowerBound, loopEnd: loop.upperBound, keepLoop: keepLoop))
        if !outputActive { core.processControlsWhileIdle() }
    }
    func dropWaveform(at frame: Double, snap: Bool, deck: DeckID) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        try finishContact(.dropWaveform(at: frame, snap: snap, deck: deck, generation: generation), deck: deck)
    }
    func performStripePreviewJump(to frame: Double, deck: DeckID, barQuantized: Bool) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        let snapshot = barQuantized ? core.snapshot() : nil
        let requestBeat = snapshot?[deck].synced == true ? snapshot?.masterBeat : nil
        try submitSource(.stripePreviewJump(frame, deck, generation, barQuantized: barQuantized, requestBeat: requestBeat))
        if !outputActive { core.processControlsWhileIdle() }
    }
    func jumpToPlayingHotcue(_ frame: Double, deck: DeckID) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        invalidateSource(.recall(deck))
        try submitSource(.playingHotcue(frame, deck, generation))
        if !outputActive { core.processControlsWhileIdle() }
    }
    private func finishContact(_ control: SourceControl, deck: DeckID) throws {
        invalidateSource(.play(deck))
        cancelPerformancePreparations(deck: deck)
        try submitSource(control)
        if !outputActive { core.processControlsWhileIdle() }
    }

    func eject(deck: DeckID, accepted: @escaping () -> Void) throws {
        guard let generation = generations[deck], core.snapshot()?[deck].generation == generation else {
            throw TransportError.stale
        }
        let identifier = try core.eject(deck: deck, generation: generation)
        ejectCommits[identifier] = (deck, accepted)
        if !outputActive { core.processControlsWhileIdle() }
    }
    func setGridMetronome(offset: Double?, deck: DeckID, generation: UInt64) throws {
        try submitControlValue(.gridMetronome(offset, deck, generation))
    }
    func hasPendingLoop(_ deck: DeckID) -> Bool {
        latestSources[.performance(deck, PerformanceAction.loop.rawValue)] != nil
            || latestSources[.recall(deck)] != nil
    }
    func hasPendingJump(_ deck: DeckID) -> Bool {
        latestSources[.performance(deck, PerformanceAction.jump.rawValue)] != nil
    }
    func hasPendingTouch(_ deck: DeckID) -> Bool {
        latestSources[.performance(deck, PerformanceAction.touch.rawValue)] != nil
    }
    func isParkingStoppedTouch(_ deck: DeckID, state: DeckPlaybackSnapshot?) -> Bool {
        state?.touchActive == true && state?.touchWasPlaying == false && hasPendingTouchRelease(deck)
    }
    func hasPendingTouchRelease(_ deck: DeckID) -> Bool {
        latestSources[.touchRelease(deck)] != nil
    }
    public func perform(
        _ action: PerformanceAction, deck: DeckID, value: Double = 0, end: Double = 0, enabled: Bool = true,
        quantum: Double = 0, touchRate: Double? = nil, followsPosition: Bool = false, stutter: StutterSequence? = nil,
        freezeSubdivision: Double? = nil, retargetFreeze: Bool = false, s2MK2Scratch: Bool = false, scratchEncoderPosition: Int64? = nil,
        absoluteScratchRate: Bool = false, fixedRateSlice: Bool = false, restoresRetainedLoop: Bool = false
    ) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        if action == .loop || action == .jump { invalidateSource(.recall(deck)) }
        if action == .loopRoll {
            if latestSources[.rollRelease(deck)] != nil { return }
            if !enabled { invalidateSource(.performance(deck, action.rawValue)) }
        }
        if action == .touch && enabled && !offline { try startOutput() }
        let control: SourceControl = if action == .touch, enabled, let freezeSubdivision {
            .ordinaryFreeze(value, deck, generation, subdivision: freezeSubdivision, quantum: quantum,
                            retarget: retargetFreeze)
        } else if action == .touch, enabled, s2MK2Scratch, let touchRate {
            .controllerScratchMotion(deck, generation, frame: value, rate: touchRate,
                                     encoderPosition: scratchEncoderPosition, absoluteRate: absoluteScratchRate)
        } else if action == .touch, !enabled, value == SourceControl.controllerScratchReleaseValue {
            .releaseControllerScratch(deck: deck, generation: generation, outgoingRate: end, snapshot: core.snapshot(),
                                      encoderPosition: scratchEncoderPosition)
        } else {
            .performance(action, deck, generation, value: value, end: end, enabled: enabled, quantum: quantum,
                         touchRate: touchRate, followsPosition: followsPosition, stutter: stutter, fixedRateSlice: fixedRateSlice,
                         restoresRetainedLoop: restoresRetainedLoop)
        }
        if action == .touch, var seek = stoppedPreviewSeeks[deck], seek.beforeFreeze, !seek.freezeExited,
            seek.generation == generation,
            enabled || seek.freezeTouch != nil
        {
            if enabled { seek.freezeTouch = control }
            seek.freezeTouchLifted = !enabled
            stoppedPreviewSeeks[deck] = seek
            return
        }
        if action == .touch, !enabled {
            touchAfterRelease[deck] = nil
            if preparingSliceSources[deck]?.ordinaryFreeze == true,
                let state = core.snapshot()?[deck], state.generation == generation,
                state.ordinaryFreezePlayPending
                    || (state.isWaveformAudition && latestSources[.play(deck)] != nil)
            {
                // Let the renderer process lift if the old read starts before the retarget arrives.
                preparingSliceSources[deck]?.liftedDuringFreezePlay = true
            } else {
                // Play also owns the first audition if lift precedes its admission.
                if preparingSliceSources[deck]?.ordinaryFreeze == true, slicePreparationPlays[deck] == generation { return }
                invalidateSource(.performance(deck, PerformanceAction.touch.rawValue), keepingSlicePlay: true)
                slicePreparationPlays[deck] = nil
            }
            invalidateSource(.performance(deck, PerformanceAction.rate.rawValue))
            if latestSources[.touchRelease(deck)] != nil { return }
        } else if action == .touch || action == .rate, latestSources[.touchRelease(deck)] != nil {
            touchAfterRelease[deck] = control
            return
        }
        try submitSource(control)
        if !outputActive { core.processControlsWhileIdle() }
    }
    public func setEffect(
        _ kind: Int, slot: Int, x: Double, y: Double, enabled: Bool, deck: DeckID, synced: Bool = true,
        dottedDelay: Bool = false
    ) throws {
        guard (0..<3).contains(slot), (0..<PerformanceEffect.supportedCount).contains(kind),
            (0...1).contains(x), (0...1).contains(y)
        else { throw TransportError.invalid }
        try submitControlValue(.effect(kind, slot, x, y, enabled, deck, synced: synced, dottedDelay: dottedDelay))
    }
    public func setMixer(_ parameter: MixerParameter, value: Double, deck: DeckID = .a) throws {
        let valid = switch parameter {
        case .gain: (0...4).contains(value)
        case .low, .mid, .high: (0...2).contains(value)
        case .filterX: (-1...1).contains(value)
        case .crossfaderAssignment: value == -1 || value == 0 || value == 1
        case .cue, .filterEnabled: value == 0 || value == 1
        default: (0...1).contains(value)
        }
        guard valid else { throw TransportError.invalid }
        if parameter == .crossfader || parameter == .crossfaderAssignment || parameter == .volume {
            invalidateRecovery(submitCancellation: false)
        }
        switch parameter {
        case .low: try setEQ(.init(low: value), deck: deck)
        case .mid: try setEQ(.init(mid: value), deck: deck)
        case .high: try setEQ(.init(high: value), deck: deck)
        case .cue: try submitControlValue(.cue(deck, .set(value != 0)))
        case .filterX: try setFilter(deck: deck, x: value)
        case .filterY: try setFilter(deck: deck, y: value)
        case .filterEnabled: try setFilter(deck: deck, enabled: value != 0)
        default: try submitControlValue(.mixer(parameter, value, deck))
        }
        if parameter == .crossfaderAssignment {
            crossfaderAssignments[deck] = CrossfaderAssignment(rawValue: Int32(value))
        }
    }
    func toggleHeadphoneCue(deck: DeckID) throws {
        try submitControlValue(.cue(deck, .toggle))
    }
    func setEQ(_ eq: MixerEQUpdate, deck: DeckID) throws {
        guard !eq.isEmpty,
            eq.low.map({ (0...2).contains($0) }) ?? true,
            eq.mid.map({ (0...2).contains($0) }) ?? true,
            eq.high.map({ (0...2).contains($0) }) ?? true
        else { throw TransportError.invalid }
        try submitControlValue(.eq(deck, eq))
    }
    func setFilter(deck: DeckID, x: Double? = nil, y: Double? = nil, enabled: Bool? = nil) throws {
        guard (-1...1).contains(x ?? 0), (0...1).contains(y ?? 0), x != nil || y != nil || enabled != nil else {
            throw TransportError.invalid
        }
        try submitControlValue(.filter(deck, x: x, y: y, enabled: enabled))
    }
    func toggleCrossfaderAssignment(_ side: CrossfaderAssignment, deck: DeckID) throws {
        let current = crossfaderAssignments[deck] ?? core.snapshot()?[deck].mixer.crossfaderAssignment
            ?? (deck.leftSide ? .left : .right)
        try setMixer(.crossfaderAssignment, value: Double(current.toggling(side).rawValue), deck: deck)
    }
    private func submitControlValue(_ value: ControlValue) throws {
        if pendingControlValues.isEmpty && pendingTransport.isEmpty {
            do {
                try value.submit(to: core)
                if !outputActive { core.processControlsWhileIdle() }
                return
            } catch TransportError.queueFull {}
        }
        if let index = pendingControlValues.firstIndex(where: { $0.lane == value.lane }) {
            let earlier = pendingControlValues.remove(at: index)
            if let combined = value.replacing(earlier) { pendingControlValues.append(combined) }
        } else {
            pendingControlValues.append(value)
        }
        startControlMaintenance()
    }
    private func flushPendingControls() {
        guard !pendingTransport.isEmpty || !pendingControlValues.isEmpty else { return }
        let ordered = pendingTransport.values.sorted {
            if $0.stopsTransport != $1.stopsTransport { return $0.stopsTransport }
            if $0.prioritizesSubmission != $1.prioritizesSubmission { return $0.prioritizesSubmission }
            if $0.lane.prioritizesRelease != $1.lane.prioritizesRelease { return $0.lane.prioritizesRelease }
            return $0.identity < $1.identity
        }
        for action in ordered {
            do {
                try submitTrackedSource(action)
                pendingTransport[action.lane] = nil
            } catch TransportError.queueFull {
                return
            } catch {
                cancelPlayAfterGrid(affectedBy: action.lane.gridDestinations)
                invalidateSource(action.lane)
                appendMessage(.init(commandID: 0, generation: action.control.generation ?? 0,
                                    error: (error as? TransportError) ?? .invalid))
            }
        }
        while let value = pendingControlValues.first {
            do {
                try value.submit(to: core)
            } catch TransportError.queueFull {
                break
            } catch {
                appendMessage(.init(commandID: 0, generation: 0, error: (error as? TransportError) ?? .invalid))
            }
            pendingControlValues.removeFirst()
        }
        if !outputActive { core.processControlsWhileIdle() }
    }
    public func setFreeRate(_ rate: Double, deck: DeckID) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        try submitSource(.freeRate(rate, deck, generation))
        if !outputActive { core.processControlsWhileIdle() }
    }
    public func setMasterBPM(_ bpm: Double) throws {
        try submitSource(.tempo(bpm), retryWhenFull: true)
        if !outputActive { core.processControlsWhileIdle() }
    }
    func adjustTempo(by percent: Double, deck: DeckID) throws {
        guard percent.isFinite else { throw TransportError.invalid }
        guard let generation = generations[deck], let snapshot = core.snapshot(),
              snapshot[deck].generation == generation else { throw TransportError.stale }
        let state = snapshot[deck]
        let delta = percent / 100
        let control: SourceControl
        if state.synced, state.sourceBPM > 0 {
            let current = (pendingTempoTargets[.tempo] ?? snapshot.masterBPM) / state.sourceBPM
            control = .tempo(state.sourceBPM * min(1.5, max(0.5, current + delta)))
        } else {
            let current = pendingTempoTargets[.freeRate(deck)] ?? state.freeRate
            control = .freeRate(min(1.5, max(0.5, current + delta)), deck, generation)
        }
        try submitSource(control, retryWhenFull: true)
        if !outputActive { core.processControlsWhileIdle() }
    }
    func setControllerClock(_ bpm: Double, reference: DeckID? = nil) throws {
        let generation = reference.flatMap { generations[$0] } ?? 0
        try submitSource(.tempo(bpm, reference: reference, generation: generation))
        if !outputActive { core.processControlsWhileIdle() }
    }

    public func setSync(_ enabled: Bool, deck: DeckID) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        try submitSource(.sync(enabled, deck, generation))
        if !outputActive { core.processControlsWhileIdle() }
    }
    public func restoreSync(deck: DeckID, bar: Bool = false) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        try submitSource(.restoreSync(deck, generation, bar: bar))
        if !outputActive { core.processControlsWhileIdle() }
    }
    public func setKeylock(_ enabled: Bool, deck: DeckID) throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        guard core.snapshot()?[deck].phase != .queued else { throw TransportError.unresolved }
        try submitSource(.keylock(enabled, deck, generation))
        keylockPreference[deck] = enabled
        if !outputActive { core.processControlsWhileIdle() }
    }
    func setPrimaryKeylockDefault(_ enabled: Bool) {
        guard enabled != primaryKeylockDefault else { return }
        primaryKeylockDefault = enabled
        for deck in DeckID.primary {
            invalidateSource(.keylock(deck))
            latestKeylock[deck] = nil
            keylockPreference[deck] = nil
        }
    }

    func toggleKeylock(deck: DeckID) throws {
        let enabled = keylockPreference[deck] ?? core.snapshot()?[deck].keylock ?? requestedKeylock(deck)
        try setKeylock(!enabled, deck: deck)
    }

    public func requestedKeylock(_ deck: DeckID) -> Bool {
        keylockPreference[deck] ?? (deck.transportIndex < 2 && primaryKeylockDefault)
    }
    public func warmCuePositions(_ cues: [PerformanceCue], deck: DeckID) {
        guard let generation = generations[deck], let asset = core.asset(generation: generation), asset.isStreamed
        else { return }
        let targets = cues.prefix(8).flatMap { cue -> [PCMSourceTarget] in
            guard cue.frame.isFinite, cue.frame >= 0, cue.frame < Double(asset.frames) else { return [] }
            let start = cue.loopEnd == nil ? 0 : cue.frame
            let end = cue.loopEnd ?? 0
            return [
                .init(position: cue.frame, speed: 8, loopStart: start, loopEnd: end, keylock: true),
                .init(position: cue.frame, speed: 8, performanceRate: -1, loopStart: start, loopEnd: end),
            ]
        }
        if targets.isEmpty {
            core.setOptionalWarming(generation: generation, preparation: nil)
            return
        }
        guard let ticket = try? asset.requestOptionalWarming(targets, generation: generation), ticket != 0 else {
            return
        }
        core.setOptionalWarming(
            generation: generation, preparation: .init(asset: asset, deck: deck, generation: generation, ticket: ticket)
        )
    }
    public func updateAdaptiveMap(_ map: BeatGridMap?, deck: DeckID, liveBarTransition: Bool = false) async throws {
        guard let generation = generations[deck] else { throw TransportError.stale }
        if let map, let asset = core.asset(generation: generation) {
            try map.validate(frameCount: Int64(asset.frames))
            guard map.sampleRate == asset.sampleRate else { throw TransportError.invalid }
        }
        let identifier = try submitSource(.adaptiveMap(map, deck, generation, liveBarTransition: liveBarTransition), canPrepare: false)
        adaptiveResults[identifier] = .waiting
        defer { adaptiveResults[identifier] = nil }
        for _ in 0..<200 {
            if !outputActive { core.processControlsWhileIdle() }
            collectMessages()
            switch adaptiveResults[identifier] {
            case .accepted:
                guard generations[deck] == generation, let state = core.snapshot()?[deck],
                    state.generation == generation, state.adaptiveMap == map
                else { throw TransportError.stale }
                return
            case .rejected(let error): throw error
            default: break
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw TransportError.cache("The audio renderer did not acknowledge the grid.")
    }
    public func updateGrid(_ grid: BeatGrid, deck: DeckID, edit: BeatGridEdit? = nil) throws {
        guard let generation = generations[deck] else { return }
        try submitSource(.grid(grid, deck, generation, edit: edit))
        if !outputActive { core.processControlsWhileIdle() }
    }
    func reconcileGrid(
        _ grid: BeatGrid, deck: DeckID, generation: UInt64, edit: BeatGridEdit? = nil,
        peers: [DeckID: UInt64] = [:], accepted: @escaping () -> Void
    ) throws {
        guard generations[deck] == generation, core.snapshot()?[deck].generation == generation else {
            throw TransportError.stale
        }
        try submitSource(
            .grid(grid, deck, generation, edit: edit, peers: peers), retryWhenFull: edit == .reset || edit == .beatFixTempo,
            gridCommit: .init(deck: deck, generation: generation, grid: grid, accepted: accepted))
        if !outputActive {
            core.processControlsWhileIdle()
            collectMessages()
        }
    }
    public func stopAudio() {
        invalidateRecovery()
        #if os(iOS)
            enabledCaptureDevice = nil
            core.setMicrophoneEnabled(false)
        #endif
        controlMaintenanceTimer = nil
        outputWatchdog.resetRecoveryBudget()
        outputRecoveryPending = false
        resumeRequiresPlay = false
        cancelSourcePreparations()
        if recordingStartTask != nil { recordingStartShouldStop = true }
        core.recording.requestStop()
        suspendOutput()
        if recorder != nil || recordingStartTask != nil { Task { await finishRecording() } }
        // Make room for Stop even after a burst fills the command/message rings.
        // Device output is paused before the control thread becomes the consumer.
        collectMessages()
        core.processControlsWhileIdle()
        collectMessages()
        try? core.stopAll()
        core.processControlsWhileIdle()
        flushPendingControls()
    }
    public func snapshotAndMessages() -> (PlaybackSnapshot?, [TransportAcknowledgement]) {
        maintainControlState()
        let result = messages
        messages.removeAll(keepingCapacity: true)
        let snapshot = core.snapshot()
        if let snapshot, canPrepareSavedCueAudio {
            for deck in snapshot.deckIDs { core.prepareSavedLoopCache(deck: deck, snapshot: snapshot) }
        }
        return (snapshot, result)
    }

    private var canPrepareSavedCueAudio: Bool {
        preparationTasks.isEmpty && recorder == nil && recordingStartTask == nil &&
            !interrupted && !mediaServicesUnavailable
    }

    func prepareFreezeCaches(deck: DeckID, cues: [Int: Double], center: Double, span: Double?, snapshot: PlaybackSnapshot) {
        guard canPrepareSavedCueAudio, generations[deck] == snapshot[deck].generation else { return }
        core.prepareFreezePadCaches(deck: deck, cues: cues, snapshot: snapshot)
        core.prepareFreezeWaveformCaches(deck: deck, center: center, span: span, snapshot: snapshot)
    }

    /// Ownership acknowledgements and recorder failures must progress without visual polling.
    func maintainControlState() {
        if recorder?.hasFailed == true, !recordingFinishing {
            recordingFinishing = true
            Task { await finishRecording() }
        }
        if !outputActive { core.processControlsWhileIdle() }
        collectMessages()
        flushPendingControls()
        if !offline {
            checkOutputProgress()
            retryOutputIfDue {
                discardOutputGraph()
                try startOutput()
            }
        }
    }
    private func checkOutputProgress() {
        guard outputActive, !interrupted, !mediaServicesUnavailable,
            outputWatchdog.isStalled(frame: core.renderedOutputFrame)
        else { return }
        let activeDeck = core.snapshot().map(\.anyDeckActive) ?? true
        let pendingStart = sentSources.values.contains { action in
            switch action.lane {
            case .play, .slicePreparationPlay, .recall: return true
            case .performance(_, let kind): return kind == PerformanceAction.touch.rawValue
            default: return false
            }
        }
        guard activeDeck || pendingStart || isRecording, let nativeSource else { return }
        guard nativeSource.suspendIfIdle() else {
            if !reportedBusyRenderer {
                reportedBusyRenderer = true
                appendMessage(.init(commandID: 0, generation: 0,
                                    error: .cache("Audio rendering stalled. Waiting for the callback to finish.")))
            }
            return
        }
        let allowRestart = outputWatchdog.takeRestart()
        receiveOutputEvent(.renderStalled(allowRestart: allowRestart))
    }

    func startControlMaintenance() {
        guard controlMaintenanceTimer == nil else { return }
        controlMaintenanceTimer = ControlMaintenanceTimer { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.maintainControlState()
                if self.outputActive, let readback = self.headphoneCueReadback, let mask = self.core.headphoneCueMask {
                    readback(mask)
                }
            }
        }
    }
    private func appendMessage(_ message: TransportAcknowledgement) {
        if messages.count >= Self.maximumPendingMessages {
            // UI feedback is bounded even when hardware controls run with the screen off.
            if message.error == nil { return }
            if let success = messages.firstIndex(where: { $0.error == nil }) {
                messages.remove(at: success)
            } else {
                messages.removeFirst()
            }
        }
        messages.append(message)
    }
    private func collectMessages() {
        for message in core.acknowledgements() {
            if recoveryAwaitedCommands.contains(message.commandID) {
                recoveryAcknowledgements[message.commandID] = message
            }
            if adaptiveResults[message.commandID] != nil {
                adaptiveResults[message.commandID] = message.error.map { .rejected($0) } ?? .accepted
            }
            if handleSourceAcknowledgement(message) { continue }
            if message.error != nil { rejectedCommandCount += 1 }
            if let (deck, accepted) = ejectCommits.removeValue(forKey: message.commandID), message.error == nil,
                generations[deck] == message.generation {
                cancelSourcePreparations(deck: deck)
                generations[deck] = nil
                accepted()
            }
            if let (deck, enabled) = pendingKeylock.removeValue(forKey: message.commandID),
                latestKeylock[deck] == message.commandID
            {
                keylockPreference[deck] = message.error == nil ? enabled : core.snapshot()?[deck].keylock ?? enabled
                latestKeylock[deck] = nil
            }
            if let load = loadCommits.removeValue(forKey: message.generation), message.error == nil {
                generations[load.deck] = message.generation
                load.accepted(message.generation)
            }
            if loadResults[message.generation] != nil {
                loadResults[message.generation] = message.error.map { .rejected($0) } ?? .accepted
            }
            appendMessage(message)
        }
        continuePlayAfterGrid()
    }
    enum OutputEvent: Sendable {
        case configurationChanged
        case renderStalled(allowRestart: Bool)
        case routeChanged(disconnected: Bool)
        case interruptionBegan
        case interruptionEnded(shouldResume: Bool)
        case mediaServicesLost
        case mediaServicesReset
    }

    private func suspendOutput() {
        outputWatchdog.disarm()
        reportedBusyRenderer = false
        outputRetryAt = nil
        outputStartIdentity &+= 1
        outputStartTask?.cancel()
        outputStartTask = nil
        nativeSource?.suspendAndWait()
        engine?.pause()
        outputActive = false
        #if os(macOS)
            timingActivity = nil
        #endif
    }

    private func discardOutputGraph() {
        outputGraphIdentity &+= 1
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
        engineObserver = nil
        engine?.stop()
        engine = nil
        source = nil
        nativeSource = nil
        #if os(iOS)
            requestedCaptureDevice = nil
            attachedCaptureDevice = nil
            s4CaptureChannels = 0
            core.setFactoryInput(layout: 0, mask: 0)
            enabledCaptureDevice = nil
            core.setMicrophoneEnabled(false)
        #endif
    }

    func handleOutputEvent(
        _ event: OutputEvent, outputs: [AudioOutputDevice]? = nil, restart: () throws -> Void
    ) {
        let hadOutput = outputActive || outputStartTask != nil || outputRecoveryPending
            || (offline && core.snapshot().map(\.anyDeckActive) == true)
        let previousRoute = outputRoute
        let previousAutomaticDevice = automaticOutputDevice
        let previousOriginalZ1 = originalZ1OutputID
        let awaitingZ1Route = interrupted && previousOriginalZ1 != nil && outputs?.isEmpty == true
        switch event {
        case .configurationChanged where awaitingZ1Route, .routeChanged(disconnected: false) where awaitingZ1Route:
            // Keep the Z1 port ID while the interrupted session cannot identify an output.
            break
        case .configurationChanged, .renderStalled, .routeChanged, .mediaServicesReset:
            if let outputs { updateOutputDevice(outputs) }
        case .interruptionEnded where previousOriginalZ1 != nil:
            if let outputs { updateOutputDevice(outputs) }
        default:
            break
        }
        // Hold playback when an automatic split output disappears.
        let lostOriginalZ1 = previousOriginalZ1 != nil && previousOriginalZ1 != originalZ1OutputID
        if hadOutput && (previousAutomaticDevice != nil && automaticOutputDevice == nil || lostOriginalZ1) {
            resumeRequiresPlay = true
        }
        switch event {
        case .interruptionBegan:
            interrupted = true
        case .interruptionEnded(let shouldResume):
            interrupted = false
            if !shouldResume && outputRecoveryPending { resumeRequiresPlay = true }
        case .mediaServicesLost:
            mediaServicesUnavailable = true
        case .mediaServicesReset:
            mediaServicesUnavailable = false
            interrupted = false
            if hadOutput { resumeRequiresPlay = true }
        case .routeChanged(let disconnected):
            // A disconnect can arrive before the output list drops the Z1 port.
            if disconnected && hadOutput && (previousOriginalZ1 != nil || outputRoute == .stereoMaster) {
                resumeRequiresPlay = true
            }
        case .renderStalled(let allowRestart):
            if !allowRestart { resumeRequiresPlay = true }
            #if os(iOS)
                let ports = Set(AVAudioSession.sharedInstance().currentRoute.outputs.map(\.uid))
                if !outputPortIDs.isEmpty, ports != outputPortIDs { resumeRequiresPlay = true }
            #endif
        case .configurationChanged:
            break
        }

        switch event {
        case .interruptionEnded where !lostOriginalZ1:
            break
        case .routeChanged(disconnected: false)
            where previousRoute == outputRoute && previousAutomaticDevice == automaticOutputDevice
                && previousOriginalZ1 == originalZ1OutputID
                && outputActive && engine?.isRunning == true:
            return
        default:
            if hadOutput {
                outputRecoveryPending = true
                suspendOutput()
                collectMessages()
                core.processControlsWhileIdle()
                collectMessages()
            }
            #if os(iOS)
                let reopenS4Input = Self.isS4Capture(requestedCaptureDevice) && requestedCaptureDevice == automaticOutputDevice
                    ? requestedCaptureDevice : nil
            #endif
            if hadOutput || engine != nil { discardOutputGraph() }
            #if os(iOS)
                if let reopenS4Input { requestedCaptureDevice = reopenS4Input }
            #endif
        }

        guard outputRecoveryPending else { return }
        #if os(iOS)
            if outputRoute == .stereoMaster, !outputPortIDs.isEmpty,
                outputPortIDs.isDisjoint(with: AVAudioSession.sharedInstance().currentRoute.outputs.map(\.uid))
            {
                resumeRequiresPlay = true
            }
        #endif
        guard !interrupted, !mediaServicesUnavailable else { return }
        guard !resumeRequiresPlay else {
            appendMessage(.init(commandID: 0, generation: 0, error: .cache("Press Play to restore audio output.")))
            return
        }
        outputRetries = 0
        do { try restart() } catch { recordOutputFailure(error) }
    }

    private func recordOutputFailure(_ error: Error, now: ContinuousClock.Instant = .now) {
        if outputRecoveryPending, !interrupted, !mediaServicesUnavailable, !resumeRequiresPlay,
            outputRetries < 3
        {
            outputRetryAt = now + .milliseconds(150 * (1 << outputRetries))
            startControlMaintenance()
            return
        }
        outputRetryAt = nil
        let failure = (error as? TransportError) ?? .cache(error.localizedDescription)
        let message: TransportError = outputRecoveryPending
            ? .cache("\(failure.localizedDescription) Press Play to retry audio output.") : failure
        appendMessage(.init(commandID: 0, generation: 0, error: message))
    }

    func retryOutputIfDue(now: ContinuousClock.Instant = .now, restart: () throws -> Void) {
        guard let retryAt = outputRetryAt, now >= retryAt, outputStartTask == nil else { return }
        outputRetryAt = nil
        guard outputRecoveryPending, !outputActive, !interrupted, !mediaServicesUnavailable, !resumeRequiresPlay else {
            return
        }
        outputRetries += 1
        do { try restart() } catch { recordOutputFailure(error, now: now) }
    }

    func resumeOutputIfNeeded(deck: DeckID) throws -> Bool {
        guard !offline else { return false }
        outputWatchdog.resetRecoveryBudget()
        resumeRequiresPlay = false
        guard outputRecoveryPending, core.snapshot()?[deck].phase.active == true else { return false }
        outputRetryAt = nil
        outputRetries = 0
        do { try startOutput(userInitiated: true) } catch {
            recordOutputFailure(error)
            throw error
        }
        return true
    }

    private func receiveOutputEvent(_ event: OutputEvent) {
        #if os(iOS)
            if let device = enabledCaptureDevice,
                !AVAudioSession.sharedInstance().currentRoute.inputs.contains(where: {
                    Self.matchesInput($0, device: device)
                })
            {
                core.setMicrophoneEnabled(false)
                enabledCaptureDevice = nil
            }
            let outputs = Self.currentAudioOutputs
            let device = automaticAudioDevice(outputs)
            if device != "S3", device != "S4 Mk2", device != "S4 Mk3 Bridge", device != "S4 Mk3", device != "S4 Mk1 Bridge", device != "MX2 Bridge" { core.setPreviewGeneration(0) }
            handleOutputEvent(event, outputs: outputs) {
                do { try startOutput() } catch {
                    guard Self.isS4Capture(requestedCaptureDevice) else { throw error }
                    discardOutputGraph()
                    try startOutput()
                }
            }
        #else
            handleOutputEvent(event) { try startOutput() }
        #endif
    }

    #if os(iOS)
        private static var currentAudioOutputs: [AudioOutputDevice] {
            AVAudioSession.sharedInstance().currentRoute.outputs.map {
                .init(name: $0.portName, wired: $0.portType == .usbAudio || $0.portType == .lineOut, uid: $0.uid)
            }
        }

        private func observeAudioSession() {
            guard sessionObservers.isEmpty else { return }
            func observe(_ name: Notification.Name, decode: @escaping @Sendable (Notification) -> OutputEvent?) {
                sessionObservers.append(NotificationCenter.default.addObserver(
                    forName: name, object: nil, queue: nil
                ) { [weak self] notification in
                    guard let event = decode(notification) else { return }
                    Task { @MainActor [weak self] in self?.receiveOutputEvent(event) }
                })
            }
            observe(AVAudioSession.interruptionNotification) { notification in
                guard let value = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                    let type = AVAudioSession.InterruptionType(rawValue: value) else { return nil }
                switch type {
                case .began: return .interruptionBegan
                case .ended:
                    let value = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                    return .interruptionEnded(shouldResume: AVAudioSession.InterruptionOptions(rawValue: value).contains(.shouldResume))
                @unknown default: return nil
                }
            }
            observe(AVAudioSession.routeChangeNotification) { notification in
                let value = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                guard value != AVAudioSession.RouteChangeReason.categoryChange.rawValue,
                    value != AVAudioSession.RouteChangeReason.override.rawValue else { return nil }
                return .routeChanged(disconnected: value == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue)
            }
            observe(AVAudioSession.mediaServicesWereLostNotification) { _ in .mediaServicesLost }
            observe(AVAudioSession.mediaServicesWereResetNotification) { _ in .mediaServicesReset }
        }
    #endif

    func installPad(_ asset: PCMAsset?, slot: Int) throws -> UInt64 {
        let generation = try core.setPadAsset(asset, slot: slot)
        if !outputActive { core.processControlsWhileIdle() }
        return generation
    }

    func triggerPad(_ slot: Int, generation: UInt64, enabled: Bool) throws {
        if enabled && !offline { try startOutput() }
        try core.playPad(slot, generation: generation, enabled: enabled)
        if !outputActive { core.processControlsWhileIdle() }
    }

    func setPadGain(_ value: Double) throws {
        try core.setPadGain(value)
        if !outputActive { core.processControlsWhileIdle() }
    }

    #if os(iOS)
        private var requestedCaptureDevice: String?
        private var attachedCaptureDevice: String?
        private var enabledCaptureDevice: String?
        var s2MicEnabled: Bool { enabledCaptureDevice == "S2 Mk3" }
        var s2MK2MicEnabled: Bool { enabledCaptureDevice == "S2 Mk2" }
        var s2MicrophoneActive: Bool { s2MicEnabled || s2MK2MicEnabled }
        var s3ExtEnabled: Bool { enabledCaptureDevice == "S3" }
        private var s4CaptureChannels: UInt32 = 0
        private var factoryCaptureMask: UInt32 = 0

        private static func factoryCaptureChannels(_ device: String?) -> UInt32? {
            switch device {
            case "Z2 Bridge": 6
            case "S8 Bridge": 4
            case "MX2 Bridge": 1
            default: nil
            }
        }

        func setFactoryCapture(_ enabled: Bool, device: String, mask: UInt32 = 0, mic: Bool = false) throws {
            guard let channels = Self.factoryCaptureChannels(device) else { return }
            factoryCaptureMask = mask
            if enabledCaptureDevice != device || !enabled {
                try setCaptureEnabled(enabled, device: device)
            }
            guard enabled else { return }
            if channels > 1 {
                core.setFactoryInput(layout: channels, mask: mask)
                if device == "Z2 Bridge" { core.setS4MicLevel(mic ? 1 : 0) }
            }
        }

        func factoryCaptureActive(_ device: String) -> Bool { enabledCaptureDevice == device }
        var s4InputChannels: UInt32 { Self.isS4Capture(enabledCaptureDevice) ? s4CaptureChannels : 0 }

        private static func isS4Capture(_ device: String?) -> Bool {
            device == "S4 Mk2" || device == "S4 Mk1 Bridge" || device == "Z2 Bridge" || device == "S8 Bridge"
        }

        private func enableS4Capture(_ device: String) {
            if let channels = Self.factoryCaptureChannels(device) {
                core.setFactoryInput(layout: channels, mask: factoryCaptureMask)
            } else if device == "S4 Mk1 Bridge" {
                core.enableS4MK1Input(true)
            } else {
                core.setS4InputChannels(s4CaptureChannels)
            }
        }

        func controlS4MK1LoopRecorder(_ action: PerformanceLoopRecorderAction) throws {
            if action == .record || action == .play {
                guard automaticOutputDevice == "S4 Mk1 Bridge" else { throw TransportError.stale }
                try startOutput()
                guard automaticOutputDevice == "S4 Mk1 Bridge", outputRoute == .masterAndHeadphones else {
                    throw TransportError.stale
                }
            }
            try core.controlLoopRecorder(action)
            if !outputActive { core.processControlsWhileIdle() }
        }

        var canOpenS2Mic: Bool { canOpenCapture(device: "S2 Mk3") }
        func canOpenCapture(device: String) -> Bool {
            if Self.isS4Capture(device) || (device == "S2 Mk2" && attachedCaptureDevice != device) {
                guard preparationTasks.isEmpty, pendingTransport.isEmpty else { return false }
            }
            return attachedCaptureDevice == device
                || (outputStartTask == nil && recorder == nil && recordingStartTask == nil
                    && core.playingPads == 0 && core.previewGeneration == 0 && !core.loopRecorderState.isActive
                    && core.snapshot().map { !$0.anyDeckActive } == true)
        }

        func startNativePreviewOutput(device: String) throws {
            guard automaticOutputDevice == device, outputRoute == .masterAndHeadphones else {
                throw TransportError.cache("Connect the \(device) audio output before previewing.")
            }
            try startOutput()
            guard automaticOutputDevice == device, outputRoute == .masterAndHeadphones else {
                throw TransportError.cache("Connect the \(device) audio output before previewing.")
            }
        }

        func setS2MicEnabled(_ enabled: Bool) throws {
            try setCaptureEnabled(enabled, device: "S2 Mk3")
        }

        func setCaptureEnabled(_ enabled: Bool, device: String) throws {
            if !enabled {
                if Self.isS4Capture(device), requestedCaptureDevice == device { requestedCaptureDevice = nil }
                if enabledCaptureDevice == device {
                    if Self.factoryCaptureChannels(device) != nil { core.setFactoryInput(layout: 0, mask: 0) }
                    core.setMicrophoneEnabled(false)
                    enabledCaptureDevice = nil
                }
                return
            }
            guard !offline, automaticOutputDevice == device, canOpenCapture(device: device),
                AVAudioApplication.shared.recordPermission == .granted
            else {
                throw TransportError.cache("Pause playback before opening the \(device) input.")
            }
            let openingInput = attachedCaptureDevice != device
            if openingInput {
                suspendOutput()
                discardOutputGraph()
                requestedCaptureDevice = device
            }
            do {
                try startOutput()
                guard attachedCaptureDevice == device,
                    AVAudioSession.sharedInstance().currentRoute.inputs.contains(where: {
                        Self.matchesInput($0, device: device)
                    })
                else {
                    throw TransportError.cache("The \(device) input is unavailable on this connection.")
                }
                if device == "S2 Mk2" || device == "S2 Mk3" || device == "MX2 Bridge" {
                    core.setExternalInputMix(level: 1, cue: false)
                }
                if Self.isS4Capture(device) {
                    requestedCaptureDevice = device
                    enableS4Capture(device)
                } else {
                    core.setMicrophoneEnabled(true)
                }
                enabledCaptureDevice = device
            } catch {
                let restorePlayback = (device == "S2 Mk2" || Self.factoryCaptureChannels(device) != nil) && openingInput
                if restorePlayback, outputActive { suspendOutput() }
                if !outputActive { discardOutputGraph() }
                if restorePlayback || Self.isS4Capture(device) {
                    let session = AVAudioSession.sharedInstance()
                    try? session.setCategory(.playback, mode: .default)
                    updateOutputDevice(Self.currentAudioOutputs)
                }
                throw error
            }
        }

        private static func matchesInput(_ port: AVAudioSessionPortDescription, device: String) -> Bool {
            AudioOutputDevice(name: port.portName, wired: port.portType == .usbAudio || port.portType == .lineIn)
                .automaticSplitOutputName == device
        }
    #endif

    private func startOutput(userInitiated: Bool = false) throws {
        guard !outputActive, outputStartTask == nil else { return }
        guard (!interrupted || userInitiated), !mediaServicesUnavailable, !resumeRequiresPlay else {
            throw TransportError.cache("Audio output is paused.")
        }
        #if os(iOS)
            observeAudioSession()
            let session = AVAudioSession.sharedInstance()
            let captureDevice = requestedCaptureDevice == automaticOutputDevice ? requestedCaptureDevice : nil
            try session.setCategory(captureDevice == nil ? .playback : .playAndRecord, mode: .default)
            try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
            // Routes may refuse preferences. The renderer also supports converted buffers.
            try? session.setPreferredSampleRate(core.sampleRate)
            try? session.setPreferredIOBufferDuration(512 / core.sampleRate)
            try session.setActive(true)
            if userInitiated { interrupted = false }
            let previousRoute = outputRoute
            let previousOriginalZ1 = originalZ1OutputID
            updateOutputDevice(Self.currentAudioOutputs)
            if outputRecoveryPending, !userInitiated,
                (previousOriginalZ1 != nil && previousOriginalZ1 != originalZ1OutputID ||
                    previousRoute == .masterAndHeadphones && outputRoute != previousRoute ||
                    outputRoute == .stereoMaster && !outputPortIDs.isEmpty &&
                    outputPortIDs.isDisjoint(with: session.currentRoute.outputs.map(\.uid)))
            {
                resumeRequiresPlay = true
                throw TransportError.cache("Press Play to restore audio output.")
            }
            if previousRoute != outputRoute || previousOriginalZ1 != originalZ1OutputID { discardOutputGraph() }
            if let captureDevice {
                guard automaticOutputDevice == captureDevice,
                    let port = session.availableInputs?.first(where: { Self.matchesInput($0, device: captureDevice) })
                else { throw TransportError.cache("The \(captureDevice) does not expose an audio input.") }
                if session.preferredInput?.uid != port.uid { try session.setPreferredInput(port) }
                if Self.isS4Capture(captureDevice) {
                    let channels = Int(Self.factoryCaptureChannels(captureDevice)
                        ?? (captureDevice == "S4 Mk2" && session.maximumInputNumberOfChannels >= 6 ? 6 : 4))
                    if session.inputNumberOfChannels != channels {
                        try? session.setPreferredInputNumberOfChannels(channels)
                    }
                }
                guard session.currentRoute.inputs.contains(where: { $0.uid == port.uid }),
                    Self.currentAudioOutputs.count == 1,
                    Self.currentAudioOutputs.first?.automaticSplitOutputName == captureDevice
                else {
                    throw TransportError.cache("The \(captureDevice) input is unavailable on this connection.")
                }
            }
            if outputRoute == .masterAndHeadphones {
                guard session.maximumOutputNumberOfChannels >= 4 else {
                    throw TransportError.cache(
                        automaticOutputDevice.map { "The \($0) audio connection does not expose four channels. Reconnect the device." }
                            ?? "Separate headphone monitoring requires a four-channel output device.")
                }
                if session.outputNumberOfChannels != 4 { try session.setPreferredOutputNumberOfChannels(4) }
            }
        #endif
        if engine == nil {
            let engine = AVAudioEngine()
            let channels: AVAudioChannelCount = outputRoute == .masterAndHeadphones ? 4 : 2
            let hardware = engine.outputNode.outputFormat(forBus: 0)
            guard channels == 2 || hardware.channelCount >= 4 else {
                throw TransportError.cache(
                    "Separate headphone monitoring requires a four-channel output device. Master uses 1–2; headphones use 3–4."
                )
            }
            let format = try outputRoute.format(sampleRate: core.sampleRate, device: automaticOutputDevice)
            let ownership = core.nativeAudioRenderOwnership(metrics: callbackMetrics)
            guard
                let native = TDJNativeAudioSource(
                    channels: channels, core: ownership.engineHandle, recording: ownership.recordingHandle,
                    metrics: ownership.metricsHandle, traceThreadCPU: ownership.tracesThreadCPU,
                    validationSilence: validationMode, keepAlive: ownership)
            else { throw TransportError.allocation }
            native.setMainCompressorEnabled(mainCompressorEnabled)
            native.setMeasuresZ1Cue(originalZ1OutputID != nil)
            guard let source = native.makeNode(format: format) else { throw TransportError.allocation }
            engine.attach(source)
            engine.connect(source, to: engine.mainMixerNode, format: format)
            if channels == 4 {
                let outputFormat = try outputRoute.format(sampleRate: hardware.sampleRate, device: automaticOutputDevice)
                engine.connect(engine.mainMixerNode, to: engine.outputNode, format: outputFormat)
            }
            #if os(iOS)
                if let captureDevice {
                    let input = engine.inputNode
                    let format = input.outputFormat(forBus: 0)
                    if let channels = Self.factoryCaptureChannels(captureDevice), format.channelCount != channels {
                        throw TransportError.cache("Reconnect the \(captureDevice) with its input-enabled gadget.")
                    }
                    guard captureDevice != "S4 Mk1 Bridge" || format.channelCount == 4 else {
                        throw TransportError.cache("The S4 Mk1 bridge requires four input channels.")
                    }
                    let sink = Self.isS4Capture(captureDevice)
                        ? native.makeS4InputSink(format: format)
                        : native.makeMicrophoneSink(format: format, stereo: captureDevice == "S3")
                    guard let sink else {
                        throw TransportError.cache("The \(captureDevice) input channels are unavailable.")
                    }
                    if Self.isS4Capture(captureDevice) { s4CaptureChannels = format.channelCount }
                    engine.attach(sink)
                    engine.connect(input, to: sink, format: format)
                    attachedCaptureDevice = captureDevice
                }
            #endif
            self.engine = engine
            self.source = source
            self.nativeSource = native
            outputGraphIdentity &+= 1
            let identity = outputGraphIdentity
            engineObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.outputGraphIdentity == identity else { return }
                    self.receiveOutputEvent(.configurationChanged)
                }
            }
        }
        guard let engine, let source else { throw TransportError.allocation }
        let hardware = engine.outputNode.outputFormat(forBus: 0)
        let requiredChannels: AVAudioChannelCount = outputRoute == .masterAndHeadphones ? 4 : 2
        guard hardware.sampleRate.isFinite, hardware.sampleRate > 0, hardware.channelCount >= requiredChannels else {
            throw TransportError.cache("No audio output is available.")
        }
        guard nativeSource?.resume() ?? true else { throw TransportError.protectedDeck }
        engine.prepare()
        try core.configureMaximumOutputFrames(source.auAudioUnit.maximumFramesToRender)
        let preparedOriginalZ1 = originalZ1OutputID
        let state = core.snapshot()
        if state?.anyDeckActive == true {
            outputStartIdentity &+= 1
            let identity = outputStartIdentity
            let core = core
            outputStartTask = Task { [weak self] in
                defer { if self?.outputStartIdentity == identity { self?.outputStartTask = nil } }
                do {
                    while true {
                        try await core.prepareActiveSourcesForOutput()
                        try Task.checkCancellation()
                        guard let self, self.outputStartIdentity == identity else { return }
                        self.collectMessages()
                        let state = core.snapshot()
                        guard state?.anyDeckActive == true || self.recorder != nil
                        else { return }
                        let maximum = source.auAudioUnit.maximumFramesToRender
                        if maximum != core.configuredMaximumOutputFrames {
                            try core.configureMaximumOutputFrames(maximum)
                            continue
                        }
                        guard try core.outputSourcesAreReady() else { continue }
                        try self.startPreparedOutput(engine, originalZ1: preparedOriginalZ1)
                        return
                    }
                } catch is CancellationError {} catch {
                    guard let self, self.outputStartIdentity == identity else { return }
                    self.recordOutputFailure(error)
                }
            }
        } else {
            try startPreparedOutput(engine, originalZ1: preparedOriginalZ1)
        }
    }
    func validatePreparedOriginalZ1Output(expected: String?, outputs: [AudioOutputDevice]) throws {
        guard expected != Self.originalZ1OutputID(in: outputs) else { return }
        updateOutputDevice(outputs)
        discardOutputGraph()
        outputRecoveryPending = true
        if expected != nil {
            resumeRequiresPlay = true
            throw TransportError.cache("Press Play to restore audio output.")
        }
        throw TransportError.cache("Audio output changed to the Z1. Preparing the new route.")
    }

    private func startPreparedOutput(_ engine: AVAudioEngine, originalZ1: String?) throws {
        #if os(iOS)
            try validatePreparedOriginalZ1Output(expected: originalZ1, outputs: Self.currentAudioOutputs)
        #endif
        #if os(macOS)
            let activity = PlaybackTimingActivity()
        #endif
        outputActive = true
        do {
            try engine.start()
            outputWatchdog.arm(frame: core.renderedOutputFrame)
            outputRecoveryPending = false
            outputRetryAt = nil
            #if os(iOS)
                outputPortIDs = Set(AVAudioSession.sharedInstance().currentRoute.outputs.map(\.uid))
                if let device = requestedCaptureDevice, Self.isS4Capture(device), attachedCaptureDevice == device {
                    enableS4Capture(device)
                    enabledCaptureDevice = device
                }
            #endif
            #if os(macOS)
                timingActivity = activity
            #endif
            startControlMaintenance()
        } catch {
            nativeSource?.suspendAndWait()
            outputActive = false
            throw error
        }
    }
}

extension PlaybackController {
    private enum SourceLane: Hashable, Sendable {
        case play(DeckID)
        case tempo
        case freeRate(DeckID)
        case sync(DeckID)
        case keylock(DeckID)
        case grid(DeckID)
        case gridGroup(Set<DeckID>)
        case seek(DeckID)
        case recall(DeckID)
        case performance(DeckID, Int32)
        case touchRelease(DeckID)
        case slicePreparationPlay(DeckID)
        case rollRelease(DeckID)
        init(_ control: SourceControl) {
            switch control {
            case .brake(_, _, let deck, _): self = .performance(deck, 23)
            case .play(let deck, _, _), .stop(let deck, _), .promoteHotcue(let deck, _, _, _, _): self = .play(deck)
            case .slicePreparationPlay(let deck, _, _, _): self = .slicePreparationPlay(deck)
            case .tempo: self = .tempo
            case .freeRate(_, let deck, _): self = .freeRate(deck)
            case .sync(_, let deck, _), .restoreSync(let deck, _, _): self = .sync(deck)
            case .keylock(_, let deck, _): self = .keylock(deck)
            case .grid(_, let deck, _, _, let peers):
                self = peers.isEmpty ? .grid(deck) : .gridGroup(Set(peers.keys).union([deck]))
            case .adaptiveMap(_, let deck, _, _): self = .grid(deck)
            case .seek(_, let deck, _, _): self = .seek(deck)
            case .stripePreviewJump(_, let deck, _, _, _), .playingHotcue(_, let deck, _):
                self = .performance(deck, PerformanceAction.jump.rawValue)
            case .ordinaryFreeze(_, let deck, _, _, _, _), .controllerScratchMotion(let deck, _, _, _, _, _):
                self = .performance(deck, PerformanceAction.touch.rawValue)
            case .cueRecall(let deck, _, _, _, _, let preview):
                self = preview ? .performance(deck, PerformanceAction.touch.rawValue) : .recall(deck)
            case .parkMemoryMark(let deck, _, _, _): self = .recall(deck)
            case .releasePromotedHotcue(let deck, _, _, _, _): self = .performance(deck, PerformanceAction.loop.rawValue)
            case .parkSlicingHotcue(let deck, _, _, _), .controllerScratchResume(let deck, _, _, _, _, _, _):
                self = .touchRelease(deck)
            case .performance(let action, let deck, _, let value, _, let enabled, _, _, _, _, _, _):
                switch (action, enabled) {
                case (.touch, false) where value == SourceControl.restartPadPreviewValue
                    || value == SourceControl.beginPadPreviewDragValue:
                    self = .performance(deck, PerformanceAction.jump.rawValue)
                case (.touch, false): self = .touchRelease(deck)
                case (.loopRoll, false): self = .rollRelease(deck)
                default: self = .performance(deck, action.rawValue)
                }
            }
        }
        var prioritizesRelease: Bool {
            switch self {
            // Apply the Play decision before a later lift of the same contact.
            case .slicePreparationPlay, .touchRelease, .rollRelease: true
            default: false
            }
        }
        var retriesWhenFull: Bool {
            switch self {
            case .play, .slicePreparationPlay, .seek, .recall, .sync, .freeRate, .keylock, .touchRelease, .rollRelease:
                return true
            case .performance(_, let action):
                switch action {
                case PerformanceAction.touch.rawValue, PerformanceAction.rate.rawValue,
                    PerformanceAction.jump.rawValue, PerformanceAction.loop.rawValue, PerformanceAction.loopRoll.rawValue:
                    return true
                default:
                    return false
                }
            default:
                return false
            }
        }
        var deck: DeckID? {
            switch self {
            case .tempo, .gridGroup: nil
            case .play(let deck), .slicePreparationPlay(let deck), .freeRate(let deck), .sync(let deck), .keylock(let deck), .grid(let deck),
                .seek(let deck), .recall(let deck), .performance(let deck, _), .touchRelease(let deck), .rollRelease(let deck):
                deck
            }
        }
        var gridDestinations: Set<DeckID> {
            switch self {
            case .grid(let deck): [deck]
            case .gridGroup(let decks): decks
            default: []
            }
        }
    }
    private struct TrackedSource: Sendable {
        let identity: UInt64
        let control: SourceControl
        let lane: SourceLane
        let canPrepare: Bool
        let retryWhenFull: Bool
        var sliceDeadline: Double?
        var playRetry: ColdSyncedPlay?
        var retriesWhenFull: Bool { retryWhenFull || lane.retriesWhenFull }
        var stopsTransport: Bool {
            switch control {
            case .play(_, _, true), .stop: true
            default: false
            }
        }
        var prioritizesSubmission: Bool {
            stopsTransport || control.isHotcuePreviewPark
        }
    }
    public var preparingSourceDecks: Set<DeckID> {
        Set(preparationTasks.keys.flatMap { lane in
            if case .gridGroup(let decks) = lane { return Array(decks) }
            return lane.deck.map { [$0] } ?? Array(generations.keys)
        })
    }
    private func playGridDependencies(_ deck: DeckID, snapshot: PlaybackSnapshot) -> Set<DeckID> {
        guard beatLockEnabled else { return [deck] }
        let peer = snapshot.deckIDs.first { $0 != deck && snapshot[$0].phase == .playing && snapshot[$0].timing != nil }
        return peer.map { [deck, $0] } ?? [deck]
    }
    func gridCommandPending(for decks: Set<DeckID>) -> Bool {
        latestSources.keys.contains { !$0.gridDestinations.isDisjoint(with: decks) }
    }
    private func gridWorkPending(for decks: Set<DeckID>) -> Bool {
        magneticGridFits.values.contains { !$0.isDisjoint(with: decks) } || gridCommandPending(for: decks)
    }
    private func cancelPlayAfterGrid(affectedBy decks: Set<DeckID>) {
        guard !decks.isEmpty, !playAfterGrid.isEmpty, let snapshot = core.snapshot() else { return }
        playAfterGrid.removeAll { !playGridDependencies($0.deck, snapshot: snapshot).isDisjoint(with: decks) }
    }
    private func continuePlayAfterGrid() {
        for request in playAfterGrid {
            let deck = request.deck
            let generation = request.generation
            guard let index = playAfterGrid.firstIndex(where: { $0.deck == deck && $0.generation == generation }) else { continue }
            guard let snapshot = core.snapshot() else { return }
            let state = snapshot[deck]
            guard state.generation == generation, generations[deck] == generation,
                [.ready, .paused, .ended].contains(state.phase), !state.touchActive
            else {
                playAfterGrid.remove(at: index)
                continue
            }
            if state.synced, gridWorkPending(for: playGridDependencies(deck, snapshot: snapshot)) { continue }
            playAfterGrid.remove(at: index)
            do { try play(deck) } catch {
                appendMessage(.init(commandID: 0, generation: generation, error: (error as? TransportError) ?? .invalid))
            }
        }
    }
    public func flushSourcePreparations() async {
        while !preparationTasks.isEmpty || !sentSources.isEmpty || !pendingTransport.isEmpty || outputStartTask != nil {
            if Task.isCancelled { return }
            if !outputActive { core.processControlsWhileIdle() }
            collectMessages()
            flushPendingControls()
            do { try await Task.sleep(for: .milliseconds(5)) } catch { return }
        }
    }
    private func cancelSlicePreparationPlay(deck: DeckID) {
        let requested = slicePreparationPlays.removeValue(forKey: deck)
        let preparing = preparingSliceSources[deck].flatMap { source -> UInt64? in
            guard requested == nil, source.ordinaryFreeze, let state = core.snapshot()?[deck],
                  state.generation == source.generation, state.slicePlayPreparing, state.ordinaryFreezePlayPending
            else { return nil }
            return source.generation
        }
        guard let generation = requested ?? preparing else { return }
        do {
            try submitSource(.slicePreparationPlay(deck, generation, enabled: false), canPrepare: false)
        } catch {
            appendMessage(.init(commandID: 0, generation: generation, error: (error as? TransportError) ?? .invalid))
        }
    }
    private func invalidateSource(_ lane: SourceLane, keepingSlicePlay: Bool = false) {
        pendingTransport[lane] = nil
        if case .play(let deck) = lane { playAfterGrid.removeAll { $0.deck == deck } }
        if case .performance(let deck, PerformanceAction.loop.rawValue) = lane { playAfterLoop[deck] = nil }
        if case .seek(let deck) = lane { stoppedPreviewSeeks.removeValue(forKey: deck)?.settled() }
        if case .touchRelease(let deck) = lane {
            touchAfterRelease[deck] = nil
        }
        if let identity = latestSources[lane] { pendingGridCommits[identity] = nil }
        latestSources[lane] = nil
        pendingTempoTargets[lane] = nil
        preparationTasks.removeValue(forKey: lane)?.cancel()
        preparationIdentities[lane] = nil
        if case .performance(let deck, PerformanceAction.touch.rawValue) = lane {
            if !keepingSlicePlay { cancelSlicePreparationPlay(deck: deck) }
            preparingSliceSources[deck] = nil
        }
    }
    private func cancelSourcePreparations(deck: DeckID? = nil) {
        if let deck { cancelPlayAfterGrid(affectedBy: [deck]) }
        else { playAfterGrid.removeAll() }
        for lane in Array(latestSources.keys) {
            if let deck {
                if case .gridGroup(let decks) = lane {
                    guard decks.contains(deck) else { continue }
                } else {
                    guard lane.deck == deck else { continue }
                }
            }
            invalidateSource(lane, keepingSlicePlay: true)
        }
        for entry in Array(slicePreparationPlays.keys) where deck == nil || entry == deck {
            cancelSlicePreparationPlay(deck: entry)
        }
    }
    private func cancelPerformancePreparations(deck: DeckID, keepingTouch: Bool = false) {
        for lane in Array(latestSources.keys) {
            guard lane.deck == deck else { continue }
            if keepingTouch, lane == .performance(deck, PerformanceAction.touch.rawValue) { continue }
            switch lane {
            case .performance, .recall: invalidateSource(lane)
            default: break
            }
        }
    }
    @discardableResult private func submitSource(
        _ control: SourceControl, canPrepare: Bool = true, retryWhenFull: Bool = false, gridCommit: GridCommit? = nil
    ) throws -> UInt64 {
        switch control {
        case .tempo, .keylock: break
        case .grid(_, _, _, _, let peers) where !peers.isEmpty: break
        case .performance(.touch, let deck, _, _, _, _, _, _, _, _, _, _), .parkSlicingHotcue(let deck, _, _, _),
             .controllerScratchMotion(let deck, _, _, _, _, _), .controllerScratchResume(let deck, _, _, _, _, _, _),
             .ordinaryFreeze(_, let deck, _, _, _, _):
            invalidateRecovery(deck: deck, submitCancellation: false)
        case .play, .stop, .slicePreparationPlay, .promoteHotcue: invalidateRecovery(submitCancellation: false)
        default: invalidateRecovery(deck: control.deck)
        }
        let lane: SourceLane
        if case .performance(.loop, let deck, let generation, _, _, false, _, _, _, _, _, _) = control,
            let state = core.snapshot()?[deck], state.generation == generation, state.phase == .playing,
            state.stutterContact == true, state.touchWasPlaying
        {
            lane = .touchRelease(deck)
            invalidateSource(.performance(deck, PerformanceAction.touch.rawValue), keepingSlicePlay: true)
        } else {
            lane = .init(control)
        }
        let slice: (deck: DeckID, source: SliceSource)?
        switch control {
        case .ordinaryFreeze(_, let deck, let generation, _, _, _):
            slice = (deck, .init(generation: generation, ordinaryFreeze: true))
        case .performance(.touch, let deck, let generation, let start, let end, true, _, _, _, _, _, _)
            where end > start || slicePreparationPlays[deck] != nil:
            slice = (deck, .init(generation: generation, ordinaryFreeze: false))
        default:
            slice = nil
        }
        invalidateSource(lane, keepingSlicePlay: slice != nil)
        if let slice { preparingSliceSources[slice.deck] = slice.source }
        nextSourceIdentity &+= 1
        let tracked = TrackedSource(
            identity: nextSourceIdentity, control: control, lane: lane, canPrepare: canPrepare, retryWhenFull: retryWhenFull)
        latestSources[lane] = tracked.identity
        if let gridCommit { pendingGridCommits[tracked.identity] = gridCommit }
        switch control {
        case .tempo(let target, _, _), .freeRate(let target, _, _): pendingTempoTargets[lane] = target
        default: break
        }
        // Let a slice lift use its reserved slot ahead of independent work.
        let canBypassBacklog = control.isSuperSlicerRelease && pendingTransport.keys.allSatisfy { pendingLane in
            guard let pendingDeck = pendingLane.deck else { return false }
            if pendingDeck != lane.deck { return true }
            // A stopped audition parks the cue at any free rate. Play can take ownership.
            guard case .freeRate = pendingLane,
                latestSources[.play(pendingDeck)] == nil, latestSources[.slicePreparationPlay(pendingDeck)] == nil,
                let state = core.snapshot()?[pendingDeck], state.generation == control.generation
            else { return false }
            return state.phase == .paused && state.isWaveformAudition && state.jumpPending && !state.slicePlayPreparing
        }
        if tracked.retriesWhenFull, !tracked.prioritizesSubmission, !canBypassBacklog, !pendingTransport.isEmpty {
            pendingTransport[lane] = tracked
            startControlMaintenance()
            return 0
        }
        do { return try submitTrackedSource(tracked) } catch TransportError.queueFull {
            if tracked.retriesWhenFull {
                pendingTransport[lane] = tracked
                startControlMaintenance()
                return 0
            }
            invalidateSource(lane)
            throw TransportError.queueFull
        } catch {
            if latestSources[lane] == tracked.identity { invalidateSource(lane) }
            throw error
        }
    }
    @discardableResult private func submitTrackedSource(
        _ tracked: TrackedSource, preparations: [SourcePreparation] = []
    ) throws -> UInt64 {
        let identifier = try core.submit(
            tracked.control, preparations: preparations, sliceDeadline: tracked.sliceDeadline, playRetry: tracked.playRetry)
        sentSources[identifier] = tracked
        if let commit = pendingGridCommits.removeValue(forKey: tracked.identity) { gridCommits[identifier] = commit }
        if case .keylock(let enabled, let deck, _) = tracked.control {
            pendingKeylock[identifier] = (deck, enabled)
            latestKeylock[deck] = identifier
        }
        return identifier
    }
    private func handleSourceAcknowledgement(_ message: TransportAcknowledgement) -> Bool {
        guard let tracked = sentSources.removeValue(forKey: message.commandID) else { return false }
        if let commit = gridCommits.removeValue(forKey: message.commandID) {
            if message.error == nil {
                if let snapshot = core.snapshot(), snapshot[commit.deck].generation == commit.generation,
                    snapshot[commit.deck].grid == commit.grid,
                    tracked.control.gridPeers.allSatisfy({
                        snapshot[$0.key].generation == $0.value && snapshot[$0.key].grid == commit.grid
                    })
                {
                    commit.accepted()
                }
            } else if message.error == .sourceCold, latestSources[tracked.lane] == tracked.identity {
                pendingGridCommits[tracked.identity] = commit
            }
        }
        guard latestSources[tracked.lane] == tracked.identity else {
            if let (deck, _) = pendingKeylock.removeValue(forKey: message.commandID),
                latestKeylock[deck] == message.commandID
            {
                latestKeylock[deck] = nil
            }
            return true
        }
        if message.error == .sourceCold {
            pendingKeylock[message.commandID] = nil
            if case .ordinaryFreeze(_, let deck, let generation, _, _, _) = tracked.control {
                if message.retainsFreezePlay {
                    slicePreparationPlays[deck] = generation
                } else if preparingSliceSources[deck]?.liftedDuringFreezePlay == true {
                    invalidateSource(tracked.lane)
                    return true
                }
            }
            if tracked.canPrepare {
                var retry = tracked
                retry.sliceDeadline = message.coldSliceDeadline
                retry.playRetry = message.coldSyncedPlay
                startSourcePreparation(retry)
            } else {
                invalidateSource(tracked.lane)
            }
            return true
        }
        if message.error == .stale, case .tempo = tracked.control {
            startSourcePreparation(tracked)
            return true
        }
        if message.error == nil {
            switch tracked.control {
            case .grid(_, let deck, _, .reset, _), .stripePreviewJump(_, let deck, _, true, _):
                core.prepareScheduledGridReset(deck, commandID: message.commandID)
            case .performance(.touch, let deck, _, let value, _, false, _, _, _, _, _, _)
                where value == SourceControl.restartPadPreviewValue:
                core.prepareScheduledGridReset(deck, commandID: message.commandID)
            case .performance(.loop, let deck, _, _, _, false, 1, _, _, _, _, _):
                core.prepareScheduledSplice(deck, commandID: message.commandID)
            default:
                break
            }
        }
        if message.error != nil { cancelPlayAfterGrid(affectedBy: tracked.lane.gridDestinations) }
        latestSources[tracked.lane] = nil
        pendingTempoTargets[tracked.lane] = nil
        if case .performance(let deck, PerformanceAction.loop.rawValue) = tracked.lane,
            playAfterLoop[deck] == tracked.identity
        {
            playAfterLoop[deck] = nil
            if message.error == nil, generations[deck] == message.generation {
                do { try play(deck) } catch {
                    appendMessage(.init(commandID: 0, generation: message.generation,
                                        error: (error as? TransportError) ?? .invalid))
                }
            }
        }
        if case .performance(let deck, PerformanceAction.touch.rawValue) = tracked.lane {
            preparingSliceSources[deck] = nil
            if message.error == nil {
                slicePreparationPlays[deck] = nil
            } else {
                cancelSlicePreparationPlay(deck: deck)
            }
        }
        if case .seek(let deck) = tracked.lane, let seek = stoppedPreviewSeeks.removeValue(forKey: deck) {
            seek.settled()
            if message.error == nil, generations[deck] == seek.generation {
                do {
                    if let touch = seek.freezeTouch, !seek.freezeTouchLifted || seek.playAfterSeek {
                        try submitSource(touch)
                    }
                    if seek.playAfterSeek { try play(deck) }
                } catch {
                    appendMessage(.init(commandID: 0, generation: seek.generation,
                                        error: (error as? TransportError) ?? .invalid))
                }
            }
        }
        if message.error == .syncUnavailable, case .rollRelease(let deck) = tracked.lane,
            let generation = tracked.control.generation
        {
            parkRollRelease(deck: deck, generation: generation)
        }
        if case .touchRelease(let deck) = tracked.lane {
            if message.error != nil, let park = tracked.control.cueContinuationPark {
                _ = try? submitSource(park, canPrepare: false)
            }
            let next = touchAfterRelease.removeValue(forKey: deck)
            if message.error == nil, let next, generations[deck] == next.generation {
                do { try submitSource(next) } catch {
                    appendMessage(.init(commandID: 0, generation: next.generation ?? 0,
                                        error: (error as? TransportError) ?? .invalid))
                }
            }
        }
        return false
    }
    private func parkRollRelease(deck: DeckID, generation: UInt64) {
        guard generations[deck] == generation else { return }
        _ = try? submitSource(
            .performance(.loopRoll, deck, generation, value: -1, end: 0, enabled: false, quantum: 0),
            canPrepare: false)
        if !outputActive { core.processControlsWhileIdle() }
    }
    private func startSourcePreparation(_ tracked: TrackedSource) {
        guard preparationTasks[tracked.lane] == nil else { return }
        sourcePreparationRequests += 1
        let core = core
        preparationIdentities[tracked.lane] = tracked.identity
        preparationTasks[tracked.lane] = Task { [weak self] in
            var preparations: [SourcePreparation] = []
            defer {
                for preparation in preparations { preparation.asset.releaseSourcePreparation(preparation.ticket) }
                if self?.preparationIdentities[tracked.lane] == tracked.identity {
                    self?.preparationTasks[tracked.lane] = nil
                    self?.preparationIdentities[tracked.lane] = nil
                }
            }
            do {
                guard let snapshot = core.snapshot() else { throw TransportError.stale }
                if let deck = tracked.control.deck, snapshot[deck].generation != tracked.control.generation {
                    throw TransportError.stale
                }
                let peers = tracked.control.gridPeers
                guard peers.allSatisfy({ snapshot[$0.key].generation == $0.value }) else { throw TransportError.stale }
                for deck in snapshot.deckIDs
                where tracked.control.deck == nil || tracked.control.deck == deck || peers[deck] != nil {
                    let generation = snapshot[deck].generation
                    guard let asset = core.asset(generation: generation), asset.isStreamed else { continue }
                    let targets = tracked.control.preparationTargets(
                        snapshot: snapshot, deck: deck, frames: asset.frames, sliceDeadline: tracked.sliceDeadline,
                        playRetry: tracked.playRetry)
                    guard !targets.isEmpty else { continue }
                    let ticket = try await asset.prepareSources(targets, generation: generation, requireReserve: false)
                    preparations.append(.init(asset: asset, deck: deck, generation: generation, ticket: ticket))
                }
                try Task.checkCancellation()
                guard let self, self.latestSources[tracked.lane] == tracked.identity else { return }
                guard !preparations.isEmpty || tracked.control.deck == nil else { throw TransportError.sourceCold }
                self.sourcePreparedCheckpoint?(tracked.control)
                let transferred = preparations
                preparations.removeAll()
                do {
                    try self.submitTrackedSource(tracked, preparations: transferred)
                } catch TransportError.queueFull {
                    guard tracked.retriesWhenFull else { throw TransportError.queueFull }
                    self.pendingTransport[tracked.lane] = tracked
                    self.startControlMaintenance()
                }
                if !self.outputActive {
                    core.processControlsWhileIdle()
                    let state = core.snapshot()
                    if !self.offline, state?.anyDeckActive == true {
                        try self.startOutput()
                    }
                }
            } catch is CancellationError {} catch {
                guard let self, self.latestSources[tracked.lane] == tracked.identity else { return }
                self.cancelPlayAfterGrid(affectedBy: tracked.lane.gridDestinations)
                self.invalidateSource(tracked.lane)
                if case .touchRelease(let deck) = tracked.lane,
                    let generation = tracked.control.generation, self.generations[deck] == generation
                {
                    // Clear the hold even when the streaming worker cannot provide the return audio.
                    _ = try? self.submitSource(
                        tracked.control.cueContinuationPark ?? .parkTouchRelease(deck: deck, generation: generation),
                        canPrepare: false)
                    if !self.outputActive { core.processControlsWhileIdle() }
                }
                if case .rollRelease(let deck) = tracked.lane, let generation = tracked.control.generation {
                    self.parkRollRelease(deck: deck, generation: generation)
                }
                self.sourcePreparationFailures += 1
                if case .keylock(_, let deck, _) = tracked.control {
                    self.latestKeylock[deck] = nil
                    if let enabled = core.snapshot()?[deck].keylock { self.keylockPreference[deck] = enabled }
                }
                let failure = (error as? TransportError) ?? .cache(error.localizedDescription)
                self.appendMessage(.init(commandID: 0, generation: tracked.control.generation ?? 0, error: failure))
            }
        }
    }
}
