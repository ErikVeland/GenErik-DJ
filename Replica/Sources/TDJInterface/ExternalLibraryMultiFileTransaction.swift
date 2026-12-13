import Foundation
import TDJCore
import os

struct ExternalLibraryMultiFileWrite: Sendable {
    let targetURL: URL
    let expectedRevision: ExternalLibraryRevision
    let replacement: Data
}

struct ExternalLibraryMultiFileReceipt: Equatable, Sendable {
    struct File: Equatable, Sendable {
        let targetURL: URL
        let recoveryURL: URL
    }

    let journalURL: URL
    let files: [File]
    let unresolved: [ExternalLibraryRecoveryItem]
}

struct ExternalLibraryRecoveryItem: Equatable, Sendable {
    enum Reason: Equatable, Sendable {
        case deferred, targetChanged, fileUnavailable, backupChanged, journalUnavailable, readBackMismatch
    }

    let journalURL: URL
    let targetURL: URL?
    let recoveryURL: URL?
    let reason: Reason
}

enum ExternalLibraryMultiFileTransactionError: Error, Equatable, LocalizedError, Sendable {
    case invalidTargets
    case busy
    case journalUnavailable(URL)
    case readBackMismatch
    case recoveryRequired(ExternalLibraryMultiFileReceipt)

    var errorDescription: String? {
        switch self {
        case .invalidTargets: "Select distinct external library files."
        case .busy: "Wait for the current library file operation to finish."
        case .journalUnavailable(let url): "Cannot read the recovery journal at \(url.path)."
        case .readBackMismatch: "Cannot verify the saved library files."
        case .recoveryRequired(let receipt): "Open the recovery journal at \(receipt.journalURL.path)."
        }
    }
}

/// Records replacement intent before each file change so recovery can resume after app interruption.
final class ExternalLibraryMultiFileTransaction: Sendable {
    private struct Journal: Codable, Sendable {
        enum Phase: String, Codable, Sendable { case pending, committed, restored }

        struct Entry: Codable, Sendable {
            let target: URL
            let original: ExternalLibraryRevision
            let proposed: ExternalLibraryRevision
            var recoveryBookmark: Data?
            var attempted = false
        }

        var version = 1
        let id: UUID
        var phase: Phase = .pending
        var entries: [Entry]
    }

    private static let reservations = OSAllocatedUnfairLock(initialState: Set<String>())
    private let access: any ExternalLibraryFileAccess
    private let root: URL
    private let files = BackgroundFileWork(label: "org.generikdj.external-library-recovery")

    init(access: any ExternalLibraryFileAccess, recoveryDirectory: URL) {
        self.access = access
        self.root = recoveryDirectory.resolvingSymlinksInPath().standardizedFileURL
    }

