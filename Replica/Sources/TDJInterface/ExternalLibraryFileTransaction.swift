import Foundation
import TDJCore

protocol ExternalLibraryFileAccess: Sendable {
    func read(at url: URL) async throws -> Data
    func replace(_ data: Data, at url: URL, expectedRevision: ExternalLibraryRevision) async throws
}

struct ExternalLibraryFileCommitReceipt: Equatable, Sendable {
    let revision: ExternalLibraryRevision
    let recoveryURL: URL
}

enum ExternalLibraryFileAccessError: Error, Equatable, Sendable {
    case sourceChanged
}

/// Coordinates reads and revision-checked replacements through the file provider.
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

    func replace(_ data: Data, at url: URL, expectedRevision: ExternalLibraryRevision) async throws {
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
    private let journal: ExternalLibraryMultiFileTransaction
    private let files = BackgroundFileWork(label: "org.generikdj.external-library-sync-adapter")

    init(
        access: any ExternalLibraryFileAccess,
        adapter: any ExternalLibraryAdapter,
        recoveryDirectory: URL
    ) {
        self.access = access
        self.adapter = adapter
        self.journal = ExternalLibraryMultiFileTransaction(access: access, recoveryDirectory: recoveryDirectory)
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
        guard proposal.conflicts.isEmpty, !proposal.writes.isEmpty,
            proposal.externalRevision == expectedRevision.digest,
            proposal.writes.allSatisfy({ $0.target == .external && $0.expectedRevision == proposal.externalRevision })
        else { throw ExternalLibraryFileTransactionError.invalidProposal }

        try Task.checkCancellation()
        try checkWorkAllowed()
        let original = try await access.read(at: url)
        guard ExternalLibraryRevision(data: original) == expectedRevision else {
            throw ExternalLibraryFileAccessError.sourceChanged
        }
        try Task.checkCancellation()
        try checkWorkAllowed()
        let prepared = try await files.run {
            Result {
                let before = try self.adapter.read(original)
                try checkWorkAllowed()
                let updated = try self.adapter.write(proposal, to: original)
                try checkWorkAllowed()
                let after = try self.adapter.read(updated)
                try Self.verifyStaged(proposal.writes, before: before, after: after)
                return (data: updated, revision: ExternalLibraryRevision(data: updated))
            }
        }.get()

        // Read-back in the journal verifies the bytes already checked by the adapter.
        let receipt = try await journal.apply(
            [.init(targetURL: url, expectedRevision: expectedRevision, replacement: prepared.data)],
            checkWorkAllowed: checkWorkAllowed)
        return .init(revision: prepared.revision, recoveryURL: receipt.files[0].recoveryURL)
    }

    private static func verifyStaged(
        _ writes: [ExternalLibraryWriteProposal], before: ExternalLibrarySnapshot, after: ExternalLibrarySnapshot
    ) throws {
        var tracks = try ExternalLibrarySyncMerger.trackMap(before)
        var playlists = try ExternalLibrarySyncMerger.playlistMap(before)
        for write in writes {
            let fields = write.fields
            switch write.itemIdentity {
            case .track(let identity):
                guard var track = tracks[identity] else { throw ExternalLibraryFileTransactionError.invalidProposal }
                if fields.key != .unknown { track.key = fields.key }
                if fields.beatGrid != .unknown { track.beatGrid = fields.beatGrid }
                if fields.cues != .unknown { track.cues = fields.cues }
                tracks[identity] = track
            case .playlist(let identity):
                guard var playlist = playlists[identity] else {
                    throw ExternalLibraryFileTransactionError.invalidProposal
                }
                if fields.parentFolderID != .unknown { playlist.parentFolderID = fields.parentFolderID }
                if fields.orderedTrackIDs != .unknown { playlist.orderedTrackIDs = fields.orderedTrackIDs }
                playlists[identity] = playlist
            }
        }

        guard before.kind == after.kind, before.libraryID == after.libraryID,
            (try? ExternalLibrarySyncMerger.trackMap(after)) == tracks,
            (try? ExternalLibrarySyncMerger.playlistMap(after)) == playlists
        else { throw ExternalLibraryFileTransactionError.readBackMismatch }
    }
}

enum ExternalLibraryFileTransactionError: Error, Equatable, LocalizedError, Sendable {
    case invalidProposal
    case readBackMismatch

    var errorDescription: String? {
        switch self {
        case .invalidProposal: "The external library sync proposal is invalid."
        case .readBackMismatch: "The library update did not pass read-back verification."
        }
    }
}
