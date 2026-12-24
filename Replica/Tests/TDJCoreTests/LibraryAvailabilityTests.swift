import Foundation
import Testing

@testable import TDJCore

@Test func freshCatalogPurgesMissingAudioAndRetainsPlayableSources() async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let analysis = try AudioAnalyzer.waveformOnly(url: source)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    var tracks = [Track]()
    var items = [MusicLibraryItem]()
    for n in 0..<5 {
        var fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(analysis)) as! [String: Any]
        fields["contentSHA256"] = String(repeating: String(n), count: 64)
        let unique = try JSONDecoder().decode(AudioAnalysis.self, from: JSONSerialization.data(withJSONObject: fields))
        let identity = MusicLibrarySource(platform: .iosMusic, persistentID: "\(n)")
        var track = try Track(title: "Fred again.. / Hannah \(n)", mediaFilename: "\(n).wav", analysis: unique)
        track.musicLibrarySources = [identity]
        tracks.append(track)
        items.append(
            .init(
                source: identity, title: track.title, artist: "Fred again..", assetURL: n == 0 ? source : nil,
                availability: n == 0 ? .available : n == 4 ? .protected : .notDownloaded))
    }
    // One native source, one app copy, one loaded source, and two missing sources.
    try FileManager.default.copyItem(
        at: source, to: store.mediaDirectory.appendingPathComponent(tracks[1].mediaFilename))
    var saved = LibrarySnapshot()
    saved.tracks = tracks
    try store.save(saved)
    let service = try LibraryService(store: store)
    let catalog = MusicLibraryCatalog(items: items, playlists: [])
    let gate = PerformanceWorkGate()
    gate.setProtected(true)
    await #expect(throws: CancellationError.self) {
        try await service.reconcileAvailableAudio(catalog: catalog, protectedTracks: [tracks[2].id], workGate: gate)
    }
    #expect(try store.load(includeWaveforms: false).tracks.count == tracks.count)
    let archiveURL = root.appendingPathComponent("UnavailableTracks")
    #expect(!FileManager.default.fileExists(atPath: archiveURL.path))

    gate.setProtected(false)
    let result = try await service.reconcileAvailableAudio(catalog: catalog, protectedTracks: [tracks[2].id], workGate: gate)
    #expect(Set(result.tracks.map(\.id)) == Set(tracks.prefix(3).map(\.id)))
    #expect(result.track(id: tracks[0].id)?.nativeLibraryOnly == true)
    #expect(result.track(id: tracks[0].id)?.preparation == tracks[0].preparation)
    #expect(result.track(id: tracks[1].id)?.nativeLibraryOnly != true)
    #expect(result.track(id: tracks[2].id)?.nativeLibraryOnly == true)
    let browser = try await LibraryBrowserProjection.build(
        tracks: result.tracks, suggestionIDs: nil, search: "",
        sort: .title, category: .songs, group: nil, playlists: .init(), catalog: catalog)
    #expect(browser.entries.count == 2)
    let archive = try FileManager.default.contentsOfDirectory(
        at: archiveURL, includingPropertiesForKeys: nil)
    #expect(archive.count == 1)
    #expect(try JSONDecoder().decode([Track].self, from: Data(contentsOf: archive[0])).count == 2)
    let unchanged = try await service.reconcileAvailableAudio(catalog: catalog, protectedTracks: [tracks[2].id])
    #expect(unchanged.revision == result.revision)
    let idle = try await service.reconcileAvailableAudio(catalog: catalog)
    #expect(idle.tracks.count == 2)
    #expect(try store.load(includeWaveforms: false).tracks.count == 2)
}

@Test(.timeLimit(.minutes(1))) func reconciliationRetainsARegistrationNewerThanItsCatalog() async throws {
    var base = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { base.deleteLastPathComponent() }
    let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    let analysis = try AudioAnalyzer.waveformOnly(url: source)
    var unavailable = try Track(title: "Unavailable", mediaFilename: "missing.wav", analysis: analysis)
    unavailable.nativeLibraryOnly = true
    unavailable.musicLibrarySources = [.init(platform: .iosMusic, persistentID: "unavailable")]
    var initial = LibrarySnapshot()
    initial.tracks = [unavailable]
    _ = try store.save(initial)
    let service = try LibraryService(store: store)
    let scanned = AsyncStream<Void>.makeStream()
    let release = AsyncStream<Void>.makeStream()
    defer { release.continuation.finish() }
    let worker = Task {
        defer { scanned.continuation.finish() }
        return try await service.reconcileAvailableAudio(
            catalog: .init(items: [], playlists: []), protectedTracks: [], workGate: nil,
            afterScan: {
                scanned.continuation.yield(())
                var pause = release.stream.makeAsyncIterator()
                _ = await pause.next()
            })
    }
    var arrival = scanned.stream.makeAsyncIterator()
    try #require(await arrival.next() != nil)
    let item = MusicLibraryItem(source: .init(platform: .iosMusic, persistentID: "arrived-after-catalog"),
        title: "New selection", artist: "", assetURL: source, availability: .available)
    let opening = try await NativePlaybackOpening.open(url: source, sourceIdentity: item.id)
    let selection = try await service.registerNativeSelection(
        analysis: opening.analysis, metadata: .init(item: item), audioFingerprint: opening.audioFingerprint)
    let selected = try #require(selection.snapshot.track(for: item.source))
    #expect(selection.snapshot.track(id: unavailable.id) != nil)
    release.continuation.finish()

    let saved = try await worker.value
    #expect(saved.track(id: unavailable.id) == nil)
    #expect(saved.track(for: item.source)?.nativeAudioFingerprint == selected.nativeAudioFingerprint)
    #expect(try store.load(includeWaveforms: false) == saved)
    let archive = try FileManager.default.contentsOfDirectory(
        at: root.appendingPathComponent("UnavailableTracks"), includingPropertiesForKeys: nil)
    let file = try #require(archive.first)
    #expect(archive.count == 1)
    #expect(try JSONDecoder().decode([Track].self, from: Data(contentsOf: file)).map(\.id) == [unavailable.id])
    #expect(try FileManager.default.contentsOfDirectory(atPath: root.path)
        .allSatisfy { !$0.hasPrefix(".library-save-") })
}
