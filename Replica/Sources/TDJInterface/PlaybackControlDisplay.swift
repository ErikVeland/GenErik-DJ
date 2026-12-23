import Foundation
import Observation
import TDJCore

/**
 * Publishes a recording's deck assignments independently of other recordings.
 */
@MainActor final class LoadedTrackDecks: Observable {
    private let observation = ObservationRegistrar()
    private var assignments: [String: [DeckID]] = [:]

    subscript(_ trackID: String) -> [DeckID] {
        observation.access(self, keyPath: \LoadedTrackDecks.[trackID])
        return assignments[trackID] ?? []
    }

    func update(_ loaded: [DeckID: String]) {
        var next: [String: [DeckID]] = [:]
        for deck in DeckID.allCases {
            if let trackID = loaded[deck] { next[trackID, default: []].append(deck) }
        }
        let changed = Set(assignments.keys).union(next.keys)
            .filter { assignments[$0] != next[$0] }
            .map { trackID in \LoadedTrackDecks.[trackID] }
        for keyPath in changed { observation.willSet(self, keyPath: keyPath) }
        assignments = next
        for keyPath in changed { observation.didSet(self, keyPath: keyPath) }
    }
}

struct WaveformTransportDisplay: Equatable {
    let generation: UInt64
    let phase: PlaybackPhase
    let tracksAudioPosition: Bool
    let adaptiveMap: BeatGridMap?
    let loop: Range<Double>?

    var followsPlayback: Bool { phase == .playing && tracksAudioPosition }
    var awaitsPlayback: Bool { phase == .queued && tracksAudioPosition }
}

struct DeckTimeScale: Equatable {
    var sampleRate = 1.0
    var duration = 0.0

    init(analysis: AudioAnalysis? = nil) {
        if let analysis, analysis.sampleRate.isFinite, analysis.sampleRate > 0 {
            sampleRate = analysis.sampleRate
            duration = analysis.duration
        }
    }

    func readout(frame: Double) -> DeckTimeValues {
        guard duration > 0, frame.isFinite else { return .init() }
        let seconds = frame / sampleRate
        return .init(elapsed: Int(exactly: max(0, seconds.rounded(.towardZero))) ?? 0,
                     remaining: Int(exactly: max(0, ceil(duration - seconds))) ?? 0)
    }
}

struct DeckTimeValues: Equatable {
    var elapsed = 0
    var remaining = 0

    var elapsedText: String { String(format: "%d:%02d", elapsed / 60, elapsed % 60) }
    var remainingText: String { String(format: "−%d:%02d", remaining / 60, remaining % 60) }
}

// Stable control values are separate from the continuously advancing playback clock.
@MainActor @Observable final class MixerControlDisplay {
    private(set) var volume: Double = 1
    private(set) var low: Double = 1
    private(set) var mid: Double = 1
    private(set) var high: Double = 1
    private(set) var cue: Bool = false
    private(set) var filterX: Double = 0
    private(set) var filterY: Double = 0
    private(set) var filterEnabled: Bool = false

    func updateCue(_ active: Bool) {
        if cue != active { cue = active }
    }

    func update(_ state: DeckMixerSnapshot?) {
        if volume != (state?.volume ?? 1) { volume = state?.volume ?? 1 }
        if low != (state?.low ?? 1) { low = state?.low ?? 1 }
        if mid != (state?.mid ?? 1) { mid = state?.mid ?? 1 }
        if high != (state?.high ?? 1) { high = state?.high ?? 1 }
        updateCue(state?.cue ?? false)
        if filterX != (state?.filterX ?? 0) { filterX = state?.filterX ?? 0 }
        if filterY != (state?.filterY ?? 0) { filterY = state?.filterY ?? 0 }
        if filterEnabled != (state?.filterEnabled ?? false) { filterEnabled = state?.filterEnabled ?? false }
    }
}

@MainActor @Observable final class DeckControlDisplay {
    private struct TrackCues: Equatable {
        let trackID: String
        let values: [Int: PerformanceCue]
    }

