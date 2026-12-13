import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

private enum TransactionTestFailure: Error, Equatable { case readBack, write, recovery }

private final class FakeExternalLibraryFiles: ExternalLibraryFileAccess, @unchecked Sendable {
    private let lock = NSLock()
    private var bytes: Data
    var failReadBack = false
    var failCommitAfterWrite = false
    var failRecovery = false
    var pauseAfterCommit = false
    var changeBeforeCommit: Data?
    var changeBeforeRestore: Data?
    private var replaces = 0
    private var paused = false

    init(bytes: Data) { self.bytes = bytes }
    var currentBytes: Data { lock.withLock { bytes } }
    var replacementCount: Int { lock.withLock { replaces } }

    func checkWorkAllowed() throws {
        if lock.withLock({ paused }) { throw WaveformWorkPaused() }
    }

    func resumeWork() { lock.withLock { paused = false } }

    func read(at url: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws -> Data {
        try ExternalLibraryFileWorkDeferred.check(checkWorkAllowed)
        return try lock.withLock {
            if failReadBack && replaces > 0 {
                failReadBack = false
                throw TransactionTestFailure.readBack
            }
            return bytes
        }
    }

    func replace(
        _ data: Data, at url: URL, expectedRevision: ExternalLibraryRevision,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws {
        try ExternalLibraryFileWorkDeferred.check(checkWorkAllowed)
        try lock.withLock {
            let isFirstWrite = replaces == 0
            if isFirstWrite {
                if let changeBeforeCommit { bytes = changeBeforeCommit }
            } else {
                if failRecovery { throw TransactionTestFailure.recovery }
                if let changeBeforeRestore { bytes = changeBeforeRestore }
            }
            guard ExternalLibraryRevision(data: bytes) == expectedRevision else {
                throw ExternalLibraryFileAccessError.sourceChanged
            }
            bytes = data
            replaces += 1
            if isFirstWrite && pauseAfterCommit { paused = true }
            if isFirstWrite && failCommitAfterWrite { throw TransactionTestFailure.write }
        }
    }
}

private struct JSONLibraryAdapter: ExternalLibraryAdapter {
    var rewriteTracks: @Sendable ([ExternalLibraryTrackSnapshot]) -> [ExternalLibraryTrackSnapshot] = { $0 }

    func read(_ data: Data) throws -> ExternalLibrarySnapshot {
        try JSONDecoder().decode(ExternalLibrarySnapshot.self, from: data)
    }

    func write(_ proposal: ExternalLibrarySyncProposal, to data: Data) throws -> Data {
        let snapshot = try read(data)
        var tracks = snapshot.tracks
        var playlists = snapshot.playlists
        for write in proposal.writes {
            switch write.itemIdentity {
            case .track(let identity):
                guard let index = tracks.firstIndex(where: { $0.identity == identity }) else { continue }
                if write.fields.key != .unknown { tracks[index].key = write.fields.key }
                if write.fields.beatGrid != .unknown { tracks[index].beatGrid = write.fields.beatGrid }
                if write.fields.cues != .unknown { tracks[index].cues = write.fields.cues }
                if write.fields.memoryMarks != .unknown { tracks[index].memoryMarks = write.fields.memoryMarks }
            case .playlist(let identity):
                guard let index = playlists.firstIndex(where: { $0.identity == identity }) else { continue }
                if write.fields.orderedTrackIDs != .unknown { playlists[index].orderedTrackIDs = write.fields.orderedTrackIDs }
                if write.fields.parentFolderID != .unknown { playlists[index].parentFolderID = write.fields.parentFolderID }
            }
        }
        return try JSONEncoder.sorted.encode(
            ExternalLibrarySnapshot(
                kind: snapshot.kind, libraryID: snapshot.libraryID, sourceRevision: snapshot.sourceRevision,
                tracks: rewriteTracks(tracks), playlists: playlists))
    }
}

@Test(arguments: [true, false])
func externalLibraryFileTransactionOnlyClearsAnObservedMemoryList(_ observed: Bool) async throws {
    let loop = PerformanceCue(frame: 24_000, loopEnd: 48_000, kind: .loop)
    let original = try libraryData(key: .unknown, memoryMarks: observed ? .value([loop]) : .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: recovery) }
    let transaction = makeTransaction(files, recovery: recovery)
    let revision = ExternalLibraryRevision(data: original)
    let proposal = libraryProposal(revision: revision, key: .unknown, memoryMarks: .cleared)
    let url = URL(fileURLWithPath: "/library.xml")
    if observed {
        _ = try await transaction.commit(proposal, to: url, expectedRevision: revision)
        #expect(try JSONLibraryAdapter().read(files.currentBytes).tracks.first?.memoryMarks == .cleared)
    } else {
        await #expect(throws: ExternalLibraryFileTransactionError.invalidProposal) {
            _ = try await transaction.commit(proposal, to: url, expectedRevision: revision)
        }
        #expect(files.replacementCount == 0)
        #expect(files.currentBytes == original)
    }
}

