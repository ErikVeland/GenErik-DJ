import Foundation
import Testing

@testable import TDJCore

private struct LinkedPlaylistFixture {
    let libraryID = "rk:playlists"
    let folderNativeID = "folder-1"
    let collection: CollectionPlaylists
    let library: LibrarySnapshot
    let state: ExternalLibrarySyncState
    let playlistIdentity: ExternalPlaylistIdentity
    let folderID: UUID

    init() throws {
        var library = LibrarySnapshot()
        var trackLinks: [ExternalLibraryTrackLink] = []
        for id in ["a", "b"] {
            let revision = ExternalLibraryRevision(data: Data(id.utf8))
            let track = try Track(
                title: id, mediaFilename: "\(id).wav",
                analysis: .init(
                    implementation: "fixture", configurationID: "fixture", contentSHA256: revision.digest,
                    sampleRate: 48_000, frameCount: 480_000, channelCount: 2, waveformFramesPerBin: 512, waveform: [],
                    bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [],
                    timbre: []))
            library.tracks.append(track)
            trackLinks.append(
                .init(
                    identity: .init(libraryID: libraryID, nativeID: id), trackID: track.id,
                    contentSHA256: revision.digest, externalLocation: "/Music/\(id).wav",
                    externalMediaRevision: revision))
        }
        self.library = library
        var collection = CollectionPlaylists()
        let parent = try collection.addFolder(named: "Live")
        folderID = try collection.addFolder(named: "Early", parentFolderID: parent)
        try collection.add(trackIDs: [library.tracks[0].id], name: "Existing playlist")
        try collection.add(trackIDs: ["other-source"], name: "Control")
        self.collection = collection
        playlistIdentity = .init(libraryID: libraryID, nativeID: "list-1")
        let common = ExternalLibrarySnapshot(
            kind: .rekordbox, libraryID: libraryID, sourceRevision: "common",
            tracks: trackLinks.map { .init(identity: $0.identity, mediaIdentity: .value($0.trackID), key: .cleared) },
            playlists: [
                .init(
                    identity: playlistIdentity, name: "External list", parentFolderID: .cleared,
                    orderedTrackIDs: .value(["a"]))
            ])
        state = .init(
            kind: .rekordbox, libraryID: libraryID, commonSnapshot: common, localRevision: "local-common",
            externalRevision: "common", trackLinks: trackLinks,
            collectionLinks: .init(
                playlists: [.init(identity: playlistIdentity, localID: collection.playlists[0].id)],
                folders: [.init(nativeID: folderNativeID, localID: folderID)]))
    }

    func external(
        order: ExternalFieldState<[String]>, parent: ExternalFieldState<String> = .cleared,
        revision: String = "export-2", unverifiedTrack: String? = nil
    ) -> ExternalLibrarySnapshot {
        .init(
            kind: state.kind, libraryID: libraryID, sourceRevision: revision,
            tracks: state.commonSnapshot.tracks.map { track in
                .init(
                    identity: track.identity,
                    mediaIdentity: track.identity.nativeID == unverifiedTrack ? .unknown : track.mediaIdentity,
                    key: .value(.init(tonic: 4, mode: .minor)))
            },
            playlists: [
                .init(identity: playlistIdentity, name: "External name", parentFolderID: parent, orderedTrackIDs: order)
            ])
    }
}

