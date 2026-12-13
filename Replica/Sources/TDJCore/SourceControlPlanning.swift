import CTDJTransport
import Foundation

extension SourceControl {
    public var deck: DeckID? {
        switch self {
        case .tempo: nil
        case .brake(_, _, let deck, _), .play(let deck, _, _), .stop(let deck, _), .slicePreparationPlay(let deck, _, _, _),
            .freeRate(_, let deck, _), .sync(_, let deck, _),
            .restoreSync(let deck, _, _), .keylock(_, let deck, _), .grid(_, let deck, _, _, _), .adaptiveMap(_, let deck, _),
            .seek(_, let deck, _, _), .stripePreviewJump(_, let deck, _, _, _), .playingHotcue(_, let deck, _),
            .ordinaryFreeze(_, let deck, _, _, _, _),
            .cueRecall(let deck, _, _, _, _, _), .promoteHotcue(let deck, _, _, _, _),
            .parkSlicingHotcue(let deck, _, _, _), .parkMemoryMark(let deck, _, _, _),
            .releasePromotedHotcue(let deck, _, _, _, _),
            .controllerScratchMotion(let deck, _, _, _, _, _), .controllerScratchResume(let deck, _, _, _, _, _, _), .performance(_, let deck, _, _, _, _, _, _, _, _, _, _):
            deck
        }
    }
    public var generation: UInt64? {
        switch self {
        case .tempo: nil
        case .brake(_, _, _, let generation), .play(_, let generation, _), .stop(_, let generation), .slicePreparationPlay(_, let generation, _, _),
            .freeRate(_, _, let generation),
            .sync(_, _, let generation), .restoreSync(_, let generation, _), .keylock(_, _, let generation),
            .grid(_, _, let generation, _, _), .adaptiveMap(_, _, let generation), .seek(_, _, let generation, _),
            .stripePreviewJump(_, _, let generation, _, _), .playingHotcue(_, _, let generation),
            .ordinaryFreeze(_, _, let generation, _, _, _),
            .cueRecall(_, let generation, _, _, _, _), .promoteHotcue(_, let generation, _, _, _),
            .parkSlicingHotcue(_, let generation, _, _), .parkMemoryMark(_, let generation, _, _),
            .releasePromotedHotcue(_, let generation, _, _, _),
            .controllerScratchMotion(_, let generation, _, _, _, _), .controllerScratchResume(_, let generation, _, _, _, _, _), .performance(_, _, let generation, _, _, _, _, _, _, _, _, _):
            generation
        }
    }

    package var gridPeers: [DeckID: UInt64] {
        if case .grid(_, _, _, _, let peers) = self { return peers }
        return [:]
    }

