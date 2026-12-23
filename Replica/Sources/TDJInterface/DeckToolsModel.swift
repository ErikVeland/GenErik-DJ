import Foundation
import TDJCore

enum FixedGridOriginEdit: Equatable {
    case waveform(Int)
    case numbered(Int, outputRate: Double)
    case phaseDrag(ticks: Double)

    static let clockRate = 10_000_000.0
    private static let recordRate = 44_100.0

    static func waveformTicks(for beats: Int, bpm: Double) -> Double {
        let period = (Double(Float(60) / Float(bpm)) * clockRate).rounded(.towardZero)
        return (period / clockRate * Double(beats) * clockRate).rounded(.towardZero)
    }

    func applying(to grid: BeatGrid) -> BeatGrid {
        let clockRate = Self.clockRate
        let interval: Double
        switch self {
        case let .waveform(beats):
            interval = Self.waveformTicks(for: beats, bpm: grid.bpm)
        case let .phaseDrag(ticks):
            interval = ticks
        case let .numbered(beats, outputRate):
            guard (1...3).contains(beats), outputRate.isFinite, outputRate > 0 else { return grid }
            let period = (60 / Double(Float(grid.bpm)) * clockRate).rounded(.towardZero)
            let outputFramesPerBeat = (period / clockRate * outputRate + 0.5).rounded(.towardZero)
            interval = (outputFramesPerBeat * Double(beats) / outputRate * clockRate).rounded(.towardZero)
        }
        guard interval != 0 else { return grid }
        let recordRate = Self.recordRate
        let beatOne = grid.frame(atBeat: Double(grid.downbeatOffset))
        let storedOrigin = (beatOne / grid.sampleRate * recordRate).rounded()
        let originTicks = (storedOrigin / recordRate * clockRate).rounded(.towardZero)
        let newOrigin = ((originTicks + interval) / clockRate * recordRate + 0.5).rounded(.towardZero)
        var edited = grid
        try? edited.shiftWaveform(bySourceFrames: beatOne - newOrigin / recordRate * grid.sampleRate)
        return edited
    }
}

/// Controls carried over from the later cross-platform app, on top of the original touch toolkit.
extension ReplicaModel {
    /// Tempo fader position in percent. Synced decks show the master tempo against the track tempo.
    public func deckTempoPercent(deck: DeckID) -> Double {
        guard let state = playbackSnapshot?[deck] else { return 0 }
        // Unsynced decks report their own fader; synced decks follow the master against the track tempo.
        let speed = state.synced ? state.speed : state.freeRate
        guard speed.isFinite, speed > 0 else { return 0 }
        return (speed - 1) * 100
    }

    /// Synced: moves the master tempo. Unsynced: changes only this deck's speed. Limited to ±50 %.
    public func setDeckTempo(percent: Double, deck: DeckID) {
        guard percent.isFinite else { return }
        let ratio = 1 + min(50, max(-50, percent)) / 100
        do {
            if playbackSnapshot?[deck].synced == true, let bpm = playbackSnapshot?[deck].sourceBPM, bpm > 0 {
                try playback.setMasterBPM(bpm * ratio)
            } else {
                try playback.setFreeRate(ratio, deck: deck)
            }
            refreshPlayback()
        } catch { status = error.localizedDescription }
    }

    /// Loop size stepper: one power of two per press, resizing an active loop from its start.
    public func stepLoopSize(direction: Int, deck: DeckID) {
        setLoopSize(
            PerformancePreparation.steppedLoopSize(from: performance.loopBeats(for: deck), direction: direction),
            deck: deck)
    }
    public func setLoopSize(_ beats: Double, deck: DeckID) {
        performance.setLoopBeats(beats, for: deck)
        if let state = playbackSnapshot?[deck], state.loopEnabled, let grid = timing(deck) {
            setLoop(
                start: state.loopStart, end: state.loopStart + grid.span(beats: beats, from: state.loopStart),
                deck: deck)
        }
        savePerformance()
    }

    /// Jumps by whole beats from the current position, keeping the beat phase.
    public func beatJump(beats: Double, deck: DeckID) {
        guard beats.isFinite, beats != 0, let grid = timing(deck), let frame = playbackSnapshot?[deck].sourceFrame
        else { return }
        jump(boundedFrame(frame + grid.span(beats: beats, from: frame), deck: deck), deck: deck, quantized: false)
    }

    /// CUE: while paused it marks the playhead; while playing it returns to the mark and pauses.
    public func pressCue(deck: DeckID) {
        guard track(deck) != nil, let state = playbackSnapshot?[deck] else { return }
        if state.phase.active {
            jump(cuePoints[deck] ?? 0, deck: deck, quantized: false)
            pressPlay(deck: deck, vinylStop: false)
        } else {
            cuePoints[deck] = state.sourceFrame
        }
    }

