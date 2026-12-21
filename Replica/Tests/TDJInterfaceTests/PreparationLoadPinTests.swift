import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

private final class PinTestBarrier: @unchecked Sendable {
    private let entered = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    private let released = AsyncStream<Void>.makeStream()
    private let lock = NSLock()
    private var expired = false
    func hold() async {
        entered.continuation.yield(())
        for await _ in released.stream {}
    }
    func waitUntilEntered() async -> Bool {
        for await _ in entered.stream { return true }
        return false
    }
    func open(expired: Bool = false) {
        lock.withLock { self.expired = self.expired || expired }
        entered.continuation.finish()
        released.continuation.finish()
    }
    var timedOut: Bool { lock.withLock { expired } }
    func watchdog() -> Task<Void, Never> {
        Task.detached(priority: .background) {
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            self.open(expired: true)
        }
    }
}

private func pinTestWAV(_ file: URL, sample: UInt8, frameCount: Int) throws {
    var data = Data()
    let byteCount = frameCount * 4
    func text(_ value: String) { data.append(contentsOf: value.utf8) }
    func word(_ value: UInt16) {
        var value = value.littleEndian
        withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
    }
    func long(_ value: UInt32) {
        var value = value.littleEndian
        withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
    }
    text("RIFF")
    long(UInt32(36 + byteCount))
    text("WAVEfmt ")
    long(16)
    word(1)
    word(2)
    long(48000)
    long(192000)
    word(4)
    word(16)
    text("data")
    long(UInt32(byteCount))
    data.append(Data(repeating: sample, count: byteCount))
    try data.write(to: file)
}

@MainActor private func pinTestFixture(
    frameCount: Int = 48_000, streaming: Bool = false,
    prepareA: (inout Track) throws -> Void = { _ in }
) throws -> (model: ReplicaModel, root: URL, a: Track, b: Track) {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = try WorkspaceStore(root: root)
    func track(_ name: String, sample: UInt8, bpm: Double) throws -> Track {
        let file = store.mediaDirectory.appendingPathComponent(name + ".wav")
        try pinTestWAV(file, sample: sample, frameCount: frameCount)
        let analysis = AudioAnalysis(
            implementation: "Synthetic pin test", configurationID: "pin-synthetic",
            contentSHA256: try AudioAnalyzer.sha256(url: file), sampleRate: 48000, frameCount: Int64(frameCount),
            channelCount: 2,
            waveformFramesPerBin: 512,
            waveform: Array(repeating: WaveformBin(minimum: 0, maximum: 0, rms: 0), count: (frameCount + 511) / 512),
            bpm: bpm, beatAnchorFrame: 0, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        return try Track(title: name, mediaFilename: name + ".wav", analysis: analysis)
    }
    var a = try track("pin-a", sample: 1, bpm: 110)
    a.musicLibrarySources = [.init(platform: .iosMusic, persistentID: "4660")]
    try prepareA(&a)
    let b = try track("pin-b", sample: 2, bpm: 130)
    var library = LibrarySnapshot()
    library.tracks = [a, b]
    _ = try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true, streamingPlayback: streaming))
    return (model, root, a, b)
}

@MainActor private func pinTestCatalogue(_ model: ReplicaModel) async throws {
    let xml =
        "<NML VERSION=\"17\"><HEAD PROGRAM=\"Traktor DJ\"/><COLLECTION ENTRIES=\"1\"><ENTRY><ITUNES PERSISTENT_ID=\"0000000000001234\" PLAYTIME=\"1000\"/><TEMPO BPM=\"120\"/><MUSICAL_KEY VALUE=\"0\"/><CUE_V2 TYPE=\"4\" START=\"0\" HOTCUE=\"-1\"/><CUE_V2 TYPE=\"0\" START=\"500\" HOTCUE=\"2\"/></ENTRY></COLLECTION></NML>"
    let file = model.store.root.appendingPathComponent("pin-reference.nml")
    try Data(xml.utf8).write(to: file)
    _ = try await model.service.importTraktorCollection(url: file)
}

@MainActor private func pinTestLoad(_ model: ReplicaModel, _ track: Track, _ deck: DeckID = .a) async {
    model.load(trackID: track.id, deck: deck)
    await model.playbackLoads?.value
    model.refreshPlayback()
}

private func pinTestGrid(_ bpm: Double) throws -> BeatGrid { try BeatGrid(bpm: bpm, anchorFrame: 0, sampleRate: 48000) }

