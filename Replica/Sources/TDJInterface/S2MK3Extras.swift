import Foundation
import TDJCore

extension DeckPlaybackSnapshot {
    var permitsS4GridWrite: Bool {
        phase != .empty && phase != .queued && !touchActive && !loopRolling
    }
}

enum S4GridPadEdit {
    case numbered(Int)
    case tempoFactor(Float)
    case reset
}

struct S2GridContact {
    let identifier = UUID()
    let generation: UInt64
    var original: BeatGrid
    var preview: BeatGrid
    let anchor: Bool
    var usesS4Platter = false
    var s4PadEdits: [S4GridPadEdit] = []
    private(set) var s4PhaseTicks = 0.0
    private(set) var pendingS4PhaseTicks: Double?

    mutating func move(ticks: Int, s4PlatterHeld: Bool? = nil) throws {
        let offset: Double
        if let s4PlatterHeld {
            let clockRate = FixedGridOriginEdit.clockRate
            let seconds = Double(Float(ticks) / 200 / (s4PlatterHeld ? 7.5 : 15))
            let next = ((s4PhaseTicks / clockRate + seconds) * clockRate).rounded(.towardZero)
            offset = (next - s4PhaseTicks) / clockRate * preview.sampleRate
            s4PhaseTicks = next
        } else {
            offset = Double(ticks) * preview.framesPerBeat / 600
        }
        try preview.shiftWaveform(bySourceFrames: -offset)
    }

    func s4GridForWrite(periodic: Bool) -> BeatGrid? {
        guard pendingS4PhaseTicks == nil, !periodic || abs(s4PhaseTicks) > 100_000 else { return nil }
        var grid = FixedGridOriginEdit.phaseDrag(ticks: s4PhaseTicks).applying(to: original)
        try? grid.selectDownbeat(periodic ? original.downbeatOffset : preview.downbeatOffset)
        return grid == original ? nil : grid
    }

    mutating func beginS4GridWrite() {
        pendingS4PhaseTicks = s4PhaseTicks
        s4PhaseTicks = 0
    }

    mutating func restoreS4GridWrite() {
        s4PhaseTicks += pendingS4PhaseTicks ?? 0
        pendingS4PhaseTicks = nil
    }

    mutating func acceptS4GridWrite(_ grid: BeatGrid) {
        pendingS4PhaseTicks = nil
        rebaseS4Grid(on: grid)
    }

    mutating func rebaseS4Grid(on grid: BeatGrid) {
        let downbeat = preview.downbeatOffset == original.downbeatOffset ? grid.downbeatOffset : preview.downbeatOffset
        original = grid
        preview = grid
        try? preview.selectDownbeat(downbeat)
        try? preview.shiftWaveform(bySourceFrames: -s4PhaseTicks / FixedGridOriginEdit.clockRate * grid.sampleRate)
    }
}

extension ReplicaModel {
    func beginS2Grid(deck: DeckID, anchor: Bool, s4: Bool = false) {
        if !anchor, !arrangementPlaybackActive, !preparingTrack.contains(deck),
            let state = playbackSnapshot?[deck], state.timing != nil
        {
            do {
                try playback.setGridMetronome(offset: 0, deck: deck, generation: state.generation)
                s2MetronomeGenerations[deck] = state.generation
            } catch { status = error.localizedDescription }
        }
        if !anchor, !s4, playbackSnapshot?[deck].phase.active == true { return }
        let snapshot = s4 ? playback.core.snapshot() : playbackSnapshot
        guard s4 || !arrangementPlaybackActive, let state = snapshot?[deck],
            !preparingPlayback.contains(deck), !editing.contains(deck),
            let preparation = gridPreparation(deck)
        else {
            status = "Pause the deck and unlock its grid before editing."
            return
        }
        let s4Fixed = s4 && state.adaptiveMap == nil
            && (preparation.adaptiveMap == nil || preparation.gridMode == .fixed)
        let stopped = !arrangementPlaybackActive && !state.phase.active && !state.touchActive && !state.loopEnabled
        guard s4Fixed ? state.permitsS4GridWrite && playback.generations[deck] == state.generation
                      : stopped && !preparation.gridLocked,
            let grid = s4Fixed ? state.grid : preparation.grid
        else {
            status = "Pause the deck and unlock its grid before editing."
            return
        }
        var draft = grid
        if anchor, let timing = timing(deck) {
            let beat = timing.beat(atFrame: state.sourceFrame).rounded()
            guard beat.isFinite else { return }
            let offset = state.sourceFrame - timing.frame(atBeat: beat)
            guard (try? draft.shiftWaveform(bySourceFrames: -offset)) != nil else { return }
            let index = Int(beat.truncatingRemainder(dividingBy: 4))
            guard (try? draft.selectDownbeat((index + 4) % 4)) != nil else { return }
        }
        s2Grids[deck] = .init(
            generation: state.generation, original: grid, preview: draft, anchor: anchor, usesS4Platter: s4Fixed)
        editing.insert(deck)
        gridDraft[deck] = draft
    }

