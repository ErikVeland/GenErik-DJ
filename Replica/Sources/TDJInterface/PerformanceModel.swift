import Foundation
import QuartzCore
import TDJCore

struct FrozenWaveformScale {
    private let grid: BeatGrid
    private let regionBeats: Double
    var span: Double { 8 * regionBeats * grid.framesPerBeat }

    init?(grid: BeatGrid, span: Double) {
        let ticksPerBeat = 4096.0
        let interval = floor(Double(Float(span / grid.framesPerBeat / 8)) * ticksPerBeat)
        guard interval.isFinite, interval > 0 else { return nil }
        self.grid = grid
        regionBeats = interval / ticksPerBeat
    }

    func snappedFrame(near frame: Double) -> Double {
        grid.frame(atBeat: floor(grid.beat(atFrame: frame) / regionBeats + 0.5) * regionBeats)
    }
}

enum GridInspectionViewport {
    static let guideStart = 155.0 / 936
    static let guideEnd = 779.0 / 936

    struct Placement: Equatable {
        let center: Double
        let seconds: Double
    }

    static func fitted(from current: Double, grid: BeatGrid, priorSeconds: Double? = nil) -> Placement? {
        let origin = grid.frame(atBeat: Double(grid.downbeatOffset))
        let period = grid.framesPerBeat
        let currentBeat = (current - origin) / period
        let lastBar = floor(currentBeat / 4)
        let bar: Double
        if let priorSeconds {
            let previousGuideBeat = (currentBeat - priorSeconds * grid.sampleRate / (3 * period)).rounded(.towardZero)
            let nearestBar = floor(previousGuideBeat / 4 + 0.5)
            bar = min(lastBar, max(ceil(currentBeat / 4 - 1), nearestBar))
        } else {
            bar = lastBar
        }
        let span = 6 * period
        let center = origin + bar * 4 * period + (0.5 - guideStart) * span
        let seconds = span / grid.sampleRate
        guard center.isFinite, seconds.isFinite, seconds > 0 else { return nil }
        return .init(center: center, seconds: seconds)
    }

    static func start(current: Double?, playhead: Double?, timing: BeatTiming?, frameCount: Int64)
        -> (previous: Double, center: Double, zoomSeconds: Double?)
    {
        let previous = current.flatMap { $0.isFinite ? $0 : nil }
            ?? playhead.flatMap { $0.isFinite ? $0 : nil } ?? 0
        guard let timing, frameCount > 0,
            let beatOne = timing.nearestDownbeatFrame(to: previous, within: 0..<Double(frameCount))
        else { return (previous, previous, nil) }
        guard timing.adaptive == nil, let placement = fitted(from: previous, grid: timing.fixed) else {
            return (previous, beatOne, nil)
        }
        return (previous, placement.center, placement.seconds)
    }
}

enum GridInspectionSettlement {
    case waiting(BeatGrid)
    case moving(GridInspectionMotion)
}

struct GridInspectionMotion {
    static let duration = 0.15
    let from: GridInspectionViewport.Placement
    let to: GridInspectionViewport.Placement
    let start: Double

    func placement(at time: Double) -> GridInspectionViewport.Placement {
        let progress = (time - start) / Self.duration
        if progress >= 1 { return to }
        if progress <= 0 { return from }
        let density = (1 - progress) / from.seconds + progress / to.seconds
        return .init(center: from.center + progress * (to.center - from.center), seconds: 1 / density)
    }
}

extension ReplicaModel: PerformanceDisplayFrameClient {
    func setGridInspectionFrames(_ frames: PerformanceDisplayFrames?) {
        guard gridInspectionFrames !== frames else { return }
        gridInspectionFrames?.remove(self)
        for deck in DeckID.allCases {
            if case let .moving(motion) = gridInspectionSettlements[deck] {
                applyGridInspectionPlacement(motion.to, deck: deck)
                gridInspectionSettlements[deck] = nil
            }
        }
        gridInspectionFrames = frames
    }