@Test @MainActor func waveformGridTapKeepsTheArchivedRecordOnA48kTrack() async throws {
    let fixture = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let track = fixture.b
    await pinTestLoad(model, track)
    model.cancelMagneticGridPreparation(deck: .a)
    let rate = track.analysis.sampleRate
    let original = try BeatGrid(bpm: 120, anchorFrame: rate / 44_100, sampleRate: rate)
    model.saveGrid(original, deck: .a)
    let cue = 1000.25
    model.jump(cue, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    let span = model.waveformZoomSeconds(deck: .a) * rate
    let touch = SurfacePoint(id: 1, x: 0.4, y: 0.75)
    let session = WaveformGestureSession()
    session.handle(.init(phase: .began, points: [touch], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .ended, points: [touch], ending: [1], referenceWidth: 936),
        model: model, deck: .a, span: span)
    let edited = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(abs(edited.anchorFrame * 44_100 / rate - 22_051) < 0.000001)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    await model.flushWrites()
    #expect(model.library.track(id: track.id)?.grid == edited)
    await pinTestLoad(model, track)
    #expect(model.playback.core.snapshot()?.a.grid == edited)
    await model.finishForShutdown()
}

@Test(arguments: [(30.9, 6693.0), (-30.9, 13_308.0)]) @MainActor
func shortGridDragKeepsTheArchivedRecordOnA48kTrack(points: Double, recordFrame: Double) async throws {
    let fixture = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let track = fixture.b
    await pinTestLoad(model, track)
    model.cancelMagneticGridPreparation(deck: .a)
    let rate = track.analysis.sampleRate
    let original = try BeatGrid(bpm: 120, anchorFrame: 10_001.0 / 44_100 * rate, sampleRate: rate)
    model.saveGrid(original, deck: .a)
    let cue = 1000.25
    model.jump(cue, deck: .a, quantized: false)
    model.toggleGridEditing(deck: .a)
    let session = WaveformGestureSession()
    let span = 4 * original.framesPerBeat
    let width = 800.0
    let start = SurfacePoint(id: 1, x: 320 / width, y: 0.5)
    let end = SurfacePoint(id: 1, x: (320 + points) / width, y: 0.5)
    session.handle(.init(phase: .began, points: [start], ending: []), model: model, deck: .a, span: span)
    session.handle(.init(phase: .moved, points: [end], ending: []), model: model, deck: .a, span: span)
    #expect(model.gridGestureDraft[.a] != nil)
    #expect(model.playback.core.snapshot()?.a.grid == original)
    session.handle(.init(phase: .ended, points: [end], ending: [1], referenceWidth: width),
        model: model, deck: .a, span: span)
    let edited = try #require(model.playback.core.snapshot()?.a.grid)
    #expect(edited.bpm == original.bpm)
    #expect(abs(edited.anchorFrame * 44_100 / rate - recordFrame) < 0.000001)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == cue)
    await model.flushWrites()
    await pinTestLoad(model, track)
    #expect(model.playback.core.snapshot()?.a.grid == edited)
    await model.finishForShutdown()
}

@Test @MainActor func preparationPinStaleProtectionCaptureCannotChangePlayingDeckAndReloadUsesReference() async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    try await pinTestCatalogue(f.model)
    let capturedProtection = Set(f.model.loaded.values)
    #expect(capturedProtection.isEmpty)
    await pinTestLoad(f.model, f.a)
    f.model.pressPlay(deck: .a)
    _ = f.model.playback.core.renderOffline(frames: 256)
    #expect(f.model.playback.core.snapshot()?.a.phase == .playing)
    let staged = try await f.model.service.reuseTraktorPreparationForExistingTracks(
        preservePreparationFor: capturedProtection)
    f.model.adoptLibrary(staged)
    #expect(staged.tracks.first { $0.id == f.a.id }?.preparation.grid?.bpm == 110)
    #expect(staged.tracks.first { $0.id == f.a.id }?.grid?.bpm == 120)
    #expect(staged.tracks.first { $0.id == f.a.id }?.traktorPreparation?.normalized.grid?.bpm == 120)
    #expect(f.model.grid(.a)?.bpm == 110)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 110)
    f.model.playback.stopAudio()
    f.model.refreshPlayback()
    await pinTestLoad(f.model, f.a)
    #expect(f.model.grid(.a)?.bpm == 120)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 120)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinQueuedLoadKeepsGridAfterItsSaveClearsTheDraft() async throws {
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    f.model.playbackLoads = Task { await gate.hold() }
    try #require(await gate.waitUntilEntered())
    f.model.load(trackID: f.a.id, deck: .a)
    let edited = try pinTestGrid(137)
    f.model.saveGrid(edited, deck: .a)
    await f.model.preparationWrites?.value
    #expect(f.model.gridDraft[.a] == nil)
    #expect(f.model.preparingPlayback.contains(.a))
    gate.open()
    await f.model.playbackLoads?.value
    #expect(!gate.timedOut)
    #expect(f.model.grid(.a) == edited)
    #expect(f.model.playback.core.snapshot()?.a.grid == edited)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinDecodedLoadReconcilesAnEditWhosePersistenceAlreadyFinished() async throws {
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    f.model.playback.loadCheckpoint = { checkpoint in if case .decoded = checkpoint { await gate.hold() } }
    f.model.load(trackID: f.a.id, deck: .a)
    try #require(await gate.waitUntilEntered())
    let edited = try pinTestGrid(137)
    f.model.saveGrid(edited, deck: .a)
    await f.model.preparationWrites?.value
    #expect(f.model.gridDraft[.a] == nil)
    #expect(f.model.preparingPlayback.contains(.a))
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    #expect(!gate.timedOut)
    #expect(f.model.grid(.a) == edited)
    #expect(f.model.playback.core.snapshot()?.a.grid == edited)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinGridQueueRejectionAfterAcceptanceKeepsActualNewIdentity() async throws {
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    await pinTestLoad(f.model, f.a)
    let previousGeneration = f.model.playback.generations[.a]
    var acceptedGeneration: UInt64?
    var queueWasFull = false
    f.model.playback.loadCheckpoint = { checkpoint in
        switch checkpoint {
        case .decoded: await gate.hold()
        case .submitted: break
        case .accepted(let generation):
            acceptedGeneration = generation
            for _ in 0..<256 {
                do { try f.model.playback.core.setMasterBPM(120) } catch TransportError.queueFull {
                    queueWasFull = true
                    break
                }
            }
        }
    }
    f.model.load(trackID: f.b.id, deck: .a)
    try #require(await gate.waitUntilEntered())
    f.model.saveGrid(try pinTestGrid(137), deck: .a)
    await f.model.preparationWrites?.value
    #expect(f.model.gridDraft[.a] == nil)
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    #expect(!gate.timedOut && queueWasFull)
    #expect(acceptedGeneration != nil && acceptedGeneration != previousGeneration)
    #expect(f.model.loaded[.a] == f.b.id)
    #expect(f.model.track(.a)?.id == f.b.id)
    #expect(f.model.playback.core.snapshot()?.a.generation == acceptedGeneration)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 130)
    #expect(f.model.grid(.a)?.bpm == 130)
    #expect(!f.model.preparingPlayback.contains(.a))
    #expect(!f.model.status.isEmpty)
    await f.model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func preparationPinObsoleteAcceptedLoadIsRestoredWhenLatestReplacementFails(freezeOnLoad: Bool) async throws {
    let f = try pinTestFixture()
    f.model.performance.freezeOnLoad = freezeOnLoad
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    var acceptedGeneration: UInt64?
    f.model.playback.loadCheckpoint = { checkpoint in
        if case .accepted(let generation) = checkpoint {
            acceptedGeneration = generation
            await gate.hold()
        }
    }
    f.model.load(trackID: f.a.id, deck: .a)
    try #require(await gate.waitUntilEntered())
    f.model.load(trackID: f.b.id, deck: .a)
    try FileManager.default.removeItem(at: f.model.store.mediaDirectory.appendingPathComponent(f.b.mediaFilename))
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    #expect(!gate.timedOut)
    #expect(f.model.loaded[.a] == f.a.id)
    #expect(f.model.track(.a)?.id == f.a.id)
    #expect(f.model.playback.core.snapshot()?.a.generation == acceptedGeneration)
    #expect(f.model.grid(.a)?.bpm == 110)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 110)
    #expect(!f.model.preparingPlayback.contains(.a))
    #expect(f.model.frozen.contains(.a) == freezeOnLoad)
    #expect(f.model.usesSuperSlicer(deck: .a, enabled: true) != freezeOnLoad)
    #expect(f.model.trackLoadFailures[.a]?.contains(f.b.title) == true)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinTwoPlayingDecksKeepIndependentGridsAfterOneDeckEdit() async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    await pinTestLoad(f.model, f.a, .a)
    await pinTestLoad(f.model, f.a, .b)
    for deck in DeckID.primary {
        try f.model.playback.setSync(false, deck: deck)
        f.model.pressPlay(deck: deck)
    }
    _ = f.model.playback.core.renderOffline(frames: 256)
    #expect(f.model.playback.core.snapshot()?.a.phase == .playing)
    #expect(f.model.playback.core.snapshot()?.b.phase == .playing)
    f.model.saveGrid(try pinTestGrid(117), deck: .a)
    await f.model.preparationWrites?.value
    #expect(f.model.grid(.a)?.bpm == 117)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 117)
    #expect(f.model.grid(.b)?.bpm == 110)
    #expect(f.model.playback.core.snapshot()?.b.grid?.bpm == 110)
    #expect(f.model.library.tracks.first { $0.id == f.a.id }?.grid?.bpm == 117)
    await f.model.finishForShutdown()
}

@Test(arguments: [false, true])
@MainActor func preparationPinManualGridEditReachesBothLoadedCopies(playing: Bool) async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    await pinTestLoad(f.model, f.a, .a)
    await pinTestLoad(f.model, f.a, .b)
    let playback = f.model.playback
    f.model.beatLockEnabled = false
    for deck in DeckID.primary { try playback.setSync(true, deck: deck) }
    f.model.pressPlay(deck: .a)
    if playing { f.model.pressPlay(deck: .b) }
    _ = playback.core.renderOffline(frames: 256)
    f.model.refreshPlayback()
    let before = try #require(playback.core.snapshot())
    try #require(before.a.phase == .playing && before.a.synced && before.b.synced)
    try #require(playing ? before.b.phase == .playing : before.b.phase == .ready)
    let grid = try pinTestGrid(137)
    f.model.saveGrid(grid, deck: .a, edit: .tempoFit)
    await playback.flushSourcePreparations()
    await f.model.preparationWrites?.value
    let after = try #require(playback.core.snapshot())
    #expect(after.masterBPM == before.masterBPM)
    #expect(after.a.grid == grid && after.b.grid == grid)
    #expect(f.model.grid(.a) == grid && f.model.grid(.b) == grid)
    #expect(after.b.phase == before.b.phase && after.b.generation == before.b.generation)
    if playing {
        #expect(abs(after.b.speed - before.masterBPM / 137) < 1e-9)
    } else {
        #expect(after.b.sourceFrame == before.b.sourceFrame)
    }
    await f.model.finishForShutdown()
}