    /// The deck whose track seeds recommendations: the other deck when suggesting for a destination,
    /// otherwise the playing deck, then the most recently loaded one.
    public func recommendationSeedDeck(destination: DeckID?) -> DeckID? {
        if let destination {
            let reference = destination == suggestionDestination ? coverSuggestionReference : nil
            let other = reference ?? destination.opposite
            return loaded[other] == nil ? nil : other
        }
        if let playing = DeckID.allCases.first(where: { loaded[$0] != nil && controlDisplay[$0].phase.active }) {
            return playing
        }
        if let last = lastLoadedDeck, loaded[last] != nil { return last }
        return DeckID.allCases.first { loaded[$0] != nil }
    }

    /// The seed track as a browser entry, with collection or first-minute tempo and key when unprepared.
    public func recommendationSeed(deck: DeckID) -> LibraryBrowserEntry? {
        guard let track = track(deck) else { return nil }
        let sources = track.musicLibrarySources ?? []
        let item = musicLibraryCatalog?.firstItem(matching: sources)
        let hints = browserHints
        let hint = sources.lazy.compactMap { hints[$0.id] }.first
        return LibraryBrowserEntry(track: track, nativeItem: item, hint: hint)
    }

    /// The tempo used to rank iPad recommendations and label their results.
    func iPadRecommendationTempo(for deck: DeckID?, seedTempo: Double?) -> Double? {
        if let deck, controlDisplay[deck].phase == .playing, controlDisplay[deck].synced {
            let tempo = (10 * controlDisplay.masterBPM).rounded() / 10
            if tempo.isFinite, tempo > 0 { return tempo }
        }
        return seedTempo.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
    }

    /// Adds to the end of the prep list once; a queued entry is not duplicated.
    public func enqueue(_ entryID: String, atStart: Bool = false) {
        guard !queuedIDs.contains(entryID) else { return }
        if atStart { queuedIDs.insert(entryID, at: 0) } else { queuedIDs.append(entryID) }
        saveQueue()
    }
    public func dequeue(_ entryID: String) {
        queuedIDs.removeAll { $0 == entryID }
        saveQueue()
    }
    private func saveQueue() {
        let url = store.root.appendingPathComponent("queue.json")
        queuePersistence.enqueue(
            queuedIDs, write: { try JSONEncoder().encode($0).write(to: url, options: .atomic) },
            reportError: { [weak self] in self?.status = $0 })
    }

    /// RESET: back to the collection grid, or the analysed grid when there is none.
    public func resetGrid(deck: DeckID) {
        guard let track = track(deck), !gridLocked.contains(deck) else { return }
        guard let original = gridResetBaseline(for: track) else { return }
        saveGrid(original, deck: deck)
    }

    func gridResetBaseline(for track: Track) -> BeatGrid? {
        let analysis = track.analysis
        return track.traktorPreparation?.normalized.grid
            ?? analysis.bpm.flatMap { bpm in
                try? BeatGrid(
                    bpm: bpm, anchorFrame: analysis.beatAnchorFrame ?? 0, sampleRate: analysis.sampleRate,
                    downbeatOffset: analysis.detectedDownbeatOffset ?? 0)
            }
    }
    /// Makes the given beat the first beat of its bar.
    public func setDownbeat(atBeat beat: Int, deck: DeckID) {
        guard !gridLocked.contains(deck) else { return }
        selectDownbeat(deck: deck, beat: ((beat % 4) + 4) % 4)
    }
    /// Sets beat one through the grid editor.
    public func chooseGridDownbeat(beat: Int, deck: DeckID) {
        guard editing.contains(deck), canEditGrid(deck),
            let timing = gridInspectionTiming(deck)
        else { return }
        let frame = timing.frame(atBeat: Double(beat))
        guard let track = track(deck), (0..<Double(track.analysis.frameCount)).contains(frame) else { return }
        let downbeat = ((beat % 4) + 4) % 4
        guard downbeat != timing.downbeatOffset else { return }
        if let preparation = gridPreparation(deck), preparation.gridMode != .fixed, preparation.adaptiveMap != nil {
            selectDownbeat(deck: deck, beat: downbeat)
        } else {
            let interval = (downbeat - timing.downbeatOffset + 4) % 4
            applyFixedGridOriginEdit(.numbered(interval, outputRate: playback.core.sampleRate), deck: deck)
        }
    }
    func canEditGrid(_ deck: DeckID) -> Bool {
        !gridLocked.contains(deck) && gridPreparation(deck)?.gridLocked != true
    }
    public func toggleHotcuePads(deck: DeckID) {
        if hotcuePadsVisible.remove(deck) == nil { hotcuePadsVisible.insert(deck) } else { hotcueDeleting.remove(deck) }
    }
}

/// Browser and feature preferences, stored per device.
public enum BrowserSettings {
    public static let keyNotationKey = "display.keyNotation"
    public static let onlyLoadToOffAirDecksKey = "browser.onlyLoadToOffAirDecks"
    public static let notificationCenterKey = "notifications.center"
    public static let fluxModeKey = "features.fluxMode"
    public static let superSlicerKey = "features.superSlicer"
    public static var onlyLoadToOffAirDecks: Bool { UserDefaults.standard.bool(forKey: onlyLoadToOffAirDecksKey) }
}
