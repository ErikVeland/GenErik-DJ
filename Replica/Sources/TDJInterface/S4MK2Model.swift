import Foundation
import TDJCore

extension ReplicaModel {
    func applyS4MK2Filter(deck: DeckID, position: Double) {
        let enabled = abs(Float(position) - 0.5) > 0.06
        do {
            try playback.setFilter(deck: deck, x: 2 * position - 1, enabled: enabled)
        } catch {
            status = error.localizedDescription
        }
    }

    func canStartS4StripeNavigation(_ deck: DeckID, state: DeckPlaybackSnapshot) -> Bool {
        state.phase == .playing && !state.touchActive && !state.braking
            && !editing.contains(deck) && !frozen.contains(deck)
            && !preparingTrack.contains(deck) && pendingNativeSelection[deck] == nil
    }

    func activeS4StripeNavigation(_ snapshot: PlaybackSnapshot) -> Set<DeckID> {
        Set(s4StripePreviews.keys.filter { isS4StripeNavigationActive($0, state: snapshot[$0]) })
    }

    private func isS4StripeNavigationActive(_ deck: DeckID, state: DeckPlaybackSnapshot) -> Bool {
        s4StripePreviews[deck] == state.generation && canStartS4StripeNavigation(deck, state: state)
            && canReturnFromStripePreview(deck) && pendingStripeJumps[deck] == nil
    }

    func beginS4StripeNavigation(_ deck: DeckID) {
        guard let state = playback.core.snapshot()?[deck], canStartS4StripeNavigation(deck, state: state),
              playback.core.asset(generation: state.generation) != nil
        else { return }
        stopGridInspectionMotion(deck: deck)
        viewport[deck] = state.waveformFrame
        loadedWaveformPresentations[deck] = nil
        previewing.insert(deck)
        releasedStripePreviews.insert(deck)
        s4StripePreviews[deck] = state.generation
    }

    func moveS4StripeNavigation(_ deck: DeckID, ticks: Int, platterHeld: Bool) {
        guard let generation = s4StripePreviews[deck], let snapshot = playback.core.snapshot(),
              isS4StripeNavigationActive(deck, state: snapshot[deck]),
              let asset = playback.core.asset(generation: generation)
        else { return }
        let current = viewport[deck] ?? snapshot[deck].waveformFrame
        let step = asset.sampleRate * (platterHeld ? 0.05 : 0.01)
        let frame = min(Double(asset.frames - 1), max(0, current + Double(ticks) * step))
        if viewport[deck] != frame { viewport[deck] = frame }
    }

    func cancelS4StripeNavigation(_ deck: DeckID) {
        guard s4StripePreviews.removeValue(forKey: deck) != nil else { return }
        previewing.remove(deck)
    }
}

struct S4MK2FXUnit {
    var decks: Set<DeckID> = []
    var enabled = true
    var slots: Set<Int> = []
    var knobs = [0.5, 0.5, 0.5, 0.5]
    var mk1: S4MK1FX?
    var recalledEffects: [EffectControl]?
    private var depthByDeck: [DeckID: [Int: Double]] = [:]

    mutating func recall(_ group: [EffectControl]) {
        recalledEffects = group
        enabled = true
        slots = Set(group.indices.filter { group[$0].enabled })
        depthByDeck.removeAll()
    }

    mutating func moveKnob(_ knob: Int, value: Double, selections: [DeckID: Int]) -> [DeckID: Int] {
        knobs[knob] = value
        if knob > 0 { recalledEffects?[knob - 1].x = value }
        var targets: [DeckID: Int] = [:]
        for deck in decks {
            let slot = knob == 0 ? min(2, max(0, selections[deck, default: 0])) : knob - 1
            recordDepth(deck: deck, slot: slot)
            targets[deck] = slot
        }
        return targets
    }

    mutating func recordDepth(deck: DeckID, slot: Int) {
        depthByDeck[deck, default: [:]][slot] = knobs[0]
    }

    func effectForSlot(_ slot: Int, deck: DeckID, previous: EffectControl) -> EffectControl {
        var effect = recalledEffects?[slot] ?? previous
        if recalledEffects == nil { effect.x = knobs[slot + 1] }
        if let depth = depthByDeck[deck]?[slot] { effect.y = depth }
        effect.enabled = enabled && slots.contains(slot)
        return effect
    }
}

