import Foundation
import Testing

@testable import TDJCore

private let syncTrackIdentity = ExternalTrackIdentity(libraryID: "rekordbox:main", nativeID: "track-42")
private let syncPlaylistIdentity = ExternalPlaylistIdentity(libraryID: "rekordbox:main", nativeID: "playlist-7")
private let syncBaseKey = MusicalKey(tonic: 0, mode: .major)
private let syncLocalKey = MusicalKey(tonic: 2, mode: .minor)
private let syncExternalKey = MusicalKey(tonic: 4, mode: .minor)
private let syncBaseGrid = ExternalLibraryBeatGrid(fixed: try! BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000))
private let syncExternalGrid = ExternalLibraryBeatGrid(fixed: try! BeatGrid(bpm: 123, anchorFrame: 20, sampleRate: 48_000))

private func syncTrack(
    identity: ExternalTrackIdentity = syncTrackIdentity,
    mediaIdentity: ExternalFieldState<String> = .value("sha256:media-42"),
    key: ExternalFieldState<MusicalKey> = .unknown,
    beatGrid: ExternalFieldState<ExternalLibraryBeatGrid> = .unknown,
    cues: ExternalFieldState<[Int: PerformanceCue]> = .unknown,
    memoryMarks: ExternalFieldState<[PerformanceCue]> = .unknown
) -> ExternalLibraryTrackSnapshot {
    .init(
        identity: identity, mediaIdentity: mediaIdentity, key: key, beatGrid: beatGrid, cues: cues,
        memoryMarks: memoryMarks)
}

@Test func externalSyncMergesHotCueAndUnslottedLoopEditsIndependently() throws {
    let hot = PerformanceCue(frame: 48_000, kind: .cue)
    let loop = PerformanceCue(frame: 96_000, loopEnd: 144_000, kind: .loop)
    let moved = PerformanceCue(frame: 50_000, kind: .cue)
    let base = syncSnapshot(revision: "base", tracks: [syncTrack(cues: .value([0: hot]), memoryMarks: .value([loop]))])
    let local = syncSnapshot(
        revision: "local", tracks: [syncTrack(cues: .value([0: moved]), memoryMarks: .value([loop]))])
    let external = syncSnapshot(
        revision: "external", tracks: [syncTrack(cues: .value([0: hot]), memoryMarks: .cleared)])
    let proposal = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)
    #expect(proposal.conflicts.isEmpty)
    #expect(proposal.writes.count == 2)
    #expect(proposal.writes.first { $0.target == .local }?.fields.memoryMarks == .cleared)
    #expect(proposal.writes.first { $0.target == .external }?.fields.cues == .value([0: moved]))
    #expect(proposal.writes.first { $0.target == .external }?.fields.memoryMarks == .unknown)

    let unobserved = syncSnapshot(revision: "unknown", tracks: [syncTrack(cues: .value([0: hot]))])
    let refused = try ExternalLibrarySyncMerger.propose(base: base, local: external, external: unobserved)
    #expect(refused.writes.isEmpty)
    #expect(refused.conflicts.map(\.field) == [.memoryMarks])
}

private func syncSnapshot(
    revision: String,
    tracks: [ExternalLibraryTrackSnapshot],
    playlists: [ExternalLibraryPlaylistSnapshot] = []
) -> ExternalLibrarySnapshot {
    .init(kind: .rekordbox, libraryID: "rekordbox:main", sourceRevision: revision, tracks: tracks, playlists: playlists)
}

@Test func externalSyncMergesIndependentTrackEditsToBothTargets() throws {
    let base = syncSnapshot(
        revision: "base", tracks: [syncTrack(key: .value(syncBaseKey), beatGrid: .value(syncBaseGrid))])
    let local = syncSnapshot(
        revision: "local-2", tracks: [syncTrack(key: .value(syncLocalKey), beatGrid: .value(syncBaseGrid))])
    let external = syncSnapshot(
        revision: "external-2", tracks: [syncTrack(key: .value(syncBaseKey), beatGrid: .value(syncExternalGrid))])

    let proposal = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)
    let localWrite = try #require(proposal.writes.first { $0.target == .local })
    let externalWrite = try #require(proposal.writes.first { $0.target == .external })

    #expect(localWrite.itemIdentity == .track(syncTrackIdentity))
    #expect(localWrite.fields.beatGrid == .value(syncExternalGrid))
    #expect(externalWrite.itemIdentity == .track(syncTrackIdentity))
    #expect(externalWrite.fields.key == .value(syncLocalKey))
    #expect(proposal.conflicts.isEmpty)
}

