import TDJCore
import Testing

@testable import TDJInterface

@Test func libraryDeckBeatPulsesOnlyForThePlayingDeckAndItsOwnGrid() throws {
    let slow = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let fast = try BeatGrid(bpm: 160, anchorFrame: 0, sampleRate: 48_000)
    #expect(LibraryDeckBeat.pulse(phase: .playing, sourceFrame: 24_000, timing: BeatTiming(fixed: slow)) == 1)
    #expect(LibraryDeckBeat.pulse(phase: .playing, sourceFrame: 24_000, timing: BeatTiming(fixed: fast)) < 0.01)
    for phase: PlaybackPhase in [.empty, .ready, .queued, .paused, .ended] {
        #expect(LibraryDeckBeat.pulse(phase: phase, sourceFrame: 24_000, timing: BeatTiming(fixed: slow)) == 0)
    }
    #expect(LibraryDeckBeat.pulse(phase: .playing, sourceFrame: 24_000, timing: nil) == 0)
}

@Test func libraryDeckBeatUsesFlexGridFrameRatherThanFixedBPM() throws {
    let fixed = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let map = BeatGridMap(
        anchors: [.init(beat: 0, frame: 0), .init(beat: 1, frame: 30_000), .init(beat: 2, frame: 48_000)],
        sampleRate: 48_000)
    let flex = BeatTiming(fixed: fixed, adaptive: map)
    #expect(LibraryDeckBeat.pulse(phase: .playing, sourceFrame: 30_000, timing: flex) == 1)
    #expect(LibraryDeckBeat.pulse(phase: .playing, sourceFrame: 30_000, timing: BeatTiming(fixed: fixed)) < 0.10)
    #expect(LibraryDeckBeat.pulse(phase: .playing, sourceFrame: .nan, timing: flex) == 0)
}

@Test func protectedLoadLetterUsesBeatPulseAndHonoursReducedMotion() {
    #expect(LibraryDeckBeat.protectionOpacity(phase: .playing, strength: 1, reduceMotion: false) == 1)
    #expect(LibraryDeckBeat.protectionOpacity(phase: .playing, strength: 0, reduceMotion: false) == 0.48)
    #expect(LibraryDeckBeat.protectionOpacity(phase: .queued, strength: 0, reduceMotion: false) == 1)
    #expect(LibraryDeckBeat.protectionOpacity(phase: .playing, strength: 0, reduceMotion: true) == 1)
    for phase: PlaybackPhase in [.empty, .ready, .paused, .ended] {
        #expect(LibraryDeckBeat.protectionOpacity(phase: phase, strength: 1, reduceMotion: false) == 0)
    }
}

@Test(arguments: [640.0, 960, 1300])
func selectedPlaylistReservesRoomForTheSameTrackDetail(width: Double) {
    let before = PlaylistBrowserColumns(available: width, showsDetail: false)
    #expect(before.detail == 0)
    #expect(before.playlists == before.songs)
    let selected = PlaylistBrowserColumns(available: width, showsDetail: true)
    #expect(selected.detail > 0 && selected.songs == selected.detail)
    #expect(abs(selected.playlists + selected.songs + selected.detail - width) < 0.001)
    #expect(selected.playlists < before.playlists)
}