#if os(iOS)
    import AVFoundation

    struct S4MK2Performance {
        var sliceCount = 8
        var slices: [DeckID: S4MK2SliceContact] = [:]
        var cueContacts: [DeckID: S4MK2CueContact] = [:]
        var cueMarks: [DeckID: S4MK2CueContact] = [:]
        var takeover: [DeckID: [ControllerAction: ControllerMIDITakeoverState]] = [:]
        var extraPots: [DeckID: [ControllerAction: Double]] = [:]
        var loopIn: [DeckID: (generation: UInt64, frame: Double)] = [:]
        var loopRecall: [DeckID: (generation: UInt64, start: Double, end: Double)] = [:]
        var jumpBeats: [DeckID: Double] = [:]
        var fx = [S4MK2FXUnit(), S4MK2FXUnit()]
        var previousFX: [DeckID: [EffectControl]] = [:]
        var inputTask: Task<Void, Never>?
        var inputAttempted = false
        var recordingTask: Task<Void, Never>?
        var ownsPreview = false
        var quantize = true
        var snap = true
    }

    extension ReplicaModel {
        func startS4MK2() {
            guard s4Connection == nil else { return }
            let connection = NIControllerAccessoryConnection(model: .s4MK2)
            connection.onState = { [weak self, weak connection] status, _ in
                self?.s4Status = status
                if connection?.isReceiving == true { self?.playback.core.setMasterMeterEnabled(true) }
            }
            connection.onFrame = { [weak self] frame in
                guard let self else { return }
                if frame.reportID == 1 {
                    let snapshot = playbackSnapshot
                    let navigating = snapshot.map(activeS4StripeNavigation) ?? []
                    let events = s4Controls.consume(frame.payload, navigatingStripeDecks: navigating) { deck in
                        guard let snapshot else { return false }
                        return canStartS4StripeNavigation(deck, state: snapshot[deck])
                    }
                    for event in events { applyNativeMK2Event(event) }
                } else {
                    s4Controls.addCalibration(frame)
                }
            }
            connection.onDisconnect = { [weak self] in self?.releaseS4Controls() }
            s4Connection = connection
            do { try connection.start() } catch { s4Status = error.localizedDescription }
        }

        private func releaseS4Controls() {
            if s3Connection?.isReceiving != true { playback.core.setMasterMeterEnabled(false) }
            s4Performance.inputTask?.cancel()
            try? playback.setCaptureEnabled(false, device: "S4 Mk2")
            playback.core.setS4MicLevel(0)
            if s4Performance.ownsPreview { stopS3Preview() }
            for deck in s4Controls.touched {
                applyTraktorDeckAction(deck.leftSide ? .jogTouchA : .jogTouchB, deck: deck, value: 0, quantized: false)
            }
            for deck in DeckID.allCases { releaseS4PerformanceContacts(deck) }
            for deck in Array(s4StripePreviews.keys) { cancelS4StripeNavigation(deck) }
            for deck in s4Controls.bent { resetControllerWheelJog(deck) }
            for deck in s4Controls.gridEditing { endS2Grid(deck: deck, save: false) }
            if s2Connection?.isReceiving != true, s3Connection?.isReceiving != true {
                s2SampleLoad?.cancel()
                for (slot, generation) in s2SampleSlots {
                    try? playback.triggerPad(slot, generation: generation, enabled: false)
                }
                s2BrowserCommands.removeAll()
            }
            for (deck, effects) in s4Performance.previousFX where playback.generations[deck] != nil {
                for (slot, effect) in effects.enumerated() { setEffect(effect, slot: slot, deck: deck) }
            }
            let recording = s4Performance.recordingTask
            s4Controls = .init()
            s4Performance = .init()
            s4Performance.recordingTask = recording
        }

        func applyNativeMK2Event(
            _ event: S4MK2Event, stateKey: ReferenceWritableKeyPath<ReplicaModel, S4MK2Performance> = \.s4Performance
        ) {
            guard acceptControllerInput() else { return }
            switch event {
            case .action(let action, let deck, let value):
                if value > 0, action.isJog || action == .jogTouchA || action == .jogTouchB {
                    releaseS4PerformanceContacts(deck, stateKey: stateKey)
                }
                applyTraktorDeckAction(action, deck: deck, value: value, quantized: self[keyPath: stateKey].quantize)
            case .sliceMode(let deck):
                toggleS4SliceMode(deck, stateKey: stateKey)
            case .pad(let deck, let slot, let held, let shifted):
                handleS4Pad(deck, slot: slot, held: held, shifted: shifted, stateKey: stateKey)
            case .cue(let deck, let held):
                if held {
                    pressS4Cue(deck, stateKey: stateKey)
                } else {
                    finishS4Cue(deck, continuePlaying: false, stateKey: stateKey)
                }
            case .cueLatch(let deck):
                if self[keyPath: stateKey].cueContacts[deck] != nil {
                    finishS4Cue(deck, continuePlaying: true, stateKey: stateKey)
                } else {
                    pressPlay(deck: deck, vinylStop: false, source: .controller)
                }
            case .pot(let action, let deck, let value):
                applyS4Pot(action, deck: deck, value: value, stateKey: stateKey)
            case .eq(let deck, var bands):
                let left = deck.leftSide
                if let low = bands.low,
                    !acceptS4Pot(left ? .lowA : .lowB, deck: deck, value: low / 2, stateKey: stateKey)
                { bands.low = nil }
                if let mid = bands.mid,
                    !acceptS4Pot(left ? .midA : .midB, deck: deck, value: mid / 2, stateKey: stateKey)
                { bands.mid = nil }
                if let high = bands.high,
                    !acceptS4Pot(left ? .highA : .highB, deck: deck, value: high / 2, stateKey: stateKey)
                { bands.high = nil }
                submitEQ(bands, deck: deck)
            case .micLevel(let value):
                playback.core.setS4MicLevel(value)
            case .layer(let deck):
                let old = deck.leftSide ? (deck == .a ? DeckID.c : .a) : (deck == .b ? .d : .b)
                if stateKey == \.s4Performance { cancelS4StripeNavigation(old) }
                releaseS4PerformanceContacts(old, stateKey: stateKey)
                self[keyPath: stateKey].takeover[deck]?[deck.leftSide ? .tempoA : .tempoB] = nil
            case .bendEnd(let deck):
                resetControllerWheelJog(deck)
            case .stripeBegin(let deck):
                beginS4StripeNavigation(deck)
            case .stripeMove(let deck, let ticks, let platterHeld):
                moveS4StripeNavigation(deck, ticks: ticks, platterHeld: platterHeld)
            case .native(.move(let deck, let detents, let shifted)):
                if moveS4SliceBank(deck, detents: detents, resize: shifted, stateKey: stateKey) { return }
                let beats = self[keyPath: stateKey].jumpBeats[deck, default: 4]
                if shifted {
                    self[keyPath: stateKey].jumpBeats[deck] = min(32, max(0.03125, beats * pow(2, Double(detents))))
                } else if playbackSnapshot?[deck].loopEnabled == true {
                    moveS3Loop(deck: deck, beats: Double(detents) * beats)
                } else {
                    beatJump(beats: Double(detents) * beats, deck: deck)
                }
            case .native(.loopSize(let deck, let detents, let shifted)):
                if shifted {
                    setDeckTempo(percent: deckTempoPercent(deck: deck) + Double(detents) * 0.1, deck: deck)
                } else {
                    applyNativeTraktorEvent(.loopSize(deck, detents, shifted: false), isS3: false)
                }
            case .native(.eject(let deck)):
                if stateKey == \.s4Performance { cancelS4StripeNavigation(deck) }
                releaseS4PerformanceContacts(deck, stateKey: stateKey)
                ejectNativeTraktorDeck(deck)
            case .native(.park(let deck, let atCue)):
                releaseS4PerformanceContacts(deck, stateKey: stateKey)
                applyNativeTraktorEvent(.park(deck, atCue: atCue), isS3: false)
            case .native(.gridEnd(let deck)) where stateKey == \.s4Performance:
                endS2Grid(deck: deck, save: true, s4: true)
            case .native(let event):
                applyNativeTraktorEvent(event, isS3: false)
            case .gain(let deck, let detents):
                if stateKey != \.s4Performance, let detents {
                    let gain = playback.core.snapshot()?[deck].mixer.gain ?? 1
                    let value = min(4, max(0.25, gain * pow(10, Double(detents) / 40)))
                    _ = submitMixer(.gain, value: value, deck: deck)
                } else {
                    applyS4MK2Gain(deck: deck, detents: detents)
                }
            case .filter(let deck, let detents):
                let action: ControllerAction = deck.leftSide ? .filterA : .filterB
                if let detents {
                    guard let current = controllerValue(action, targetDeck: deck) else { return }
                    setS4Pot(action, deck: deck, value: min(1, max(0, current + Double(detents) / 32)), stateKey: stateKey)
                } else {
                    _ = submitMixer(.filterEnabled, value: 0, deck: deck)
                    applyController(action, value: 0.5, refreshMixer: false, targetDeck: deck)
                }
            case .masterTempo(let detents):
                guard let bpm = playbackSnapshot?.masterBPM, bpm > 0 else { return }
                setMasterBPM(min(300, max(30, bpm + Double(detents) * 0.1)))
            case .gridToggle(let deck):
                releaseS4PerformanceContacts(deck, stateKey: stateKey)
                beginS2Grid(deck: deck, anchor: false, s4: stateKey == \.s4Performance)
            case .gridMove(let deck, let ticks, let platterHeld):
                moveS2Grid(deck: deck, ticks: ticks, s4PlatterHeld: platterHeld)
            case .gridDownbeat(let deck, let beat):
                if stateKey == \.s4Performance {
                    selectS4GridBeat(deck: deck, beat: beat)
                } else {
                    selectS2GridDownbeat(deck: deck, beat: beat)
                }
            case .gridTempoFactor(let deck, let factor):
                if stateKey == \.s4Performance { scaleS4GridTempo(deck: deck, factor: factor) }
            case .gridReset(let deck):
                if stateKey == \.s4Performance { resetS4Grid(deck: deck) }
            case .gridLockToggle(let deck):
                if stateKey == \.s4Performance { toggleS4GridLock(deck: deck) }
            case .loopMark(let deck, let end):
                markS4Loop(deck, end: end, stateKey: stateKey)
            case .loopRecall(let deck, let stop):
                if let state = playbackSnapshot?[deck] {
                    if state.loopEnabled, !stop {
                        self[keyPath: stateKey].loopRecall[deck] = (state.generation, state.loopStart, state.loopEnd)
                        perform(.loop, deck: deck, enabled: false)
                    } else if let loop = self[keyPath: stateKey].loopRecall[deck], loop.generation == state.generation {
                        if stop && state.phase.active { pressPlay(deck: deck, vinylStop: false, source: .controller) }
                        setLoop(
                            start: loop.start, end: loop.end, deck: deck,
                            quantized: self[keyPath: stateKey].quantize && !stop)
                    }
                }
            case .loopSet(let deck):
                guard let state = playbackSnapshot?[deck] else { return }
                if state.loopEnabled {
                    self[keyPath: stateKey].loopRecall[deck] = (state.generation, state.loopStart, state.loopEnd)
                }
                toggleLoop(deck: deck, quantized: self[keyPath: stateKey].snap)
            case .tempoReset(let deck):
                setDeckTempo(percent: 0, deck: deck)
                self[keyPath: stateKey].takeover[deck]?[deck.leftSide ? .tempoA : .tempoB] = nil
            case .tempoPickup(let deck, let position):
                setDeckTempo(percent: position * 16 - 8, deck: deck)
                self[keyPath: stateKey].takeover[deck]?[deck.leftSide ? .tempoA : .tempoB] = nil
            case .tempoDelta(let deck, let percent):
                guard loaded[deck] != nil else { return }
                do {
                    try playback.adjustTempo(by: percent, deck: deck)
                    refreshPlayback()
                } catch { status = error.localizedDescription }
            case .scratchRate, .scratchLift, .scratchRelease, .scratchEnd:
                break
            case .record:
                guard self[keyPath: stateKey].recordingTask == nil, !recordingFinishing else { return }
                self[keyPath: stateKey].recordingTask = Task { [weak self] in
                    guard let self else { return }
                    defer { self[keyPath: stateKey].recordingTask = nil }
                    await toggleRecording()
                }
            case .preview:
                guard automaticOutputDevice == "S4 Mk2" else { return }
                let active = self[keyPath: stateKey].ownsPreview && s3PreviewHeld
                stopS3Preview()
                self[keyPath: stateKey].ownsPreview = !active
                if !active {
                    s3PreviewHeld = true
                    queueS2Browser(.previewS3)
                }
            case .quantize:
                self[keyPath: stateKey].quantize.toggle()
            case .snap:
                self[keyPath: stateKey].snap.toggle()
            case .fxPanel(let panel, let deck):
                deckPanelShortcuts.send((deck, panel))
            case .fxAssign(let unit, let deck):
                if self[keyPath: stateKey].fx[unit].decks.remove(deck) == nil {
                    self[keyPath: stateKey].fx[unit].decks.insert(deck)
                }
                applyS4FX(deck, stateKey: stateKey)
            case .fxEnable(let unit, let slot):
                let fx = self[keyPath: stateKey].fx[unit]
                if var mk1 = fx.mk1, !mk1.group, let slot {
                    if slot == 0 {
                        mk1.resetSingle()
                    } else if mk1.parameterButtons.remove(slot) == nil {
                        mk1.parameterButtons.insert(slot)
                    }
                    self[keyPath: stateKey].fx[unit].mk1 = mk1
                } else if let slot {
                    if self[keyPath: stateKey].fx[unit].slots.remove(slot) == nil {
                        self[keyPath: stateKey].fx[unit].slots.insert(slot)
                    }
                    if stateKey == \.s4Performance {
                        for deck in fx.decks {
                            selectedEffectSlots[deck] = slot
                            s4Performance.fx[unit].recordDepth(deck: deck, slot: slot)
                        }
                    }
                } else if fx.mk1?.group != true {
                    self[keyPath: stateKey].fx[unit].enabled.toggle()
                }
                for deck in fx.decks { applyS4FX(deck, stateKey: stateKey) }
            case .fxPot(let unit, let knob, let value):
                if stateKey == \.s4Performance {
                    let targets = s4Performance.fx[unit].moveKnob(knob, value: value, selections: selectedEffectSlots)
                    for (deck, slot) in targets {
                        if knob > 0 { selectedEffectSlots[deck] = slot }
                        applyS4FX(deck, slot: slot)
                    }
                    return
                }
                let single = self[keyPath: stateKey].fx[unit].mk1?.group == false
                if single, knob > 0 {
                    self[keyPath: stateKey].fx[unit].mk1?.singleParameters[knob - 1] = value
                } else {
                    self[keyPath: stateKey].fx[unit].knobs[knob] = value
                }
                for deck in self[keyPath: stateKey].fx[unit].decks {
                    applyS4FX(deck, slot: knob == 0 || single ? nil : knob - 1, stateKey: stateKey)
                }
            case .fxMode(let unit, let snapshot):
                if stateKey == \.s4Performance {
                    handleS4EffectGroup(unit: unit, save: snapshot)
                    return
                }
                guard var mk1 = self[keyPath: stateKey].fx[unit].mk1 else { return }
                if snapshot {
                    if !mk1.group { mk1.defaults[mk1.single] = mk1.singleParameters }
                } else {
                    mk1.group.toggle()
                }
                self[keyPath: stateKey].fx[unit].mk1 = mk1
                for deck in self[keyPath: stateKey].fx[unit].decks { applyS4FX(deck, stateKey: stateKey) }
            case .fxSelect(let unit, let slot):
                guard self[keyPath: stateKey].fx[unit].mk1 != nil else { return }
                self[keyPath: stateKey].fx[unit].mk1?.select(slot: slot)
                for deck in self[keyPath: stateKey].fx[unit].decks { applyS4FX(deck, stateKey: stateKey) }
            case .loopRecorder, .clockMaster, .browseMode, .copyTarget, .copyEnd:
                break
            }
        }

        private func applyS4Pot(
            _ action: ControllerAction, deck: DeckID, value: Double,
            stateKey: ReferenceWritableKeyPath<ReplicaModel, S4MK2Performance> = \.s4Performance
        ) {
            if acceptS4Pot(action, deck: deck, value: value, stateKey: stateKey) {
                setS4Pot(action, deck: deck, value: value, stateKey: stateKey)
            }
        }

        private func acceptS4Pot(
            _ action: ControllerAction, deck: DeckID, value: Double,
            stateKey: ReferenceWritableKeyPath<ReplicaModel, S4MK2Performance>
        ) -> Bool {
            if deck.transportIndex >= 2 {
                self[keyPath: stateKey].extraPots[deck, default: [:]][action] = value
                if playback.generations[deck] == nil {
                    return playback.s4InputChannels > 0 && action != .tempoA && action != .tempoB
                }
            }
            return self[keyPath: stateKey].takeover[deck, default: [:]][action, default: .init()]
                .shouldApply(input: value, target: controllerValue(action, targetDeck: deck))
        }

        private func setS4Pot(
            _ action: ControllerAction, deck: DeckID, value: Double,
            stateKey: ReferenceWritableKeyPath<ReplicaModel, S4MK2Performance>
        ) {
            if stateKey == \.s4Performance, action == .filterA || action == .filterB {
                applyS4MK2Filter(deck: deck, position: value)
                return
            }
            if action == .filterA || action == .filterB, abs(value - 0.5) > 0.005,
                playbackSnapshot?[deck].mixer.filterEnabled != true
            {
                _ = submitMixer(.filterEnabled, value: 1, deck: deck)
            }
            applyController(action, value: value, refreshMixer: false, targetDeck: deck)
        }

        func moveS4LoopOrJump(_ deck: DeckID, detents: Int, shifted: Bool) {
            let beats = Double(detents) * (shifted ? 1 : performance.loopBeats(for: deck))
            if playbackSnapshot?[deck].loopEnabled == true {
                moveS3Loop(deck: deck, beats: beats)
            } else {
                beatJump(beats: beats, deck: deck)
            }
        }

        func primeS4Mixer(
            _ deck: DeckID, stateKey: ReferenceWritableKeyPath<ReplicaModel, S4MK2Performance> = \.s4Performance,
            primePots: Bool = true
        ) {
            if primePots, nativePrimedMixer.insert(deck).inserted {
                for (action, value) in self[keyPath: stateKey].extraPots[deck, default: [:]]
                where action != .tempoA && action != .tempoB {
                    setS4Pot(action, deck: deck, value: value, stateKey: stateKey)
                }
            }
            if self[keyPath: stateKey].fx.contains(where: { $0.decks.contains(deck) }) {
                applyS4FX(deck, stateKey: stateKey)
            }
        }

        private func markS4Loop(
            _ deck: DeckID, end: Bool,
            stateKey: ReferenceWritableKeyPath<ReplicaModel, S4MK2Performance> = \.s4Performance
        ) {
            guard let state = playbackSnapshot?[deck], state.generation != 0 else { return }
            let frame = self[keyPath: stateKey].snap ? snappedFrame(state.sourceFrame, deck: deck) : state.sourceFrame
            if !end {
                self[keyPath: stateKey].loopIn[deck] = (state.generation, frame)
            } else if let start = self[keyPath: stateKey].loopIn[deck], start.generation == state.generation,
                frame > start.frame
            {
                self[keyPath: stateKey].loopRecall[deck] = (state.generation, start.frame, frame)
                setLoop(start: start.frame, end: frame, deck: deck)
            }
        }

        private var s4EffectGroupURL: URL { store.root.appendingPathComponent("s4-effect-group.json") }

        func loadS4EffectGroup() {
            guard let file = try? FileHandle(forReadingFrom: s4EffectGroupURL) else { return }
            defer { try? file.close() }
            guard let data = try? file.read(upToCount: 4097), data.count <= 4096,
                let group = try? JSONDecoder().decode([EffectControl].self, from: data), group.count == 3,
                group.allSatisfy({ (0..<PerformanceEffect.supportedCount).contains($0.kind)
                    && (0...1).contains($0.x) && (0...1).contains($0.y) })
            else { return }
            storedS4EffectGroup = group
        }

        private func handleS4EffectGroup(unit: Int, save: Bool) {
            guard s4Performance.fx.indices.contains(unit) else { return }
            let assigned = s4Performance.fx[unit].decks
            let layer = s4Controls.layers[unit]
            if save {
                let deck = assigned.contains(layer) ? layer : assigned.min { $0.transportIndex < $1.transportIndex } ?? layer
                let group = (0..<3).map { effects[deck]?[$0] ?? .init(kind: $0) }
                storedS4EffectGroup = group
                let url = s4EffectGroupURL
                s4EffectGroupWriter.enqueue(
                    group, write: { try JSONEncoder().encode($0).write(to: url, options: .atomic) },
                    reportError: { [weak self] in self?.status = $0 })
                return
            }
            guard let group = storedS4EffectGroup else { return }
            s4Performance.fx[unit].recall(group)
            if assigned.isEmpty {
                for (slot, effect) in group.enumerated() { setEffect(effect, slot: slot, deck: layer) }
            } else {
                for deck in assigned { applyS4FX(deck) }
            }
        }

        private func applyS4FX(
            _ deck: DeckID, slot changed: Int? = nil,
            stateKey: ReferenceWritableKeyPath<ReplicaModel, S4MK2Performance> = \.s4Performance
        ) {
            guard deck.transportIndex < 2 || playback.generations[deck] != nil else { return }
            let assigned = self[keyPath: stateKey].fx.enumerated().filter { $0.element.decks.contains(deck) }
            if assigned.isEmpty {
                if let previous = self[keyPath: stateKey].previousFX.removeValue(forKey: deck) {
                    for (slot, effect) in previous.enumerated() { setEffect(effect, slot: slot, deck: deck) }
                }
                return
            }
            let previous =
                self[keyPath: stateKey].previousFX[deck]
                ?? (0..<3).map {
                    effects[deck]?[$0] ?? .init(kind: $0)
                }
            self[keyPath: stateKey].previousFX[deck] = previous
            for slot in 0..<3 where changed == nil || changed == slot {
                var effect = assigned.lazy.compactMap { $0.element.recalledEffects?[slot] }.first ?? previous[slot]
                effect.enabled = false
                if stateKey == \.s4Performance, let unit = assigned.first?.element {
                    effect = unit.effectForSlot(slot, deck: deck, previous: previous[slot])
                }
                for (index, unit) in assigned {
                    if let mk1 = unit.mk1 {
                        if let selected = mk1.effect(
                            slot: slot, unit: index, enabled: mk1.group || unit.enabled, slots: unit.slots,
                            knobs: unit.knobs)
                        {
                            effect = selected
                            break
                        }
                    } else if unit.enabled && unit.slots.contains(slot) {
                        if stateKey == \.s4Performance {
                            effect = unit.effectForSlot(slot, deck: deck, previous: previous[slot])
                        } else {
                            effect = previous[slot]
                            effect.x = unit.knobs[slot + 1]
                            effect.y = unit.knobs[0]
                        }
                        effect.enabled = true
                        break
                    }
                }
                let current = effects[deck]?[slot]
                if current != effect {
                    setEffect(effect, slot: slot, deck: deck)
                }
            }
        }

        func maintainS4Input() {
            guard s4Connection?.isReceiving == true else { return }
            maintainS4Input(device: "S4 Mk2", stateKey: \.s4Performance)
        }

        func maintainS4Input(device: String, stateKey: ReferenceWritableKeyPath<ReplicaModel, S4MK2Performance>) {
            guard playback.automaticOutputDevice == device else {
                self[keyPath: stateKey].inputTask?.cancel()
                self[keyPath: stateKey].inputTask = nil
                self[keyPath: stateKey].inputAttempted = false
                if device == "S4 Mk1 Bridge" { s4MK1InputStatus = nil }
                return
            }
            guard !self[keyPath: stateKey].inputAttempted, self[keyPath: stateKey].inputTask == nil,
                playbackSnapshot?.anyDeckActive != true, preparingTrack.isEmpty,
                playback.canOpenCapture(device: device)
            else { return }
            self[keyPath: stateKey].inputAttempted = true
            self[keyPath: stateKey].inputTask = Task { [weak self] in
                guard let self else { return }
                defer {
                    if !Task.isCancelled { self[keyPath: stateKey].inputTask = nil }
                }
                let permission = AVAudioApplication.shared.recordPermission
                let granted: Bool
                switch permission {
                case .granted: granted = true
                case .undetermined: granted = await AVAudioApplication.requestRecordPermission()
                default: granted = false
                }
                guard !Task.isCancelled else { return }
                guard granted else {
                    if device == "S4 Mk2" { s4Status = "S4 Mk2 controls connected. Microphone permission is off." }
                    else { s4MK1InputStatus = "S4 Mk1 audio input needs microphone permission." }
                    return
                }
                let core = playback.core
                do {
                    try await Task.detached(priority: .utility) { try core.prepareExtraDecks() }.value
                    guard !Task.isCancelled, (device == "S4 Mk2" ? s4Connection?.isReceiving : s4MK1Bridge?.isReceiving) == true,
                        playback.automaticOutputDevice == device
                    else { return }
                    guard preparingTrack.isEmpty, playback.canOpenCapture(device: device) else {
                        self[keyPath: stateKey].inputAttempted = false
                        return
                    }
                    cancelNativeMusicAnalysis()
                    if device == "S4 Mk1 Bridge" { playback.core.setS4MicLevel(s4MK1Controls.microphoneLevel ?? 0) }
                    try playback.setCaptureEnabled(true, device: device)
                    for deck in [DeckID.c, .d] where playback.generations[deck] == nil {
                        for (action, value) in self[keyPath: stateKey].extraPots[deck, default: [:]]
                        where action != .tempoA && action != .tempoB {
                            setS4Pot(action, deck: deck, value: value, stateKey: stateKey)
                        }
                    }
                    if device == "S4 Mk2" {
                        s4Status = playback.s4InputChannels == 6
                            ? "S4 Mk2 controls, line inputs and microphone connected."
                            : "S4 Mk2 controls and line inputs connected."
                    } else {
                        s4MK1InputStatus = "S4 Mk1 audio inputs connected."
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    if device == "S4 Mk2" { s4Status = error.localizedDescription }
                    else { s4MK1InputStatus = error.localizedDescription }
                }
            }
        }

        func refreshS4Lights() {
            settleS4GridWrites()
            guard let connection = s4Connection, connection.isReceiving, let snapshot = playbackSnapshot else { return }
            for deck in s4Controls.pollGridWrites() { pollS4GridWrite(deck) }
            var feedback = S4MK2Lights.Feedback()
            feedback.stripeNavigation = activeS4StripeNavigation(snapshot)
            feedback.lighting = lightOptions(for: "S4 Mk2")
            feedback.quantize = s4Performance.quantize
            feedback.preview = s4Performance.ownsPreview && s3PreviewHeld && playback.core.previewGeneration != 0
            feedback.recording = isRecording
            feedback.samples = playback.core.playingPads
            feedback.sampleSlots = Set(s2SampleSlots.keys)
            feedback.fxDecks = s4Performance.fx.map(\.decks)
            feedback.fxActive = s4Performance.fx.map(\.enabled)
            feedback.fxSlots = s4Performance.fx.map(\.slots)
            let master = playback.core.masterMeter
            feedback.master = (master.clipLeft, master.clipRight)
            for deck in s4Controls.layers {
                if let contact = s4Performance.slices[deck],
                    contact.generation != snapshot[deck].generation
                        || (contact.bank.looping && !snapshot[deck].loopEnabled)
                {
                    endS4SliceMode(deck)
                }
                if let contact = s4Performance.slices[deck], contact.generation == snapshot[deck].generation {
                    feedback.sliceModes[deck] = contact.bank.looping
                    feedback.heldSlices[deck] = contact.held.last
                }
                feedback.frames[deck] = playback.core.asset(generation: snapshot[deck].generation)?.frames
                if let track = loaded[deck], let cues = performance.cues[track] {
                    feedback.cues[deck] = Set(cues.keys)
                }
                feedback.loops[deck] = performance.loopBeats(for: deck)
                feedback.loopMarked[deck] = s4Performance.loopIn[deck]?.generation == snapshot[deck].generation
            }
            connection.send(S4MK2Lights.report(snapshot: snapshot, controls: s4Controls, feedback: feedback))
        }
    }
#endif
