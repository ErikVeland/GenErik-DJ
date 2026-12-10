import Foundation
import TDJCore

protocol ExternalLibraryFileAccess: Sendable {
    func read(at url: URL) async throws -> Data
    func stage(_ data: Data) async throws -> URL
    func commit(
        stagedURL: URL, to url: URL, expectedRevision: ExternalLibraryRevision, recoveryURL: URL
    ) async throws -> ExternalLibraryRevision
    func restore(_ data: Data, to url: URL, expectedRevision: ExternalLibraryRevision) async throws
    func discard(_ stagedURL: URL) async
}

struct ExternalLibraryFileCommitReceipt: Equatable, Sendable {
    let revision: ExternalLibraryRevision
    let recoveryURL: URL
}

enum ExternalLibraryFileAccessError: Error, Equatable, Sendable {
    case sourceChanged
    case recoveryFailed
}

/// Coordinates file-provider access and keeps staged bytes in the app's temporary directory.
final class CoordinatedExternalLibraryFileAccess: ExternalLibraryFileAccess, Sendable {
    private let securityScope: SecurityScopedFileAccess
    private let files = BackgroundFileWork(label: "org.generikdj.external-library-sync")

    init(securityScope: SecurityScopedFileAccess = SecurityScopedFileAccess()) {
        self.securityScope = securityScope
    }

    func read(at url: URL) async throws -> Data {
        try await securityScope.withAccess(to: url) {
            let result = await self.files.run { Result { try Self.coordinatedRead(url) } }
            return try result.get()
        }
    }

    func stage(_ data: Data) async throws -> URL {
        let result = await files.run {
            Result {
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("external-library-sync-\(UUID().uuidString).stage")
                try data.write(to: url, options: .atomic)
                return url
            }
        }
        return try result.get()
    }

    func commit(
        stagedURL: URL, to url: URL, expectedRevision: ExternalLibraryRevision, recoveryURL: URL
    ) async throws -> ExternalLibraryRevision {
        try await securityScope.withAccess(to: url) {
            let result = await self.files.run {
                Result {
                    let replacement = try Data(contentsOf: stagedURL)
                    try FileManager.default.createDirectory(
                        at: recoveryURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try Self.coordinatedWrite(url) { coordinatedURL in
                        let current = try Data(contentsOf: coordinatedURL)
                        guard ExternalLibraryRevision(data: current) == expectedRevision else {
                            throw ExternalLibraryFileAccessError.sourceChanged
                        }
                        try current.write(to: recoveryURL, options: .atomic)
                        do {
                            try replacement.write(to: coordinatedURL, options: .atomic)
                        } catch {
                            do {
                                try current.write(to: coordinatedURL, options: .atomic)
                            } catch {
                                throw ExternalLibraryFileAccessError.recoveryFailed
                            }
                            throw error
                        }
                    }
                    return ExternalLibraryRevision(data: replacement)
                }
            }
            return try result.get()
        }
    }

    func restore(_ data: Data, to url: URL, expectedRevision: ExternalLibraryRevision) async throws {
        try await securityScope.withAccess(to: url) {
            let result = await self.files.run {
                Result {
                    try Self.coordinatedWrite(url) { coordinatedURL in
                        let current = try Data(contentsOf: coordinatedURL)
                        guard ExternalLibraryRevision(data: current) == expectedRevision else {
                            throw ExternalLibraryFileAccessError.sourceChanged
                        }
                        try data.write(to: coordinatedURL, options: .atomic)
                    }
                }
            }
            try result.get()
        }
    }

    func discard(_ stagedURL: URL) async {
        await files.run { try? FileManager.default.removeItem(at: stagedURL) }
    }

    private static func coordinatedRead(_ url: URL) throws -> Data {
        var coordinationError: NSError?
        var readResult: Result<Data, any Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url, options: [], error: &coordinationError
        ) { coordinatedURL in
            readResult = Result { try Data(contentsOf: coordinatedURL) }
        }
        if let coordinationError { throw coordinationError }
        guard let readResult else { throw CocoaError(.fileReadUnknown) }
        return try readResult.get()
    }

    private static func coordinatedWrite(_ url: URL, operation: (URL) throws -> Void) throws {
        var coordinationError: NSError?
        var writeResult: Result<Void, any Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(
            writingItemAt: url, options: .forReplacing, error: &coordinationError
        ) { coordinatedURL in
            writeResult = Result { try operation(coordinatedURL) }
        }
        if let coordinationError { throw coordinationError }
        guard let writeResult else { throw CocoaError(.fileWriteUnknown) }
        try writeResult.get()
    }
}

final class ExternalLibraryFileTransaction: Sendable {
    private let access: any ExternalLibraryFileAccess
    private let adapter: any ExternalLibraryAdapter
    private let recoveryDirectory: URL
    private let files = BackgroundFileWork(label: "org.generikdj.external-library-sync-adapter")

    init(
        access: any ExternalLibraryFileAccess,
        adapter: any ExternalLibraryAdapter,
        recoveryDirectory: URL
    ) {
        self.access = access
        self.adapter = adapter
        self.recoveryDirectory = recoveryDirectory
    }

