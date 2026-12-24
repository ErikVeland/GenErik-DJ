import Foundation
import Testing
import os

@testable import TDJCore
@testable import TDJInterface

private func queueItem(_ id: String, seconds: Double) -> MusicLibraryItem {
    .init(
        source: .init(platform: .iosMusic, persistentID: id), title: id, artist: "Fixture",
        duration: seconds, assetURL: URL(fileURLWithPath: "/dev/null"), availability: .available)
}

@Test(arguments: [false, true]) @MainActor
func cancellingAnalysisPreparationDiscardsTheQueue(whileRunning: Bool) async throws {
    let song = queueItem("song", seconds: 180)
    let queue = NativeMusicAnalysisQueue(
        catalog: .init(items: [song], playlists: []), tracks: [], loaded: [],
        mediaDirectory: FileManager.default.temporaryDirectory,
        worker: .init(label: "test.analysis-queue-cancellation"))
    let progress = OSAllocatedUnfairLock(initialState: [Double]())
    let started = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    let preparing = Task {
        if !whileRunning { withUnsafeCurrentTask { $0?.cancel() } }
        return await queue.prepare { fraction in
            let isFirst = progress.withLock { values in
                values.append(fraction)
                return values.count == 1
            }
            if isFirst && whileRunning {
                started.continuation.yield(())
                release.wait()
            }
        }
    }
    if whileRunning {
        var stages = started.stream.makeAsyncIterator()
        _ = await stages.next()
        preparing.cancel()
        release.signal()
    }
    #expect(await preparing.value.isEmpty)
    let reports = progress.withLock { $0 }
    #expect(reports.count == (whileRunning ? 1 : 0))
    #expect(!reports.contains(1))
    let fresh = await queue.prepare()
    await queue.begin(try #require(fresh.first))
    #expect(await queue.next()?.id == song.id)
    await queue.finish()
}

@Test(arguments: [[], [60.0], [1141.0], [1141.0, 1140.0, 120.0, 0.0]]) @MainActor
func analysisQueueCompletesMatchingForAllTracksBeforeStructure(durations: [Double]) async {
    let items = durations.enumerated().map { queueItem(String($0.offset), seconds: $0.element) }
    let queue = NativeMusicAnalysisQueue(
        catalog: .init(items: items, playlists: []), tracks: [], loaded: [],
        mediaDirectory: FileManager.default.temporaryDirectory,
        worker: .init(label: "test.analysis-queue"))
    let batches = await queue.prepare()
    let songs = items.filter { $0.duration <= 1140 }.sorted {
        ($0.duration > 0 ? $0.duration : .infinity) < ($1.duration > 0 ? $1.duration : .infinity)
    }.map(\.id)
    let mixes = items.filter { $0.duration > 1140 }.map(\.id)
    var actual: [[String]] = []
    for batch in batches {
        await queue.begin(batch)
        var ids: [String] = []
        while let job = await queue.next() { ids.append(job.id) }
        #expect(ids.count == batch.range.count)
        actual.append(ids)
    }
    #expect(actual == [songs, mixes, songs, mixes].filter { !$0.isEmpty })
    let groupCount = [songs, mixes].filter { !$0.isEmpty }.count
    #expect(
        batches.map(\.pass) == Array(repeating: .matching, count: groupCount)
            + Array(repeating: .structure, count: groupCount))
    #expect(
        batches.map(\.isMix)
            == [songs, mixes, songs, mixes].enumerated().compactMap {
                $0.element.isEmpty ? nil : $0.offset.isMultiple(of: 2) == false
            })
    await queue.finish()
}

