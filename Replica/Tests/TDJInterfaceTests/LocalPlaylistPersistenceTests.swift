import Foundation
import Testing
import os

@testable import TDJCore
@testable import TDJInterface

@MainActor private struct PlaylistSyncPersistenceFixture {
    let model: ReplicaModel
    let syncStore: ExternalLibrarySyncStore
    let state: ExternalLibrarySyncState
    let proposal: ExternalLibrarySyncProposal
    let external: ExternalLibrarySnapshot
    let playlistID: UUID
    let trackID: String
    let file: URL

    init(root: URL) throws {
        let workspace = try WorkspaceStore(root: root)
        file = root.appendingPathComponent("collection-playlists.json")
        let audio = ExternalLibraryRevision(data: Data("playlist media".utf8))
        let track = try Track(
            title: "Fixture", mediaFilename: "fixture.wav",
            analysis: .init(
                implementation: "fixture", configurationID: "fixture", contentSHA256: audio.digest,
                sampleRate: 48_000, frameCount: 480_000, channelCount: 2, waveformFramesPerBin: 512, waveform: [],
                bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: []))
        trackID = track.id
        var library = LibrarySnapshot()
        library.tracks = [track]
        try workspace.save(library)
        var collection = CollectionPlaylists()
        try collection.add(trackIDs: [track.id], name: "Opening")
        playlistID = collection.playlists[0].id
        try collection.save(to: file)

        let libraryID = "rk:collection"
        let identity = ExternalPlaylistIdentity(libraryID: libraryID, nativeID: "p1")
        let member = ExternalLibraryTrackSnapshot(
            identity: .init(libraryID: libraryID, nativeID: "101"), mediaIdentity: .value(audio.digest))
        let base = ExternalLibraryPlaylistSnapshot(
            identity: identity, name: "Vendor opening", parentFolderID: .cleared, orderedTrackIDs: .value(["101"]))
        let common = ExternalLibrarySnapshot(
            kind: .rekordbox, libraryID: libraryID, sourceRevision: "baseline", tracks: [member], playlists: [base])
        state = .init(
            kind: .rekordbox, libraryID: libraryID, commonSnapshot: common, localRevision: "local",
            externalRevision: "baseline",
            trackLinks: [
                .init(
                    identity: member.identity, trackID: track.id, contentSHA256: audio.digest,
                    externalLocation: "/music/fixture.wav", externalMediaRevision: audio)
            ],
            collectionLinks: .init(playlists: [.init(identity: identity, localID: playlistID)], folders: []))
        syncStore = try ExternalLibrarySyncStore(root: root.appendingPathComponent("external-library-sync"))
        try syncStore.save(state)
        var changed = base
        changed.orderedTrackIDs = .value(["101", "101"])
        external = .init(
            kind: .rekordbox, libraryID: libraryID, sourceRevision: "changed", tracks: [member], playlists: [changed])
        proposal = try ExternalLibraryLocalPlaylistSync(state: state).compare(
            with: external, library: library, collection: collection)
        model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    }
}

private actor PlaylistSyncReadGate {
    private var entered = false
    private var waiter: CheckedContinuation<Void, Never>?
    private var release: CheckedContinuation<Void, Never>?

    func waitUntilReading() async {
        if entered { return }
        await withCheckedContinuation { waiter = $0 }
    }

    func pause() async {
        entered = true
        waiter?.resume()
        waiter = nil
        await withCheckedContinuation { release = $0 }
    }

    func resume() {
        release?.resume()
        release = nil
    }
}

@Test @MainActor func collectionPlaylistWriterSerialisesBrowserAddsToTheLatestFile() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = try PlaylistSyncPersistenceFixture(root: root)
    try await fixture.model.collectionPlaylists.load()
    let before = fixture.model.collectionPlaylists.version
    async let first: Void = fixture.model.collectionPlaylists.add(trackIDs: ["left"], to: fixture.playlistID)
    async let second: Void = fixture.model.collectionPlaylists.add(trackIDs: ["right"], to: fixture.playlistID)
    _ = try await (first, second)
    let saved = try CollectionPlaylists.load(from: fixture.file)
    #expect(saved == fixture.model.collectionPlaylists.value)
    #expect(saved.playlists.first?.id == fixture.playlistID)
    #expect(saved.playlists.first?.trackIDs.first == fixture.trackID)
    #expect(Set(saved.playlists.first?.trackIDs ?? []) == Set([fixture.trackID, "left", "right"]))
    #expect(fixture.model.collectionPlaylists.version != before)
}

@Test @MainActor func collectionPlaylistWriterPublishesReviewedSyncAfterSavingAndRechecksVendorState() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = try PlaylistSyncPersistenceFixture(root: root)
    let external = fixture.external
    let reads = OSAllocatedUnfairLock(initialState: 0)
    try await fixture.model.applyReviewedLocalPlaylistEdits(
        fixture.proposal, state: fixture.state, in: fixture.syncStore,
        readExternal: { check in
            try check()
            reads.withLock { $0 += 1 }
            return external
        })
    let saved = try CollectionPlaylists.load(from: fixture.file)
    #expect(saved.playlists.first?.trackIDs == [fixture.trackID, fixture.trackID])
    #expect(fixture.model.collectionPlaylists.value == saved)
    let verified = try fixture.syncStore.load(kind: .rekordbox, libraryID: fixture.state.libraryID)
    #expect(verified?.commonSnapshot.playlists.first?.orderedTrackIDs == .value(["101", "101"]))
    #expect(reads.withLock { $0 } == 2)
}

