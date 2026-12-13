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
        let directory = model.externalLibrarySyncDirectory
        let store = try await Self.work.run { Result { try ExternalLibrarySyncStore(root: directory) } }.get()
        let review = try await model.reviewSavedExternalLibraryCues(
            kind: .traktorPro, libraryID: libraryID, in: store, coverage: coverage,
            readExternal: reader.readCueSnapshot, checkWorkAllowed: check)
        let library = model.libraryReadSource()
        return try await Self.work.run {
            library.withValue { library in
                Result {
                    try ExternalLibrarySettingsReview(source: .cues(review), library: library, checkWorkAllowed: check)
                }
            }
        }.get()
    }

    func applyCues(_ review: ExternalLibrarySettingsReview) async throws {
        guard review.conflicts.isEmpty else { throw ExternalLibrarySettingsReviewError.unresolvedConflicts }
        guard review.canApply else { return }
        try await applyCues(review, acceptingConflict: nil)
    }

    func useTraktorValue(for index: Int, in review: ExternalLibrarySettingsReview) async throws {
        guard review.conflicts.indices.contains(index), review.conflicts[index].canUseExternal else {
            throw ExternalLibrarySettingsReviewError.conflictValueUnavailable
        }
        try await applyCues(review, acceptingConflict: index)
    }

    private func applyCues(_ review: ExternalLibrarySettingsReview, acceptingConflict index: Int?) async throws {
        guard case .cues(let cues) = review.source, cues.kind == .traktorPro else {
            throw ExternalLibraryCueReviewError.staleReview
        }
        try await model.applyReviewedExternalLibraryCues(
            cues, acceptingConflict: index, readExternal: reader.readCueSnapshot,
            checkWorkAllowed: model.externalLibrarySyncCheck())
    }
}

extension TraktorProProviderReader {
    fileprivate func readCueSnapshot(
        _ state: ExternalLibrarySyncState, _ library: LibrarySnapshot, _ coverage: ExternalLibraryCueCoverage,
        _ checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySnapshot {
        try await readSaved(
            state: state, library: library, completeHotCueExport: coverage.hotCues,
            completeMemoryMarkExport: coverage.memoryMarks, checkWorkAllowed: checkWorkAllowed)
    }
}
