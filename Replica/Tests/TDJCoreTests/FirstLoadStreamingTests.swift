import AVFoundation
import Foundation
import Testing

@testable import TDJCore

@Test func coldStreamedPlaybackDoesNotBuildAWholePCMCache() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let source = store.mediaDirectory.appendingPathComponent("cold.caf")
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48000))
    buffer.frameLength = 48000
    for c in 0..<2 { buffer.floatChannelData![c].initialize(repeating: 0.1, count: 48000) }
    var file: AVAudioFile? = try AVAudioFile(forWriting: source, settings: format.settings)
    for _ in 0..<8 { try file!.write(from: buffer) }
    file = nil
    let analysis = try AudioAnalyzer.waveformOnly(url: source)
    let track = try Track(title: "Cold", mediaFilename: "cold.caf", analysis: analysis)
    let asset = try await PCMCache.prepareAsync(track: track, store: store, streamed: true)
    #expect(asset.isStreamed)
    let pcm = store.root.appendingPathComponent("PlaybackCache/\(track.id)-stereo-f32-v1.pcm")
    #expect(!FileManager.default.fileExists(atPath: pcm.path))
}

private func openingFixture() -> URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true])
func streamedSourceOpensWhileTheWaveformCacheWorkerIsBusy(usesNativeSource: Bool) async throws {
    enum HeldCacheWrite: Error { case released, expired }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let source = store.mediaDirectory.appendingPathComponent("opening.wav")
    try FileManager.default.copyItem(at: openingFixture(), to: source)
    let analysis = AudioAnalysis(
        implementation: "opening contention fixture", configurationID: "fixture",
        contentSHA256: try AudioAnalyzer.sha256(url: source), sampleRate: 44_100, frameCount: 705_600,
        channelCount: 2, waveformFramesPerBin: 441, waveform: [], bpm: 120, beatAnchorFrame: 0,
        tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    let track = try Track(title: "Opening fixture", mediaFilename: source.lastPathComponent, analysis: analysis)
    let entered = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    let writer = Task.detached {
        defer { entered.continuation.finish() }
        do {
            _ = try await PCMCache.prepareAsync(track: track, store: store, checkWorkAllowed: {
                entered.continuation.yield(())
                if release.wait(timeout: .now() + .seconds(5)) == .timedOut { throw HeldCacheWrite.expired }
                throw HeldCacheWrite.released
            })
            return false
        } catch HeldCacheWrite.released {
            return true
        } catch {
            return false
        }
    }
    defer { release.signal() }
    var arrival = entered.stream.makeAsyncIterator()
    try #require(await arrival.next() != nil)
    let asset = try await PCMCache.prepareAsync(
        track: track, store: store, streamed: true, sourceURL: usesNativeSource ? source : nil)
    release.signal()
    #expect(asset.isStreamed && asset.frames == 705_600)
    #expect(!FileManager.default.fileExists(atPath: PCMCache.Identity(track).url(in: store).path))
    #expect(await writer.value)
}

@Test(arguments: [1, 2]) func streamedFileDecoderKeepsChannelOrderAcrossSeeks(channels: Int) throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: AVAudioChannelCount(channels)))
    let fixture = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096))
    fixture.frameLength = 4096
    let samples = try #require(fixture.floatChannelData)
    for channel in 0..<channels {
        for frame in 0..<4096 { samples[channel][frame] = Float(frame) / 8192 - Float(channel) / 2 }
    }
    do {
        let writer = try AVAudioFile(forWriting: url, settings: format.settings)
        try writer.write(from: fixture)
    }

    let decoder = try DecodedAudioSource.file(url: url)
    for (start, count) in [(0, 64), (1024, 2048), (38, 129), (4093, 3)] {
        var stereo = [Float](repeating: .nan, count: count * 2)
        try stereo.withUnsafeMutableBufferPointer {
            try decoder.read(first: Int64(start), count: count, into: $0.baseAddress!)
        }
        let expected = (start..<start + count).flatMap { [samples[0][$0], samples[channels - 1][$0]] }
        #expect(stereo == expected)
    }
}

@Test func nativeOpeningHasRealPartialWaveformAndKeepsPreparationThroughAnalysis() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let service = try LibraryService(store: store)
    let url = openingFixture()
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: "first-use")
    #expect(opening.analysis.waveformDecodedFrames == 22050)
    #expect(opening.analysis.waveform.count == 50)
    #expect(opening.analysis.waveform.contains { $0.maximum > 0 || $0.minimum < 0 })
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "first-use"), title: "First use", artist: "Fixture",
        assetURL: url, availability: .available)
    let snapshot = try await service.registerNativePlayback(analysis: opening.analysis, metadata: .init(item: item))
    let initial = try #require(snapshot.tracks.first)
    #expect(initial.nativePlaybackIdentity != nil)
    #expect(try store.hydrate(initial).analysis.waveform.count == 50)
    var manual = initial.preparation
    manual.grid = try BeatGrid(bpm: 123, anchorFrame: 441, sampleRate: initial.analysis.sampleRate)
    manual.gridIsManual = true
    manual.correctedKey = MusicalKey(tonic: 1, mode: .minor)
    _ = try await service.updatePreparation(trackID: initial.id, preparation: manual)
    let analysed = try await service.analyzeNativeMusic(url: url, musicLibrary: .init(item: item))
    let final = try #require(analysed.tracks.first)
    #expect(analysed.tracks.count == 1)
    #expect(final.id == initial.id)
    #expect(final.analysis.contentSHA256 == (try AudioAnalyzer.sha256(url: url)))
    #expect(final.id != final.analysis.contentSHA256)
    #expect(final.preparation == manual)
    #expect(final.analysis.musicalAnalysisDeferred != true)
    #expect(try store.load().tracks.first?.id == initial.id)
    let imported = try await service.importAudio(url: url)
    #expect(imported.tracks.count == 1)
    #expect(imported.tracks.first?.id == initial.id)
    #expect(imported.tracks.first?.nativeLibraryOnly != true)
    #expect(imported.tracks.first?.preparation == manual)
}

