import Foundation
import TDJCore
import os

enum RekordboxProviderAccessError: LocalizedError, Equatable {
    case savedExportUnavailable

    var errorDescription: String? { "Select the rekordbox export again." }
}

/// Reads an existing export and verifies the media supplied for reviewed links.
struct RekordboxProviderReader: Sendable {
    private struct ReadResult: Sendable {
        let snapshot: ExternalLibrarySnapshot
        let mapping: RekordboxPlaylistIdentityCapture.Mapping?
    }

    private let access: CoordinatedExternalLibraryFileAccess
    private let work = BackgroundFileWork(label: "org.generikdj.rekordbox-read")

    init(access: CoordinatedExternalLibraryFileAccess = .init()) {
        self.access = access
    }

    func readDocument(
        at url: URL, requireScope: Bool, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> RekordboxXMLDocument {
        let bytes = try await access.read(
            at: url, maximumBytes: RekordboxXMLDocument.maximumBytes, requireScope: requireScope,
            checkWorkAllowed: checkWorkAllowed)
        return try await work.run {
            Result { try RekordboxXMLDocument.read(bytes, checkWorkAllowed: checkWorkAllowed) }
        }.get()
    }

    func authoriseSelectedFiles(
        export: URL, mediaByNativeID: [String: URL], state: ExternalLibrarySyncState,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySyncState {
        try Task.checkCancellation()
        try checkWorkAllowed()
        let links = try state.validatedTrackLinks()
        guard state.kind == .rekordbox, export.isFileURL,
            mediaByNativeID.allSatisfy({ links[$0.key] != nil && $0.value.isFileURL })
        else { throw ExternalLibrarySyncStoreError.invalidState }

        do {
            let document = try await access.bookmark(at: export, checkWorkAllowed: checkWorkAllowed)
            var media: [String: ExternalLibraryProviderBookmark] = [:]
            for (id, url) in mediaByNativeID {
                media[id] = try await access.bookmark(at: url, checkWorkAllowed: checkWorkAllowed)
            }
            try Task.checkCancellation()
            try checkWorkAllowed()
            return try state.withProviderBookmarks(document: document, mediaByNativeID: media)
        } catch let deferred as ExternalLibraryFileWorkDeferred {
            throw deferred.cause
        }
    }

    func readSaved(
        state: ExternalLibrarySyncState, library: LibrarySnapshot, keyNotation: KeyNotation? = nil,
        completeHotCueExport: Bool = false, completeMemoryMarkExport: Bool = false,
        playlistIdentityCaptureURL: URL? = nil, linkingPlaylistID: String? = nil,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySnapshot {
        try await readSavedResult(
            state: state, library: library, keyNotation: keyNotation, completeHotCueExport: completeHotCueExport,
            completeMemoryMarkExport: completeMemoryMarkExport, playlistIdentityCaptureURL: playlistIdentityCaptureURL,
            linkingPlaylistID: linkingPlaylistID, checkWorkAllowed: checkWorkAllowed
        ).snapshot
    }

    func readSavedPlaylists(
        state: ExternalLibrarySyncState, library: LibrarySnapshot, reportURL: URL,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> (ExternalLibrarySnapshot, RekordboxPlaylistIdentityCapture.Mapping) {
        let result = try await readSavedResult(
            state: state, library: library, playlistIdentityCaptureURL: reportURL, checkWorkAllowed: checkWorkAllowed)
        guard let mapping = result.mapping else { throw RekordboxPlaylistIdentityError.invalidCapture }
        return (result.snapshot, mapping)
    }

    private func readSavedResult(
        state: ExternalLibrarySyncState, library: LibrarySnapshot, keyNotation: KeyNotation? = nil,
        completeHotCueExport: Bool = false, completeMemoryMarkExport: Bool = false,
        playlistIdentityCaptureURL: URL?, linkingPlaylistID: String? = nil,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ReadResult {
        let xmlURL = try await savedExportURL(state: state, checkWorkAllowed: checkWorkAllowed)
        do {
            return try await read(
                at: xmlURL, state: state, library: library, keyNotation: keyNotation,
                completeHotCueExport: completeHotCueExport, completeMemoryMarkExport: completeMemoryMarkExport,
                playlistIdentityCaptureURL: playlistIdentityCaptureURL, linkingPlaylistID: linkingPlaylistID,
                requireScope: true, resolveMediaURL: { link, _ in link.providerBookmark.flatMap(Self.resolve) },
                checkWorkAllowed: checkWorkAllowed)
        } catch ExternalLibraryFileAccessError.scopeUnavailable {
            throw RekordboxProviderAccessError.savedExportUnavailable
        }
    }

    /// Inspects the verified records before requesting media reads for a chosen playlist.
    func inspectSavedPlaylistIdentities(
        state: ExternalLibrarySyncState, reportURL: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> RekordboxPlaylistIdentityCapture.Mapping {
        let xmlURL = try await savedExportURL(state: state, checkWorkAllowed: checkWorkAllowed)
        do {
            let document = try await readDocument(at: xmlURL, requireScope: true, checkWorkAllowed: checkWorkAllowed)
            let mapping = try await playlistMapping(
                from: reportURL, document: document, state: state, requireScope: true,
                checkWorkAllowed: checkWorkAllowed)
            try Task.checkCancellation()
            try checkWorkAllowed()
            return mapping
        } catch let deferred as ExternalLibraryFileWorkDeferred {
            throw deferred.cause
        } catch ExternalLibraryFileAccessError.scopeUnavailable {
            throw RekordboxProviderAccessError.savedExportUnavailable
        } catch ExternalLibraryFileAccessError.sizeLimitExceeded {
            throw RekordboxXMLReadError.limitExceeded
        }
    }

    func read(
        at xmlURL: URL, state: ExternalLibrarySyncState, library: LibrarySnapshot, mediaURLs: [String: URL],
        keyNotation: KeyNotation? = nil, completeHotCueExport: Bool = false, completeMemoryMarkExport: Bool = false,
        playlistIdentityCaptureURL: URL? = nil,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySnapshot {
        try await read(
            at: xmlURL, state: state, library: library, keyNotation: keyNotation,
            completeHotCueExport: completeHotCueExport, completeMemoryMarkExport: completeMemoryMarkExport,
            playlistIdentityCaptureURL: playlistIdentityCaptureURL, linkingPlaylistID: nil,
            requireScope: false, resolveMediaURL: { _, location in mediaURLs[location] },
            checkWorkAllowed: checkWorkAllowed
        ).snapshot
    }

    private func read(
        at xmlURL: URL, state: ExternalLibrarySyncState, library: LibrarySnapshot, keyNotation: KeyNotation?,
        completeHotCueExport: Bool, completeMemoryMarkExport: Bool, playlistIdentityCaptureURL: URL?,
        linkingPlaylistID: String?, requireScope: Bool,
        resolveMediaURL: @escaping @Sendable (ExternalLibraryTrackLink, String) -> URL?,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ReadResult {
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
                let document = try await readDocument(at: xmlURL, requireScope: requireScope, checkWorkAllowed: check)
                let mapping: RekordboxPlaylistIdentityCapture.Mapping?
                if let playlistIdentityCaptureURL {
                    mapping = try await playlistMapping(
                        from: playlistIdentityCaptureURL, document: document, state: state, requireScope: requireScope,
                        checkWorkAllowed: check)
                } else {
                    mapping = nil
                }
                let selectedMedia: Set<String>? =
                    if let linkingPlaylistID {
                        try await work.run {
                            Result {
                                for playlist in document.playlists {
                                    try check()
                                    if mapping?.playlists[playlist.path]?.nativeID == linkingPlaylistID {
                                        return Set(playlist.trackLocations)
                                    }
                                }
                                throw RekordboxPlaylistIdentityError.unverifiedRecord
                            }
                        }.get()
                    } else {
                        nil
                    }
                var media: [String: ExternalLibraryRevision] = [:]
                for track in document.tracks {
                    try check()
                    guard selectedMedia?.contains(track.location) ?? true,
                        let id = track.id, let link = links[String(id)],
                        link.matches(externalLocation: track.location),
                        let url = await work.run({ resolveMediaURL(link, track.location) }), url.isFileURL
                    else { continue }
                    do {
                        media[track.location] = try await access.fingerprint(
                            at: url, requireScope: requireScope, checkWorkAllowed: check)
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
                        let linkedIDs = Set(state.collectionLinks?.playlists.map(\.identity.nativeID) ?? [])
                        return try RekordboxXMLReader(
                            state: state, library: library, keyNotation: keyNotation,
                            completeHotCueExport: completeHotCueExport,
                            completeMemoryMarkExport: completeMemoryMarkExport,
                            playlistID: { path in
                                guard let id = mapping?.playlists[path]?.nativeID, linkedIDs.contains(id) else {
                                    return nil
                                }
                                return id
                            }, folderID: { mapping?.folders[$0]?.nativeID }
                        ) { revisions[$0] }.read(document, checkWorkAllowed: check)
                    }
                }.get()
                try check()
                return .init(snapshot: snapshot, mapping: mapping)
            } catch let deferred as ExternalLibraryFileWorkDeferred {
                throw deferred.cause
            } catch ExternalLibraryFileAccessError.sizeLimitExceeded {
                throw RekordboxXMLReadError.limitExceeded
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    private func savedExportURL(
        state: ExternalLibrarySyncState, checkWorkAllowed: ExternalLibrarySyncCheck
    ) async throws -> URL {
        try Task.checkCancellation()
        try checkWorkAllowed()
        guard state.kind == .rekordbox else { throw ExternalLibrarySyncStoreError.invalidState }
        guard let bookmark = state.documentBookmark else { throw RekordboxProviderAccessError.savedExportUnavailable }
        let resolved = await work.run { Self.resolve(bookmark) }
        try Task.checkCancellation()
        try checkWorkAllowed()
        guard let resolved else { throw RekordboxProviderAccessError.savedExportUnavailable }
        return resolved
    }

    private func playlistMapping(
        from url: URL, document: RekordboxXMLDocument, state: ExternalLibrarySyncState, requireScope: Bool,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> RekordboxPlaylistIdentityCapture.Mapping {
        guard url.isFileURL else { throw RekordboxPlaylistIdentityError.invalidCapture }
        do {
            let bytes = try await access.read(
                at: url, maximumBytes: RekordboxXMLDocument.maximumBytes, requireScope: requireScope,
                checkWorkAllowed: checkWorkAllowed)
            return try await work.run {
                Result {
                    try checkWorkAllowed()
                    return try RekordboxPlaylistIdentityCapture.read(bytes).mapping(
                        for: document, state: state, checkWorkAllowed: checkWorkAllowed)
                }
            }.get()
        } catch ExternalLibraryFileAccessError.scopeUnavailable {
            throw RekordboxPlaylistIdentityError.captureUnavailable
        } catch ExternalLibraryFileAccessError.sizeLimitExceeded {
            throw RekordboxPlaylistIdentityError.invalidCapture
        }
    }

    private static func resolve(_ bookmark: ExternalLibraryProviderBookmark) -> URL? {
        var stale = false
        guard
            let url = try? URL(
                resolvingBookmarkData: bookmark.data,
                options: [.withoutUI, .withoutMounting, .withoutImplicitStartAccessing],
                bookmarkDataIsStale: &stale), !stale, bookmark.matches(url)
        else { return nil }
        return url
    }
}