@Test func externalLibraryFileTransactionRecoversBeforeReplacingSource() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: recovery) }
    let transaction = makeTransaction(files, recovery: recovery)
    let revision = ExternalLibraryRevision(data: original)

    let committed = try await transaction.commitWithReceipt(
        libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
        to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)

    #expect(committed.revision == ExternalLibraryRevision(data: files.currentBytes))
    #expect(try Data(contentsOf: committed.recoveryURL) == original)
    #expect(
        try JSONLibraryAdapter().read(files.currentBytes).tracks.first?.key == .value(.init(tonic: 4, mode: .minor)))
}

@Test(arguments: [false, true])
func externalLibraryFileTransactionVerifiesAdaptiveAnchorsBeforeReplacement(_ flatten: Bool) async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: recovery) }
    let fixed = ExternalLibraryBeatGrid(fixed: try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000))
    let adaptive = try ExternalLibraryBeatGrid(
        adaptive: .init(
            anchors: [.init(beat: 0, frame: 0), .init(beat: 4, frame: 96_000), .init(beat: 8, frame: 186_000)],
            sampleRate: 48_000))
    let adapter = JSONLibraryAdapter { tracks in
        guard flatten else { return tracks }
        return tracks.map {
            var track = $0
            track.beatGrid = .value(fixed)
            return track
        }
    }
    let transaction = makeTransaction(files, adapter: adapter, recovery: recovery)
    let revision = ExternalLibraryRevision(data: original)
    let proposal = libraryProposal(revision: revision, key: .unknown, beatGrid: .value(adaptive))
    let url = URL(fileURLWithPath: "/library.xml")
    if flatten {
        await #expect(throws: ExternalLibraryFileTransactionError.readBackMismatch) {
            _ = try await transaction.commit(proposal, to: url, expectedRevision: revision)
        }
        #expect(files.replacementCount == 0)
        #expect(files.currentBytes == original)
    } else {
        _ = try await transaction.commit(proposal, to: url, expectedRevision: revision)
        let updated = try adapter.read(files.currentBytes)
        #expect(files.replacementCount == 1)
        #expect(updated.tracks.first?.beatGrid == .value(adaptive))
    }
}

@Test func externalLibraryFileTransactionPreservesSourceWhenRevisionChangesBeforeCommit() async throws {
    let original = try libraryData(key: .unknown)
    let changed = Data("changed elsewhere".utf8)
    let files = FakeExternalLibraryFiles(bytes: original)
    files.changeBeforeCommit = changed
    let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: recovery) }
    let transaction = makeTransaction(files, recovery: recovery)
    let revision = ExternalLibraryRevision(data: original)

    await #expect(throws: ExternalLibraryFileAccessError.sourceChanged) {
        _ = try await transaction.commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == changed)
    #expect(files.replacementCount == 0)
}

@Test func externalLibraryFileTransactionLeavesSourceUnchangedWhenStagingFails() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    let revision = ExternalLibraryRevision(data: original)
    let blockedDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try Data().write(to: blockedDirectory)
    defer { try? FileManager.default.removeItem(at: blockedDirectory) }

    await #expect(throws: CocoaError.self) {
        try await makeTransaction(files, recovery: blockedDirectory).commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == original)
    #expect(files.replacementCount == 0)
}

