import CTDJTransport
import Foundation

public enum BeatGridEdit: Equatable, Sendable {
    case phase
    case tempoFit
    case beatFixTempo
    case reset
}

public struct StutterSequence: Codable, Equatable, Sendable {
    package let slices: [Range<Double>]

    package init?(_ slices: [Range<Double>]) {
        guard (2...Int(TDJ_STUTTER_MAX_SLICES)).contains(slices.count),
            slices.allSatisfy({ $0.lowerBound.isFinite && $0.upperBound.isFinite && $0.upperBound - $0.lowerBound >= 1 }),
            zip(slices, slices.dropFirst()).allSatisfy({ pair in pair.0.lowerBound < pair.1.lowerBound })
        else { return nil }
        self.slices = slices
    }

    package var bounds: Range<Double> { slices[0].lowerBound..<(slices.map(\.upperBound).max() ?? 0) }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let slices = try container.decode([Range<Double>].self)
        guard let sequence = Self(slices) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid Stutter sequence")
        }
        self = sequence
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(slices)
    }

    init?(_ native: tdj_stutter_sequence) {
        guard (2...TDJ_STUTTER_MAX_SLICES).contains(native.count) else { return nil }
        let slices = withUnsafeBytes(of: native.slices) { buffer in
            buffer.bindMemory(to: tdj_stutter_slice.self).prefix(Int(native.count)).compactMap { slice in
                slice.start < slice.end ? slice.start..<slice.end : nil
            }
        }
        guard slices.count == native.count else { return nil }
        self.init(slices)
    }

    var native: tdj_stutter_sequence {
        var sequence = tdj_stutter_sequence()
        sequence.count = UInt32(slices.count)
        withUnsafeMutableBytes(of: &sequence.slices) { buffer in
            let storage = buffer.bindMemory(to: tdj_stutter_slice.self)
            for (index, slice) in slices.enumerated() {
                storage[index] = .init(start: slice.lowerBound, end: slice.upperBound)
            }
        }
        return sequence
    }
}

public enum SourceControl: Sendable {
    case play(DeckID, UInt64, cancelQueued: Bool = false)
    case stop(DeckID, UInt64)
    case slicePreparationPlay(DeckID, UInt64, enabled: Bool, cancelAudition: Bool = false)
    case promoteHotcue(DeckID, UInt64, frame: Double, quantum: Double, loopEnd: Double? = nil)
    case parkSlicingHotcue(DeckID, UInt64, frame: Double, loopEnd: Double)
    case parkMemoryMark(DeckID, UInt64, frame: Double, loopEnd: Double?)
    case releasePromotedHotcue(DeckID, UInt64, loopStart: Double, loopEnd: Double, keepLoop: Bool = false)
    case brake(VinylBrakeAction, Double, DeckID, UInt64)
    case tempo(Double, reference: DeckID? = nil, generation: UInt64 = 0)
    case freeRate(Double, DeckID, UInt64)
    case sync(Bool, DeckID, UInt64)
    case restoreSync(DeckID, UInt64, bar: Bool = false)
    case keylock(Bool, DeckID, UInt64)
    case grid(BeatGrid, DeckID, UInt64, edit: BeatGridEdit? = nil, peers: [DeckID: UInt64] = [:])
    case adaptiveMap(BeatGridMap?, DeckID, UInt64, liveBarTransition: Bool = false)
    case seek(Double, DeckID, UInt64, stoppedPreview: Bool = false)
    case stripePreviewJump(Double, DeckID, UInt64, barQuantized: Bool, requestBeat: Double? = nil)
    case playingHotcue(Double, DeckID, UInt64)
    case ordinaryFreeze(Double, DeckID, UInt64, subdivision: Double, quantum: Double, retarget: Bool = false)
    case cueRecall(DeckID, UInt64, frame: Double, loopEnd: Double?, quantum: Double, preview: Bool = false)
    case controllerScratchMotion(DeckID, UInt64, frame: Double, rate: Double, encoderPosition: Int64? = nil, absoluteRate: Bool = false)
    case controllerScratchResume(DeckID, UInt64, entry: Double?, outgoingRate: Double, outputFrame: UInt64,
                                 synced: Bool, encoderPosition: Int64? = nil)
    case performance(
        PerformanceAction, DeckID, UInt64, value: Double, end: Double, enabled: Bool, quantum: Double,
        touchRate: Double? = nil, followsPosition: Bool = false, stutter: StutterSequence? = nil, fixedRateSlice: Bool = false,
        restoresRetainedLoop: Bool = false)

