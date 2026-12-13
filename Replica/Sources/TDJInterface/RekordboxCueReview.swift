import Foundation
import TDJCore

enum RekordboxCueReviewError: LocalizedError, Equatable {
    case savedStateUnavailable, staleReview, unresolvedConflicts

    var errorDescription: String? {
        switch self {
        case .savedStateUnavailable: "Select a saved rekordbox library."
        case .staleReview: "The cue review is out of date. Compare the libraries again."
        case .unresolvedConflicts: "Resolve the cue conflicts before applying the review."
        }
    }
}

struct RekordboxCueReview: Sendable {
    let proposal: ExternalLibrarySyncProposal
    fileprivate let store: ExternalLibrarySyncStore
    fileprivate let state: ExternalLibrarySyncState
    fileprivate let adapter: ExternalLibraryLocalCueSync
    fileprivate let completeHotCueExport: Bool
    fileprivate let completeMemoryMarkExport: Bool
}

extension ReplicaModel {
    private static let rekordboxCueWork = BackgroundFileWork(label: "org.generikdj.rekordbox-cue-review")

    func reviewSavedRekordboxCues(
        libraryID: String, in store: ExternalLibrarySyncStore, using reader: RekordboxProviderReader = .init(),
        completeHotCueExport: Bool = false, completeMemoryMarkExport: Bool = false,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws -> RekordboxCueReview {
        let core = playback.core
        let check: ExternalLibrarySyncCheck = {
            try WaveformWork.check(core)
            try checkWorkAllowed()
        }
        try check()
        let (state, adapter) = try await Self.rekordboxCueWork.run {
            Result {
                try check()
                guard let state = try store.load(kind: .rekordbox, libraryID: libraryID) else {
                    throw RekordboxCueReviewError.savedStateUnavailable
                }
                return (state, try ExternalLibraryLocalCueSync(state: state))
            }
        }.get()
        try check()
        let librarySource = libraryReadSource()
        let performanceSource = BackgroundOwnedValue(performance)
        let external = try await reader.readSaved(
            state: state, library: librarySource.withValue { $0 }, completeHotCueExport: completeHotCueExport,
            completeMemoryMarkExport: completeMemoryMarkExport, checkWorkAllowed: check)

        let proposal = try await Self.rekordboxCueWork.run {
            librarySource.withValue { library in
                performanceSource.withValue { performance in
                    Result {
                        try adapter.compare(
                            with: external, library: library, performance: performance,
                            includeHotCues: completeHotCueExport,
                            includeMemoryMarks: completeMemoryMarkExport, checkWorkAllowed: check)
                    }
                }
            }
        }.get()
        try check()
        return .init(
            proposal: proposal, store: store, state: state, adapter: adapter,
            completeHotCueExport: completeHotCueExport, completeMemoryMarkExport: completeMemoryMarkExport)
    }

    /// Apply the reviewed local changes after checking the saved state and sources again.
    func applyReviewedRekordboxCues(
        _ review: RekordboxCueReview, using reader: RekordboxProviderReader = .init(),
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws {
        guard review.proposal.conflicts.isEmpty else { throw RekordboxCueReviewError.unresolvedConflicts }
        guard review.proposal.writes.contains(where: { $0.target == .local }) else { return }
        let current = try await reviewSavedRekordboxCues(
            libraryID: review.state.libraryID, in: review.store, using: reader,
            completeHotCueExport: review.completeHotCueExport,
            completeMemoryMarkExport: review.completeMemoryMarkExport,
            checkWorkAllowed: checkWorkAllowed)
        let matches = await Self.rekordboxCueWork.run {
            current.state == review.state && current.proposal == review.proposal
        }
        guard matches else { throw RekordboxCueReviewError.staleReview }
        try await applyReviewedLocalCueEdits(
            review.proposal, using: current.adapter, checkWorkAllowed: checkWorkAllowed)
    }
}
