import Foundation
import os
import Testing

@testable import TDJCore

private struct ExternalGridFixture {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let libraryID: String
    let library: LibrarySnapshot
    let state: ExternalLibrarySyncState
    let vendor: ExternalLibrarySnapshot

    init(lockSecond: Bool = false) throws {
        let libraryID = "rk:reviewed-grid"
        self.libraryID = libraryID
        let original = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
        let key = MusicalKey(tonic: 3, mode: .minor)
        var library = LibrarySnapshot()
        for name in ["a", "b", "c"] {
            let analysis = AudioAnalysis(
                implementation: "fixture", configurationID: "fixture",
                contentSHA256: String(repeating: name, count: 64),
                sampleRate: 48_000, frameCount: 480_000, channelCount: 2, waveformFramesPerBin: 512, waveform: [],
                bpm: nil,
                beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: [])
            var track = try Track(title: name, mediaFilename: "\(name).wav", analysis: analysis)
            track.preparation = .init(grid: original, correctedKey: key, gridIsManual: true)
            track.preparation.gridLocked = name == "b" && lockSecond
            library.tracks.append(track)
        }
        self.library = library
        let tracks = Array(library.tracks.prefix(2))
        let identities = ["101", "202"].map { ExternalTrackIdentity(libraryID: libraryID, nativeID: $0) }
        let common = ExternalLibrarySnapshot(
            kind: .rekordbox, libraryID: libraryID, sourceRevision: "common",
            tracks: zip(identities, tracks).map {
                .init(
                    identity: $0, mediaIdentity: .value($1.id), key: .value(key),
                    beatGrid: .value(.init(fixed: original)))
            }, playlists: [])
        state = .init(
            kind: common.kind, libraryID: libraryID, commonSnapshot: common, localRevision: "l1",
            externalRevision: common.sourceRevision,
            trackLinks: zip(identities, tracks).map {
                .init(
                    identity: $0, trackID: $1.id, contentSHA256: $1.id, externalLocation: "/Music/\($1.mediaFilename)",
                    externalMediaRevision: .init(data: Data($1.id.utf8)))
            })
        let xml = """
            <DJ_PLAYLISTS Version="1.0.0">
              <COLLECTION Entries="2">
                <TRACK TrackID="101" Location="file:///Music/a.wav">
                  <TEMPO Inizio="0.125" Bpm="120" Metro="4/4" Battito="2"/>
                  <TEMPO Inizio="4.125" Bpm="125" Metro="4/4" Battito="2"/>
                </TRACK>
                <TRACK TrackID="202" Location="file:///Music/b.wav">
                  <TEMPO Inizio="0.250" Bpm="110" Metro="4/4" Battito="4"/>
                </TRACK>
              </COLLECTION>
              <PLAYLISTS><NODE Type="0" Name="ROOT" Count="0"/></PLAYLISTS>
            </DJ_PLAYLISTS>
            """
        let reader = try RekordboxXMLReader(state: state, library: library, keyNotation: nil) { location in
            let name = location == "/Music/a.wav" ? "a" : "b"
            return .init(data: Data(String(repeating: name, count: 64).utf8))
        }
        vendor = try reader.read(Data(xml.utf8))
    }

    func store() throws -> WorkspaceStore {
        let store = try WorkspaceStore(root: root)
        try store.save(library)
        return store
    }

    func external(_ tracks: [ExternalLibraryTrackSnapshot]) -> ExternalLibrarySnapshot {
        .init(
            kind: vendor.kind, libraryID: libraryID, sourceRevision: vendor.sourceRevision, tracks: tracks,
            playlists: [])
    }
}

@Test func externalLibraryPersistsReviewedFixedAndAdaptiveGridsInOneBatch() async throws {
    let fixture = try ExternalGridFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let store = try fixture.store()
    let service = try LibraryService(store: store)
    let adapter = try ExternalLibraryLocalPreparationSync(state: fixture.state)
    let review = try adapter.compare(with: fixture.vendor, library: fixture.library)
    #expect(review.conflicts.isEmpty)
    #expect(review.writes.map(\.target) == [.local, .local])
    var keyChange = fixture.library.tracks[0].preparation
    keyChange.correctedKey = .init(tonic: 6, mode: .major)
    let current = try await service.updatePreparation(trackID: fixture.library.tracks[0].id, preparation: keyChange)
    let saved = try await service.applyReviewedExternalPreparation(review, using: adapter)
    let reopened = try store.load(includeWaveforms: false)
    #expect(saved.revision == current.revision + 1)
    #expect(reopened.tracks[0].preparation.gridMode == .adaptive)
    #expect(reopened.tracks[0].adaptiveMap?.anchors.map(\.frame).prefix(2) == [6_000, 198_000])
    #expect(reopened.tracks[0].adaptiveMap?.downbeatOffset == 3)
    #expect(reopened.tracks[0].preparation.correctedKey == keyChange.correctedKey)
    #expect(reopened.tracks[1].preparation.gridMode == .fixed)
    #expect(reopened.tracks[1].grid?.anchorFrame == 12_000)
    #expect(reopened.tracks[1].grid?.downbeatOffset == 1)
    #expect(reopened.tracks[2] == fixture.library.tracks[2])
    #expect(try adapter.capture(library: reopened).tracks.map(\.beatGrid) == fixture.vendor.tracks.map(\.beatGrid))
    #expect(try adapter.compare(with: fixture.vendor, library: reopened).writes.isEmpty)
}

