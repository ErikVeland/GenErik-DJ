import CryptoKit
import Foundation
import TDJCore
import os

protocol ExternalLibraryFileAccess: Sendable {
    func read(at url: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws -> Data
    func readForRecovery(at url: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws
        -> (data: Data, bookmark: Data?)
    func replace(
        _ data: Data, at url: URL, expectedRevision: ExternalLibraryRevision,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws
}

extension ExternalLibraryFileAccess {
    func readForRecovery(at url: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws
        -> (data: Data, bookmark: Data?)
    {
        (try await read(at: url, checkWorkAllowed: checkWorkAllowed), nil)
    }
}

struct ExternalLibraryFileCommitReceipt: Equatable, Sendable {
    let revision: ExternalLibraryRevision
    let recoveryURL: URL
}

enum ExternalLibraryFileAccessError: Error, Equatable, Sendable {
    case sourceChanged
    case sizeLimitExceeded
    case scopeUnavailable
}

/// The operation stopped at a gate check before it could change the provider file.
struct ExternalLibraryFileWorkDeferred: Error {
    let cause: any Error

    static func check(_ checkWorkAllowed: ExternalLibrarySyncCheck) throws {
        do { try checkWorkAllowed() } catch { throw Self(cause: error) }
    }
}

enum ExternalLibraryFilePayload {
    static let blockSize = 1_048_576

    /// Writes a private staging file and checks the work gate between blocks.
    static func write(_ data: Data, to url: URL, check: ExternalLibrarySyncCheck) throws {
        try check()
        guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        else { throw CocoaError(.fileWriteUnknown) }
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        for start in stride(from: data.startIndex, to: data.endIndex, by: blockSize) {
            try check()
            let end = start + min(blockSize, data.endIndex - start)
            try file.write(contentsOf: data[start..<end])
        }
        try check()
        try file.synchronize()
    }
}

/// Coordinates reads and revision-checked replacements through the file provider.
final class CoordinatedExternalLibraryFileAccess: ExternalLibraryFileAccess, Sendable {
    private let securityScope: SecurityScopedFileAccess
    private let files = BackgroundFileWork(label: "org.generikdj.external-library-sync")

    init(securityScope: SecurityScopedFileAccess = SecurityScopedFileAccess()) {
        self.securityScope = securityScope
    }

    func read(at url: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws -> Data {
        try await read(at: url, maximumBytes: nil, checkWorkAllowed: checkWorkAllowed)
    }

    func read(
        at url: URL, maximumBytes: Int?, requireScope: Bool = false, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws
        -> Data
    {
        try await withProviderAccess(to: url, requiresScope: requireScope, checkWorkAllowed: checkWorkAllowed) { check, _ in
            try Self.coordinatedRead(url, maximumBytes: maximumBytes, check: check)
        }
    }

    func bookmark(at url: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws
        -> ExternalLibraryProviderBookmark
    {
        try await withProviderAccess(to: url, requiresScope: true, checkWorkAllowed: checkWorkAllowed) { check, _ in
            let data = try url.bookmarkData(options: .minimalBookmark)
            try check()
            return .init(data: data, url: url)
        }
    }

    func fingerprint(
        at url: URL, requireScope: Bool = false, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws
        -> ExternalLibraryRevision
    {
        try await withProviderAccess(to: url, requiresScope: requireScope, checkWorkAllowed: checkWorkAllowed) { check, _ in
            try Self.coordinatedRead(url) { coordinatedURL in
                let before = try FileStamp(at: coordinatedURL)
                var hash = SHA256()
                var bytes = 0
                try Self.readChunks(at: coordinatedURL, check: check) { data in
                    guard data.count <= before.size - bytes else { throw ExternalLibraryFileAccessError.sourceChanged }
                    bytes += data.count
                    hash.update(data: data)
                }
                guard bytes == before.size, try FileStamp(at: coordinatedURL) == before else {
                    throw ExternalLibraryFileAccessError.sourceChanged
                }
                try check()
                return ExternalLibraryRevision(sha256: hash.finalize())
            }
        }
    }

    func readForRecovery(at url: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws
        -> (data: Data, bookmark: Data?)
    {
        try await withProviderAccess(to: url, checkWorkAllowed: checkWorkAllowed) { check, scoped in
            let original = try Self.coordinatedRead(url, check: check)
            let bookmark = try scoped ? url.bookmarkData(options: .minimalBookmark) : nil
            try check()
            return (original, bookmark)
        }
    }

    func replace(
        _ data: Data, at url: URL, expectedRevision: ExternalLibraryRevision,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws {
        try await withProviderAccess(to: url, checkWorkAllowed: checkWorkAllowed) { check, _ in
            try Self.coordinatedWrite(url) { coordinatedURL in
                try check()
                let files = FileManager.default
                let staging = try files.url(
                    for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: coordinatedURL, create: true)
                let replacement = staging.appendingPathComponent(coordinatedURL.lastPathComponent)
                var replacementInDoubt = false
                defer {
                    if !replacementInDoubt { try? files.removeItem(at: staging) }
                }
                try ExternalLibraryFilePayload.write(data, to: replacement, check: check)

                var hash = SHA256()
                try Self.readChunks(at: coordinatedURL, check: check) { hash.update(data: $0) }
                guard ExternalLibraryRevision(sha256: hash.finalize()) == expectedRevision else {
                    throw ExternalLibraryFileAccessError.sourceChanged
                }
                try check()
                // Keep the temporary directory if Foundation has to relocate the original on error.
                replacementInDoubt = true
                _ = try files.replaceItemAt(coordinatedURL, withItemAt: replacement)
                replacementInDoubt = false
            }
        }
    }

    private func withProviderAccess<Value: Sendable>(
        to url: URL, requiresScope: Bool = false, checkWorkAllowed: @escaping ExternalLibrarySyncCheck,
        operation: @escaping @Sendable (ExternalLibrarySyncCheck, Bool) throws -> Value
    ) async throws -> Value {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let check: ExternalLibrarySyncCheck = {
            try ExternalLibraryFileWorkDeferred.check {
                if cancelled.withLock({ $0 }) { throw CancellationError() }
                try checkWorkAllowed()
            }
        }
        return try await withTaskCancellationHandler {
            try check()
            return try await securityScope.withAccessStatus(to: url) { scoped in
                guard !requiresScope || scoped else {
                    try check()
                    throw ExternalLibraryFileAccessError.scopeUnavailable
                }
                return try await self.files.run {
                    Result {
                        try check()
                        return try operation(check, scoped)
                    }
                }.get()
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    private struct FileStamp: Equatable {
        let size: Int
        let modified: Date
        let fileNumber: UInt64
        let volumeNumber: UInt64

        init(at url: URL) throws {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                let size = attributes[.size] as? Int, size > 0,
                let modified = attributes[.modificationDate] as? Date,
                let fileNumber = attributes[.systemFileNumber] as? UInt64,
                let volumeNumber = attributes[.systemNumber] as? UInt64
            else { throw CocoaError(.fileReadUnknown) }
            self.size = size
            self.modified = modified
            self.fileNumber = fileNumber
            self.volumeNumber = volumeNumber
        }
    }

    private static func coordinatedRead(_ url: URL, maximumBytes: Int? = nil, check: ExternalLibrarySyncCheck) throws
        -> Data
    {
        try coordinatedRead(url) { coordinatedURL in
            var bytes = Data()
            try readChunks(at: coordinatedURL, check: check) { chunk in
                if let maximumBytes, chunk.count > maximumBytes - bytes.count {
                    throw ExternalLibraryFileAccessError.sizeLimitExceeded
                }
                bytes.append(chunk)
            }
            return bytes
        }
    }

    private static func coordinatedRead<Value>(_ url: URL, operation: (URL) throws -> Value) throws -> Value {
        var coordinationError: NSError?
        var readResult: Result<Value, any Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url, options: [], error: &coordinationError
        ) { coordinatedURL in
            readResult = Result { try operation(coordinatedURL) }
        }
        if let coordinationError { throw coordinationError }
        guard let readResult else { throw CocoaError(.fileReadUnknown) }
        return try readResult.get()
    }

    private static func readChunks(
        at url: URL, check: ExternalLibrarySyncCheck, consume: (Data) throws -> Void
    ) throws {
        try check()
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        while true {
            try check()
            guard let chunk = try file.read(upToCount: ExternalLibraryFilePayload.blockSize), !chunk.isEmpty else {
                break
            }
            try consume(chunk)
        }
        try check()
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
            proposal.writes.allSatisfy({
                $0.target == .external && $0.expectedRevision == proposal.externalRevision && Self.fieldsMatchRecord($0)
            })
        else { throw ExternalLibraryFileTransactionError.invalidProposal }

        try Task.checkCancellation()
        try checkWorkAllowed()
        let original: Data
        do {
            original = try await access.read(at: url, checkWorkAllowed: checkWorkAllowed)
        } catch let deferred as ExternalLibraryFileWorkDeferred {
            throw deferred.cause
        }
        guard ExternalLibraryRevision(data: original) == expectedRevision else {
            throw ExternalLibraryFileAccessError.sourceChanged
        }
        try Task.checkCancellation()
        try checkWorkAllowed()
        let prepared = try await files.run {
            Result {
                let before = try self.adapter.read(original)
                try checkWorkAllowed()
                let expected = try Self.expectedContents(before, applying: proposal.writes)
                try checkWorkAllowed()
                let updated = try self.adapter.write(proposal, to: original)
                try checkWorkAllowed()
                let after = try self.adapter.read(updated)
                guard before.kind == after.kind, before.libraryID == after.libraryID,
                    (try? ExternalLibrarySyncMerger.trackMap(after)) == expected.tracks,
                    (try? ExternalLibrarySyncMerger.playlistMap(after)) == expected.playlists
                else { throw ExternalLibraryFileTransactionError.readBackMismatch }
                return (data: updated, revision: ExternalLibraryRevision(data: updated))
            }
        }.get()

        // Read-back in the journal verifies the bytes already checked by the adapter.
        let receipt = try await journal.apply(
            [.init(targetURL: url, expectedRevision: expectedRevision, replacement: prepared.data)],
            checkWorkAllowed: checkWorkAllowed)
        return .init(revision: prepared.revision, recoveryURL: receipt.files[0].recoveryURL)
    }

    private static func fieldsMatchRecord(_ write: ExternalLibraryWriteProposal) -> Bool {
        let fields = write.fields
        switch write.itemIdentity {
        case .track:
            return fields.orderedTrackIDs == .unknown && fields.parentFolderID == .unknown
        case .playlist:
            return fields.key == .unknown && fields.beatGrid == .unknown && fields.cues == .unknown
                && fields.memoryMarks == .unknown
        }
    }

    private static func expectedContents(
        _ before: ExternalLibrarySnapshot, applying writes: [ExternalLibraryWriteProposal]
    ) throws -> (tracks: [ExternalTrackIdentity: ExternalLibraryTrackSnapshot],
                 playlists: [ExternalPlaylistIdentity: ExternalLibraryPlaylistSnapshot]) {
        var tracks = try ExternalLibrarySyncMerger.trackMap(before)
        var playlists = try ExternalLibrarySyncMerger.playlistMap(before)
        for write in writes {
            let fields = write.fields
            switch write.itemIdentity {
            case .track(let identity):
                guard var track = tracks[identity], case .value(let media) = track.mediaIdentity, !media.isEmpty
                else { throw ExternalLibraryFileTransactionError.invalidProposal }
                if fields.key != .unknown { track.key = fields.key }
                if fields.beatGrid != .unknown { track.beatGrid = fields.beatGrid }
                if fields.cues != .unknown { track.cues = fields.cues }
                if fields.memoryMarks != .unknown {
                    guard track.memoryMarks != .unknown else {
                        throw ExternalLibraryFileTransactionError.invalidProposal
                    }
                    track.memoryMarks = fields.memoryMarks
                }
                tracks[identity] = track
            case .playlist(let identity):
                guard var playlist = playlists[identity] else {
                    throw ExternalLibraryFileTransactionError.invalidProposal
                }
                let linkedMembers = ExternalLibrarySyncMerger.playlistOrderUsesLinkedTracks(
                    fields.orderedTrackIDs, replacing: playlist.orderedTrackIDs
                ) { nativeID in
                    let trackID = ExternalTrackIdentity(libraryID: identity.libraryID, nativeID: nativeID)
                    guard case .value(let media)? = tracks[trackID]?.mediaIdentity else { return false }
                    return !media.isEmpty
                }
                guard linkedMembers else { throw ExternalLibraryFileTransactionError.invalidProposal }
                if fields.parentFolderID != .unknown { playlist.parentFolderID = fields.parentFolderID }
                if fields.orderedTrackIDs != .unknown { playlist.orderedTrackIDs = fields.orderedTrackIDs }
                playlists[identity] = playlist
            }
        }

        return (tracks, playlists)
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
