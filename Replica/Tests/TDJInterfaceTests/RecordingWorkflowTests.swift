import AVFoundation
import Foundation
@testable import TDJInterface
import Testing

@testable import TDJCore

func captureRecordingFixtureAudio(in core: SampleTransport, frames: Int) {
    let samples = [Float](repeating: 0.125, count: frames)
    samples.withUnsafeBufferPointer { audio in
        core.recording.capture(frames: UInt32(frames), left: audio.baseAddress!, right: audio.baseAddress!)
    }
}

@Test @MainActor func recordingWorkflowDiscardsSilentTakeWithoutAnError() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.toggleRecording()
    #expect(model.isRecording)
    _ = model.playback.core.renderOffline(frames: 2048)
    #expect(model.playback.core.recording.capturedFrames == 2048)
    await model.toggleRecording()
    #expect(!model.isRecording && !model.recordingFinishing)
    #expect(model.recordingLocationOwner == nil)
    #expect(model.playback.recordingError == nil)
    #expect(model.recordings.isEmpty && model.interruptedRecordings.isEmpty)
    #expect(try FileManager.default.contentsOfDirectory(atPath: model.recordingsDirectory.path).isEmpty)

    await model.toggleRecording()
    captureRecordingFixtureAudio(in: model.playback.core, frames: 1024)
    await model.toggleRecording()
    #expect(model.recordings.count == 1)
}

@Test(.timeLimit(.minutes(1))) @MainActor
func stopDuringRecordingStartupKeepsBothDecksPlayingAndSavesOnlyThePrefix() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = try PlaybackController(offline: true)
    let core = playback.core
    let rate = core.sampleRate
    let master = try PCMAsset(interleavedStereo: Array(repeating: [Float(0.25), -0.125], count: 4096).flatMap { $0 },
                              sampleRate: rate)
    let cue = try PCMAsset(interleavedStereo: Array(repeating: [Float(0), 0.375], count: 4096).flatMap { $0 },
                           sampleRate: rate)
    let a = try core.load(master, deck: .a, grid: nil, synced: false)
    let b = try core.load(cue, deck: .b, grid: nil, synced: false)
    try core.setMixer(.crossfader, value: 0)
    try core.setMixer(.master, value: 0.5)
    try core.setMixer(.cueBlend, value: 0)
    try core.setMixer(.cue, value: 1, deck: .b)
    try core.play(deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    _ = core.renderBusesOffline(frames: 512)

    let (prepared, signal) = AsyncStream<Void>.makeStream()
    let (release, releaseSignal) = AsyncStream<Void>.makeStream()
    defer { releaseSignal.finish() }
    playback.recordingPreparedCheckpoint = {
        signal.yield(())
        signal.finish()
        var events = release.makeAsyncIterator()
        _ = await events.next()
    }
    let start = Task { try await playback.startRecording(directory: root) }
    var ready = prepared.makeAsyncIterator()
    _ = await ready.next()
    #expect(!playback.isRecording)
    let beforeStop = core.renderBusesOffline(frames: 128)
    #expect(core.recording.capturedFrames == 128)
    var stopRequested = false
    let stop = Task {
        stopRequested = true
        await playback.finishRecording()
    }
    while !stopRequested { await Task.yield() }
    for _ in 0..<127 { try core.setMixer(.high, value: 1) }
    #expect(throws: TransportError.queueFull) { try core.setMixer(.high, value: 1) }
    for _ in 0..<3 {
        let afterStop = core.renderBusesOffline(frames: 128)
        #expect(afterStop.left == beforeStop.left && afterStop.right == beforeStop.right)
        #expect(afterStop.cueLeft == beforeStop.cueLeft && afterStop.cueRight == beforeStop.cueRight)
        #expect(core.recording.capturedFrames == 128)
    }
    releaseSignal.finish()
    try await start.value
    await stop.value
    #expect(core.snapshot()?.a.phase == .playing && core.snapshot()?.b.phase == .playing)
    #expect(!playback.isRecording && playback.recordingError == nil)
    let url = try #require(SetRecorder.savedRecordings(in: root).first)
    let file = try AVAudioFile(forReading: url)
    #expect(file.length == 128)
    let pcm = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 128))
    try file.read(into: pcm)
    let channels = try #require(pcm.floatChannelData)
    #expect(Array(UnsafeBufferPointer(start: channels[0], count: 128)) == beforeStop.left.map { 2 * $0 })
    #expect(Array(UnsafeBufferPointer(start: channels[1], count: 128)) == beforeStop.right.map { 2 * $0 })
}