    private var trackCues: TrackCues?
    private(set) var phase: PlaybackPhase = .empty
    private(set) var braking = false
    private(set) var pendingPlay = false
    private(set) var isWaveformAudition = false
    private(set) var slicePlayPromoted = false
    private(set) var synced: Bool = false
    private(set) var keylock: Bool = false
    private(set) var speed: Double = 1
    private(set) var loopEnabled: Bool = false
    private(set) var loopBounds: Range<Double>?
    private(set) var fluxEnabled: Bool = false
    private(set) var needsAlignment = false
    private(set) var waveformTransport: WaveformTransportDisplay?
    private(set) var timeValues = DeckTimeValues()
    private(set) var tempoText = "—"
    private(set) var endingState: ArrangementEndingPresentation.State?
    private(set) var endingBadge: ArrangementCueBadge.Presentation?
    private(set) var arrangementHeader: ArrangementHeaderPresentation?
    private(set) var waveformHints: ArrangementWaveformMarkers?
    @ObservationIgnored private var timeScale = DeckTimeScale()
    @ObservationIgnored private var sourceFrame = 0.0
    @ObservationIgnored private var tempoBPM: Double?
    @ObservationIgnored private(set) var waveformStartFrame: Double = 0
    let mixer = MixerControlDisplay()

    func cues(for trackID: String) -> [Int: PerformanceCue] {
        guard let trackCues, trackCues.trackID == trackID else { return [:] }
        return trackCues.values
    }

    func updateCues(_ values: [Int: PerformanceCue], trackID: String?) {
        let next = values.isEmpty ? nil : trackID.map { TrackCues(trackID: $0, values: values) }
        if trackCues != next { trackCues = next }
    }

    func updateTime(frame: Double, scale: DeckTimeScale) {
        sourceFrame = frame
        timeScale = scale
        let next = scale.readout(frame: frame)
        if timeValues != next { timeValues = next }
    }

    func time(in scale: DeckTimeScale) -> DeckTimeValues {
        let published = timeValues
        return scale == timeScale ? published : scale.readout(frame: sourceFrame)
    }

    func updateTempo(_ value: Double?) {
        let bpm = value.flatMap { $0.isFinite ? $0 : nil }
        guard tempoBPM != bpm else { return }
        tempoBPM = bpm
        let text = bpm.map { String(format: "%.1f", $0) } ?? "—"
        if tempoText != text { tempoText = text }
    }

    func updateEndingCue(_ value: ArrangementEndingPresentation?) {
        if endingState != value?.state { endingState = value?.state }
        if endingBadge != value?.badge { endingBadge = value?.badge }
    }

    func updateArrangementHeader(_ header: ArrangementHeaderPresentation?, markers: ArrangementWaveformMarkers?) {
        if arrangementHeader != header { arrangementHeader = header }
        if waveformHints != markers { waveformHints = markers }
    }

    func update(_ state: DeckPlaybackSnapshot?, needsAlignment: Bool, pendingPlay: Bool, pendingTouch: Bool) {
        if phase != (state?.phase ?? .empty) { phase = state?.phase ?? .empty }
        if braking != (state?.braking ?? false) { braking = state?.braking ?? false }
        let playRequested = pendingPlay || state?.slicePlayPreparing == true
        if self.pendingPlay != playRequested { self.pendingPlay = playRequested }
        if isWaveformAudition != (state?.isWaveformAudition == true) { isWaveformAudition = state?.isWaveformAudition == true }
        if slicePlayPromoted != (state?.slicePlayPromoted == true) { slicePlayPromoted = state?.slicePlayPromoted == true }
        if synced != (state?.synced ?? false) { synced = state?.synced ?? false }
        if keylock != (state?.keylock ?? false) { keylock = state?.keylock ?? false }
        if speed != (state?.speed ?? 1) { speed = state?.speed ?? 1 }
        if loopEnabled != (state?.loopEnabled ?? false) { loopEnabled = state?.loopEnabled ?? false }
        let bounds = state.flatMap { $0.loopEnabled && $0.loopEnd > $0.loopStart ? $0.loopStart..<$0.loopEnd : nil }
        if loopBounds != bounds { loopBounds = bounds }
        waveformStartFrame = state?.waveformPlayheadFrame ?? 0
        let waveform = state.map {
            WaveformTransportDisplay(
                generation: $0.generation, phase: $0.phase,
                tracksAudioPosition: $0.phase.active && !$0.touchActive && !pendingTouch,
                adaptiveMap: $0.adaptiveMap, loop: bounds)
        }
        if waveformTransport != waveform { waveformTransport = waveform }
        if fluxEnabled != (state?.fluxEnabled ?? false) { fluxEnabled = state?.fluxEnabled ?? false }
        if self.needsAlignment != needsAlignment { self.needsAlignment = needsAlignment }
        mixer.update(state?.mixer)
    }
}

