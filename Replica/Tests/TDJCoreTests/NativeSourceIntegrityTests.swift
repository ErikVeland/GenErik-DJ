import AVFoundation
import Darwin
import Foundation
import Testing

@testable import TDJCore

private func nativeIntegrityAudio(_ url: URL, sample: Float, frames: AVAudioFrameCount = 512) throws {
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
    buffer.frameLength = frames
    for channel in 0..<2 { buffer.floatChannelData![channel].initialize(repeating: sample, count: Int(frames)) }
    var settings = format.settings
    settings[AVLinearPCMIsNonInterleaved] = false
    var file: AVAudioFile? = try AVAudioFile(forWriting: url, settings: settings)
    try file!.write(from: buffer)
    file = nil
}

@Test func pcmExportClockPreflightRequiresAReadablePCMExport() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    let export = root.appendingPathComponent("export.caf")
    try nativeIntegrityAudio(export, sample: 0.125)
    #expect(!MusicLibraryAudio.exportHasDifferentPCMClock(url: export, sampleRate: 48_000, frameCount: 512))
    #expect(MusicLibraryAudio.exportHasDifferentPCMClock(url: export, sampleRate: 48_000, frameCount: 513))
    #expect(MusicLibraryAudio.exportHasDifferentPCMClock(url: export, sampleRate: 44_100, frameCount: 512))
    let missing = root.appendingPathComponent("missing.caf")
    #expect(!MusicLibraryAudio.exportHasDifferentPCMClock(url: missing, sampleRate: 44_100, frameCount: 513))
}

@Test(arguments: [false, true], [false, true])
func nativeSourceMustMatchAnalysisBeforeCreatingOrReusingPCMCache(cached: Bool, streamed: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let a = root.appendingPathComponent("source-a.caf")
    let b = root.appendingPathComponent("source-b.caf")
    try nativeIntegrityAudio(a, sample: 0.1)
    try nativeIntegrityAudio(b, sample: 0.3)
    let analysis = try AudioAnalyzer.waveformOnly(url: a)
    let track = try Track(title: "Source A", mediaFilename: "not-copied.caf", analysis: analysis)
    #expect(try AudioAnalyzer.sha256(url: b) != track.id)
    if cached { _ = try PCMCache.prepare(track: track, store: store, sourceURL: a) }
    await #expect(throws: TransportError.nativeSourceChanged) {
        _ = try await PCMCache.prepareAsync(track: track, store: store, streamed: streamed, sourceURL: b)
    }
}

@Test(arguments: [false, true])
func verifiedMusicExportRejectsSameSizeChanges(replacing: Bool) throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    let source = directory.appendingPathComponent("export.caf")
    let replacement = directory.appendingPathComponent("replacement.caf")
    try nativeIntegrityAudio(source, sample: 0.125)
    try nativeIntegrityAudio(replacement, sample: 0.25)
    let writer = try FileHandle(forWritingTo: source)
    defer { try? writer.close() }
    let alternative = try Data(contentsOf: replacement)
    let analysis = try AudioAnalyzer.waveformOnly(url: source)
    let verified = try #require(try VerifiedMusicExport.verify(url: source, temporaryDirectory: directory, checkCancellation: {}))
    let track = try Track(title: "Original export", mediaFilename: "export.caf", analysis: analysis)
    try verified.checkUnchanged()

    var before = stat()
    try #require(fstat(writer.fileDescriptor, &before) == 0)
    try #require(before.st_size == alternative.count)
    let dates = [before.st_atimespec, before.st_mtimespec]
    if replacing {
        try #require(dates.withUnsafeBufferPointer { utimensat(AT_FDCWD, replacement.path, $0.baseAddress, 0) } == 0)
        try #require(rename(replacement.path, source.path) == 0)
    } else {
        try writer.write(contentsOf: alternative)
        try writer.synchronize()
        try #require(dates.withUnsafeBufferPointer { futimens(writer.fileDescriptor, $0.baseAddress) } == 0)
    }
    var after = stat()
    try #require(lstat(source.path, &after) == 0)
    #expect(before.st_size == after.st_size)
    #expect(before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec)
    #expect(before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec)
    #expect(throws: TransportError.nativeSourceChanged) {
        _ = try PCMCache.prepare(track: track, store: store, streamed: true, sourceURL: source, verifiedExport: verified)
    }
    #expect(throws: TransportError.nativeSourceChanged) {
        _ = try VerifiedMusicExport.analyse(
            url: source, temporaryDirectory: directory, checkedExport: verified, checkCancellation: {})
    }
}