@Test @MainActor func backgroundPreparationPreservesPlaybackAndRecording() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let core = model.playback.core
    let generation = try core.load(
        PCMAsset(interleavedStereo: Array(repeating: Float(0.1), count: 12000), sampleRate: 48000), deck: .a, grid: nil,
        synced: false)
    try core.play(deck: .a, generation: generation)
    await model.toggleRecording()
    _ = core.renderOffline(frames: 1024)
    await model.prepareForBackground()
    #expect(core.snapshot()?.a.phase == .playing)
    #expect(model.playback.isRecording)
    let audio = core.renderOffline(frames: 1024)
    #expect(audio.left.allSatisfy { abs($0 - 0.05) < 0.000001 })
    #expect(core.snapshot()?.a.sourceFrame == 2048)
    await model.finishForShutdown()
    #expect(!model.playback.isRecording)
    #expect(SetRecorder.savedRecordings(in: model.recordingsDirectory).count == 1)
}

@Test @MainActor func shutdownDrainsRecordingAndPendingPreferences() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.setMixer(.filterY, value: 0.65, deck: .a)
    try await model.collectionPlaylists.add(trackIDs: [], name: "Saved at shutdown")
    let lists = model.collectionPlaylists.value
    await model.toggleRecording()
    captureRecordingFixtureAudio(in: model.playback.core, frames: 2048)
    async let first: Void = model.playback.finishRecording()
    async let second: Void = model.finishForShutdown()
    _ = await (first, second)
    #expect(!model.playback.isRecording && !model.playback.recordingFinishing)
    #expect(SetRecorder.savedRecordings(in: model.recordingsDirectory).count == 1)
    let restored = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    #expect(restored.playbackSnapshot?.a.mixer.filterY == 0.65)
    #expect(try CollectionPlaylists.load(from: root.appendingPathComponent("collection-playlists.json")) == lists)
}

@Test @MainActor func recordingWorkflowSavesAndRediscoversSets() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.toggleRecording()
    #expect(model.isRecording)
    captureRecordingFixtureAudio(in: model.playback.core, frames: 1000)
    await model.toggleRecording()
    #expect(!model.isRecording)
    #expect(model.recordings.count == 1)
    let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    #expect(restarted.recordings == model.recordings)
    await model.toggleRecording()
    captureRecordingFixtureAudio(in: model.playback.core, frames: 500)
    model.stopAudio()
    // Stop finalises on the file queue without blocking playback controls.
    for _ in 0..<100 {
        await Task.yield()
        try await Task.sleep(for: .milliseconds(5))
        model.refreshPlayback()
        if !model.isRecording && !model.recordingFinishing { break }
    }
    #expect(!model.isRecording)
    #expect(!model.recordingFinishing)
    await model.flushRecordingList()
    #expect(model.recordings.count == 2)
    #expect(model.status.isEmpty)
}

