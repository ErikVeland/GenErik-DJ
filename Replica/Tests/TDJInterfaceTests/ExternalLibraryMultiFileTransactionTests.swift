import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@Test func multiFileTransactionValidatesEveryRevisionBeforeFirstCommit() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    try fixture.externalEdit.write(to: fixture.second)
    let access = BatchFileAccess()

    await #expect(throws: ExternalLibraryFileAccessError.sourceChanged) {
        try await fixture.transaction(access).apply(fixture.writes)
    }

    #expect(await access.replacements.isEmpty)
    #expect(try Data(contentsOf: fixture.first) == fixture.original)
    #expect(try Data(contentsOf: fixture.second) == fixture.externalEdit)
}

@Test func multiFileTransactionRejectsDuplicateTargetsBeforeStaging() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }

    await #expect(throws: ExternalLibraryMultiFileTransactionError.invalidTargets) {
        try await fixture.transaction().apply([fixture.writes[0], fixture.writes[0]])
    }

    #expect(try Data(contentsOf: fixture.first) == fixture.original)
}

@Test func multiFileTransactionBacksUpAllFilesBeforeReplacingAnySource() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let access = BatchFileAccess(beforeReplace: { _ in
        let backups = try FileManager.default.contentsOfDirectory(at: fixture.recovery, includingPropertiesForKeys: nil)
            .flatMap { try FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) }
            .filter { $0.pathExtension == "backup" }
        #expect(backups.count == 2)
        for backup in backups { #expect(try Data(contentsOf: backup) == fixture.original) }
    })

    let receipt = try await fixture.transaction(access).apply(fixture.writes)

    #expect(receipt.files.map(\.targetURL) == [fixture.first, fixture.second])
    #expect(try Data(contentsOf: fixture.first) == fixture.updated)
    #expect(try Data(contentsOf: fixture.second) == fixture.updated)
    #expect(await fixture.transaction().recoverPending().isEmpty)
    #expect(try Data(contentsOf: fixture.first) == fixture.updated)
}

@Test func multiFileTransactionRestoresEarlierFilesAfterLaterCommitFailure() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let access = BatchFileAccess(beforeReplace: { url in
        if url == fixture.second { throw BatchFixtureError.writeRejected }
    })

    await #expect(throws: BatchFixtureError.writeRejected) {
        try await fixture.transaction(access).apply(fixture.writes)
    }

    #expect(try Data(contentsOf: fixture.first) == fixture.original)
    #expect(try Data(contentsOf: fixture.second) == fixture.original)
    #expect(await fixture.transaction().recoverPending().isEmpty)
}

@Test func multiFileTransactionRejectsLateEditInEarlierCommittedFile() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let access = BatchFileAccess(afterReplace: { url in
        if url == fixture.second, try Data(contentsOf: url) == fixture.updated {
            try fixture.externalEdit.write(to: fixture.first, options: .atomic)
        }
    })

    do {
        _ = try await fixture.transaction(access).apply(fixture.writes)
        Issue.record("Expected a recovery receipt for the externally edited file.")
    } catch ExternalLibraryMultiFileTransactionError.recoveryRequired(let receipt) {
        #expect(receipt.unresolved.map(\.targetURL) == [fixture.first])
        #expect(receipt.unresolved.map(\.reason) == [.targetChanged])
        #expect(try Data(contentsOf: receipt.files[0].recoveryURL) == fixture.original)
        #expect(await fixture.transaction().recoverPending() == receipt.unresolved)
    }

    #expect(try Data(contentsOf: fixture.first) == fixture.externalEdit)
    #expect(try Data(contentsOf: fixture.second) == fixture.original)
}

@Test func multiFileTransactionRechecksNoOpTargetBeforeCompletion() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let access = BatchFileAccess(afterReplace: { url in
        if url == fixture.second, try Data(contentsOf: url) == fixture.updated {
            try fixture.externalEdit.write(to: fixture.first, options: .atomic)
        }
    })
    let unchanged = ExternalLibraryMultiFileWrite(
        targetURL: fixture.first, expectedRevision: .init(data: fixture.original), replacement: fixture.original)

    await #expect(throws: ExternalLibraryMultiFileTransactionError.readBackMismatch) {
        try await fixture.transaction(access).apply([unchanged, fixture.writes[1]])
    }

    #expect(try Data(contentsOf: fixture.first) == fixture.externalEdit)
    #expect(try Data(contentsOf: fixture.second) == fixture.original)
    #expect(!(await access.replacements).contains(fixture.first))
    #expect(await fixture.transaction().recoverPending().isEmpty)
}

@Test func multiFileTransactionRecoversAnUnacknowledgedReplacementAfterRestart() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let stopped = BatchWorkGate()
    let access = BatchFileAccess(afterReplace: { _ in
        stopped.stop()
        throw BatchFixtureError.writeRejected
    })

    let receipt = try await interruptedBatch(fixture, access, stopped)
    #expect(try Data(contentsOf: fixture.first) == fixture.updated)
    #expect(try Data(contentsOf: fixture.second) == fixture.original)
    #expect(receipt.files.count == 2)
    #expect(await fixture.transaction().recoverPending(checkWorkAllowed: stopped.check).count == 1)
    #expect(try Data(contentsOf: fixture.first) == fixture.updated)

    #expect(await fixture.transaction().recoverPending().isEmpty)
    #expect(try Data(contentsOf: fixture.first) == fixture.original)
    #expect(try Data(contentsOf: fixture.second) == fixture.original)
}

