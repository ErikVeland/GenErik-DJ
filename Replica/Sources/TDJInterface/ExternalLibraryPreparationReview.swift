import Foundation
import TDJCore
import os

enum ExternalLibraryPreparationReviewError: LocalizedError, Equatable {
    case savedStateUnavailable, staleReview, unresolvedConflicts, conflictValueUnavailable

    var errorDescription: String? {
        switch self {
        case .savedStateUnavailable: "Select a saved library link."
        case .staleReview: "The review is out of date. Compare the libraries again."
        case .unresolvedConflicts: "Resolve the conflicts before applying the review."
        case .conflictValueUnavailable: "Select a conflict with a verified library value."
        }
    }
}

typealias ExternalLibraryPreparationRead =
    @Sendable (ExternalLibrarySyncState, LibrarySnapshot, @escaping ExternalLibrarySyncCheck) async throws
    -> ExternalLibrarySnapshot

struct ExternalLibraryPreparationReview: Sendable {
    let proposal: ExternalLibrarySyncProposal
    let canConfirmMatches: Bool
    let keyNotation: KeyNotation?
    let hasVerifiedValue: Bool
    var hasVerifiedKeys: Bool? { field == .key ? hasVerifiedValue : nil }
    var hasVerifiedGrids: Bool? { field == .beatGrid ? hasVerifiedValue : nil }
    var kind: ExternalLibraryKind { state.kind }
    var trackLinks: [ExternalLibraryTrackLink] { state.trackLinks }
    fileprivate let store: ExternalLibrarySyncStore
    fileprivate let state: ExternalLibrarySyncState
    fileprivate let adapter: ExternalLibraryLocalPreparationSync
    fileprivate let field: ExternalLibraryLocalPreparationSync.Field
}

extension ReplicaModel {
    private static let preparationReviewWork = BackgroundFileWork(label: "org.generikdj.external-preparation-review")

