import Foundation
import TDJCore
import Testing
import os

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

@Test(arguments: [false, true])
func multiFileTransactionRecoversFromTheSelectedFileBookmark(bookmarkMoved: Bool) async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
    let receipt: ExternalLibraryMultiFileReceipt
    do {
        _ = try await fixture.transaction(access).apply([fixture.writes[0]]) {
            if try Data(contentsOf: fixture.first) == fixture.updated { throw WaveformWorkPaused() }
        }
        Issue.record("Expected recovery after the replacement.")
        return
    } catch ExternalLibraryMultiFileTransactionError.recoveryRequired(let pending) {
        receipt = pending
    }
    #expect(try Data(contentsOf: fixture.first) == fixture.updated)

    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: receipt.journalURL))
    var journal = try #require(json as? [String: Any])
    var entries = try #require(journal["entries"] as? [[String: Any]])
    let encodedBookmark = try #require(entries[0]["recoveryBookmark"] as? String)
    let bookmark = try #require(Data(base64Encoded: encodedBookmark))
    var stale = false
    let selected = try URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
    #expect(selected.standardizedFileURL == fixture.first.standardizedFileURL)

    if bookmarkMoved {
        try fixture.updated.write(to: fixture.second)
        let moved = try fixture.second.bookmarkData(options: .minimalBookmark)
        entries[0]["recoveryBookmark"] = moved.base64EncodedString()
        journal["entries"] = entries
        try JSONSerialization.data(withJSONObject: journal).write(to: receipt.journalURL, options: .atomic)
    }

    let unresolved = await fixture.transaction().recoverPending()
    if bookmarkMoved {
        #expect(unresolved.map(\.reason) == [.targetChanged])
        #expect(try Data(contentsOf: fixture.first) == fixture.updated)
        #expect(try Data(contentsOf: fixture.second) == fixture.updated)
        #expect(try Data(contentsOf: receipt.files[0].recoveryURL) == fixture.original)
    } else {
        #expect(unresolved.isEmpty)
        #expect(try Data(contentsOf: fixture.first) == fixture.original)
    }
}

@Test(arguments: [false, true])
func multiFileTransactionVerifiesRollbackReadBack(hasNewerEdit: Bool) async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let stopped = BatchWorkGate()
    let interrupted = BatchFileAccess(afterReplace: { _ in
        stopped.stop()
        throw BatchFixtureError.writeRejected
    })
    let receipt = try await interruptedBatch(fixture, interrupted, stopped)
    let providerBytes = hasNewerEdit ? fixture.externalEdit : fixture.updated
    let access = BatchFileAccess(afterReplace: { url in
        try providerBytes.write(to: url, options: .atomic)
    })

    let remaining = await fixture.transaction(access).recoverPending()

    #expect(remaining.map(\.targetURL) == [fixture.first])
    let reason: ExternalLibraryRecoveryItem.Reason = hasNewerEdit ? .targetChanged : .readBackMismatch
    #expect(remaining.map(\.reason) == [reason])
    #expect(try Data(contentsOf: receipt.files[0].recoveryURL) == fixture.original)
    #expect(try Data(contentsOf: fixture.first) == providerBytes)
    let retried = await fixture.transaction().recoverPending()
    if hasNewerEdit {
        #expect(retried.map(\.reason) == [.targetChanged])
        #expect(try Data(contentsOf: fixture.first) == fixture.externalEdit)
    } else {
        #expect(retried.isEmpty)
        #expect(try Data(contentsOf: fixture.first) == fixture.original)
    }
    #expect(try Data(contentsOf: fixture.second) == fixture.original)
}

@Test func multiFileTransactionDefersRollbackReadBackWhenPlaybackStarts() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let stopped = BatchWorkGate()
    let interrupted = BatchFileAccess(afterReplace: { _ in
        stopped.stop()
        throw BatchFixtureError.writeRejected
    })
    _ = try await interruptedBatch(fixture, interrupted, stopped)
    let gate = BatchWorkGate()
    let access = BatchFileAccess(afterReplace: { _ in gate.stop() })

    let remaining = await fixture.transaction(access).recoverPending(checkWorkAllowed: gate.check)

    #expect(remaining.map(\.reason) == [.deferred])
    #expect(try Data(contentsOf: fixture.first) == fixture.original)
    #expect(await fixture.transaction().recoverPending().isEmpty)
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