@Test func externalSyncReportsConcurrentEditsWithoutWritingTheConflictingField() throws {
    let base = syncSnapshot(revision: "base", tracks: [syncTrack(key: .value(syncBaseKey))])
    let local = syncSnapshot(revision: "local-2", tracks: [syncTrack(key: .value(syncLocalKey))])
    let external = syncSnapshot(revision: "external-2", tracks: [syncTrack(key: .value(syncExternalKey))])

    let proposal = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)

    #expect(proposal.conflicts.count == 1)
    #expect(proposal.conflicts[0].itemIdentity == .track(syncTrackIdentity))
    #expect(proposal.conflicts[0].field == .key)
    #expect(proposal.writes.isEmpty)
}

@Test func externalSyncConflictChoiceDistinguishesKnownClearsAndUnknownValues() throws {
    let original = PerformanceCue(frame: 12_000, kind: .cue)
    let other = PerformanceCue(frame: 24_000, kind: .cue)
    let base = syncSnapshot(revision: "base", tracks: [syncTrack(memoryMarks: .value([original]))])
    let local = syncSnapshot(revision: "local", tracks: [syncTrack(memoryMarks: .value([other]))])
    let external = syncSnapshot(revision: "vendor", tracks: [syncTrack(memoryMarks: .cleared)])
    let compared = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)
    let resolved = try #require(compared.acceptingExternalConflict(at: 0))
    #expect(resolved.localRevision == "local" && resolved.externalRevision == "vendor")
    #expect(resolved.conflicts.isEmpty && resolved.writes.map(\.target) == [.local])
    #expect(resolved.writes.first?.fields.memoryMarks == .cleared)
    #expect(compared.acceptingExternalConflict(at: -1) == nil)

    let unknown = syncSnapshot(revision: "unknown", tracks: [syncTrack(memoryMarks: .unknown)])
    let missing = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: unknown)
    #expect(missing.conflicts.map(\.field) == [.memoryMarks])
    #expect(missing.acceptingExternalConflict(at: 0) == nil)
}

@Test func externalSyncTreatsAdaptiveGridAndItsFixedReplacementAsOneField() throws {
    let adaptive = try ExternalLibraryBeatGrid(
        adaptive: .init(
            anchors: [.init(beat: 0, frame: 2_000), .init(beat: 4, frame: 98_000), .init(beat: 8, frame: 188_000)],
            sampleRate: 48_000))
    let base = syncSnapshot(revision: "base", tracks: [syncTrack(beatGrid: .value(syncBaseGrid))])
    let local = syncSnapshot(revision: "local", tracks: [syncTrack(beatGrid: .value(syncBaseGrid))])
    let external = syncSnapshot(revision: "external", tracks: [syncTrack(beatGrid: .value(adaptive))])

    let transfer = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)
    let write = try #require(transfer.writes.first)
    #expect(transfer.conflicts.isEmpty)
    #expect(transfer.writes.count == 1 && write.target == .local)
    #expect(write.fields.beatGrid == .value(adaptive))

    let changedLocal = syncSnapshot(revision: "local-edit", tracks: [syncTrack(beatGrid: .value(syncExternalGrid))])
    let conflict = try ExternalLibrarySyncMerger.propose(base: base, local: changedLocal, external: external)
    #expect(conflict.writes.isEmpty)
    #expect(conflict.conflicts.map(\.field) == [.beatGrid])
    #expect(conflict.conflicts.first?.external == .beatGrid(.value(adaptive)))
}