    package static let superSlicerReleaseValue = Double(TDJ_TOUCH_SUPERSLICER_RELEASE)
    package static let controllerScratchReleaseValue = Double(TDJ_TOUCH_CONTROLLER_SCRATCH_RELEASE)
    package static let restartPadPreviewValue = Double(TDJ_TOUCH_RESTART_PAD_PREVIEW)
    package static let beginPadPreviewDragValue = Double(TDJ_TOUCH_BEGIN_PAD_PREVIEW_DRAG)

    package static func releaseControllerScratch(
        deck: DeckID, generation: UInt64, outgoingRate: Double, snapshot: PlaybackSnapshot?, encoderPosition: Int64? = nil
    ) -> Self {
        if let snapshot {
            let state = snapshot[deck]
            if state.generation == generation, state.phase == .playing, state.touchActive, state.touchWasPlaying,
                !state.jumpPending, !state.ordinaryFreezeActive, !state.slicePlayPreparing,
                state.touchEnd == 0, let sampleRate = state.sourceSampleRate, state.speed.isFinite, state.speed > 0
            {
                let report = state.scratchReportFrame ?? state.sourceFrame
                if state.loopEnabled {
                    if state.fluxEnabled, let entry = state.scratchFluxEntry, let frame = state.scratchFluxDeadline {
                        return .controllerScratchResume(deck, generation, entry: entry, outgoingRate: outgoingRate,
                                                        outputFrame: frame, synced: state.synced,
                                                        encoderPosition: encoderPosition)
                    }
                    if let grid = state.grid, state.adaptiveMap == nil, state.scratchReportFrame != nil,
                        !state.fluxEnabled, !state.loopRolling, snapshot.masterBPM > 0
                    {
                        let entry = tdj_controller_loop_scratch_resume_frame(
                            report, sampleRate, grid.bpm, grid.anchorFrame, state.speed, state.keylock,
                            state.synced, state.loopStart, state.loopEnd)
                        let delay = state.synced
                            ? tdj_controller_synced_scratch_resume_delay(snapshot.masterBeat, snapshot.masterBPM, snapshot.sampleRate)
                            : tdj_controller_unsynced_scratch_resume_delay(snapshot.masterBeat, snapshot.masterBPM, snapshot.sampleRate)
                        if entry.isFinite, delay.isFinite,
                            let frame = UInt64(exactly: max(0, Double(snapshot.outputFrame) + delay))
                        {
                            return .controllerScratchResume(deck, generation, entry: entry, outgoingRate: outgoingRate,
                                                            outputFrame: frame, synced: state.synced,
                                                            encoderPosition: encoderPosition)
                        }
                    }
                    return .controllerScratchResume(deck, generation, entry: nil, outgoingRate: outgoingRate,
                                                    outputFrame: 0, synced: false, encoderPosition: encoderPosition)
                }
                if state.synced, let grid = state.grid, state.adaptiveMap == nil, snapshot.masterBPM > 0 {
                    let entry = tdj_controller_synced_scratch_resume_frame(
                        report, sampleRate, grid.bpm, grid.anchorFrame, state.speed, state.keylock)
                    let delay = tdj_controller_synced_scratch_resume_delay(
                        snapshot.masterBeat, snapshot.masterBPM, snapshot.sampleRate)
                    if entry.isFinite, delay.isFinite,
                        let frame = UInt64(exactly: max(0, Double(snapshot.outputFrame) + delay))
                    {
                        return .controllerScratchResume(deck, generation, entry: entry,
                                                        outgoingRate: outgoingRate, outputFrame: frame, synced: true,
                                                        encoderPosition: encoderPosition)
                    }
                } else if !state.synced {
                    let entry = if state.scratchReportFrame != nil, let grid = state.grid, state.adaptiveMap == nil {
                        tdj_controller_unsynced_scratch_resume_frame(
                            report, sampleRate, grid.bpm, grid.anchorFrame, state.speed, state.keylock)
                    } else {
                        tdj_controller_scratch_resume_frame(report, sampleRate, state.speed, state.keylock)
                    }
                    let delay = tdj_controller_unsynced_scratch_resume_delay(
                        snapshot.masterBeat, snapshot.masterBPM, snapshot.sampleRate)
                    let frame = delay.isFinite && delay > 0 && delay < snapshot.sampleRate
                        ? snapshot.outputFrame + UInt64(delay) : snapshot.outputFrame
                    return .controllerScratchResume(deck, generation, entry: entry,
                                                    outgoingRate: outgoingRate, outputFrame: frame, synced: false,
                                                    encoderPosition: encoderPosition)
                }
            }
        }
        return .controllerScratchResume(deck, generation, entry: nil, outgoingRate: outgoingRate,
                                        outputFrame: 0, synced: false, encoderPosition: encoderPosition)
    }

