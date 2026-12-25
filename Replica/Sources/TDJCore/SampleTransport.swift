import CTDJTransport
import Darwin
import Foundation

public enum PerformanceLoopRecorderAction: Equatable, Sendable {
    case record, play, undo, size, wet(Double)
}

public struct PerformanceLoopRecorderState: OptionSet, Sendable {
    public let rawValue: Int32
    public init(rawValue: Int32) { self.rawValue = rawValue }
    public static let armed = Self(rawValue: 1)
    public static let recording = Self(rawValue: 2)
    public static let playing = Self(rawValue: 4)
    public static let overdubbing = Self(rawValue: 8)
    public static let stored = Self(rawValue: 16)
    public static let hasUndo = Self(rawValue: 32)
    public static let undone = Self(rawValue: 64)
    public var isActive: Bool { !intersection([.armed, .recording, .playing, .overdubbing]).isEmpty }
}

public enum TransportError: Error, LocalizedError, Equatable {
    case allocation, queueFull, stale, unresolved, protectedDeck, invalid, keylockRate, sourceCold, playbackCapacity,
        syncUnavailable, activePerformance, nativeSourceChanged
    case cache(String)
    public var errorDescription: String? {
        switch self {
        case .allocation: "The audio renderer could not allocate its state."
        case .queueFull: "The audio command queue is full."
        case .stale: "The deck changed before this action was accepted."
        case .unresolved: "This action is unavailable while the deck is waiting to start or playing."
        case .protectedDeck: "Pause this deck before replacing its track in the development build."
        case .invalid: "The transport action has invalid musical or audio data."
        case .keylockRate:
            "Keylock supports speed ratios from 0.125 to 8 in this build. Reduce the tempo change or disable Keylock."
        case .sourceCold: "This audio position is still being prepared. Current playback continues."
        case .playbackCapacity: "These playback settings exceed the available audio memory."
        case .syncUnavailable: "This section has no matching beat position."
        case .activePerformance: "Finish braking or release the waveform before this action."
        case .nativeSourceChanged: "The Music file changed during preparation. Load the song again to refresh it."
        case .cache(let message): "Cannot prepare playback: \(message)"
        }
    }
}

/// Immutable PCM storage. Retained by the producer until the render thread retires its generation.
public final class PCMAsset: @unchecked Sendable {
    let pointer: OpaquePointer
    var streamingWorker: PCMStreamWorker?
    typealias StreamCopy = @Sendable (Double, UInt32, Bool) throws -> PCMAsset
    private let streamCopy: StreamCopy?
    private var stemParts: [PCMAsset] = []
    var liveVocalDecoder: (@Sendable () throws -> DecodedAudioSource)?
    private var liveVocalFile: URL?
    public var hasStems: Bool { !stemParts.isEmpty }

    public init(master: PCMAsset, stems: [PCMAsset]) throws {
        guard stems.count == 4 else { throw TransportError.invalid }
        let parts: [OpaquePointer?] = stems.map(\.pointer)
        guard let asset = parts.withUnsafeBufferPointer({ tdj_asset_create_stems(master.pointer, $0.baseAddress) })
        else { throw TransportError.invalid }
        pointer = asset
        frames = master.frames
        sampleRate = master.sampleRate
        savedLoopPCMInput = master.savedLoopPCMInput
        streamCopy = nil
        stemParts = [master] + stems
    }
    var nextSourceRequest: UInt64 = 0
    var accountedStreamingTelemetry = tdj_stream_telemetry()
    public let frames: UInt64
    public let sampleRate: Double
    let savedLoopPCMInput: SavedLoopPCMInput
    public init(interleavedStereo: [Float], sampleRate: Double) throws {
        guard !interleavedStereo.isEmpty, interleavedStereo.count.isMultiple(of: 2),
            interleavedStereo.allSatisfy(\.isFinite),
            let pointer = interleavedStereo.withUnsafeBufferPointer({
                tdj_asset_create($0.baseAddress, UInt64($0.count / 2), sampleRate)
            })
        else { throw TransportError.allocation }
        self.pointer = pointer
        streamCopy = nil
        frames = UInt64(interleavedStereo.count / 2)
        self.sampleRate = sampleRate
        savedLoopPCMInput = .native
    }
    public convenience init(
        mappedFile: URL, frames: UInt64, sampleRate: Double, usesNativeRateForSavedLoopCache: Bool = true
    ) throws {
        try self.init(mappedFile: mappedFile, frames: frames, sampleRate: sampleRate,
                      savedLoopPCMInput: usesNativeRateForSavedLoopCache ? .native : .referenceRateOnly)
    }
    init(mappedFile: URL, frames: UInt64, sampleRate: Double, savedLoopPCMInput: SavedLoopPCMInput) throws {
        guard let pointer = mappedFile.path.withCString({ tdj_asset_map($0, frames, sampleRate) }) else {
            throw TransportError.cache("Invalid or incomplete PCM cache.")
        }
        self.pointer = pointer
        self.frames = frames
        self.sampleRate = sampleRate
        self.savedLoopPCMInput = savedLoopPCMInput
        streamCopy = nil
    }
    public convenience init(
        streamedFile: URL, frames: UInt64, sampleRate: Double, outputSampleRate: Double = 48000,
        maximumOutputFrames: UInt32 = 4096, compactPool: Bool = false, usesNativeRateForSavedLoopCache: Bool = true
    ) throws {
        try self.init(streamedFile: streamedFile, frames: frames, sampleRate: sampleRate, outputSampleRate: outputSampleRate,
                      maximumOutputFrames: maximumOutputFrames, compactPool: compactPool,
                      savedLoopPCMInput: usesNativeRateForSavedLoopCache ? .native : .referenceRateOnly)
    }
    init(
        streamedFile: URL, frames: UInt64, sampleRate: Double, outputSampleRate: Double,
        maximumOutputFrames: UInt32, compactPool: Bool, savedLoopPCMInput: SavedLoopPCMInput
    ) throws {
        var configuration = tdj_stream_config()
        configuration.output_rate = outputSampleRate
        configuration.forward_seconds = 2
        configuration.backward_seconds = 1
        configuration.max_output_frames = maximumOutputFrames
        configuration.reserved = compactPool ? TDJ_STREAM_COMPACT_POOL : 0
        var status = Int32(TDJ_STREAM_INVALID.rawValue)
        guard
            let pointer = streamedFile.path.withCString({
                tdj_asset_open_stream($0, frames, sampleRate, &configuration, &status)
            })
        else {
            try PCMStreamingError.check(status)
            throw TransportError.allocation
        }
        self.pointer = pointer
        self.frames = frames
        self.sampleRate = sampleRate
        self.savedLoopPCMInput = savedLoopPCMInput
        streamingWorker = PCMStreamWorker(pointer: pointer)
        liveVocalFile = streamedFile
        streamCopy = { rate, maximum, compact in
            try PCMAsset(
                streamedFile: streamedFile, frames: frames, sampleRate: sampleRate,
                outputSampleRate: rate, maximumOutputFrames: maximum, compactPool: compact,
                savedLoopPCMInput: savedLoopPCMInput)
        }
    }
    init(streamPointer: OpaquePointer, frames: UInt64, sampleRate: Double, savedLoopPCMInput: SavedLoopPCMInput,
         streamCopy: @escaping StreamCopy) {
        pointer = streamPointer
        self.streamCopy = streamCopy
        self.frames = frames
        self.sampleRate = sampleRate
        self.savedLoopPCMInput = savedLoopPCMInput
        streamingWorker = PCMStreamWorker(pointer: streamPointer)
    }
    package func copyForDeck(outputSampleRate: Double, maximumOutputFrames: UInt32, compactPool: Bool) throws -> PCMAsset {
        try streamCopy?(outputSampleRate, maximumOutputFrames, compactPool) ?? self
    }
    package func liveVocalReader() throws -> (UInt64, Int, UnsafeMutablePointer<Float>) throws -> Void {
        if let liveVocalDecoder {
            let decoder = try liveVocalDecoder()
            return { try decoder.read(first: Int64($0), count: $1, into: $2) }
        }
        if let liveVocalFile {
            let file = try FileHandle(forReadingFrom: liveVocalFile)
            return { first, count, stereo in
                try file.seek(toOffset: first * 8)
                let destination = UnsafeMutableRawBufferPointer(start: stereo, count: count * 8)
                guard let data = try file.read(upToCount: destination.count), data.count == destination.count else {
                    throw PCMStreamingError.readFailed
                }
                data.copyBytes(to: destination)
            }
        }
        return { first, count, stereo in
            guard tdj_asset_read_resident(self.pointer, first, UInt32(count), stereo) else {
                throw PCMStreamingError.readFailed
            }
        }
    }
    deinit { if let streamingWorker { streamingWorker.dispose() } else { PCMAssetDisposal.enqueue(pointer) } }
}

private final class PCMAssetDisposal: @unchecked Sendable {
    private static let queue = DispatchQueue(label: "org.generikdj.pcm-disposal", qos: .utility)
    private let pointer: OpaquePointer
    private init(_ pointer: OpaquePointer) { self.pointer = pointer }
    static func enqueue(_ pointer: OpaquePointer) {
        let ownership = PCMAssetDisposal(pointer)
        queue.async(qos: .utility, flags: .enforceQoS) { tdj_asset_destroy(ownership.pointer) }
    }
}