    func apply(
        _ writes: [ExternalLibraryMultiFileWrite], checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws -> ExternalLibraryMultiFileReceipt {
        try Self.check(checkWorkAllowed)
        guard validTargets(writes.map(\.targetURL)) else {
            throw ExternalLibraryMultiFileTransactionError.invalidTargets
        }
        guard reserve() else { throw ExternalLibraryMultiFileTransactionError.busy }
        defer { release() }

        for directory in try await journalDirectories() {
            try Self.check(checkWorkAllowed)
            let journal = try await load(directory)
            guard journal.phase != .pending else {
                let unresolved = pendingItems(journal, reason: .deferred)
                throw ExternalLibraryMultiFileTransactionError.recoveryRequired(receipt(journal, unresolved))
            }
        }

        var entries = [Journal.Entry]()
        for write in writes {
            try Self.check(checkWorkAllowed)
            entries.append(
                .init(
                    target: write.targetURL, original: write.expectedRevision,
                    proposed: await revision(of: write.replacement)))
        }
        var journal = Journal(id: UUID(), entries: entries)
        try Self.check(checkWorkAllowed)
        try await begin(journal)

        do {
            for index in writes.indices {
                let entry = journal.entries[index]
                try Self.check(checkWorkAllowed)
                let (original, bookmark) = try await access.readForRecovery(at: entry.target, checkWorkAllowed: checkWorkAllowed)
                try Self.check(checkWorkAllowed)
                guard await revision(of: original) == entry.original else {
                    throw ExternalLibraryFileAccessError.sourceChanged
                }
                try Self.check(checkWorkAllowed)
                try await storePayload(original, at: backupURL(journal.id, index), checkWorkAllowed: checkWorkAllowed)
                try Self.check(checkWorkAllowed)
                try await storePayload(writes[index].replacement, at: stageURL(journal.id, index),
                                       checkWorkAllowed: checkWorkAllowed)
                if let bookmark {
                    journal.entries[index].recoveryBookmark = bookmark
                    journal.version = 2
                }
            }

            for index in journal.entries.indices {
                let entry = journal.entries[index]
                if entry.original == entry.proposed { continue }
                try Self.check(checkWorkAllowed)
                let replacement = try await data(at: stageURL(journal.id, index))
                guard await revision(of: replacement) == entry.proposed else {
                    throw ExternalLibraryMultiFileTransactionError.readBackMismatch
                }
                try Self.check(checkWorkAllowed)
                journal.entries[index].attempted = true
                try await save(journal)
                do {
                    try await access.replace(
                        replacement, at: entry.target, expectedRevision: entry.original, checkWorkAllowed: checkWorkAllowed)
                } catch {
                    if error is ExternalLibraryFileWorkDeferred || (error as? ExternalLibraryFileAccessError) == .sourceChanged {
                        journal.entries[index].attempted = false
                        try await save(journal)
                    }
                    throw error
                }
                try await verify(entry, checkWorkAllowed: checkWorkAllowed)
            }

            // An external edit can arrive after a file passes its first read-back.
            for entry in journal.entries {
                try await verify(entry, checkWorkAllowed: checkWorkAllowed)
            }

            try Self.check(checkWorkAllowed)
            journal.phase = .committed
            try await save(journal)
            await discardStaging(journal)
            return receipt(journal, [])
        } catch {
            journal.phase = .pending
            let unresolved = await restore(journal, checkWorkAllowed: checkWorkAllowed)
            guard unresolved.isEmpty else {
                throw ExternalLibraryMultiFileTransactionError.recoveryRequired(receipt(journal, unresolved))
            }
            if let deferred = error as? ExternalLibraryFileWorkDeferred { throw deferred.cause }
            throw error
        }
    }

    func recoverPending(checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}) async -> [ExternalLibraryRecoveryItem] {
        guard reserve() else { return [.init(journalURL: root, targetURL: nil, recoveryURL: nil, reason: .deferred)] }
        defer { release() }
        let directories: [URL]
        do { directories = try await journalDirectories() } catch {
            return [journalIssue(root)]
        }
        var unresolved = [ExternalLibraryRecoveryItem]()
        for directory in directories {
            do {
                let journal = try await load(directory)
                if journal.phase == .pending {
                    unresolved += await restore(journal, checkWorkAllowed: checkWorkAllowed)
                }
            } catch { unresolved.append(journalIssue(directory.appendingPathComponent("journal.json"))) }
        }
        return unresolved
    }