@Test(arguments: [false, true])
func nativeWaveformCompletesWithoutChangingTheOpening(writePCM: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let opening = try await NativePlaybackOpening.open(url: openingFixture(), sourceIdentity: "waveform")
    let cache = writePCM ? root.appendingPathComponent("audio.pcm") : nil
    let result = try await opening.waveform(cache: cache, matching: opening.analysis) { _ in }
    #expect(opening.analysis.waveform.count == 50)
    #expect(result.waveformDecodedFrames == nil)
    #expect(
        result.waveform.count
            == Int((result.frameCount + Int64(result.waveformFramesPerBin) - 1) / Int64(result.waveformFramesPerBin)))
    #expect(result.waveform.contains { $0.maximum > 0.1 })
    guard let cache else {
        #expect(!FileManager.default.fileExists(atPath: root.path))
        return
    }
    #expect((try cache.resourceValues(forKeys: [.fileSizeKey]).fileSize) == Int(result.frameCount) * 8)
    let file = try AVAudioFile(forReading: openingFixture(), commonFormat: .pcmFormatFloat32, interleaved: false)
    let buffer = try #require(
        AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
    try file.read(into: buffer)
    let data = try Data(contentsOf: cache)
    data.withUnsafeBytes { bytes in
        let samples = bytes.bindMemory(to: Float.self)
        for n in stride(from: 0, to: Int(file.length), by: 137) {
            #expect(samples[2 * n] == buffer.floatChannelData![0][n])
            #expect(samples[2 * n + 1] == buffer.floatChannelData![file.processingFormat.channelCount == 1 ? 0 : 1][n])
        }
    }
}

@Test(arguments: [false, true])
func nativeWaveformPublicationKeepsTheCurrentRecording(replaceSource: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let service = try LibraryService(store: store)
    let url = openingFixture()
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "background-waveform"), title: "Clock",
        artist: "Fixture", assetURL: url, availability: .available)
    let original = try await NativePlaybackOpening.open(url: url, sourceIdentity: item.id)
    let registration = try await service.registerNativePlayback(
        analysis: original.analysis, metadata: .init(item: item), audioFingerprint: original.audioFingerprint)
    let selected = try #require(registration.track(for: item.source))
    let full = try await original.waveform(
        cache: root.appendingPathComponent("original.pcm"), matching: selected.analysis) { _ in }

    if replaceSource {
        let replacementURL = url.deletingLastPathComponent().appendingPathComponent("clock-b-120.wav")
        let replacement = try await NativePlaybackOpening.open(url: replacementURL, sourceIdentity: item.id)
        #expect(replacement.analysis.frameCount == original.analysis.frameCount)
        #expect(replacement.analysis.sampleRate == original.analysis.sampleRate)
        #expect(replacement.audioFingerprint != original.audioFingerprint)
        let newer = try await service.registerNativePlayback(
            analysis: replacement.analysis, metadata: .init(item: item), audioFingerprint: replacement.audioFingerprint)
        let latest = try #require(newer.track(for: item.source))
        #expect(latest.id == selected.id)
        #expect(try await service.updateNativeWaveform(full, matching: selected) == nil)
        #expect(await service.snapshot() == newer)
        let reopened = try #require(try store.load().track(for: item.source))
        #expect(reopened.analysis.waveform == replacement.analysis.waveform)
        #expect(reopened.analysis.waveformDecodedFrames == replacement.analysis.waveformDecodedFrames)
        let replacementFull = try await replacement.waveform(
            cache: root.appendingPathComponent("replacement.pcm"), matching: latest.analysis) { _ in }
        let completed = try #require(try await service.updateNativeWaveform(replacementFull, matching: latest))
        #expect(completed.track(for: item.source)?.analysis.waveformDecodedFrames == nil)
        #expect(try store.load().track(for: item.source)?.analysis.waveform == replacementFull.waveform)
    } else {
        var preparation = selected.preparation
        preparation.grid = try BeatGrid(bpm: 123, anchorFrame: 441, sampleRate: selected.analysis.sampleRate)
        preparation.gridIsManual = true
        preparation.correctedKey = .init(tonic: 1, mode: .minor)
        _ = try await service.updatePreparation(trackID: selected.id, preparation: preparation)
        let short = full.replacingWaveform(Array(full.waveform.dropLast()))
        #expect(try await service.updateNativeWaveform(short, matching: selected) == nil)
        let completed = try #require(try await service.updateNativeWaveform(full, matching: selected))
        let reopened = try #require(try store.load().track(for: item.source))
        #expect(reopened.analysis.waveform == full.waveform)
        #expect(reopened.analysis.waveformDecodedFrames == nil)
        #expect(reopened.preparation == preparation)
        #expect(reopened.analysis.waveformReference == completed.track(for: item.source)?.analysis.waveformReference)
    }
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true], [false, true])
func nativeWaveformSavePreservesConcurrentWrites(externalWriter: Bool, repair: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let service = try LibraryService(store: store)
    let url = openingFixture()
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "waveform-save"),
        title: "Clock", artist: "Fixture", assetURL: url, availability: .available)
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: item.id)
    let registered = try await service.registerNativePlayback(
        analysis: opening.analysis, metadata: .init(item: item), audioFingerprint: opening.audioFingerprint)
    let preview = try #require(registered.track(for: item.source))
    let full = try await opening.waveform(cache: nil, matching: preview.analysis) { _ in }
    let initial = if repair {
        try #require(try await service.updateNativeWaveform(full, matching: preview))
    } else {
        registered
    }
    let track = try #require(initial.track(for: item.source))
    if repair {
        let reference = try #require(track.analysis.waveformReference)
        try Data().write(to: store.waveformDirectory.appendingPathComponent(reference), options: .atomic)
    }
    let event = PerformanceEvent(sessionID: UUID(), kind: .load, timestamp: Date(), fromTrackID: nil, toTrackID: track.id)
    let attempts = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let prepare: LibraryService.TrackSavePreparation = { encode in
        let data = try await encode()
        attempts.continuation.yield(())
        var gate = release.stream.makeAsyncIterator()
        _ = await gate.next()
        return data
    }
    let writer = Task {
        defer { attempts.continuation.finish() }
        if repair { return try await service.persistRecoveredWaveform(full, matching: track, prepare: prepare) }
        return try await service.updateNativeWaveform(full, matching: track, prepare: prepare)
    }
    defer { release.continuation.finish() }
    var encoded = attempts.stream.makeAsyncIterator()
    try #require(await encoded.next() != nil)

    if externalWriter {
        var replacement = initial
        replacement.events.append(event)
        replacement.revision += 1
        let saved = try store.save(replacement)
        release.continuation.finish()
        await #expect(throws: CoreError.staleContext) { try await writer.value }
        #expect(try store.load(includeWaveforms: false) == saved)
        #expect(await service.snapshot() == initial)
        return
    }

    var edited = track.preparation
    edited.grid = try BeatGrid(bpm: 123, anchorFrame: 24_000, sampleRate: track.analysis.sampleRate)
    edited.gridIsManual = true
    _ = try await service.updatePreparation(trackID: track.id, preparation: edited)
    let other = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "concurrent-registration"),
        title: "Other clock", artist: "Fixture", assetURL: url, availability: .available)
    let otherOpening = try await NativePlaybackOpening.open(url: url, sourceIdentity: other.id)
    let registration = try await service.registerNativeSelection(
        analysis: otherOpening.analysis, metadata: .init(item: other), audioFingerprint: otherOpening.audioFingerprint)
    #expect(registration.snapshot.track(for: other.source) != nil)
    let recorded = try await service.record(event)
    release.continuation.finish()

    let completed = try #require(try await writer.value)
    try #require(await encoded.next() != nil)
    #expect(await encoded.next() == nil)
    #expect(completed.revision == recorded.revision + 1)
    #expect(try store.load(includeWaveforms: false) == completed)
    let reopened = try store.load()
    #expect(reopened.events == [event])
    #expect(reopened.track(for: other.source)?.analysis.waveform == otherOpening.analysis.waveform)
    #expect(reopened.track(id: track.id)?.analysis.waveform == full.waveform)
    #expect(reopened.track(id: track.id)?.analysis.waveformDecodedFrames == nil)
    #expect(reopened.track(id: track.id)?.preparation == edited)
}

