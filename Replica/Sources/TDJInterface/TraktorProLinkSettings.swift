import Foundation
import TDJCore

@MainActor struct TraktorProLinkSettings {
    struct LinkedAccess: Equatable, Sendable {
        let available: Int
        let total: Int
    }

    private static let work = BackgroundFileWork(label: "org.generikdj.traktor-pro-link-settings")
    private let model: ReplicaModel
    private let setup: TraktorProLinkSetup
    private let reader: TraktorProProviderReader

    init(model: ReplicaModel, access: CoordinatedExternalLibraryFileAccess = .init()) {
        self.model = model
        setup = .init(access: access)
        reader = .init(access: access)
    }

    func savedLinks() async throws -> [ExternalLibrarySavedLink] {
        let check = try model.externalLibrarySyncCheck()
        let directory = model.externalLibrarySyncDirectory
        return try await Self.work.run {
            Result {
                try ExternalLibrarySyncStore(root: directory).savedLinks(kind: .traktorPro, checkWorkAllowed: check)
            }
        }.get()
    }

    func inspect(_ collection: URL) async throws -> TraktorProLinkSetup.Selection {
        try await setup.inspect(collection, checkWorkAllowed: model.externalLibrarySyncCheck())
    }

    func prepare(_ selection: TraktorProLinkSetup.Selection, mediaByNativeID: [String: URL]) async throws
        -> TraktorProLinkSetup.Review
    {
        let check = try model.externalLibrarySyncCheck()
        let workspace = try await model.service
        let library = await workspace.snapshot()
        _ = try model.externalLibrarySyncCheck()
        return try await setup.prepare(
            selection, mediaByNativeID: mediaByNativeID, library: library, performance: model.performance,
            checkWorkAllowed: check)
    }

    func save(_ review: TraktorProLinkSetup.Review) async throws {
        let check = try model.externalLibrarySyncCheck()
        let directory = model.externalLibrarySyncDirectory
        let store = try await Self.work.run { Result { try ExternalLibrarySyncStore(root: directory) } }.get()
        let workspace = try await model.service
        let library = await workspace.snapshot()
        _ = try model.externalLibrarySyncCheck()
        _ = try await setup.save(
            review, in: store, library: library, performance: model.performance, checkWorkAllowed: check)
    }

    func checkSavedLink(_ libraryID: String) async throws -> LinkedAccess {
        let check = try model.externalLibrarySyncCheck()
        let directory = model.externalLibrarySyncDirectory
        let state = try await Self.work.run {
            Result {
                try check()
                guard
                    let state = try ExternalLibrarySyncStore(root: directory).load(
                        kind: .traktorPro, libraryID: libraryID)
                else { throw TraktorProProviderAccessError.savedCollectionUnavailable }
                return state
            }
        }.get()
        let workspace = try await model.service
        let library = await workspace.snapshot()
        _ = try model.externalLibrarySyncCheck()
        let snapshot = try await reader.readSaved(state: state, library: library, checkWorkAllowed: check)
        return try await Self.work.run {
            Result {
                var available = 0
                for track in snapshot.tracks {
                    try check()
                    if case .value = track.mediaIdentity { available += 1 }
                }
                return LinkedAccess(available: available, total: state.trackLinks.count)
            }
        }.get()
    }

    func reviewCues(libraryID: String, coverage: ExternalLibraryCueCoverage) async throws
        -> ExternalLibrarySettingsReview
    {
        guard coverage.includesCues else { throw ExternalLibrarySettingsReviewError.coverageRequired }
        let check = try model.externalLibrarySyncCheck()
        _ = try await model.service
        let store = try await syncStore()
        let review = try await model.reviewSavedExternalLibraryCues(
            kind: .traktorPro, libraryID: libraryID, in: store, coverage: coverage,
            readExternal: reader.readCueSnapshot, checkWorkAllowed: check)
        return try await describeTrackReview(.cues(review), checkWorkAllowed: check)
    }

    func reviewGrids(libraryID: String) async throws -> ExternalLibrarySettingsReview {
        try await reviewPreparation(libraryID: libraryID, field: .beatGrid)
    }

    func reviewKeys(libraryID: String) async throws -> ExternalLibrarySettingsReview {
        try await reviewPreparation(libraryID: libraryID, field: .key)
    }