@Test @MainActor func savedRecordingCanBePreparedAndLoadedIntoADeck() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.toggleRecording()
    captureRecordingFixtureAudio(in: model.playback.core, frames: 48000)
    await model.toggleRecording()
    let recording = try #require(model.recordings.first)
    model.endPerformance()
    await model.loadRecording(recording, deck: .b)
    await model.flushWaveforms()
    #expect(model.library.tracks.count == 1)
    #expect(model.library.tracks.first?.analysis.configurationID.hasSuffix("-68.0-135.0") == true)
    #expect(model.loaded[.b] == model.library.tracks.first?.id)
    #expect(model.playbackSnapshot?.b.phase == .ready)
    #expect(model.library.tracks.first?.analysis.waveform.isEmpty == true)
    #expect(model.track(.b)?.analysis.waveform.isEmpty == false)
    #expect(FileManager.default.fileExists(atPath: recording.path))
}

@Test @MainActor func filterResonancePersistsAndEQResetPreservesVolume() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.setMixer(.filterY, value: 0.7, deck: .a)
    model.setMixer(.filterY, value: 0.3, deck: .b)
    model.setMixer(.volume, value: 0.4, deck: .a)
    model.setMixer(.low, value: 0.2, deck: .a)
    model.resetEQ(deck: .a)
    #expect(model.playbackSnapshot?.a.mixer.volume == 0.4)
    #expect(model.playbackSnapshot?.a.mixer.low == 1)
    model.stopAudio()
    await model.flushPreferenceWrites()
    let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    #expect(restarted.playbackSnapshot?.a.mixer.filterY == 0.7)
    #expect(restarted.playbackSnapshot?.b.mixer.filterY == 0.3)
}

@Test @MainActor func savedSharpCrossfaderUsesTheCutCurveOnLaunch() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let preferences = """
        {"filterResonanceA":0,"filterResonanceB":0,"sharpCrossfader":true}
        """
    try Data(preferences.utf8).write(to: root.appendingPathComponent("mixer-preferences.json"))
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let core = model.playback.core
    let asset = try PCMAsset(interleavedStereo: Array(repeating: Float(0.4), count: 8192), sampleRate: 48000)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    try core.setMixer(.crossfader, value: 0.75)
    let beforeCut = core.renderOffline(frames: 512)
    #expect(abs(beforeCut.left[511] - 0.2) < 1e-6)
    try core.setMixer(.crossfader, value: 0.99)
    let cut = core.renderOffline(frames: 512)
    #expect(abs(cut.left[511] - 0.00012798) < 1e-6)
    #expect(core.renderOffline(frames: 1).left[0] == 0)
    #expect(core.snapshot()?.a.phase == .playing)
    model.sharpCrossfaderEnabled = false
    await model.flushPreferenceWrites()
    let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    #expect(!restarted.sharpCrossfaderEnabled)
}

@Test @MainActor func recordingListRefreshPublishesLatestCompletedFiles() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let directory = model.recordingsDirectory
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Data().write(to: directory.appendingPathComponent("Set-1.aiff"))
    try Data().write(to: directory.appendingPathComponent("Set-2.incomplete.aiff"))
    model.refreshRecordings()
    #expect(model.recordingsRefreshing)
    await model.flushRecordingList()
    #expect(model.recordings.map(\.lastPathComponent) == ["Set-1.aiff"])
    try Data().write(to: directory.appendingPathComponent("Set-3.aiff"))
    model.refreshRecordings()
    model.refreshRecordings()
    await model.flushRecordingList()
    #expect(model.recordings.map(\.lastPathComponent) == ["Set-3.aiff", "Set-1.aiff"])
    #expect(!model.recordingsRefreshing)
}