final class TransportPCMReader {
    let read: (UInt64, Int, UnsafeMutablePointer<Float>) throws -> Void
    init(_ asset: PCMAsset) throws {
        read = try asset.liveVocalReader()
    }
    init(read: @escaping (UInt64, Int, UnsafeMutablePointer<Float>) throws -> Void) {
        self.read = read
    }
    static let copy: tdj_grid_reset_read_frames = { context, first, count, stereo in
        guard let context, let stereo else { return false }
        let reader = Unmanaged<TransportPCMReader>.fromOpaque(context).takeUnretainedValue()
        do {
            try reader.read(first, Int(count), stereo)
            return true
        } catch { return false }
    }
}

private actor GridResetPreparationWorker {
    static let shared = GridResetPreparationWorker()
    func prepare(_ work: @Sendable () -> Bool) -> Bool { work() }
}

private func stripeReferenceInput(_ asset: PCMAsset, native: TransportPCMReader, check: @escaping () throws -> Void)
    -> (frames: UInt64, rate: Double, reader: TransportPCMReader)? {
    let rate = asset.sampleRate
    let referenceRate = ReferenceSavedLoopPCMReader.rate
    switch asset.savedLoopPCMInput {
    case .normalisedFile(let url, let codecs) where rate != referenceRate || !codecs.isEmpty:
        guard (8000...192_000).contains(rate), rate == rate.rounded(), asset.frames <= UInt64(Int64.max / 44_100)
        else { return nil }
        let allowed = rate == referenceRate ? codecs : []
        let frames = asset.frames * 44_100 / UInt64(rate)
        var prepared: TransportPCMReader?
        let reader = TransportPCMReader { first, count, stereo in
            if prepared == nil {
                try check()
                if let source = try? ReferenceSavedLoopPCMReader(url: url, sourceRate: rate, sourceFrames: asset.frames,
                                                                allowedCodecs: allowed, check: check) {
                    prepared = TransportPCMReader(read: source.read)
                } else if rate == referenceRate {
                    prepared = native
                }
            }
            guard let prepared else { throw PCMStreamingError.unsupported }
            try prepared.read(first, count, stereo)
        }
        return (frames, referenceRate, reader)
    case .referenceRateOnly where rate != referenceRate:
        return nil
    case .nativeWave(let url):
        return (asset.frames, rate, native.referenceWave(url: url, rate: rate))
    default:
        return (asset.frames, rate, native)
    }
}

public enum PlaybackPhase: Int32, Codable, Sendable {
    case empty = 0
    case ready, queued, playing, paused, ended
    public var active: Bool { self == .playing || self == .queued }
}

public enum MixerParameter: Int32, Sendable {
    case crossfader = 0
    case master, monitor, cueBlend, volume, gain, low, mid, high, cue, filterX, filterY, filterEnabled
    case crossfaderAssignment
}

public enum CrossfaderAssignment: Int32, Codable, Sendable {
    case left = -1
    case through = 0
    case right = 1

    public func toggling(_ side: Self) -> Self { self == side ? .through : side }
}

public struct DeckMixerSnapshot: Codable, Equatable, Sendable {
    public let volume: Double
    public let gain: Double
    public let low: Double
    public let mid: Double
    public let high: Double
    public let cue: Bool
    public let filterX: Double
    public let filterY: Double
    public let filterEnabled: Bool
    public let crossfaderAssignment: CrossfaderAssignment?
    public let peak: Double
    fileprivate init(_ value: tdj_deck_snapshot) {
        volume = value.volume
        gain = value.gain
        low = value.low
        mid = value.mid
        high = value.high
        cue = value.cue != 0
        filterX = value.filter_x
        filterY = value.filter_y
        filterEnabled = value.filter_enabled != 0
        crossfaderAssignment = CrossfaderAssignment(rawValue: value.crossfader_assignment)
        peak = value.peak
    }
}

public enum PerformanceAction: Int32, Sendable {
    case jump = 10
    case loop, flux, touch, rate
    case loopRoll = 27
}

public enum GrooveSyncState: Int32, Codable, Sendable {
    case solo = 1, acquiring, aligned, limited
}

public struct DeckPlaybackSnapshot: Codable, Equatable, Sendable {
    public let recoveryArmed: Bool
    public let recoveryActive: Bool
    public let recoveryMix: Bool
    public let recoveryStart: Double
    public let recoveryEnd: Double
    public let recoveryMixStart: Double
    public let braking: Bool
    public let brakeRate: Double
    public let loopEnabled: Bool
    private let rolling: Bool?
    public var loopRolling: Bool { rolling == true }
    public let fluxEnabled: Bool
    public let touchActive: Bool
    package let releasedSyncedWaveform: Bool?
    package let retainedSyncNeedsAlignment: Bool?
    public let jumpPending: Bool
    public let loopStart: Double
    public let loopEnd: Double
    public let continuingFrame: Double
    public let performanceRate: Double
    public let freeRate: Double
    public let touchStart: Double
    public let touchEnd: Double
    let stutter: StutterSequence?
    package let stutterContact: Bool?
    let heldStutterRate: Double?
    let stutterPhaseOrigin: Double?
    let pendingStutter: StutterSequence?
    let touchLoopFrame: Double?
    private let promotedSlice: Bool?
    private let preparingSlicePlay: Bool?
    private let ordinaryFreeze: Bool?
    public var slicePlayPreparing: Bool { preparingSlicePlay == true }
    public var slicePlayPromoted: Bool { touchActive && promotedSlice == true }
    package var ordinaryFreezeActive: Bool { touchActive && ordinaryFreeze == true }
    package var ordinaryFreezePlayPending: Bool {
        ordinaryFreeze == true && !touchActive && (phase == .queued || slicePlayPreparing)
    }
    package var isWaveformAudition: Bool {
        (ordinaryFreezeActive && !touchWasPlaying) || isLoopSliceAudition
    }
    public var isLoopSliceAudition: Bool {
        touchActive && !touchWasPlaying && loopEnabled &&
            (touchEnd > touchStart || (jumpPending && !pendingJumpIsLoop && pendingTouchEnd > pendingJumpFrame))
    }
    public var heldSliceLoopReturnFrame: Double? {
        guard fluxEnabled, touchWasPlaying,
              touchEnd > touchStart || (jumpPending && !pendingJumpIsLoop && pendingTouchEnd > pendingJumpFrame)
        else { return nil }
        return touchLoopFrame
    }
    public let touchWasPlaying: Bool
    public let pendingJumpFrame: Double
    public let pendingJumpBeat: Double
    public let pendingTouchEnd: Double
    public let pendingLoopEnd: Double
    let pendingLoopPosition: Double?
    public let pendingJumpIsLoop: Bool
    let pendingGridReset: Bool?
    let spliceCommand: UInt64?
    public let pendingTouchRate: Double
    public let pendingTouchRateValid: Bool
    public let generation: UInt64
    public let mixer: DeckMixerSnapshot
    public let phase: PlaybackPhase
    var needsAudioOutput: Bool {
        phase.active || slicePlayPreparing ||
            (touchActive && (!touchWasPlaying || slicePlayPromoted) && jumpPending && !pendingJumpIsLoop)
    }
    public let synced: Bool
    public let grooveSync: GrooveSyncState?
    public let keylock: Bool
    public let sourceFrame: Double
    let scratchReportFrame: Double?
    let preparedPreviewFrame: Double?
    let earlyPreviewExitFrame: Double?
    private let freezeEntryReportFrame: Double?
    private let scratchReserve: Double?
    var scratchReserveRate: Double { scratchReserve ?? 0 }
    let scratchFluxEntry: Double?
    let scratchFluxDeadline: UInt64?
    public var waveformFrame: Double {
        guard phase == .playing, loopEnabled, !touchActive, !braking, performanceRate == 1 else { return sourceFrame }
        return tdj_loop_display_position(sourceFrame, loopStart, loopEnd)
    }
    package var waveformPlayheadFrame: Double { freezeEntryReportFrame ?? waveformFrame }
    public let sourceBPM: Double
    let sourceSampleRate: Double?
    public let grid: BeatGrid?
    public let adaptiveMap: BeatGridMap?
    public var timing: BeatTiming? { grid.map { BeatTiming(fixed: $0, adaptive: adaptiveMap) } }
    public let speed: Double
    public let targetBeat: Double?
    public let leadInSourceFrame: Double?
    public let lastStartOutputFrame: UInt64
    public let lastMasterAudioFrame: UInt64?
    package let firstZ1CueRenderUptimeNanoseconds: UInt64?
    fileprivate init(_ value: tdj_deck_snapshot) {
        recoveryArmed = value.recovery_armed != 0
        recoveryActive = value.recovery_active != 0
        recoveryMix = value.recovery_mix != 0
        recoveryStart = value.recovery_start
        recoveryEnd = value.recovery_end
        recoveryMixStart = value.recovery_mix_start
        braking = value.braking != 0
        brakeRate = value.brake_rate
        loopEnabled = value.loop_enabled != 0
        rolling = value.loop_rolling != 0
        fluxEnabled = value.flux_enabled != 0
        touchActive = value.touch_active != 0
        let syncPhase = Int32(value.sync_phase)
        releasedSyncedWaveform = syncPhase == TDJ_SYNC_PHASE_WAVEFORM_RELEASE ? true : nil
        switch syncPhase {
        case TDJ_SYNC_PHASE_ALIGNED: retainedSyncNeedsAlignment = false
        case TDJ_SYNC_PHASE_OFFSET: retainedSyncNeedsAlignment = true
        default: retainedSyncNeedsAlignment = nil
        }
        jumpPending = value.jump_pending != 0
        loopStart = value.loop_start
        loopEnd = value.loop_end
        continuingFrame = value.continuing_frame
        performanceRate = value.performance_rate
        freeRate = value.free_rate
        touchStart = value.touch_start
        stutter = StutterSequence(value.stutter)
        pendingStutter = StutterSequence(value.pending_stutter)
        touchEnd = value.touch_end
        preparingSlicePlay = value.slice_play_preparing != 0 ? true : nil
        touchLoopFrame = (touchActive || preparingSlicePlay == true) && loopEnabled ? value.touch_loop_frame : nil
        touchWasPlaying = value.touch_was_playing != 0
        stutterContact = value.stutter_contact ? true : nil
        heldStutterRate = value.held_stutter_rate > 0 ? value.held_stutter_rate : nil
        stutterPhaseOrigin = value.held_stutter_rate > 0 ? value.stutter_phase_origin : nil
        promotedSlice = value.slice_play_promoted != 0 ? true : nil
        ordinaryFreeze = value.ordinary_freeze != 0 ? true : nil
        pendingJumpFrame = value.jump_frame
        pendingJumpBeat = value.jump_beat
        pendingTouchEnd = value.pending_touch_end
        pendingLoopEnd = value.pending_loop_end
        pendingJumpIsLoop = value.jump_loop != 0
        pendingGridReset = value.jump_grid_reset != 0 ? true : nil
        spliceCommand = value.splice_command > 0 ? value.splice_command : nil
        pendingLoopPosition = jumpPending && pendingJumpIsLoop ? value.pending_loop_position : nil
        pendingTouchRate = value.pending_touch_rate
        pendingTouchRateValid = value.pending_touch_rate_valid != 0
        mixer = .init(value)
        generation = value.generation
        phase = PlaybackPhase(rawValue: value.state) ?? .empty
        synced = value.synced != 0
        grooveSync = GrooveSyncState(rawValue: value.groove_sync)
        keylock = value.keylock != 0
        adaptiveMap = BeatGridMap(native: value.beatgrid)
        grid = try? BeatGrid(
            bpm: value.source_bpm, anchorFrame: value.grid_anchor, sampleRate: value.source_sample_rate,
            downbeatOffset: Int(value.grid_downbeat))
        sourceFrame = value.source_frame
        scratchReserve = value.scratch_reserve_rate > 0 ? value.scratch_reserve_rate : nil
        scratchReportFrame = touchActive && value.scratch_report_frame.isFinite ? value.scratch_report_frame : nil
        preparedPreviewFrame = value.prepared_preview_frame.isFinite ? value.prepared_preview_frame : nil
        earlyPreviewExitFrame = value.early_preview_exit_frame.isFinite ? value.early_preview_exit_frame : nil
        freezeEntryReportFrame = phase.active && value.freeze_entry_report_frame.isFinite ? value.freeze_entry_report_frame : nil
        scratchFluxEntry = touchActive && value.scratch_flux_entry.isFinite ? value.scratch_flux_entry : nil
        scratchFluxDeadline = scratchFluxEntry.map { _ in value.scratch_flux_deadline }
        sourceBPM = value.local_bpm
        sourceSampleRate = value.source_sample_rate
        speed = value.source_rate
        targetBeat = phase == .queued ? value.target_beat : nil
        leadInSourceFrame = phase == .queued ? value.lead_in_source_frame : nil
        lastStartOutputFrame = value.last_start_frame
        lastMasterAudioFrame = value.last_master_audio_frame
        firstZ1CueRenderUptimeNanoseconds = value.first_z1_cue_render_ns == 0 ? nil : value.first_z1_cue_render_ns
    }
}