private enum SavedExportMatch: CaseIterable {
    case exact, differentRecording, differentFrameCount, missingWaveform, damagedWaveform
    case missingWaveformWithDifferentFrameCount, blockedWaveformWrite
}

@Test(arguments: SavedExportMatch.allCases)
private func musicExportReusesOnlyAnExactCompleteSavedWaveform(match: SavedExportMatch) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let original = root.appendingPathComponent("original.caf")
    try nativeIntegrityAudio(original, sample: 0.125, frames: 65_536)
    let exact = try AudioAnalyzer.waveformOnly(url: original)
    let saved = match == .differentFrameCount || match == .missingWaveformWithDifferentFrameCount
        ? exact.replacingWaveform(exact.waveform, configurationID: exact.configurationID,
                                  frameCount: exact.frameCount + 1, decodedFrames: nil)
        : exact
    let prior = MusicLibrarySource(platform: .iosMusic, persistentID: "prepared-export")
    var track = try Track(title: "Prepared", mediaFilename: "original.caf", analysis: saved)
    track.nativeLibraryOnly = true
    track.musicLibrarySources = [prior]
    track.preparation.grid = try BeatGrid(bpm: 123, anchorFrame: 480, sampleRate: saved.sampleRate)
    track.preparation.gridIsManual = true
    track.preparation.correctedKey = MusicalKey(tonic: 1, mode: .minor)
    var library = LibrarySnapshot()
    library.tracks = [track]
    let savedLibrary = try store.save(library)
    let retained = try #require(savedLibrary.track(id: track.id))
    let reference = try #require(retained.analysis.waveformReference)
    let waveformFile = store.waveformDirectory.appendingPathComponent(reference)
    switch match {
    case .missingWaveform, .missingWaveformWithDifferentFrameCount:
        try FileManager.default.removeItem(at: waveformFile)
    case .damagedWaveform:
        let contents = try Data(contentsOf: waveformFile)
        try Data(contents.dropLast()).write(to: waveformFile, options: .atomic)
    case .blockedWaveformWrite:
        try FileManager.default.removeItem(at: waveformFile)
        try FileManager.default.createDirectory(at: waveformFile, withIntermediateDirectories: false)
    case .exact, .differentRecording, .differentFrameCount:
        break
    }
    let manualCue = PerformanceCue(frame: 960)
    var performance = PerformancePreparation()
    performance.cues[track.id] = [1: manualCue]
    let performanceURL = root.appendingPathComponent("performance.json")
    try performance.save(to: performanceURL)

    let directory = root.appendingPathComponent("Exports", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    let export = directory.appendingPathComponent("original.caf")
    if match == .differentRecording {
        try nativeIntegrityAudio(export, sample: 0.25, frames: 65_536)
    } else {
        try FileManager.default.copyItem(at: original, to: export)
    }
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "new-export-alias"), title: track.title, artist: track.artist,
        duration: exact.duration, assetURL: export, availability: .available)
    let service = try LibraryService(store: store)
    let measurement = AnalysisMeasurement(runID: "test", jobID: "musicExport", pass: "load", duration: exact.duration)
    let result = try await AnalysisMeasurement.$current.withValue(measurement) {
        let checked: VerifiedMusicExport?
        if match == .differentRecording {
            do {
                _ = try await PCMCache.prepareAsync(
                    track: retained, store: store, streamed: true, sourceURL: export, temporaryExportDirectory: directory)
                Issue.record("The different export was accepted for the old recording.")
                throw TransportError.invalid
            } catch let mismatch as VerifiedMusicExport.RecordingMismatch {
                checked = mismatch.checkedExport
            }
        } else if match == .exact {
            checked = try #require(try VerifiedMusicExport.verify(
                url: export, temporaryDirectory: directory, checkCancellation: {}))
        } else {
            checked = nil
        }
        return try await service.analyzeNativeMusicForPlayback(
            url: export, musicLibrary: .init(item: item), temporaryDirectory: directory, preservePreparationFor: [],
            checkedExport: checked)
    }
    let record = measurement.finish(outcome: "ready")
    #expect(record.stageCalls["sourceHash"] == 1)
    #expect(record.cacheHits.contains("savedExportWaveform") == (match == .exact))
    #expect(record.stageCalls["decodeWaveform"] == (match == .exact ? nil : 1))
    let attemptedRepair = match == .missingWaveform || match == .damagedWaveform || match == .blockedWaveformWrite
    #expect(record.stageCalls["restoreSavedExportWaveform"] == (attemptedRepair ? 1 : nil))

    let verified = try #require(result.verifiedExport)
    let decoded = try AudioAnalyzer.waveformOnly(url: export)
    #expect(verified.matches(decoded, at: export))
    let reopened = try store.load(includeWaveforms: false)
    let selected = try #require(reopened.track(for: item.source))
    #expect(selected.analysis.contentSHA256 == decoded.contentSHA256)
    #expect(reopened.track(for: prior)?.preparation == track.preparation)
    #expect(try PerformancePreparation.load(from: performanceURL).cues[track.id] == [1: manualCue])
    if match == .differentRecording {
        #expect(selected.id != track.id)
        #expect(reopened.tracks.count == 2)
    } else {
        #expect(selected.id == track.id)
        #expect(selected.preparation == track.preparation)
        #expect(reopened.tracks.count == 1)
    }
    if match == .exact || match == .missingWaveform || match == .damagedWaveform {
        #expect(selected.analysis == retained.analysis)
        #expect(try store.hydrate(selected).analysis.waveform == exact.waveform)
    }
    if match == .missingWaveformWithDifferentFrameCount {
        #expect(!FileManager.default.fileExists(atPath: waveformFile.path))
    }
    if match == .blockedWaveformWrite {
        #expect(record.counters["savedExportWaveformRepairErrors"] == 1)
    }
    if match == .missingWaveform || match == .damagedWaveform {
        let retry = MusicLibraryItem(
            source: .init(platform: .iosMusic, persistentID: "later-export-alias"), title: track.title, artist: track.artist,
            duration: exact.duration, assetURL: export, availability: .available)
        let retryMeasurement = AnalysisMeasurement(runID: "test", jobID: "reopenedExport", pass: "load", duration: exact.duration)
        let retryResult = try await AnalysisMeasurement.$current.withValue(retryMeasurement) {
            try await service.analyzeNativeMusicForPlayback(
                url: export, musicLibrary: .init(item: retry), temporaryDirectory: directory, preservePreparationFor: [])
        }
        let retryRecord = retryMeasurement.finish(outcome: "ready")
        #expect(retryResult.snapshot.track(for: retry.source)?.id == track.id)
        #expect(retryRecord.cacheHits.contains("savedExportWaveform"))
        #expect(retryRecord.stageCalls["decodeWaveform"] == nil)
    }
}