@Test(arguments: DeckID.primary)
@MainActor func preparationPinMasterGridTempoFitKeepsTheOtherSyncedTrackRunning(master: DeckID) async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    let follower = master.opposite
    f.model.beatLockEnabled = false
    await pinTestLoad(f.model, f.a, master)
    let playback = f.model.playback
    try playback.setSync(true, deck: master)
    f.model.pressPlay(deck: master)
    _ = playback.core.renderOffline(frames: 256)

    await pinTestLoad(f.model, f.b, follower)
    try playback.setSync(true, deck: follower)
    f.model.pressPlay(deck: follower)
    _ = playback.core.renderOffline(frames: 256)
    f.model.refreshPlayback()
    let before = try #require(playback.core.snapshot())
    try #require(before[master].phase == .playing && before[master].synced)
    try #require(before[follower].phase == .playing && before[follower].synced)
    #expect(before.masterBPM == 110)

    f.model.correctTempo(deck: master, factor: 2)
    await f.model.preparationWrites?.value
    let after = try #require(playback.core.snapshot())
    #expect(after[master].grid?.bpm == 220 && f.model.grid(master)?.bpm == 220)
    #expect(after[follower].sourceFrame == before[follower].sourceFrame)
    #expect(after[follower].speed == before[follower].speed)
    #expect(after[follower].phase == .playing && after[follower].synced)
    #expect(after[follower].grid == before[follower].grid && f.model.grid(follower)?.bpm == 130)
    #expect(after.masterBPM == before.masterBPM && after.masterBeat == before.masterBeat)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinSameTrackPreparingDeckReceivesTheLatestManualGrid() async throws {
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    await pinTestLoad(f.model, f.a, .a)
    f.model.playback.loadCheckpoint = { checkpoint in if case .decoded = checkpoint { await gate.hold() } }
    f.model.load(trackID: f.a.id, deck: .b)
    try #require(await gate.waitUntilEntered())
    f.model.saveGrid(try pinTestGrid(117), deck: .a)
    await f.model.preparationWrites?.value
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    #expect(!gate.timedOut)
    for deck in DeckID.primary {
        #expect(f.model.grid(deck)?.bpm == 117)
        #expect(f.model.playback.core.snapshot()?[deck].grid?.bpm == 117)
    }
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinCancellingHeldGridPreviewRevealsCommittedPreparation() async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    await pinTestLoad(f.model, f.a)
    let committed = try pinTestGrid(117)
    f.model.saveGrid(committed, deck: .a)
    await f.model.preparationWrites?.value
    f.model.editing.insert(.a)
    let session = WaveformGestureSession()
    let began = SurfacePoint(id: 1, x: 0.25, y: 0.5)
    let moved = SurfacePoint(id: 1, x: 0.35, y: 0.5)
    session.handle(.init(phase: .began, points: [began], ending: []), model: f.model, deck: .a, span: 48000)
    session.handle(.init(phase: .moved, points: [moved], ending: []), model: f.model, deck: .a, span: 48000)
    #expect(f.model.gridGestureDraft[.a] != nil && f.model.gridInspectionTiming(.a)?.fixed != committed)
    try await pinTestCatalogue(f.model)
    f.model.adoptLibrary(try await f.model.service.reuseTraktorPreparationForExistingTracks())
    session.handle(.init(phase: .cancelled, points: [moved], ending: [1]), model: f.model, deck: .a, span: 48000)
    #expect(f.model.gridGestureDraft[.a] == nil)
    #expect(f.model.grid(.a) == committed)
    #expect(f.model.playback.core.snapshot()?.a.grid == committed)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinPreparingKeyEditAndCueDeletionSurviveLoadAndReplay() async throws {
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    try await pinTestCatalogue(f.model)
    f.model.adoptLibrary(try await f.model.service.reuseTraktorPreparationForExistingTracks())
    f.model.playback.loadCheckpoint = { checkpoint in if case .decoded = checkpoint { await gate.hold() } }
    f.model.load(trackID: f.a.id, deck: .a)
    try #require(await gate.waitUntilEntered())
    #expect(f.model.performance.cues[f.a.id]?[2] != nil)
    var preparation = try #require(f.model.track(.a)?.preparation)
    let editedKey = MusicalKey(tonic: 2, mode: .minor)
    preparation.correctedKey = editedKey
    f.model.adoptLibrary(try await f.model.service.updatePreparation(trackID: f.a.id, preparation: preparation))
    f.model.cue(slot: 2, deck: .a, delete: true)
    #expect(f.model.track(.a)?.key == editedKey)
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    await f.model.flushPerformanceWrites()
    #expect(!gate.timedOut)
    #expect(f.model.track(.a)?.key == editedKey)
    #expect(f.model.performance.cues[f.a.id]?[2] == nil)
    let saved = try PerformancePreparation.load(from: f.root.appendingPathComponent("performance.json"))
    #expect(saved.cues[f.a.id]?[2] == nil)
    #expect(saved.traktorCueHistory?[f.a.id]?.previouslyImportedSlots.contains(2) == true)
    await pinTestLoad(f.model, f.a)
    #expect(f.model.track(.a)?.key == editedKey)
    #expect(f.model.performance.cues[f.a.id]?[2] == nil)
    await f.model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func preparationPinReloadDoesNotPublishUnchangedCues(withTraktor: Bool) async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    if withTraktor {
        try await pinTestCatalogue(f.model)
        f.model.adoptLibrary(try await f.model.service.reuseTraktorPreparationForExistingTracks())
    }
    let stored = try #require(f.model.library.track(id: f.a.id))
    try #require((stored.traktorPreparation != nil) == withTraktor)
    await pinTestLoad(f.model, f.a)
    let firstLoad = try #require(f.model.loadIdentity(.a))
    let cues = f.model.performance.cues[f.a.id]
    if withTraktor { try #require(cues?[2] != nil) }
    let generation = f.model.localCueInputGeneration

    f.model.load(trackID: f.a.id, deck: .a)
    #expect(f.model.loadIdentity(.a) != firstLoad)
    #expect(f.model.localCueInputGeneration == generation)
    await f.model.playbackLoads?.value
    #expect(f.model.performance.cues[f.a.id] == cues)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinTraktorImportDoesNotWarmThePlayingPeer() async throws {
    let f = try pinTestFixture(streaming: true)
    defer { try? FileManager.default.removeItem(at: f.root) }
    try await pinTestCatalogue(f.model)
    f.model.adoptLibrary(try await f.model.service.reuseTraktorPreparationForExistingTracks())
    await pinTestLoad(f.model, f.b, .b)
    f.model.performance.cues[f.b.id] = [0: .init(frame: 1000)]
    f.model.pressPlay(deck: .b)
    _ = f.model.playback.core.renderOffline(frames: 512)
    try #require(f.model.playback.core.snapshot()?.b.phase == .playing)
    let peer = try #require(f.model.playback.generations[.b].flatMap(f.model.playback.core.asset(generation:)))
    try #require(peer.isStreamed)
    let beforeWarming = peer.nextSourceRequest
    f.model.warmCuePositions(deck: .b)
    let warmed = peer.nextSourceRequest
    try #require(warmed == beforeWarming + 1)

    await pinTestLoad(f.model, f.a)
    #expect(f.model.performance.cues[f.a.id]?[2]?.frame == 24_000)
    #expect(peer.nextSourceRequest == warmed)
    #expect(f.model.playback.core.snapshot()?.b.phase == .playing)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinTraktorReloadRejectsAChangedInvalidReference() async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    try await pinTestCatalogue(f.model)
    f.model.adoptLibrary(try await f.model.service.reuseTraktorPreparationForExistingTracks())
    await pinTestLoad(f.model, f.a)
    let token = try #require(f.model.loadIdentity(.a))
    let committed = try #require(f.model.playback.generations[.a])
    let cues = try #require(f.model.performance.cues[f.a.id])
    var library = f.model.library
    let index = try #require(library.tracks.firstIndex { $0.id == f.a.id })
    let reference = try #require(library.tracks[index].traktorPreparation)
    let value = reference.normalized
    let invalid = NormalizedTraktorPreparation(
        collectionSHA256: value.collectionSHA256, entryIndex: value.entryIndex, contentSHA256: value.contentSHA256,
        sampleRate: value.sampleRate, frameCount: value.frameCount + 1, grid: value.grid, key: value.key,
        cues: value.cues)
    library.tracks[index].traktorPreparation = .init(
        collection: reference.collection, record: reference.record, matchedSource: reference.matchedSource,
        normalized: invalid, mappingProfile: reference.mappingProfile)
    f.model.adoptLibrary(library)

    var failure: CoreError?
    let rejected = f.model.loadPreparedTrack(
        trackID: f.a.id, deck: .a, sourceURL: nil, nativeMetadata: nil, nativeLoadOwner: nil,
        onFailure: { failure = $0 as? CoreError })
    #expect(rejected == nil)
    #expect(failure == .invalidWorkspace(
        "The preparation reference does not match this track or contains unsupported positions."))
    #expect(f.model.loadIdentity(.a) == token)
    #expect(f.model.playback.generations[.a] == committed)
    #expect(f.model.performance.cues[f.a.id] == cues)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinCancelledWaitStillPublishesTheLaterNativeAcceptance() async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    await pinTestLoad(f.model, f.a)
    let old = f.model.playback.core.snapshot()?.a.generation
    var submitted: UInt64?
    f.model.playback.loadCheckpoint = { checkpoint in
        if case .submitted(let generation) = checkpoint {
            submitted = generation
            throw CancellationError()
        }
    }
    f.model.load(trackID: f.b.id, deck: .a)
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    f.model.refreshPlayback()
    #expect(submitted != nil && submitted != old)
    #expect(f.model.playback.core.snapshot()?.a.generation == submitted)
    #expect(f.model.playback.generations[.a] == submitted)
    #expect(f.model.loaded[.a] == f.b.id && f.model.track(.a)?.id == f.b.id)
    #expect(f.model.grid(.a)?.bpm == 130)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 130)
    #expect(!f.model.preparingPlayback.contains(.a))
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinLateObsoleteAcceptanceSurvivesTheLatestReplacementFailure() async throws {
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    var submitted: UInt64?
    f.model.playback.loadCheckpoint = { checkpoint in
        if case .submitted(let generation) = checkpoint {
            submitted = generation
            await gate.hold()
            throw CancellationError()
        }
    }
    f.model.load(trackID: f.a.id, deck: .a)
    try #require(await gate.waitUntilEntered())
    f.model.load(trackID: f.b.id, deck: .a)
    try FileManager.default.removeItem(at: f.model.store.mediaDirectory.appendingPathComponent(f.b.mediaFilename))
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    f.model.refreshPlayback()
    #expect(!gate.timedOut)
    #expect(f.model.playback.core.snapshot()?.a.generation == submitted)
    #expect(f.model.loaded[.a] == f.a.id && f.model.track(.a)?.id == f.a.id)
    #expect(f.model.grid(.a)?.bpm == 110)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 110)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinHeldGridContactCannotWriteIntoASameTrackReload() async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    await pinTestLoad(f.model, f.a)
    let old = f.model.playback.core.snapshot()?.a.generation
    let gesture = WaveformGestureSession()
    f.model.editing.insert(.a)
    let first = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    let moved = SurfacePoint(id: 1, x: 0.7, y: 0.5)
    gesture.handle(.init(phase: .began, points: [first], ending: []), model: f.model, deck: .a, span: 48000)
    gesture.handle(.init(phase: .moved, points: [moved], ending: []), model: f.model, deck: .a, span: 48000)
    try #require(f.model.gridGestureDraft[.a] != nil)
    #expect(f.model.gridDraft[.a] == nil)
    await pinTestLoad(f.model, f.a)
    #expect(f.model.playback.core.snapshot()?.a.generation != old)
    f.model.editing.insert(.a)
    let fresh = try pinTestGrid(137)
    f.model.gridDraft[.a] = fresh
    gesture.handle(.init(phase: .ended, points: [moved], ending: [1]), model: f.model, deck: .a, span: 48000)
    #expect(f.model.gridDraft[.a] == fresh)
    #expect(f.model.track(.a)?.grid?.bpm == 110)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 110)
    await f.model.preparationWrites?.value
    #expect(
        try f.model.store.load(includeWaveforms: false).tracks.first { $0.id == f.a.id }?.preparation.grid?.bpm == 110)
    f.model.gridDraft[.a] = nil
    await f.model.finishForShutdown()
}

@Test(arguments: ["unchanged", "minor", "cleared"]) @MainActor
func preparationPinLateAcceptanceRetainsManualKeyEditedBeforeCancellation(_ mode: String) async throws {
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    try await pinTestCatalogue(f.model)
    f.model.adoptLibrary(try await f.model.service.reuseTraktorPreparationForExistingTracks())
    var submitted: UInt64?
    f.model.playback.loadCheckpoint = { checkpoint in
        if case .submitted(let generation) = checkpoint {
            submitted = generation
            await gate.hold()
            throw CancellationError()
        }
    }
    f.model.load(trackID: f.a.id, deck: .a)
    try #require(await gate.waitUntilEntered())
    var edited = try #require(f.model.track(.a)?.preparation)
    let key = mode == "minor" ? MusicalKey(tonic: 2, mode: .minor) : MusicalKey(tonic: 0, mode: .major)
    let correction: MusicalKey? = mode == "cleared" ? nil : key
    if mode != "unchanged" {
        edited.correctedKey = MusicalKey(tonic: 2, mode: .minor)
        f.model.adoptLibrary(try await f.model.service.updatePreparation(trackID: f.a.id, preparation: edited))
        if mode == "cleared" {
            edited.correctedKey = nil
            f.model.adoptLibrary(try await f.model.service.updatePreparation(trackID: f.a.id, preparation: edited))
        }
    }
    #expect(f.model.track(.a)?.key == key)
    #expect(f.model.track(.a)?.preparation.correctedKey == correction)
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    f.model.refreshPlayback()
    #expect(!gate.timedOut)
    #expect(f.model.playback.core.snapshot()?.a.generation == submitted)
    #expect(f.model.loaded[.a] == f.a.id)
    if mode != "unchanged" {
        #expect(f.model.library.tracks.first { $0.id == f.a.id }?.preparation.correctedKey == correction)
    }
    #expect(f.model.track(.a)?.key == key)
    #expect(f.model.track(.a)?.preparation.correctedKey == correction)
    await f.model.finishForShutdown()
}