    private func verify(_ entry: Journal.Entry, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws {
        try Self.check(checkWorkAllowed)
        let verified = try await access.read(at: entry.target, checkWorkAllowed: checkWorkAllowed)
        try Self.check(checkWorkAllowed)
        guard await revision(of: verified) == entry.proposed else {
            throw ExternalLibraryMultiFileTransactionError.readBackMismatch
        }
    }

    private func restore(_ original: Journal, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async
        -> [ExternalLibraryRecoveryItem]
    {
        let check: ExternalLibrarySyncCheck = {
            try ExternalLibraryFileWorkDeferred.check { try Self.check(checkWorkAllowed) }
        }
        var journal = original
        var unresolved = [ExternalLibraryRecoveryItem]()
        for index in journal.entries.indices.reversed() where journal.entries[index].attempted {
            let entry = journal.entries[index]
            let backup = backupURL(journal.id, index)
            let reason: ExternalLibraryRecoveryItem.Reason
            do {
                try check()
                let target = try await recoveryTarget(entry, check: check)
                let current = try await access.read(at: target, checkWorkAllowed: checkWorkAllowed)
                try check()
                let currentRevision = await revision(of: current)
                if currentRevision == entry.proposed {
                    let data = try await data(at: backup)
                    guard await revision(of: data) == entry.original else {
                        unresolved.append(item(journal, index, .backupChanged))
                        continue
                    }
                    try check()
                    try await access.replace(
                        data, at: target, expectedRevision: entry.proposed, checkWorkAllowed: checkWorkAllowed)
                    try check()
                    let readBack = try await access.read(at: target, checkWorkAllowed: checkWorkAllowed)
                    try check()
                    let restoredRevision = await revision(of: readBack)
                    guard restoredRevision == entry.original else {
                        let mismatch: ExternalLibraryRecoveryItem.Reason =
                            restoredRevision == entry.proposed ? .readBackMismatch : .targetChanged
                        unresolved.append(item(journal, index, mismatch))
                        continue
                    }
                } else if currentRevision != entry.original {
                    unresolved.append(item(journal, index, .targetChanged))
                    continue
                }
                journal.entries[index].attempted = false
                do { try await save(journal) } catch {
                    unresolved.append(journalIssue(journalURL(journal.id)))
                }
                continue
            } catch is ExternalLibraryFileWorkDeferred {
                reason = .deferred
            } catch ExternalLibraryFileAccessError.sourceChanged {
                reason = .targetChanged
            } catch {
                reason = .fileUnavailable
            }
            unresolved.append(item(journal, index, reason))
        }

        if unresolved.isEmpty {
            journal.phase = .restored
            do {
                try await save(journal)
                await discardStaging(journal)
            } catch { unresolved.append(journalIssue(journalURL(journal.id))) }
        }
        return unresolved
    }

    private func recoveryTarget(_ entry: Journal.Entry, check: ExternalLibrarySyncCheck) async throws -> URL {
        guard let bookmark = entry.recoveryBookmark else { return entry.target }
        let resolved = try await files.run {
            Result {
                var stale = false
                return try URL(
                    resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting, .withoutImplicitStartAccessing],
                    bookmarkDataIsStale: &stale)
            }
        }.get()
        try check()
        // Replacement can make the bookmark stale. Require the recorded path and verify the bytes.
        guard resolved.isFileURL, resolved.standardizedFileURL.path == entry.target.standardizedFileURL.path else {
            throw ExternalLibraryFileAccessError.sourceChanged
        }
        return resolved
    }

    private func validTargets(_ targets: [URL]) -> Bool {
        let paths = targets.map { $0.resolvingSymlinksInPath().standardizedFileURL.path }
        return !targets.isEmpty && targets.allSatisfy(\.isFileURL) && Set(paths).count == targets.count
            && paths.allSatisfy { $0 != root.path && !$0.hasPrefix(root.path + "/") }
    }

    private func reserve() -> Bool { Self.reservations.withLock { $0.insert(root.path).inserted } }
    private func release() { _ = Self.reservations.withLock { $0.remove(root.path) } }

    private static func check(_ checkWorkAllowed: ExternalLibrarySyncCheck) throws {
        try Task.checkCancellation()
        try checkWorkAllowed()
    }

    private func journalDirectories() async throws -> [URL] {
        try await files.run {
            Result {
                try FileManager.default.createDirectory(at: self.root, withIntermediateDirectories: true)
                return try FileManager.default.contentsOfDirectory(at: self.root, includingPropertiesForKeys: nil)
                    .filter { UUID(uuidString: $0.lastPathComponent) != nil }
                    .sorted { $0.lastPathComponent < $1.lastPathComponent }
            }
        }.get()
    }

    private func load(_ directory: URL) async throws -> Journal {
        let url = directory.appendingPathComponent("journal.json")
        do {
            let journal = try JSONDecoder().decode(Journal.self, from: await data(at: url))
            guard (1...2).contains(journal.version), journal.id == UUID(uuidString: directory.lastPathComponent),
                validTargets(journal.entries.map(\.target))
            else { throw ExternalLibraryMultiFileTransactionError.journalUnavailable(url) }
            return journal
        } catch { throw ExternalLibraryMultiFileTransactionError.journalUnavailable(url) }
    }

    private func save(_ journal: Journal) async throws {
        try await store(JSONEncoder().encode(journal), at: journalURL(journal.id))
    }

    private func begin(_ journal: Journal) async throws {
        let data = try JSONEncoder().encode(journal)
        let destination = directory(journal.id)
        let staging = destination.appendingPathExtension("preparing")
        try await files.run {
            Result {
                try FileManager.default.createDirectory(
                    at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                do {
                    try data.write(to: staging.appendingPathComponent("journal.json"), options: .atomic)
                    try FileManager.default.moveItem(at: staging, to: destination)
                } catch {
                    try? FileManager.default.removeItem(at: staging)
                    throw error
                }
            }
        }.get()
    }

    private func store(_ data: Data, at url: URL) async throws {
        try await files.run {
            Result {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
            }
        }.get()
    }

    private func storePayload(_ data: Data, at url: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let check: ExternalLibrarySyncCheck = {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            try checkWorkAllowed()
        }
        try await withTaskCancellationHandler {
            try await files.run {
                Result {
                    let temporary = url.appendingPathExtension("partial")
                    defer { try? FileManager.default.removeItem(at: temporary) }
                    try ExternalLibraryFilePayload.write(data, to: temporary, check: check)
                    try check()
                    try FileManager.default.moveItem(at: temporary, to: url)
                }
            }.get()
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    private func data(at url: URL) async throws -> Data {
        try await files.run { Result { try Data(contentsOf: url) } }.get()
    }

    private func revision(of data: Data) async -> ExternalLibraryRevision {
        await files.run { ExternalLibraryRevision(data: data) }
    }

    private func discardStaging(_ journal: Journal) async {
        for index in journal.entries.indices {
            let staged = stageURL(journal.id, index)
            let backup = backupURL(journal.id, index)
            await files.run {
                for url in [staged, staged.appendingPathExtension("partial"), backup.appendingPathExtension("partial")] {
                    try? FileManager.default.removeItem(at: url)
                }
            }
        }
    }

    private func receipt(_ journal: Journal, _ unresolved: [ExternalLibraryRecoveryItem])
        -> ExternalLibraryMultiFileReceipt
    {
        .init(
            journalURL: journalURL(journal.id),
            files: journal.entries.indices.map { index in
                .init(targetURL: journal.entries[index].target, recoveryURL: backupURL(journal.id, index))
            }, unresolved: unresolved)
    }

    private func pendingItems(_ journal: Journal, reason: ExternalLibraryRecoveryItem.Reason)
        -> [ExternalLibraryRecoveryItem]
    {
        journal.entries.indices.filter { journal.entries[$0].attempted }.map { item(journal, $0, reason) }
    }

    private func item(_ journal: Journal, _ index: Int, _ reason: ExternalLibraryRecoveryItem.Reason)
        -> ExternalLibraryRecoveryItem
    {
        .init(
            journalURL: journalURL(journal.id), targetURL: journal.entries[index].target,
            recoveryURL: backupURL(journal.id, index), reason: reason)
    }

    private func journalIssue(_ url: URL) -> ExternalLibraryRecoveryItem {
        .init(journalURL: url, targetURL: nil, recoveryURL: nil, reason: .journalUnavailable)
    }

    private func directory(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    private func journalURL(_ id: UUID) -> URL { directory(id).appendingPathComponent("journal.json") }
    private func backupURL(_ id: UUID, _ index: Int) -> URL { directory(id).appendingPathComponent("\(index).backup") }
    private func stageURL(_ id: UUID, _ index: Int) -> URL { directory(id).appendingPathComponent("\(index).stage") }
}