@Test func externalLibraryFileTransactionRestoresOriginalAfterReadBackFailure() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    files.failReadBack = true
    let revision = ExternalLibraryRevision(data: original)
    let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: recovery) }

    await #expect(throws: TransactionTestFailure.readBack) {
        try await makeTransaction(files, recovery: recovery).commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == original)
    #expect(files.replacementCount == 2)
}

@Test func externalLibraryFileTransactionExposesRecoveryAfterCommitRecoveryFailure() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    files.failCommitAfterWrite = true
    files.failRecovery = true
    let recoveryDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: recoveryDirectory) }
    let transaction = ExternalLibraryFileTransaction(
        access: files, adapter: JSONLibraryAdapter(), recoveryDirectory: recoveryDirectory)
    let revision = ExternalLibraryRevision(data: original)

    do {
        _ = try await transaction.commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
        Issue.record("Expected a visible recovery failure.")
    } catch ExternalLibraryMultiFileTransactionError.recoveryRequired(let receipt) {
        let pending = try #require(receipt.unresolved.first)
        #expect(pending.reason == .fileUnavailable)
        let backup = try #require(pending.recoveryURL)
        #expect(try Data(contentsOf: backup) == original)
    } catch {
        Issue.record("Unexpected error: \(error)")
    }

    #expect(files.currentBytes != original)
    #expect(files.replacementCount == 1)
}

@Test func externalLibraryFileTransactionDoesNotRollbackOverANewerSource() async throws {
    let original = try libraryData(key: .unknown)
    let changed = Data("newer vendor edit".utf8)
    let files = FakeExternalLibraryFiles(bytes: original)
    files.failReadBack = true
    files.changeBeforeRestore = changed
    let revision = ExternalLibraryRevision(data: original)

    let recoveryDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: recoveryDirectory) }
    let transaction = ExternalLibraryFileTransaction(
        access: files, adapter: JSONLibraryAdapter(), recoveryDirectory: recoveryDirectory)
    do {
        _ = try await transaction.commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
        Issue.record("Expected rollback failure after the source changed.")
    } catch ExternalLibraryMultiFileTransactionError.recoveryRequired(let receipt) {
        let pending = try #require(receipt.unresolved.first)
        #expect(pending.reason == .targetChanged)
        let backup = try #require(pending.recoveryURL)
        #expect(try Data(contentsOf: backup) == original)
    } catch {
        Issue.record("Unexpected error: \(error)")
    }

    #expect(files.currentBytes == changed)
    #expect(files.replacementCount == 1)
}

@Test func externalLibraryFileTransactionChecksWorkGateBeforeReading() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    let revision = ExternalLibraryRevision(data: original)

    await #expect(throws: CancellationError.self) {
        try await makeTransaction(files).commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision,
            checkWorkAllowed: { throw CancellationError() })
    }

    #expect(files.currentBytes == original)
    #expect(files.replacementCount == 0)
}

@Test func externalLibraryFileTransactionDefersRecoveryWhenPlaybackStartsAfterWrite() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    files.pauseAfterCommit = true
    let revision = ExternalLibraryRevision(data: original)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let target = URL(fileURLWithPath: "/library.xml")
    let transaction = ExternalLibraryFileTransaction(
        access: files, adapter: JSONLibraryAdapter(), recoveryDirectory: root)

    do {
        _ = try await transaction.commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: target, expectedRevision: revision, checkWorkAllowed: files.checkWorkAllowed)
        Issue.record("Expected recovery to wait for playback to stop.")
    } catch ExternalLibraryMultiFileTransactionError.recoveryRequired(let receipt) {
        let pending = try #require(receipt.unresolved.first)
        #expect(pending.reason == .deferred && pending.targetURL == target)
        let backup = try #require(pending.recoveryURL)
        #expect(try Data(contentsOf: backup) == original)
    } catch {
        Issue.record("Unexpected transaction result: \(error)")
    }

    #expect(files.currentBytes != original)
    #expect(files.replacementCount == 1)
    let restarted = ExternalLibraryMultiFileTransaction(access: files, recoveryDirectory: root)
    #expect(await restarted.recoverPending(checkWorkAllowed: files.checkWorkAllowed).map(\.reason) == [.deferred])
    files.resumeWork()
    #expect(await restarted.recoverPending(checkWorkAllowed: files.checkWorkAllowed).isEmpty)
    #expect(files.currentBytes == original)
    #expect(files.replacementCount == 2)
}