    func moveS2Grid(deck: DeckID, ticks: Int, s4PlatterHeld: Bool? = nil) {
        guard var contact = s2Grids[deck], !contact.anchor,
            playbackSnapshot?[deck].generation == contact.generation,
            s4PlatterHeld == nil || gridPreparation(deck)?.gridLocked == false
        else { return }
        guard (try? contact.move(ticks: ticks, s4PlatterHeld: s4PlatterHeld)) != nil else { return }
        s2Grids[deck] = contact
        gridDraft[deck] = contact.preview
        if let generation = s2MetronomeGenerations[deck] {
            try? playback.setGridMetronome(
                offset: contact.preview.anchorFrame - contact.original.anchorFrame, deck: deck,
                generation: generation)
        }
    }

    func selectS2GridDownbeat(deck: DeckID, beat: Int) {
        guard var contact = s2Grids[deck], !contact.anchor,
            playbackSnapshot?[deck].generation == contact.generation,
            (try? contact.preview.selectDownbeat(beat)) != nil
        else { return }
        s2Grids[deck] = contact
        gridDraft[deck] = contact.preview
    }

    func selectS4GridBeat(deck: DeckID, beat: Int) {
        guard let contact = s2Grids[deck], gridPreparation(deck)?.gridLocked == false else { return }
        guard contact.usesS4Platter else {
            selectS2GridDownbeat(deck: deck, beat: beat)
            return
        }
        guard (1...3).contains(beat) else { return }
        queueS4GridPadEdit(.numbered(beat), contact: contact, deck: deck)
    }

    func scaleS4GridTempo(deck: DeckID, factor: Float) {
        guard let contact = s2Grids[deck], contact.usesS4Platter, gridPreparation(deck)?.gridLocked == false else { return }
        queueS4GridPadEdit(.tempoFactor(factor), contact: contact, deck: deck)
    }

    func resetS4Grid(deck: DeckID) {
        guard let contact = s2Grids[deck], contact.usesS4Platter, gridPreparation(deck)?.gridLocked == false else { return }
        queueS4GridPadEdit(.reset, contact: contact, deck: deck)
    }

    private func queueS4GridPadEdit(_ edit: S4GridPadEdit, contact: S2GridContact, deck: DeckID) {
        var contact = contact
        contact.s4PadEdits.append(edit)
        s2Grids[deck] = contact
        settleS4GridWrites()
    }

    func endS2Grid(deck: DeckID, save: Bool, s4: Bool = false) {
        if let generation = s2MetronomeGenerations.removeValue(forKey: deck) {
            try? playback.setGridMetronome(offset: nil, deck: deck, generation: generation)
        }
        guard let contact = s2Grids.removeValue(forKey: deck) else { return }
        editing.remove(deck)
        if gridDraft[deck] == contact.preview { gridDraft[deck] = nil }
        guard save, let state = playbackSnapshot?[deck], state.generation == contact.generation else { return }
        if s4, contact.usesS4Platter {
            guard !contact.s4PadEdits.isEmpty || contact.pendingS4PhaseTicks != nil
                || contact.s4GridForWrite(periodic: false) != nil
            else { return }
            s4ClosedGrids[deck, default: []].append(contact)
            settleS4GridWrites()
        } else if contact.preview != contact.original, !state.phase.active,
            gridPreparation(deck)?.grid == contact.original
        {
            saveGrid(contact.preview, deck: deck, edit: .phase)
        }
    }

    func pollS4GridWrite(_ deck: DeckID) {
        guard s4ClosedGrids[deck] == nil,
              var contact = s2Grids[deck], contact.usesS4Platter, contact.s4PadEdits.isEmpty,
              !playback.gridCommandPending(for: [deck]),
              let state = playback.core.snapshot()?[deck], canWriteS4Grid(contact, deck: deck, state: state)
        else { return }
        contact.restoreS4GridWrite()
        guard let grid = contact.s4GridForWrite(periodic: true) else {
            s2Grids[deck] = contact
            return
        }
        contact.beginS4GridWrite()
        s2Grids[deck] = contact
        let identifier = contact.identifier
        saveGrid(grid, deck: deck, edit: .phase, fixedGridCommitted: { [weak self] in
            self?.acceptS4PeriodicGridWrite(grid, deck: deck, identifier: identifier)
        })
    }