@Test func multiFileTransactionKeepsExternalEditsAndRecoveryCopies() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let stopped = BatchWorkGate()
    let access = BatchFileAccess(afterReplace: { url in
        if url == fixture.second {
            stopped.stop()
            throw BatchFixtureError.writeRejected
        }
    })

    let receipt = try await interruptedBatch(fixture, access, stopped)
    try fixture.externalEdit.write(to: fixture.second)
    let remaining = await fixture.transaction().recoverPending()

    #expect(remaining.map(\.targetURL) == [fixture.second])
    #expect(try Data(contentsOf: fixture.first) == fixture.original)
    #expect(try Data(contentsOf: fixture.second) == fixture.externalEdit)
    for file in receipt.files { #expect(try Data(contentsOf: file.recoveryURL) == fixture.original) }
    #expect(FileManager.default.fileExists(atPath: receipt.journalURL.path))
}

@Test func multiFileTransactionPreservesAnExternalWriteThatMatchesItsProposal() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let access = BatchFileAccess(beforeReplace: { url in
        if url == fixture.second { try fixture.updated.write(to: url, options: .atomic) }
    })

    await #expect(throws: ExternalLibraryFileAccessError.sourceChanged) {
        try await fixture.transaction(access).apply(fixture.writes)
    }

    #expect(try Data(contentsOf: fixture.first) == fixture.original)
    #expect(try Data(contentsOf: fixture.second) == fixture.updated)
    #expect(await fixture.transaction().recoverPending().isEmpty)
}

@Test func multiFileTransactionRefusesToRestoreACorruptBackup() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let stopped = BatchWorkGate()
    let access = BatchFileAccess(afterReplace: { _ in
        stopped.stop()
        throw BatchFixtureError.writeRejected
    })

    let receipt = try await interruptedBatch(fixture, access, stopped)
    try fixture.externalEdit.write(to: receipt.files[0].recoveryURL)
    let remaining = await fixture.transaction().recoverPending()

    #expect(remaining.map(\.reason) == [.backupChanged])
    #expect(try Data(contentsOf: fixture.first) == fixture.updated)
    #expect(FileManager.default.fileExists(atPath: receipt.journalURL.path))
}

@Test func multiFileTransactionDefersAllWritesWhilePerformanceIsActive() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let gate = BatchWorkGate()
    gate.stop()
    let access = BatchFileAccess()

    await #expect(throws: CancellationError.self) {
        try await fixture.transaction(access).apply(fixture.writes, checkWorkAllowed: gate.check)
    }

    #expect(await access.replacements.isEmpty)
    #expect(try Data(contentsOf: fixture.first) == fixture.original)
    #expect(try Data(contentsOf: fixture.second) == fixture.original)
}

private func interruptedBatch(_ fixture: BatchFixture, _ access: BatchFileAccess, _ gate: BatchWorkGate) async throws
    -> ExternalLibraryMultiFileReceipt
{
    do {
        _ = try await fixture.transaction(access).apply(fixture.writes, checkWorkAllowed: gate.check)
        Issue.record("Expected the transaction to retain its recovery receipt.")
        throw BatchFixtureError.writeRejected
    } catch ExternalLibraryMultiFileTransactionError.recoveryRequired(let receipt) {
        return receipt
    }
}

private enum BatchFixtureError: Error, Equatable { case writeRejected }

private struct BatchFixture: Sendable {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let original = Data("original record".utf8)
    let updated = Data("updated record".utf8)
    let externalEdit = Data("external edit".utf8)
    var first: URL { root.appendingPathComponent("first.track") }
    var second: URL { root.appendingPathComponent("second.track") }
    var recovery: URL { root.appendingPathComponent("recovery", isDirectory: true) }

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try original.write(to: first)
        try original.write(to: second)
    }

    var writes: [ExternalLibraryMultiFileWrite] {
        [first, second].map { .init(targetURL: $0, expectedRevision: .init(data: original), replacement: updated) }
    }

    func transaction(_ access: any ExternalLibraryFileAccess = CoordinatedExternalLibraryFileAccess())
        -> ExternalLibraryMultiFileTransaction
    {
        .init(access: access, recoveryDirectory: recovery)
    }

    func cleanUp() { try? FileManager.default.removeItem(at: root) }
}

private final class BatchWorkGate: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    func stop() { lock.withLock { stopped = true } }
    func check() throws {
        if lock.withLock({ stopped }) { throw CancellationError() }
    }
}

private actor BatchFileAccess: ExternalLibraryFileAccess {
    private let access = CoordinatedExternalLibraryFileAccess()
    private let beforeReplace: @Sendable (URL) throws -> Void
    private let afterReplace: @Sendable (URL) throws -> Void
    private(set) var replacements: [URL] = []

    init(
        beforeReplace: @escaping @Sendable (URL) throws -> Void = { _ in },
        afterReplace: @escaping @Sendable (URL) throws -> Void = { _ in }
    ) {
        self.beforeReplace = beforeReplace
        self.afterReplace = afterReplace
    }

    func read(at url: URL) async throws -> Data { try await access.read(at: url) }
    func stage(_ data: Data) async throws -> URL { try await access.stage(data) }
    func discard(_ stagedURL: URL) async { await access.discard(stagedURL) }

    func commit(
        stagedURL: URL, to url: URL, expectedRevision: ExternalLibraryRevision, recoveryURL: URL
    ) async throws -> ExternalLibraryRevision {
        try await access.commit(
            stagedURL: stagedURL, to: url, expectedRevision: expectedRevision, recoveryURL: recoveryURL)
    }

    func restore(_ data: Data, to url: URL, expectedRevision: ExternalLibraryRevision) async throws {
        try beforeReplace(url)
        try await access.restore(data, to: url, expectedRevision: expectedRevision)
        replacements.append(url)
        try afterReplace(url)
    }
}
