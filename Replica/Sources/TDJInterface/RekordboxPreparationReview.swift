import TDJCore

extension ReplicaModel {
    func reviewSavedRekordboxPreparation(
        libraryID: String, in store: ExternalLibrarySyncStore, using reader: RekordboxProviderReader = .init(),
        keyNotation: KeyNotation? = nil, checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws -> ExternalLibraryPreparationReview {
        try await reviewSavedExternalLibraryPreparation(
            kind: .rekordbox, libraryID: libraryID, in: store, field: keyNotation == nil ? .beatGrid : .key,
            keyNotation: keyNotation, readExternal: rekordboxPreparationRead(using: reader, keyNotation: keyNotation),
            checkWorkAllowed: checkWorkAllowed)
    }

    func applyReviewedRekordboxPreparation(
        _ review: ExternalLibraryPreparationReview, using reader: RekordboxProviderReader = .init(),
        acceptingConflict index: Int? = nil, checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws {
        guard review.kind == .rekordbox else { throw ExternalLibraryPreparationReviewError.staleReview }
        try await applyReviewedExternalLibraryPreparation(
            review, readExternal: rekordboxPreparationRead(using: reader, keyNotation: review.keyNotation),
            acceptingConflict: index, checkWorkAllowed: checkWorkAllowed)
    }

    private func rekordboxPreparationRead(using reader: RekordboxProviderReader, keyNotation: KeyNotation?)
        -> ExternalLibraryPreparationRead
    {
        { state, library, check in
            try await reader.readSaved(
                state: state, library: library, keyNotation: keyNotation, checkWorkAllowed: check)
        }
    }
}
