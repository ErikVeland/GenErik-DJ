import Foundation
import Testing
@testable import TDJCore
@testable import TDJInterface

@Test @MainActor func occupiedHotcuePadPreviewsUntilItsOwnRelease() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = AudioAnalysis(
        implementation: "hotcue-fixture", configurationID: "fixture", contentSHA256: String(repeating: "a", count: 64),
        sampleRate: 8000, frameCount: 32000, channelCount: 2, waveformFramesPerBin: 80, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Hotcue fixture", mediaFilename: "fixture.wav", analysis: analysis)
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let playback = try PlaybackController(offline: true, sampleRate: 8000)
    let model = try ReplicaModel(root: root, playback: playback, automaticTraktorSources: [])
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.2, count: 64000), sampleRate: 8000)
    try await playback.load(track: track, store: store, deck: .a, preparedAsset: asset, synced: true)
    model.loaded[.a] = track.id
    model.refreshPlayback()
    let cue = track.analysis.sampleRate + 87.25
    let replacement = cue + track.analysis.sampleRate
    model.performance.cues[track.id] = [0: .init(frame: cue), 1: .init(frame: replacement)]
    model.pressHotcuePad(slot: 0, deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.sourceFrame == cue)
    #expect(model.playbackSnapshot?.a.touchActive == true)
    let play = DeckPlaybackButton(model: model, deck: .a).presentation
    #expect(play.action == .play && !play.highlighted)
    _ = model.playback.core.renderOffline(frames: 1024)
    model.refreshPlayback()
    #expect((model.playbackSnapshot?.a.sourceFrame ?? 0) > cue)

    model.pressHotcuePad(slot: 1, deck: .a)
    await model.playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.sourceFrame == replacement)
    #expect(!model.finishHotcuePad(slot: 0, deck: .a))
    #expect(model.playbackSnapshot?.a.phase == .playing)
    #expect(model.finishHotcuePad(slot: 1, deck: .a))
    #expect(model.playbackSnapshot?.a.phase == .paused)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.sourceFrame == replacement)

    model.pressHotcuePad(slot: 0, deck: .a)
    await model.playback.flushSourcePreparations()
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    let beforePlay = try #require(model.playbackSnapshot)
    model.pressPlay(deck: .a, vinylStop: false)
    #expect(model.playbackSnapshot?.a.phase == .playing)
    #expect(model.playbackSnapshot?.a.touchActive == false)
    #expect(model.playbackSnapshot?.a.sourceFrame == beforePlay.a.sourceFrame)
    #expect(model.playbackSnapshot?.masterBeat == beforePlay.masterBeat)
    #expect(!model.finishHotcuePad(slot: 0, deck: .a))
    let generation = try #require(playback.generations[.a])
    for synced in [false, true] {
        try playback.core.setSync(synced, deck: .a, generation: generation)
        playback.core.processControlsWhileIdle()
        for size in [0.25, 0.5, 1, 4] {
            model.performance.quantize = size
            _ = playback.core.renderOffline(frames: 73)
            model.refreshPlayback()
            let before = try #require(model.playbackSnapshot)
            model.pressHotcuePad(slot: 1, deck: .a)
            model.refreshPlayback()
            let after = try #require(model.playbackSnapshot)
            #expect(after.a.phase == .playing && after.a.synced == synced)
            #expect(after.a.sourceFrame == replacement && !after.a.jumpPending)
            #expect(after.masterBeat == before.masterBeat)
            #expect(!model.finishHotcuePad(slot: 1, deck: .a))
            #expect(model.playbackSnapshot?.a.sourceFrame == replacement)
        }
    }
    try playback.perform(.loop, deck: .a, value: 12000, end: 20000)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(model.playbackSnapshot?.a.loopEnabled == true)
    model.pressHotcuePad(slot: 0, deck: .a)
    #expect(model.playbackSnapshot?.a.sourceFrame == 12000)
    #expect(!model.finishHotcuePad(slot: 0, deck: .a))
    let looped = try #require(model.playbackSnapshot?.a)
    #expect(looped.phase == .playing && looped.loopEnabled && !looped.jumpPending)
    #expect(looped.sourceFrame == 12000 && looped.loopStart == 12000 && looped.loopEnd == 20000)
    await model.finishForShutdown()
}