private enum ExportRelinkTarget: CaseIterable {
    case exactPreparation, differentClock, newRecording
}

@Test(arguments: ExportRelinkTarget.allCases, [false, true])
private func verifiedMusicExportRelinksOnlyToAnExactRecording(target: ExportRelinkTarget, largeJournal: Bool) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let previousAudio = root.appendingPathComponent("previous.caf")
    let directory = root.appendingPathComponent("Exports", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    let export = directory.appendingPathComponent("export.caf")
    try nativeIntegrityAudio(previousAudio, sample: 0.25, frames: 65_536)
    try nativeIntegrityAudio(export, sample: 0.125, frames: 65_536)
    var previousAnalysis = try AudioAnalyzer.waveformOnly(url: previousAudio)
    previousAnalysis.musicalAnalysisDeferred = false
    let exact = try AudioAnalyzer.waveformOnly(url: export)
    let preparedAnalysis = target != .differentClock ? exact : exact.replacingWaveform(
        exact.waveform, configurationID: exact.configurationID, frameCount: exact.frameCount + 1, decodedFrames: nil)
    let source = MusicLibrarySource(platform: .iosMusic, persistentID: "existing-native-source")
    let retainedSource = MusicLibrarySource(platform: .iosMusic, persistentID: "previous-recording")
    let preparedSource = MusicLibrarySource(platform: .iosMusic, persistentID: "prepared-recording")
    var previous = try Track(title: "Previous", mediaFilename: "previous.caf", analysis: previousAnalysis)
    previous.nativeLibraryOnly = true
    if target != .newRecording {
        previous.nativePlaybackIdentity = previousAnalysis.contentSHA256
        previous.nativeAudioFingerprint = previousAnalysis.contentSHA256
    }
    previous.musicLibrarySources = [source, retainedSource]
    previous.preparation.grid = try BeatGrid(bpm: 110, anchorFrame: 240, sampleRate: previousAnalysis.sampleRate)
    previous.preparation.gridIsManual = true
    var prepared = try Track(title: "Prepared", mediaFilename: "export.caf", analysis: preparedAnalysis)
    prepared.nativeLibraryOnly = true
    prepared.musicLibrarySources = [preparedSource]
    prepared.preparation.grid = try BeatGrid(bpm: 123, anchorFrame: 480, sampleRate: exact.sampleRate)
    prepared.preparation.gridIsManual = true
    prepared.preparation.correctedKey = MusicalKey(tonic: 1, mode: .minor)
    var library = LibrarySnapshot()
    library.tracks = target == .newRecording ? [previous] : [previous, prepared]
    let saved = try store.save(library)
    let baseFile = try Data(contentsOf: store.libraryURL)

    var performance = PerformancePreparation()
    performance.cues[previous.id] = [1: PerformanceCue(frame: 480)]
    if target != .newRecording { performance.cues[prepared.id] = [1: PerformanceCue(frame: 960, loopEnd: 48_960)] }
    let performanceURL = root.appendingPathComponent("performance.json")
    try performance.save(to: performanceURL)
    let item = MusicLibraryItem(source: source, title: prepared.title, artist: "", duration: exact.duration,
                                assetURL: export, availability: .available)
    let service = try LibraryService(store: store)
    let session = UUID()
    let previousLoad = PerformanceEvent(
        sessionID: session, kind: .load, timestamp: Date(), fromTrackID: nil, toTrackID: previous.id)
    let beforeRelink = try await service.record(previousLoad)
    if largeJournal {
        let journal = root.appendingPathComponent(".pending-history-v1.json")
        var history = try Data(contentsOf: journal)
        history.append(Data(repeating: 0x20, count: 1024 * 1024))
        try history.write(to: journal)
    }

    let measurement = AnalysisMeasurement(runID: "test", jobID: "relinkExport", pass: "load", duration: exact.duration)
    let result = try await AnalysisMeasurement.$current.withValue(measurement) {
        try await service.analyzeNativeMusicForPlayback(
            url: export, musicLibrary: .init(item: item), temporaryDirectory: directory, preservePreparationFor: [])
    }
    let record = measurement.finish(outcome: "ready")
    #expect(record.stageCalls["sourceHash"] == 1)
    #expect(record.cacheHits.contains("savedExportWaveform") == (target == .exactPreparation))
    #expect(record.stageCalls["decodeWaveform"] == (target == .exactPreparation ? nil : 1))

    let reopened = try store.load(includeWaveforms: false)
    let relinked = target != .differentClock
    let chosenID = relinked ? prepared.id : previous.id
    let journalRelink = relinked && !largeJournal
    let expectedUpdates = (relinked ? 1 : 0) + (journalRelink ? 1 : 0)
    #expect(reopened.revision == beforeRelink.revision + expectedUpdates)
    #expect((try Data(contentsOf: store.libraryURL) == baseFile) == !(relinked && largeJournal))
    #expect(reopened == result.snapshot)
    #expect(reopened.events == [previousLoad])
    #expect(result.snapshot.track(for: source)?.id == chosenID)
    #expect(reopened.track(for: source)?.id == chosenID)
    #expect(reopened.tracks.count == 2)
    #expect(reopened.tracks.filter { $0.musicLibrarySources?.contains(source) == true }.count == 1)
    #expect(reopened.track(for: retainedSource)?.analysis == saved.track(id: previous.id)?.analysis)
    #expect(reopened.track(for: retainedSource)?.preparation == previous.preparation)
    #expect(reopened.track(for: preparedSource)?.analysis == saved.track(id: prepared.id)?.analysis)
    #expect(reopened.track(for: preparedSource)?.preparation == saved.track(id: prepared.id)?.preparation)
    if target == .newRecording {
        let created = try #require(reopened.track(for: source))
        #expect(created.analysis.contentSHA256 == exact.contentSHA256)
        #expect(created.nativeLibraryOnly == true)
        #expect(try store.hydrate(created).analysis.waveform == exact.waveform)
    }
    #expect(try PerformancePreparation.load(from: performanceURL).cues == performance.cues)
    #expect(result.verifiedExport?.matches(exact, at: export) == true)
    let nextLoad = PerformanceEvent(
        sessionID: session, kind: .load, timestamp: Date(), fromTrackID: previous.id, toTrackID: chosenID)
    let recorded = try await service.record(nextLoad)
    #expect(recorded.events == [previousLoad, nextLoad])
    #expect(try store.load(includeWaveforms: false) == recorded)
}