@Test(.timeLimit(.minutes(1)), arguments: [false, true])
func preparationSaveYieldsToRegistrationAndKeepsEditOrder(largeJournal: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let service = try LibraryService(store: store)
    let url = openingFixture()
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "grid-save"),
        title: "Clock", artist: "Fixture", assetURL: url, availability: .available)
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: item.id)
    let initial = try await service.registerNativePlayback(
        analysis: opening.analysis, metadata: .init(item: item), audioFingerprint: opening.audioFingerprint)
    let track = try #require(initial.track(for: item.source))
    let libraryBeforeSave = try Data(contentsOf: store.libraryURL)
    if largeJournal {
        var history = Data(#"{"baseRevision":0,"events":[]}"#.utf8)
        history.append(Data(repeating: 0x20, count: 1024 * 1024))
        try history.write(to: root.appendingPathComponent(".pending-history-v1.json"))
    }

    var edit = track.preparation
    edit.grid = try BeatGrid(bpm: 123, anchorFrame: 24_000, sampleRate: track.analysis.sampleRate)
    edit.gridIsManual = true
    edit.gridWasEditedByUser = true
    let first = edit
    edit.grid = try BeatGrid(bpm: 124, anchorFrame: 24_128, sampleRate: track.analysis.sampleRate)
    let second = edit
    let encoded = AsyncStream<Bool>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    defer { release.continuation.finish() }
    let writer = Task {
        defer { encoded.continuation.finish() }
        return try await service.savePreparation(trackID: track.id, prepare: { encode in
            let prepared = try await encode()
            let fullSave = if case .full = prepared { true } else { false }
            encoded.continuation.yield(fullSave)
            var gate = release.stream.makeAsyncIterator()
            _ = await gate.next()
            return prepared
        }) { _ in first }
    }
    var attempts = encoded.stream.makeAsyncIterator()
    try #require(await attempts.next() == largeJournal)
    let staged = try FileManager.default.contentsOfDirectory(atPath: root.path)
        .filter { $0.hasPrefix(".library-save-") }
    #expect(staged.count == (largeJournal ? 1 : 0))
    #expect(try Data(contentsOf: store.libraryURL) == libraryBeforeSave)
    let newer = Task { try await service.updatePreparation(trackID: track.id, preparation: second) }

    let other = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "grid-save-registration"),
        title: "Other clock", artist: "Fixture", assetURL: url, availability: .available)
    let otherOpening = try await NativePlaybackOpening.open(url: url, sourceIdentity: other.id)
    let registration = try await service.registerNativeSelection(
        analysis: otherOpening.analysis, metadata: .init(item: other), audioFingerprint: otherOpening.audioFingerprint)
    let arriving = try #require(registration.snapshot.track(for: other.source))
    let event = PerformanceEvent(sessionID: UUID(), kind: .load, timestamp: Date(), fromTrackID: track.id, toTrackID: arriving.id)
    let recorded = try await service.record(event)
    #expect(recorded.track(id: track.id)?.preparation == track.preparation)
    release.continuation.finish()

    let firstSaved = try await writer.value
    let latest = try await newer.value
    #expect(await attempts.next() == false)
    #expect(await attempts.next() == nil)
    #expect(firstSaved.revision == recorded.revision + 1)
    #expect(firstSaved.track(id: track.id)?.preparation == first)
    #expect(latest.revision == firstSaved.revision + 1)
    #expect(latest.track(id: track.id)?.preparation == second)
    #expect(try store.load(includeWaveforms: false) == latest)
    #expect(try FileManager.default.contentsOfDirectory(atPath: root.path)
        .allSatisfy { !$0.hasPrefix(".library-save-") })
    let reopened = try store.load()
    #expect(reopened.events == [event])
    #expect(reopened.track(id: track.id)?.analysis.waveform == opening.analysis.waveform)
    #expect(reopened.track(for: other.source)?.analysis.waveform == otherOpening.analysis.waveform)
}

@Test(arguments: [false, true])
func matchingSaveKeepsMusicSourceOwnershipAndStagedRegistration(movesSource: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let url = openingFixture()
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "matching-save"),
        title: "Clock", artist: "Fixture", assetURL: url, availability: .available)
    let other = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "matching-save-staged"),
        title: "Other clock", artist: "Fixture", assetURL: url, availability: .available)
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: other.id)
    var initial = LibrarySnapshot()
    var previous: Track?
    if movesSource {
        let previousOpening = try await NativePlaybackOpening.open(url: url, sourceIdentity: item.id)
        var track = try Track(title: "Previous owner", mediaFilename: "previous.wav", analysis: previousOpening.analysis)
        track.musicLibrarySources = [item.source]
        previous = track
        initial.tracks = [track]
    }
    try store.save(initial)
    let original = try Data(contentsOf: store.libraryURL)
    let service = try LibraryService(store: store)
    let staged = try await service.registerNativeSelection(
        analysis: opening.analysis, metadata: .init(item: other), audioFingerprint: opening.audioFingerprint)
    let stagedTrack = try #require(staged.snapshot.track(for: other.source))
    #expect(staged.snapshot.track(for: item.source)?.id == previous?.id)
    let gate = PerformanceWorkGate()
    gate.setProtected(true)
    await #expect(throws: CancellationError.self) {
        try await service.prepareNativeLibraryMatching(url: url, musicLibrary: .init(item: item),
                                                       sourceChanged: true, workGate: gate)
    }
    #expect(await service.snapshot() == staged.snapshot)
    #expect(try Data(contentsOf: store.libraryURL) == original)

    gate.setProtected(false)
    let (saved, _) = try await service.prepareNativeLibraryMatching(
        url: url, musicLibrary: .init(item: item), sourceChanged: true, workGate: gate)
    let reopened = try store.load(includeWaveforms: false)
    let matched = try #require(reopened.track(for: item.source))
    #expect(reopened == saved)
    // A source move updates the former owner and the new recording in the journal.
    #expect(reopened.revision == staged.snapshot.revision + (movesSource ? 2 : 1))
    #expect(matched.analysis.contentSHA256 == (try AudioAnalyzer.sha256(url: url)))
    #expect(reopened.track(for: other.source)?.id == stagedTrack.id)
    #expect(try Data(contentsOf: store.libraryURL) == original)
    if let previous {
        #expect(reopened.track(id: previous.id)?.musicLibrarySources == [])
        #expect(matched.id != previous.id)
    }
}