    /// Conservative preparation only. The C consumer validates and schedules the action.
    public func preparationTargets(snapshot: PlaybackSnapshot, deck: DeckID, frames: UInt64) -> [PCMSourceTarget] {
        preparationTargets(snapshot: snapshot, deck: deck, frames: frames, sliceDeadline: nil)
    }
    package func preparationTargets(
        snapshot: PlaybackSnapshot, deck: DeckID, frames: UInt64, sliceDeadline: Double?,
        playRetry: ColdSyncedPlay? = nil
    ) -> [PCMSourceTarget] {
        guard self.deck == nil || self.deck == deck || gridPeers[deck] != nil, frames > 0 else { return [] }
        let state = snapshot[deck]
        guard state.phase != .empty else { return [] }
        let previewSpeed = state.adaptiveMap != nil ? 1 : state.speed
        func bounded(_ position: Double) -> Double { min(Double(frames - 1), max(0, position)) }
        func touchEntry(start: Double, end: Double, rate: Double?) -> Double {
            bounded((rate ?? 1) < 0 && end > start ? max(start, end - 1) : start)
        }
        let heldLoop = state.touchActive && state.touchEnd > state.touchStart
        var target = PCMSourceTarget(
            position: state.sourceFrame, speed: state.speed, performanceRate: state.performanceRate,
            loopStart: heldLoop ? state.touchStart : state.loopEnabled ? state.loopStart : 0,
            loopEnd: heldLoop ? state.touchEnd : state.loopEnabled ? state.loopEnd : 0,
            continuingPosition: state.continuingFrame, keylock: state.keylock,
            reserveContinuing: (state.fluxEnabled || state.loopRolling) && (state.touchActive || state.loopEnabled))
        target.stutter = heldLoop ? state.stutter : nil
        var preservePending = state.jumpPending
        var alternateCuePosition: Double?
        var stripeExitPosition: Double?
        var resetAlignmentPosition: Double?
        var retainedLoop: PCMSourceTarget?
        var stutterExit: PCMSourceTarget?
        var hotcueOutgoing: PCMSourceTarget?
        var hotcueLoopOut: Double?
        var alignmentBeat: Double?
        var alignmentTiming = state.timing
        func loopExitPosition() -> Double {
            guard state.fluxEnabled else { return state.sourceFrame }
            var position = state.continuingFrame
            if state.synced, state.phase == .playing, state.adaptiveMap == nil, let grid = state.grid {
                let offset = Double(grid.downbeatOffset)
                let beat = grid.beat(atFrame: position) - offset
                let corrected = tdj_flux_exit_beat(beat, snapshot.masterBeat)
                if corrected != beat { position = grid.frame(atBeat: corrected + offset) }
            }
            return max(0, position)
        }
        func slicingHotcueBounds(_ start: Double, _ end: Double) -> (start: Double, end: Double) {
            guard let timing = state.timing else { return (start, end) }
            let plan = tdj_slicing_hotcue_loop_plan(timing.beat(atFrame: start), timing.beat(atFrame: end))
            let snappedStart = timing.frame(atBeat: plan.start_beat)
            let snappedEnd = timing.frame(atBeat: plan.end_beat)
            guard snappedStart.isFinite, snappedEnd.isFinite, snappedStart >= 0, snappedEnd <= Double(frames),
                  snappedEnd - snappedStart >= 1 else { return (start, end) }
            return (snappedStart, snappedEnd)
        }
        func prepareHotcueEntry(at position: Double, quantum: Double, loopEnd: Double?, promoted: Bool = false) {
            target.loopStart = state.loopEnabled ? state.loopStart : 0
            target.loopEnd = state.loopEnabled ? state.loopEnd : 0
            if let loopEnd {
                (target.loopStart, target.loopEnd) = slicingHotcueBounds(position, loopEnd)
            }
            let looping = target.loopEnd > target.loopStart
            target.position = looping ? target.loopStart : bounded(position)
            if looping, loopEnd == nil, !state.loopRolling {
                let speed = state.synced && !snapshot.clockRunning ? min(previewSpeed, 1) : previewSpeed
                target.position = tdj_prepared_hotcue_preroll(target.loopStart, state.sourceSampleRate ?? snapshot.sampleRate, speed, state.keylock)
            }
            target.performanceRate = 1
            target.continuingPosition = bounded(position)
            if promoted, loopEnd != nil, let timing = state.timing, timing.adaptive == nil,
               tdj_slicing_hotcue_uses_local_clock((target.loopEnd - target.loopStart) / timing.fixed.framesPerBeat)
            {
                target.continuingPosition = target.position
            }
            target.reserveContinuing = looping && state.fluxEnabled
            preservePending = false
            if !looping, state.synced, quantum > 0, let timing = state.timing {
                let downbeat = Double(timing.downbeatOffset)
                let plan = tdj_hotcue_preview_plan(timing.beat(atFrame: target.position) - downbeat, 0, quantum)
                let frame = timing.frame(atBeat: plan.source_beat + downbeat)
                if frame.isFinite, frame >= 0, frame < Double(frames), frame != target.position {
                    // The render thread decides whether the reference deck is audible.
                    alternateCuePosition = frame
                }
            }
        }
        switch self {
        case .tempo(let bpm, _, _):
            if state.synced, state.sourceBPM > 0 { target.speed = bpm / state.sourceBPM }
            target.bidirectionalScratch = state.scratchReserveRate > 0
            target.scratchReserveRate = state.scratchReserveRate
        case .freeRate(let rate, _, _):
            if !state.synced { target.speed = rate }
            target.bidirectionalScratch = state.scratchReserveRate > 0
            target.scratchReserveRate = state.scratchReserveRate
        case .sync(let enabled, _, _):
            if enabled != state.synced {
                if enabled, state.sourceBPM > 0 {
                    target.speed = snapshot.masterBPM / state.sourceBPM
                } else if !enabled, state.phase != .playing {
                    target.speed = 1
                }
            }
        case .restoreSync(_, _, let bar):
            if bar && snapshot.allowsLiveSyncClockTakeover(on: deck) {
                target.speed = 1
                break
            }
            guard let grid = state.timing else { return [] }
            let lower = state.loopEnabled ? max(0, state.loopStart) : 0
            let upper = state.loopEnabled ? min(Double(frames), state.loopEnd) : Double(frames)
            let reference = bar ? snapshot.barSyncReference(deck) : snapshot.masterBeat
            guard lower < upper,
                let position = grid.nearestPhaseAlignedFrame(
                    to: state.sourceFrame, masterBeat: reference,
                    within: lower..<upper, period: bar ? 4 : 1)
            else { return [] }
            target.position = position
            target.speed = snapshot.masterBPM / state.sourceBPM
        case .keylock(let enabled, _, _): target.keylock = enabled
        case .grid(let grid, let editedDeck, _, let edit, _):
            alignmentTiming = BeatTiming(fixed: grid)
            if edit == .beatFixTempo, snapshot.allowsSoloBeatFix(on: editedDeck), let previous = snapshot[editedDeck].grid {
                if state.synced { target.speed = snapshot.masterBPM / previous.bpm }
                break
            }
            if state.synced { target.speed = snapshot.masterBPM / grid.bpm }
            if edit == .reset {
                func couldBeAudible(_ state: DeckPlaybackSnapshot) -> Bool {
                    state.mixer.gain > 0 && state.mixer.volume > 0
                        && !(state.mixer.crossfaderAssignment == .left && snapshot.crossfader == 1)
                        && !(state.mixer.crossfaderAssignment == .right && snapshot.crossfader == 0)
                }
                if deck == editedDeck, state.phase == .playing, state.synced, !state.touchActive, !state.braking,
                    state.performanceRate == 1, !state.jumpPending, !state.loopRolling, couldBeAudible(state),
                    snapshot.deckIDs.contains(where: {
                        let peer = snapshot[$0]
                        return $0 != deck && peer.phase == .playing && peer.synced
                            && (!peer.touchActive || peer.touchWasPlaying) && couldBeAudible(peer)
                    })
                {
                    let offset = Double(grid.downbeatOffset)
                    let low = state.loopEnabled ? state.loopStart : 0
                    let high = state.loopEnabled ? state.loopEnd : Double(frames)
                    let plan = tdj_grid_reset_alignment_plan(
                        grid.beat(atFrame: state.sourceFrame) - offset, snapshot.masterBeat,
                        grid.beat(atFrame: low) - offset, grid.beat(atFrame: high) - offset, state.loopEnabled)
                    let frame = grid.frame(atBeat: plan.source_beat + offset)
                    if frame.isFinite, frame >= low, frame < high { resetAlignmentPosition = frame }
                }
                break
            }
            if state.synced, state.phase == .playing, !state.touchActive, !state.braking, state.performanceRate == 1 {
                if let edit, let previous = state.grid, state.adaptiveMap == nil {
                    if previous != grid {
                        let offset = Double(grid.downbeatOffset)
                        let oldOffset = Double(previous.downbeatOffset)
                        let phaseOnly = edit == .phase && previous.bpm == grid.bpm
                        let barAdvance: Double =
                            phaseOnly && grid.anchorFrame == previous.anchorFrame && offset < oldOffset ? 4 : 0
                        if state.loopEnabled, !state.loopRolling, state.fluxEnabled {
                            let beat = previous.beat(atFrame: state.continuingFrame) - oldOffset + barAdvance
                            let frame = grid.frame(atBeat: beat + offset)
                            if frame.isFinite { target.continuingPosition = frame }
                        }
                        var projected = grid.beat(atFrame: state.waveformFrame) - offset
                        if phaseOnly,
                            !snapshot.deckIDs.contains(where: {
                                $0 != deck && snapshot[$0].phase == .playing && snapshot[$0].synced
                                    && snapshot[$0].grid != nil
                            })
                        {
                            if !state.loopEnabled && !snapshot.deckIDs.contains(where: { snapshot[$0].phase == .queued }) {
                                break
                            }
                            projected = previous.beat(atFrame: state.waveformFrame) - oldOffset + barAdvance
                        }
                        let low = state.loopEnabled ? max(0, state.loopStart) : 0
                        let high = state.loopEnabled ? min(Double(frames), state.loopEnd) : Double(frames)
                        let beat = tdj_grid_edit_beat_plan(
                            projected, snapshot.masterBeat, grid.beat(atFrame: low) - offset,
                            grid.beat(atFrame: high) - offset, state.loopEnabled)
                        let frame = grid.frame(atBeat: beat + offset)
                        if state.loopEnabled, frame.isFinite {
                            target.position = tdj_grid_edit_loop_frame(frame, low, high)
                        } else if frame >= low, frame < high {
                            target.position = frame
                        }
                    }
                } else {
                    alignmentBeat = snapshot.masterBeat
                }
            }
        case .adaptiveMap: break
        case .seek(let position, _, _, _):
            target.position = bounded(position)
        case .stripePreviewJump(let position, _, _, let barQuantized, let requestBeat):
            target.position = bounded(position)
            preservePending = false
            let exitLoop = state.loopEnabled && !state.touchActive
            if exitLoop {
                target.loopStart = 0
                target.loopEnd = 0
                target.reserveContinuing = false
                let release = state.loopRolling ? state.continuingFrame : loopExitPosition()
                if release < Double(frames) {
                    stripeExitPosition = release
                } else if state.loopRolling {
                    stripeExitPosition = state.sourceFrame
                }
            }
            if state.phase == .playing, let timing = state.timing {
                let downbeat = Double(timing.downbeatOffset)
                let plan = tdj_stripe_preview_jump_plan(
                    timing.beat(atFrame: target.position) - downbeat,
                    barQuantized ? requestBeat ?? snapshot.masterBeat : snapshot.masterBeat, state.synced, barQuantized)
                let frame = timing.frame(atBeat: plan.source_beat + downbeat)
                let low = state.loopEnabled && !exitLoop ? max(0, state.loopStart) : 0
                let high = state.loopEnabled && !exitLoop ? min(Double(frames), state.loopEnd) : Double(frames)
                if frame.isFinite, frame >= low, frame < high {
                    target.position = frame
                    target.gridResetPreroll = barQuantized && state.synced && plan.reference_beat > snapshot.masterBeat
                        && state.adaptiveMap == nil && !state.touchActive && !state.braking
                        && (!state.keylock || abs(state.speed - 1) <= 1e-12)
                }
            }
        case .playingHotcue(let position, _, _):
            let exitsLoop = tdj_playing_hotcue_exits_loop(
                position, state.loopEnabled && !state.loopRolling && !state.touchActive, state.loopStart, state.loopEnd)
            preservePending = state.touchActive && state.jumpPending && !state.pendingJumpIsLoop &&
                state.pendingTouchEnd > state.pendingJumpFrame
            if preservePending {
                target.loopStart = state.pendingJumpFrame
                target.loopEnd = state.pendingTouchEnd
                target.stutter = nil
                target.performanceRate = 1
            }
            if exitsLoop {
                target.loopStart = 0
                target.loopEnd = 0
                target.reserveContinuing = false
            }
            target.position = bounded(tdj_playing_hotcue_frame(
                position, preservePending || heldLoop || (state.loopEnabled && !exitsLoop),
                target.loopStart, target.loopEnd))
            if !state.touchActive, !state.braking, state.performanceRate == 1 {
                var outgoing = target
                outgoing.position = bounded(state.sourceFrame)
                outgoing.keylock = false
                outgoing.reserveContinuing = false
                if exitsLoop {
                    outgoing.loopStart = state.loopStart
                    outgoing.loopEnd = state.loopEnd
                }
                hotcueOutgoing = outgoing
                if state.loopEnabled, state.loopEnd < Double(frames), !state.keylock || abs(state.speed - 1) <= 1e-12 {
                    hotcueLoopOut = state.loopEnd
                }
                let entry = state.loopEnabled && !exitsLoop && position == state.loopEnd ? position : target.position
                target.position = tdj_playing_hotcue_preroll(entry, state.sourceSampleRate ?? snapshot.sampleRate)
            }
        case .ordinaryFreeze(let frame, _, _, let subdivision, _, let retarget):
            if let timing = state.timing {
                let beat = tdj_ordinary_freeze_beat(timing.beat(atFrame: frame), subdivision)
                target.position = bounded(timing.frame(atBeat: beat))
            } else { target.position = bounded(frame) }
            target.loopStart = 0
            target.loopEnd = 0
            target.stutter = nil
            target.performanceRate = 1
            let playing = state.phase == .playing && (!state.touchActive || state.touchWasPlaying)
            if !state.ordinaryFreezeActive {
                target.continuingPosition = playing ? state.sourceFrame : target.position
            }
            if !playing && !retarget && !state.ordinaryFreezeActive && !state.slicePlayPreparing
                && !state.ordinaryFreezePlayPending && state.keylock && state.sourceSampleRate == 44100
                && state.sourceBPM > 0 && state.adaptiveMap == nil && state.grooveSync == nil && !state.braking
                && Float(state.speed) != 1
            {
                // The render thread can start a read from the lead-in.
                alternateCuePosition = tdj_prepared_hotcue_preroll(target.position, 44100, state.speed, true)
            }
            target.reserveContinuing = playing && state.fluxEnabled
            preservePending = false
        case .promoteHotcue(_, _, let position, let quantum, let loopEnd):
            guard state.phase != .playing && state.phase != .queued else { return [] }
            prepareHotcueEntry(at: position, quantum: quantum, loopEnd: loopEnd, promoted: true)
        case .parkSlicingHotcue, .parkMemoryMark:
            return []
        case .releasePromotedHotcue(_, _, let start, let end, let keepLoop):
            let (loopStart, loopEnd) = keepLoop ? slicingHotcueBounds(start, end) : (start, end)
            guard state.phase.active, state.fluxEnabled, state.loopEnabled,
                  state.loopStart == loopStart, state.loopEnd == loopEnd else { return [] }
            var release = target
            if keepLoop {
                guard state.phase == .playing, snapshot.outputFrame > state.lastStartOutputFrame,
                      state.synced, let timing = state.timing, timing.adaptive == nil,
                      tdj_slicing_hotcue_uses_local_clock((loopEnd - loopStart) / timing.fixed.framesPerBeat)
                else { return [] }
                let offset = Double(timing.downbeatOffset)
                let beat = timing.beat(atFrame: state.continuingFrame) - offset
                let corrected = tdj_flux_exit_beat(beat, snapshot.masterBeat)
                guard corrected != beat else { return [] }
                release.continuingPosition = timing.frame(atBeat: corrected + offset)
                let shifted = state.sourceFrame + (release.continuingPosition - state.continuingFrame)
                release.position = tdj_loop_wrap_position(shifted, loopStart, loopEnd)
                return [target, release]
            }
            let unequalRate = state.adaptiveMap == nil && abs(state.speed - 1) > 1e-12
            let hasPreview = state.preparedPreviewFrame != nil
            let audiblePreview = unequalRate && state.phase == .queued && hasPreview
            if let earlyExit = state.earlyPreviewExitFrame {
                release.position = earlyExit
            } else if audiblePreview || (state.phase == .playing && snapshot.outputFrame > state.lastStartOutputFrame) {
                var position = state.sourceFrame
                var raw = state.preparedPreviewFrame ?? position
                let rate = state.sourceSampleRate ?? snapshot.sampleRate
                let referenceProjection = state.keylock && state.adaptiveMap == nil
                if referenceProjection, !state.synced, state.phase == .playing {
                    raw = tdj_prepared_hotcue_reference_position(raw, rate, state.speed, snapshot.sampleRate,
                        snapshot.outputFrame, state.lastStartOutputFrame)
                }
                let report = tdj_prepared_hotcue_report(raw, loopStart, loopEnd, rate, state.speed, state.keylock, hasPreview)
                if state.synced, let timing = state.timing {
                    if unequalRate {
                        position = report
                    }
                    let offset = Double(timing.downbeatOffset)
                    let span = timing.beat(atFrame: loopEnd) - timing.beat(atFrame: loopStart)
                    let beat = tdj_promoted_hotcue_exit_beat(timing.beat(atFrame: position) - offset, span)
                    position = timing.frame(atBeat: beat + offset)
                } else {
                    let age = Double(snapshot.outputFrame - (snapshot.clockAnchorFrame ?? 0))
                    let projectionRate = referenceProjection ? 44_100 : snapshot.sampleRate
                    let elapsed = referenceProjection ? (age * 44_100 / snapshot.sampleRate).rounded() : age
                    let delay = tdj_promoted_hotcue_unsynced_delay(elapsed, snapshot.masterBPM, projectionRate)
                    if state.adaptiveMap == nil {
                        position = tdj_promoted_hotcue_unsynced_frame(report, rate, state.speed,
                            state.grid?.bpm ?? 0, state.grid?.anchorFrame ?? 0, delay, projectionRate)
                    } else {
                        position += delay * rate / snapshot.sampleRate * state.speed
                    }
                }
                if position.isFinite, position >= 0, position < Double(frames) || referenceProjection {
                    release.position = position
                }
            }
            release.loopStart = 0
            release.loopEnd = 0
            release.continuingPosition = release.position
            release.reserveContinuing = false
            if target.position == loopStart {
                target.position = tdj_prepared_hotcue_preroll(loopStart, state.sourceSampleRate ?? snapshot.sampleRate, previewSpeed, state.keylock)
            }
            var lead = release
            let entry = tdj_prepared_hotcue_preroll(
                release.position, state.sourceSampleRate ?? snapshot.sampleRate, previewSpeed, state.keylock)
            lead.position = min(Double(frames), entry)
            if release.position >= Double(frames) { return [target, lead] }
            return state.phase == .queued ? [target, release, lead] : [target, lead]
        case .cueRecall(_, _, let position, let loopEnd, let quantum, let preview):
            if preview {
                prepareHotcueEntry(at: position, quantum: quantum, loopEnd: loopEnd)
                break
            }
            target.position = bounded(position)
            preservePending = false
            if state.phase == .ended { target.continuingPosition = target.position }
            if let loopEnd {
                if !heldLoop {
                    target.loopStart = position
                    target.loopEnd = loopEnd
                }
                if state.phase != .ended && !state.loopEnabled && !state.touchActive {
                    target.continuingPosition = state.sourceFrame
                }
                target.reserveContinuing = state.fluxEnabled
            }
        case .controllerScratchMotion(_, let generation, let frame, let rate, _, let absoluteRate):
            let beginsHandoff = state.phase == .playing && !state.touchActive && !state.braking
                && !state.jumpPending && state.performanceRate == 1
            let sampleRate = state.sourceSampleRate ?? snapshot.sampleRate
            let entry = beginsHandoff
                ? max(0, tdj_controller_scratch_press_frame(
                    state.sourceFrame, sampleRate, state.grid?.bpm ?? 0, state.grid?.anchorFrame ?? 0))
                : frame
            let plannedRate = absoluteRate ? min(4, max(-4, rate / state.speed)) : rate
            let scratch = Self.performance(.touch, deck, generation, value: entry, end: 0, enabled: true,
                                           quantum: 0, touchRate: plannedRate)
                .preparationTargets(snapshot: snapshot, deck: deck, frames: frames).map {
                    var target = $0
                    target.bidirectionalScratch = true
                    target.scratchReserveRate = max(state.scratchReserveRate,
                                                    absoluteRate ? tdj_controller_scratch_reserve_rate(rate) : 0)
                    return target
                }
            return beginsHandoff ? scratch + [target] : scratch
        case .controllerScratchResume(_, let generation, let entry, let rate, _, let synced, let encoderPosition):
            let loopRelease = state.loopEnabled && !state.loopRolling && state.scratchReportFrame != nil
                && (!state.fluxEnabled || state.scratchFluxEntry != nil)
            guard let entry, state.synced == synced, !synced || (state.adaptiveMap == nil && state.grid != nil),
                state.touchActive, state.touchWasPlaying, !state.loopEnabled || loopRelease,
                !state.ordinaryFreezeActive, !state.slicePlayPreparing, !heldLoop || loopRelease, !state.jumpPending,
                rate.isFinite, abs(rate) <= 3, entry.isFinite
            else {
                return Self.performance(.touch, deck, generation, value: Self.controllerScratchReleaseValue,
                                        end: rate, enabled: false, quantum: 0)
                    .preparationTargets(snapshot: snapshot, deck: deck, frames: frames)
            }
            let pastFile = entry >= Double(frames)
            var outgoing = target
            outgoing.performanceRate = rate < 0 ? -1 : 1
            outgoing.bidirectionalScratch = encoderPosition != nil || state.scratchReserveRate > 0
            outgoing.scratchReserveRate = state.scratchReserveRate
            outgoing.keylock = false
            outgoing.reserveContinuing = false
            if pastFile { return [outgoing] }
            target.position = max(0, entry)
            if !loopRelease || !state.fluxEnabled {
                target.continuingPosition = target.position
                target.reserveContinuing = false
            }
            target.performanceRate = 1
            hotcueOutgoing = outgoing
            preservePending = false
        case .performance(
            let action, _, _, let value, let end, let enabled, let quantum, let touchRate, let followsPosition, let stutter, _, let restoresRetainedLoop):
            switch action {
            case .jump:
                target.position = bounded(value)
                if state.phase == .playing, !state.touchActive, !state.braking, state.performanceRate == 1 {
                    alignmentBeat = end > 0 ? (floor(snapshot.masterBeat / end) + 1) * end : snapshot.masterBeat
                }
                preservePending = false
            case .loop, .loopRoll:
                preservePending = false
                if action == .loop, !enabled, state.stutterContact == true, state.touchWasPlaying,
                    state.phase == .playing {
                    target.loopStart = 0
                    target.loopEnd = 0
                    target.stutter = nil
                    target.reserveContinuing = false
                    target.performanceRate = 1
                    if let origin = state.stutterPhaseOrigin, let heldRate = state.heldStutterRate,
                        state.synced, state.adaptiveMap == nil, let grid = state.grid {
                        let plan = tdj_stutter_loop_exit_plan(origin, snapshot.masterBeat)
                        let position = grid.frame(atBeat: plan.source_beat)
                        if position >= 0, position < Double(frames) {
                            var incoming = target
                            incoming.position = position
                            incoming.gridResetPreroll = true
                            stutterExit = incoming
                            target.speed = max(target.speed, heldRate)
                        }
                    }
                } else if enabled {
                    if quantum > 0 || target.position < value || target.position >= end {
                        target.position = bounded(value)
                    }
                    if !heldLoop {
                        target.loopStart = value
                        target.loopEnd = end
                    }
                    if !state.loopEnabled && !state.touchActive { target.continuingPosition = state.sourceFrame }
                    target.reserveContinuing = state.fluxEnabled || action == .loopRoll
                    if !state.touchActive, !state.braking, state.performanceRate == 1 {
                        if state.phase == .playing {
                            alignmentBeat = quantum > 0 ? (floor(snapshot.masterBeat / quantum) + 1) * quantum : snapshot.masterBeat
                        }
                    }
                } else {
                    if state.loopEnabled && !state.touchActive {
                        if action == .loop {
                            if state.fluxEnabled {
                                let position = loopExitPosition()
                                guard position < Double(frames) else { return [] }
                                target.position = position
                            } else if quantum == 1, state.phase == .playing, state.synced, !state.loopRolling,
                                !state.braking, state.performanceRate == 1, state.adaptiveMap == nil,
                                let grid = state.grid, (state.loopStart..<state.loopEnd).contains(state.sourceFrame)
                            {
                                let clock = snapshot.masterBeat
                                let deadline = max(clock, ceil(clock - 1e-9))
                                let position = tdj_synced_loop_exit_frame(
                                    state.sourceFrame, state.loopStart, state.loopEnd,
                                    grid.framesPerBeat, grid.anchorFrame, clock, deadline)
                                if position >= 0, position < Double(frames) {
                                    target.position = position
                                    target.gridResetPreroll = true
                                }
                            }
                            target.continuingPosition = target.position
                        } else if state.fluxEnabled || state.loopRolling {
                            target.position = bounded(state.continuingFrame)
                        }
                    }
                    if !heldLoop {
                        target.loopStart = 0
                        target.loopEnd = 0
                    }
                    target.reserveContinuing = state.fluxEnabled && state.touchActive
                    if action == .loopRoll, state.phase == .playing, !state.touchActive, !state.braking,
                        state.performanceRate == 1
                    {
                        alignmentBeat = snapshot.masterBeat
                    }
                }
            case .touch:
                preservePending = false
                if enabled {
                    if restoresRetainedLoop, end > value, state.phase == .playing, !state.loopEnabled,
                        state.loopStart >= 0, state.loopEnd <= Double(frames), state.loopEnd - state.loopStart >= 1
                    {
                        retainedLoop = PCMSourceTarget(
                            position: tdj_loop_wrap_position(state.sourceFrame, state.loopStart, state.loopEnd), speed: state.speed,
                            loopStart: state.loopStart, loopEnd: state.loopEnd, continuingPosition: state.sourceFrame,
                            keylock: state.keylock, reserveContinuing: state.fluxEnabled)
                    }
                    let keepsPosition = state.touchActive && touchRate != nil && !followsPosition
                        && !state.jumpPending && state.touchEnd == end
                        && (end == 0 || state.touchStart == value) && stutter == state.stutter
                    target.position = keepsPosition ? state.sourceFrame : touchEntry(start: value, end: end, rate: touchRate)
                    target.loopStart = end > value ? value : state.loopEnabled ? state.loopStart : 0
                    target.loopEnd = end > value ? end : state.loopEnabled ? state.loopEnd : 0
                    target.stutter = stutter
                    if !state.touchActive && !state.loopEnabled { target.continuingPosition = state.sourceFrame }
                    target.reserveContinuing = state.fluxEnabled
                    if let touchRate { target.performanceRate = touchRate }
                    if let deadline = sliceDeadline, deadline < snapshot.masterBeat, end > value,
                        let sourceRate = state.sourceSampleRate, state.sourceBPM > 0
                    {
                        let elapsed = (snapshot.masterBeat - deadline) * 60 * sourceRate / state.sourceBPM
                        target.position = tdj_slice_phase_position(value, end, elapsed, touchRate ?? 1)
                    }
                } else {
                    target.stutter = nil
                    target.performanceRate = 1
                    target.loopStart = state.loopEnabled ? state.loopStart : 0
                    target.loopEnd = state.loopEnabled ? state.loopEnd : 0
                    target.reserveContinuing = state.fluxEnabled && state.loopEnabled
                    let pendingSlice = state.jumpPending && !state.pendingJumpIsLoop
                        && state.pendingTouchEnd > state.pendingJumpFrame
                    let releasingSlice = state.ordinaryFreezeActive || state.slicePlayPreparing
                        || (state.touchActive && (value == Self.superSlicerReleaseValue
                        || (value == 0 && (heldLoop || pendingSlice))))
                    let promoted = state.slicePlayPreparing || state.slicePlayPromoted
                    if releasingSlice, state.touchWasPlaying || promoted {
                        if state.loopEnabled {
                            var frame = state.sourceFrame
                            if state.fluxEnabled || promoted {
                                frame = state.touchLoopFrame ?? frame
                            }
                            if promoted, state.synced, state.adaptiveMap == nil, let grid = state.grid {
                                let offset = Double(grid.downbeatOffset)
                                let beat = grid.beat(atFrame: frame) - offset
                                let corrected = tdj_flux_exit_beat(beat, snapshot.masterBeat)
                                if corrected != beat { frame = grid.frame(atBeat: corrected + offset) }
                            }
                            target.position = frame
                            if frame < state.loopStart || frame >= state.loopEnd {
                                let length = state.loopEnd - state.loopStart
                                let offset = (frame - state.loopStart).truncatingRemainder(dividingBy: length)
                                target.position = state.loopStart + (offset < 0 ? offset + length : offset)
                            }
                        } else {
                            if state.fluxEnabled {
                                var frame = state.continuingFrame
                                if state.ordinaryFreezeActive, state.synced, state.adaptiveMap == nil, let grid = state.grid {
                                    let offset = Double(grid.downbeatOffset)
                                    let beat = grid.beat(atFrame: frame) - offset
                                    let corrected = tdj_flux_exit_beat(beat, snapshot.masterBeat)
                                    if corrected != beat { frame = max(0, grid.frame(atBeat: corrected + offset)) }
                                }
                                guard frame < Double(frames) else { return [] }
                                target.position = frame
                            }
                            target.continuingPosition = target.position
                        }
                    } else if state.touchWasPlaying {
                        alignmentBeat = snapshot.masterBeat
                        if state.fluxEnabled && !state.loopEnabled {
                            target.position = bounded(state.continuingFrame)
                        }
                    }
                    if value == Self.beginPadPreviewDragValue {
                        let sourceRate = state.sourceSampleRate ?? snapshot.sampleRate
                        target.position = bounded(state.sourceFrame - 255 * sourceRate / 44100)
                    } else if value == Self.restartPadPreviewValue {
                        let sourceRate = state.sourceSampleRate ?? snapshot.sampleRate
                        let requested = state.sourceFrame + 512 * sourceRate / 44100 * state.speed
                        if state.adaptiveMap == nil && state.speed != 1 {
                            let firstRead = tdj_prepared_hotcue_preroll(requested, sourceRate, state.speed, state.keylock)
                            let fadeFrames = round(255 * snapshot.sampleRate / 44100)
                            target.position = bounded(firstRead + fadeFrames * sourceRate / snapshot.sampleRate * state.speed)
                        } else {
                            target.position = bounded(requested)
                        }
                        target.gridResetPreroll = true
                    } else if value == Double(TDJ_TOUCH_WAVEFORM_DROP) {
                        target.position = bounded(end)
                        alignmentBeat = nil
                        if quantum == 1, state.phase == .playing, !state.braking,
                            !state.touchActive || state.touchWasPlaying, let timing = state.timing {
                            let range = state.loopEnabled ? state.loopStart..<state.loopEnd : 0..<Double(frames)
                            target.position = timing.nearestPhaseAlignedFrame(
                                to: target.position, masterBeat: state.synced ? snapshot.masterBeat : 0,
                                within: range) ?? target.position
                        }
                        target.continuingPosition = target.position
                    } else if value == Double(TDJ_TOUCH_CUE_PARK) {
                        target.position = bounded(end)
                        alignmentBeat = nil
                    } else if value == Double(TDJ_TOUCH_CUE_CONTINUE) {
                        target.position = state.touchActive ? state.sourceFrame : bounded(end)
                        alignmentBeat = state.touchActive ? snapshot.masterBeat : nil
                    }
                }
            case .rate:
                target.performanceRate = value
                if value == 1, !state.touchActive, !state.braking {
                    if state.phase == .playing { alignmentBeat = snapshot.masterBeat }
                }
            case .flux:
                target.reserveContinuing = enabled && (state.touchActive || state.loopEnabled)
                target.continuingPosition = state.sourceFrame
            }
        case .brake(let action, _, _, _):
            if action == .resume {
                alignmentBeat = state.braking ? snapshot.masterBeat : nil
                if state.synced, state.sourceBPM > 0 { target.speed = snapshot.masterBPM / state.sourceBPM }
            }
        case .play:
            if state.phase == .ended {
                target.position = 0
                target.continuingPosition = 0
                preservePending = false
            }
        case .slicePreparationPlay, .stop:
            return []
        }
        let proposedSynced: Bool
        switch self {
        case .restoreSync: proposedSynced = true
        case .sync(let enabled, _, _): proposedSynced = enabled
        default: proposedSynced = state.synced
        }
        if proposedSynced, let beat = alignmentBeat, let timing = alignmentTiming {
            let lower = target.loopEnd > target.loopStart ? max(0, target.loopStart) : 0
            let upper = target.loopEnd > target.loopStart ? min(Double(frames), target.loopEnd) : Double(frames)
            if lower < upper {
                let range = lower..<upper
                if let aligned = timing.nearestPhaseAlignedFrame(to: target.position, masterBeat: beat, within: range) {
                    target.position = aligned
                } else if case .performance(.touch, _, _, _, _, false, _, _, _, _, _, _) = self,
                    let entry = timing.nearestPhaseAlignedFrame(to: target.position, masterBeat: 0, within: range)
                {
                    target.position = entry
                }
            }
        }
        if proposedSynced, let map = state.adaptiveMap {
            let master: Double
            if case .tempo(let bpm, _, _) = self { master = bpm } else { master = snapshot.masterBPM }
            let nominal = state.grid?.bpm ?? state.sourceBPM
            let envelope = master / nominal * (1 + Double(TDJ_GROOVE_CORRECTION_PERCENT) / 100)
            target.speed = max(target.speed, target.keylock ? min(8, envelope) : envelope)
            for pair in zip(map.anchors, map.anchors.dropFirst()) {
                let bpm = 60 * map.sampleRate * (pair.1.beat - pair.0.beat) / (pair.1.frame - pair.0.frame)
                target.speed = max(target.speed, master / bpm)
            }
        }
        if state.braking { target.speed = max(target.speed, state.freeRate) }
        if state.recoveryActive && !heldLoop && !state.loopEnabled {
            target.loopStart = state.recoveryStart
            target.loopEnd = state.recoveryEnd
        }
        if let sequence = target.stutter, sequence.bounds.lowerBound != target.loopStart ||
            sequence.bounds.upperBound != target.loopEnd {
            target.stutter = nil
        }
        var targets = [target]
        if let stutterExit { targets.append(stutterExit) }
        if let retainedLoop { targets.append(retainedLoop) }
        if let resetAlignmentPosition {
            var alignment = target
            alignment.position = resetAlignmentPosition
            alignment.gridResetPreroll = true
            targets.append(alignment)
        }
        if let stripeExitPosition {
            var outgoing = target
            outgoing.position = stripeExitPosition
            targets.append(outgoing)
        }
        if let hotcueOutgoing { targets.append(hotcueOutgoing) }
        if let hotcueLoopOut { targets.append(PCMSourceTarget(position: hotcueLoopOut, speed: target.speed)) }
        if let alternateCuePosition {
            var alternate = target
            alternate.position = alternateCuePosition
            targets.append(alternate)
        }
        if case .play = self, let playRetry, let grid = state.grid {
            let elapsed = max(0, snapshot.masterBeat - playRetry.deadline)
            let frame = playRetry.sourceFrame + elapsed * grid.framesPerBeat
            if frame.isFinite, frame >= 0, frame < Double(frames) {
                target.position = frame
                target.continuingPosition = frame
                return [target]
            }
        }
        if case .play = self, [.ready, .paused, .ended].contains(state.phase), state.synced,
            snapshot.deckIDs.contains(where: { $0 != deck && snapshot[$0].phase == .playing && snapshot[$0].timing != nil }),
            let timing = state.timing
        {
            let low = state.loopEnabled ? max(0, state.loopStart) : 0
            let high = state.loopEnabled ? min(Double(frames), state.loopEnd) : Double(frames)
            let downbeat = Double(timing.downbeatOffset)
            let plan = tdj_synced_play_plan(
                timing.beat(atFrame: target.position) - downbeat, snapshot.barSyncReference(deck, forPlay: true))
            let frame = timing.frame(atBeat: plan.source_beat + downbeat)
            if frame.isFinite, frame >= low, frame < high, frame != target.position {
                var entry = target
                entry.position = frame
                entry.continuingPosition = frame
                targets.append(entry)
            }
        }
        if preservePending {
            var pending = target
            pending.stutter = nil
            pending.position = bounded(state.pendingJumpFrame)
            pending.gridResetPreroll = state.pendingGridReset == true && !state.touchActive
            if state.pendingJumpIsLoop {
                pending.gridResetPreroll = state.pendingLoopEnd == 0 && !state.touchActive
                pending.loopStart = state.pendingLoopEnd > 0 ? state.pendingJumpFrame : 0
                pending.loopEnd = state.pendingLoopEnd
                pending.reserveContinuing = state.fluxEnabled && state.pendingLoopEnd > 0
                if !state.loopEnabled && !state.touchActive {
                    pending.continuingPosition = state.sourceFrame
                }
                if let position = state.pendingLoopPosition {
                    pending.position = bounded(position)
                } else if proposedSynced, let timing = state.timing, pending.loopStart < pending.loopEnd,
                    let aligned = timing.nearestPhaseAlignedFrame(
                        to: pending.position, masterBeat: state.pendingJumpBeat,
                        within: pending.loopStart..<pending.loopEnd)
                {
                    pending.position = aligned
                }
            } else if state.touchActive {
                pending.stutter = state.pendingStutter
                pending.position = touchEntry(
                    start: state.pendingJumpFrame, end: state.pendingTouchEnd,
                    rate: state.pendingTouchRateValid ? state.pendingTouchRate : nil)
                if state.pendingTouchEnd > state.pendingJumpFrame {
                    pending.loopStart = state.pendingJumpFrame
                    pending.loopEnd = state.pendingTouchEnd
                } else {
                    pending.loopStart = state.loopEnabled ? state.loopStart : 0
                    pending.loopEnd = state.loopEnabled ? state.loopEnd : 0
                }
                if state.pendingTouchRateValid { pending.performanceRate = state.pendingTouchRate }
            }
            targets.append(pending)
        }
        if state.recoveryArmed && state.recoveryStart >= 0 {
            var replay = target
            replay.position = state.recoveryStart
            replay.loopStart = state.recoveryStart
            replay.loopEnd = state.recoveryEnd
            replay.performanceRate = 1
            replay.reserveContinuing = false
            targets.append(replay)
        }
        let mayChooseNativeTempo: Bool
        switch self {
        case .play, .cueRecall, .promoteHotcue, .ordinaryFreeze:
            mayChooseNativeTempo = !snapshot.clockRunning && state.synced
        default: mayChooseNativeTempo = cueContinuationPark != nil && !snapshot.clockRunning && state.synced
        }
        if mayChooseNativeTempo {
            for var native in targets {
                native.speed = 1
                targets.append(native)
            }
        }
        return targets.filter { target in
            target.speed.isFinite && target.speed > 0 && (!target.keylock || (0.125...8).contains(target.speed))
        }
    }
}