@Test @MainActor func recordingBrowserRecoversAFragmentAfterThePerformanceEnds() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let core = model.playback.core
    let recorder = try SetRecorder(directory: model.recordingsDirectory, sampleRate: core.sampleRate,
                                   buffer: core.recording)
    let signal = try PCMAsset(interleavedStereo: Array(repeating: 0.2, count: 4096), sampleRate: core.sampleRate)
    let generation = try core.load(signal, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 512)
    let recorded = try await recorder.finish()
    let partial = recorded.deletingPathExtension().appendingPathExtension("incomplete.aiff")
    try FileManager.default.moveItem(at: recorded, to: partial)
    try core.stopAll()
    _ = core.renderOffline(frames: 128)
    model.refreshRecordings()
    await model.flushRecordingList()
    #expect(model.interruptedRecordings.map(\.lastPathComponent) == [partial.lastPathComponent])
    #expect(model.recordings.isEmpty)

    core.performanceWorkGate.setProtected(true)
    #expect(!model.canRecoverInterruptedRecordings)
    await model.recoverInterruptedRecordings()
    #expect(model.recordings.isEmpty)

    model.endPerformance()
    #expect(model.canRecoverInterruptedRecordings)
    await model.recoverInterruptedRecordings()
    await model.flushRecordingList()
    let recovered = try #require(model.recordings.first)
    #expect(RecordingsBrowser.title(recovered).hasPrefix("Recovered"))
    #expect(try AVAudioFile(forReading: recovered).length == 512)
    #expect(FileManager.default.fileExists(atPath: partial.path))
    #expect(model.interruptedRecordings.isEmpty)
    await model.finishForShutdown()
}

@Test @MainActor func recordingOverflowFinalizesFailureWithoutStoppingThePlayingDeck() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let core = model.playback.core
    let asset = try PCMAsset(interleavedStereo: Array(repeating: Float(0.1), count: 12000), sampleRate: 48000)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    await model.toggleRecording()
    _ = core.renderOffline(frames: 512)
    let tooLarge = [Float](repeating: 0.1, count: 480001)
    tooLarge.withUnsafeBufferPointer {
        core.recording.capture(frames: 480001, left: $0.baseAddress!, right: $0.baseAddress!)
    }
    #expect(core.recording.hasFailed)
    model.refreshPlayback()
    await model.playback.finishRecording()
    model.refreshPlayback()
    await model.flushRecordingList()
    #expect(!model.playback.isRecording)
    #expect(model.playback.recordingError?.contains("lost frames") == true)
    #expect(core.snapshot()?.a.phase == .playing)
    #expect(model.recordings.isEmpty)
    #expect(
        try FileManager.default.contentsOfDirectory(atPath: model.recordingsDirectory.path).contains {
            $0.hasSuffix(".incomplete.aiff")
        })
    await model.finishForShutdown()
}

@Test @MainActor func recordingUsesConfiguredFilesDirectoryAndLocation() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let workspace = root.appendingPathComponent("Workspace")
    let recordings = root.appendingPathComponent("Documents/Recordings")
    let model = try ReplicaModel(
        root: workspace, playback: PlaybackController(offline: true), recordingsDirectory: recordings)
    await model.toggleRecording()
    #expect(model.isRecording)
    let owner = try #require(model.recordingLocationOwner)
    captureRecordingFixtureAudio(in: model.playback.core, frames: 1024)
    model.setRecordingLocation("Brisbane", owner: owner)
    #expect(model.isRecording)
    await model.toggleRecording()
    #expect(model.recordingLocationOwner == nil)
    let file = try #require(model.recordings.first)
    #expect(
        file.deletingLastPathComponent().resolvingSymlinksInPath().path == recordings.resolvingSymlinksInPath().path)
    #expect(file.lastPathComponent.hasPrefix("Brisbane - "))
    #expect(FileManager.default.fileExists(atPath: file.deletingPathExtension().appendingPathExtension("txt").path))
}