private enum WaveformJournalWorkspace: CaseIterable {
    case unsaved, saved, largeJournal
}

@Test(arguments: [false, true])
func quickNativeSavePersistsWaveformAndStagedRegistration(largeJournal: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    try store.save(.init())
    let original = try Data(contentsOf: store.libraryURL)
    if largeJournal {
        var history = Data(#"{"baseRevision":0,"events":[]}"#.utf8)
        history.append(Data(repeating: 0x20, count: 1024 * 1024))
        try history.write(to: root.appendingPathComponent(".pending-history-v1.json"))
    }

    let service = try LibraryService(store: store)
    let url = openingFixture()
    let other = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "quick-load-peer"),
        title: "Peer", artist: "Fixture", assetURL: url, availability: .available)
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: other.id)
    let staged = try await service.registerNativeSelection(
        analysis: opening.analysis, metadata: .init(item: other), audioFingerprint: opening.audioFingerprint)
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "quick-load-export"),
        title: "Export", artist: "Fixture", assetURL: url, availability: .available)
    let snapshot = try await service.analyzeNativeMusic(url: url, musicLibrary: .init(item: item), quickLoad: true)

    let reopened = try store.load()
    let exported = try #require(reopened.track(for: item.source))
    let expected = try AudioAnalyzer.waveformOnly(url: url)
    #expect(reopened.revision == staged.snapshot.revision + 1)
    #expect(reopened.tracks.count == 2)
    #expect(reopened.track(for: other.source)?.analysis.waveform == opening.analysis.waveform)
    #expect(exported.analysis.contentSHA256 == expected.contentSHA256)
    #expect(exported.analysis.waveformReference == snapshot.track(for: item.source)?.analysis.waveformReference)
    #expect(exported.analysis.waveform == expected.waveform)
    #expect(!exported.analysis.waveform.isEmpty)
    #expect((try Data(contentsOf: store.libraryURL) == original) == !largeJournal)
}

@Test(arguments: WaveformJournalWorkspace.allCases)
private func nativeWaveformSaveRestoresStagedTracks(workspace: WaveformJournalWorkspace) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let journal = root.appendingPathComponent(".pending-history-v1.json")
    if workspace != .unsaved { try store.save(.init()) }
    if workspace == .largeJournal {
        var history = Data(#"{"baseRevision":0,"events":[]}"#.utf8)
        history.append(Data(repeating: 0x20, count: 1024 * 1024))
        try history.write(to: journal)
    }
    let original = try? Data(contentsOf: store.libraryURL)
    let service = try LibraryService(store: store)
    let url = openingFixture()
    let first = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "first"),
        title: "First", artist: "Fixture", assetURL: url, availability: .available)
    let second = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "second"),
        title: "Second", artist: "Fixture", assetURL: url, availability: .available)
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: first.id)
    let other = try await NativePlaybackOpening.open(url: url, sourceIdentity: second.id)
    let selection = try await service.registerNativeSelection(
        analysis: opening.analysis, metadata: .init(item: first), audioFingerprint: opening.audioFingerprint)
    let preview = try #require(selection.snapshot.track(for: first.source))
    let registration = try await service.registerNativeSelection(
        analysis: other.analysis, metadata: .init(item: second), audioFingerprint: other.audioFingerprint)
    let hydrated = try await opening.waveform(cache: nil, matching: preview.analysis) { _ in }
    let saved = try #require(try await service.updateNativeWaveform(hydrated, matching: preview))
    if workspace == .saved {
        #expect(try Data(contentsOf: store.libraryURL) == original)
        #expect(FileManager.default.fileExists(atPath: journal.path))
    } else {
        #expect(try Data(contentsOf: store.libraryURL) != original)
        #expect(!FileManager.default.fileExists(atPath: journal.path))
    }
    #expect(saved.revision == registration.snapshot.revision + 1)
    #expect(try store.load(includeWaveforms: false) == saved)
    let reopened = try store.load()
    #expect(reopened.tracks.map(\.id) == [opening.analysis.contentSHA256, other.analysis.contentSHA256])
    #expect(reopened.track(for: first.source)?.analysis.waveform == hydrated.waveform)
    #expect(reopened.track(for: second.source)?.analysis.waveform == other.analysis.waveform)
    let event = PerformanceEvent(sessionID: UUID(), kind: .load, timestamp: Date(), fromTrackID: nil, toTrackID: preview.id)
    let recorded = try await service.record(event)
    #expect(try store.load(includeWaveforms: false) == recorded)
    #expect(recorded.events == [event])
}

@Test func savedNativeWaveformsKeepBothRecordingsAtOneMusicRevision() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let service = try LibraryService(store: store)
    let originalURL = openingFixture()
    let replacementURL = originalURL.deletingLastPathComponent().appendingPathComponent("clock-b-120.wav")
    let url = root.appendingPathComponent("clock.wav")
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "same-revision-waveform"), title: "Clock",
        artist: "Fixture", assetURL: url, availability: .available)
    func open(_ source: URL) async throws -> NativePlaybackOpening {
        try Data(contentsOf: source).write(to: url, options: .atomic)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1000)], ofItemAtPath: url.path)
        return try await NativePlaybackOpening.open(url: url, sourceIdentity: item.id)
    }
    func register(_ opening: NativePlaybackOpening) async throws -> Track {
        let snapshot = try await service.registerNativePlayback(
            analysis: opening.analysis, metadata: .init(item: item), audioFingerprint: opening.audioFingerprint)
        return try #require(snapshot.track(for: item.source))
    }
    func saveWaveform(_ opening: NativePlaybackOpening, track: Track) async throws -> (Track, AudioAnalysis) {
        let full = try await opening.waveform(cache: nil, matching: track.analysis) { _ in }
        let saved = try #require(try await service.updateNativeWaveform(full, matching: track))
        return (try #require(saved.track(for: item.source)), full)
    }

    let original = try await open(originalURL)
    let initial = try await register(original)
    let replacement = try await open(replacementURL)
    try #require(replacement.analysis.contentSHA256 == original.analysis.contentSHA256)
    try #require(replacement.audioFingerprint != original.audioFingerprint)
    let changed = try await register(replacement)
    let (retained, retainedAnalysis) = try await saveWaveform(replacement, track: changed)
    try #require(retained.analysis.waveformReference != nil && retained.analysis.waveform.isEmpty)

    let returned = try await open(originalURL)
    try #require(returned.audioFingerprint == original.audioFingerprint)
    let current = try await register(returned)
    let (saved, savedAnalysis) = try await saveWaveform(returned, track: current)
    #expect(saved.id == retained.id && saved.id == initial.id)
    try #require(savedAnalysis.waveform != retainedAnalysis.waveform)
    #expect(saved.analysis.waveformReference != retained.analysis.waveformReference)
    let oldBins = try store.hydrate(retained).analysis.waveform
    let latestBins = try store.hydrate(saved).analysis.waveform
    let retainedMatches = oldBins == retainedAnalysis.waveform
    let latestMatches = latestBins == savedAnalysis.waveform
    #expect(retainedMatches)
    #expect(latestMatches)
}

