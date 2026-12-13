import Foundation
import TDJCore

enum TraktorProProviderAccessError: LocalizedError, Equatable {
    case savedCollectionUnavailable

    var errorDescription: String? { "Select the Traktor Pro collection again." }
}

/// Reads a selected Traktor Pro collection and verifies media for its existing links.
struct TraktorProProviderReader: Sendable {
    private let access: CoordinatedExternalLibraryFileAccess
    private let work = BackgroundFileWork(label: "org.generikdj.traktor-pro-read")

    init(access: CoordinatedExternalLibraryFileAccess = .init()) {
        self.access = access
    }

    func inspect(_ url: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws -> TraktorProNMLDocument
    {
        try await CoordinatedExternalLibraryFileAccess.withReadCheck(checkWorkAllowed) { check in
            try await readDocument(at: url, checkWorkAllowed: check)
        }
    }

    func authoriseSelectedFiles(
        collection: URL, mediaByNativeID: [String: URL], state: ExternalLibrarySyncState,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySyncState {
        try await access.authoriseSelectedFiles(
            kind: .traktorPro, document: collection, mediaByNativeID: mediaByNativeID,
            state: state, checkWorkAllowed: checkWorkAllowed)
    }

    func inspectSavedPlaylists(
        state: ExternalLibrarySyncState, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> TraktorProNMLDocument {
        try await CoordinatedExternalLibraryFileAccess.withReadCheck(checkWorkAllowed) { check in
            let url = try await savedCollectionURL(state: state, checkWorkAllowed: check)
            return try await readDocument(at: url, includePlaylists: true, checkWorkAllowed: check)
        }
    }

    func readSaved(
        state: ExternalLibrarySyncState, library: LibrarySnapshot, completeHotCueExport: Bool = false,
        completeMemoryMarkExport: Bool = false, includePlaylists: Bool = false,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySnapshot {
        try await CoordinatedExternalLibraryFileAccess.withReadCheck(checkWorkAllowed) { check in
            let url = try await savedCollectionURL(state: state, checkWorkAllowed: check)
            let links = try state.validatedTrackLinks()
            let document = try await readDocument(at: url, includePlaylists: includePlaylists, checkWorkAllowed: check)
            var media: [String: ExternalLibraryRevision] = [:]
            for record in document.records {
                try check()
                guard let id = record.nativeID, let link = links[id],
                    link.matches(externalLocation: record.locationKey),
                    let bookmark = link.providerBookmark,
                    let url = await work.run({ CoordinatedExternalLibraryFileAccess.resolveBookmark(bookmark) })
                else { continue }
                media[record.locationKey] = try await access.fingerprintIfAvailable(
                    at: url, requireScope: true, checkWorkAllowed: check)
            }
            let revisions = media
            return try await work.run {
                Result {
                    try check()
                    return try TraktorProNMLReader(
                        state: state, library: library, completeHotCueExport: completeHotCueExport,
                        completeMemoryMarkExport: completeMemoryMarkExport
                    ) { revisions[$0] }.read(document, checkWorkAllowed: check)
                }
            }.get()
        }
    }

    private func savedCollectionURL(
        state: ExternalLibrarySyncState, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> URL {
        guard state.kind == .traktorPro else { throw ExternalLibrarySyncStoreError.invalidState }
        guard let bookmark = state.documentBookmark,
            let url = await work.run({ CoordinatedExternalLibraryFileAccess.resolveBookmark(bookmark) })
        else { throw TraktorProProviderAccessError.savedCollectionUnavailable }
        try checkWorkAllowed()
        return url
    }

    private func readDocument(
        at url: URL, includePlaylists: Bool = false, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> TraktorProNMLDocument {
        guard url.isFileURL else { throw TraktorProProviderAccessError.savedCollectionUnavailable }
        do {
            let bytes = try await access.read(
                at: url, maximumBytes: TraktorNMLReadLimits().maximumBytes, requireScope: true,
                checkWorkAllowed: checkWorkAllowed)
            return try await work.run {
                Result {
                    try TraktorProNMLDocument.read(
                        bytes, includePlaylists: includePlaylists, checkWorkAllowed: checkWorkAllowed)
                }
            }.get()
        } catch ExternalLibraryFileAccessError.scopeUnavailable {
            throw TraktorProProviderAccessError.savedCollectionUnavailable
        } catch ExternalLibraryFileAccessError.sizeLimitExceeded {
            throw TraktorNMLReadError.limitExceeded
        }
    }
}
