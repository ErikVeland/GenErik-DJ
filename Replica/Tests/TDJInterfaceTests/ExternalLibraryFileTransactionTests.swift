import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

private enum TransactionTestFailure: Error, Equatable { case stage, readBack }

private final class FakeExternalLibraryFiles: ExternalLibraryFileAccess, @unchecked Sendable {
    private let lock = NSLock()
    private var bytes: Data
    private var staged: [URL: Data] = [:]
    private var recoveries: [URL: Data] = [:]
    var failStage = false
    var failReadBack = false
    var failCommitAfterWrite = false
    var changeBeforeCommit: Data?
    var changeBeforeRestore: Data?
    private var reads = 0

    init(bytes: Data) { self.bytes = bytes }
    var currentBytes: Data { lock.withLock { bytes } }
    var recoveryBytes: [Data] { lock.withLock { Array(recoveries.values) } }

    func read(at url: URL) async throws -> Data {
        try lock.withLock {
            reads += 1
            if failReadBack && reads > 1 { throw TransactionTestFailure.readBack }
            return bytes
        }
    }

    func stage(_ data: Data) async throws -> URL {
        try lock.withLock {
            if failStage { throw TransactionTestFailure.stage }
            let url = URL(fileURLWithPath: "/stage/\(UUID().uuidString)")
            staged[url] = data
            return url
        }
    }

    func commit(
        stagedURL: URL, to url: URL, expectedRevision: ExternalLibraryRevision, recoveryURL: URL
    ) async throws -> ExternalLibraryRevision {
        try lock.withLock {
            if let changeBeforeCommit {
                bytes = changeBeforeCommit
                self.changeBeforeCommit = nil
            }
            guard ExternalLibraryRevision(data: bytes) == expectedRevision else {
                throw ExternalLibraryFileAccessError.sourceChanged
            }
            guard let replacement = staged[stagedURL] else { throw TransactionTestFailure.stage }
            recoveries[recoveryURL] = bytes
            bytes = replacement
            if failCommitAfterWrite {
                failCommitAfterWrite = false
                throw ExternalLibraryFileAccessError.recoveryFailed
            }
            return ExternalLibraryRevision(data: replacement)
        }
    }

    func restore(_ data: Data, to url: URL, expectedRevision: ExternalLibraryRevision) async throws {
        try lock.withLock {
            if let changeBeforeRestore {
                bytes = changeBeforeRestore
                self.changeBeforeRestore = nil
            }
            guard ExternalLibraryRevision(data: bytes) == expectedRevision else {
                throw ExternalLibraryFileAccessError.sourceChanged
            }
            bytes = data
        }
    }

    func discard(_ stagedURL: URL) async { _ = lock.withLock { staged.removeValue(forKey: stagedURL) } }
}

private struct JSONLibraryAdapter: ExternalLibraryAdapter {
    var rewriteTracks: @Sendable ([ExternalLibraryTrackSnapshot]) -> [ExternalLibraryTrackSnapshot] = { $0 }

    func read(_ data: Data) throws -> ExternalLibrarySnapshot {
        try JSONDecoder().decode(ExternalLibrarySnapshot.self, from: data)
    }

    func write(_ proposal: ExternalLibrarySyncProposal, to data: Data) throws -> Data {
        let snapshot = try read(data)
        var tracks = snapshot.tracks
        for write in proposal.writes {
            guard case .track(let identity) = write.itemIdentity,
                let index = tracks.firstIndex(where: { $0.identity == identity })
            else { continue }
            if write.fields.key != .unknown { tracks[index].key = write.fields.key }
            if write.fields.beatGrid != .unknown { tracks[index].beatGrid = write.fields.beatGrid }
            if write.fields.cues != .unknown { tracks[index].cues = write.fields.cues }
        }
        return try JSONEncoder.sorted.encode(
            ExternalLibrarySnapshot(
                kind: snapshot.kind, libraryID: snapshot.libraryID, sourceRevision: snapshot.sourceRevision,
                tracks: rewriteTracks(tracks), playlists: snapshot.playlists))
    }
}

@Test func externalLibraryFileTransactionRecoversBeforeReplacingSource() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    let transaction = makeTransaction(files)
    let revision = ExternalLibraryRevision(data: original)

    let committed = try await transaction.commit(
        libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
        to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)

    #expect(committed == ExternalLibraryRevision(data: files.currentBytes))
    #expect(files.recoveryBytes == [original])
    #expect(
        try JSONLibraryAdapter().read(files.currentBytes).tracks.first?.key == .value(.init(tonic: 4, mode: .minor)))
}

@Test func externalLibraryFileTransactionPreservesSourceWhenRevisionChangesBeforeCommit() async throws {
    let original = try libraryData(key: .unknown)
    let changed = Data("changed elsewhere".utf8)
    let files = FakeExternalLibraryFiles(bytes: original)
    files.changeBeforeCommit = changed
    let transaction = makeTransaction(files)
    let revision = ExternalLibraryRevision(data: original)

    await #expect(throws: ExternalLibraryFileAccessError.sourceChanged) {
        _ = try await transaction.commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == changed)
    #expect(files.recoveryBytes.isEmpty)
}

@Test func externalLibraryFileTransactionLeavesSourceUnchangedWhenStagingFails() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    files.failStage = true
    let revision = ExternalLibraryRevision(data: original)

    await #expect(throws: TransactionTestFailure.stage) {
        try await makeTransaction(files).commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == original)
    #expect(files.recoveryBytes.isEmpty)
}