    private func reviewPreparation(libraryID: String, field: ExternalLibraryLocalPreparationSync.Field) async throws
        -> ExternalLibrarySettingsReview
    {
        let check = try model.externalLibrarySyncCheck()
        let store = try await syncStore()
        let review = try await model.reviewSavedExternalLibraryPreparation(
            kind: .traktorPro, libraryID: libraryID, in: store, field: field,
            readExternal: reader.readPreparationSnapshot, checkWorkAllowed: check)
        return try await describeTrackReview(.preparation(review), checkWorkAllowed: check)
    }

    private func describeTrackReview(
        _ source: ExternalLibrarySettingsReview.Source, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySettingsReview {
        let library = model.libraryReadSource()
        return try await Self.work.run {
            library.withValue { library in
                Result {
                    try ExternalLibrarySettingsReview(
                        source: source, library: library, checkWorkAllowed: checkWorkAllowed)
                }
            }
        }.get()
    }

    func applyTrackReview(_ review: ExternalLibrarySettingsReview) async throws {
        guard review.conflicts.isEmpty else { throw ExternalLibrarySettingsReviewError.unresolvedConflicts }
        guard review.canApply else { return }
        try await applyTrackReview(review, acceptingConflict: nil)
    }

    func useTraktorValue(for index: Int, in review: ExternalLibrarySettingsReview) async throws {
        guard review.conflicts.indices.contains(index), review.conflicts[index].canUseExternal else {
            throw ExternalLibrarySettingsReviewError.conflictValueUnavailable
        }
        try await applyTrackReview(review, acceptingConflict: index)
    }

    private func applyTrackReview(_ review: ExternalLibrarySettingsReview, acceptingConflict index: Int?) async throws {
        let check = try model.externalLibrarySyncCheck()
        switch review.source {
        case .cues(let cues) where cues.kind == .traktorPro:
            try await model.applyReviewedExternalLibraryCues(
                cues, acceptingConflict: index, readExternal: reader.readCueSnapshot, checkWorkAllowed: check)
        case .preparation(let preparation) where preparation.kind == .traktorPro:
            try await model.applyReviewedExternalLibraryPreparation(
                preparation, readExternal: reader.readPreparationSnapshot, acceptingConflict: index,
                checkWorkAllowed: check)
        default:
            throw ExternalLibraryPreparationReviewError.staleReview
        }
    }
}

extension TraktorProLinkSettings {
    func inspectPlaylistLinks(libraryID: String) async throws -> TraktorProPlaylistLinkSelection {
        let check = try model.externalLibrarySyncCheck()
        let store = try await syncStore()
        let state = try await loadPlaylistState(libraryID: libraryID, store: store, checkWorkAllowed: check)
        let document = try await reader.inspectSavedPlaylists(state: state, checkWorkAllowed: check)
        return try await model.collectionPlaylists.withSavedCollection(checkWorkAllowed: check) { collection, verify in
            guard try store.load(kind: .traktorPro, libraryID: libraryID) == state else {
                throw ExternalLibraryPlaylistLinkError.staleReview
            }
            return try .init(state: state, collection: collection, document: document, checkWorkAllowed: verify)
        }
    }

    func savePlaylistLink(_ selection: TraktorProPlaylistLinkSelection, nativeID: String, localID: UUID) async throws {
        let check = try model.externalLibrarySyncCheck()
        let staged = try await Self.work.run {
            Result {
                try check()
                return try selection.adding(nativeID: nativeID, localID: localID)
            }
        }.get()
        let service = try await model.service
        let external = try await reader.readSaved(
            state: staged, library: await service.snapshot(), includePlaylists: true, checkWorkAllowed: check)
        guard external.sourceRevision == selection.sourceRevision else {
            throw ExternalLibraryPlaylistLinkError.staleReview
        }
        _ = try model.externalLibrarySyncCheck()
        let workspace = model.store
        let store = try await syncStore()
        let identity = ExternalPlaylistIdentity(libraryID: staged.libraryID, nativeID: nativeID)
        try await model.collectionPlaylists.withSavedCollection(checkWorkAllowed: check) { collection, verify in
            guard collection == selection.collection else { throw ExternalLibraryPlaylistLinkError.staleReview }
            let confirmed = try ExternalLibraryLocalPlaylistSync(state: staged).establishAgreement(
                for: identity, external: external, library: workspace.load(includeWaveforms: false),
                savedCollection: collection, checkWorkAllowed: verify)
            do {
                try store.save(confirmed, replacing: selection.state, checkWorkAllowed: verify)
            } catch ExternalLibrarySyncStoreError.staleState {
                throw ExternalLibraryPlaylistLinkError.staleReview
            }
        }
    }