public struct PlaybackSnapshot: Codable, Equatable, Sendable {
    public let pairedFrames: UInt64
    public let centredPairedFrames: UInt64?
    public let outputFrame: UInt64
    let clockAnchorFrame: UInt64?
    public let sampleRate: Double
    public let masterBPM: Double
    public let masterBeat: Double
    public let crossfader: Double
    public let masterGain: Double
    public let monitorGain: Double
    public let cueBlend: Double
    public let clockRunning: Bool
    private let beatFixClockDecks: UInt32?
    private let liveSyncClockDecks: UInt32?
    public let a: DeckPlaybackSnapshot
    public let b: DeckPlaybackSnapshot
    public let c: DeckPlaybackSnapshot?
    public let d: DeckPlaybackSnapshot?
    private static let empty = DeckPlaybackSnapshot(tdj_deck_snapshot())
    public subscript(_ deck: DeckID) -> DeckPlaybackSnapshot {
        switch deck {
        case .a: a
        case .b: b
        case .c: c ?? Self.empty
        case .d: d ?? Self.empty
        }
    }
    public var anyDeckActive: Bool {
        a.needsAudioOutput || b.needsAudioOutput || c?.needsAudioOutput == true || d?.needsAudioOutput == true
    }
    public var deckIDs: [DeckID] { c == nil ? DeckID.primary : DeckID.allCases }
    func allowsSoloBeatFix(on deck: DeckID) -> Bool {
        (beatFixClockDecks ?? 0) & (1 << deck.transportIndex) != 0
    }
    func allowsLiveSyncClockTakeover(on deck: DeckID) -> Bool {
        (liveSyncClockDecks ?? 0) & (1 << deck.transportIndex) != 0
    }
    fileprivate init(_ value: tdj_snapshot) {
        pairedFrames = value.paired_frames
        centredPairedFrames = value.centred_paired_frames
        crossfader = value.crossfader
        masterGain = value.master_gain
        monitorGain = value.monitor_gain
        cueBlend = value.cue_blend
        outputFrame = value.output_frame
        clockAnchorFrame = value.clock_anchor_frame
        sampleRate = value.sample_rate
        masterBPM = value.master_bpm
        masterBeat = value.master_beat
        clockRunning = value.clock_running != 0
        beatFixClockDecks = value.beat_fix_clock_decks
        liveSyncClockDecks = value.live_sync_clock_decks
        a = .init(value.a)
        b = .init(value.b)
        c = value.extra_decks ? .init(value.c) : nil
        d = value.extra_decks ? .init(value.d) : nil
    }
}

package struct ColdSyncedPlay: Sendable {
    let sourceFrame: Double
    let cueFrame: Double
    let deadline: Double

    init(_ value: tdj_play_retry) {
        sourceFrame = value.source_frame
        cueFrame = value.cue_frame
        deadline = value.deadline
    }

    var commandValue: tdj_play_retry {
        .init(source_frame: sourceFrame, cue_frame: cueFrame, deadline: deadline, valid: true)
    }
}

public struct TransportAcknowledgement: Sendable {
    public let commandID: UInt64
    public let generation: UInt64
    public let error: TransportError?
    package let retainsFreezePlay: Bool
    package let coldSliceDeadline: Double?
    package let coldSyncedPlay: ColdSyncedPlay?
    public init(commandID: UInt64, generation: UInt64, error: TransportError?) {
        self.init(commandID: commandID, generation: generation, error: error, retainsFreezePlay: false)
    }
    fileprivate init(
        commandID: UInt64, generation: UInt64, error: TransportError?, retainsFreezePlay: Bool,
        coldSliceDeadline: Double? = nil, coldSyncedPlay: ColdSyncedPlay? = nil
    ) {
        self.commandID = commandID
        self.generation = generation
        self.error = error
        self.retainsFreezePlay = retainsFreezePlay
        self.coldSliceDeadline = coldSliceDeadline
        self.coldSyncedPlay = coldSyncedPlay
    }
}

/// One serial control producer and one render consumer. The callback touches only the C engine.
/// Unknown pending-action policies return an explicit error rather than selecting cancellation.
public struct NativeControlSubmissionTiming: Sendable {
    public let commandID: UInt64
    public let began: ContinuousClock.Instant
    public let beganMachTicks: UInt64
    public let acceptedMachTicks: UInt64
}

public final class SampleTransport: @unchecked Sendable {
    private let pointer: OpaquePointer
    private let keylockDiagnostics: AudioCallbackMetrics?
    public let recording: RecordingBuffer
    public let performanceWorkGate = PerformanceWorkGate()
    private var capturingFirstSubmission = false
    private var firstSubmission: NativeControlSubmissionTiming?
    private var nextCommand: UInt64 = 0
    private var nextGeneration: UInt64 = 0
    private var assets: [UInt64: PCMAsset] = [:]
    private var reservedLoads: [UInt64: tdj_command] = [:]
    private var pendingPreparations: [UInt64: [SourcePreparation]] = [:]
    private var optionalWarmings: [UInt64: SourcePreparation] = [:]
    private struct SavedLoopPreparationKey: Hashable {
        let deck: DeckID
        let slot: UInt32
    }
    private struct SavedLoopPreparation {
        let plan: SavedLoopKeylockPlan
        let ticket: UInt64
        let work: Task<Bool, Never>
        var ready = false
        var retryAfter: ContinuousClock.Instant?

