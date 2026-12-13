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
        _ selection: RekordboxExportSelection, mediaByNativeID: [String: URL], coverage: RekordboxCueCoverage = .init()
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

    func reviewGrids(libraryID: String) async throws -> RekordboxSettingsReview {
        try await reviewPreparation(libraryID: libraryID, keyNotation: nil)
    }

    func reviewKeys(libraryID: String, notation: KeyNotation) async throws -> RekordboxSettingsReview {
        try await reviewPreparation(libraryID: libraryID, keyNotation: notation)
    }

    private func reviewPreparation(libraryID: String, keyNotation: KeyNotation?) async throws -> RekordboxSettingsReview
    {
        let check = try checkIdle()
        let store = try await syncStore()
        let review = try await model.reviewSavedRekordboxPreparation(
            libraryID: libraryID, in: store, using: reader, keyNotation: keyNotation, checkWorkAllowed: check)
        return try await describeReview(.preparation(review), checkWorkAllowed: check)
    }

    func reviewCues(libraryID: String, coverage: RekordboxCueCoverage) async throws -> RekordboxSettingsReview {
        guard coverage.includesCues else { throw RekordboxSettingsReviewError.coverageRequired }
        let check = try checkIdle()
        let store = try await syncStore()
        let review = try await model.reviewSavedRekordboxCues(
            libraryID: libraryID, in: store, using: reader, completeHotCueExport: coverage.hotCues,
            completeMemoryMarkExport: coverage.memoryMarks, checkWorkAllowed: check)
        return try await describeReview(.cues(review), checkWorkAllowed: check)
    }

    func apply(_ review: RekordboxSettingsReview) async throws {
        guard review.conflicts.isEmpty else { throw RekordboxSettingsReviewError.unresolvedConflicts }
        guard review.canApply else { return }
        try await apply(review, acceptingConflict: nil)
    }

    func useRekordboxValue(for id: Int, in review: RekordboxSettingsReview) async throws {
        guard review.conflicts.indices.contains(id), review.conflicts[id].canUseRekordbox else {
            throw RekordboxSettingsReviewError.conflictValueUnavailable
        }
        try await apply(review, acceptingConflict: id)
    }

    private func apply(_ review: RekordboxSettingsReview, acceptingConflict index: Int?) async throws {
        let check = try checkIdle()
        switch review.source {
        case .preparation(let preparation):
            try await model.applyReviewedRekordboxPreparation(
                preparation, using: reader, acceptingConflict: index, checkWorkAllowed: check)
        case .cues(let cue):
            try await model.applyReviewedRekordboxCues(
                cue, using: reader, acceptingConflict: index, checkWorkAllowed: check)
        }
    }

    private func describeReview(
        _ source: RekordboxSettingsReview.Source, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> RekordboxSettingsReview {
        let workspace = try await model.service
        let library = BackgroundOwnedValue(await workspace.snapshot())
        return try await Self.fileWork.run {
            library.withValue { library in
                Result {
                    try RekordboxSettingsReview(source: source, library: library, checkWorkAllowed: checkWorkAllowed)
                }
            }
        }.get()
    }

    private func syncStore() async throws -> ExternalLibrarySyncStore {
        let directory = storeDirectory
        return try await Self.fileWork.run { Result { try ExternalLibrarySyncStore(root: directory) } }.get()
    }

    private var storeDirectory: URL {
        model.store.root.appendingPathComponent("external-library-sync", isDirectory: true)
    }

    private func checkIdle() throws -> ExternalLibrarySyncCheck {
        let core = model.playback.core
        try WaveformWork.check(core)
        guard model.preparingTrack.isEmpty, !model.recordingStarting, !model.recordingFinishing,
            !model.playback.isRecording
        else {
            throw WaveformWorkPaused()
        }
        let selection = model.gridSyncDeckProtection()
        return {
            try WaveformWork.check(core)
            try selection.check()
        }
    }
}