@Test @MainActor func recordingTracklistsUseTheBackgroundListSnapshot() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let directory = model.recordingsDirectory
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let audio = directory.appendingPathComponent("Saved.aiff")
    let sidecar = directory.appendingPathComponent("Saved.txt")
    try Data().write(to: audio)
    try Data().write(to: sidecar)
    try Data().write(to: directory.appendingPathComponent("Legacy.aiff"))
    try FileManager.default.createDirectory(
        at: directory.appendingPathComponent("Legacy.txt"), withIntermediateDirectories: false)
    try Data().write(to: directory.appendingPathComponent("Hidden.incomplete.aiff"))
    try Data().write(to: directory.appendingPathComponent("Hidden.incomplete.txt"))
    model.refreshRecordings()
    await model.flushRecordingList()
    #expect(model.recordings.map(\.lastPathComponent) == ["Saved.aiff", "Legacy.aiff"])
    let legacy = try #require(model.recordings.last)
    #expect(model.recordingTracklist(for: legacy) == nil)
    let listed = try #require(model.recordings.first)
    #expect(model.recordingTracklist(for: listed)?.lastPathComponent == sidecar.lastPathComponent)
    try FileManager.default.removeItem(at: sidecar)
    #expect(model.recordingTracklist(for: listed) != nil)
    model.refreshRecordings()
    await model.flushRecordingList()
    #expect(model.recordingTracklist(for: listed) == nil)
    try Data().write(to: sidecar)
    try FileManager.default.removeItem(at: audio)
    model.refreshRecordings()
    await model.flushRecordingList()
    #expect(model.recordings.map(\.lastPathComponent) == ["Legacy.aiff"])
    #expect(model.recordingTracklist(for: listed) == nil)
    await model.finishForShutdown()
}

@Test @MainActor func recordingLocationOwnershipAndClearing() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.toggleRecording()
    let first = try #require(model.recordingLocationOwner)
    model.setRecordingLocation("First set", owner: first)
    captureRecordingFixtureAudio(in: model.playback.core, frames: 1024)
    await model.toggleRecording()
    await model.toggleRecording()
    let second = try #require(model.recordingLocationOwner)
    #expect(second != first)
    model.setRecordingLocation("Second set", owner: second)
    model.setRecordingLocation("", owner: second)
    model.setRecordingLocation("Stale edit", owner: first)
    captureRecordingFixtureAudio(in: model.playback.core, frames: 1024)
    await model.toggleRecording()
    let reopened = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    reopened.refreshRecordings()
    await reopened.flushRecordingList()
    #expect(reopened.recordings.count == 2)
    #expect(reopened.recordings.contains { $0.lastPathComponent.hasPrefix("First set - ") })
    #expect(reopened.recordings.contains { $0.lastPathComponent.hasPrefix("Unknown Location - ") })
}

@Test @MainActor func repeatedRecordWhileStartingDoesNotStopOrRestartCapture() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let playback = try PlaybackController(offline: true)
    let model = try ReplicaModel(root: root, playback: playback)
    var preparing = false
    var releaseStart: CheckedContinuation<Void, Never>?
    playback.recordingPreparedCheckpoint = {
        await withCheckedContinuation { continuation in
            preparing = true
            releaseStart = continuation
        }
    }
    let start = Task { await model.toggleRecording() }
    while !preparing && model.recordingStartError == nil { await Task.yield() }
    defer { releaseStart?.resume() }
    #expect(model.recordingStarting)
    #expect(!model.isRecording)
    #expect(model.recordingLocationOwner == nil)
    await model.toggleRecording()
    releaseStart?.resume()
    releaseStart = nil
    await start.value
    #expect(model.isRecording)
    captureRecordingFixtureAudio(in: playback.core, frames: 1024)
    await model.toggleRecording()
    #expect(model.recordings.count == 1)
}

@Test @MainActor func recordingStartFailureDoesNotOpenLocationEditor() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let blocked = root.appendingPathComponent("Not a directory")
    try Data().write(to: blocked)
    let model = try ReplicaModel(root: root.appendingPathComponent("Workspace"),
                                 playback: PlaybackController(offline: true), recordingsDirectory: blocked)
    await model.toggleRecording()
    #expect(!model.recordingStarting)
    #expect(!model.isRecording)
    #expect(model.recordingLocationOwner == nil)
    #expect(model.recordingStartError != nil)
}