enum InvalidLibraryEdit: CaseIterable, Sendable {
    case duplicateTrack, differentMedia, unrelatedCueClear, unrelatedMemoryClear

    func apply(to tracks: [ExternalLibraryTrackSnapshot]) -> [ExternalLibraryTrackSnapshot] {
        var updated = tracks
        switch self {
        case .duplicateTrack: updated.append(tracks[0])
        case .differentMedia: updated[0].mediaIdentity = .value("another file")
        case .unrelatedCueClear: updated[0].cues = .cleared
        case .unrelatedMemoryClear: updated[0].memoryMarks = .cleared
        }
        return updated
    }
}

@Test(arguments: InvalidLibraryEdit.allCases)
func externalLibraryFileTransactionRejectsUnintendedAdapterChanges(_ edit: InvalidLibraryEdit) async throws {
    let original = try libraryData(
        key: .unknown, memoryMarks: .value([.init(frame: 24_000, loopEnd: 48_000, kind: .loop)]))
    let files = FakeExternalLibraryFiles(bytes: original)
    let revision = ExternalLibraryRevision(data: original)
    let adapter = JSONLibraryAdapter(rewriteTracks: { edit.apply(to: $0) })

    await #expect(throws: ExternalLibraryFileTransactionError.readBackMismatch) {
        try await makeTransaction(files, adapter: adapter).commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == original)
    #expect(files.replacementCount == 0)
}

@Test func externalLibraryFileTransactionRejectsUnresolvedConflicts() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    let revision = ExternalLibraryRevision(data: original)
    let clean = libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor)))
    let proposal = ExternalLibrarySyncProposal(
        localRevision: clean.localRevision, externalRevision: clean.externalRevision, writes: clean.writes,
        conflicts: [.init(
            itemIdentity: clean.writes[0].itemIdentity, field: .cues,
            base: .cues(.unknown), local: .cues(.cleared), external: .cues(.value([:]))
        )])

    await #expect(throws: ExternalLibraryFileTransactionError.invalidProposal) {
        try await makeTransaction(files).commit(proposal, to: URL(fileURLWithPath: "/library.xml"),
                                                expectedRevision: revision)
    }

    #expect(files.currentBytes == original)
    #expect(files.replacementCount == 0)
}

@Test(arguments: [ExternalFieldState<String>.unknown, .cleared, .value("")])
func externalLibraryFileTransactionRejectsEditsToAnUnverifiedTrack(_ media: ExternalFieldState<String>) async throws {
    let original = try libraryData(key: .unknown, mediaIdentity: media)
    let files = FakeExternalLibraryFiles(bytes: original)
    let revision = ExternalLibraryRevision(data: original)
    let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: recovery) }
    let adapter = JSONLibraryAdapter(rewriteTracks: { tracks in
        Issue.record("The adapter must not prepare an edit for an unverified track.")
        return tracks
    })
    var fields = ExternalLibraryWriteFields()
    fields.cues = .value([0: .init(frame: 4096, loopEnd: 8192)])
    let write = ExternalLibraryWriteProposal(
        target: .external, itemIdentity: .track(.init(libraryID: "library", nativeID: "track")),
        expectedRevision: revision.digest, fields: fields)
    let proposal = ExternalLibrarySyncProposal(
        localRevision: "local", externalRevision: revision.digest, writes: [write], conflicts: [])

    await #expect(throws: ExternalLibraryFileTransactionError.invalidProposal) {
        try await makeTransaction(files, adapter: adapter, recovery: recovery).commit(
            proposal, to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == original)
    #expect(files.replacementCount == 0)
}