@Test func multiFileTransactionRechecksGateAfterProviderReadWait() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let gate = BatchWorkGate()
    let access = fixture.access(at: fixture.first, onRequest: 1, perform: gate.stop)
    try FileManager.default.removeItem(at: fixture.first)

    await #expect(throws: CancellationError.self) {
        try await fixture.transaction(access).apply(fixture.writes, checkWorkAllowed: gate.check)
    }
    #expect(try Data(contentsOf: fixture.second) == fixture.original)
    #expect(await fixture.transaction().recoverPending().isEmpty)
}

@Test(arguments: [false, true])
func coordinatedLibraryFileAccessYieldsDuringRead(replacing: Bool) async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let original = Data(repeating: 0x5a, count: 3 * 1_048_576 + 17)
    try original.write(to: fixture.first)
    let checks = OSAllocatedUnfairLock(initialState: 0)
    let pauseAt = replacing ? 9 : 5
    let access = CoordinatedExternalLibraryFileAccess()
    let check: ExternalLibrarySyncCheck = {
        let count = checks.withLock { count in
            count += 1
            return count
        }
        if count >= pauseAt { throw WaveformWorkPaused() }
    }
    let revision = ExternalLibraryRevision(data: original)

    do {
        if replacing {
            try await access.replace(fixture.updated, at: fixture.first, expectedRevision: revision, checkWorkAllowed: check)
        } else {
            _ = try await access.read(at: fixture.first, checkWorkAllowed: check)
        }
        Issue.record("Expected the read to stop when playback starts.")
    } catch let deferred as ExternalLibraryFileWorkDeferred {
        #expect(deferred.cause is WaveformWorkPaused)
    }

    #expect(try Data(contentsOf: fixture.first) == original)
    #expect(try await access.read(at: fixture.first, checkWorkAllowed: {}) == original)
    try await access.replace(fixture.updated, at: fixture.first, expectedRevision: revision, checkWorkAllowed: {})
    #expect(try Data(contentsOf: fixture.first) == fixture.updated)
}

@Test(arguments: [false, true])
func coordinatedLibraryFileAccessStopsDuringStaging(protectPlayback: Bool) async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let replacement = Data(repeating: 0x5a, count: 3 * 1_048_576 + 17)
    try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: fixture.first.path)
    let checks = OSAllocatedUnfairLock(initialState: 0)
    let access = CoordinatedExternalLibraryFileAccess()
    let check: ExternalLibrarySyncCheck = {
        let count = checks.withLock { count in
            count += 1
            return count
        }
        if count == 8 {
            if protectPlayback { throw WaveformWorkPaused() }
            try fixture.externalEdit.write(to: fixture.first)
        }
    }

    do {
        try await access.replace(
            replacement, at: fixture.first, expectedRevision: .init(data: fixture.original), checkWorkAllowed: check)
        Issue.record("Expected the staged replacement to stop before it changed the source.")
    } catch let deferred as ExternalLibraryFileWorkDeferred {
        #expect(protectPlayback && deferred.cause is WaveformWorkPaused)
    } catch ExternalLibraryFileAccessError.sourceChanged {
        #expect(!protectPlayback)
    }

    let retained = protectPlayback ? fixture.original : fixture.externalEdit
    try #require(Data(contentsOf: fixture.first) == retained)
    try await access.replace(
        replacement, at: fixture.first, expectedRevision: .init(data: retained), checkWorkAllowed: {})
    #expect(try Data(contentsOf: fixture.first) == replacement)
    let attributes = try FileManager.default.attributesOfItem(atPath: fixture.first.path)
    #expect(attributes[.posixPermissions] as? Int == 0o640)
}

@Test func multiFileTransactionPausesDuringJournalPayloadStaging() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let access = BatchFileAccess()
    let transaction = fixture.transaction(access)
    let replacement = Data(repeating: 0x5a, count: 3 * 1_048_576 + 17)
    let write = ExternalLibraryMultiFileWrite(
        targetURL: fixture.first, expectedRevision: .init(data: fixture.original), replacement: replacement)

    await #expect(throws: WaveformWorkPaused.self) {
        try await transaction.apply([write]) {
            let manager = FileManager.default
            guard let journals = try? manager.contentsOfDirectory(at: fixture.recovery, includingPropertiesForKeys: nil)
            else { return }
            if journals.contains(where: { journal in
                let staged = journal.appendingPathComponent("0.stage.partial")
                guard let size = try? staged.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return false }
                return size > 0
            }) { throw WaveformWorkPaused() }
        }
    }

    #expect(await access.replacements.isEmpty)
    try #require(Data(contentsOf: fixture.first) == fixture.original)
    let journals = try FileManager.default.contentsOfDirectory(at: fixture.recovery, includingPropertiesForKeys: nil)
    let aborted = try #require(journals.first)
    #expect(try Data(contentsOf: aborted.appendingPathComponent("0.backup")) == fixture.original)
    #expect(!FileManager.default.fileExists(atPath: aborted.appendingPathComponent("0.stage.partial").path))
    #expect(await transaction.recoverPending().isEmpty)
    _ = try await transaction.apply([write])
    #expect(try Data(contentsOf: fixture.first) == replacement)
}