@Test func existingNativeTrackKeepsIdentityPreparationAndBarVersionAcrossMetadataLengthChanges() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let url = openingFixture()
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: "known-creep")
    let analysed = try AudioAnalyzer.analyze(url: url)
    var savedAnalysis = analysed.replacingWaveform(
        [], configurationID: analysed.configurationID, frameCount: 22_746_240, decodedFrames: nil)
    savedAnalysis.barAnalysisVersion = BarStartAnalysis.version
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "4660"), title: "Creep", artist: "TLC", assetURL: url,
        availability: .available)
    var track = try Track(title: "Creep", mediaFilename: "native.caf", analysis: savedAnalysis)
    track.nativeLibraryOnly = true
    track.musicLibrarySources = [item.source]
    track.preparation.gridWasEditedByUser = true
    track.preparation.gridLocked = true
    let xml = """
        <NML VERSION="17"><HEAD PROGRAM="Traktor DJ"/><COLLECTION ENTRIES="1">
        <ENTRY TITLE="Creep" LOCK="0"><ITUNES PERSISTENT_ID="0000000000001234" PLAYTIME="515787.7551020408"/>
        <MUSICAL_KEY VALUE="21"/><TEMPO BPM="136.02"/>
        <CUE_V2 NAME="Grid" HOTCUE="-1" START="180.574" TYPE="4"/>
        <CUE_V2 NAME="Entry" HOTCUE="2" START="2000" TYPE="0"/>
        </ENTRY></COLLECTION></NML>
        """
    let catalog = try TraktorPreparationCatalog.read(Data(xml.utf8))
    track.traktorPreparation = try catalog.bind(
        #require(catalog.records.first), source: item.source, analysis: savedAnalysis)
    let imported = track.traktorPreparation
    let manual = track.preparation
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let service = try LibraryService(store: store)
    let result = try await service.registerNativePlayback(analysis: opening.analysis, metadata: .init(item: item))
    let current = try #require(result.tracks.first)
    #expect(result.tracks.count == 1)
    #expect(current.id == track.id)
    #expect(current.analysis.frameCount == 22_746_240)
    #expect(current.preparation == manual)
    #expect(current.traktorPreparation == imported)
    #expect(current.traktorPreparation?.normalized.cues[2]?.frame == 88200)
    #expect(current.musicLibrarySources == [item.source])
    #expect(current.analysis.barAnalysisVersion == BarStartAnalysis.version)
    #expect(current.nativeSourceNeedsAnalysis == true)
    let replaced = current.analysis.replacingWaveform(opening.analysis.waveform)
    #expect(replaced.barAnalysisVersion == BarStartAnalysis.version)
    #expect(try store.load(includeWaveforms: false).tracks.first?.id == track.id)
}

@Test func assetReaderBackendMatchesFileSamplesAcrossBlockBoundariesAndSeeks() async throws {
    let url = openingFixture()
    let source = try await DecodedAudioSource.asset(url: url)
    let reference = try DecodedAudioSource.file(url: url)
    #expect(source.frames == reference.frames)
    for first: Int64 in [0, 8192, 16447, 44100, 22050, source.frames - 8192] {
        var actual = [Float](repeating: 0, count: 8192 * 2)
        var expected = actual
        try actual.withUnsafeMutableBufferPointer { try source.read(first: first, count: 8192, into: $0.baseAddress!) }
        try expected.withUnsafeMutableBufferPointer {
            try reference.read(first: first, count: 8192, into: $0.baseAddress!)
        }
        #expect(actual == expected)
    }
}

@Test(arguments: [false, true]) func nativeOpeningServesPlaybackBlocksWithoutRewindingTheDecoder(useAssetReader: Bool) async throws {
    let url = openingFixture()
    let source = try await (useAssetReader ? DecodedAudioSource.asset(url: url) : DecodedAudioSource.open(url: url, cleanup: {}))
    let reference = try DecodedAudioSource.file(url: url)
    let opening = try source.readOpening()
    let openingFrames = Int64(opening.count / 2)
    #expect(openingFrames == 22_050)
    if useAssetReader { #expect(source.position == openingFrames) }

    for (start, count, nextPosition) in [
        (Int64(0), 8192, openingFrames),
        (Int64(8192), 8192, openingFrames),
        (Int64(16384), 8192, Int64(24576)),
        (Int64(24576), 8192, Int64(32768)),
        (Int64(8192), 1024, Int64(32768)),
    ] {
        var actual = [Float](repeating: .nan, count: count * 2)
        var expected = actual
        try actual.withUnsafeMutableBufferPointer {
            try source.read(first: start, count: count, into: $0.baseAddress!, validateSamples: false)
        }
        try expected.withUnsafeMutableBufferPointer {
            try reference.read(first: start, count: count, into: $0.baseAddress!)
        }
        #expect(actual == expected)
        if useAssetReader { #expect(source.position == nextPosition) }
    }
}

@Test func twoNativeAliasesKeepTheirOwnIdentitiesAfterContentAnalysis() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let service = try LibraryService(store: WorkspaceStore(root: root))
    var identities = [String]()
    for id in ["alias-a", "alias-b"] {
        let opening = try await NativePlaybackOpening.open(url: openingFixture(), sourceIdentity: id)
        let item = MusicLibraryItem(
            source: .init(platform: .iosMusic, persistentID: id), title: id, artist: "Fixture",
            assetURL: openingFixture(), availability: .available)
        let registered = try await service.registerNativePlayback(
            analysis: opening.analysis, metadata: .init(item: item))
        let identity = try #require(
            registered.tracks.first { $0.musicLibrarySources?.contains(item.source) == true }?.id)
        identities.append(identity)
        _ = try await service.analyzeNativeMusic(url: openingFixture(), musicLibrary: .init(item: item))
    }
    let snapshot = await service.snapshot()
    #expect(identities[0] != identities[1])
    #expect(snapshot.tracks.count == 2)
    for (n, id) in ["alias-a", "alias-b"].enumerated() {
        #expect(
            snapshot.track(id: identities[n])?.musicLibrarySources == [.init(platform: .iosMusic, persistentID: id)])
    }
}