    func refitGridInspection(_ grid: BeatGrid, deck: DeckID) {
        guard editing.contains(deck), let seconds = gridInspectionZoom[deck],
            let center = viewport[deck], seconds > 0, seconds.isFinite,
            let target = GridInspectionViewport.fitted(from: center, grid: grid, priorSeconds: seconds)
        else { return }
        if gridWaveformContacts[deck] != nil {
            gridInspectionSettlements[deck] = .waiting(grid)
            return
        }
        let current = GridInspectionViewport.Placement(center: center, seconds: seconds)
        guard let frames = gridInspectionFrames, current != target else {
            stopGridInspectionMotion(deck: deck)
            applyGridInspectionPlacement(target, deck: deck)
            return
        }
        gridInspectionSettlements[deck] = .moving(.init(from: current, to: target, start: CACurrentMediaTime()))
        frames.add(self)
    }

    func refitReleasedGridInspection(deck: DeckID) {
        guard case let .waiting(grid) = gridInspectionSettlements[deck] else { return }
        gridInspectionSettlements[deck] = nil
        refitGridInspection(grid, deck: deck)
    }

    func stopGridInspectionMotion(deck: DeckID) {
        if gridInspectionSettlements.removeValue(forKey: deck) != nil { releaseIdleGridInspectionFrames() }
    }

    func displayFrame(at time: Double) {
        for deck in DeckID.allCases {
            guard case let .moving(motion) = gridInspectionSettlements[deck] else { continue }
            guard editing.contains(deck), gridInspectionZoom[deck] != nil else {
                gridInspectionSettlements[deck] = nil
                continue
            }
            let placement = motion.placement(at: time)
            applyGridInspectionPlacement(placement, deck: deck)
            if placement == motion.to { gridInspectionSettlements[deck] = nil }
        }
        releaseIdleGridInspectionFrames()
    }

    private func applyGridInspectionPlacement(_ placement: GridInspectionViewport.Placement, deck: DeckID) {
        if viewport[deck] != placement.center { viewport[deck] = placement.center }
        if gridInspectionZoom[deck] != placement.seconds { gridInspectionZoom[deck] = placement.seconds }
    }

    private func releaseIdleGridInspectionFrames() {
        let moving = gridInspectionSettlements.values.contains {
            if case .moving = $0 { return true }
            return false
        }
        if !moving { gridInspectionFrames?.remove(self) }
    }
}

extension ReplicaModel {
    private static let localCueStaging = BackgroundFileWork(label: "org.generikdj.local-cue-staging")