@Test(arguments: ["plain-submitted", "imported-submitted", "plain-accepted", "imported-accepted"]) @MainActor
func preparationPinLateAcceptanceMustReconcilePersistedManualGrid(_ cut: String) async throws {
    let imported = cut.hasPrefix("imported")
    let submittedCut = cut.hasSuffix("submitted")
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    if imported {
        try await pinTestCatalogue(f.model)
        f.model.adoptLibrary(try await f.model.service.reuseTraktorPreparationForExistingTracks())
    }
    var submitted: UInt64?
    f.model.playback.loadCheckpoint = { checkpoint in
        switch checkpoint {
        case .submitted(let generation) where submittedCut:
            submitted = generation
            await gate.hold()
            throw CancellationError()
        case .accepted(let generation) where !submittedCut:
            submitted = generation
            await gate.hold()
            throw CancellationError()
        default: break
        }
    }
    f.model.load(trackID: f.a.id, deck: .a)
    try #require(await gate.waitUntilEntered())
    let edited = try pinTestGrid(117)
    f.model.saveGrid(edited, deck: .a)
    await f.model.preparationWrites?.value
    #expect(f.model.gridDraft[.a] == nil)
    #expect(f.model.library.tracks.first { $0.id == f.a.id }?.preparation.grid == edited)
    #expect(f.model.grid(.a) == edited)
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    f.model.refreshPlayback()
    let native = try #require(f.model.playback.core.snapshot())
    print(
        "LATE_GRID_REVIEW imported=\(imported) generation=\(native.a.generation) native=\(native.a.grid?.bpm ?? 0) model=\(f.model.grid(.a)?.bpm ?? 0) saved=\(f.model.library.tracks.first { $0.id==f.a.id }?.preparation.grid?.bpm ?? 0)"
    )
    #expect(!gate.timedOut)
    #expect(native.a.generation == submitted)
    #expect(f.model.loaded[.a] == f.a.id)
    #expect(f.model.grid(.a) == native.a.grid)
    #expect(native.a.grid == edited)
    #expect(f.model.grid(.a) == edited)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinLateGridQueueFailureRetainsActualOwnershipAndSavedEdit() async throws {
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    var accepted: UInt64?
    var queueWasFull = false
    f.model.playback.loadCheckpoint = { checkpoint in
        switch checkpoint {
        case .decoded: await gate.hold()
        case .accepted(let generation):
            accepted = generation
            for _ in 0..<256 {
                do { try f.model.playback.core.setMasterBPM(120) } catch TransportError.queueFull {
                    queueWasFull = true
                    break
                }
            }
            throw CancellationError()
        default: break
        }
    }
    f.model.load(trackID: f.a.id, deck: .a)
    try #require(await gate.waitUntilEntered())
    let edited = try pinTestGrid(117)
    f.model.saveGrid(edited, deck: .a)
    await f.model.preparationWrites?.value
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    f.model.refreshPlayback()
    #expect(!gate.timedOut && queueWasFull)
    #expect(f.model.loaded[.a] == f.a.id)
    #expect(f.model.playback.core.snapshot()?.a.generation == accepted)
    #expect(f.model.gridDraft[.a] == nil)
    #expect(f.model.grid(.a)?.bpm == 110)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 110)
    #expect(f.model.library.tracks.first { $0.id == f.a.id }?.preparation.grid == edited)
    #expect(!f.model.status.isEmpty)
    await pinTestLoad(f.model, f.a)
    #expect(f.model.grid(.a) == edited)
    #expect(f.model.playback.core.snapshot()?.a.grid == edited)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinLateGridSurvivesObsoleteAcceptanceAndReplacementFailure() async throws {
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    var submitted: UInt64?
    f.model.playback.loadCheckpoint = { checkpoint in
        if case .submitted(let generation) = checkpoint {
            submitted = generation
            await gate.hold()
            throw CancellationError()
        }
    }
    f.model.load(trackID: f.a.id, deck: .a)
    try #require(await gate.waitUntilEntered())
    let edited = try pinTestGrid(117)
    f.model.saveGrid(edited, deck: .a)
    await f.model.preparationWrites?.value
    f.model.load(trackID: f.b.id, deck: .a)
    try FileManager.default.removeItem(at: f.model.store.mediaDirectory.appendingPathComponent(f.b.mediaFilename))
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    f.model.refreshPlayback()
    #expect(!gate.timedOut)
    #expect(f.model.loaded[.a] == f.a.id)
    #expect(f.model.playback.core.snapshot()?.a.generation == submitted)
    #expect(f.model.grid(.a) == edited)
    #expect(f.model.playback.core.snapshot()?.a.grid == edited)
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinLateGridForPreparingTwinKeepsPlayingDeckRunning() async throws {
    let f = try pinTestFixture()
    let gate = PinTestBarrier()
    let watchdog = gate.watchdog()
    defer {
        gate.open()
        watchdog.cancel()
        try? FileManager.default.removeItem(at: f.root)
    }
    await pinTestLoad(f.model, f.a, .a)
    f.model.pressPlay(deck: .a)
    _ = f.model.playback.core.renderOffline(frames: 256)
    f.model.playback.loadCheckpoint = { checkpoint in
        if case .submitted = checkpoint {
            await gate.hold()
            throw CancellationError()
        }
    }
    f.model.load(trackID: f.a.id, deck: .b)
    try #require(await gate.waitUntilEntered())
    let edited = try pinTestGrid(117)
    f.model.saveGrid(edited, deck: .a)
    await f.model.preparationWrites?.value
    gate.open()
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    f.model.refreshPlayback()
    #expect(!gate.timedOut)
    #expect(f.model.playback.core.snapshot()?.a.phase == .playing)
    for deck in DeckID.allCases {
        let grid = deck == .a || deck == .b ? edited : nil
        #expect(f.model.grid(deck) == grid)
        #expect(f.model.playback.core.snapshot()?[deck].grid == grid)
    }
    await f.model.finishForShutdown()
}

@Test @MainActor func preparationPinConfirmedGridRejectsAnObsoleteNativeGeneration() async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    await pinTestLoad(f.model, f.a)
    let old = try #require(f.model.playback.generations[.a])
    await pinTestLoad(f.model, f.b)
    var committed = false
    #expect(throws: TransportError.stale) {
        try f.model.playback.reconcileGrid(pinTestGrid(117), deck: .a, generation: old) { committed = true }
    }
    #expect(!committed)
    #expect(f.model.loaded[.a] == f.b.id)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 130)
    await f.model.finishForShutdown()
}

@Test(arguments: [false, true])
@MainActor func preparationPinConfirmedGridSurvivesColdSourcePreparation(twin: Bool) async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent("streamed.wav"))
    let analysis = AudioAnalysis(
        implementation: "Synthetic streamed grid", configurationID: "fixture",
        contentSHA256: try AudioAnalyzer.sha256(url: source), sampleRate: 44100, frameCount: 705600, channelCount: 2,
        waveformFramesPerBin: 441, waveform: [], bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil,
        keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Synthetic streamed grid", mediaFilename: "streamed.wav", analysis: analysis)
    let playback = try PlaybackController(offline: true, streamingPlayback: true)
    try await playback.load(track: track, store: store, deck: .a)
    let generation = try #require(playback.generations[.a])
    var peers: [DeckID: UInt64] = [:]
    if twin {
        try await playback.load(track: track, store: store, deck: .b)
        let peerGeneration: UInt64 = try #require(playback.generations[.b])
        peers[.b] = peerGeneration
    }
    try playback.play(.a)
    await playback.flushSourcePreparations()
    _ = playback.core.renderOffline(frames: 256)
    try #require(playback.core.snapshot()?.a.phase == .playing)
    try playback.core.configureMaximumOutputFrames(65536)
    let before = playback.sourcePreparationRequests
    let grid = try BeatGrid(bpm: 15, anchorFrame: 0, sampleRate: 44100)
    var commits = 0
    try playback.reconcileGrid(grid, deck: .a, generation: generation, peers: peers) { commits += 1 }
    await playback.flushSourcePreparations()
    #expect(playback.sourcePreparationRequests > before)
    #expect(playback.sourcePreparationFailures == 0)
    #expect(commits == 1)
    #expect(playback.core.snapshot()?.a.grid == grid)
    if twin { #expect(playback.core.snapshot()?.b.grid == grid && playback.core.snapshot()?.b.sourceFrame == 0) }
    #expect(!playback.core.streamingSummary().continuityFailed)
    playback.stopAudio()
}

@Test @MainActor func preparationPinConfirmedGridDoesNotPublishANativeRejection() async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    await pinTestLoad(f.model, f.a)
    let generation = try #require(f.model.playback.generations[.a])
    let rejected = f.model.playback.rejectedCommandCount
    var committed = false
    try f.model.playback.reconcileGrid(pinTestGrid(1), deck: .a, generation: generation) { committed = true }
    #expect(!committed)
    #expect(f.model.playback.rejectedCommandCount == rejected + 1)
    #expect(f.model.playback.core.snapshot()?.a.generation == generation)
    #expect(f.model.playback.core.snapshot()?.a.grid?.bpm == 110)
    #expect(f.model.grid(.a)?.bpm == 110)
    await f.model.finishForShutdown()
}