@Test func cancelledNativeWaveformDoesNotPublishPartialPCM() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let opening = try await NativePlaybackOpening.open(url: openingFixture(), sourceIdentity: "cancel")
    let cache = root.appendingPathComponent("cancel.pcm")
    let task = Task { try await opening.waveform(cache: cache, matching: opening.analysis) { _ in } }
    task.cancel()
    do {
        _ = try await task.value
        Issue.record("Cancelled waveform completed")
    } catch is CancellationError {}
    #expect(!FileManager.default.fileExists(atPath: cache.path))
    #expect(
        (try? FileManager.default.contentsOfDirectory(atPath: root.path))?.contains { $0.hasSuffix(".partial") } != true
    )
}

@Test func nativeRegistrationJournalKeepsTracksAndEventsAcrossRestart() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    _ = try store.save(.init())
    let original = try Data(contentsOf: store.libraryURL)
    let service = try LibraryService(store: store)
    let session = UUID()
    func event(_ id: String) -> PerformanceEvent {
        .init(sessionID: session, kind: .load, timestamp: Date(), fromTrackID: nil, toTrackID: id)
    }
    let first = event("earlier")
    _ = try await service.record(first)
    let url = openingFixture()
    var items: [MusicLibraryItem] = []
    for name in ["First", "Second"] {
        let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: name),
            title: name, artist: "Fixture", assetURL: url, availability: .available)
        let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: item.id)
        _ = try await service.registerNativeSelection(
            analysis: opening.analysis, metadata: .init(item: item), audioFingerprint: opening.audioFingerprint)
        items.append(item)
    }
    let staged = await service.snapshot()
    let load = event(try #require(staged.tracks.last?.id))
    let recorded = try await service.record(load)
    #expect(try Data(contentsOf: store.libraryURL) == original)
    #expect(recorded.revision == 4)
    #expect(try store.load(includeWaveforms: false) == recorded)
    let hydrated = try store.load()
    for item in items {
        let saved = try #require(hydrated.track(for: item.source))
        #expect(!saved.analysis.waveform.isEmpty)
        #expect(saved.analysis.waveform == staged.track(for: item.source)?.analysis.waveform)
    }
    let reopened = try LibraryService(store: store)
    _ = try await reopened.record(load)
    let changedURL = url.deletingLastPathComponent().appendingPathComponent("clock-b-120.wav")
    let change = try await NativePlaybackOpening.open(url: changedURL, sourceIdentity: items[0].id)
    _ = try await reopened.registerNativeSelection(
        analysis: change.analysis, metadata: .init(item: items[0]), audioFingerprint: change.audioFingerprint)
    let next = event(staged.tracks[0].id)
    let saved = try await reopened.record(next)
    #expect(saved.events.map(\.id) == [first.id, load.id, next.id])
    #expect(saved.revision == 6)
    #expect(saved.track(for: items[0].source)?.nativeSourceNeedsAnalysis == true)
    #expect(saved.track(for: items[1].source) == recorded.track(for: items[1].source))
    #expect(try store.load(includeWaveforms: false) == saved)
    #expect(try Data(contentsOf: store.libraryURL) == original)

    let file = root.appendingPathComponent(".pending-history-v1.json")
    let journal = try Data(contentsOf: file)
    _ = try store.save(saved)
    try journal.write(to: file)
    #expect(try store.load(includeWaveforms: false) == saved)
}

@Test(.timeLimit(.minutes(1))) func playbackHistoryEncodingLetsARegistrationReachTheLibrary() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    _ = try store.save(.init())
    let service = try LibraryService(store: store)
    let source = MusicLibrarySource(platform: .iosMusic, persistentID: "while-encoding")
    let url = openingFixture()
    let item = MusicLibraryItem(source: source, title: "New track", artist: "", assetURL: url, availability: .available)
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: item.id)
    let event = PerformanceEvent(sessionID: UUID(), kind: .load, timestamp: Date(), fromTrackID: nil, toTrackID: "peer")
    let attempts = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    let writer = Task {
        defer { attempts.continuation.finish() }
        return try await service.record(event, prepareHistory: { encode in
            let data = try encode()
            attempts.continuation.yield(())
            var gate = release.stream.makeAsyncIterator()
            _ = await gate.next()
            return data
        })
    }
    defer { release.continuation.finish() }
    var encoded = attempts.stream.makeAsyncIterator()
    try #require(await encoded.next() != nil)
    let registered = try await service.registerNativeSelection(
        analysis: opening.analysis, metadata: .init(item: item), audioFingerprint: opening.audioFingerprint)
    #expect(registered.snapshot.revision == 1)
    #expect(registered.snapshot.track(for: source) != nil && registered.snapshot.events.isEmpty)
    #expect(try store.load(includeWaveforms: false).revision == 0)
    release.continuation.finish()

    let saved = try await writer.value
    try #require(await encoded.next() != nil)
    #expect(await encoded.next() == nil)
    #expect(saved.revision == 2 && saved.events == [event])
    #expect(try store.load(includeWaveforms: false) == saved)
    #expect(try store.load().track(for: source)?.analysis.waveform == opening.analysis.waveform)
}

@Test(.timeLimit(.minutes(1))) func playbackHistoryDoesNotReplaceAnotherWorkspaceSave() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    _ = try store.save(.init())
    let service = try LibraryService(store: store)
    let session = UUID()
    let pending = PerformanceEvent(sessionID: session, kind: .load, timestamp: Date(), fromTrackID: nil, toTrackID: "pending")
    let replacement = PerformanceEvent(sessionID: session, kind: .load, timestamp: Date(), fromTrackID: nil, toTrackID: "saved")
    await #expect(throws: CoreError.staleContext) {
        try await service.record(pending, prepareHistory: { encode in
            let data = try encode()
            var snapshot = LibrarySnapshot()
            snapshot.revision = 1
            snapshot.events = [replacement]
            try store.save(snapshot)
            return data
        })
    }
    #expect(try store.load(includeWaveforms: false).events == [replacement])
    #expect(await service.snapshot().events.isEmpty)
}