@Test func externalLibraryPlaylistSyncStagesLinkedOrderAndFolderAndConfirmsAfterReopen() throws {
    let fixture = try LinkedPlaylistFixture()
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try ExternalLibrarySyncStore(root: root.appendingPathComponent("sync"))
    try store.save(fixture.state)
    let loaded = try store.load(kind: .rekordbox, libraryID: fixture.libraryID)
    let original = try #require(loaded)
    #expect(original == fixture.state && original.collectionLinks == fixture.state.collectionLinks)
    let adapter = try ExternalLibraryLocalPlaylistSync(state: original)
    let external = fixture.external(order: .value(["b", "a", "b"]), parent: .value(fixture.folderNativeID))
    let review = try adapter.compare(with: external, library: fixture.library, collection: fixture.collection)
    let write = try #require(review.writes.first)
    #expect(review.writes.count == 1 && review.conflicts.isEmpty && write.target == .local)
    #expect(write.fields.orderedTrackIDs == .value(["b", "a", "b"]))
    #expect(write.fields.parentFolderID == .value(fixture.folderNativeID) && write.fields.key == .unknown)

    let staged = try adapter.stageReviewed(
        review, external: external, library: fixture.library, collection: fixture.collection)
    #expect(staged.playlists[0].id == fixture.collection.playlists[0].id)
    #expect(staged.playlists[0].name == "Existing playlist" && staged.playlists[1] == fixture.collection.playlists[1])
    #expect(
        staged.playlists[0].trackIDs == [
            fixture.library.tracks[1].id, fixture.library.tracks[0].id, fixture.library.tracks[1].id,
        ])
    #expect(staged.playlists[0].parentFolderID == fixture.folderID)
    let file = root.appendingPathComponent("collection-playlists.json")
    try staged.save(to: file)
    let saved = try CollectionPlaylists.load(from: file)
    #expect(saved == staged)
    let confirmed = try adapter.confirmedCheckpoint(
        for: review, external: external, library: fixture.library, savedCollection: saved)
    #expect(confirmed.commonSnapshot.tracks == original.commonSnapshot.tracks)
    #expect(confirmed.commonSnapshot.playlists.first?.orderedTrackIDs == .value(["b", "a", "b"]))
    #expect(confirmed.commonSnapshot.playlists.first?.parentFolderID == .value(fixture.folderNativeID))
    try store.save(confirmed, replacing: original)
    #expect(try store.load(kind: .rekordbox, libraryID: fixture.libraryID) == confirmed)
    let replay = try ExternalLibraryLocalPlaylistSync(state: confirmed).compare(
        with: external, library: fixture.library, collection: saved)
    #expect(replay.writes.isEmpty && replay.conflicts.isEmpty)
}

@Test func externalLibraryPlaylistSyncKeepsIndependentPlacementPendingAndAppliesAnEmptyOrder() throws {
    let fixture = try LinkedPlaylistFixture()
    let adapter = try ExternalLibraryLocalPlaylistSync(state: fixture.state)
    var local = fixture.collection
    let playlist = local.playlists[0]
    try local.applyReviewedPlaylist(playlist, trackIDs: playlist.trackIDs, parentFolderID: fixture.folderID)
    let external = fixture.external(order: .cleared)
    let review = try adapter.compare(with: external, library: fixture.library, collection: local)
    #expect(review.conflicts.isEmpty && review.writes.map(\.target) == [.local, .external])
    let saved = try adapter.stageReviewed(review, external: external, library: fixture.library, collection: local)
    #expect(saved.playlists[0].trackIDs.isEmpty && saved.playlists[0].parentFolderID == fixture.folderID)
    let confirmed = try adapter.confirmedCheckpoint(
        for: review, external: external, library: fixture.library, savedCollection: saved)
    #expect(confirmed.commonSnapshot.playlists.first?.orderedTrackIDs == .value([]))
    #expect(confirmed.commonSnapshot.playlists.first?.parentFolderID == .cleared)
    let remaining = try ExternalLibraryLocalPlaylistSync(state: confirmed).compare(
        with: external, library: fixture.library, collection: saved)
    #expect(remaining.writes.map(\.target) == [.external] && remaining.conflicts.isEmpty)
}