extension ReplicaModel {
    func updateDeckReadouts(_ snapshot: PlaybackSnapshot?) {
        for deck in snapshot?.deckIDs ?? DeckID.primary {
            let state = snapshot?[deck]
            let frame = state?.sourceFrame ?? 0
            let track = track(deck)
            let display = controlDisplay[deck]
            display.updateTime(frame: frame, scale: DeckTimeScale(analysis: track?.analysis))
            let bpm = (gridDraft[deck] ?? track?.grid).map { grid in
                let sourceBPM = state?.synced == true ? state?.adaptiveMap?.bpm(atFrame: frame) ?? grid.bpm : grid.bpm
                return sourceBPM * display.speed
            }
            display.updateTempo(bpm)
            let ending = track.flatMap { arrangementCueTimeline(deck: deck, track: $0) }
            display.updateEndingCue(ending.map(ArrangementEndingPresentation.init))
            let header = ending.map { timeline in
                let colour = sectionColourCaches[deck]?.aligned?.section(at: frame)?.colourHex
                return ArrangementHeaderPresentation(timeline: timeline, colour: colour)
            }
            display.updateArrangementHeader(header, markers: ending.flatMap(ArrangementWaveformMarkers.init))
        }
    }

    func deckTimeValues(_ deck: DeckID, usesStripe: Bool = true) -> DeckTimeValues {
        if usesStripe, let selection = pendingNativeSelection[deck] {
            if let preview = pendingNativeWaveforms[deck], preview.analysis.duration > 0 {
                return DeckTimeScale(analysis: preview.analysis).readout(frame: 0)
            }
            var scale = DeckTimeScale()
            scale.duration = selection.duration
            return scale.readout(frame: 0)
        }
        let scale = DeckTimeScale(analysis: track(deck)?.analysis)
        if let frame = unacceptedLoadFrame(deck) { return scale.readout(frame: frame) }
        if usesStripe, let frame = displayedStripePlayhead(deck) { return scale.readout(frame: frame) }
        return controlDisplay[deck].time(in: scale)
    }
}

@MainActor @Observable final class PlaybackControlDisplay {
    private(set) var masterBPM = 120.0
    private(set) var crossfader = 0.5
    private(set) var hasActiveDeck = false
    private let a = DeckControlDisplay()
    private let b = DeckControlDisplay()
    private let c = DeckControlDisplay()
    private let d = DeckControlDisplay()
    subscript(_ deck: DeckID) -> DeckControlDisplay {
        switch deck {
        case .a: a
        case .b: b
        case .c: c
        case .d: d
        }
    }

    func updateHeadphoneCues(_ mask: UInt32) {
        for deck in DeckID.allCases {
            self[deck].mixer.updateCue(mask & (1 << deck.transportIndex) != 0)
        }
    }

    func update(
        _ state: PlaybackSnapshot?, pendingPlay: Set<DeckID> = [], pendingTouch: (DeckID) -> Bool = { _ in false }
    ) {
        if masterBPM != (state?.masterBPM ?? 120) { masterBPM = state?.masterBPM ?? 120 }
        if crossfader != (state?.crossfader ?? 0.5) { crossfader = state?.crossfader ?? 0.5 }
        var active = false
        for deck in state?.deckIDs ?? DeckID.primary {
            let snapshot = state?[deck]
            if snapshot?.phase.active == true { active = true }
            self[deck].update(
                snapshot, needsAlignment: state?.syncButtonNeedsAlignment(deck) == true,
                pendingPlay: pendingPlay.contains(deck), pendingTouch: pendingTouch(deck))
        }
        if hasActiveDeck != active { hasActiveDeck = active }
    }
}