@Test func structurePCMRequiresTheExactAudioSource() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: root) }
    let original = root.appendingPathComponent("original.caf")
    let replacement = root.appendingPathComponent("replacement.caf")
    let destination = root.appendingPathComponent("structure.pcm")
    try nativeIntegrityAudio(original, sample: 0.125)
    try nativeIntegrityAudio(replacement, sample: 0.25)

    let analysis = try AudioAnalyzer.waveformOnly(url: original)
    let other = try await AnalysisWorker.shared.audioIdentity(url: replacement)
    try #require(other.sha256 != analysis.contentSHA256)
    try #require(other.sampleRate == analysis.sampleRate && other.frameCount == analysis.frameCount)
    try #require(other.channels == analysis.channelCount)
    await #expect(throws: TransportError.nativeSourceChanged) {
        try await PCMCache.writeStructurePCM(source: replacement, destination: destination, matching: analysis)
    }
    #expect(!FileManager.default.fileExists(atPath: destination.path))

    let pcm = Array(repeating: Float(0.125), count: Int(analysis.frameCount) * 2).withUnsafeBytes { Data($0) }
    try Data("prior result".utf8).write(to: destination)
    try await PCMCache.writeStructurePCM(source: original, destination: destination, matching: analysis)
    #expect(try Data(contentsOf: destination) == pcm)
    await #expect(throws: TransportError.nativeSourceChanged) {
        try await PCMCache.writeStructurePCM(source: replacement, destination: destination, matching: analysis)
    }
    #expect(try Data(contentsOf: destination) == pcm)
    #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).allSatisfy { !$0.hasSuffix(".partial") })
}