        func reusableWork(for plan: SavedLoopKeylockPlan?) -> Task<Bool, Never>? {
            guard self.plan == plan, retryAfter.map({ ContinuousClock.now < $0 }) ?? true else { return nil }
            return work
        }
    }
    private static let savedLoopWorker = AnalysisWorker(label: "org.generikdj.saved-loop-keylock", qos: .background)
    private let savedLoopReadAhead: PCMStreamWorker
    private var savedLoopPreparations: [SavedLoopPreparationKey: SavedLoopPreparation] = [:]
    private var selectedSavedLoopSlots: [DeckID: UInt32] = [:]
    private var nextSavedLoopTicket: UInt64 = 0
    private var retiredStreaming = PCMStreamingSummary()
    public let sampleRate: Double
    public private(set) var configuredMaximumOutputFrames: UInt32 = 0
    public init(sampleRate: Double = 48000, outputGain: Double = 0.5, keylockDiagnostics: AudioCallbackMetrics? = nil)
        throws
    {
        self.keylockDiagnostics = keylockDiagnostics?.tracesThreadCPU == true ? keylockDiagnostics : nil
        recording = try RecordingBuffer(capacity: 480_000)
        let engine: OpaquePointer?
        if let diagnostics = self.keylockDiagnostics {
            engine = tdj_engine_create_keylock_traced(sampleRate, outputGain, diagnostics.pointer)
        } else {
            engine = tdj_engine_create(sampleRate, outputGain)
        }
        guard let pointer = engine else { throw TransportError.allocation }
        self.pointer = pointer
        savedLoopReadAhead = PCMStreamWorker(pointer: pointer, savedLoops: true)
        self.sampleRate = sampleRate
    }
    deinit {
        savedLoopReadAhead.stopBeforeEngineDestruction()
        tdj_engine_destroy(pointer)
        for preparations in pendingPreparations.values { Self.release(preparations) }
        for preparation in optionalWarmings.values { preparation.asset.releaseSourcePreparation(preparation.ticket) }
    }

    @discardableResult public func load(
        _ asset: PCMAsset, deck: DeckID, grid: BeatGrid?, sourceFrame: Double = 0, synced: Bool = true,
        keylock: Bool = false, adaptiveMap: BeatGridMap? = nil
    ) throws -> UInt64 {
        let generation = try reserveLoad(
            asset, deck: deck, grid: grid, sourceFrame: sourceFrame, synced: synced, keylock: keylock,
            adaptiveMap: adaptiveMap)
        try submitPreparedLoad(generation: generation)
        return generation
    }
    public func reserveLoad(
        _ asset: PCMAsset, deck: DeckID, grid: BeatGrid?, sourceFrame: Double = 0, synced: Bool = true,
        keylock: Bool = false, adaptiveMap: BeatGridMap? = nil, resetMasterTempoWhenIdle: Bool = false,
        loop: Range<Double>? = nil, armLoop: Bool = true, fluxEnabled: Bool = false
    ) throws -> UInt64 {
        if deck.transportIndex >= 2 { try prepareExtraDecks() }
        if asset.hasStems { try prepareStemSends(deck) }
        if let adaptiveMap { try adaptiveMap.validate(frameCount: Int64(asset.frames)) }
        guard adaptiveMap.map({ $0.sampleRate == asset.sampleRate }) ?? true else { throw TransportError.invalid }
        guard grid.map({ $0.sampleRate == asset.sampleRate }) ?? true else { throw TransportError.invalid }
        nextGeneration += 1
        let generation = nextGeneration
        assets[generation] = asset
        var command = tdj_command()
        command.kind = TDJ_LOAD
        command.deck = index(deck)
        command.generation = generation
        command.flag = (synced ? 1 : 0) | (keylock ? 8 : 0) | Int32((grid?.downbeatOffset ?? 0) << 1)
        if resetMasterTempoWhenIdle { command.flag |= TDJ_LOAD_RESET_IDLE_TEMPO }
        if fluxEnabled { command.flag |= TDJ_LOAD_FLUX }
        command.value = sourceFrame
        if let loop {
            command.load_loop_start = loop.lowerBound
            command.load_loop_end = loop.upperBound
            if !armLoop { command.flag |= TDJ_LOAD_INACTIVE_LOOP }
        }
        if let adaptiveMap { command.beatgrid = adaptiveMap.native }
        command.value2 = grid?.bpm ?? 0
        command.value3 = grid?.anchorFrame ?? 0
        command.asset = asset.pointer
        reservedLoads[generation] = command
        return generation
    }
    public func cancelReservedLoad(generation: UInt64) {
        guard reservedLoads.removeValue(forKey: generation) != nil else { return }
        assets[generation] = nil
    }
    package var canSubmitStandardCommand: Bool { tdj_can_submit_standard_command(pointer) }

    public func submitPreparedLoad(generation: UInt64, preparationTicket: UInt64 = 0) throws {
        guard var command = reservedLoads.removeValue(forKey: generation) else { throw TransportError.stale }
        command.preparation_ticket = preparationTicket
        let preparations =
            preparationTicket == 0
            ? []
            : assets[generation].map {
                [
                    SourcePreparation(
                        asset: $0, deck: DeckID.allCases[Int(command.deck)], generation: generation, ticket: preparationTicket)
                ]
            } ?? []
        do { try send(command, preparations: preparations) } catch {
            assets[generation] = nil
            throw error
        }
    }
    package func publishLiveVocal(
        deck: DeckID, generation: UInt64, first: UInt64, capacity: UInt64,
        samples: UnsafeBufferPointer<Float>
    ) -> Bool {
        tdj_live_vocal_publish(pointer, UInt32(deck.transportIndex), generation, first, capacity,
                               samples.baseAddress, UInt64(samples.count / 2))
    }

    package func appendLiveVocal(deck: DeckID, generation: UInt64, first: UInt64,
                                 samples: UnsafeBufferPointer<Float>) -> Bool {
        tdj_live_vocal_append(pointer, UInt32(deck.transportIndex), generation, first,
                              samples.baseAddress, UInt64(samples.count / 2))
    }

    package func setLiveVocalMode(_ mode: Int32, deck: DeckID) {
        tdj_live_vocal_mode(pointer, UInt32(deck.transportIndex), mode)
    }

    public func asset(generation: UInt64) -> PCMAsset? { assets[generation] }
    public func setOptionalWarming(generation: UInt64, preparation: SourcePreparation?) {
        if let previous = optionalWarmings.removeValue(forKey: generation) {
            previous.asset.releaseSourcePreparation(previous.ticket)
        }
        guard let preparation else { return }
        guard preparation.generation == generation, assets[generation] === preparation.asset, preparation.ticket != 0
        else {
            preparation.asset.releaseSourcePreparation(preparation.ticket)
            return
        }
        optionalWarmings[generation] = preparation
    }

    @MainActor @discardableResult
    public func prepareScheduledGridReset(_ deck: DeckID, commandID: UInt64) -> Task<Bool, Never>? {
        prepareScheduledSplice(deck, commandID: commandID, preparesStripeReference: true)
    }

    @MainActor @discardableResult
    package func prepareScheduledSplice(
        _ deck: DeckID, commandID: UInt64, preparesStripeReference: Bool = false
    ) -> Task<Bool, Never>? {
        guard let snapshot = snapshot() else { return nil }
        let state = snapshot[deck]
        let framesUntilBeat = ceil((state.pendingJumpBeat - snapshot.masterBeat) * 60 * sampleRate / snapshot.masterBPM
                                   - 1e-6)
        guard state.spliceCommand == commandID, state.keylock, abs(state.speed - 1) > 1e-12,
              framesUntilBeat.isFinite, framesUntilBeat > 0, let asset = assets[state.generation], !asset.hasStems
        else { return nil }
        let keepLoop = state.loopEnabled && state.pendingGridReset == true
        let request = tdj_grid_reset_voice_request(
            command: commandID, generation: state.generation, preparation_deadline: snapshot.outputFrame + UInt64(framesUntilBeat),
            position: state.pendingJumpFrame, speed: state.speed,
            loop_start: keepLoop ? state.loopStart : 0, loop_end: keepLoop ? state.loopEnd : 0)
        let index = UInt32(deck.transportIndex)
        return Task.detached(priority: .utility) { [self, asset] in
            await GridResetPreparationWorker.shared.prepare { [self, asset] in
                guard tdj_grid_reset_preparation_current(pointer, index, request) else { return false }
                guard let reader = try? TransportPCMReader(asset) else { return false }
                let context = Unmanaged.passUnretained(reader).toOpaque()
                if preparesStripeReference, state.pendingGridReset != true,
                   let reference = stripeReferenceInput(asset, native: reader, check: { [self] in
                    guard tdj_grid_reset_preparation_current(pointer, index, request) else { throw CancellationError() }
                }) {
                    return withExtendedLifetime((reader, reference.reader)) {
                        tdj_prepare_stripe_reset_voice(
                            pointer, index, asset.pointer, request, TransportPCMReader.copy, context,
                            reference.frames, reference.rate, TransportPCMReader.copy,
                            Unmanaged.passUnretained(reference.reader).toOpaque())
                    }
                }
                return withExtendedLifetime(reader) {
                    tdj_prepare_grid_reset_voice(pointer, index, asset.pointer, request, TransportPCMReader.copy, context)
                }
            }
        }
    }
    @MainActor @discardableResult
    package func prepareSavedLoopCache(deck: DeckID, snapshot: PlaybackSnapshot) -> Task<Bool, Never>? {
        guard canPrepareSavedLoopCache(deck: deck, snapshot: snapshot) else { return nil }
        let state = snapshot[deck]
        let alternateSlot = UInt32(TDJ_SAVED_LOOP_ALTERNATE_SLOT)
        let current = SavedLoopPreparationKey(deck: deck, slot: selectedSavedLoopSlots[deck, default: 0])
        let alternate = SavedLoopPreparationKey(deck: deck, slot: current.slot == 0 ? alternateSlot : 0)
        guard let asset = assets[state.generation], let plan = SavedLoopKeylockPlan(state: state, asset: asset) else {
            cancelSavedLoopPreparation(current)
            cancelSavedLoopPreparation(alternate)
            return nil
        }
        if let work = savedLoopPreparations[current]?.reusableWork(for: plan) { return work }
        // Keep prepared audio for another loop on this track. Recall checks the exact bounds and rate.
        for key in [current, alternate] {
            if let old = savedLoopPreparations[key], old.plan.generation != plan.generation {
                cancelSavedLoopPreparation(key)
            }
        }
        let key: SavedLoopPreparationKey
        if savedLoopPreparations[current]?.ready == true || savedLoopPreparations[alternate]?.plan == plan {
            if savedLoopPreparations[current]?.ready == false { cancelSavedLoopPreparation(current) }
            key = alternate
        } else {
            key = current
        }
        selectedSavedLoopSlots[deck] = key.slot
        return prepareSavedLoopCache(key: key, plan: plan, asset: asset)
    }