    public static func parkTouchRelease(deck: DeckID, generation: UInt64) -> Self {
        .performance(.touch, deck, generation, value: Double(TDJ_TOUCH_PARK_RELEASE),
                     end: 0, enabled: false, quantum: 0)
    }

    public static func dropWaveform(at frame: Double, snap: Bool, deck: DeckID, generation: UInt64) -> Self {
        .performance(.touch, deck, generation, value: Double(TDJ_TOUCH_WAVEFORM_DROP),
                     end: frame, enabled: false, quantum: snap ? 1 : 0)
    }

    public static func finishCueContact(
        deck: DeckID, generation: UInt64, cue: Double, continuePlaying: Bool, previewOnly: Bool = false
    ) -> Self {
        .performance(
            .touch, deck, generation, value: Double(continuePlaying ? TDJ_TOUCH_CUE_CONTINUE : TDJ_TOUCH_CUE_PARK),
            end: cue, enabled: false, quantum: previewOnly ? Double(TDJ_TOUCH_CUE_PREVIEW_ONLY) : 0)
    }

    public var cueContinuationPark: Self? {
        guard case .performance(.touch, let deck, let generation, let value, let end, false, let option, _, _, _, _, _) = self,
            value == Double(TDJ_TOUCH_CUE_CONTINUE)
        else { return nil }
        return .finishCueContact(
            deck: deck, generation: generation, cue: end, continuePlaying: false,
            previewOnly: option == Double(TDJ_TOUCH_CUE_PREVIEW_ONLY))
    }

    package var isHotcuePreviewPark: Bool {
        if case .parkSlicingHotcue = self { return true }
        guard case .performance(.touch, _, _, let value, _, false, let option, _, _, _, _, _) = self else { return false }
        return value == Double(TDJ_TOUCH_CUE_PARK) && option == Double(TDJ_TOUCH_CUE_PREVIEW_ONLY)
    }

    package var isSuperSlicerRelease: Bool {
        guard case .performance(.touch, _, _, let value, _, false, _, _, _, _, _, _) = self else { return false }
        return value == Self.superSlicerReleaseValue
    }