@Test func filesImportPromotesAnExistingNativeReferenceToManagedMedia() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let service = try LibraryService(store: store)
    let source = root.appendingPathComponent("original.caf")
    try nativeIntegrityAudio(source, sample: 0.1)
    let item = MusicLibraryItem(
        source: .init(platform: .macMusic, persistentID: "promotion"), title: "Original", artist: "Artist",
        assetURL: source, availability: .available)
    let native = try await service.analyzeNativeMusic(url: source, musicLibrary: .init(item: item), quickLoad: true)
    #expect(native.tracks.first?.nativeLibraryOnly == true)
    let imported = try await service.importAudio(url: source)
    let track = try #require(imported.tracks.first)
    #expect(imported.tracks.count == 1)
    #expect(track.nativeLibraryOnly != true)
    #expect(track.musicLibrarySources == [item.source])
    let managed = store.mediaDirectory.appendingPathComponent(track.mediaFilename)
    #expect(FileManager.default.fileExists(atPath: managed.path))
    #expect(try AudioAnalyzer.sha256(url: source) == track.id)
    #expect(try store.load().tracks.first?.nativeLibraryOnly != true)
}

private final class NativeMutationOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var changed = false
    func claim() -> Bool {
        lock.withLock {
            if changed { return false }
            changed = true
            return true
        }
    }
    var didChange: Bool { lock.withLock { changed } }
}