    @MainActor package func savedLoopCachePreparation(deck: DeckID) -> Task<Bool, Never>? {
        savedLoopPreparations[.init(deck: deck, slot: selectedSavedLoopSlots[deck, default: 0])]?.work
    }

    @MainActor package func prepareFreezePadCaches(deck: DeckID, cues: [Int: Double], snapshot: PlaybackSnapshot) {
        guard canPrepareSavedLoopCache(deck: deck, snapshot: snapshot) else { return }
        let state = snapshot[deck]
        let asset = assets[state.generation]
        for pad in 0..<Int(TDJ_FREEZE_PAD_CACHE_COUNT) {
            let plan = cues[pad].flatMap { cue in
                asset.flatMap { SavedLoopKeylockPlan(state: state, asset: $0, padCue: cue) }
            }
            _ = prepareSavedLoopCache(key: .init(deck: deck, slot: UInt32(pad + 1)), plan: plan, asset: asset)
        }
    }

    @MainActor func freezePadCachePreparation(deck: DeckID, pad: Int) -> Task<Bool, Never>? {
        guard (0..<Int(TDJ_FREEZE_PAD_CACHE_COUNT)).contains(pad) else { return nil }
        return savedLoopPreparations[.init(deck: deck, slot: UInt32(pad + 1))]?.work
    }

    private static let freezeWaveformFirstSlot = UInt32(1 + TDJ_FREEZE_PAD_CACHE_COUNT)

    @MainActor package func prepareFreezeWaveformCaches(
        deck: DeckID, center: Double, span: Double?, snapshot: PlaybackSnapshot
    ) {
        guard canPrepareSavedLoopCache(deck: deck, snapshot: snapshot) else { return }
        let state = snapshot[deck]
        let asset = assets[state.generation]
        for column in 0..<Int(TDJ_FREEZE_WAVEFORM_CACHE_COUNT) {
            let key = SavedLoopPreparationKey(deck: deck, slot: Self.freezeWaveformFirstSlot + UInt32(column))
            guard let span, span.isFinite, span > 0, center.isFinite, let asset, let grid = state.grid,
                state.adaptiveMap == nil, !state.loopEnabled
            else {
                cancelSavedLoopPreparation(key)
                continue
            }
            let left = center - span / 2
            let width = span / 8
            let start = left + Double(column) * width
            let region = max(0, start)
            guard min(Double(asset.frames), start + width) - region >= 1 else {
                cancelSavedLoopPreparation(key)
                continue
            }
            let subdivision = (grid.beat(atFrame: center + span / 2) - grid.beat(atFrame: left)) / 8
            let entry = tdj_ordinary_freeze_beat(grid.beat(atFrame: region), subdivision)
            let cue = max(0, grid.frame(atBeat: entry))
            let plan = SavedLoopKeylockPlan(state: state, asset: asset, padCue: cue)
            _ = prepareSavedLoopCache(key: key, plan: plan, asset: asset)
        }
    }

    @MainActor func freezeWaveformCachePreparation(deck: DeckID, column: Int) -> Task<Bool, Never>? {
        guard (0..<Int(TDJ_FREEZE_WAVEFORM_CACHE_COUNT)).contains(column) else { return nil }
        return savedLoopPreparations[.init(deck: deck, slot: Self.freezeWaveformFirstSlot + UInt32(column))]?.work
    }

    private func canPrepareSavedLoopCache(deck: DeckID, snapshot: PlaybackSnapshot) -> Bool {
        !snapshot.anyDeckActive && !snapshot.clockRunning && !snapshot[deck].touchActive && !performanceWorkGate.isProtected
    }

    @MainActor private func prepareSavedLoopCache(
        key: SavedLoopPreparationKey, plan: SavedLoopKeylockPlan?, asset: PCMAsset?
    ) -> Task<Bool, Never>? {
        if let old = savedLoopPreparations[key] {
            if let work = old.reusableWork(for: plan) { return work }
            cancelSavedLoopPreparation(key)
        }
        guard let plan, let asset else { return nil }
        let index = UInt32(key.deck.transportIndex)
        let slot = key.slot
        nextSavedLoopTicket += 1
        let ticket = nextSavedLoopTicket
        tdj_saved_loop_cache_expect_at(pointer, index, slot, ticket)
        let work = Task { [self, asset] in
            let ready: Bool
            do {
                ready = try await Self.savedLoopWorker.run { check in
                    func checkWork() throws {
                        try check()
                        guard !self.performanceWorkGate.isProtected,
                            tdj_saved_loop_cache_can_prepare_at(self.pointer, index, slot, ticket)
                        else { throw CancellationError() }
                    }
                    if try plan.publishFile(asset: asset, check: checkWork, publish: { url, frames in
                        url.path.withCString {
                            tdj_publish_saved_loop_file_at(self.pointer, index, slot,
                                                           plan.request(ticket: ticket, usesFile: true), $0, frames)
                        }
                    }) {
                        self.savedLoopReadAhead.wake()
                        return true
                    }
                    guard let prepared = try plan.generate(asset: asset, check: checkWork) else { return false }
                    try checkWork()
                    let request = plan.request(ticket: ticket)
                    switch prepared.storage {
                    case .samples(let pcm):
                        return pcm.withUnsafeBufferPointer {
                            tdj_publish_saved_loop_cache_at(self.pointer, index, slot, request, $0.baseAddress,
                                                            prepared.frames)
                        }
                    case .packed(let pcm, let format):
                        return pcm.withUnsafeBufferPointer {
                            tdj_publish_saved_loop_packed_cache_at(self.pointer, index, slot, request, $0.baseAddress,
                                                                   $0.count, prepared.frames, format)
                        }
                    }
                }
            } catch is CancellationError {
                if savedLoopPreparations[key]?.ticket == ticket {
                    savedLoopPreparations[key] = nil
                    tdj_saved_loop_cache_expect_at(pointer, index, slot, 0)
                }
                return false
            } catch { ready = false }
            if savedLoopPreparations[key]?.ticket == ticket {
                savedLoopPreparations[key]?.ready = ready
                if !ready {
                    savedLoopPreparations[key]?.retryAfter = ContinuousClock.now + .seconds(1)
                    tdj_saved_loop_cache_expect_at(pointer, index, slot, 0)
                }
            }
            return ready
        }
        savedLoopPreparations[key] = .init(plan: plan, ticket: ticket, work: work)
        return work
    }

