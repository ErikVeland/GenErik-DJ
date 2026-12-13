import Foundation
import TDJCore
import os

extension CoordinatedExternalLibraryFileAccess {
    /// Keeps cancellation and the playback gate active through provider I/O and background parsing.
    static func withReadCheck<Value: Sendable>(
        _ checkWorkAllowed: @escaping ExternalLibrarySyncCheck,
        operation: @Sendable (@escaping ExternalLibrarySyncCheck) async throws -> Value
    ) async throws -> Value {
        try Task.checkCancellation()
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let check: ExternalLibrarySyncCheck = {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            try checkWorkAllowed()
        }
        return try await withTaskCancellationHandler {
            do {
                try check()
                let value = try await operation(check)
                try check()
                return value
            } catch let deferred as ExternalLibraryFileWorkDeferred {
                throw deferred.cause
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    func authoriseSelectedFiles(
        kind: ExternalLibraryKind, document: URL, mediaByNativeID: [String: URL], state: ExternalLibrarySyncState,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySyncState {
        try await Self.withReadCheck(checkWorkAllowed) { check in
            let links = try state.validatedTrackLinks()
            guard state.kind == kind, document.isFileURL,
                mediaByNativeID.allSatisfy({ links[$0.key] != nil && $0.value.isFileURL })
            else { throw ExternalLibrarySyncStoreError.invalidState }
            let selected = try await self.bookmark(at: document, checkWorkAllowed: check)
            var media: [String: ExternalLibraryProviderBookmark] = [:]
            for (id, url) in mediaByNativeID {
                media[id] = try await self.bookmark(at: url, checkWorkAllowed: check)
            }
            return try state.withProviderBookmarks(document: selected, mediaByNativeID: media)
        }
    }

    /// Resolves a saved location on a background worker without prompting or acquiring a scope.
    static func resolveBookmark(_ bookmark: ExternalLibraryProviderBookmark) -> URL? {
        var stale = false
        guard
            let url = try? URL(
                resolvingBookmarkData: bookmark.data,
                options: [.withoutUI, .withoutMounting, .withoutImplicitStartAccessing],
                bookmarkDataIsStale: &stale), !stale, bookmark.matches(url)
        else { return nil }
        return url
    }

    /// Leaves missing media unknown. A playback gate or cancellation still stops the entire read.
    func fingerprintIfAvailable(
        at url: URL, requireScope: Bool, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibraryRevision? {
        do {
            return try await fingerprint(at: url, requireScope: requireScope, checkWorkAllowed: checkWorkAllowed)
        } catch let deferred as ExternalLibraryFileWorkDeferred {
            throw deferred
        } catch {
            try checkWorkAllowed()
            return nil
        }
    }
}
