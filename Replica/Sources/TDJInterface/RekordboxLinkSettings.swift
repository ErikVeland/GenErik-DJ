import Foundation
import TDJCore

@MainActor struct RekordboxLinkSettings {
    private static let fileWork = BackgroundFileWork(label: "org.generikdj.rekordbox-link-settings")
    private let model: ReplicaModel
    private let links: RekordboxLinkSetup
    private let reader: RekordboxProviderReader

    init(model: ReplicaModel, links: RekordboxLinkSetup = .init(), reader: RekordboxProviderReader = .init()) {
        self.model = model
        self.links = links
        self.reader = reader
    }

    func inspect(_ url: URL) async throws -> RekordboxExportSelection {
        try await links.inspect(url, checkWorkAllowed: checkIdle())
    }

    func savedLinks() async throws -> [ExternalLibrarySavedLink] {
        let check = try checkIdle()
        let directory = storeDirectory
        return try await Self.fileWork.run {
            Result {
                try ExternalLibrarySyncStore(root: directory).savedLinks(kind: .rekordbox, checkWorkAllowed: check)
            }
        }.get()
    }

    func prepare(
        _ selection: RekordboxExportSelection, mediaByNativeID: [String: URL],
        coverage: ExternalLibraryCueCoverage = .init()
    ) async throws
        -> RekordboxLinkReview
    {
        let workspace = try await model.service
        let library = await workspace.snapshot()
        let check = try checkIdle()
        let preview = try await links.prepare(
            export: selection.url, mediaByNativeID: mediaByNativeID, library: library, performance: model.performance,
            completeHotCueExport: coverage.hotCues, completeMemoryMarkExport: coverage.memoryMarks,
            checkWorkAllowed: check)
        guard preview.exportRevision == selection.revision else { throw RekordboxLinkSetupError.staleReview }
        return preview
    }

    func save(_ preview: RekordboxLinkReview) async throws {
        let workspace = try await model.service
        let store = try await syncStore()
        let library = await workspace.snapshot()
        let check = try checkIdle()
        _ = try await links.save(
            preview, in: store, library: library, performance: model.performance, checkWorkAllowed: check)
    }

    func inspectPlaylistLinks(libraryID: String, reportURL: URL) async throws -> RekordboxPlaylistLinkSelection {
        let check = try checkIdle()
        let store = try await syncStore()
        let state = try await loadSavedState(libraryID: libraryID, in: store, checkWorkAllowed: check)
        let mapping = try await reader.inspectSavedPlaylistIdentities(
            state: state, reportURL: reportURL, checkWorkAllowed: check)
        return try await model.collectionPlaylists.withSavedCollection(checkWorkAllowed: check) { collection, verify in
            try .init(
                reportURL: reportURL, state: state, collection: collection, mapping: mapping, checkWorkAllowed: verify)
        }
    }

    func savePlaylistLink(
        _ selection: RekordboxPlaylistLinkSelection, kind: RekordboxPlaylistLinkSelection.Kind,
        nativeID: String, localID: UUID
    ) async throws {
        let check = try checkIdle()
        let staged = try await Self.fileWork.run {
            Result {
                try check()
                return try selection.adding(kind: kind, nativeID: nativeID, localID: localID)
            }
        }.get()
        let external: ExternalLibrarySnapshot?
        switch kind {
        case .folder:
            let mapping = try await reader.inspectSavedPlaylistIdentities(
                state: staged, reportURL: selection.reportURL, checkWorkAllowed: check)
            guard mapping.exportRevision == selection.exportRevision,
                mapping.folders.values.contains(where: { $0.nativeID == nativeID })
            else { throw ExternalLibraryPlaylistLinkError.staleReview }
            external = nil
        case .playlist:
            let service = try await model.service
            let saved = try await reader.readSaved(
                state: staged, library: await service.snapshot(), playlistIdentityCaptureURL: selection.reportURL,
                linkingPlaylistID: nativeID, checkWorkAllowed: check)
            guard saved.sourceRevision == selection.exportRevision else {
                throw ExternalLibraryPlaylistLinkError.staleReview
            }
            external = saved
        }

        _ = try checkIdle()
        let workspace = model.store
        let store = try await syncStore()
        try await model.collectionPlaylists.withSavedCollection(checkWorkAllowed: check) { collection, verify in
            guard collection == selection.collection else { throw ExternalLibraryPlaylistLinkError.staleReview }
            let state: ExternalLibrarySyncState
            if let external {
                let library = try workspace.load(includeWaveforms: false)
                let identity = ExternalPlaylistIdentity(libraryID: staged.libraryID, nativeID: nativeID)
                state = try ExternalLibraryLocalPlaylistSync(state: staged).establishAgreement(
                    for: identity, external: external, library: library, savedCollection: collection,
                    checkWorkAllowed: verify)
            } else {
                state = staged
            }
            do {
                try store.save(state, replacing: selection.state, checkWorkAllowed: verify)
            } catch ExternalLibrarySyncStoreError.staleState {
                throw ExternalLibraryPlaylistLinkError.staleReview
            }
        }
    }

    func reviewGrids(libraryID: String) async throws -> ExternalLibrarySettingsReview {
        try await reviewPreparation(libraryID: libraryID, keyNotation: nil)
    }

    func reviewKeys(libraryID: String, notation: KeyNotation) async throws -> ExternalLibrarySettingsReview {
        try await reviewPreparation(libraryID: libraryID, keyNotation: notation)
    }