@Test(arguments: [true, false])
func externalLibraryFileTransactionRejectsFieldsForTheWrongRecord(track: Bool) async throws {
    let playlist = ExternalLibraryPlaylistSnapshot(
        identity: .init(libraryID: "library", nativeID: "playlist"), name: "Warm up", orderedTrackIDs: .value([]))
    let original = try libraryData(key: .unknown, playlists: [playlist])
    let files = FakeExternalLibraryFiles(bytes: original)
    let revision = ExternalLibraryRevision(data: original)
    let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: recovery) }
    let adapter = JSONLibraryAdapter(rewriteTracks: { tracks in
        Issue.record("The adapter must not prepare an edit with unrelated fields.")
        return tracks
    })
    var fields = ExternalLibraryWriteFields()
    fields.cues = .value([0: .init(frame: 4096, loopEnd: 8192)])
    fields.orderedTrackIDs = .value(["track"])
    let identity: ExternalLibrarySyncItemIdentity = track
        ? .track(.init(libraryID: "library", nativeID: "track"))
        : .playlist(playlist.identity)
    let write = ExternalLibraryWriteProposal(
        target: .external, itemIdentity: identity, expectedRevision: revision.digest, fields: fields)
    let proposal = ExternalLibrarySyncProposal(
        localRevision: "local", externalRevision: revision.digest, writes: [write], conflicts: [])

    await #expect(throws: ExternalLibraryFileTransactionError.invalidProposal) {
        try await makeTransaction(files, adapter: adapter, recovery: recovery).commit(
            proposal, to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == original)
    #expect(files.replacementCount == 0)
}

@Test func externalLibraryFileTransactionRejectsNewPlaylistMemberMissingFromTheDestination() async throws {
    let playlist = ExternalLibraryPlaylistSnapshot(
        identity: .init(libraryID: "library", nativeID: "playlist"), name: "Warm up", orderedTrackIDs: .value(["track"]))
    let original = try libraryData(key: .unknown, playlists: [playlist])
    let revision = ExternalLibraryRevision(data: original)
    let files = FakeExternalLibraryFiles(bytes: original)
    var fields = ExternalLibraryWriteFields()
    fields.orderedTrackIDs = .value(["track", "unlinked"])
    let write = ExternalLibraryWriteProposal(
        target: .external, itemIdentity: .playlist(playlist.identity), expectedRevision: revision.digest, fields: fields)
    let proposal = ExternalLibrarySyncProposal(
        localRevision: "local", externalRevision: revision.digest, writes: [write], conflicts: [])

    await #expect(throws: ExternalLibraryFileTransactionError.invalidProposal) {
        try await makeTransaction(files).commit(
            proposal, to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == original)
    #expect(files.replacementCount == 0)
}

@Test func externalLibraryFileTransactionAddsATrackAlreadyInTheDestination() async throws {
    let playlist = ExternalLibraryPlaylistSnapshot(
        identity: .init(libraryID: "library", nativeID: "playlist"), name: "Warm up", orderedTrackIDs: .value([]))
    let original = try libraryData(key: .unknown, playlists: [playlist])
    let revision = ExternalLibraryRevision(data: original)
    let files = FakeExternalLibraryFiles(bytes: original)
    let recovery = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: recovery) }
    var fields = ExternalLibraryWriteFields()
    fields.orderedTrackIDs = .value(["track"])
    let write = ExternalLibraryWriteProposal(
        target: .external, itemIdentity: .playlist(playlist.identity), expectedRevision: revision.digest, fields: fields)
    let proposal = ExternalLibrarySyncProposal(
        localRevision: "local", externalRevision: revision.digest, writes: [write], conflicts: [])

    _ = try await makeTransaction(files, recovery: recovery).commit(
        proposal, to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)

    let saved = try JSONLibraryAdapter().read(files.currentBytes)
    #expect(saved.playlists.first?.orderedTrackIDs == .value(["track"]))
    #expect(saved.tracks == (try JSONLibraryAdapter().read(original).tracks))
    #expect(files.replacementCount == 1)
}