    private func cancelSavedLoopPreparation(_ key: SavedLoopPreparationKey) {
        guard let old = savedLoopPreparations.removeValue(forKey: key) else { return }
        tdj_saved_loop_cache_expect_at(pointer, UInt32(key.deck.transportIndex), key.slot, 0)
        old.work.cancel()
    }
    public func streamingSummary() -> PCMStreamingSummary {
        var result = retiredStreaming
        var seen = Set<ObjectIdentifier>()
        for asset in assets.values where seen.insert(ObjectIdentifier(asset)).inserted {
            result.include(asset, active: true)
        }
        result.refreshGlobalReservation()
        return result
    }
    @discardableResult public func submit(_ control: SourceControl, preparations: [SourcePreparation] = []) throws
        -> UInt64
    {
        try submit(control, preparations: preparations, sliceDeadline: nil)
    }
    @discardableResult package func submit(
        _ control: SourceControl, preparations: [SourcePreparation], sliceDeadline: Double?,
        playRetry: ColdSyncedPlay? = nil
    ) throws -> UInt64 {
        var command = control.command
        if case .cueRecall(let deck, let generation, _, nil, _, true) = control {
            let selected = selectedSavedLoopSlots[deck, default: 0]
            let alternate = selected == 0 ? UInt32(TDJ_SAVED_LOOP_ALTERNATE_SLOT) : 0
            if let prepared = savedLoopPreparations[.init(deck: deck, slot: selected)],
                prepared.plan.generation == generation
            {
                command.saved_loop_cache_ticket = prepared.ticket
            }
            if let prepared = savedLoopPreparations[.init(deck: deck, slot: alternate)],
                prepared.plan.generation == generation
            {
                command.saved_loop_alternate_ticket = prepared.ticket
            }
        }
        if let sliceDeadline {
            command.slice_deadline = sliceDeadline
            command.has_slice_deadline = true
        }
        if let playRetry { command.play_retry = playRetry.commandValue }
        var decks = Set<DeckID>()
        for preparation in preparations {
            guard preparation.ticket != 0, assets[preparation.generation] === preparation.asset,
                decks.insert(preparation.deck).inserted,
                command.kind == TDJ_TEMPO
                    || (command.deck == index(preparation.deck) && command.generation == preparation.generation)
                    || control.gridPeers[preparation.deck] == preparation.generation
            else {
                Self.release(preparations)
                throw TransportError.stale
            }
            if command.kind == TDJ_TEMPO || command.kind == TDJ_GRID_GROUP {
                switch preparation.deck {
                case .a:
                    command.preparation_ticket = preparation.ticket
                    if command.kind == TDJ_TEMPO { command.generation = preparation.generation }
                case .b:
                    command.preparation_ticket_b = preparation.ticket
                    if command.kind == TDJ_TEMPO { command.preparation_generation_b = preparation.generation }
                case .c:
                    command.preparation_ticket_c = preparation.ticket
                    if command.kind == TDJ_TEMPO { command.preparation_generation_c = preparation.generation }
                case .d:
                    command.preparation_ticket_d = preparation.ticket
                    if command.kind == TDJ_TEMPO { command.preparation_generation_d = preparation.generation }
                }
            } else {
                command.preparation_ticket = preparation.ticket
                command.generation = preparation.generation
            }
        }
        return try send(command, preparations: preparations)
    }
    @discardableResult public func play(deck: DeckID, generation: UInt64) throws -> UInt64 {
        var command = tdj_command()
        command.kind = TDJ_PLAY
        command.deck = index(deck)
        command.generation = generation
        return try send(command)
    }
    @discardableResult public func eject(deck: DeckID, generation: UInt64) throws -> UInt64 {
        var command = tdj_command()
        command.kind = TDJ_EJECT
        command.deck = index(deck)
        command.generation = generation
        return try send(command)
    }
    public func setGridMetronome(offset: Double?, deck: DeckID, generation: UInt64) throws {
        var command = tdj_command()
        command.kind = TDJ_GRID_METRONOME
        command.deck = index(deck)
        command.generation = generation
        command.flag = offset == nil ? 0 : 1
        command.value = offset ?? 0
        try send(command)
    }
    public func setMasterBPM(_ bpm: Double) throws {
        var command = tdj_command()
        command.kind = TDJ_TEMPO
        command.value = bpm
        try send(command)
    }
    /// Speed ratio for an unsynced deck, from 0.5 to 1.5. Synced decks follow the master tempo.
    public func setFreeRate(_ rate: Double, deck: DeckID, generation: UInt64) throws {
        var command = tdj_command()
        command.kind = TDJ_FREE_RATE
        command.deck = index(deck)
        command.value = rate
        command.generation = generation
        try send(command)
    }
    public func setSync(_ enabled: Bool, deck: DeckID, generation: UInt64) throws {
        var command = tdj_command()
        command.kind = TDJ_SYNC
        command.deck = index(deck)
        command.generation = generation
        command.flag = enabled ? 1 : 0
        try send(command)
    }
    @discardableResult public func setKeylock(_ enabled: Bool, deck: DeckID, generation: UInt64) throws -> UInt64 {
        var command = tdj_command()
        command.kind = TDJ_KEYLOCK
        command.deck = index(deck)
        command.generation = generation
        command.flag = enabled ? 1 : 0
        return try send(command)
    }
    public func updateAdaptiveMap(_ map: BeatGridMap?, deck: DeckID, generation: UInt64) throws {
        if let map { try map.validate(frameCount: Int64.max) }
        try send(SourceControl.adaptiveMap(map, deck, generation).command)
    }
    public func updateGrid(_ grid: BeatGrid, deck: DeckID, generation: UInt64) throws {
        var command = tdj_command()
        command.kind = TDJ_GRID
        command.deck = index(deck)
        command.generation = generation
        command.value = grid.bpm
        command.value2 = grid.anchorFrame
        command.flag = Int32(grid.downbeatOffset)
        try send(command)
    }
    public func seek(frame: Double, deck: DeckID, generation: UInt64) throws {
        var command = tdj_command()
        command.kind = TDJ_SEEK
        command.deck = index(deck)
        command.generation = generation
        command.value = frame
        try send(command)
    }
    public func setMixer(_ parameter: MixerParameter, value: Double, deck: DeckID = .a) throws {
        var command = tdj_command()
        command.kind = TDJ_MIXER
        command.deck = index(deck)
        command.flag = parameter.rawValue
        command.value = value
        try send(command)
    }
    /// The hardware ingress uses a native producer lock and separate command IDs.
    /// It does not access the main-actor counters, preparation dictionaries or capture probes.
    package func submitHardwareCue(deck: DeckID, selected: Bool? = nil) throws -> UInt64 {
        let parameter = selected == nil ? TDJ_MIX_CUE_TOGGLE : MixerParameter.cue.rawValue
        let commandID = tdj_submit_hardware_mixer(pointer, Int32(deck.transportIndex), parameter,
                                                   selected == true ? 1 : 0)
        guard commandID != 0 else { throw TransportError.queueFull }
        return commandID
    }

    package func submitHardwareCueBlend(_ value: Double) throws -> UInt64 {
        guard value.isFinite, (0...1).contains(value) else { throw TransportError.invalid }
        let id = tdj_submit_hardware_mixer(pointer, 0, MixerParameter.cueBlend.rawValue, value)
        guard id != 0 else { throw TransportError.queueFull }
        return id
    }
    package var hardwareControlCompletion: (completed: UInt64, failed: UInt64) {
        (tdj_hardware_completed_command(pointer), tdj_hardware_failed_command(pointer))
    }

    package func toggleHeadphoneCue(deck: DeckID) throws {
        var command = tdj_command()
        command.kind = TDJ_MIXER
        command.deck = index(deck)
        command.flag = TDJ_MIX_CUE_TOGGLE
        try send(command)
    }
    package func setFilter(deck: DeckID, x: Double?, y: Double?, enabled: Bool?) throws {
        var command = tdj_command()
        command.kind = TDJ_FILTER_SET
        command.deck = index(deck)
        if let x {
            command.flag |= TDJ_FILTER_POSITION
            command.value = x
        }
        if let y {
            command.flag |= TDJ_FILTER_RESONANCE
            command.value2 = y
        }
        if let enabled {
            command.flag |= TDJ_FILTER_ENABLE
            command.value3 = enabled ? 1 : 0
        }
        try send(command)
    }
    package func setEQ(deck: DeckID, low: Double?, mid: Double?, high: Double?) throws {
        var command = tdj_command()
        command.kind = TDJ_EQ_SET
        command.deck = index(deck)
        if let low {
            command.flag |= TDJ_EQ_LOW
            command.value = low
        }
        if let mid {
            command.flag |= TDJ_EQ_MID
            command.value2 = mid
        }
        if let high {
            command.flag |= TDJ_EQ_HIGH
            command.value3 = high
        }
        try send(command)
    }
    public func perform(
        _ action: PerformanceAction, deck: DeckID, generation: UInt64, value: Double = 0, end: Double = 0,
        enabled: Bool = true, quantum: Double = 0, touchRate: Double? = nil, followsPosition: Bool = false
    ) throws {
        var command = tdj_command()
        command.kind = action.rawValue
        command.deck = index(deck)
        command.generation = generation
        command.value = value
        command.value2 = end
        command.value3 = quantum
        command.flag = enabled ? 1 : 0
        if let touchRate {
            guard action == .touch, enabled else { throw TransportError.invalid }
            command.flag = followsPosition ? TDJ_TOUCH_FOLLOWS_POSITION : TDJ_TOUCH_WITH_RATE
            command.touch_rate = touchRate
        }
        try send(command)
    }
    public func setEffect(
        _ kind: Int, slot: Int, x: Double, y: Double, enabled: Bool, deck: DeckID, synced: Bool = true,
        dottedDelay: Bool = false
    ) throws {
        guard (0..<3).contains(slot), (0..<PerformanceEffect.supportedCount).contains(kind) else {
            throw TransportError.invalid
        }
        var command = tdj_command()
        command.kind = TDJ_FX
        command.deck = index(deck)
        command.flag = Int32((slot << 8) | kind)
        if !synced { command.flag |= TDJ_FX_FREE_DELAY }
        if dottedDelay { command.flag |= TDJ_FX_DOTTED_DELAY }
        command.value = x
        command.value2 = y
        command.value3 = enabled ? 1 : 0
        try send(command)
    }
    @discardableResult public func armRecoveryReplay(
        deck: DeckID, generation: UInt64, dropFrame: Double, endFrame: Double, preparations: [SourcePreparation] = []
    ) throws -> UInt64 {
        var command = tdj_command()
        command.kind = TDJ_RECOVERY_REPLAY
        command.deck = index(deck)
        command.generation = generation
        command.value = dropFrame
        command.value2 = endFrame
        command.preparation_ticket = preparations.first?.ticket ?? 0
        return try send(command, preparations: preparations)
    }
    @discardableResult public func armRecoveryMix(
        deck: DeckID, generation: UInt64, incomingGeneration: UInt64, incomingFrame: Double, startFrame: Double,
        endFrame: Double, preparations: [SourcePreparation] = []
    ) throws -> UInt64 {
        var command = tdj_command()
        command.kind = TDJ_RECOVERY_MIX
        command.deck = index(deck)
        command.generation = generation
        command.preparation_generation_b = incomingGeneration
        command.value = startFrame
        command.value2 = endFrame
        command.value3 = incomingFrame
        command.preparation_ticket_b = preparations.first?.ticket ?? 0
        return try send(command, preparations: preparations)
    }
    public func cancelRecovery(deck: DeckID, generation: UInt64) throws {
        var command = tdj_command()
        command.kind = TDJ_RECOVERY_CANCEL
        command.deck = index(deck)
        command.generation = generation
        try send(command)
    }
    public func stopAll() throws {
        var command = tdj_command()
        command.kind = TDJ_PANIC
        try send(command)
    }