@Test(arguments: [(false, false), (true, false), (false, true)])
@MainActor func s4MK2GridExitWaitsForAColdWriteOnBothCopies(scenario: (Bool, Bool)) async throws {
    let (reopen, numbered) = scenario
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent("s4.wav"))
    let analysis = AudioAnalysis(
        implementation: "S4 shared grid fixture", configurationID: "fixture",
        contentSHA256: try AudioAnalyzer.sha256(url: source), sampleRate: 44_100, frameCount: 705_600, channelCount: 2,
        waveformFramesPerBin: 441, waveform: [], bpm: 120, beatAnchorFrame: 88_200, tempoConfidence: 1, key: nil,
        keyConfidence: 0, chroma: [], timbre: [])
    var track = try Track(title: "S4 shared grid", mediaFilename: "s4.wav", analysis: analysis)
    track.preparation = .init(grid: try BeatGrid(bpm: 120, anchorFrame: 88_200, sampleRate: 44_100), gridIsManual: true)
    track.preparation.gridMode = .fixed
    var library = LibrarySnapshot()
    library.tracks = [track]
    _ = try store.save(library)
    let playback = try PlaybackController(offline: true, streamingPlayback: true)
    let model = try ReplicaModel(root: root, playback: playback, automaticTraktorSources: [])
    await pinTestLoad(model, track)
    await pinTestLoad(model, track, .b)
    let original = try #require(playback.core.snapshot()?.a.grid)
    #expect(original.anchorFrame == 88_200)
    model.jump(88_200, deck: .a, quantized: false)
    await playback.flushSourcePreparations()
    try playback.play(.a)
    await playback.flushSourcePreparations()
    for _ in 0..<16 { _ = playback.core.renderOffline(frames: 4096) }
    model.refreshPlayback()
    try #require(model.playbackSnapshot?.a.phase == .playing)
    try playback.core.configureMaximumOutputFrames(65_536)

    model.beginS2Grid(deck: .a, anchor: false, s4: true)
    try #require(model.s2Grids[.a] != nil, Comment(rawValue: model.status))
    model.moveS2Grid(deck: .a, ticks: 32, s4PlatterHeld: false)
    let preparations = playback.sourcePreparationRequests
    model.pollS4GridWrite(.a)
    try #require(playback.gridCommandPending(for: [.a]), "The first grid write needs to await source preparation.")
    #expect(playback.sourcePreparationRequests > preparations)
    #expect(playback.core.snapshot()?.a.grid == original)
    model.moveS2Grid(deck: .a, ticks: -1, s4PlatterHeld: false)
    if numbered { model.selectS4GridBeat(deck: .a, beat: 2) }
    model.endS2Grid(deck: .a, save: true, s4: true)
    if reopen {
        model.beginS2Grid(deck: .a, anchor: false, s4: true)
        model.moveS2Grid(deck: .a, ticks: 1, s4PlatterHeld: false)
        model.endS2Grid(deck: .a, save: true, s4: true)
    }

    await playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(playback.core.snapshot()?.a.grid?.anchorFrame == 88_670)
    #expect(playback.core.snapshot()?.b.grid?.anchorFrame == 88_670)
    if numbered {
        model.settleS4GridWrites()
        await playback.flushSourcePreparations()
        model.refreshPlayback()
        #expect(playback.core.snapshot()?.a.grid?.anchorFrame == 132_770)
        #expect(playback.core.snapshot()?.b.grid?.anchorFrame == 132_770)
    }
    model.settleS4GridWrites()
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    #expect(playback.core.snapshot()?.a.grid?.anchorFrame == (numbered ? 132_755 : 88_655))
    if reopen {
        model.settleS4GridWrites()
        await playback.flushSourcePreparations()
        model.refreshPlayback()
    }
    await model.flushWrites()
    let expected = numbered ? 132_755.0 : (reopen ? 88_670.0 : 88_655.0)
    #expect(playback.core.snapshot()?.a.grid?.anchorFrame == expected)
    #expect(playback.core.snapshot()?.b.grid?.anchorFrame == expected)
    #expect(model.library.track(id: track.id)?.grid?.anchorFrame == expected)
    #expect(playback.core.snapshot()?.a.phase == .playing)
    #expect(!playback.core.streamingSummary().continuityFailed)
    #expect(model.s4ClosedGrids.isEmpty)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true])
@MainActor func s4MK2EditsTheDetectedGridOnBothCopies(oldPreparation: Bool, periodic: Bool) async throws {
    let fixture = try pinTestFixture { track in
        track.analysis.bpm = 120
        track.analysis.beatAnchorFrame = 9_600
        track.analysis.detectedDownbeatOffset = 0
        track.analysis.tempoConfidence = 0.95
        track.analysis.downbeatConfidence = 0.9
        track.analysis.barAnalysisVersion = BarStartAnalysis.version
        if !oldPreparation { track.preparation.grid = nil }
    }
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let playback = model.playback
    await pinTestLoad(model, fixture.a)
    await pinTestLoad(model, fixture.a, .b)
    let original = try #require(playback.core.snapshot()?.a.grid)
    #expect(original.anchorFrame == 9_600 && original.bpm == 120)
    #expect(model.gridPreparation(.a)?.grid?.bpm == (oldPreparation ? 110.0 : nil))
    try playback.play(.a)
    _ = playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    try #require(model.playbackSnapshot?.a.phase == .playing)

    model.beginS2Grid(deck: .a, anchor: false, s4: true)
    try #require(model.s2Grids[.a]?.original == original)
    model.moveS2Grid(deck: .a, ticks: periodic ? 32 : -1, s4PlatterHeld: false)
    if periodic {
        model.pollS4GridWrite(.a)
    } else {
        model.endS2Grid(deck: .a, save: true, s4: true)
    }
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    let saved = try #require(playback.core.snapshot()?.a.grid)
    let origin = periodic ? 9_290.0 : 8_805.0
    #expect(abs(saved.anchorFrame * 44_100 / saved.sampleRate - origin) < 0.000001)
    #expect(saved.bpm == 120)
    #expect(playback.core.snapshot()?.b.grid == saved)
    #expect(playback.core.snapshot()?.a.phase == .playing)
    model.endS2Grid(deck: .a, save: true, s4: true)
    await model.flushWrites()
    let preparation = try #require(model.library.track(id: fixture.a.id)?.preparation)
    #expect(preparation.gridIsManual && preparation.grid == saved)
    await model.finishForShutdown()
}

@Test @MainActor func s4MK2NumberedWritesCommitOnPressAndPreserveThePlatterDraft() async throws {
    let fixture = try pinTestFixture { track in
        track.preparation = .init(grid: try pinTestGrid(120), gridIsManual: true)
    }
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let playback = model.playback
    await pinTestLoad(model, fixture.a)
    model.beginS2Grid(deck: .a, anchor: false, s4: true)
    try #require(model.s2Grids[.a] != nil)
    model.moveS2Grid(deck: .a, ticks: -1, s4PlatterHeld: false)
    model.selectS4GridBeat(deck: .a, beat: 0)
    #expect(playback.core.snapshot()?.a.grid?.anchorFrame == 0)
    for expected in [24_000.0, 48_000.0] {
        model.selectS4GridBeat(deck: .a, beat: 1)
        let grid = try #require(playback.core.snapshot()?.a.grid)
        #expect(abs(grid.anchorFrame - expected) < 0.000001)
        #expect(grid.downbeatOffset == 0)
        #expect(model.s2Grids[.a]?.s4PhaseTicks == -3333)
    }
    model.endS2Grid(deck: .a, save: true, s4: true)
    let final = try #require(playback.core.snapshot()?.a.grid)
    #expect(abs(final.anchorFrame * 44_100 / 48_000 - 44_085) < 0.000001)
    #expect(playback.core.snapshot()?.a.sourceFrame == 0)
    await model.flushWrites()
    #expect(model.library.track(id: fixture.a.id)?.grid == final)
    await model.finishForShutdown()
}