@Test func externalLibraryFileTransactionRestoresOriginalAfterReadBackFailure() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    files.failReadBack = true
    let revision = ExternalLibraryRevision(data: original)

    await #expect(throws: TransactionTestFailure.readBack) {
        try await makeTransaction(files).commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == original)
    #expect(files.recoveryBytes == [original])
}

@Test func externalLibraryFileTransactionExposesRecoveryAfterCommitRecoveryFailure() async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    files.failCommitAfterWrite = true
    let recoveryDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let transaction = ExternalLibraryFileTransaction(
        access: files, adapter: JSONLibraryAdapter(), recoveryDirectory: recoveryDirectory)
    let revision = ExternalLibraryRevision(data: original)

    do {
        _ = try await transaction.commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
        Issue.record("Expected a visible recovery failure.")
    } catch let error as ExternalLibraryFileTransactionError {
        guard case .rollbackFailed(let recoveryURL) = error else {
            Issue.record("Unexpected transaction error: \(error)")
            return
        }
        #expect(recoveryURL.deletingLastPathComponent().path == recoveryDirectory.path)
    } catch {
        Issue.record("Unexpected error: \(error)")
    }

    #expect(files.currentBytes != original)
    #expect(files.recoveryBytes == [original])
}

@Test func externalLibraryFileTransactionDoesNotRollbackOverANewerSource() async throws {
    let original = try libraryData(key: .unknown)
    let changed = Data("newer vendor edit".utf8)
    let files = FakeExternalLibraryFiles(bytes: original)
    files.failReadBack = true
    files.changeBeforeRestore = changed
    let revision = ExternalLibraryRevision(data: original)

    let recoveryDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let transaction = ExternalLibraryFileTransaction(
        access: files, adapter: JSONLibraryAdapter(), recoveryDirectory: recoveryDirectory)
    do {
        _ = try await transaction.commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
        Issue.record("Expected rollback failure after the source changed.")
    } catch let error as ExternalLibraryFileTransactionError {
        guard case .rollbackFailed(let recoveryURL) = error else {
            Issue.record("Unexpected transaction error: \(error)")
            return
        }
        #expect(recoveryURL.deletingLastPathComponent().path == recoveryDirectory.path)
    } catch {
        Issue.record("Unexpected error: \(error)")
    }

    #expect(files.currentBytes == changed)
    #expect(files.recoveryBytes == [original])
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
    #expect(files.recoveryBytes.isEmpty)
}

enum InvalidLibraryEdit: CaseIterable, Sendable {
    case duplicateTrack, differentMedia, unrelatedCueClear

    func apply(to tracks: [ExternalLibraryTrackSnapshot]) -> [ExternalLibraryTrackSnapshot] {
        var updated = tracks
        switch self {
        case .duplicateTrack: updated.append(tracks[0])
        case .differentMedia: updated[0].mediaIdentity = .value("another file")
        case .unrelatedCueClear: updated[0].cues = .cleared
        }
        return updated
    }
}

@Test(arguments: InvalidLibraryEdit.allCases)
func externalLibraryFileTransactionRejectsUnintendedAdapterChanges(_ edit: InvalidLibraryEdit) async throws {
    let original = try libraryData(key: .unknown)
    let files = FakeExternalLibraryFiles(bytes: original)
    let revision = ExternalLibraryRevision(data: original)
    let adapter = JSONLibraryAdapter(rewriteTracks: { edit.apply(to: $0) })

    await #expect(throws: ExternalLibraryFileTransactionError.readBackMismatch) {
        try await makeTransaction(files, adapter: adapter).commit(
            libraryProposal(revision: revision, key: .value(.init(tonic: 4, mode: .minor))),
            to: URL(fileURLWithPath: "/library.xml"), expectedRevision: revision)
    }

    #expect(files.currentBytes == original)
    #expect(files.recoveryBytes.isEmpty)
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
    #expect(files.recoveryBytes.isEmpty)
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
    #expect(receipt.recoveryURL.deletingLastPathComponent() == recovery)
    let recoveryFiles = try FileManager.default.contentsOfDirectory(at: recovery, includingPropertiesForKeys: nil)
    #expect(recoveryFiles.count == 1)
    #expect(recoveryFiles.first?.lastPathComponent == receipt.recoveryURL.lastPathComponent)
    #expect(try Data(contentsOf: receipt.recoveryURL) == original)
    #expect(try Data(contentsOf: recoveryFiles[0]) == original)
}

private func makeTransaction(
    _ files: FakeExternalLibraryFiles, adapter: JSONLibraryAdapter = JSONLibraryAdapter()
) -> ExternalLibraryFileTransaction {
    ExternalLibraryFileTransaction(
        access: files, adapter: adapter,
        recoveryDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
}

private func libraryProposal(
    revision: ExternalLibraryRevision, key: ExternalFieldState<MusicalKey>
) -> ExternalLibrarySyncProposal {
    var fields = ExternalLibraryWriteFields()
    fields.key = key
    return ExternalLibrarySyncProposal(
        localRevision: "local", externalRevision: revision.digest,
        writes: [
            .init(
                target: .external, itemIdentity: .track(.init(libraryID: "library", nativeID: "track")),
                expectedRevision: revision.digest, fields: fields)
        ], conflicts: [])
}

private func libraryData(key: ExternalFieldState<MusicalKey>) throws -> Data {
    let track = ExternalLibraryTrackSnapshot(
        identity: .init(libraryID: "library", nativeID: "track"), mediaIdentity: .value("media"), key: key)
    let snapshot = ExternalLibrarySnapshot(
        kind: .rekordbox, libraryID: "library", sourceRevision: "placeholder", tracks: [track], playlists: [])
    return try JSONEncoder.sorted.encode(snapshot)
}