@Test(arguments: [false, true])
func multiFileTransactionRechecksGateAfterProviderWriteWait(pauseAfterFirstWrite: Bool) async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let gate = BatchWorkGate()
    let target = pauseAfterFirstWrite ? fixture.second : fixture.first
    let access = fixture.access(at: target, onRequest: 2, perform: gate.stop)

    do {
        _ = try await fixture.transaction(access).apply(fixture.writes, checkWorkAllowed: gate.check)
        Issue.record("Expected the provider wait to defer the replacement.")
    } catch is CancellationError {
        #expect(!pauseAfterFirstWrite)
    } catch ExternalLibraryMultiFileTransactionError.recoveryRequired(let receipt) {
        #expect(pauseAfterFirstWrite)
        #expect(receipt.unresolved.map(\.targetURL) == [fixture.first])
        #expect(receipt.unresolved.map(\.reason) == [.deferred])
    }

    #expect(try Data(contentsOf: target) == fixture.original)
    #expect(await fixture.transaction().recoverPending(checkWorkAllowed: gate.check).count == (pauseAfterFirstWrite ? 1 : 0))
    #expect(await fixture.transaction().recoverPending().isEmpty)
    #expect(try Data(contentsOf: fixture.first) == fixture.original)
    #expect(try Data(contentsOf: fixture.second) == fixture.original)
}

@Test func multiFileTransactionRechecksGateAfterProviderRollbackWait() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let initialGate = BatchWorkGate()
    let interrupted = BatchFileAccess(afterReplace: { _ in
        initialGate.stop()
        throw BatchFixtureError.writeRejected
    })
    _ = try await interruptedBatch(fixture, interrupted, initialGate)
    let recoveryGate = BatchWorkGate()
    let access = fixture.access(at: fixture.first, onRequest: 2, perform: recoveryGate.stop)

    let unresolved = await fixture.transaction(access).recoverPending(checkWorkAllowed: recoveryGate.check)

    #expect(unresolved.map(\.reason) == [.deferred])
    #expect(try Data(contentsOf: fixture.first) == fixture.updated)
    #expect(await fixture.transaction().recoverPending().isEmpty)
    #expect(try Data(contentsOf: fixture.first) == fixture.original)
}

@Test(.timeLimit(.minutes(1))) func multiFileTransactionRechecksGateAfterProviderCancellation() async throws {
    let fixture = try BatchFixture()
    defer { fixture.cleanUp() }
    let entering = AsyncStream<Void>.makeStream()
    let finish = DispatchSemaphore(value: 0)
    let access = fixture.access(at: fixture.first, onRequest: 2) {
        entering.continuation.yield(())
        _ = finish.wait(timeout: .now() + 10)
    }
    let task = Task {
        defer { entering.continuation.finish() }
        return try await fixture.transaction(access).apply(fixture.writes)
    }
    for await _ in entering.stream { break }
    task.cancel()
    finish.signal()

    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try Data(contentsOf: fixture.first) == fixture.original)
    #expect(await fixture.transaction().recoverPending().isEmpty)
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

    func access(at target: URL, onRequest request: Int, perform action: @escaping @Sendable () -> Void)
        -> CoordinatedExternalLibraryFileAccess
    {
        let requests = OSAllocatedUnfairLock(initialState: 0)
        return CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { url in
            if url == target {
                let pause = requests.withLock { count in
                    count += 1
                    return count == request
                }
                if pause { action() }
            }
            return false
        }))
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

    func read(at url: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws -> Data {
        try await access.read(at: url, checkWorkAllowed: checkWorkAllowed)
    }
    func replace(
        _ data: Data, at url: URL, expectedRevision: ExternalLibraryRevision,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws {
        try beforeReplace(url)
        try await access.replace(data, at: url, expectedRevision: expectedRevision, checkWorkAllowed: checkWorkAllowed)
        replacements.append(url)
        try afterReplace(url)
    }
}