    /// Configure the prepared host limit while device output is stopped.
    public func configureMaximumOutputFrames(_ frames: UInt32) throws {
        let status = tdj_engine_configure_maximum_output_frames(pointer, frames)
        guard status == TDJ_OK else {
            if status == TDJ_SOURCE_CAPACITY { throw TransportError.playbackCapacity }
            throw status == TDJ_PROTECTED ? TransportError.protectedDeck : TransportError.invalid
        }
        configuredMaximumOutputFrames = frames
    }

    /// Check adopted coverage while device output is stopped; this does not advance the renderer.
    public func outputSourcesAreReady() throws -> Bool {
        switch tdj_engine_output_sources_ready(pointer) {
        case TDJ_OK: return true
        case TDJ_SOURCE_COLD: return false
        case TDJ_PROTECTED: throw TransportError.protectedDeck
        default: throw TransportError.invalid
        }
    }

    public func acknowledgements() -> [TransportAcknowledgement] {
        var result: [TransportAcknowledgement] = []
        var message = tdj_message()
        while tdj_read_message(pointer, &message) {
            if let preparations = pendingPreparations.removeValue(forKey: message.command_id) {
                Self.release(preparations)
            }
            if message.status == TDJ_RETIRED {
                setOptionalWarming(generation: message.generation, preparation: nil)
                if let asset = assets[message.generation],
                    !assets.contains(where: { $0.key != message.generation && $0.value === asset })
                {
                    retiredStreaming.include(asset, active: false)
                }
                assets[message.generation] = nil
                continue
            }
            let error: TransportError? =
                switch message.status {
                case TDJ_OK: nil
                case TDJ_STALE: .stale
                case TDJ_UNRESOLVED: .unresolved
                case TDJ_PROTECTED: .protectedDeck
                case TDJ_KEYLOCK_RANGE: .keylockRate
                case TDJ_SOURCE_COLD, TDJ_FREEZE_PLAY_SOURCE_COLD: .sourceCold
                case TDJ_SOURCE_CAPACITY: .playbackCapacity
                case TDJ_ALIGNMENT_UNAVAILABLE: .syncUnavailable
                case TDJ_ACTIVE_PERFORMANCE: .activePerformance
                default: .invalid
                }
            result.append(.init(commandID: message.command_id, generation: message.generation, error: error,
                                retainsFreezePlay: message.status == TDJ_FREEZE_PLAY_SOURCE_COLD,
                                coldSliceDeadline: message.cold_slice_deadline.isFinite ? message.cold_slice_deadline : nil,
                                coldSyncedPlay: message.cold_play.valid ? .init(message.cold_play) : nil))
        }
        return result
    }
    public var playingPads: UInt32 { tdj_playing_pads(pointer) }

    public func setPadAsset(_ asset: PCMAsset?, slot: Int) throws -> UInt64 {
        guard (0..<Int(TDJ_PAD_COUNT)).contains(slot),
            asset.map({ $0.streamingWorker == nil && $0.frames > 0 }) ?? true
        else { throw TransportError.invalid }
        nextGeneration += 1
        let generation = nextGeneration
        var command = tdj_command()
        command.kind = TDJ_PAD_LOAD
        command.deck = Int32(slot)
        command.generation = generation
        command.asset = asset?.pointer
        assets[generation] = asset
        do { try send(command) } catch {
            assets[generation] = nil
            throw error
        }
        return generation
    }

    public func playPad(_ slot: Int, generation: UInt64, enabled: Bool) throws {
        guard (0..<Int(TDJ_PAD_COUNT)).contains(slot) else { throw TransportError.invalid }
        var command = tdj_command()
        command.kind = TDJ_PAD_PLAY
        command.deck = Int32(slot)
        command.generation = generation
        command.flag = enabled ? 1 : 0
        try send(command)
    }

    public func setFactoryInput(layout: UInt32, mask: UInt32) {
        tdj_factory_input_set(pointer, layout, mask)
    }

    public static func prepareMk2Position() -> Bool { tdj_mk2_prepare() }

    public func factoryTimecode(side: UInt32) -> (stamp: UInt64, rate: Double?, seconds: Double?) {
        let value = tdj_timecode_read(pointer, side)
        let rate = value & 0x10000 != 0 ? Double(Int16(bitPattern: UInt16(truncatingIfNeeded: value))) / 4096 : nil
        let position = (value >> 17) & 0x3fffff
        return (value >> 39, rate, position == 0 ? nil : Double(position - 1) / 2500)
    }

    public func prepareStemSends(_ deck: DeckID) throws {
        guard tdj_engine_prepare_stem_sends(pointer, UInt32(deck.transportIndex)) else {
            throw TransportError.cache("Cannot prepare stem effects.")
        }
    }

    public func setStemSends(_ deck: DeckID, generation: UInt64, levels: UInt32) {
        tdj_stem_sends_set(pointer, UInt32(deck.transportIndex), generation, levels)
    }

    public func setStemMix(_ deck: DeckID, settings: UInt64) {
        tdj_stem_mix_set(pointer, UInt32(deck.transportIndex), settings)
    }

    func registerPatternKit(_ kit: PatternKitArchive.Kit, slot: UInt32) throws {
        var pcm = Data()
        var frames: [UInt32] = []
        var counts: [UInt8] = []
        var notes: [Float] = []
        guard kit.sounds.count == 8 else { throw PatternKitArchive.ImportError.invalid }
        for sound in kit.sounds {
            guard sound.pcm.count.isMultiple(of: 4), sound.presets.count == 8 else {
                throw PatternKitArchive.ImportError.invalid
            }
            frames.append(UInt32(sound.pcm.count / 4))
            pcm.append(sound.pcm)
            for preset in sound.presets {
                guard (1...16).contains(preset.count) else { throw PatternKitArchive.ImportError.invalid }
                counts.append(UInt8(preset.count))
                notes.append(contentsOf: preset.map(Float.init))
                notes.append(contentsOf: repeatElement(0, count: 16 - preset.count))
            }
        }
        let registered = pcm.withUnsafeBytes { bytes in
            tdj_pattern_register_kit(
                pointer, slot, bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count, frames, counts, notes)
        }
        guard registered else { throw PatternKitArchive.ImportError.invalid }
    }

    public func setPatternUnit(_ unit: UInt32, settings: UInt64) {
        tdj_pattern_set(pointer, unit, settings)
    }

    public func setPadGain(_ value: Double) throws {
        guard value.isFinite, (0...1).contains(value) else { throw TransportError.invalid }
        var command = tdj_command()
        command.kind = TDJ_PAD_GAIN
        command.value = value
        try send(command)
    }

    public func setMicrophoneEnabled(_ enabled: Bool) {
        tdj_microphone_set_enabled(pointer, enabled)
    }

    public func prepareLoopRecorder() throws {
        guard tdj_loop_recorder_prepare(pointer) else { throw TransportError.allocation }
    }

    public func enableLoopRecorder(_ enabled: Bool) { tdj_loop_recorder_enable(pointer, enabled) }

    public var loopRecorderState: PerformanceLoopRecorderState {
        .init(rawValue: tdj_loop_recorder_state(pointer))
    }

    public func requestLoopRecorderExport() throws {
        guard tdj_loop_recorder_request_export(pointer) else { throw TransportError.activePerformance }
    }

    public var loopRecorderExportFrames: Int { Int(tdj_loop_recorder_export_frames(pointer)) }

    public func makeLoopRecorderAsset() throws -> PCMAsset {
        let frames = loopRecorderExportFrames
        guard frames > 0 else { throw TransportError.unresolved }
        var stereo = [Float](repeating: 0, count: frames * 2)
        let copied = stereo.withUnsafeMutableBufferPointer {
            tdj_loop_recorder_export(pointer, $0.baseAddress, UInt32(frames))
        }
        guard copied else { throw TransportError.stale }
        return try PCMAsset(interleavedStereo: stereo, sampleRate: sampleRate)
    }