@Test func externalSyncTransfersExplicitClearAndLeavesUnknownFieldUnchanged() throws {
    let savedCue = PerformanceCue(frame: 12_000, kind: .cue)
    let savedCues: [Int: PerformanceCue] = [1: savedCue]
    let base = syncSnapshot(
        revision: "base", tracks: [syncTrack(key: .value(syncBaseKey), cues: .value(savedCues))])
    let local = syncSnapshot(
        revision: "local-2", tracks: [syncTrack(key: .unknown, cues: .cleared)])
    let external = syncSnapshot(
        revision: "external-2", tracks: [syncTrack(key: .value(syncBaseKey), cues: .value(savedCues))])

    let proposal = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)
    let externalWrite = try #require(proposal.writes.first { $0.target == .external })

    #expect(externalWrite.fields.cues == .cleared)
    #expect(externalWrite.fields.key == .unknown)
    #expect(proposal.writes.count == 1)
}

private func cueProposal(
    base: ExternalFieldState<[Int: PerformanceCue]>,
    local: ExternalFieldState<[Int: PerformanceCue]>,
    external: ExternalFieldState<[Int: PerformanceCue]>
) throws -> ExternalLibrarySyncProposal {
    try ExternalLibrarySyncMerger.propose(
        base: syncSnapshot(revision: "base", tracks: [syncTrack(cues: base)]),
        local: syncSnapshot(revision: "local-2", tracks: [syncTrack(cues: local)]),
        external: syncSnapshot(revision: "external-2", tracks: [syncTrack(cues: external)]))
}

@Test func externalSyncMergesIndependentHotCueAndSavedLoopChanges() throws {
    let cue = PerformanceCue(frame: 12_000, kind: .cue)
    let loop = PerformanceCue(frame: 24_000, loopEnd: 48_000, kind: .loop)
    let grid = PerformanceCue(frame: 0, kind: .grid)
    let movedCue = PerformanceCue(frame: 13_000, kind: .cue, sectionName: "First break", sectionColour: 0x445566)
    let resizedLoop = PerformanceCue(frame: 24_000, loopEnd: 60_000, kind: .loop, sectionName: "Saved loop")
    let expected: ExternalFieldState<[Int: PerformanceCue]> = .value([1: movedCue, 2: resizedLoop, 3: grid])

    let proposal = try cueProposal(
        base: .value([1: cue, 2: loop, 3: grid]),
        local: .value([1: movedCue, 2: loop, 3: grid]),
        external: .value([1: cue, 2: resizedLoop, 3: grid]))

    #expect(proposal.conflicts.isEmpty)
    #expect(proposal.writes.map(\.target) == [.local, .external])
    #expect(proposal.writes.map(\.expectedRevision) == ["local-2", "external-2"])
    #expect(proposal.writes.map { $0.fields.cues } == [expected, expected])
    let replay = try cueProposal(base: expected, local: expected, external: expected)
    #expect(replay.writes.isEmpty)
    #expect(replay.conflicts.isEmpty)
}

@Test func externalSyncMergesDeliberateRemovalsFromDifferentCueSlots() throws {
    let cue = PerformanceCue(frame: 12_000, kind: .cue)
    let loop = PerformanceCue(frame: 24_000, loopEnd: 48_000, kind: .loop)

    let proposal = try cueProposal(base: .value([1: cue, 2: loop]), local: .value([2: loop]),
                                   external: .value([1: cue]))

    #expect(proposal.conflicts.isEmpty)
    #expect(proposal.writes.map { $0.fields.cues } == [.value([:]), .value([:])])
}

@Test func externalSyncMergesIndependentCueAdditionsAfterAConfirmedClear() throws {
    let cue = PerformanceCue(frame: 12_000, kind: .cue)
    let loop = PerformanceCue(frame: 24_000, loopEnd: 48_000, kind: .loop)

    let proposal = try cueProposal(base: .cleared, local: .value([1: cue]), external: .value([2: loop]))

    #expect(proposal.conflicts.isEmpty)
    #expect(proposal.writes.map { $0.fields.cues } == [.value([1: cue, 2: loop]), .value([1: cue, 2: loop])])
}