@Test func coordinatedExternalLibraryFileAccessCommitsARecoverableLocalDocument() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let source = root.appendingPathComponent("collection.json")
    let recovery = root.appendingPathComponent("recovery", isDirectory: true)
    let original = try libraryData(key: .unknown)
    try original.write(to: source, options: .atomic)
    let revision = ExternalLibraryRevision(data: original)
    var fields = ExternalLibraryWriteFields()
    fields.key = .cleared
    let proposal = ExternalLibrarySyncProposal(
        localRevision: "local", externalRevision: revision.digest,
        writes: [
            .init(
                target: .external, itemIdentity: .track(.init(libraryID: "library", nativeID: "track")),
                expectedRevision: revision.digest, fields: fields)
        ], conflicts: [])
    let transaction = ExternalLibraryFileTransaction(
        access: CoordinatedExternalLibraryFileAccess(), adapter: JSONLibraryAdapter(), recoveryDirectory: recovery)

    let receipt = try await transaction.commitWithReceipt(proposal, to: source, expectedRevision: revision)

    #expect(ExternalLibraryRevision(data: try Data(contentsOf: source)) == receipt.revision)
    #expect(try JSONLibraryAdapter().read(Data(contentsOf: source)).tracks.first?.key == .cleared)
    let journalDirectory = receipt.recoveryURL.deletingLastPathComponent()
    #expect(journalDirectory.deletingLastPathComponent() == recovery.resolvingSymlinksInPath())
    let recoveryFiles = try FileManager.default.contentsOfDirectory(at: recovery, includingPropertiesForKeys: nil)
    #expect(recoveryFiles.count == 1)
    #expect(recoveryFiles.first?.lastPathComponent == journalDirectory.lastPathComponent)
    #expect(try Data(contentsOf: receipt.recoveryURL) == original)
    #expect(FileManager.default.fileExists(atPath: journalDirectory.appendingPathComponent("journal.json").path))
}

private func makeTransaction(
    _ files: FakeExternalLibraryFiles, adapter: JSONLibraryAdapter = JSONLibraryAdapter(),
    recovery: URL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
) -> ExternalLibraryFileTransaction {
    ExternalLibraryFileTransaction(
        access: files, adapter: adapter,
        recoveryDirectory: recovery)
}

private func libraryProposal(
    revision: ExternalLibraryRevision, key: ExternalFieldState<MusicalKey>,
    beatGrid: ExternalFieldState<ExternalLibraryBeatGrid> = .unknown,
    memoryMarks: ExternalFieldState<[PerformanceCue]> = .unknown
) -> ExternalLibrarySyncProposal {
    var fields = ExternalLibraryWriteFields()
    fields.key = key
    fields.beatGrid = beatGrid
    fields.memoryMarks = memoryMarks
    return ExternalLibrarySyncProposal(
        localRevision: "local", externalRevision: revision.digest,
        writes: [
            .init(
                target: .external, itemIdentity: .track(.init(libraryID: "library", nativeID: "track")),
                expectedRevision: revision.digest, fields: fields)
        ], conflicts: [])
}

private func libraryData(
    key: ExternalFieldState<MusicalKey>, mediaIdentity: ExternalFieldState<String> = .value("media"),
    memoryMarks: ExternalFieldState<[PerformanceCue]> = .unknown,
    playlists: [ExternalLibraryPlaylistSnapshot] = []
) throws -> Data {
    let track = ExternalLibraryTrackSnapshot(
        identity: .init(libraryID: "library", nativeID: "track"), mediaIdentity: mediaIdentity, key: key,
        memoryMarks: memoryMarks)
    let snapshot = ExternalLibrarySnapshot(
        kind: .rekordbox, libraryID: "library", sourceRevision: "placeholder", tracks: [track], playlists: playlists)
    return try JSONEncoder.sorted.encode(snapshot)
}