    public func finishLoopRecorderExport() { tdj_loop_recorder_finish_export(pointer) }

    public func controlLoopRecorder(_ action: PerformanceLoopRecorderAction) throws {
        var command = tdj_command()
        command.kind = TDJ_LOOP_RECORDER
        switch action {
        case .record: command.flag = TDJ_LOOP_REC_RECORD
        case .play: command.flag = TDJ_LOOP_REC_PLAY
        case .undo: command.flag = TDJ_LOOP_REC_UNDO
        case .size: command.flag = TDJ_LOOP_REC_SIZE
        case .wet(let wet):
            command.flag = TDJ_LOOP_REC_WET
            command.value = wet
        }
        try send(command)
    }

    public func enableS4MK1Input(_ enabled: Bool) { tdj_s4_mk1_input_set_enabled(pointer, enabled) }

    public func setS4InputChannels(_ channels: UInt32) {
        tdj_s4_input_set_channels(pointer, channels)
    }

    public func setS4MicLevel(_ level: Double) {
        tdj_s4_mic_set_level(pointer, level)
    }

    public func setExternalInputMix(level: Double, cue: Bool, trim: Double = 1) {
        tdj_external_input_mix(pointer, level * trim, cue ? trim : 0)
    }

    /**
     * Selects bass assistance independently of queued transport controls.
     */
    public func setBeatLockEnabled(_ enabled: Bool) {
        tdj_sync_set_beat_lock(pointer, enabled)
    }

    public func setSharpCrossfaderEnabled(_ enabled: Bool) {
        tdj_mixer_set_sharp_crossfader(pointer, enabled)
    }

    public func setBassAssistance(_ mode: BassAssistanceMode) {
        tdj_bass_assist_set_mode(pointer, mode.rawValue)
    }
    public var bassAssistanceMeter: BassAssistanceMeter {
        let meter = tdj_bass_assist_read(pointer)
        return BassAssistanceMeter(
            available: meter.available, leader: meter.leader == 0 ? .a : meter.leader == 1 ? .b : nil,
            correlation: meter.correlation, cancellationDB: meter.cancellation_db,
            reductionADB: meter.reduction_a_db, reductionBDB: meter.reduction_b_db)
    }

    public func setMasterMeterEnabled(_ enabled: Bool) { tdj_master_meter_enable(pointer, enabled) }
    public var masterMeter: (left: Double, right: Double, clipLeft: Bool, clipRight: Bool) {
        let meter = tdj_master_meter_read(pointer)
        return (meter.left, meter.right, meter.clip_left, meter.clip_right)
    }

    public func setPreviewGeneration(_ generation: UInt64) { tdj_preview_set_generation(pointer, generation) }
    public var previewGeneration: UInt64 { tdj_preview_generation(pointer) }
    public var previewConsumedFrames: UInt64 { tdj_preview_consumed(pointer) }

    @discardableResult
    public func pushPreview(_ stereo: [Float], frames: Int, sampleRate: Double, generation: UInt64) -> Bool {
        guard frames > 0, frames <= stereo.count / 2, let count = UInt32(exactly: frames) else { return false }
        return stereo.withUnsafeBufferPointer {
            tdj_preview_push(pointer, $0.baseAddress, count, sampleRate, generation)
        }
    }

    public var renderedOutputFrame: UInt64 { tdj_rendered_output_frame(pointer) }

    public func waveformPosition(deck: DeckID, generation: UInt64) -> (frame: Double, framesPerSecond: Double)? {
        waveformDisplayPosition(deck: deck, generation: generation).map { ($0.frame, $0.framesPerSecond) }
    }

    package func waveformDisplayPosition(
        deck: DeckID, generation: UInt64
    ) -> (frame: Double, framesPerSecond: Double, jumpRevision: UInt64)? {
        var frame = 0.0
        var rate = 0.0
        var revision: UInt64 = 0
        guard tdj_read_waveform_position(pointer, index(deck), generation, &frame, &rate, &revision) else { return nil }
        return (frame, rate, revision)
    }

    public func snapshot() -> PlaybackSnapshot? {
        var value = tdj_snapshot()
        return tdj_read_snapshot(pointer, &value) ? .init(value) : nil
    }
    package func deckPhase(_ deck: DeckID) -> PlaybackPhase? {
        var phase: Int32 = 0
        guard tdj_read_deck_phase(pointer, index(deck), &phase) else { return nil }
        return PlaybackPhase(rawValue: phase) ?? .empty
    }

    package var headphoneCueMask: UInt32? {
        var mask: UInt32 = 0
        return tdj_read_headphone_cues(pointer, &mask) ? mask : nil
    }
    @discardableResult public func processControlsWhileIdle() -> Bool { tdj_render(pointer, 0, nil, nil) }
    /// Only call this on the render consumer. No Swift collections or ARC assets are accessed here.
    @discardableResult public func render(
        count: UInt32, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>
    ) -> Bool {
        let result = tdj_render_recorded_buses(
            pointer, recording.nativeAudioRenderPointer, count, left, right, nil, nil)
        return result
    }
    @discardableResult public func renderBuses(
        count: UInt32, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>,
        cueLeft: UnsafeMutablePointer<Float>, cueRight: UnsafeMutablePointer<Float>
    ) -> Bool {
        let result = tdj_render_recorded_buses(
            pointer, recording.nativeAudioRenderPointer, count, left, right, cueLeft, cueRight)
        return result
    }
    public func renderBusesOffline(frames: Int) -> (left: [Float], right: [Float], cueLeft: [Float], cueRight: [Float])
    {
        precondition(frames > 0 && frames <= Int(UInt32.max))
        tdj_service_saved_loop_files(pointer)
        var l = [Float](repeating: 0, count: frames)
        var r = l
        var cl = l
        var cr = l
        l.withUnsafeMutableBufferPointer { lp in
            r.withUnsafeMutableBufferPointer { rp in
                cl.withUnsafeMutableBufferPointer { cp in
                    cr.withUnsafeMutableBufferPointer { dp in
                        _ = renderBuses(
                            count: UInt32(frames), left: lp.baseAddress!, right: rp.baseAddress!,
                            cueLeft: cp.baseAddress!, cueRight: dp.baseAddress!)
                    }
                }
            }
        }
        return (l, r, cl, cr)
    }
    public func renderOffline(frames: Int) -> (left: [Float], right: [Float]) {
        precondition(frames >= 0 && frames <= Int(UInt32.max))
        tdj_service_saved_loop_files(pointer)
        var left = [Float](repeating: 0, count: frames)
        var right = left
        if frames == 0 {
            processControlsWhileIdle()
            return (left, right)
        }
        _ = left.withUnsafeMutableBufferPointer { l in
            right.withUnsafeMutableBufferPointer { r in
                render(count: UInt32(frames), left: l.baseAddress!, right: r.baseAddress!)
            }
        }
        return (left, right)
    }
    public func prepareExtraDecks() throws {
        guard tdj_engine_prepare_extra_decks(pointer) else { throw TransportError.allocation }
    }

    private func index(_ deck: DeckID) -> Int32 { deck.transportIndex }
    private static func release(_ preparations: [SourcePreparation]) {
        for preparation in preparations { preparation.asset.releaseSourcePreparation(preparation.ticket) }
    }
    /// Diagnostic scope on the single control producer. AudioOut never accesses this state.
    public func captureFirstControlSubmission(_ operation: () -> Void) -> NativeControlSubmissionTiming? {
        precondition(!capturingFirstSubmission)
        capturingFirstSubmission = true
        firstSubmission = nil
        defer {
            capturingFirstSubmission = false
            firstSubmission = nil
        }
        operation()
        return firstSubmission
    }

    @discardableResult private func send(_ value: tdj_command, preparations: [SourcePreparation] = []) throws -> UInt64
    {
        nextCommand += 1
        var command = value
        command.id = nextCommand
        let capture = capturingFirstSubmission && firstSubmission == nil
        let beganMachTicks = capture ? mach_absolute_time() : 0
        let began = capture ? ContinuousClock().now : nil
        guard tdj_submit(pointer, command) else {
            Self.release(preparations)
            throw TransportError.queueFull
        }
        if command.kind == TDJ_LOAD || command.kind == TDJ_EJECT,
            DeckID.allCases.indices.contains(Int(command.deck))
        {
            let deck = DeckID.allCases[Int(command.deck)]
            selectedSavedLoopSlots[deck] = nil
            for key in savedLoopPreparations.keys.filter({ $0.deck == deck }) {
                cancelSavedLoopPreparation(key)
            }
        }
        if let began {
            firstSubmission = NativeControlSubmissionTiming(
                commandID: nextCommand, began: began, beganMachTicks: beganMachTicks,
                acceptedMachTicks: mach_absolute_time())
        }
        if !preparations.isEmpty { pendingPreparations[nextCommand] = preparations }
        return nextCommand
    }
}

extension SampleTransport {
    public func nativeAudioRenderOwnership(metrics: AudioCallbackMetrics?) -> NativeAudioRenderOwnership {
        NativeAudioRenderOwnership(
            transport: self, engine: pointer, recording: recording.nativeAudioRenderPointer, metrics: metrics)
    }
}