    private func acceptS4PeriodicGridWrite(_ grid: BeatGrid, deck: DeckID, identifier: UUID) {
        if var contact = s2Grids[deck], contact.identifier == identifier {
            contact.acceptS4GridWrite(grid)
            showS4GridContact(contact, deck: deck)
        } else if var queue = s4ClosedGrids[deck], let index = queue.firstIndex(where: { $0.identifier == identifier })
        {
            let prior = queue[index].original
            let generation = queue[index].generation
            queue[index].acceptS4GridWrite(grid)
            s4ClosedGrids[deck] = queue
            rebaseS4GridContacts(from: prior, to: grid, deck: deck, generation: generation)
        }
    }

    func settleS4GridWrites() {
        for deck in Array(s4ClosedGrids.keys) {
            guard !playback.gridCommandPending(for: [deck]), var queue = s4ClosedGrids[deck],
                let state = playback.core.snapshot()?[deck]
            else { continue }
            if state.generation == queue[0].generation, playback.generations[deck] == state.generation,
                !state.permitsS4GridWrite
            {
                continue
            }
            var contact = queue.removeFirst()
            s4ClosedGrids[deck] = queue.isEmpty ? nil : queue
            guard canWriteS4Grid(contact, deck: deck, state: state, finishingPlatterEdit: true) else { continue }
            contact.restoreS4GridWrite()
            if !contact.s4PadEdits.isEmpty, gridPreparation(deck)?.gridLocked == false {
                let edit = contact.s4PadEdits.removeFirst()
                queue.insert(contact, at: 0)
                s4ClosedGrids[deck] = queue
                writeS4GridPadEdit(edit, contact: contact, deck: deck)
                continue
            }
            guard let grid = contact.s4GridForWrite(periodic: false) else { continue }
            writeS4Grid(grid, contact: contact, deck: deck, finishingPlatterEdit: true)
        }

        for deck in Array(s2Grids.keys) {
            guard s4ClosedGrids[deck] == nil, var contact = s2Grids[deck], !contact.s4PadEdits.isEmpty,
                !playback.gridCommandPending(for: [deck]), let state = playback.core.snapshot()?[deck],
                canWriteS4Grid(contact, deck: deck, state: state)
            else { continue }
            contact.restoreS4GridWrite()
            let edit = contact.s4PadEdits.removeFirst()
            s2Grids[deck] = contact
            writeS4GridPadEdit(edit, contact: contact, deck: deck)
        }
    }

    private func canWriteS4Grid(
        _ contact: S2GridContact, deck: DeckID, state: DeckPlaybackSnapshot, finishingPlatterEdit: Bool = false
    ) -> Bool {
        guard state.generation == contact.generation, state.permitsS4GridWrite,
            state.adaptiveMap == nil, state.grid == contact.original, !preparingPlayback.contains(deck),
            playback.generations[deck] == contact.generation,
            let preparation = gridPreparation(deck), finishingPlatterEdit || !preparation.gridLocked
        else { return false }
        return preparation.adaptiveMap == nil || preparation.gridMode == .fixed
    }

    private func writeS4GridPadEdit(_ pad: S4GridPadEdit, contact: S2GridContact, deck: DeckID) {
        var grid = contact.original
        let edit: BeatGridEdit
        switch pad {
        case .numbered(let beat):
            grid = FixedGridOriginEdit.numbered(beat, outputRate: playback.core.sampleRate).applying(to: grid)
            edit = .phase
        case .tempoFactor(let factor):
            let bpm = Float(grid.bpm) * factor
            guard bpm > 40, bpm < 250, (try? grid.setBPM(Double(bpm))) != nil else { return }
            edit = .tempoFit
        case .reset:
            guard let track = track(deck), let baseline = gridResetBaseline(for: track) else { return }
            grid = baseline
            edit = grid.bpm == contact.original.bpm ? .phase : .tempoFit
        }
        if grid != contact.original {
            writeS4Grid(grid, contact: contact, deck: deck, edit: edit)
        }
    }

    private func writeS4Grid(
        _ grid: BeatGrid, contact: S2GridContact, deck: DeckID, edit: BeatGridEdit = .phase, finishingPlatterEdit: Bool = false
    ) {
        saveGrid(grid, deck: deck, edit: edit, finishingS4PlatterEdit: finishingPlatterEdit) { [weak self] in
            self?.rebaseS4GridContacts(from: contact.original, to: grid, deck: deck, generation: contact.generation)
        }
    }