@Test func externalLibraryPlaylistSyncRejectsUnverifiedMembersMissingFoldersAndStaleEdits() throws {
    let fixture = try LinkedPlaylistFixture()
    let adapter = try ExternalLibraryLocalPlaylistSync(state: fixture.state)
    let unverified = fixture.external(order: .value(["a", "b"]), unverifiedTrack: "b")
    let blocked = try adapter.compare(with: unverified, library: fixture.library, collection: fixture.collection)
    #expect(blocked.writes.isEmpty && blocked.conflicts.map(\.field) == [.orderedTrackIDs])
    #expect(throws: ExternalLibraryLocalPlaylistSyncError.unresolvedConflicts) {
        try adapter.stageReviewed(
            blocked, external: unverified, library: fixture.library, collection: fixture.collection)
    }

    let missing = fixture.external(order: .value(["a", "b"]), parent: .value("unlinked-folder"))
    let unavailable = try adapter.compare(with: missing, library: fixture.library, collection: fixture.collection)
    #expect(throws: ExternalLibraryLocalPlaylistSyncError.unverifiedFolder) {
        try adapter.stageReviewed(
            unavailable, external: missing, library: fixture.library, collection: fixture.collection)
    }
    let external = fixture.external(order: .value(["b", "a"]))
    let reviewed = try adapter.compare(with: external, library: fixture.library, collection: fixture.collection)
    var newer = fixture.collection
    try newer.add(trackIDs: ["unlinked-local"], to: newer.playlists[0].id)
    #expect(throws: ExternalLibraryLocalPlaylistSyncError.staleReview) {
        try adapter.stageReviewed(reviewed, external: external, library: fixture.library, collection: newer)
    }
    #expect(throws: ExternalLibraryLocalPlaylistSyncError.staleReview) {
        try adapter.stageReviewed(
            reviewed, external: fixture.external(order: .value(["b", "a"]), revision: "newer"),
            library: fixture.library, collection: fixture.collection)
    }
    #expect(throws: ExternalLibraryLocalPlaylistSyncError.unverifiedSave) {
        try adapter.confirmedCheckpoint(
            for: reviewed, external: external, library: fixture.library, savedCollection: fixture.collection)
    }

    let existingOrder = fixture.library.tracks.map(\.id)
    var existing = fixture.collection
    try existing.applyReviewedPlaylist(existing.playlists[0], trackIDs: existingOrder, parentFolderID: nil)
    let original = fixture.state.withCommonSnapshot(fixture.external(order: .value(["a", "b"])))
    let existingAdapter = try ExternalLibraryLocalPlaylistSync(state: original)
    let uncertain = fixture.external(order: .value(["b", "a"]), unverifiedTrack: "b")
    let reorder = try existingAdapter.compare(with: uncertain, library: fixture.library, collection: existing)
    #expect(throws: ExternalLibraryLocalPlaylistSyncError.unverifiedMember) {
        try existingAdapter.stageReviewed(reorder, external: uncertain, library: fixture.library, collection: existing)
    }
}

@Test func externalLibraryPlaylistSyncRecordsOnlyTheSelectedConflictAfterReadBack() throws {
    let fixture = try LinkedPlaylistFixture()
    let adapter = try ExternalLibraryLocalPlaylistSync(state: fixture.state)
    let trackID = fixture.library.tracks[0].id
    var local = fixture.collection
    try local.applyReviewedPlaylist(local.playlists[0], trackIDs: [trackID, trackID], parentFolderID: fixture.folderID)
    let vendor = fixture.external(order: .cleared, parent: .value(fixture.folderNativeID))
    let review = try adapter.review(with: vendor, library: fixture.library, collection: local)
    #expect(review.proposal.conflicts.map(\.field) == [.orderedTrackIDs])
    #expect(review.availableConflictChoices == [0])
    let saved = try adapter.stageReviewed(
        review.proposal, external: vendor, library: fixture.library, collection: local, acceptingConflict: 0)
    #expect(saved.playlists[0].trackIDs.isEmpty)
    #expect(saved.playlists[0].parentFolderID == fixture.folderID)
    #expect(saved.playlists[1] == local.playlists[1])
    #expect(throws: ExternalLibraryLocalPlaylistSyncError.unverifiedSave) {
        try adapter.confirmedCheckpoint(
            for: review.proposal, external: vendor, library: fixture.library, savedCollection: local,
            acceptingConflict: 0)
    }
    let confirmed = try adapter.confirmedCheckpoint(
        for: review.proposal, external: vendor, library: fixture.library, savedCollection: saved, acceptingConflict: 0)
    #expect(confirmed.commonSnapshot.playlists.first?.orderedTrackIDs == .value([]))
    #expect(confirmed.commonSnapshot.playlists.first?.parentFolderID == .cleared)
    #expect(confirmed.commonSnapshot.tracks == fixture.state.commonSnapshot.tracks)
}