@Test func mixHintJournalPreservesStagedTracksAndRetriesBeforeHistory() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    _ = try store.save(.init())
    let original = try Data(contentsOf: store.libraryURL)
    let service = try LibraryService(store: store)
    let url = openingFixture()
    for name in ["first", "second"] {
        let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: name),
            title: name, artist: "", assetURL: url, availability: .available)
        let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: item.id)
        _ = try await service.registerNativeSelection(
            analysis: opening.analysis, metadata: .init(item: item), audioFingerprint: opening.audioFingerprint)
    }
    let staged = await service.snapshot()
    let track = try #require(staged.tracks.first)
    let source = try #require(track.musicLibrarySources?.first)
    let hint = NativeAnalysisHint(bpm: 122, beatAnchorSeconds: 0.5, downbeatOffset: 1,
        key: .init(tonic: 1, mode: .major), isMix: true, analysedSeconds: 60, configurationID: "hint")
    let journal = root.appendingPathComponent(".pending-history-v1.json")
    try FileManager.default.createDirectory(at: journal, withIntermediateDirectories: false)
    await #expect(throws: (any Error).self) { try await service.applyMixHint(hint, for: source, matching: track) }
    #expect(await service.snapshot() == staged)
    try FileManager.default.removeItem(at: journal)
    let next = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "next"),
        title: "Next", artist: "", assetURL: url, availability: .available)
    let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: next.id)
    let result = try await service.applyMixHint(hint, for: source, matching: track) { encode in
        let data = try encode()
        _ = try await service.registerNativeSelection(
            analysis: opening.analysis, metadata: .init(item: next), audioFingerprint: opening.audioFingerprint)
        return data
    }
    let updated = try #require(result)
    #expect(updated.revision == 4 && updated.events.isEmpty)
    #expect(updated.track(id: track.id)?.grid?.bpm == 122)
    #expect(updated.track(id: track.id)?.preparation.correctedKey == hint.key)
    #expect(updated.track(for: next.source)?.nativeAudioFingerprint == opening.audioFingerprint)
    #expect(try store.load(includeWaveforms: false) == updated)
    #expect(try store.load().tracks.map(\.analysis.waveform) == staged.tracks.map(\.analysis.waveform) + [opening.analysis.waveform])
    let event = PerformanceEvent(sessionID: UUID(), kind: .load, timestamp: Date(), fromTrackID: nil, toTrackID: track.id)
    let saved = try await service.record(event)
    #expect(saved.revision == 5 && saved.events.map(\.id) == [event.id])
    #expect(try store.load(includeWaveforms: false) == saved)
    #expect(try Data(contentsOf: store.libraryURL) == original)
    _ = try store.save(saved)
    #expect(!FileManager.default.fileExists(atPath: journal.path))
    #expect(try store.load(includeWaveforms: false) == saved)
}

@Test func mixHintJournalChecksCurrentAudioAndManualEditsBeforeSaving() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let service = try LibraryService(store: store)
    let source = MusicLibrarySource(platform: .iosMusic, persistentID: "edited")
    let item = MusicLibraryItem(source: source, title: "Test", artist: "",
        assetURL: openingFixture(), availability: .available)
    let opening = try await NativePlaybackOpening.open(url: openingFixture(), sourceIdentity: item.id)
    let snapshot = try await service.registerNativePlayback(
        analysis: opening.analysis, metadata: .init(item: item), audioFingerprint: opening.audioFingerprint)
    let selected = try #require(snapshot.track(for: source))
    let hint = NativeAnalysisHint(bpm: 126, beatAnchorSeconds: 0, downbeatOffset: nil,
        key: .init(tonic: 3, mode: .minor), isMix: true, analysedSeconds: 60, configurationID: "hint")
    var stale = selected
    stale.nativeAudioFingerprint = String(repeating: "a", count: 64)
    #expect(try await service.applyMixHint(hint, for: source, matching: stale) == nil)
    var edit = selected.preparation
    edit.correctedKey = .init(tonic: 4, mode: .major)
    edit.gridLocked = true
    let locked = try await service.updatePreparation(trackID: selected.id, preparation: edit)
    #expect(try await service.applyMixHint(hint, for: source, matching: selected) == nil)
    #expect(await service.snapshot() == locked)
    edit.gridLocked = false
    _ = try await service.updatePreparation(trackID: selected.id, preparation: edit)
    edit.gridIsManual = true
    edit.grid = try BeatGrid(bpm: 103, anchorFrame: 0, sampleRate: selected.analysis.sampleRate, downbeatOffset: 0)
    let manualEdit = edit
    let interruptedHint = try await service.applyMixHint(hint, for: source, matching: selected) { encode in
        let data = try encode()
        _ = try await service.updatePreparation(trackID: selected.id, preparation: manualEdit)
        return data
    }
    #expect(interruptedHint == nil)
    let manual = await service.snapshot()
    #expect(manual.track(id: selected.id)?.grid == manualEdit.grid)
    #expect(manual.track(id: selected.id)?.preparation.gridIsManual == true)
    #expect(try store.load(includeWaveforms: false) == manual)
    edit.gridIsManual = false
    edit.grid = nil
    _ = try await service.updatePreparation(trackID: selected.id, preparation: edit)
    let applied = try await service.applyMixHint(hint, for: source, matching: selected)
    #expect(applied?.track(id: selected.id)?.grid?.bpm == hint.bpm)
    #expect(applied?.track(id: selected.id)?.preparation.correctedKey == edit.correctedKey)
}

@Test func nativeRegistrationJournalRetriesAfterAnInterruptedWrite() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    _ = try store.save(.init())
    let service = try LibraryService(store: store)
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "retry"), title: "Test",
        artist: "Fixture", assetURL: openingFixture(), availability: .available)
    let opening = try await NativePlaybackOpening.open(url: openingFixture(), sourceIdentity: item.id)
    let registered = try await service.registerNativeSelection(
        analysis: opening.analysis, metadata: .init(item: item), audioFingerprint: opening.audioFingerprint)
    let track = try #require(registered.snapshot.track(for: item.source))
    let event = PerformanceEvent(sessionID: UUID(), kind: .load, timestamp: Date(), fromTrackID: nil, toTrackID: track.id)
    let journal = root.appendingPathComponent(".pending-history-v1.json")
    try FileManager.default.createDirectory(at: journal, withIntermediateDirectories: false)
    await #expect(throws: (any Error).self) { try await service.record(event) }
    #expect(await service.snapshot() == registered.snapshot)
    try FileManager.default.removeItem(at: journal)
    #expect(try store.load().tracks.isEmpty)
    let saved = try await service.record(event)
    #expect(saved.events.map(\.id) == [event.id])
    #expect(try store.load(includeWaveforms: false) == saved)
    #expect(try store.load().track(for: item.source)?.analysis.waveform == opening.analysis.waveform)
}

