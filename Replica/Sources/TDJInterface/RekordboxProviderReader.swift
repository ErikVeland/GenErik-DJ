import Foundation
import TDJCore
import os

/// Reads an existing export and verifies the media supplied for reviewed links.
struct RekordboxProviderReader: Sendable {
    private let access: CoordinatedExternalLibraryFileAccess
    private let work = BackgroundFileWork(label: "org.generikdj.rekordbox-read")

    init(access: CoordinatedExternalLibraryFileAccess = .init()) {
        self.access = access
    }

    func read(
        at xmlURL: URL, state: ExternalLibrarySyncState, library: LibrarySnapshot, mediaURLs: [String: URL],
        keyNotation: KeyNotation? = nil, completeHotCueExport: Bool = false, completeMemoryMarkExport: Bool = false,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySnapshot {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let check: ExternalLibrarySyncCheck = {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            try checkWorkAllowed()
        }
        return try await withTaskCancellationHandler {
            do {
                try check()
                guard state.kind == .rekordbox else { throw ExternalLibrarySyncStoreError.invalidState }
                let links = try state.validatedTrackLinks()
                let bytes = try await access.read(
                    at: xmlURL, maximumBytes: RekordboxXMLDocument.maximumBytes, checkWorkAllowed: check)
                let document = try await work.run {
                    Result { try RekordboxXMLDocument.read(bytes, checkWorkAllowed: check) }
                }.get()
                var media: [String: ExternalLibraryRevision] = [:]
                for track in document.tracks {
                    try check()
                    guard let id = track.id, let link = links[String(id)],
                        link.matches(externalLocation: track.location),
                        let url = mediaURLs[track.location], url.isFileURL
                    else { continue }
                    do {
                        media[track.location] = try await access.fingerprint(at: url, checkWorkAllowed: check)
                    } catch let deferred as ExternalLibraryFileWorkDeferred {
                        throw deferred
                    } catch {
                        // The reader leaves fields that depend on this media unknown.
                        try check()
                    }
                }
                let revisions = media
                let snapshot = try await work.run {
                    Result {
                        try check()
                        return try RekordboxXMLReader(
                            state: state, library: library, keyNotation: keyNotation,
                            completeHotCueExport: completeHotCueExport,
                            completeMemoryMarkExport: completeMemoryMarkExport
                        ) { revisions[$0] }.read(document, checkWorkAllowed: check)
                    }
                }.get()
                try check()
                return snapshot
            } catch let deferred as ExternalLibraryFileWorkDeferred {
                throw deferred.cause
            } catch ExternalLibraryFileAccessError.sizeLimitExceeded {
                throw RekordboxXMLReadError.limitExceeded
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }
}