@Test func externalSyncReportsRemovalAndEditOnTheSameCueSlotAsAConflict() throws {
    let cue = PerformanceCue(frame: 12_000, kind: .cue)
    let editedCue = PerformanceCue(frame: 13_000, kind: .cue)
    let loop = PerformanceCue(frame: 24_000, loopEnd: 48_000, kind: .loop)

    let proposal = try cueProposal(base: .value([1: cue]), local: .value([1: editedCue]), external: .value([2: loop]))

    #expect(proposal.writes.isEmpty)
    let conflict = try #require(proposal.conflicts.first)
    #expect(conflict.field == .cues)
    #expect(conflict.local == .cues(.value([1: editedCue])))
    #expect(conflict.external == .cues(.value([2: loop])))
}

@Test(arguments: [false, true])
func externalSyncPreservesUnknownAndWholeCollectionClearsDuringACueEdit(wholeClear: Bool) throws {
    let cue = PerformanceCue(frame: 12_000, kind: .cue)
    let loop = PerformanceCue(frame: 24_000, loopEnd: 48_000, kind: .loop)
    let external: ExternalFieldState<[Int: PerformanceCue]> = wholeClear ? .cleared : .unknown
    let proposal = try cueProposal(base: .value([1: cue]), local: .value([1: cue, 2: loop]), external: external)

    #expect(proposal.writes.isEmpty)
    let conflict = try #require(proposal.conflicts.first)
    #expect(conflict.field == .cues)
    #expect(conflict.external == .cues(external))
}

@Test func externalSyncReportsChangedFieldWhenTheOtherSideIsUnknown() throws {
    let base = syncSnapshot(revision: "base", tracks: [syncTrack(key: .value(syncBaseKey))])
    let local = syncSnapshot(revision: "local-2", tracks: [syncTrack(key: .value(syncLocalKey))])
    let external = syncSnapshot(revision: "external-2", tracks: [syncTrack(key: .unknown)])

    let proposal = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)

    #expect(proposal.writes.isEmpty)
    #expect(proposal.conflicts.count == 1)
    #expect(proposal.conflicts[0].field == .key)
    #expect(proposal.conflicts[0].external == .key(.unknown))
}

@Test func externalSyncRejectsDuplicateTrackIdentities() {
    let duplicate = syncTrack(key: .value(syncBaseKey))
    let base = syncSnapshot(revision: "base", tracks: [duplicate])
    let local = syncSnapshot(revision: "local-2", tracks: [duplicate, duplicate])
    let external = syncSnapshot(revision: "external-2", tracks: [duplicate])

    #expect(throws: ExternalLibrarySyncError.self) {
        try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)
    }
}

@Test func externalSyncBlocksWritesUntilMediaIdentityHasACommonBaseline() throws {
    let base = syncSnapshot(
        revision: "base", tracks: [syncTrack(mediaIdentity: .unknown, key: .value(syncBaseKey))])
    let local = syncSnapshot(
        revision: "local-2", tracks: [syncTrack(mediaIdentity: .value("sha256:media-42"), key: .value(syncLocalKey))])
    let external = syncSnapshot(
        revision: "external-2",
        tracks: [syncTrack(mediaIdentity: .value("sha256:media-42"), key: .value(syncBaseKey))])

    let proposal = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)

    #expect(proposal.writes.isEmpty)
    #expect(proposal.conflicts.count == 1)
    #expect(proposal.conflicts[0].field == .mediaIdentity)
}

@Test func externalSyncDoesNotWriteAnUnchangedReplay() throws {
    let snapshot = syncSnapshot(
        revision: "revision-1", tracks: [syncTrack(key: .value(syncBaseKey), beatGrid: .value(syncBaseGrid))])

    let proposal = try ExternalLibrarySyncMerger.propose(base: snapshot, local: snapshot, external: snapshot)

    #expect(proposal.writes.isEmpty)
    #expect(proposal.conflicts.isEmpty)
}