@Test func externalLibraryPreservesAnExplicitGridClearAndKeptUnknownGrid() async throws {
    let fixture = try ExternalGridFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let store = try fixture.store()
    let service = try LibraryService(store: store)
    let adapter = try ExternalLibraryLocalPreparationSync(state: fixture.state)
    var reports = fixture.vendor.tracks
    reports[0].beatGrid = .cleared
    reports[1].beatGrid = .unknown
    let review = try adapter.compare(with: fixture.external(reports), library: fixture.library)
    #expect(review.writes.count == 1 && review.conflicts.isEmpty)
    _ = try await service.applyReviewedExternalPreparation(review, using: adapter)
    let reopened = try store.load(includeWaveforms: false)
    #expect(reopened.tracks[0].timing == nil)
    #expect(try adapter.capture(library: reopened).tracks[0].beatGrid == .cleared)
    #expect(reopened.tracks[1].preparation == fixture.library.tracks[1].preparation)
}

@Test func externalLibraryReviewedSaveRetainsAConcurrentMusicRegistration() async throws {
    let fixture = try ExternalGridFixture()
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let store = try fixture.store()
    let service = try LibraryService(store: store)
    let adapter = try ExternalLibraryLocalPreparationSync(state: fixture.state)
    let review = try adapter.compare(with: fixture.vendor, library: fixture.library)
    let entered = AsyncStream<Void>.makeStream()
    let release = DispatchSemaphore(value: 0)
    let checks = OSAllocatedUnfairLock(initialState: 0)
    let applying = Task {
        defer { entered.continuation.finish() }
        return try await service.applyReviewedExternalPreparation(review, using: adapter, checkWorkAllowed: {
            let count = checks.withLock { count in
                count += 1
                return count
            }
            if count == 2 {
                entered.continuation.yield(())
                guard release.wait(timeout: .now() + 5) == .success else { throw CancellationError() }
            }
        })
    }
    var marker = entered.stream.makeAsyncIterator()
    try #require(await marker.next() != nil)
    let other = fixture.library.tracks[2]
    let item = MusicLibraryItem(
        source: .init(platform: .iosMusic, persistentID: "reviewed-save-peer"),
        title: other.title, artist: other.artist, assetURL: nil, availability: .available)
    let registered = try await service.registerNativeSelection(
        analysis: other.analysis, metadata: .init(item: item), audioFingerprint: other.id)
    release.signal()
    let saved = try await applying.value
    let reopened = try store.load(includeWaveforms: false)
    #expect(registered.snapshot.tracks[0].preparation == fixture.library.tracks[0].preparation)
    #expect(reopened == saved)
    #expect(reopened.revision == registered.snapshot.revision + 1)
    #expect(reopened.track(for: item.source) == registered.snapshot.track(for: item.source))
    #expect(reopened.track(for: item.source)?.nativeAudioFingerprint == other.id)
    #expect(try adapter.capture(library: reopened).tracks.map(\.beatGrid) == fixture.vendor.tracks.map(\.beatGrid))
}

enum ExternalGridProtection: CaseIterable { case locked, changed, busy, invalidClock, protectedTrack }

@Test(arguments: ExternalGridProtection.allCases)
func externalLibraryRejectsTheWholeReviewedGridBatchWhenAChangeIsUnsafe(protection: ExternalGridProtection) async throws
{
    let fixture = try ExternalGridFixture(lockSecond: protection == .locked)
    defer { try? FileManager.default.removeItem(at: fixture.root) }
    let store = try fixture.store()
    let service = try LibraryService(store: store)
    let adapter = try ExternalLibraryLocalPreparationSync(state: fixture.state)
    var reports = fixture.vendor.tracks
    if protection == .invalidClock {
        reports[1].beatGrid = .value(.init(fixed: try BeatGrid(bpm: 110, anchorFrame: 500, sampleRate: 44_100)))
    }
    let review = try adapter.compare(with: fixture.external(reports), library: fixture.library)
    let second = fixture.library.tracks[1]
    if protection == .changed {
        var newer = second.preparation
        newer.grid = try BeatGrid(bpm: 143, anchorFrame: 12, sampleRate: 48_000)
        _ = try await service.updatePreparation(trackID: second.id, preparation: newer)
    }
    let before = try Data(contentsOf: store.libraryURL)
    do {
        _ = try await service.applyReviewedExternalPreparation(
            review, using: adapter, protectedTracks: protection == .protectedTrack ? [second.id] : [],
            checkWorkAllowed: { if protection == .busy { throw CancellationError() } })
        Issue.record("The grid batch should have stopped before saving.")
    } catch let error as ExternalLibraryLocalPreparationSyncError {
        switch protection {
        case .locked, .protectedTrack: #expect(error == .protectedGrid)
        case .changed: #expect(error == .staleRevision)
        case .invalidClock: #expect(error == .invalidGrid)
        case .busy: Issue.record("The busy gate should have cancelled the update.")
        }
    } catch is CancellationError {
        #expect(protection == .busy)
    }
    #expect(try Data(contentsOf: store.libraryURL) == before)
    let active = await service.snapshot()
    #expect(active.tracks[0].preparation == fixture.library.tracks[0].preparation)
}
