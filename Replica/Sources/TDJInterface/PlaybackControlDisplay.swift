import Observation
import TDJCore

struct WaveformTransportDisplay: Equatable {
    let generation: UInt64
    let phase: PlaybackPhase
    let followsPlayback: Bool
    let adaptiveMap: BeatGridMap?
    let loop: Range<Double>?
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
    func update(_ state: DeckMixerSnapshot?) {
        if volume != (state?.volume ?? 1) { volume = state?.volume ?? 1 }
        if low != (state?.low ?? 1) { low = state?.low ?? 1 }
        if mid != (state?.mid ?? 1) { mid = state?.mid ?? 1 }
        if high != (state?.high ?? 1) { high = state?.high ?? 1 }
        if cue != (state?.cue ?? false) { cue = state?.cue ?? false }
        if filterX != (state?.filterX ?? 0) { filterX = state?.filterX ?? 0 }
        if filterY != (state?.filterY ?? 0) { filterY = state?.filterY ?? 0 }
        if filterEnabled != (state?.filterEnabled ?? false) { filterEnabled = state?.filterEnabled ?? false }
    }
}

@MainActor @Observable final class DeckControlDisplay {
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
    @ObservationIgnored private(set) var waveformStartFrame: Double = 0
    let mixer = MixerControlDisplay()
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
                followsPlayback: $0.phase == .playing && !$0.touchActive && !pendingTouch,
                adaptiveMap: $0.adaptiveMap, loop: bounds)
        }
        if waveformTransport != waveform { waveformTransport = waveform }
        if fluxEnabled != (state?.fluxEnabled ?? false) { fluxEnabled = state?.fluxEnabled ?? false }
        if self.needsAlignment != needsAlignment { self.needsAlignment = needsAlignment }
        mixer.update(state?.mixer)
    }
}

@MainActor @Observable final class PlaybackControlDisplay {
    private(set) var masterBPM = 120.0
    private(set) var crossfader = 0.5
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
    func update(
        _ state: PlaybackSnapshot?, pendingPlay: Set<DeckID> = [], pendingTouch: (DeckID) -> Bool = { _ in false }
    ) {
        if masterBPM != (state?.masterBPM ?? 120) { masterBPM = state?.masterBPM ?? 120 }
        if crossfader != (state?.crossfader ?? 0.5) { crossfader = state?.crossfader ?? 0.5 }
        for deck in state?.deckIDs ?? DeckID.primary {
            self[deck].update(
                state?[deck], needsAlignment: state?.syncButtonNeedsAlignment(deck) == true,
                pendingPlay: pendingPlay.contains(deck), pendingTouch: pendingTouch(deck))
        }
    }
}