@Test func externalSyncMergesPlaylistOrderAndFolderEditsIndependently() throws {
    let basePlaylist = ExternalLibraryPlaylistSnapshot(
        identity: syncPlaylistIdentity, name: "Warm up", parentFolderID: .value("folder-a"),
        orderedTrackIDs: .value(["track-42", "track-43"]))
    let localPlaylist = ExternalLibraryPlaylistSnapshot(
        identity: syncPlaylistIdentity, name: "Warm up", parentFolderID: .value("folder-a"),
        orderedTrackIDs: .value(["track-43", "track-42"]))
    let externalPlaylist = ExternalLibraryPlaylistSnapshot(
        identity: syncPlaylistIdentity, name: "Warm up", parentFolderID: .value("folder-b"),
        orderedTrackIDs: .value(["track-42", "track-43"]))
    let base = syncSnapshot(revision: "base", tracks: [], playlists: [basePlaylist])
    let local = syncSnapshot(revision: "local-2", tracks: [], playlists: [localPlaylist])
    let external = syncSnapshot(revision: "external-2", tracks: [], playlists: [externalPlaylist])

    let proposal = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)
    let localWrite = try #require(proposal.writes.first { $0.target == .local })
    let externalWrite = try #require(proposal.writes.first { $0.target == .external })

    #expect(localWrite.itemIdentity == .playlist(syncPlaylistIdentity))
    #expect(localWrite.fields.parentFolderID == .value("folder-b"))
    #expect(externalWrite.itemIdentity == .playlist(syncPlaylistIdentity))
    #expect(externalWrite.fields.orderedTrackIDs == .value(["track-43", "track-42"]))
}

@Test(arguments: [false, true])
func externalSyncRejectsNewPlaylistMembersWithoutACommonTrackLink(targetHasTrack: Bool) throws {
    let existing = syncTrack()
    let new = syncTrack(
        identity: .init(libraryID: syncTrackIdentity.libraryID, nativeID: "track-43"),
        mediaIdentity: .value("sha256:media-43"))
    let original = ExternalLibraryPlaylistSnapshot(
        identity: syncPlaylistIdentity, name: "Warm up", orderedTrackIDs: .value(["track-42"]))
    var changed = original
    changed.orderedTrackIDs = .value(["track-42", "track-43"])
    let base = syncSnapshot(revision: "base", tracks: [existing], playlists: [original])
    let local = syncSnapshot(revision: "local-2", tracks: [existing, new], playlists: [changed])
    let external = syncSnapshot(
        revision: "external-2", tracks: targetHasTrack ? [existing, new] : [existing], playlists: [original])

    let proposal = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)

    #expect(proposal.writes.isEmpty)
    let conflict = try #require(proposal.conflicts.first)
    #expect(conflict.itemIdentity == .playlist(syncPlaylistIdentity))
    #expect(conflict.field == .orderedTrackIDs)
    #expect(conflict.local == .orderedTrackIDs(changed.orderedTrackIDs))
}

@Test func externalSyncAddsAnAlreadyLinkedTrackAndPreservesRepeatedMembers() throws {
    let tracks = [
        syncTrack(),
        syncTrack(
            identity: .init(libraryID: syncTrackIdentity.libraryID, nativeID: "track-43"),
            mediaIdentity: .value("sha256:media-43")),
    ]
    let original = ExternalLibraryPlaylistSnapshot(
        identity: syncPlaylistIdentity, name: "Warm up", orderedTrackIDs: .value(["track-42", "track-42"]))
    var changed = original
    changed.orderedTrackIDs = .value(["track-42", "track-43", "track-42"])
    let base = syncSnapshot(revision: "base", tracks: tracks, playlists: [original])
    let local = syncSnapshot(revision: "local-2", tracks: tracks, playlists: [original])
    let external = syncSnapshot(revision: "external-2", tracks: tracks, playlists: [changed])

    let proposal = try ExternalLibrarySyncMerger.propose(base: base, local: local, external: external)

    #expect(proposal.conflicts.isEmpty)
    let write = try #require(proposal.writes.first)
    #expect(write.target == .local)
    #expect(write.fields.orderedTrackIDs == changed.orderedTrackIDs)
}