    /// Publish the reviewed local cue update, then queue the ordinary performance save.
    func applyReviewedLocalCueEdits(
        _ proposal: ExternalLibrarySyncProposal, using adapter: ExternalLibraryLocalCueSync,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws {
        guard proposal.writes.contains(where: { $0.target == .local }) else { return }
        let core = playback.core
        let check: ExternalLibrarySyncCheck = {
            try WaveformWork.check(core)
            try checkWorkAllowed()
        }
        while true {
            try check()
            let generation = localCueInputGeneration
            let librarySource = libraryReadSource()
            let performanceSource = BackgroundOwnedValue(performance)
            let result = await Self.localCueStaging.run {
                librarySource.withValue { library in
                    performanceSource.withValue { performance in
                        Result {
                            try adapter.stage(proposal, library: library, performance: performance,
                                              checkWorkAllowed: check)
                        }
                    }
                }
            }
            try check()
            // Re-stage against the latest values if an edit arrived while the worker was busy.
            guard generation == localCueInputGeneration else { continue }
            performance = try result.get()
            savePerformance()
            return
        }
    }

    public func synchronizeGridCue(trackID: String, grid: BeatGrid) {
        guard let track = library.track(id: trackID), grid.anchorFrame >= 0,
            grid.anchorFrame < Double(track.analysis.frameCount)
        else { return }
        var updated = performance
        guard updated.synchronizeGridCue(trackID: trackID, frame: grid.anchorFrame) else { return }
        performance = updated
        savePerformance(warmingCuePositionsFor: trackID)
    }
    public func savePerformance() {
        savePerformance(warmingCuePositionsFor: nil)
    }
    func savePerformance(warmingCuePositionsFor trackID: String?) {
        for deck in DeckID.allCases where trackID == nil || loaded[deck] == trackID {
            warmCuePositions(deck: deck)
        }
        let url = store.root.appendingPathComponent("performance.json")
        performancePersistence.enqueue(
            performance, write: { try $0.save(to: url) }, reportError: { [weak self] in self?.status = $0 })
    }
    func warmCuePositions(deck: DeckID) {
        guard let trackID = loaded[deck] else { return }
        let cues = (performance.cues[trackID] ?? [:]).sorted { $0.key < $1.key }.prefix(8).map(\.value)
        playback.warmCuePositions(cues, deck: deck)
    }
    public func flushPerformanceWrites() async {
        savePerformance()
        saveEffects()
        await performancePersistence.flush()
        await effectsPersistence.flush()
    }
    public func perform(
        _ action: PerformanceAction, deck: DeckID, value: Double = 0, end: Double = 0, enabled: Bool = true,
        quantum: Double = 0, touchRate: Double? = nil, followsPosition: Bool = false, stutter: StutterSequence? = nil,
        freezeSubdivision: Double? = nil, retargetFreeze: Bool = false, s2MK2Scratch: Bool = false, scratchEncoderPosition: Int64? = nil,
        absoluteScratchRate: Bool = false, fixedRateSlice: Bool = false, restoresRetainedLoop: Bool = false
    ) {
        guard !preparingPlayback.contains(deck) else { return }
        if (action == .touch && enabled) || action == .jump || action == .loop {
            finishHotcuePad(deck: deck)
        }
        do {
            try playback.perform(
                action, deck: deck, value: value, end: end, enabled: enabled, quantum: quantum, touchRate: touchRate,
                followsPosition: followsPosition, stutter: stutter, freezeSubdivision: freezeSubdivision,
                retargetFreeze: retargetFreeze, s2MK2Scratch: s2MK2Scratch,
                scratchEncoderPosition: scratchEncoderPosition, absoluteScratchRate: absoluteScratchRate,
                fixedRateSlice: fixedRateSlice, restoresRetainedLoop: restoresRetainedLoop)
            controllerPausedJogs[deck] = nil
            if action == .touch || (action == .rate && controllerPitchBendCommandDeck != deck) {
                controllerPitchBendButtons[deck] = nil
            }
            if action == .touch {
                controllerCueContacts[deck] = nil
                relinquishControllerJogForTouch(deck)
            }
            if action != .touch || !enabled || (!followsPosition && waveformDragOwners[deck] == nil) || !hasPlaybackMonitor {
                refreshPlayback()
            }
        } catch { status = error.localizedDescription }
    }
    public func boundedFrame(_ frame: Double, deck: DeckID) -> Double {
        guard let track = track(deck), frame.isFinite else { return 0 }
        return min(Double(track.analysis.frameCount) - 1, max(0, frame))
    }
    public func snappedFrame(_ frame: Double, deck: DeckID) -> Double {
        guard let grid = timing(deck) else { return boundedFrame(frame, deck: deck) }
        return boundedFrame(grid.frame(atBeat: grid.beat(atFrame: frame).rounded()), deck: deck)
    }
    public func jump(_ frame: Double, deck: DeckID, quantized: Bool = true) {
        perform(.jump, deck: deck, value: boundedFrame(frame, deck: deck), end: quantized ? performance.quantize : 0)
        if !frozen.contains(deck) { previewing.remove(deck) }
    }
    public func returnToPlayhead(deck: DeckID) {
        guard !frozen.contains(deck), !editing.contains(deck) else { return }
        refreshPlayback()
        guard let state = playbackSnapshot?[deck] else { return }
        previewing.remove(deck)
        viewport[deck] = state.sourceFrame
    }
    public func setLoop(start: Double, end: Double, deck: DeckID, quantized: Bool = false) {
        guard let track = track(deck) else { return }
        let lower = max(0, min(start, end))
        let upper = min(Double(track.analysis.frameCount), max(start, end))
        guard upper - lower >= 1 else { return }
        if !quantized, !playback.hasPendingLoop(deck), let state = playbackSnapshot?[deck],
            state.loopEnabled, state.loopStart == lower,
            state.loopEnd == upper
        {
            return
        }
        perform(.loop, deck: deck, value: lower, end: upper, quantum: quantized ? performance.quantize : 0)
    }
    public func toggleLoop(deck: DeckID, quantized: Bool = true) {
        if playbackSnapshot?[deck].loopEnabled == true {
            perform(.loop, deck: deck, enabled: false)
        } else if let grid = timing(deck) {
            let frame = playbackSnapshot?[deck].sourceFrame ?? 0
            let start = quantized ? snappedFrame(frame, deck: deck) : boundedFrame(frame, deck: deck)
            setLoop(
                start: start, end: start + grid.span(beats: performance.loopBeats(for: deck), from: start), deck: deck)
        }
    }
    func releaseWaveformTouch(deck: DeckID, frozen: Bool) {
        if superSlicerRows[deck] != nil { superSlicerRows[deck] = nil }
        perform(.touch, deck: deck, value: frozen ? SourceControl.superSlicerReleaseValue : 0, enabled: false)
    }
    public func toggleFreeze(deck: DeckID) {
        toggleFreeze(deck: deck, fitWaveform: true)
    }
    private func toggleFreeze(deck: DeckID, fitWaveform: Bool) {
        let wasFrozen = frozen.contains(deck)
        releaseWaveformTouch(deck: deck, frozen: wasFrozen)
        frozenOnLoad.remove(deck)
        if wasFrozen {
            playback.exitFreezeDuringStoppedPreview(deck)
            slicerWaveformContacts[deck] = nil
            frozen.remove(deck)
            previewing.remove(deck)
        } else {
            if fitWaveform { fitManualFreezeWaveform(deck: deck) }
            frozen.insert(deck)
            previewing.insert(deck)
        }
    }
    private func fitManualFreezeWaveform(deck: DeckID) {
        guard !editing.contains(deck), !preparingTrack.contains(deck),
            let track = track(deck), track.adaptiveMap == nil, let grid = grid(deck),
            let load = loadIdentity(deck), let state = playback.core.snapshot()?[deck],
            state.phase != .empty, !state.loopEnabled, state.generation == playback.generations[deck]
        else { return }
        let rate = track.analysis.sampleRate
        let span = waveformZoomSeconds(deck: deck) * rate
        guard let scale = FrozenWaveformScale(grid: grid, span: span) else { return }
        var sourceFrame = state.sourceFrame
        if let cue = stoppedStripePlayheads[deck],
            commitStoppedStripePlayhead(
                deck, owner: cue.owner, generation: cue.generation, frame: cue.frame, beforeFreeze: true)
        {
            sourceFrame = cue.frame
        } else if let cue = playback.resumePendingFreezeCue(deck, generation: state.generation) {
            sourceFrame = cue
        }
        releasedStripePreviews.remove(deck)
        viewport[deck] = scale.snappedFrame(near: sourceFrame) + scale.span / 2
        setWaveformZoomSeconds(scale.span / rate, deck: deck, loadID: load)
    }
    func usesSuperSlicer(deck: DeckID, enabled: Bool) -> Bool {
        enabled && !frozenOnLoad.contains(deck)
    }
    public func superSlicerFamily(deck: DeckID) -> SuperSlicerFamily { superSlicerFamilies[deck] ?? .loopStutter }
    public func selectSuperSlicerFamily(_ family: SuperSlicerFamily, deck: DeckID) {
        let wasFrozenOnLoad = frozenOnLoad.remove(deck) != nil
        if wasFrozenOnLoad || superSlicerFamily(deck: deck) != family {
            releaseWaveformTouch(deck: deck, frozen: frozen.contains(deck))
            superSlicerFamilies[deck] = family
        }
        if !frozen.contains(deck) { toggleFreeze(deck: deck, fitWaveform: false) }
    }
    public func toggleGridEditing(deck: DeckID) {
        releaseWaveformTouch(deck: deck, frozen: frozen.contains(deck))
        if editing.contains(deck) {
            stopGridInspectionMotion(deck: deck)
            gridGestureDraft[deck] = nil
            editing.remove(deck)
            gridInspectionZoom[deck] = nil
            let previous = gridViewportBeforeInspection.removeValue(forKey: deck)
            if let previous, frozen.contains(deck) || previewing.contains(deck) {
                viewport[deck] = previous
            } else if let state = waveformPlayback(deck), state.phase != .empty {
                viewport[deck] = state.sourceFrame
            }
        } else {
            let inspection = GridInspectionViewport.start(
                current: viewport[deck], playhead: waveformPlayback(deck)?.sourceFrame, timing: timing(deck),
                frameCount: track(deck)?.analysis.frameCount ?? 0)
            gridViewportBeforeInspection[deck] = inspection.previous
            gridInspectionZoom[deck] = inspection.zoomSeconds
            editing.insert(deck)
            viewport[deck] = inspection.center
            if track(deck)?.nativeLibraryOnly == true {
                scheduleMagneticGridPreparation(deck: deck, waitForNativeGridEditing: true)
            }
        }
    }

    func centerGridInspection(on frame: Double, deck: DeckID) {
        guard editing.contains(deck), frame.isFinite else { return }
        if gridViewportBeforeInspection[deck] == nil {
            gridViewportBeforeInspection[deck] = viewport[deck] ?? 0
        }
        viewport[deck] = frame
    }

    func usesHeldStoredLoopPad(deck: DeckID, phase: PlaybackPhase, braking: Bool) -> Bool {
        guard phase != .empty, !braking else { return false }
        return phase != .queued || hotcuePreviewContacts[deck] != nil
    }

    func takeSlicerWaveformContact(_ owner: ObjectIdentifier, deck: DeckID, ordinaryFreeze: Bool = false) {
        slicerWaveformContacts[deck] = .init(owner: owner, ordinaryFreeze: ordinaryFreeze)
        if let contact = hotcuePreviewContacts[deck], contact.slicingLoopEnd != nil {
            hotcuePreviewContacts[deck] = nil
            if contact.generation == playback.generations[deck] { playback.cancelHotcuePreparation(deck: deck) }
        }
    }

    func pressHotcuePad(slot: Int, deck: DeckID) {
        guard (0..<8).contains(slot), !preparingTrack.contains(deck), !preparingPlayback.contains(deck),
            !editing.contains(deck), let track = track(deck), let cue = performance.cues[track.id]?[slot],
            let state = playback.core.snapshot()?[deck], state.generation == playback.generations[deck]
        else { return }
        let heldSlicer = cue.loopEnd != nil && frozen.contains(deck) && slicerWaveformContacts[deck] != nil
        let waveformWasPlaying = state.touchActive ? state.touchWasPlaying : state.phase == .playing
        let replacesSlice = heldSlicer && !waveformWasPlaying
        let exitsFreeze = replacesSlice && !state.loopEnabled && slicerWaveformContacts[deck]?.ordinaryFreeze == true
        let takesQueuedFreeze = exitsFreeze && state.ordinaryFreezeActive
        let otherTouch = state.touchActive && hotcuePreviewContacts[deck] == nil
        if cue.loopEnd != nil,
            (otherTouch && !heldSlicer) || state.loopRolling
                || (!takesQueuedFreeze && !usesHeldStoredLoopPad(deck: deck, phase: state.phase, braking: state.braking))
        {
            self.cue(slot: slot, deck: deck)
            return
        }
        let replaced = finishHotcuePad(deck: deck)
        if !replaced && ((state.phase == .queued && !takesQueuedFreeze)
            || (state.phase == .playing && state.touchActive && !heldSlicer)) {
            self.cue(slot: slot, deck: deck)
            return
        }
        guard !state.braking, !state.loopRolling, !state.touchActive || replaced || heldSlicer else { return }
        let cueFrame = boundedFrame(cue.frame, deck: deck)
        do {
            if !replaced && state.phase == .playing && !replacesSlice {
                try playback.jumpToPlayingHotcue(cueFrame, deck: deck)
                controllerPausedJogs[deck] = nil
            } else {
                cancelCloudSyncForPlayback()
                let quantum = exitsFreeze ? 0 : performance.quantize
                let slicingLoopEnd = frozen.contains(deck) && !exitsFreeze ? cue.loopEnd : nil
                let freezeWaveform = exitsFreeze ? slicerWaveformContacts[deck]?.owner : nil
                try playback.recallCue(
                    .init(frame: cueFrame, loopEnd: slicingLoopEnd), deck: deck, quantum: quantum, preview: true)
                if replacesSlice {
                    slicerWaveformContacts[deck] = nil
                    superSlicerRows[deck] = nil
                }
                if exitsFreeze {
                    frozenOnLoad.remove(deck)
                    frozen.remove(deck)
                }
                let loop = state.loopEnabled && slicingLoopEnd == nil ? state.loopStart..<state.loopEnd : nil
                hotcuePreviewContacts[deck] = .init(
                    slot: slot, generation: state.generation, frame: cueFrame, quantum: quantum, loop: loop,
                    slicingLoopEnd: slicingLoopEnd, freezeWaveform: freezeWaveform)
            }
            if !frozen.contains(deck) { previewing.remove(deck) }
            refreshPlayback()
        } catch { status = error.localizedDescription }
    }

    func updatePadPreviewDrag(_ owner: ObjectIdentifier, deck: DeckID, lifted: Bool, cancelled: Bool = false) {
        guard var contact = hotcuePreviewContacts[deck], contact.freezeWaveform == owner,
            contact.generation == playback.generations[deck] else { return }
        if lifted {
            if cancelled && contact.freezeDrag == .releasedPad {
                finishHotcuePad(deck: deck)
                return
            }
            contact.freezeWaveform = nil
            contact.freezeDrag = nil
            hotcuePreviewContacts[deck] = contact
        }
        do {
            try playback.updateHeldPadPreviewDrag(deck: deck, generation: contact.generation, lifted: lifted)
            if !lifted { hotcuePreviewContacts[deck]?.freezeDrag = .holdingPad }
        } catch { status = error.localizedDescription }
    }

    @discardableResult func finishHotcuePad(
        slot: Int? = nil, deck: DeckID, continuePlaying: Bool = false, cancelled: Bool = false
    ) -> Bool {
        guard var contact = hotcuePreviewContacts[deck], slot == nil || contact.slot == slot else { return false }
        if slot != nil && !continuePlaying && !cancelled && contact.freezeDrag != nil,
            playback.generations[deck] == contact.generation {
            // TDJ1 keeps the preview under the waveform finger once the drag starts.
            hotcuePreviewContacts[deck]?.freezeDrag = .releasedPad
            return true
        }
        hotcuePreviewContacts[deck] = nil
        guard playback.generations[deck] == contact.generation else { return false }
        func park() throws {
            if let loopEnd = contact.slicingLoopEnd {
                try playback.parkSlicingHotcue(deck: deck, generation: contact.generation, cue: contact.frame, loopEnd: loopEnd)
            } else {
                try playback.finishCueContact(
                    deck: deck, generation: contact.generation, cue: contact.frame, continuePlaying: false, previewOnly: true)
            }
        }
        do {
            if continuePlaying {
                guard !contact.promoted else { return false }
                try playback.promoteHotcue(
                    deck: deck, generation: contact.generation, cue: contact.frame, quantum: contact.quantum,
                    loopEnd: contact.slicingLoopEnd)
                if contact.loop != nil || contact.slicingLoopEnd != nil {
                    contact.promoted = true
                    hotcuePreviewContacts[deck] = contact
                }
            } else if contact.promoted {
                guard slot != nil else { return false }
                if let end = contact.slicingLoopEnd {
                    // A lift before onset keeps the queued source and deadline.
                    if let snapshot = playback.core.snapshot(), snapshot[deck].phase == .playing,
                        snapshot.outputFrame > snapshot[deck].lastStartOutputFrame
                    {
                        try playback.releasePromotedHotcue(
                            deck: deck, generation: contact.generation, loop: contact.frame..<end, keepLoop: true)
                    }
                } else if let loop = contact.loop {
                    try playback.releasePromotedHotcue(deck: deck, generation: contact.generation, loop: loop)
                }
            } else {
                try park()
            }
        } catch {
            if continuePlaying { try? park() }
            status = error.localizedDescription
        }
        refreshPlayback()
        return true
    }

    struct MemoryMarkList {
        let trackID: String
        let generation: UInt64
        let sourceSampleRate: Double
        let marks: [PerformanceCue]
    }

    func memoryMarksForRecall(deck: DeckID) -> MemoryMarkList? {
        guard pendingNativeSelection[deck] == nil, let track = track(deck),
            let generation = playback.generations[deck],
            let marks = performance.memoryMarksByTrack?[track.id], !marks.isEmpty
        else { return nil }
        return .init(trackID: track.id, generation: generation, sourceSampleRate: track.analysis.sampleRate, marks: marks)
    }

    @discardableResult func recallMemoryMark(_ selection: MemoryMarkList, index: Int, deck: DeckID) -> Bool {
        guard !preparingTrack.contains(deck), !preparingPlayback.contains(deck), !editing.contains(deck),
            !frozen.contains(deck), pendingNativeSelection[deck] == nil, hotcuePreviewContacts[deck] == nil,
            let track = track(deck), track.id == selection.trackID,
            let state = playback.core.snapshot()?[deck], state.generation == selection.generation,
            state.generation == playback.generations[deck], state.phase != .empty, state.phase != .queued,
            !state.touchActive, !state.braking, !state.loopRolling,
            let current = performance.memoryMarksByTrack?[track.id],
            selection.marks.indices.contains(index), current.indices.contains(index),
            current[index] == selection.marks[index]
        else { return false }
        let mark = current[index]
        guard mark.category != .grid, mark.fits(before: Double(track.analysis.frameCount)),
            mark.loopEnd.map({ $0 - mark.frame >= 1 }) ?? true
        else { return false }
        do {
            try playback.parkMemoryMark(mark, deck: deck, generation: selection.generation)
            previewing.remove(deck)
            refreshPlayback()
            return true
        } catch {
            status = error.localizedDescription
            return false
        }
    }

    public func cue(slot: Int, deck: DeckID, delete: Bool = false, quantized: Bool = true) {
        guard (0..<8).contains(slot), let track = track(deck), let state = playbackSnapshot?[deck] else { return }
        if delete {
            performance.cues[track.id]?[slot] = nil
            savePerformance()
            return
        }
        if let cue = performance.cues[track.id]?[slot] {
            if state.phase != .queued && (state.phase != .playing || cue.loopEnd != nil) {
                do {
                    try playback.recallCue(cue, deck: deck, quantum: quantized ? performance.quantize : 0)
                    if cue.loopEnd == nil && !frozen.contains(deck) { previewing.remove(deck) }
                    refreshPlayback()
                } catch { status = error.localizedDescription }
            } else if let end = cue.loopEnd {
                setLoop(start: cue.frame, end: end, deck: deck, quantized: quantized)
            } else {
                jump(cue.frame, deck: deck, quantized: quantized)
            }
        } else {
            let position = quantized ? snappedFrame(state.sourceFrame, deck: deck) : boundedFrame(state.sourceFrame, deck: deck)
            let frame = state.loopEnabled ? state.loopStart : position
            performance.cues[track.id, default: [:]][slot] = .init(
                frame: frame, loopEnd: state.loopEnabled ? state.loopEnd : nil)
            savePerformance()
        }
    }
    @discardableResult public func filterTouch(x: Double, y: Double, deck: DeckID, updateX: Bool = true) -> Bool {
        guard (!updateX || x.isFinite), y.isFinite else { return false }
        let cutoff = updateX ? min(1, max(-1, x * 2 - 1)) : nil
        let resonance = min(1, max(0, 1 - y))
        do {
            try playback.setFilter(deck: deck, x: cutoff, y: resonance, enabled: true)
            rememberFilterResonance(resonance, deck: deck)
            refreshPlayback()
            return true
        } catch {
            status = error.localizedDescription
            return false
        }
    }
    @discardableResult public func releaseFilter(deck: DeckID, cancelled: Bool = false) -> Bool {
        var submitted = true
        if cancelled || !filterLocked.contains(deck) {
            submitted = submitMixer(.filterEnabled, value: 0, deck: deck)
            if submitted { refreshPlayback() }
        }
        persistMixerPreferences()
        return submitted
    }
}
