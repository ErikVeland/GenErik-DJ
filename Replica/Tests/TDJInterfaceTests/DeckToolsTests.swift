import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@MainActor private func loadedClockModel() async throws -> (ReplicaModel, URL, Track) {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.importFiles([base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")])
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    return (model, root, track)
}

@Test @MainActor func savedTempoDetectionRangeAppliesToTheNextImport() async throws {
    let (model, root, original) = try await loadedClockModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.performance.tempoDetectionRange = .bpm90
    await model.flushPerformanceWrites()
    await model.flushWrites()

    let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    #expect(restarted.performance.tempoDetectionRange == .bpm90)
    let restored = try #require(restarted.library.track(id: original.id))
    #expect(restored.analysis.configurationID.hasSuffix("-68.0-135.0"))
    #expect(restored.grid == original.grid)

    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    await restarted.importFiles([base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-b-120.wav")])
    let imported = try #require(restarted.library.tracks.first { $0.id != original.id })
    #expect(imported.analysis.configurationID.hasSuffix("-90.0-179.0"))
    #expect(imported.bpm.map { (90.0...179.0).contains($0) } == true)
}

@Test func loopStepperRunsFromOneThirtySecondToThirtyTwoBeats() {
    let sizes = PerformancePreparation.loopSizes
    #expect(sizes.first == 1.0 / 32 && sizes.last == 32 && sizes.count == 11)
    #expect(zip(sizes, sizes.dropFirst()).allSatisfy { $1 == $0 * 2 })
    #expect(PerformancePreparation.steppedLoopSize(from: 4, direction: 1) == 8)
    #expect(PerformancePreparation.steppedLoopSize(from: 4, direction: -1) == 2)
    #expect(PerformancePreparation.steppedLoopSize(from: 32, direction: 1) == 32)
    #expect(PerformancePreparation.steppedLoopSize(from: 1.0 / 32, direction: -1) == 1.0 / 32)
    #expect(PerformancePreparation.loopSizeLabel(0.0625) == "1/16" && PerformancePreparation.loopSizeLabel(32) == "32")
}

@Test @MainActor func loopStepperChangesTheDeckLoopSize() async throws {
    let (model, root, _) = try await loadedClockModel()
    defer { try? FileManager.default.removeItem(at: root) }
    model.setLoopSize(4, deck: .a)
    model.stepLoopSize(direction: -1, deck: .a)
    #expect(model.performance.loopBeats(for: .a) == 2)
    for _ in 0..<10 { model.stepLoopSize(direction: -1, deck: .a) }
    #expect(model.performance.loopBeats(for: .a) == 1.0 / 32)
}

@Test @MainActor func beatJumpMovesWholeBeatsFromThePlayhead() async throws {
    let (model, root, _) = try await loadedClockModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let grid = try #require(model.grid(.a))
    let start = try #require(model.playbackSnapshot?.a.sourceFrame)
    model.beatJump(beats: 4, deck: .a)
    let after = try #require(model.playbackSnapshot?.a.sourceFrame)
    #expect(abs(after - (start + 4 * grid.framesPerBeat)) < 1)
    model.beatJump(beats: -2, deck: .a)
    #expect(abs((model.playbackSnapshot?.a.sourceFrame ?? 0) - (start + 2 * grid.framesPerBeat)) < 1)
}

@Test @MainActor func tempoFaderSetsUnsyncedDeckSpeed() async throws {
    let (model, root, _) = try await loadedClockModel()
    defer { try? FileManager.default.removeItem(at: root) }
    if model.playbackSnapshot?.a.synced == true { model.toggleSync(deck: .a) }
    model.setDeckTempo(percent: 4, deck: .a)
    #expect(abs(model.deckTempoPercent(deck: .a) - 4) < 0.01)
    model.setDeckTempo(percent: 0, deck: .a)
    #expect(abs(model.deckTempoPercent(deck: .a)) < 0.01)
}

private func entry(
    _ id: String, bpm: Double?, key: MusicalKey?, availability: MusicLibraryItem.Availability = .available
) -> LibraryBrowserEntry {
    LibraryBrowserEntry(
        nativeItem: .init(
            source: .init(platform: .iosMusic, persistentID: id), title: id, artist: "", duration: 200,
            assetURL: availability == .available ? URL(string: "ipod-library://item/\(id)") : nil,
            availability: availability), hint: .init(bpm: bpm, key: key, isMix: false))
}

@Test func ipadRecommendationPartnerBoostAndPlayedWindowChangeOrder() {
    let key = MusicalKey(tonic: 0, mode: .major)
    let seed = entry("seed", bpm: 120, key: key)
    let partner = entry("partner", bpm: 126, key: key)
    let other = entry("other", bpm: 120, key: key)
    let now = Date(timeIntervalSince1970: 10_000)
    func ranked(age: Double? = nil, loaded: Set<String> = []) -> [String] {
        BrowserRecommendations.iPadMatches(
            for: seed, in: [seed, other, partner], loaded: loaded,
            partner: [partner.id], recentLoads: age.map { [partner.id: now.addingTimeInterval(-$0)] } ?? [:], now: now,
            mediaDirectory: FileManager.default.temporaryDirectory, nativeCatalogIsCurrent: true
        ).map(\.id)
    }
    #expect(ranked() == [partner.id, other.id])
    #expect(ranked(age: 900) == [other.id, partner.id])
    #expect(ranked(age: 1_800) == [partner.id, other.id])
    #expect(ranked(loaded: [partner.id]) == [other.id, partner.id])
}

@Test func ipadRecommendationsSkipUnavailableAudioBeforeApplyingLimit() {
    let key = MusicalKey(tonic: 0, mode: .major)
    let seed = entry("seed", bpm: 120, key: key)
    let unavailable = entry("cloud", bpm: 120, key: key, availability: .notDownloaded)
    let local = entry("local", bpm: 121, key: key)
    let matches = BrowserRecommendations.iPadMatches(
        for: seed, in: [unavailable, local], loaded: [], partner: [unavailable.id], recentLoads: [:],
        now: Date(timeIntervalSince1970: 10_000), mediaDirectory: FileManager.default.temporaryDirectory,
        nativeCatalogIsCurrent: true, limit: 1)
    #expect(matches.map(\.id) == [local.id])
}

@Test @MainActor func ipadRecommendationsRequireReadableManagedAudioWhenMusicAvailabilityIsStale() async throws {
    let (model, root, track) = try await loadPlayheadFixture(prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let seed = entry("seed", bpm: 120, key: track.key)
    let stale = entry("stale", bpm: 120, key: track.key)
    let alias = try #require(entry("alias", bpm: 120, key: track.key).nativeItem)
    let managed = LibraryBrowserEntry(nativeItem: alias, track: track)
    let mediaDirectory = model.store.mediaDirectory
    func rank() -> [BrowserRecommendations.Match] {
        BrowserRecommendations.iPadMatches(
            for: seed, in: [stale, managed], loaded: [], partner: [stale.id], recentLoads: [:], now: Date(),
            mediaDirectory: mediaDirectory, nativeCatalogIsCurrent: false)
    }
    let withAudio = rank()
    #expect(withAudio.map { $0.entry.track?.id } == [track.id])
    #expect(withAudio.first?.entry.nativeItem == nil)
    try FileManager.default.removeItem(at: mediaDirectory.appendingPathComponent(track.mediaFilename))
    #expect(rank().isEmpty)
    await model.finishForShutdown()
}

@Test func ipadRecommendationBoostsNewLocalAudioWithoutChangingItsLibraryDate() throws {
    let now = Date(timeIntervalSince1970: 2_000_000)
    let libraryDate = now.addingTimeInterval(-90 * 86_400)
    let source = MusicLibrarySource(platform: .iosMusic, persistentID: "download")
    let offline = MusicLibraryItem(source: source, title: "Download", artist: "", dateAdded: libraryDate,
                                   assetURL: nil, availability: .notDownloaded)
    let online = MusicLibraryItem(source: source, title: "Download", artist: "", dateAdded: libraryDate,
                                  assetURL: URL(string: "ipod-library://item/download"), availability: .available)
    let current = MusicLibraryCatalog(items: [online], playlists: [])
    let previous = MusicLibraryCatalog(items: [offline], playlists: [])
    #expect(current.trackingDeviceAdditions(previous: current, now: now).deviceAdditions.isEmpty)
    let downloaded = current.trackingDeviceAdditions(previous: previous, now: now)
    let cached = try JSONDecoder().decode(MusicLibraryCatalog.self, from: JSONEncoder().encode(downloaded))
    #expect(cached.deviceAdditions == [online.id: now])
    #expect(cached.items.first?.dateAdded == libraryDate)
    let key = MusicalKey(tonic: 0, mode: .major)
    let seed = entry("seed", bpm: 120, key: key)
    let incumbent = entry("incumbent", bpm: 120, key: key)
    let added = LibraryBrowserEntry(nativeItem: online, hint: .init(bpm: 122, key: key, isMix: false))
    func top(at date: Date, recentLoads: [String: Date] = [:]) -> String? {
        BrowserRecommendations.iPadMatches(
            for: seed, in: [incumbent, added], loaded: [], partner: [], recentLoads: recentLoads,
            deviceAdditions: cached.deviceAdditions, now: date, mediaDirectory: FileManager.default.temporaryDirectory,
            nativeCatalogIsCurrent: true
        ).first?.id
    }
    #expect(top(at: now) == added.id)
    #expect(top(at: now, recentLoads: [added.id: now]) == incumbent.id)
    #expect(top(at: now.addingTimeInterval(7 * 86_400)) == incumbent.id)
}

@Test func collectionOnlySeedGivesRecommendationsAndExcludesLoadedTracks() {
    let seed = entry("seed", bpm: 128, key: .init(tonic: 9, mode: .minor))
    let library = [
        entry("a", bpm: 127, key: .init(tonic: 9, mode: .minor)), entry("loaded", bpm: 128, key: nil),
        entry("far", bpm: 90, key: nil),
    ]
    let matches = BrowserRecommendations.matches(for: seed, in: library, excluding: [library[1].id])
    #expect(matches.map(\.entry.title) == ["a"])
}

@Test func seedWithoutKeyFallsBackToTempoAndWithoutTempoToKey() {
    let noKey = entry("seed", bpm: 120, key: nil)
    let library = [
        entry("x", bpm: 121, key: .init(tonic: 0, mode: .major)), entry("y", bpm: 60, key: nil),
        entry("z", bpm: 140, key: nil),
    ]
    #expect(Set(BrowserRecommendations.matches(for: noKey, in: library).map(\.entry.title)) == ["x", "y"])
    let noTempo = entry("seed2", bpm: nil, key: .init(tonic: 0, mode: .major))
    #expect(BrowserRecommendations.matches(for: noTempo, in: library).map(\.entry.title) == ["x"])
}

@Test @MainActor func recommendationSeedFollowsLoadingAndPlaying() async throws {
    let (model, root, track) = try await loadedClockModel()
    defer { try? FileManager.default.removeItem(at: root) }
    #expect(model.recommendationSeedDeck(destination: nil) == .a)
    #expect(model.lastLoadedDeck == .a)
    #expect(model.recommendationSeed(deck: .a)?.bpm.map { abs($0 - 120) < 0.5 } == true)
    // Suggesting for deck B uses deck A as the reference; suggesting for A has no reference yet.
    #expect(model.recommendationSeedDeck(destination: .b) == .a)
    #expect(model.recommendationSeedDeck(destination: .a) == nil)
    model.load(trackID: track.id, deck: .b)
    await model.flushWrites()
    #expect(model.recommendationSeedDeck(destination: nil) == .b)
}

@Test @MainActor func ipadRecommendationDisplayTempoMatchesThePlayingSyncedReference() async throws {
    let (model, root, _) = try await loadedClockModel()
    defer { try? FileManager.default.removeItem(at: root) }
    let seedDeck = try #require(model.recommendationSeedDeck(destination: .b))
    let seed = try #require(model.recommendationSeed(deck: seedDeck))
    let sourceTempo = try #require(seed.bpm)
    #expect(model.iPadRecommendationTempo(for: seedDeck, seedTempo: sourceTempo) == sourceTempo)
    #expect(model.iPadRecommendationTempo(for: nil, seedTempo: sourceTempo) == sourceTempo)
    #expect(model.iPadRecommendationTempo(for: nil, seedTempo: nil) == nil)

    model.setSync(true, deck: seedDeck)
    model.pressPlay(deck: seedDeck, vinylStop: false)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()
    try #require(model.controlDisplay[seedDeck].phase == .playing)
    try #require(model.controlDisplay[seedDeck].synced)
    try model.playback.setMasterBPM(136.04)
    _ = model.playback.core.renderOffline(frames: 512)
    model.refreshPlayback()

    let displayed = try #require(model.iPadRecommendationTempo(for: seedDeck, seedTempo: sourceTempo))
    #expect(displayed == 136)
    let sourceMatch = entry("source", bpm: sourceTempo, key: seed.key)
    let masterMatch = entry("master", bpm: displayed, key: seed.key)
    let results = BrowserRecommendations.iPadMatches(
        for: seed, in: [sourceMatch, masterMatch], loaded: [], partner: [], recentLoads: [:],
        now: Date(timeIntervalSince1970: 10_000), mediaDirectory: root, nativeCatalogIsCurrent: true,
        performanceTempo: displayed)
    #expect(results.map(\.id) == [masterMatch.id, sourceMatch.id])
    #expect(results.map(\.tempoCompatible) == [true, false])

    model.setSync(false, deck: seedDeck)
    await model.flushTransportRequests()
    model.refreshPlayback()
    try #require(!model.controlDisplay[seedDeck].synced)
    #expect(model.iPadRecommendationTempo(for: seedDeck, seedTempo: sourceTempo) == sourceTempo)
    await model.finishForShutdown()
}

@Test func sortMenuOrdersByCollectionTempoAndKey() async throws {
    let catalog = MusicLibraryCatalog(
        items: ["slow", "fast", "mid"].map {
            MusicLibraryItem(
                source: .init(platform: .iosMusic, persistentID: $0), title: $0, artist: "", duration: 200,
                assetURL: nil, availability: .notDownloaded)
        }, playlists: [])
    let hints = ["ios:slow": BrowserPreparationHint(bpm: 90, key: nil, isMix: false)].merging(
        Dictionary(
            uniqueKeysWithValues: catalog.items.map {
                (
                    $0.id,
                    BrowserPreparationHint(
                        bpm: ["slow": 90.0, "fast": 140, "mid": 120][$0.title]!, key: nil, isMix: false)
                )
            })
    ) { $1 }
    let byBPM = try await LibraryBrowserProjection.build(
        tracks: [], suggestionIDs: nil, search: "", sort: .bpm, category: .songs, group: nil, playlists: .init(),
        catalog: catalog, hints: hints)
    #expect(byBPM.entries.map(\.title) == ["slow", "mid", "fast"])
    #expect(CollectionSort.allCases.map(\.rawValue) == ["Title", "Artist", "Album", "Key", "BPM", "Date Added", "Duration"])
}

@Test func playedRecommendationAliasesDisappearBeforeTheTopLimit() {
    let seed = entry("reference", bpm: 120, key: nil)
    let played = entry("performed-native", bpm: 120, key: nil)
    let repeatInPlaylist = played.withOccurrenceID("playlist-repeat")
    let candidates = (1...15).map { entry("fresh-\($0)", bpm: 121, key: nil) }
    let rows = [played, repeatInPlaylist] + candidates
    let ranked = BrowserRecommendations.matches(for: seed, in: rows, excluding: [played.membershipID], limit: 12)
    #expect(ranked.count == 12)
    #expect(ranked.allSatisfy { $0.entry.membershipID != played.membershipID })
    #expect(rows[1].membershipID == played.membershipID)
}

@Test @MainActor func recommendationHistoryFollowsTheRealPerformanceBoundary() async throws {
    let (model, root, track) = try await loadedClockModel()
    defer { try? FileManager.default.removeItem(at: root) }
    #expect(model.performedRecommendationIDs.isEmpty)
    model.enqueue(track.id)
    model.setMixer(.crossfader, value: 1, deck: .a)
    _ = model.playback.core.renderOffline(frames: 512)
    model.pressPlay(deck: .a, vinylStop: false)
    await model.playback.flushSourcePreparations()
    for _ in 0..<8 {
        let muted = model.playback.core.renderOffline(frames: 4096)
        #expect(muted.left.allSatisfy { $0 == 0 })
        #expect(muted.right.allSatisfy { $0 == 0 })
        model.refreshPlayback()
    }
    #expect(model.performedRecommendationIDs.isEmpty)

    model.setMixer(.crossfader, value: 0, deck: .a)
    #expect(model.performedRecommendationIDs.isEmpty)
    for _ in 0..<8 {
        _ = model.playback.core.renderOffline(frames: 4096)
        model.refreshPlayback()
    }
    #expect(model.performedRecommendationIDs.contains(track.id))
    #expect(model.queuedIDs.contains(track.id))
    await model.finishForShutdown()

    let reopened = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    #expect(reopened.performedRecommendationIDs.contains(track.id))
    reopened.endPerformance()
    #expect(reopened.performedRecommendationIDs.isEmpty)
    #expect(reopened.queuedIDs.contains(track.id))
    await reopened.finishForShutdown()
}