    private func rebaseS4GridContacts(from prior: BeatGrid, to grid: BeatGrid, deck: DeckID, generation: UInt64) {
        if var queue = s4ClosedGrids[deck] {
            for index in queue.indices where queue[index].generation == generation && queue[index].original == prior {
                queue[index].rebaseS4Grid(on: grid)
            }
            s4ClosedGrids[deck] = queue
        }
        if var contact = s2Grids[deck], contact.usesS4Platter, contact.generation == generation, contact.original == prior {
            contact.rebaseS4Grid(on: grid)
            showS4GridContact(contact, deck: deck)
        }
    }

    private func showS4GridContact(_ contact: S2GridContact, deck: DeckID) {
        s2Grids[deck] = contact
        gridDraft[deck] = contact.preview
        if s2MetronomeGenerations[deck] == contact.generation {
            try? playback.setGridMetronome(
                offset: contact.preview.anchorFrame - contact.original.anchorFrame, deck: deck, generation: contact.generation)
        }
    }
}

#if os(iOS)
    import AVFoundation

    extension ReplicaModel {
        func queueS2Browser(_ command: S2BrowserCommand) {
            if !browserVisible { showLibrary(fullyExpanded: true) }
            guard s2BrowserCommands.count < 32 else { return }
            s2BrowserCommands.append(command)
            s2BrowserRevision &+= 1
        }

        func pressS2Sample(slot: Int, shifted: Bool) {
            do {
                if let generation = s2SampleSlots[slot] {
                    let playing = playback.core.playingPads & (1 << slot) != 0
                    if shifted && !playing {
                        _ = try playback.installPad(nil, slot: slot)
                        s2SampleSlots[slot] = nil
                    } else {
                        if !shifted {
                            cancelNativeMusicAnalysis()
                        }
                        try playback.triggerPad(slot, generation: generation, enabled: !shifted)
                    }
                } else if !shifted {
                    queueS2Browser(.sample(slot))
                }
            } catch { status = error.localizedDescription }
        }

        private var s2MayPrepareSample: Bool {
            !isRecording && !recordingFinishing && !arrangementPlaybackActive && !playback.s2MicrophoneActive
                && !playback.s3ExtEnabled && playback.core.previewGeneration == 0 && playback.core.playingPads == 0
                && !playback.core.loopRecorderState.isActive
                && DeckID.allCases.allSatisfy { !controlDisplay[$0].phase.active && !preparingPlayback.contains($0) }
        }

        func loadS2Sample(_ entry: LibraryBrowserEntry, slot: Int) {
            guard s2SampleLoad == nil, s2SampleSlots[slot] == nil, entry.canLoad else { return }
            guard s2MayPrepareSample else {
                status = "Pause both decks before loading a sample."
                return
            }
            s2SampleLoad = Task { [weak self] in
                guard let self else { return }
                defer { s2SampleLoad = nil }
                do {
                    let url: URL
                    if let item = entry.nativeItem, item.isOnDevice,
                        let source = try await musicLibraryProvider.playbackSource(item)
                    {
                        url = source.url
                    } else if let track = entry.track, track.nativeLibraryOnly != true {
                        url = store.mediaDirectory.appendingPathComponent(track.mediaFilename)
                    } else {
                        throw MusicLibraryError.missingAudio
                    }
                    try Task.checkCancellation()
                    guard s2MayPrepareSample else { return }
                    let worker = Task.detached(priority: .utility) { try await PCMAsset.preparePadClip(url: url) }
                    let asset = try await withTaskCancellationHandler {
                        try await worker.value
                    } onCancel: {
                        worker.cancel()
                    }
                    try Task.checkCancellation()
                    guard s2MayPrepareSample, s2Connection?.isReceiving == true || s3Connection?.isReceiving == true
                        || s4MK3Bridge?.isReceiving == true || s4MK1Bridge?.isReceiving == true
                        || beatpadConnection?.isConnected == true
                    else { return }
                    s2SampleSlots[slot] = try playback.installPad(asset, slot: slot)
                } catch is CancellationError {
                } catch { status = error.localizedDescription }
            }
        }

        func maintainS2Extras() {
            if s2SampleLoad != nil && !s2MayPrepareSample { s2SampleLoad?.cancel() }
        }

        func selectS2FX(_ choice: S2MixerFX, deck: DeckID, enabled: Bool) {
            let previous = s2FX[deck] ?? .filter
            guard choice != previous else { return }
            if let kind = choice.effect {
                let slot =
                    s2FXSlots[deck].flatMap { slot in
                        effects[deck]?[slot]?.locked != true && effects[deck]?[slot]?.kind == previous.effect?.rawValue
                            ? slot : nil
                    } ?? (0..<3).first { effects[deck]?[$0]?.enabled != true && effects[deck]?[$0]?.locked != true }
                guard let slot else {
                    status = "Free an effect slot on deck \(deck.rawValue.uppercased())."
                    return
                }
                var effect = EffectControl()
                effect.kind = kind.rawValue
                guard setEffect(effect, slot: slot, deck: deck) else { return }
                selectedEffectSlots[deck] = slot
                s2FXSlots[deck] = slot
            } else if let slot = s2FXSlots[deck], var effect = effects[deck]?[slot],
                effect.kind == previous.effect?.rawValue, !effect.locked
            {
                effect.enabled = false
                guard setEffect(effect, slot: slot, deck: deck) else { return }
            }
            s2FX[deck] = choice
            if let amount = s2FXAmount[deck] { applyS2FXAmount(amount, deck: deck, enabled: enabled) }
        }

        func applyS2FXAmount(_ value: Double, deck: DeckID, enabled: Bool) {
            s2FXAmount[deck] = value
            let position = enabled ? value * 2 - 1 : 0
            let wet = abs(position) > 0.025 ? abs(position) : 0
            _ = submitMixer(.filterX, value: position, deck: deck)
            if playbackSnapshot?[deck].mixer.filterEnabled != (wet > 0) {
                _ = submitMixer(.filterEnabled, value: wet > 0 ? 1 : 0, deck: deck)
            }
            guard let slot = s2FXSlots[deck], let kind = s2FX[deck]?.effect, var effect = effects[deck]?[slot],
                !effect.locked, effect.kind == kind.rawValue
            else { return }
            effect.y = wet
            effect.enabled = wet > 0
            setEffect(effect, slot: slot, deck: deck)
        }

        func setNativeTraktorRoll(deck: DeckID, held: Bool, quantized: Bool, beats: Double? = nil) {
            if !held {
                guard let generation = s2RollGenerations.removeValue(forKey: deck),
                    playback.generations[deck] == generation
                else { return }
                perform(.loopRoll, deck: deck, enabled: false)
                return
            }
            guard !arrangementPlaybackActive, !preparingTrack.contains(deck),
                let state = playbackSnapshot?[deck], state.phase == .playing, !state.loopEnabled,
                let timing = state.timing, let asset = playback.core.asset(generation: state.generation)
            else { return }
            let position = state.sourceFrame
            let start = quantized ? max(0, timing.frame(atBeat: floor(timing.beat(atFrame: position)))) : position
            let end = min(
                Double(asset.frames), start + timing.span(beats: beats ?? performance.loopBeats(for: deck), from: start)
            )
            guard end - start >= 1 else { return }
            s2RollGenerations[deck] = state.generation
            perform(.loopRoll, deck: deck, value: start, end: end)
        }

        func toggleS2Mic() {
            if playback.s2MicEnabled {
                try? playback.setS2MicEnabled(false)
                return
            }
            guard automaticOutputDevice == "S2 Mk3" else {
                status = "Connect the S2 Mk3 audio output before using MIC."
                return
            }
            guard s2MicRequest == nil, playback.canOpenS2Mic else {
                status = "Pause both decks before opening the S2 Mk3 microphone."
                return
            }
            s2MicRequest = Task { [weak self] in
                guard let self else { return }
                defer { s2MicRequest = nil }
                let permission = AVAudioApplication.shared.recordPermission
                let granted: Bool
                switch permission {
                case .granted: granted = true
                case .undetermined: granted = await AVAudioApplication.requestRecordPermission()
                default: granted = false
                }
                guard !Task.isCancelled, s2Connection?.isReceiving == true else { return }
                guard granted else {
                    status = "Allow microphone access to use the S2 Mk3 MIC button."
                    return
                }
                cancelNativeMusicAnalysis()
                do { try playback.setS2MicEnabled(true) } catch { status = error.localizedDescription }
            }
        }

        func releaseS2Extras() {
            s2SampleLoad?.cancel()
            s2MicRequest?.cancel()
            try? playback.setS2MicEnabled(false)
            for (slot, generation) in s2SampleSlots {
                try? playback.triggerPad(slot, generation: generation, enabled: false)
            }
            for deck in DeckID.primary { endS2Grid(deck: deck, save: false) }
            s2BrowserCommands.removeAll()
        }
    }
#endif
