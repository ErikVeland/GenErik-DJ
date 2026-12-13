import Foundation
import TDJCore
import os

enum RekordboxPreparationReviewError: LocalizedError, Equatable {
    case savedStateUnavailable, staleReview, unresolvedConflicts, conflictValueUnavailable

    var errorDescription: String? {
        switch self {
        case .savedStateUnavailable: "Select a saved rekordbox library."
        case .staleReview: "The review is out of date. Compare the libraries again."
        case .unresolvedConflicts: "Resolve the conflicts before applying the review."
        case .conflictValueUnavailable: "Select a conflict with a verified rekordbox value."
        }
    }
}

struct RekordboxPreparationReview: Sendable {
    let proposal: ExternalLibrarySyncProposal
    let canConfirmMatches: Bool
    let keyNotation: KeyNotation?
    let hasVerifiedKeys: Bool?
    var trackLinks: [ExternalLibraryTrackLink] { state.trackLinks }
    fileprivate let store: ExternalLibrarySyncStore
    fileprivate let state: ExternalLibrarySyncState
    fileprivate let adapter: ExternalLibraryLocalPreparationSync
}

extension ReplicaModel {
    private static let rekordboxPreparationWork = BackgroundFileWork(
        label: "org.generikdj.rekordbox-preparation-review")

    func reviewSavedRekordboxPreparation(
        libraryID: String, in store: ExternalLibrarySyncStore, using reader: RekordboxProviderReader = .init(),
        keyNotation: KeyNotation? = nil,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws -> RekordboxPreparationReview {
        try checkGridSyncIdle()
        let core = playback.core
        let check: ExternalLibrarySyncCheck = {
            try WaveformWork.check(core)
            try checkWorkAllowed()
        }
        let (state, adapter) = try await Self.rekordboxPreparationWork.run {
            Result {
                try check()
                guard let state = try store.load(kind: .rekordbox, libraryID: libraryID) else {
                    throw RekordboxPreparationReviewError.savedStateUnavailable
                }
                return (
                    state,
                    try ExternalLibraryLocalPreparationSync(state: state, field: keyNotation == nil ? .beatGrid : .key)
                )
            }
        }.get()
        let workspace = try await service
        let library = BackgroundOwnedValue(await workspace.snapshot())
        try checkGridSyncIdle()
        let external = try await reader.readSaved(
            state: state, library: library.withValue { $0 }, keyNotation: keyNotation, checkWorkAllowed: check)
        let (proposal, canConfirmMatches, hasVerifiedKeys) = try await Self.rekordboxPreparationWork.run {
            library.withValue { library in
                Result { () throws -> (ExternalLibrarySyncProposal, Bool, Bool?) in
                    let proposal = try adapter.compare(with: external, library: library, checkWorkAllowed: check)
                    guard keyNotation != nil else { return (proposal, false, nil) }
                    let hasKeys = try external.tracks.contains { track in
                        try check()
                        guard case .value = track.mediaIdentity, case .value = track.key else { return false }
                        return true
                    }
                    guard hasKeys, proposal.conflicts.isEmpty, !proposal.writes.contains(where: { $0.target == .local })
                    else { return (proposal, false, hasKeys) }
                    let checkpoint = try adapter.confirmedCheckpoint(
                        for: proposal, external: external, savedLibrary: library, checkWorkAllowed: check)
                    return (proposal, checkpoint != state, hasKeys)
                }
            }
        }.get()
        try checkGridSyncIdle()
        try check()
        return .init(
            proposal: proposal, canConfirmMatches: canConfirmMatches, keyNotation: keyNotation,
            hasVerifiedKeys: hasVerifiedKeys,
            store: store, state: state, adapter: adapter)
    }

    func applyReviewedRekordboxPreparation(
        _ review: RekordboxPreparationReview, using reader: RekordboxProviderReader = .init(),
        acceptingConflict index: Int? = nil,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws {
        guard index != nil || review.proposal.conflicts.isEmpty else {
            throw RekordboxPreparationReviewError.unresolvedConflicts
        }
        let current = try await reviewSavedRekordboxPreparation(
            libraryID: review.state.libraryID, in: review.store, using: reader, keyNotation: review.keyNotation,
            checkWorkAllowed: checkWorkAllowed)
        let proposal = try await Self.rekordboxPreparationWork.run {
            Result {
                guard current.state == review.state, current.proposal == review.proposal,
                    current.canConfirmMatches == review.canConfirmMatches
                else { throw RekordboxPreparationReviewError.staleReview }
                guard let index else { return current.proposal }
                guard let resolved = current.proposal.acceptingExternalConflict(at: index) else {
                    throw RekordboxPreparationReviewError.conflictValueUnavailable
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
        try await confirmRekordboxPreparation(current, applied: proposal, using: reader, checkWorkAllowed: check)
    }

    private func checkGridSyncIdle() throws {
        try WaveformWork.check(playback.core)
        guard preparingTrack.isEmpty, !recordingStarting, !recordingFinishing, !playback.isRecording else {
            throw WaveformWorkPaused()
        }
    }

    private func confirmRekordboxPreparation(
        _ review: RekordboxPreparationReview, applied proposal: ExternalLibrarySyncProposal,
        using reader: RekordboxProviderReader,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws {
        try checkGridSyncIdle()
        let workspace = store
        let library = try await Self.rekordboxPreparationWork.run {
            Result {
                try checkWorkAllowed()
                return BackgroundOwnedValue(try workspace.load(includeWaveforms: false))
            }
        }.get()
        let external = try await reader.readSaved(
            state: review.state, library: library.withValue { $0 }, keyNotation: review.keyNotation,
            checkWorkAllowed: checkWorkAllowed)
        try checkGridSyncIdle()
        guard external.sourceRevision == proposal.externalRevision else {
            throw RekordboxPreparationReviewError.staleReview
        }

        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let verify: ExternalLibrarySyncCheck = {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            try checkWorkAllowed()
        }
        let outcome: Result<Void, any Error> = await withTaskCancellationHandler {
            await Self.rekordboxPreparationWork.run {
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
            throw RekordboxPreparationReviewError.staleReview
        }
    }
}