@Test func nativeMetadataChangesDoNotInvalidateMusicAnalysis() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let service = try LibraryService(store: store)
    let firstURL = openingFixture()
    let movedURL = store.mediaDirectory.appendingPathComponent("moved.wav")
    try FileManager.default.copyItem(at: firstURL, to: movedURL)
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "metadata-change"), title: "Clock", artist: "Fixture",
        assetURL: firstURL, availability: .available)
    let metadata = MusicLibraryImportMetadata(item: item)
    let first = try await NativePlaybackOpening.open(url: firstURL, sourceIdentity: item.id)
    _ = try await service.registerNativePlayback(
        analysis: first.analysis, metadata: metadata, audioFingerprint: first.audioFingerprint)
    let moved = try await NativePlaybackOpening.open(url: movedURL, sourceIdentity: item.id)
    #expect(first.analysis.contentSHA256 != moved.analysis.contentSHA256)
    #expect(first.audioFingerprint == moved.audioFingerprint)
    let snapshot = try await service.registerNativePlayback(
        analysis: moved.analysis, metadata: metadata, audioFingerprint: moved.audioFingerprint)
    #expect(snapshot.track(id: first.analysis.contentSHA256)?.nativeSourceNeedsAnalysis != true)

    let changedURL = firstURL.deletingLastPathComponent().appendingPathComponent("clock-b-120.wav")
    let changed = try await NativePlaybackOpening.open(url: changedURL, sourceIdentity: item.id)
    #expect(changed.analysis.frameCount == first.analysis.frameCount)
    #expect(changed.audioFingerprint != first.audioFingerprint)
    let replacement = try await service.registerNativePlayback(
        analysis: changed.analysis, metadata: metadata, audioFingerprint: changed.audioFingerprint)
    #expect(replacement.track(id: first.analysis.contentSHA256)?.nativeSourceNeedsAnalysis == true)
}

private final class NativeWaveformPauseProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var paused = false
    private var reports: [Int64] = []
    var count: Int { lock.withLock { reports.count } }
    var first: Int64? { lock.withLock { reports.first } }
    func report(_ value: AudioAnalysis) {
        lock.withLock {
            reports.append(value.waveformDecodedFrames ?? value.frameCount)
            if reports.count == 1 { paused = true }
        }
    }
    func resume() { lock.withLock { paused = false } }
    func wait() async throws {
        while lock.withLock({ paused }) { try await Task.sleep(for: .milliseconds(10)) }
        try Task.checkCancellation()
    }
}

@Test(arguments: [false, true])
func nativeWaveformPausesBetweenChunksAndCanResumeOrCancel(cancel: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let opening = try await NativePlaybackOpening.open(url: openingFixture(), sourceIdentity: "pause")
    let cache = root.appendingPathComponent("pause.pcm")
    let probe = NativeWaveformPauseProbe()
    let task = Task {
        try await opening.waveform(cache: cache, matching: opening.analysis,
                                   waitUntilIdle: { try await probe.wait() }, progress: { probe.report($0) })
    }
    let deadline = ContinuousClock.now + .seconds(3)
    while probe.count == 0, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    #expect(probe.count == 1)
    #expect(try #require(probe.first) >= opening.analysis.waveformDecodedFrames!)
    try await Task.sleep(for: .milliseconds(150))
    #expect(probe.count == 1)
    #expect(!FileManager.default.fileExists(atPath: cache.path))
    if cancel {
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Cancelled waveform completed")
        } catch is CancellationError {}
        #expect(!FileManager.default.fileExists(atPath: cache.path))
    } else {
        probe.resume()
        let result = try await task.value
        #expect(result.waveformDecodedFrames == nil)
        #expect((try cache.resourceValues(forKeys: [.fileSizeKey]).fileSize) == Int(result.frameCount) * 8)
    }
    #expect((try FileManager.default.contentsOfDirectory(atPath: root.path)).allSatisfy { !$0.hasSuffix(".partial") })
}

@Test func linkedMusicRequiresBothRegisteredRevisions() async throws {
    let source = openingFixture()
    let opening = try await NativePlaybackOpening.open(url: source, sourceIdentity: "fixture")
    func item(_ id: String) -> MusicLibraryItem {
        MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: id), title: "Same", artist: "Fixture",
            assetURL: URL(string: "ipod-library://item/item.mp3?id=" + id), availability: .available)
    }
    let first = item("1"), second = item("2")
    let catalog = MusicLibraryCatalog(items: [first, second], playlists: [])
    var track = try Track(title: "Same", mediaFilename: "test.native", analysis: opening.analysis)
    track.nativeLibraryOnly = true
    track.nativeAudioFingerprint = opening.audioFingerprint
    track.nativePlaybackIdentity = NativePlaybackOpening.revisionID(source: first.id,
        url: try #require(first.assetURL), rate: opening.analysis.sampleRate, frames: opening.analysis.frameCount)
    track.musicLibrarySources = [first.source, second.source]
    #expect(!opening.matchesLinkedMusic(of: track, item: second, catalog: catalog))
    let rate = opening.analysis.sampleRate, frames = opening.analysis.frameCount
    let revision = NativePlaybackOpening.revisionID(source: second.id, url: try #require(second.assetURL),
        rate: rate, frames: frames)
    func matches(_ candidate: Track, in catalog: MusicLibraryCatalog = catalog) -> Bool {
        NativePlaybackOpening.matchesLinkedRevision(track: candidate, item: second, catalog: catalog,
            rate: rate, frames: frames, fingerprint: opening.audioFingerprint, revision: revision)
    }
    #expect(matches(track))
    let remote = MusicLibraryItem(source: first.source, title: first.title, artist: first.artist,
                                  assetURL: nil, availability: .notDownloaded)
    let duplicate = MusicLibraryCatalog(items: [remote, first, second], playlists: [])
    #expect(matches(track, in: duplicate))
    let reopened = try JSONDecoder().decode(MusicLibraryCatalog.self, from: JSONEncoder().encode(duplicate))
    #expect(matches(track, in: reopened))
    #expect(!matches(track, in: .init(items: [remote, second], playlists: [])))
    var changed = track
    changed.nativeAudioFingerprint = "other"
    #expect(!matches(changed))
    changed = track
    changed.musicLibrarySources = [first.source]
    #expect(!matches(changed))
    changed = track
    changed.nativePlaybackIdentity = NativePlaybackOpening.revisionID(source: first.id,
        url: try #require(first.assetURL), rate: rate, frames: frames + 1)
    #expect(!matches(changed))
}