@Test func nativeSourceChangeDuringConversionCannotPublishTheOldIdentityCache() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let source = root.appendingPathComponent("mutable.caf")
    let replacementURL = root.appendingPathComponent("replacement.caf")
    try nativeIntegrityAudio(source, sample: 0.1, frames: 65536)
    try nativeIntegrityAudio(replacementURL, sample: 0.3, frames: 65536)
    let replacement = try Data(contentsOf: replacementURL)
    let analysis = try AudioAnalyzer.waveformOnly(url: source)
    let track = try Track(title: "Before mutation", mediaFilename: "not-copied.caf", analysis: analysis)
    let cacheDirectory = root.appendingPathComponent("PlaybackCache")
    let mutation = NativeMutationOnce()
    #expect(throws: TransportError.self) {
        _ = try PCMCache.prepare(
            track: track, store: store, sourceURL: source,
            checkCancellation: {
                let partials =
                    (try? FileManager.default.contentsOfDirectory(
                        at: cacheDirectory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
                if partials.contains(where: {
                    $0.pathExtension == "partial"
                        && ((try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 0
                }), mutation.claim() {
                    try replacement.write(to: source)
                }
            })
    }
    #expect(mutation.didChange)
    #expect(
        !FileManager.default.fileExists(
            atPath: cacheDirectory.appendingPathComponent(track.id + "-stereo-f32-v1.pcm").path))
}

private final class NativeAnalysisHold: @unchecked Sendable {
    private let entered = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    private let release = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var opened = false
    private var expired = false
    func hold() {
        entered.continuation.yield(())
        release.wait()
    }
    func waitUntilEntered() async { for await _ in entered.stream { return } }
    func open(expired: Bool = false) {
        let signal = lock.withLock {
            self.expired = self.expired || expired
            if opened { return false }
            opened = true
            return true
        }
        if signal { release.signal() }
    }
    var timedOut: Bool { lock.withLock { expired } }
}

@Test func nativeQuickPreparationDoesNotJoinHeldFullAnalysis() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let source = root.appendingPathComponent("quick.caf")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try nativeIntegrityAudio(source, sample: 0.1)
    let service = try LibraryService(store: WorkspaceStore(root: root))
    let item = MusicLibraryItem(
        source: .init(platform: .macMusic, persistentID: "quick"), title: "Quick", artist: "Artist", assetURL: source,
        availability: .available)
    let held = NativeAnalysisHold()
    let full = Task {
        try await AnalysisWorker.shared.run { _ in
            held.hold()
            return true
        }
    }
    await held.waitUntilEntered()
    // The watchdog releases the held worker. It is not an audio deadline.
    let watchdog = Task.detached {
        do { try await Task.sleep(for: .seconds(2)) } catch { return }
        held.open(expired: true)
    }
    defer {
        held.open()
        watchdog.cancel()
    }
    let snapshot = try await service.analyzeNativeMusic(url: source, musicLibrary: .init(item: item), quickLoad: true)
    #expect(!held.timedOut)
    #expect(snapshot.tracks.first?.analysis.musicalAnalysisDeferred == true)
    held.open()
    _ = try await full.value
}

@Test func repeatedNativeDecodesKeepTheSameContentIdentity() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let source = root.appendingPathComponent("source.caf")
    try nativeIntegrityAudio(source, sample: 0.125, frames: 65536)
    let a = root.appendingPathComponent("first.caf")
    let b = root.appendingPathComponent("second.caf")
    try await MusicLibraryAudio.decodeAsset(url: source, destination: a)
    try await MusicLibraryAudio.decodeAsset(url: source, destination: b)
    #expect(try AudioAnalyzer.sha256(url: a) == AudioAnalyzer.sha256(url: b))
}