    var command: tdj_command {
        var result = tdj_command()
        func deck(_ deck: DeckID, _ generation: UInt64) {
            result.deck = deck.transportIndex
            result.generation = generation
        }
        switch self {
        case .brake(let action, let value, let id, let generation):
            result.kind = TDJ_BRAKE
            deck(id, generation)
            result.flag = action.rawValue
            result.value = value
        case .play(let id, let generation, let cancelQueued):
            result.kind = TDJ_PLAY
            result.flag = cancelQueued ? TDJ_PLAY_CANCEL_QUEUED : TDJ_PLAY_ALIGN_ENTRY
            deck(id, generation)
        case .stop(let id, let generation):
            result.kind = TDJ_PLAY
            result.flag = TDJ_PLAY_STOP
            deck(id, generation)
        case .slicePreparationPlay(let id, let generation, let enabled, let cancelAudition):
            result.kind = TDJ_PLAY
            result.flag = TDJ_PLAY_SLICE_PREPARATION
            result.value = enabled ? 1 : 0
            result.value2 = cancelAudition ? 1 : 0
            deck(id, generation)
        case .promoteHotcue(let id, let generation, let frame, let quantum, let loopEnd):
            result.kind = TDJ_PLAY
            result.flag = TDJ_PLAY_PROMOTE_HOTCUE
            result.value = frame
            result.value2 = loopEnd ?? 0
            result.value3 = quantum
            deck(id, generation)
        case .parkSlicingHotcue(let id, let generation, let frame, let loopEnd):
            result.kind = TDJ_CUE_RECALL
            result.flag = TDJ_CUE_RECALL_PARK_SLICING
            result.value = frame
            result.value2 = loopEnd
            deck(id, generation)
        case .parkMemoryMark(let id, let generation, let frame, let loopEnd):
            result.kind = TDJ_CUE_RECALL
            result.flag = TDJ_CUE_RECALL_PARK_MEMORY
            result.value = frame
            result.value2 = loopEnd ?? 0
            deck(id, generation)
        case .tempo(let bpm, let reference, let generation):
            result.kind = TDJ_TEMPO
            result.value = bpm
            if let reference {
                result.flag = 1
                result.deck = reference.transportIndex
                result.reference_generation = generation
            }
        case .freeRate(let rate, let id, let generation):
            result.kind = TDJ_FREE_RATE
            deck(id, generation)
            result.value = rate
        case .sync(let enabled, let id, let generation):
            result.kind = TDJ_SYNC
            deck(id, generation)
            result.flag = enabled ? 1 : 0
        case .restoreSync(let id, let generation, let bar):
            result.flag = bar ? 1 : 0
            result.kind = TDJ_SYNC_RESTORE
            deck(id, generation)
        case .keylock(let enabled, let id, let generation):
            result.kind = TDJ_KEYLOCK
            deck(id, generation)
            result.flag = enabled ? 1 : 0
        case .grid(let grid, let id, let generation, let edit, let peers):
            result.kind = peers.isEmpty ? TDJ_GRID : TDJ_GRID_GROUP
            deck(id, generation)
            result.grid_peer_generations = (peers[.a] ?? 0, peers[.b] ?? 0, peers[.c] ?? 0, peers[.d] ?? 0)
            result.value = grid.bpm
            result.value2 = grid.anchorFrame
            result.flag = Int32(grid.downbeatOffset)
            switch edit {
            case .phase: result.value3 = Double(TDJ_GRID_EDIT_PHASE)
            case .tempoFit: result.value3 = Double(TDJ_GRID_EDIT_TEMPO)
            case .beatFixTempo: result.value3 = Double(TDJ_GRID_EDIT_BEAT_FIX_TEMPO)
            case .reset: result.value3 = Double(TDJ_GRID_EDIT_RESET)
            case nil: break
            }
        case .adaptiveMap(let map, let id, let generation, let liveBarTransition):
            result.kind = TDJ_ADAPTIVE_GRID
            result.flag = liveBarTransition ? 1 : 0
            deck(id, generation)
            if let map { result.beatgrid = map.native }
        case .seek(let frame, let id, let generation, let stoppedPreview):
            result.kind = TDJ_SEEK
            deck(id, generation)
            result.value = frame
            result.flag = stoppedPreview ? 1 : 0
        case .stripePreviewJump(let frame, let id, let generation, let barQuantized, let requestBeat):
            result.kind = TDJ_JUMP
            result.flag = TDJ_JUMP_STRIPE_PREVIEW
            result.value = frame
            result.value2 = barQuantized ? 4 : 0
            if barQuantized, let requestBeat {
                result.flag = TDJ_JUMP_STRIPE_PREVIEW_REQUESTED_BAR
                result.value3 = requestBeat
            }
            deck(id, generation)
        case .playingHotcue(let frame, let id, let generation):
            result.kind = TDJ_JUMP
            result.flag = TDJ_JUMP_HOTCUE
            result.value = frame
            deck(id, generation)
        case .ordinaryFreeze(let frame, let id, let generation, let subdivision, let quantum, let retarget):
            result.kind = TDJ_TOUCH
            result.flag = retarget ? TDJ_TOUCH_RETARGET_FREEZE : TDJ_TOUCH_ORDINARY_FREEZE
            deck(id, generation)
            result.value = frame
            result.value2 = subdivision
            result.value3 = quantum
        case .cueRecall(let id, let generation, let frame, let loopEnd, let quantum, let preview):
            result.kind = TDJ_CUE_RECALL
            result.flag = preview ? TDJ_CUE_RECALL_PREVIEW : 0
            deck(id, generation)
            result.value = frame
            result.value2 = loopEnd ?? 0
            result.value3 = quantum
        case .releasePromotedHotcue(let id, let generation, let loopStart, let loopEnd, let keepLoop):
            result.kind = TDJ_LOOP
            result.flag = keepLoop ? TDJ_LOOP_RELEASE_PROMOTED_SLICER : TDJ_LOOP_RELEASE_PROMOTED_HOTCUE
            deck(id, generation)
            result.value = loopStart
            result.value2 = loopEnd
        case .controllerScratchMotion(let id, let generation, let frame, let rate, let encoderPosition, let absoluteRate):
            result.kind = TDJ_TOUCH
            result.flag = absoluteRate ? TDJ_TOUCH_S2MK2_ABSOLUTE_RATE : TDJ_TOUCH_S2MK2_CONTACT
            deck(id, generation)
            result.value = frame
            result.touch_rate = rate
            result.scratch_encoder_position = encoderPosition ?? 0
            result.scratch_encoder_position_valid = encoderPosition != nil
        case .controllerScratchResume(let id, let generation, let entry, let rate, let frame, let synced, let encoderPosition):
            result.kind = TDJ_TOUCH
            deck(id, generation)
            if let entry {
                result.value = Double(synced ? TDJ_TOUCH_CONTROLLER_SYNCED_SCRATCH_RESUME : TDJ_TOUCH_CONTROLLER_SCRATCH_RESUME)
                result.value3 = entry
                result.scratch_resume_output_frame = frame
            } else {
                result.value = Self.controllerScratchReleaseValue
            }
            result.value2 = rate
            result.scratch_encoder_position = encoderPosition ?? 0
            result.scratch_encoder_position_valid = encoderPosition != nil
        case .performance(
            let action, let id, let generation, let value, let end, let enabled, let quantum, let touchRate,
            let followsPosition, let stutter, let fixedRateSlice, let restoresRetainedLoop):
            result.kind = action.rawValue
            deck(id, generation)
            result.value = value
            result.value2 = end
            result.value3 = quantum
            result.flag = enabled ? 1 : 0
            if action == .touch, enabled, let touchRate {
                result.flag =
                    if followsPosition { TDJ_TOUCH_FOLLOWS_POSITION }
                    else if restoresRetainedLoop { TDJ_TOUCH_RESTORE_LOOP }
                    else if fixedRateSlice { TDJ_TOUCH_FIXED_RATE_SLICE }
                    else { TDJ_TOUCH_WITH_RATE }
                result.touch_rate = touchRate
                if let stutter { result.stutter = stutter.native }
            }
        }
        return result
    }
}

/// The serial producer transfers this ticket to submit, including submission failure.
public struct SourcePreparation: Sendable {
    public let asset: PCMAsset
    public let deck: DeckID
    public let generation: UInt64
    public let ticket: UInt64
    public init(asset: PCMAsset, deck: DeckID, generation: UInt64, ticket: UInt64) {
        self.asset = asset
        self.deck = deck
        self.generation = generation
        self.ticket = ticket
    }
}