    func reviewSavedExternalLibraryPreparation(
        kind: ExternalLibraryKind, libraryID: String, in store: ExternalLibrarySyncStore,
        field: ExternalLibraryLocalPreparationSync.Field, keyNotation: KeyNotation? = nil,
        readExternal: @escaping ExternalLibraryPreparationRead,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws -> ExternalLibraryPreparationReview {
        try checkGridSyncIdle()
        let core = playback.core
        let check: ExternalLibrarySyncCheck = {
            try WaveformWork.check(core)
            try checkWorkAllowed()
        }
        let (state, adapter) = try await Self.preparationReviewWork.run {
            Result {
                try check()
                guard let state = try store.load(kind: kind, libraryID: libraryID) else {
                    throw ExternalLibraryPreparationReviewError.savedStateUnavailable
                }
                return (state, try ExternalLibraryLocalPreparationSync(state: state, field: field))
            }
        }.get()
        let workspace = try await service
        let library = BackgroundOwnedValue(await workspace.snapshot())
        try checkGridSyncIdle()
        let external = try await readExternal(state, library.withValue { $0 }, check)
        let (proposal, canConfirmMatches, hasVerifiedValue) = try await Self.preparationReviewWork.run {
            library.withValue { library in
                Result { () throws -> (ExternalLibrarySyncProposal, Bool, Bool) in
                    let proposal = try adapter.compare(with: external, library: library, checkWorkAllowed: check)
                    let hasValue = try external.tracks.contains { track in
                        try check()
                        guard case .value = track.mediaIdentity else { return false }
                        switch field {
                        case .key: return track.key != .unknown
                        case .beatGrid: return track.beatGrid != .unknown
                        }
                    }
                    guard field == .key, hasValue, proposal.conflicts.isEmpty,
                        !proposal.writes.contains(where: { $0.target == .local })
                    else { return (proposal, false, hasValue) }
                    let checkpoint = try adapter.confirmedCheckpoint(
                        for: proposal, external: external, savedLibrary: library, checkWorkAllowed: check)
                    return (proposal, checkpoint != state, hasValue)
                }
            }
        }.get()
        try checkGridSyncIdle()
        try check()
        return .init(
            proposal: proposal, canConfirmMatches: canConfirmMatches, keyNotation: keyNotation,
            hasVerifiedValue: hasVerifiedValue,
            store: store, state: state, adapter: adapter, field: field)
    }

    func applyReviewedExternalLibraryPreparation(
        _ review: ExternalLibraryPreparationReview, readExternal: @escaping ExternalLibraryPreparationRead,
        acceptingConflict index: Int? = nil,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws {
        guard index != nil || review.proposal.conflicts.isEmpty else {
            throw ExternalLibraryPreparationReviewError.unresolvedConflicts
        }
        let current = try await reviewSavedExternalLibraryPreparation(
            kind: review.kind, libraryID: review.state.libraryID, in: review.store, field: review.field,
            keyNotation: review.keyNotation, readExternal: readExternal, checkWorkAllowed: checkWorkAllowed)
        let proposal = try await Self.preparationReviewWork.run {
            Result {
                guard current.state == review.state, current.proposal == review.proposal,
                    current.canConfirmMatches == review.canConfirmMatches
                else { throw ExternalLibraryPreparationReviewError.staleReview }
                guard let index else { return current.proposal }
                guard let resolved = current.proposal.acceptingExternalConflict(at: index) else {
                    throw ExternalLibraryPreparationReviewError.conflictValueUnavailable
                }
                return resolved
            }
        }.get()
        let workspace = try await service
        try checkGridSyncIdle()
        let protected = gridSyncDeckProtection()
        let core = playback.core
        let check: ExternalLibrarySyncCheck = {
            try WaveformWork.check(core)
            try checkWorkAllowed()
            try protected.check()
        }
        let changed = try await workspace.applyReviewedExternalPreparation(
            proposal, using: current.adapter, protectedTracks: protected.trackIDs, checkWorkAllowed: check)
        adoptLibrary(changed)
        try await confirmExternalPreparation(
            current, applied: proposal, readExternal: readExternal, checkWorkAllowed: check)
    }

    private func checkGridSyncIdle() throws {
        try WaveformWork.check(playback.core)
        guard preparingTrack.isEmpty, !recordingStarting, !recordingFinishing, !playback.isRecording else {
            throw WaveformWorkPaused()
        }
    }

    private func confirmExternalPreparation(
        _ review: ExternalLibraryPreparationReview, applied proposal: ExternalLibrarySyncProposal,
        readExternal: @escaping ExternalLibraryPreparationRead,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws {
        try checkGridSyncIdle()
        let workspace = store
        let library = try await Self.preparationReviewWork.run {
            Result {
                try checkWorkAllowed()
                return BackgroundOwnedValue(try workspace.load(includeWaveforms: false))
            }
        }.get()
        let external = try await readExternal(review.state, library.withValue { $0 }, checkWorkAllowed)
        try checkGridSyncIdle()
        guard external.sourceRevision == proposal.externalRevision else {
            throw ExternalLibraryPreparationReviewError.staleReview
        }

        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let verify: ExternalLibrarySyncCheck = {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            try checkWorkAllowed()
        }
        let outcome: Result<Void, any Error> = await withTaskCancellationHandler {
            await Self.preparationReviewWork.run {
                library.withValue { library in
                    Result {
                        try verify()
                        let checkpoint = try review.adapter.confirmedCheckpoint(
                            for: proposal, external: external, savedLibrary: library, checkWorkAllowed: verify)
                        guard checkpoint != review.state else { return }
                        try review.store.save(checkpoint, replacing: review.state, checkWorkAllowed: verify)
                    }
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
        do { try outcome.get() } catch ExternalLibrarySyncStoreError.staleState {
            throw ExternalLibraryPreparationReviewError.staleReview
        }
    }
}
