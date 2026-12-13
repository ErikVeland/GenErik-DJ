import TDJCore

extension ReplicaModel {
    func reviewSavedRekordboxCues(
        libraryID: String, in store: ExternalLibrarySyncStore, using reader: RekordboxProviderReader = .init(),
        completeHotCueExport: Bool = false, completeMemoryMarkExport: Bool = false,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws -> ExternalLibraryCueReview {
        try await reviewSavedExternalLibraryCues(
            kind: .rekordbox, libraryID: libraryID, in: store,
            coverage: .init(hotCues: completeHotCueExport, memoryMarks: completeMemoryMarkExport),
            readExternal: reader.readCueSnapshot, checkWorkAllowed: checkWorkAllowed)
    }

    func applyReviewedRekordboxCues(
        _ review: ExternalLibraryCueReview, using reader: RekordboxProviderReader = .init(),
        acceptingConflict index: Int? = nil, checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws {
        try await applyReviewedExternalLibraryCues(
            review, acceptingConflict: index, readExternal: reader.readCueSnapshot, checkWorkAllowed: checkWorkAllowed)
    }
}

extension RekordboxProviderReader {
    fileprivate func readCueSnapshot(
        _ state: ExternalLibrarySyncState, _ library: LibrarySnapshot, _ coverage: ExternalLibraryCueCoverage,
        _ checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySnapshot {
        try await readSaved(
            state: state, library: library, completeHotCueExport: coverage.hotCues,
            completeMemoryMarkExport: coverage.memoryMarks, checkWorkAllowed: checkWorkAllowed)
    }
}