@Test @MainActor func collectionPlaylistWriterCreatesNestedFoldersAndMovesOnlyPlacement() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = try PlaylistSyncPersistenceFixture(root: root)
    let writer = fixture.model.collectionPlaylists
    let initial = try await writer.folderChoices(for: fixture.playlistID)
    #expect(initial.folders.isEmpty)
    #expect(initial.playlist?.name == "Opening")
    #expect(initial.playlist?.parentFolderID == nil)

    try await writer.addFolder(named: "  Sets  ")
    let parent = try #require(writer.value.folders.first?.id)
    try await writer.addFolder(named: "Morning", parentFolderID: parent)
    let choices = try await writer.folderChoices(for: fixture.playlistID)
    #expect(choices.folders.map(\.title) == ["Sets", "Sets / Morning"])
    let destination = try #require(choices.folders.last?.id)
    let reviewed = try #require(choices.playlist)

    let trackID = fixture.trackID
    try await writer.update { collection, _ in
        let playlist = try #require(collection.playlists.first)
        var changed = collection
        try changed.applyReviewedPlaylist(playlist, trackIDs: [trackID, trackID], parentFolderID: nil)
        return changed
    }
    let beforeMove = writer.version
    async let adding: Void = writer.add(trackIDs: ["later-track"], to: fixture.playlistID)
    async let moving: Void = writer.movePlaylist(reviewed, to: destination)
    _ = try await (adding, moving)
    let moved = try CollectionPlaylists.load(from: fixture.file)
    #expect(moved == writer.value)
    #expect(writer.version != beforeMove)
    #expect(moved.playlists.first?.id == fixture.playlistID)
    #expect(moved.playlists.first?.parentFolderID == destination)
    #expect(moved.playlists.first?.trackIDs == [trackID, trackID, "later-track"])
    #expect(try fixture.syncStore.load(kind: .rekordbox, libraryID: fixture.state.libraryID) == fixture.state)

    await #expect(throws: CoreError.staleContext) { try await writer.movePlaylist(reviewed, to: nil) }
    let refreshed = try await writer.folderChoices(for: fixture.playlistID)
    let placed = try #require(refreshed.playlist)
    await #expect(throws: CoreError.invalidWorkspace("Select an existing playlist folder.")) {
        try await writer.movePlaylist(placed, to: UUID())
    }
    #expect(try CollectionPlaylists.load(from: fixture.file) == moved)

    try await writer.movePlaylist(placed, to: nil)
    let reopened = try await LibraryCollectionPlaylists(root: root).folderChoices(for: fixture.playlistID)
    #expect(reopened.folders.map(\.id) == choices.folders.map(\.id))
    #expect(reopened.playlist?.parentFolderID == nil)
    #expect(writer.value.playlists.first?.trackIDs == moved.playlists.first?.trackIDs)
}

@Test @MainActor func collectionPlaylistWriterKeepsABrowserEditThatArrivesDuringSyncReview() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = try PlaylistSyncPersistenceFixture(root: root)
    let external = fixture.external
    let gate = PlaylistSyncReadGate()
    let sync = Task {
        try await fixture.model.applyReviewedLocalPlaylistEdits(
            fixture.proposal, state: fixture.state, in: fixture.syncStore,
            readExternal: { _ in
                await gate.pause()
                return external
            })
    }
    await gate.waitUntilReading()
    try await fixture.model.collectionPlaylists.add(trackIDs: ["late edit"], to: fixture.playlistID)
    await gate.resume()
    await #expect(throws: ExternalLibraryLocalPlaylistSyncError.staleReview) { try await sync.value }
    let saved = try CollectionPlaylists.load(from: fixture.file)
    #expect(saved.playlists.first?.trackIDs == [fixture.trackID, "late edit"])
    #expect(saved == fixture.model.collectionPlaylists.value)
    #expect(try fixture.syncStore.load(kind: .rekordbox, libraryID: fixture.state.libraryID) == fixture.state)
}

@Test @MainActor func collectionPlaylistWriterKeepsTheCheckpointWhenVendorReadBackChanges() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = try PlaylistSyncPersistenceFixture(root: root)
    let external = fixture.external
    let newer = ExternalLibrarySnapshot(
        kind: external.kind, libraryID: external.libraryID, sourceRevision: "another-vendor-edit",
        tracks: external.tracks, playlists: external.playlists)
    let reads = OSAllocatedUnfairLock(initialState: 0)
    await #expect(throws: ExternalLibraryLocalPlaylistSyncError.staleReview) {
        try await fixture.model.applyReviewedLocalPlaylistEdits(
            fixture.proposal, state: fixture.state, in: fixture.syncStore,
            readExternal: { _ in
                reads.withLock { count in
                    count += 1
                    return count == 1 ? external : newer
                }
            })
    }
    let saved = try CollectionPlaylists.load(from: fixture.file)
    #expect(saved.playlists.first?.trackIDs == [fixture.trackID, fixture.trackID])
    #expect(fixture.model.collectionPlaylists.value == saved)
    #expect(try fixture.syncStore.load(kind: .rekordbox, libraryID: fixture.state.libraryID) == fixture.state)
}

@Test @MainActor func collectionPlaylistWriterDefersSyncDuringProtectedPlayback() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = try PlaylistSyncPersistenceFixture(root: root)
    let external = fixture.external
    let reads = OSAllocatedUnfairLock(initialState: 0)
    fixture.model.playback.core.performanceWorkGate.setProtected(true)
    await #expect(throws: WaveformWorkPaused.self) {
        try await fixture.model.applyReviewedLocalPlaylistEdits(
            fixture.proposal, state: fixture.state, in: fixture.syncStore,
            readExternal: { _ in
                reads.withLock { $0 += 1 }
                return external
            })
    }
    #expect(reads.withLock { $0 } == 0)
    #expect(try CollectionPlaylists.load(from: fixture.file).playlists.first?.trackIDs == [fixture.trackID])
}