@Test(arguments: [false, true]) @MainActor
func analysisQueueDefersLoadedMix(native: Bool) async throws {
    let song = queueItem("song", seconds: 180)
    let mix = queueItem("mix", seconds: 3600)
    let analysis = AudioAnalysis(
        implementation: "Fixture", configurationID: "fixture", contentSHA256: String(repeating: "a", count: 64),
        sampleRate: 44100, frameCount: (native ? 60 : 3600) * 44100, channelCount: 2, waveformFramesPerBin: 512,
        waveform: [], bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1,
        key: .init(tonic: 0, mode: .major), keyConfidence: 1, chroma: [], timbre: [])
    var track = try Track(title: mix.title, artist: "Fixture", mediaFilename: "mix.wav", analysis: analysis)
    track.nativeLibraryOnly = native
    track.musicLibrarySources = [mix.source]
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    if !native { try Data().write(to: directory.appendingPathComponent(track.mediaFilename)) }
    let queue = NativeMusicAnalysisQueue(
        catalog: .init(items: [mix, song], playlists: []), tracks: [track], loaded: [track.id],
        mediaDirectory: directory,
        worker: .init(label: "test.analysis-queue-loaded-mix"))
    let batches = await queue.prepare()
    #expect(batches.count == 4)
    var ids: [String] = []
    for batch in batches {
        await queue.begin(batch)
        while let job = await queue.next() { ids.append(job.id) }
    }
    let mixID = native ? mix.id : track.id
    #expect(ids == [song.id, mixID, song.id, mixID])
    await queue.finish()
}

@Test @MainActor func analysisQueueIncludesDeepPassOnlyOnProducer() async {
    let queue = NativeMusicAnalysisQueue(
        catalog: .init(items: [queueItem("short", seconds: 180), queueItem("mix", seconds: 3600)], playlists: []),
        tracks: [], loaded: [], mediaDirectory: FileManager.default.temporaryDirectory,
        worker: .init(label: "test.deep-queue"), includeDeep: true)
    let batches = await queue.prepare()
    #expect(batches.map(\.pass) == [.matching, .matching, .deep, .deep, .structure, .structure])
    #expect(batches[2].title.contains("Pass 2 of 3"))
    #expect(batches[4].title.contains("Pass 3 of 3"))
    await queue.finish()
}

@Test @MainActor func analysisQueueResumesAfter3402WithoutSkippingInterruptedJobOrLaterPass() async throws {
    let items = (0..<3500).map { queueItem(String($0), seconds: Double($0 + 1) / 10) }
    func makeQueue() -> NativeMusicAnalysisQueue {
        NativeMusicAnalysisQueue(
            catalog: .init(items: items, playlists: []), tracks: [], loaded: [],
            mediaDirectory: FileManager.default.temporaryDirectory,
            worker: .init(label: "test.analysis-resume"))
    }
    let first = makeQueue()
    let batches = await first.prepare()
    await first.begin(try #require(batches.first))
    var completed = Set<String>()
    for _ in 0..<3402 { completed.insert(try #require(await first.next()).id) }
    let interrupted = try #require(await first.next())
    await first.finish()

    let resumed = makeQueue()
    let nextBatches = await resumed.prepare()
    #expect(await resumed.begin(try #require(nextBatches.first), completed: completed) == 3402)
    #expect(await resumed.next()?.id == interrupted.id)
    var remaining = 1
    while let job = await resumed.next() {
        #expect(!completed.contains(job.id))
        remaining += 1
    }
    #expect(remaining == 98)
    let structure = try #require(nextBatches.first { $0.pass == .structure })
    #expect(await resumed.begin(structure) == 0)
    var structureCount = 0
    while await resumed.next() != nil { structureCount += 1 }
    #expect(structureCount == 3500)
    await resumed.finish()
}

@Test @MainActor func analysisResumeRetainsMatchesAndReviewUntilCatalogueChangesOrRunFinishes() {
    let state = NativeMusicSessionState()
    state.resumeAnalysis(catalogVersion: 1)
    state.completedAnalysisJobs[.matching] = ["song"]
    state.matchedAnalysisJobs["song"] = "track"
    state.analysisReviews["song"] = "Check the downbeat."
    state.resumeAnalysis(catalogVersion: 1)
    #expect(state.completedAnalysisJobs[.matching] == ["song"])
    #expect(state.matchedAnalysisJobs["song"] == "track")
    #expect(state.analysisReviews["song"] != nil)
    #expect(state.completedAnalysisJobs[.structure] == nil)
    state.resumeAnalysis(catalogVersion: 2)
    #expect(state.completedAnalysisJobs.isEmpty)
    #expect(state.matchedAnalysisJobs.isEmpty)
    #expect(state.analysisReviews.isEmpty)
    state.completedAnalysisJobs[.matching] = ["song"]
    state.finishedAnalysis = (2, 10)
    state.resumeAnalysis(catalogVersion: 2)
    #expect(state.completedAnalysisJobs.isEmpty)
    #expect(state.finishedAnalysis == nil)
}