    func reviewPlaylists(libraryID: String) async throws -> ExternalLibrarySettingsReview {
        let check = try model.externalLibrarySyncCheck()
        let store = try await syncStore()
        let state = try await loadPlaylistState(libraryID: libraryID, store: store, checkWorkAllowed: check)
        guard state.collectionLinks?.playlists.isEmpty == false else {
            throw ExternalLibraryLocalPlaylistSyncError.linksUnavailable
        }
        let service = try await model.service
        let library = BackgroundOwnedValue(await service.snapshot())
        let external = try await reader.readSaved(
            state: state, library: library.withValue { $0 }, includePlaylists: true, checkWorkAllowed: check)
        _ = try model.externalLibrarySyncCheck()
        return try await model.collectionPlaylists.withSavedCollection(checkWorkAllowed: check) { collection, verify in
            guard try store.load(kind: .traktorPro, libraryID: libraryID) == state else {
                throw ExternalLibraryLocalPlaylistSyncError.staleReview
            }
            return try library.withValue { library in
                Result {
                    let review = try ExternalLibraryPlaylistReview(
                        state: state, store: store, external: external, library: library, collection: collection,
                        checkWorkAllowed: verify)
                    return try ExternalLibrarySettingsReview(
                        source: .playlists(review), library: library, checkWorkAllowed: verify)
                }
            }.get()
        }
    }

    func applyPlaylistReview(_ review: ExternalLibrarySettingsReview, acceptingConflict index: Int? = nil) async throws
    {
        guard case .playlists(let playlists) = review.source, playlists.state.kind == .traktorPro else {
            throw ExternalLibraryLocalPlaylistSyncError.staleReview
        }
        if let index {
            guard playlists.availableConflictChoices.contains(index) else {
                throw ExternalLibraryLocalPlaylistSyncError.conflictValueUnavailable
            }
        } else {
            guard review.conflicts.isEmpty else { throw ExternalLibraryLocalPlaylistSyncError.unresolvedConflicts }
            guard review.canApply else { return }
        }
        let check = try model.externalLibrarySyncCheck()
        let service = try await model.service
        try await model.applyReviewedLocalPlaylistEdits(
            playlists.proposal, state: playlists.state, in: playlists.store, acceptingConflict: index,
            readExternal: { [reader] verify in
                try await reader.readSaved(
                    state: playlists.state, library: await service.snapshot(), includePlaylists: true,
                    checkWorkAllowed: verify)
            }, checkWorkAllowed: check)
    }

    private func syncStore() async throws -> ExternalLibrarySyncStore {
        let directory = model.externalLibrarySyncDirectory
        return try await Self.work.run { Result { try ExternalLibrarySyncStore(root: directory) } }.get()
    }

    private func loadPlaylistState(
        libraryID: String, store: ExternalLibrarySyncStore, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySyncState {
        try await Self.work.run {
            Result {
                try checkWorkAllowed()
                guard let state = try store.load(kind: .traktorPro, libraryID: libraryID) else {
                    throw TraktorProProviderAccessError.savedCollectionUnavailable
                }
                return state
            }
        }.get()
    }
}

extension TraktorProProviderReader {
    fileprivate func readPreparationSnapshot(
        _ state: ExternalLibrarySyncState, _ library: LibrarySnapshot,
        _ checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySnapshot {
        try await readSaved(state: state, library: library, checkWorkAllowed: checkWorkAllowed)
    }

    fileprivate func readCueSnapshot(
        _ state: ExternalLibrarySyncState, _ library: LibrarySnapshot, _ coverage: ExternalLibraryCueCoverage,
        _ checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySnapshot {
        try await readSaved(
            state: state, library: library, completeHotCueExport: coverage.hotCues,
            completeMemoryMarkExport: coverage.memoryMarks, checkWorkAllowed: checkWorkAllowed)
    }
}