@Test(arguments: [(DeckID.a, 0.5), (.b, 2)], [(false, false), (true, false), (false, true), (true, true)])
@MainActor func beatFixTempoMultiplierKeepsSoloPlaybackOrUsesThePairedClock(
    selection: (DeckID, Double), topology: (Bool, Bool)
) async throws {
    let (deck, factor) = selection
    let (controller, paired) = topology
    let other = deck.opposite
    let original = try BeatGrid(bpm: 96, anchorFrame: 4800, sampleRate: 48_000, downbeatOffset: 1)
    let fixture = try pinTestFixture(frameCount: 144_000) { track in
        track.preparation = .init(grid: original, gridIsManual: true)
    }
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let playback = model.playback
    await pinTestLoad(model, fixture.a, deck)
    await pinTestLoad(model, fixture.b, other)
    try playback.core.setMasterBPM(128)
    let active = paired ? [deck, other] : [deck]
    for id in active {
        try playback.setSync(false, deck: id)
        let generation = try #require(playback.generations[id])
        try playback.core.seek(frame: id == deck ? 34_000 : 30_000, deck: id, generation: generation)
        try playback.play(id)
    }
    _ = playback.core.renderOffline(frames: 256)
    for id in active { try playback.setSync(true, deck: id) }
    _ = playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    if controller {
        model.beginS2Grid(deck: deck, anchor: false, s4: true)
        try #require(model.s2Grids[deck]?.original == original)
        model.moveS2Grid(deck: deck, ticks: -1, s4PlatterHeld: false)
    } else {
        model.toggleGridEditing(deck: deck)
    }
    let before = try #require(playback.core.snapshot())
    try #require(before[deck].phase == .playing && before[deck].synced && before.masterBPM == 128)
    try #require(before[other].phase == (paired ? .playing : .ready) && before[other].synced)
    if controller { model.scaleS4GridTempo(deck: deck, factor: Float(factor)) } else {
        model.correctTempo(deck: deck, factor: factor)
    }
    await playback.flushSourcePreparations()
    await model.flushWrites()
    let after = try #require(playback.core.snapshot())
    let edited = try #require(after[deck].grid)
    #expect(edited.bpm == original.bpm * factor)
    #expect(edited.anchorFrame == original.anchorFrame && edited.downbeatOffset == original.downbeatOffset)
    #expect(model.library.track(id: fixture.a.id)?.grid == edited)
    #expect(after.masterBPM == (paired ? 128 : 128 * factor))
    #expect(abs(after.masterBeat - before.masterBeat) < 1e-9)
    #expect(after[other].sourceFrame == before[other].sourceFrame && after[other].grid == before[other].grid)
    if paired {
        #expect(after[deck].speed == 128 / edited.bpm)
        #expect(after[other].speed == before[other].speed)
    } else {
        #expect(after[deck].sourceFrame == before[deck].sourceFrame && after[deck].speed == before[deck].speed)
    }
    if controller { #expect(model.s2Grids[deck]?.s4PhaseTicks == -3333) }
    await model.finishForShutdown()
}

@Test(arguments: [(80.0, 0.5), (125.0, 2)])
@MainActor func beatFixTouchTempoMultiplierKeepsTheGridAtTheExclusiveBounds(
    setting: (Double, Double)
) async throws {
    let (bpm, factor) = setting
    let original = try BeatGrid(bpm: bpm, anchorFrame: 4800, sampleRate: 48_000)
    let fixture = try pinTestFixture { track in
        track.preparation = .init(grid: original, gridIsManual: true)
    }
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    await pinTestLoad(model, fixture.a)
    let before = try #require(model.playback.core.snapshot())
    model.correctTempo(deck: .a, factor: factor)
    await model.flushWrites()
    let after = try #require(model.playback.core.snapshot())
    #expect(after.a.grid == original && after.masterBPM == before.masterBPM)
    #expect(model.library.track(id: fixture.a.id)?.grid == original)
    await model.finishForShutdown()
}

@Test(arguments: [80.0, 120.0, 125.0])
@MainActor func s4MK2TempoChangesRespectStrictBoundsAndPreservePlatterDraft(bpm: Double) async throws {
    let original = try BeatGrid(bpm: bpm, anchorFrame: 4800, sampleRate: 48_000, downbeatOffset: 2)
    let fixture = try pinTestFixture { track in
        track.preparation = .init(grid: original, gridIsManual: true)
    }
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let playback = model.playback
    await pinTestLoad(model, fixture.a)
    let stoppedSource = try #require(playback.core.snapshot()?.a.sourceFrame)
    model.beginS2Grid(deck: .a, anchor: false, s4: true)
    try #require(model.s2Grids[.a]?.original == original)
    model.moveS2Grid(deck: .a, ticks: -1, s4PlatterHeld: false)

    var expected = Float(bpm)
    for factor: Float in [2, 0.5, 0.5, 2] {
        model.scaleS4GridTempo(deck: .a, factor: factor)
        let candidate = expected * factor
        if candidate > 40, candidate < 250 { expected = candidate }
        let grid = try #require(playback.core.snapshot()?.a.grid)
        #expect(grid.bpm == Double(expected))
        #expect(grid.anchorFrame == original.anchorFrame && grid.downbeatOffset == original.downbeatOffset)
        #expect(model.gridDraft[.a]?.bpm == grid.bpm)
        #expect(model.s2Grids[.a]?.s4PhaseTicks == -3333)
    }
    model.endS2Grid(deck: .a, save: true, s4: true)
    let final = try #require(playback.core.snapshot()?.a.grid)
    #expect(final.bpm == Double(expected))
    #expect(abs(final.anchorFrame * 44_100 / 48_000 - 4395) < 0.000001)
    #expect(final.downbeatOffset == original.downbeatOffset)
    #expect(playback.core.snapshot()?.a.sourceFrame == stoppedSource)
    await model.flushWrites()
    #expect(model.library.track(id: fixture.a.id)?.grid == final)
    await model.finishForShutdown()
}

@Test(arguments: [110.0, 144.0])
@MainActor func s4MK2ResetRestoresTheGridBaselineAndRetainsPlatterNudge(editedBPM: Double) async throws {
    let original = try BeatGrid(bpm: editedBPM, anchorFrame: 4800, sampleRate: 48_000, downbeatOffset: 2)
    let fixture = try pinTestFixture { track in
        track.preparation = .init(grid: original, gridIsManual: true)
    }
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let playback = model.playback
    await pinTestLoad(model, fixture.a)
    let baseline = try #require(model.gridResetBaseline(for: fixture.a))
    let source = try #require(playback.core.snapshot()?.a.sourceFrame)
    model.beginS2Grid(deck: .a, anchor: false, s4: true)
    model.moveS2Grid(deck: .a, ticks: 1, s4PlatterHeld: false)

    model.toggleS4GridLock(deck: .a)
    model.resetS4Grid(deck: .a)
    #expect(playback.core.snapshot()?.a.grid == original)
    model.toggleS4GridLock(deck: .a)
    model.resetS4Grid(deck: .a)
    #expect(playback.core.snapshot()?.a.grid == baseline)
    #expect(model.gridDraft[.a]?.downbeatOffset == baseline.downbeatOffset)
    #expect(model.s2Grids[.a]?.s4PhaseTicks == 3333)

    model.endS2Grid(deck: .a, save: true, s4: true)
    let final = try #require(playback.core.snapshot()?.a.grid)
    #expect(final.bpm == baseline.bpm && final.downbeatOffset == baseline.downbeatOffset)
    #expect(abs(final.anchorFrame * 44_100 / 48_000 - 15) < 0.000001)
    #expect(playback.core.snapshot()?.a.sourceFrame == source)
    await model.flushWrites()
    #expect(model.library.track(id: fixture.a.id)?.grid == final)
    await model.finishForShutdown()
}

@Test(arguments: [(false, false, 144.0), (true, false, 144.0), (true, true, 144.0), (true, true, 110.0)])
@MainActor func s4MK2ResetKeepsTheLiveSourceAndLoop(scenario: (Bool, Bool, Double)) async throws {
    let (synced, loop, editedBPM) = scenario
    let original = try BeatGrid(bpm: editedBPM, anchorFrame: 4800, sampleRate: 48_000, downbeatOffset: 2)
    let fixture = try pinTestFixture { track in
        track.preparation = .init(grid: original, gridIsManual: true)
    }
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let playback = model.playback
    await pinTestLoad(model, fixture.a)
    let generation = try #require(playback.generations[.a])
    try playback.setSync(synced, deck: .a)
    try playback.core.seek(frame: 12_000, deck: .a, generation: generation)
    if loop { model.setLoop(start: 6_000, end: 24_000, deck: .a) }
    try playback.play(.a)
    _ = playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    model.beginS2Grid(deck: .a, anchor: false, s4: true)
    let before = try #require(playback.core.snapshot()).a
    try #require(before.phase == .playing && before.synced == synced && before.loopEnabled == loop)
    try #require(model.s2Grids[.a]?.original == original)

    model.resetS4Grid(deck: .a)
    await playback.flushSourcePreparations()
    let after = try #require(playback.core.snapshot()).a
    #expect(after.sourceFrame == before.sourceFrame)
    #expect(after.phase == .playing && after.synced == synced)
    #expect(after.grid == model.gridResetBaseline(for: fixture.a))
    #expect(after.loopEnabled == loop)
    if loop {
        #expect(after.loopStart == before.loopStart && after.loopEnd == before.loopEnd)
    }

    _ = playback.core.renderOffline(frames: 256)
    let continued = try #require(playback.core.snapshot()).a
    #expect(continued.sourceFrame > after.sourceFrame)
    #expect(continued.phase == .playing)
    await model.finishForShutdown()
}

@Test(arguments: DeckID.primary, [
    (false, true, nil as Int?), (true, true, nil), (false, false, nil),
    (false, true, -1), (false, true, 0), (false, true, 1),
    (true, true, -1), (true, true, 0), (true, true, 1),
])
@MainActor func s4MK2ResetKeepsTheSharedClockAndOtherSyncedTrackRunning(
    deck: DeckID, scenario: (Bool, Bool, Int?)
) async throws {
    let (looping, audibleReference, beatTickOffset) = scenario
    let edited = try BeatGrid(bpm: 144, anchorFrame: 4800, sampleRate: 48_000)
    let fixture = try pinTestFixture(frameCount: 96_000) { track in
        track.preparation = .init(grid: edited, gridIsManual: true)
    }
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let playback = model.playback
    let other = deck.opposite
    await pinTestLoad(model, fixture.a, deck)
    await pinTestLoad(model, fixture.b, other)
    try playback.core.setMasterBPM(128)
    if !audibleReference { try playback.setMixer(.volume, value: 0, deck: other) }
    for id in DeckID.primary {
        try playback.setSync(false, deck: id)
        let generation = try #require(playback.generations[id])
        try playback.core.seek(frame: id == deck ? 12_000 : 16_000, deck: id, generation: generation)
        try playback.play(id)
    }
    _ = playback.core.renderOffline(frames: 256)
    for id in DeckID.primary { try playback.setSync(true, deck: id) }
    _ = playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    if looping {
        let source = try #require(playback.core.snapshot())[deck].sourceFrame
        model.setLoop(start: max(0, source - 2800), end: source + 9000, deck: deck)
        _ = playback.core.renderOffline(frames: 64)
        model.refreshPlayback()
    }
    if let beatTickOffset {
        let clock = try #require(playback.core.snapshot())
        let framesPerBeat = 60 * clock.sampleRate / clock.masterBPM
        let requestedBeat = ceil(clock.masterBeat) + Double(beatTickOffset) / 4096
        let frames = Int(((requestedBeat - clock.masterBeat) * framesPerBeat).rounded())
        _ = playback.core.renderOffline(frames: frames)
        model.refreshPlayback()
    }
    model.beginS2Grid(deck: deck, anchor: false, s4: true)
    let before = try #require(playback.core.snapshot())
    try #require(before[deck].phase == .playing && before[other].phase == .playing)
    try #require(before[deck].synced && before[other].synced && before.masterBPM == 128)

    try #require(before[deck].loopEnabled == looping)

    model.resetS4Grid(deck: deck)
    await playback.flushSourcePreparations()
    let after = try #require(playback.core.snapshot())
    #expect(after[deck].grid == model.gridResetBaseline(for: fixture.a))
    #expect(after[other].grid == before[other].grid)
    #expect(after[other].sourceFrame == before[other].sourceFrame)
    #expect(after[other].speed == before[other].speed)
    #expect(after[other].phase == .playing && after[other].synced && !after[other].jumpPending)
    #expect(after.masterBPM == before.masterBPM && after.masterBeat == before.masterBeat)
    #expect(after[deck].sourceFrame == before[deck].sourceFrame)

    if !audibleReference {
        #expect(!after[deck].jumpPending)
        await model.finishForShutdown()
        return
    }

    let deadline = ceil((after.masterBeat * 4096).rounded() / 4096)
    try #require(after[deck].jumpPending)
    #expect(after[deck].pendingJumpBeat == deadline)
    if let beatTickOffset {
        let clockTicks = Int((before.masterBeat * 4096).rounded())
        #expect(clockTicks % 4096 == (beatTickOffset + 4096) % 4096)
        #expect(deadline == (beatTickOffset <= 0 ? before.masterBeat.rounded() : ceil(before.masterBeat)))
    }
    let target = after[deck].pendingJumpFrame
    let grid = try #require(after[deck].grid)
    let downbeat = Double(grid.downbeatOffset)
    if looping {
        let start = after[deck].loopStart
        let length = after[deck].loopEnd - start
        let nearbyBar = ((grid.beat(atFrame: after[deck].sourceFrame) - downbeat - deadline) / 4).rounded()
        let uncheckedTarget = grid.frame(atBeat: deadline + nearbyBar * 4 + downbeat)
        let offset = (uncheckedTarget - start).truncatingRemainder(dividingBy: length)
        #expect(abs(target - (start + (offset < 0 ? offset + length : offset))) < 0.000001)
    } else {
        let beat = grid.beat(atFrame: target) - downbeat
        #expect(abs((beat - deadline).truncatingRemainder(dividingBy: 4)) < 0.000001)
    }
    let framesUntilBeat = max(0, Int(ceil((deadline - after.masterBeat) * 60 / after.masterBPM * after.sampleRate)))
    if framesUntilBeat > 0 {
        _ = playback.core.renderOffline(frames: framesUntilBeat - 1)
        #expect(playback.core.snapshot()?[deck].jumpPending == true)
    }
    _ = playback.core.renderOffline(frames: 4)
    let continued = try #require(playback.core.snapshot())
    #expect(!continued[deck].jumpPending && continued[deck].phase == .playing)
    #expect(continued[deck].loopEnabled == looping)
    #expect(continued[deck].loopStart == after[deck].loopStart && continued[deck].loopEnd == after[deck].loopEnd)
    #expect(abs(continued[deck].sourceFrame - target) <= 4 * after[deck].speed + 0.000001)
    #expect(continued[other].sourceFrame > after[other].sourceFrame)
    #expect(continued[other].phase == .playing)
    await model.finishForShutdown()
}

enum StreamedResetDelay: CaseIterable, Sendable {
    case none, beatDeadline, fullQueueBeforeReset, fullQueueAfterPreparation
}

@Test(arguments: StreamedResetDelay.allCases)
@MainActor func s4MK2StreamedResetPreparesLiveAndColdAlignmentPositions(delay: StreamedResetDelay) async throws {
    var fixtures = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { fixtures.deleteLastPathComponent() }
    fixtures.appendPathComponent("Analysis/Traktor-DJ-1x/fixtures", isDirectory: true)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    func streamedTrack(_ name: String, bpm: Double, anchor: Double) throws -> Track {
        let source = fixtures.appendingPathComponent(name)
        try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent(name))
        let analysis = AudioAnalysis(
            implementation: "S4 streamed reset fixture", configurationID: "fixture",
            contentSHA256: try AudioAnalyzer.sha256(url: source), sampleRate: 44_100, frameCount: 705_600, channelCount: 2,
            waveformFramesPerBin: 441, waveform: [], bpm: bpm, beatAnchorFrame: anchor, tempoConfidence: 1,
            key: nil, keyConfidence: 0, chroma: [], timbre: [])
        return try Track(title: name, mediaFilename: name, analysis: analysis)
    }
    var track = try streamedTrack("clock-a-120.wav", bpm: 45, anchor: 0)
    let original = try BeatGrid(bpm: 120, anchorFrame: 88_200, sampleRate: 44_100)
    track.preparation = .init(grid: original, gridIsManual: true)
    let reference = try streamedTrack("clock-b-120.wav", bpm: 120, anchor: 0)
    var library = LibrarySnapshot()
    library.tracks = [track, reference]
    _ = try store.save(library)
    let playback = try PlaybackController(offline: true, streamingPlayback: true)
    let model = try ReplicaModel(root: root, playback: playback, automaticTraktorSources: [])
    await pinTestLoad(model, track)
    await pinTestLoad(model, reference, .b)
    for deck in DeckID.primary {
        try playback.setKeylock(false, deck: deck)
        try playback.setSync(false, deck: deck)
        model.jump(deck == .a ? 400_500 : 450_000, deck: deck, quantized: false)
        await playback.flushSourcePreparations()
        try playback.play(deck)
        await playback.flushSourcePreparations()
    }
    _ = playback.core.renderOffline(frames: 256)
    try playback.core.setMasterBPM(128)
    for deck in DeckID.primary {
        try playback.setSync(true, deck: deck)
        await playback.flushSourcePreparations()
    }
    _ = playback.core.renderOffline(frames: 256)
    model.refreshPlayback()
    model.beginS2Grid(deck: .a, anchor: false, s4: true)
    let before = try #require(playback.core.snapshot())
    try #require(before.a.phase == .playing && before.b.phase == .playing && before.a.synced && before.b.synced)
    try #require(playback.core.asset(generation: before.a.generation)?.isStreamed == true)
    try #require(model.s2Grids[.a]?.original == original)
    try playback.core.configureMaximumOutputFrames(65_536)

    let grid = try #require(model.gridResetBaseline(for: track))
    func alignment(from snapshot: PlaybackSnapshot) -> (beat: Double, frame: Double) {
        let beat = ceil((snapshot.masterBeat * 4096).rounded() / 4096)
        let nearestBar = ((grid.beat(atFrame: snapshot.a.sourceFrame) - beat) / 4).rounded()
        return (beat, grid.frame(atBeat: beat + nearestBar * 4))
    }
    let originalAlignment = alignment(from: before)
    let targets = SourceControl.grid(grid, .a, before.a.generation, edit: .reset)
        .preparationTargets(snapshot: before, deck: .a, frames: 705_600)
    try #require(targets.count == 2)
    #expect(targets[0].position == before.a.sourceFrame)
    #expect(abs(targets[1].position - originalAlignment.frame) < 0.000001)

    func fillCommandQueue(_ core: SampleTransport) throws -> Bool {
        for _ in 0..<256 {
            do {
                try core.setMixer(.low, value: before.b.mixer.low, deck: .b)
            } catch TransportError.queueFull {
                return true
            }
        }
        return false
    }

    var queueWasFull = false
    var atSubmission = before
    if delay == .beatDeadline || delay == .fullQueueAfterPreparation {
        playback.sourcePreparedCheckpoint = { [weak playback] control in
            guard case .grid(_, .a, _, .reset, _) = control, let playback else { return }
            playback.sourcePreparedCheckpoint = nil
            if delay == .fullQueueAfterPreparation {
                do { queueWasFull = try fillCommandQueue(playback.core) } catch { Issue.record(error) }
                return
            }
            let framesUntilOriginalBeat = (originalAlignment.beat - before.masterBeat) * 60 / before.masterBPM
                * before.sampleRate
            _ = playback.core.renderOffline(frames: Int(ceil(framesUntilOriginalBeat)) + 128)
            if let snapshot = playback.core.snapshot() { atSubmission = snapshot }
        }
    }

    let preparationCount = playback.sourcePreparationRequests
    let failures = playback.sourcePreparationFailures
    if delay == .fullQueueBeforeReset { queueWasFull = try fillCommandQueue(playback.core) }
    model.resetS4Grid(deck: .a)
    #expect(playback.gridCommandPending(for: [.a]))
    #expect(playback.core.snapshot()?.a.grid == original)
    await playback.flushSourcePreparations()
    #expect(playback.sourcePreparationRequests > preparationCount)
    #expect(!playback.gridCommandPending(for: [.a]))
    if delay == .fullQueueBeforeReset || delay == .fullQueueAfterPreparation { #expect(queueWasFull) }
    let after = try #require(playback.core.snapshot())
    let (deadline, expected) = alignment(from: atSubmission)
    if delay == .beatDeadline {
        #expect(atSubmission.masterBeat > originalAlignment.beat)
        #expect(deadline > originalAlignment.beat && expected != originalAlignment.frame)
        #expect(atSubmission.a.grid == original)
        #expect(atSubmission.a.phase == .playing && atSubmission.b.phase == .playing)
    }
    #expect(playback.sourcePreparationFailures == failures)
    #expect(after.a.grid == grid && after.a.sourceFrame == atSubmission.a.sourceFrame && after.a.jumpPending)
    #expect(after.a.pendingJumpBeat == deadline && abs(after.a.pendingJumpFrame - expected) < 0.000001)
    #expect(after.b.grid == before.b.grid && after.b.sourceFrame == atSubmission.b.sourceFrame && !after.b.jumpPending)
    #expect(after.masterBeat == atSubmission.masterBeat && after.masterBPM == before.masterBPM)

    let framesToDeadline = Int(ceil((deadline - after.masterBeat) * 60 / after.masterBPM * after.sampleRate))
    _ = playback.core.renderOffline(frames: framesToDeadline + 64)
    let done = try #require(playback.core.snapshot())
    #expect(!done.a.jumpPending && done.a.phase == .playing && done.b.phase == .playing)
    #expect(abs(done.a.sourceFrame - expected) < 512)
    #expect(done.b.sourceFrame > after.b.sourceFrame)
    #expect(!playback.core.streamingSummary().continuityFailed)
    await playback.flushSourcePreparations()
    await model.flushWrites()
    #expect(model.library.track(id: track.id)?.preparation.grid == grid)
    #expect(try store.load(includeWaveforms: false).track(id: track.id)?.preparation.grid == grid)
    await model.finishForShutdown()
}

@Test(arguments: [false, true])
@MainActor func s4MK2GridLockPreservesTheOpenDraftAndPersistsBothToggles(initiallyLocked: Bool) async throws {
    let fixture = try pinTestFixture { track in
        track.preparation = .init(grid: try pinTestGrid(120), gridIsManual: true)
        track.preparation.gridLocked = initiallyLocked
    }
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let playback = model.playback
    await pinTestLoad(model, fixture.a)
    await pinTestLoad(model, fixture.a, .b)
    let original = try #require(playback.core.snapshot()?.a.grid)
    model.beginS2Grid(deck: .a, anchor: false, s4: true)
    let contact = try #require(model.s2Grids[.a]?.identifier)
    if initiallyLocked {
        model.moveS2Grid(deck: .a, ticks: 4, s4PlatterHeld: false)
        #expect(model.s2Grids[.a]?.s4PhaseTicks == 0)
        model.toggleS4GridLock(deck: .a)
    }
    model.moveS2Grid(deck: .a, ticks: 1, s4PlatterHeld: false)
    #expect(model.s2Grids[.a]?.s4PhaseTicks == 3333)
    model.toggleS4GridLock(deck: .a)
    #expect(model.gridPreparation(.a)?.gridLocked == true)
    #expect(model.gridPreparation(.b)?.gridLocked == true)
    #expect(model.gridLocked.isSuperset(of: [.a, .b]))
    model.moveS2Grid(deck: .a, ticks: 32, s4PlatterHeld: false)
    model.selectS4GridBeat(deck: .a, beat: 2)
    model.pollS4GridWrite(.a)
    #expect(model.s2Grids[.a]?.s4PhaseTicks == 3333)
    #expect(playback.core.snapshot()?.a.grid == original)
    await model.flushWrites()
    #expect(model.library.track(id: fixture.a.id)?.preparation.gridLocked == true)

    model.toggleS4GridLock(deck: .a)
    #expect(model.gridPreparation(.a)?.gridLocked == false)
    #expect(model.s2Grids[.a]?.identifier == contact)
    model.moveS2Grid(deck: .a, ticks: 1, s4PlatterHeld: false)
    model.endS2Grid(deck: .a, save: true, s4: true)
    await playback.flushSourcePreparations()
    await model.flushWrites()
    let final = try #require(playback.core.snapshot()?.a.grid)
    #expect(abs(final.anchorFrame * 44_100 / 48_000 - 29) < 0.000001)
    #expect(playback.core.snapshot()?.b.grid == final)
    #expect(model.library.track(id: fixture.a.id)?.preparation.gridLocked == false)
    await model.finishForShutdown()
}

@Test(arguments: [(1, 15.0), (-1, -15.0), (42, 617.0)])
@MainActor func s4MK2LockedExitSavesOnlyThePlatterNudgeMadeBeforeLock(scenario: (Int, Double)) async throws {
    let (ticks, offset) = scenario
    let original = try BeatGrid(bpm: 120, anchorFrame: 48_000, sampleRate: 48_000)
    let fixture = try pinTestFixture { track in
        track.preparation = .init(grid: original, gridIsManual: true)
    }
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let playback = model.playback
    await pinTestLoad(model, fixture.a)
    await pinTestLoad(model, fixture.a, .b)
    model.beginS2Grid(deck: .a, anchor: false, s4: true)
    try #require(model.s2Grids[.a]?.original == original)

    model.moveS2Grid(deck: .a, ticks: ticks, s4PlatterHeld: false)
    model.toggleS4GridLock(deck: .a)
    model.moveS2Grid(deck: .a, ticks: 32, s4PlatterHeld: false)
    model.scaleS4GridTempo(deck: .a, factor: 2)
    model.selectS4GridBeat(deck: .a, beat: 2)
    model.pollS4GridWrite(.a)
    #expect(playback.core.snapshot()?.a.grid == original)
    #expect(model.gridPreparation(.a)?.gridLocked == true)
    #expect(model.gridPreparation(.b)?.gridLocked == true)

    model.endS2Grid(deck: .a, save: true, s4: true)
    await playback.flushSourcePreparations()
    await model.flushWrites()
    let final = try #require(playback.core.snapshot()?.a.grid)
    #expect(abs(final.anchorFrame * 44_100 / 48_000 - (44_100 + offset)) < 0.000001)
    #expect(final.bpm == original.bpm)
    #expect(playback.core.snapshot()?.b.grid == final)
    let saved = try #require(model.library.track(id: fixture.a.id)?.preparation)
    #expect(saved.grid == final && saved.gridLocked)
    #expect(model.gridLocked.isSuperset(of: [.a, .b]))
    await model.finishForShutdown()
}

@Test @MainActor func s4MK2DraftCannotReplaceANewerRendererGrid() async throws {
    let fixture = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let model = fixture.model
    let playback = model.playback
    await pinTestLoad(model, fixture.a)
    let original = try #require(playback.core.snapshot()?.a.grid)
    let generation = try #require(playback.generations[.a])
    model.beginS2Grid(deck: .a, anchor: false, s4: true)
    try #require(model.s2Grids[.a]?.original == original)
    model.moveS2Grid(deck: .a, ticks: 32, s4PlatterHeld: false)

    var updated = original
    try updated.shiftWaveform(bySourceFrames: -2_000)
    try playback.updateGrid(updated, deck: .a, edit: .phase)
    #expect(playback.core.snapshot()?.a.grid == updated)
    #expect(model.gridPreparation(.a)?.grid == original)
    model.pollS4GridWrite(.a)
    model.endS2Grid(deck: .a, save: true, s4: true)
    await playback.flushSourcePreparations()
    model.refreshPlayback()
    model.settleS4GridWrites()
    #expect(playback.core.snapshot()?.a.grid == updated)
    #expect(playback.core.snapshot()?.a.generation == generation)
    #expect(model.s4ClosedGrids.isEmpty)
    await model.finishForShutdown()
}

@Test @MainActor func recordingRetainsTitleForLateAcceptedCancelledLoad() async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    await f.model.toggleRecording()
    f.model.playback.loadCheckpoint = { checkpoint in if case .submitted = checkpoint { throw CancellationError() } }
    f.model.load(trackID: f.a.id, deck: .a)
    await f.model.playbackLoads?.value
    f.model.playback.loadCheckpoint = nil
    f.model.refreshPlayback()
    f.model.pressPlay(deck: .a)
    _ = f.model.playback.core.renderOffline(frames: 512)
    await f.model.toggleRecording()
    await f.model.flushRecordingList()
    let audio = try #require(f.model.recordings.first)
    let text = try String(contentsOf: audio.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
    #expect(text.contains(f.a.title))
}

@Test @MainActor func recordingRetainsBothTitlesAcrossRecorderStartup() async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    await pinTestLoad(f.model, f.a)
    f.model.pressPlay(deck: .a)
    let barrier = PinTestBarrier()
    let watchdog = barrier.watchdog()
    defer {
        barrier.open()
        watchdog.cancel()
    }
    f.model.playback.recordingPreparedCheckpoint = { await barrier.hold() }
    let start = Task { await f.model.toggleRecording() }
    #expect(await barrier.waitUntilEntered())
    _ = f.model.playback.core.renderOffline(frames: 512)
    f.model.pressPlay(deck: .a)
    _ = f.model.playback.core.renderOffline(frames: 512)
    await pinTestLoad(f.model, f.b)
    f.model.pressPlay(deck: .a)
    _ = f.model.playback.core.renderOffline(frames: 512)
    barrier.open()
    await start.value
    f.model.playback.recordingPreparedCheckpoint = nil
    await f.model.toggleRecording()
    await f.model.flushRecordingList()
    let audio = try #require(f.model.recordings.first)
    let text = try String(contentsOf: audio.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
    #expect(text.contains(f.a.title))
    #expect(text.contains(f.b.title))
    #expect(!text.contains("Unknown Track"))
    #expect(!barrier.timedOut)
}

@Test(arguments: [false, true]) @MainActor
func failedReplacementPreservesTheCommittedFreezeView(automaticFreeze: Bool) async throws {
    let f = try pinTestFixture()
    defer { try? FileManager.default.removeItem(at: f.root) }
    f.model.performance.freezeOnLoad = automaticFreeze
    await pinTestLoad(f.model, f.a)
    let generation = try #require(f.model.playback.generations[.a])
    if !automaticFreeze { f.model.selectSuperSlicerFamily(.pitch, deck: .a) }
    f.model.viewport[.a] = 9600
    f.model.setWaveformZoomSeconds(1.75, deck: .a, loadID: f.model.loadIdentity(.a))
    try FileManager.default.removeItem(at: f.model.store.mediaDirectory.appendingPathComponent(f.b.mediaFilename))

    f.model.load(trackID: f.b.id, deck: .a)
    f.model.setWaveformZoomSeconds(4, deck: .a, loadID: f.model.loadIdentity(.a))
    await f.model.playbackLoads?.value
    #expect(f.model.track(.a)?.id == f.a.id)
    #expect(f.model.playback.core.snapshot()?.a.generation == generation)
    #expect(f.model.frozen == [.a])
    #expect(f.model.previewing == [.a])
    #expect(f.model.viewport[.a] == 9600)
    #expect(f.model.waveformZoomSeconds(deck: .a) == 1.75)
    #expect(f.model.usesSuperSlicer(deck: .a, enabled: true) != automaticFreeze)
    if !automaticFreeze { #expect(f.model.superSlicerFamily(deck: .a) == .pitch) }
    #expect(f.model.trackLoadFailures[.a]?.contains(f.b.title) == true)
    f.model.pressPlay(deck: .a)
    await f.model.flushTransportRequests()
    #expect(f.model.playback.core.snapshot()?.a.phase == .ready)
    await f.model.finishForShutdown()
}