@Test func externalLibraryPlaylistSyncOffersOnlyVerifiedOrderAndFolderConflictChoices() throws {
    let fixture = try LinkedPlaylistFixture()
    let base = fixture.state.withCommonSnapshot(fixture.external(order: .value(["a"]), parent: .value("old-folder")))
    let adapter = try ExternalLibraryLocalPlaylistSync(state: base)
    var local = fixture.collection
    try local.add(trackIDs: [fixture.library.tracks[1].id], to: local.playlists[0].id)
    let vendor = fixture.external(order: .cleared, parent: .value(fixture.folderNativeID), unverifiedTrack: "b")
    let review = try adapter.review(with: vendor, library: fixture.library, collection: local)
    #expect(review.proposal.conflicts.map(\.field) == [.orderedTrackIDs, .parentFolderID])
    #expect(review.availableConflictChoices == [1])
    #expect(throws: ExternalLibraryLocalPlaylistSyncError.conflictValueUnavailable) {
        try adapter.stageReviewed(
            review.proposal, external: vendor, library: fixture.library, collection: local, acceptingConflict: 0)
    }
    let saved = try adapter.stageReviewed(
        review.proposal, external: vendor, library: fixture.library, collection: local, acceptingConflict: 1)
    #expect(saved.playlists[0].trackIDs == local.playlists[0].trackIDs)
    #expect(saved.playlists[0].parentFolderID == fixture.folderID)
    let confirmed = try adapter.confirmedCheckpoint(
        for: review.proposal, external: vendor, library: fixture.library, savedCollection: saved, acceptingConflict: 1)
    #expect(confirmed.commonSnapshot.playlists.first?.orderedTrackIDs == .value(["a"]))
    #expect(confirmed.commonSnapshot.playlists.first?.parentFolderID == .value(fixture.folderNativeID))

    let unavailable = fixture.external(order: .unknown, parent: .value("unlinked-folder"))
    let blocked = try adapter.review(with: unavailable, library: fixture.library, collection: local)
    #expect(blocked.proposal.conflicts.map(\.field) == [.orderedTrackIDs, .parentFolderID])
    #expect(blocked.availableConflictChoices.isEmpty)
}

@Test func externalLibraryPlaylistSyncStoreRejectsTwoNativeFoldersLinkedToOneLocalFolder() throws {
    let fixture = try LinkedPlaylistFixture()
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try ExternalLibrarySyncStore(root: root)
    try store.save(fixture.state)
    let links = try #require(fixture.state.collectionLinks)
    let invalid = ExternalLibrarySyncState(
        kind: fixture.state.kind, libraryID: fixture.libraryID, commonSnapshot: fixture.state.commonSnapshot,
        localRevision: fixture.state.localRevision, externalRevision: fixture.state.externalRevision,
        trackLinks: fixture.state.trackLinks,
        collectionLinks: .init(
            playlists: links.playlists, folders: links.folders + [.init(nativeID: "other", localID: fixture.folderID)]))
    #expect(throws: ExternalLibrarySyncStoreError.invalidState) { try store.save(invalid, replacing: fixture.state) }
    #expect(try store.load(kind: .rekordbox, libraryID: fixture.libraryID) == fixture.state)
}