    private func reviewPreparation(libraryID: String, keyNotation: KeyNotation?) async throws
        -> ExternalLibrarySettingsReview
    {
        let check = try checkIdle()
        let store = try await syncStore()
        let review = try await model.reviewSavedRekordboxPreparation(
            libraryID: libraryID, in: store, using: reader, keyNotation: keyNotation, checkWorkAllowed: check)
        return try await describeReview(.preparation(review), checkWorkAllowed: check)
    }

    func reviewCues(libraryID: String, coverage: ExternalLibraryCueCoverage) async throws
        -> ExternalLibrarySettingsReview
    {
        guard coverage.includesCues else { throw ExternalLibrarySettingsReviewError.coverageRequired }
        let check = try checkIdle()
        let store = try await syncStore()
        let review = try await model.reviewSavedRekordboxCues(
            libraryID: libraryID, in: store, using: reader, completeHotCueExport: coverage.hotCues,
            completeMemoryMarkExport: coverage.memoryMarks, checkWorkAllowed: check)
        return try await describeReview(.cues(review), checkWorkAllowed: check)
    }

    func reviewPlaylists(libraryID: String, reportURL: URL) async throws -> ExternalLibrarySettingsReview {
        let check = try checkIdle()
        let store = try await syncStore()
        let state = try await loadSavedState(libraryID: libraryID, in: store, checkWorkAllowed: check)
        guard state.collectionLinks?.playlists.isEmpty == false else {
            throw ExternalLibraryLocalPlaylistSyncError.linksUnavailable
        }
        let workspace = try await model.service
        let library = BackgroundOwnedValue(await workspace.snapshot())
        let (external, mapping) = try await reader.readSavedPlaylists(
            state: state, library: library.withValue { $0 }, reportURL: reportURL, checkWorkAllowed: check)
        _ = try checkIdle()
        return try await model.collectionPlaylists.withSavedCollection(checkWorkAllowed: check) { collection, verify in
            guard try store.load(kind: state.kind, libraryID: state.libraryID) == state else {
                throw ExternalLibraryLocalPlaylistSyncError.staleReview
            }
            return try library.withValue { library in
                Result {
                    let folderPaths = Dictionary(
                        uniqueKeysWithValues: try mapping.folders.map { path, identity in
                            try verify()
                            return (identity.nativeID, path)
                        })
                    let review = try ExternalLibraryPlaylistReview(
                        state: state, store: store, reportURL: reportURL, external: external,
                        vendorFolderPaths: folderPaths,
                        library: library, collection: collection, checkWorkAllowed: verify)
                    return try ExternalLibrarySettingsReview(
                        source: .playlists(review), library: library, checkWorkAllowed: verify)
                }
            }.get()
        }
    }

    func apply(_ review: ExternalLibrarySettingsReview) async throws {
        guard review.conflicts.isEmpty else { throw ExternalLibrarySettingsReviewError.unresolvedConflicts }
        guard !review.hasUnlinkedDestination else { throw ExternalLibraryLocalPlaylistSyncError.unverifiedFolder }
        guard review.canApply else { return }
        try await apply(review, acceptingConflict: nil)
    }

    func useRekordboxValue(for id: Int, in review: ExternalLibrarySettingsReview) async throws {
        guard review.conflicts.indices.contains(id), review.conflicts[id].canUseExternal else {
            throw ExternalLibrarySettingsReviewError.conflictValueUnavailable
        }
        try await apply(review, acceptingConflict: id)
    }

    private func apply(_ review: ExternalLibrarySettingsReview, acceptingConflict index: Int?) async throws {
        let check = try checkIdle()
        switch review.source {
        case .preparation(let preparation):
            try await model.applyReviewedRekordboxPreparation(
                preparation, using: reader, acceptingConflict: index, checkWorkAllowed: check)
        case .cues(let cue):
            try await model.applyReviewedRekordboxCues(
                cue, using: reader, acceptingConflict: index, checkWorkAllowed: check)
        case .playlists(let playlists):
            guard let reportURL = playlists.reportURL else { throw ExternalLibraryLocalPlaylistSyncError.staleReview }
            let workspace = try await model.service
            try await model.applyReviewedLocalPlaylistEdits(
                playlists.proposal, state: playlists.state, in: playlists.store, acceptingConflict: index,
                readExternal: { [reader] verify in
                    try await reader.readSaved(
                        state: playlists.state, library: await workspace.snapshot(),
                        playlistIdentityCaptureURL: reportURL, checkWorkAllowed: verify)
                }, checkWorkAllowed: check)
        }
    }

    private func describeReview(
        _ source: ExternalLibrarySettingsReview.Source, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySettingsReview {
        let workspace = try await model.service
        let library = BackgroundOwnedValue(await workspace.snapshot())
        return try await Self.fileWork.run {
            library.withValue { library in
                Result {
                    try ExternalLibrarySettingsReview(
                        source: source, library: library, checkWorkAllowed: checkWorkAllowed)
                }
            }
        }.get()
    }

    private func syncStore() async throws -> ExternalLibrarySyncStore {
        let directory = storeDirectory
        return try await Self.fileWork.run { Result { try ExternalLibrarySyncStore(root: directory) } }.get()
    }

    private func loadSavedState(
        libraryID: String, in store: ExternalLibrarySyncStore, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySyncState {
        try await Self.fileWork.run {
            Result {
                try checkWorkAllowed()
                guard let saved = try store.load(kind: .rekordbox, libraryID: libraryID) else {
                    throw RekordboxProviderAccessError.savedExportUnavailable
                }
                return saved
            }
        }.get()
    }

    private var storeDirectory: URL {
        model.externalLibrarySyncDirectory
    }

    private func checkIdle() throws -> ExternalLibrarySyncCheck {
        try model.externalLibrarySyncCheck()
    }
}