    func commit(
        _ proposal: ExternalLibrarySyncProposal,
        to url: URL,
        expectedRevision: ExternalLibraryRevision,
        checkWorkAllowed: @escaping @Sendable () throws -> Void = {}
    ) async throws -> ExternalLibraryRevision {
        try await commitWithReceipt(
            proposal, to: url, expectedRevision: expectedRevision, checkWorkAllowed: checkWorkAllowed
        ).revision
    }

    func commitWithReceipt(
        _ proposal: ExternalLibrarySyncProposal,
        to url: URL,
        expectedRevision: ExternalLibraryRevision,
        checkWorkAllowed: @escaping @Sendable () throws -> Void = {}
    ) async throws -> ExternalLibraryFileCommitReceipt {
        let externalWrites = proposal.writes.filter { $0.target == .external }
        guard !externalWrites.isEmpty, externalWrites.count == proposal.writes.count,
            proposal.externalRevision == expectedRevision.digest,
            externalWrites.allSatisfy({ $0.expectedRevision == proposal.externalRevision })
        else { throw ExternalLibraryFileTransactionError.invalidProposal }

        try Task.checkCancellation()
        try checkWorkAllowed()
        let original = try await access.read(at: url)
        guard ExternalLibraryRevision(data: original) == expectedRevision else {
            throw ExternalLibraryFileAccessError.sourceChanged
        }
        try Task.checkCancellation()
        try checkWorkAllowed()
        let externalProposal = ExternalLibrarySyncProposal(
            localRevision: proposal.localRevision, externalRevision: proposal.externalRevision,
            writes: externalWrites, conflicts: proposal.conflicts)
        let updated = try await files.run {
            Result { try self.adapter.write(externalProposal, to: original) }
        }.get()

        try Task.checkCancellation()
        try checkWorkAllowed()
        let staged = try await access.stage(updated)
        let recoveryURL = recoveryDirectory.appendingPathComponent(
            "\(expectedRevision.digest)-\(UUID().uuidString).backup", isDirectory: false)
        var committedRevision: ExternalLibraryRevision?
        do {
            try Task.checkCancellation()
            try checkWorkAllowed()
            let revision: ExternalLibraryRevision
            do {
                revision = try await access.commit(
                    stagedURL: staged, to: url, expectedRevision: expectedRevision, recoveryURL: recoveryURL)
            } catch ExternalLibraryFileAccessError.recoveryFailed {
                throw ExternalLibraryFileTransactionError.rollbackFailed(recoveryURL: recoveryURL)
            }
            committedRevision = revision
            try Task.checkCancellation()
            try checkWorkAllowed()
            let readBack = try await access.read(at: url)
            guard ExternalLibraryRevision(data: readBack) == revision else {
                throw ExternalLibraryFileAccessError.sourceChanged
            }
            try Task.checkCancellation()
            try checkWorkAllowed()
            let snapshot = try await files.run { Result { try self.adapter.read(readBack) } }.get()
            guard Self.contains(externalWrites, in: snapshot) else {
                throw ExternalLibraryFileTransactionError.readBackMismatch
            }
            await access.discard(staged)
            return .init(revision: revision, recoveryURL: recoveryURL)
        } catch {
            await access.discard(staged)
            // A recovery failure must be visible. Never replace a source that changed after our commit.
            if let committedRevision {
                do {
                    try await access.restore(original, to: url, expectedRevision: committedRevision)
                } catch {
                    throw ExternalLibraryFileTransactionError.rollbackFailed(recoveryURL: recoveryURL)
                }
            }
            throw error
        }
    }

    private static func contains(
        _ writes: [ExternalLibraryWriteProposal], in snapshot: ExternalLibrarySnapshot
    ) -> Bool {
        for write in writes {
            switch write.itemIdentity {
            case .track(let identity):
                guard let track = snapshot.tracks.first(where: { $0.identity == identity }) else { return false }
                if write.fields.key != .unknown, track.key != write.fields.key { return false }
                if write.fields.beatGrid != .unknown, track.beatGrid != write.fields.beatGrid { return false }
                if write.fields.cues != .unknown, track.cues != write.fields.cues { return false }
            case .playlist(let identity):
                guard let playlist = snapshot.playlists.first(where: { $0.identity == identity }) else { return false }
                if write.fields.parentFolderID != .unknown, playlist.parentFolderID != write.fields.parentFolderID {
                    return false
                }
                if write.fields.orderedTrackIDs != .unknown, playlist.orderedTrackIDs != write.fields.orderedTrackIDs {
                    return false
                }
            }
        }
        return true
    }
}

enum ExternalLibraryFileTransactionError: Error, Equatable, LocalizedError, Sendable {
    case invalidProposal
    case readBackMismatch
    case rollbackFailed(recoveryURL: URL)

    var errorDescription: String? {
        switch self {
        case .invalidProposal: "The external library sync proposal is invalid."
        case .readBackMismatch: "The library update did not pass read-back verification."
        case .rollbackFailed(let recoveryURL):
            "The library could not be restored. The recovery copy is at \(recoveryURL.path)."
        }
    }
}
