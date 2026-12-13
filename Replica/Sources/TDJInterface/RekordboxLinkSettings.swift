import Foundation
import TDJCore

@MainActor struct RekordboxLinkSettings {
    private static let fileWork = BackgroundFileWork(label: "org.generikdj.rekordbox-link-settings")
    private let model: ReplicaModel
    private let links: RekordboxLinkSetup

    init(model: ReplicaModel, links: RekordboxLinkSetup = .init()) {
        self.model = model
        self.links = links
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

    func prepare(_ selection: RekordboxExportSelection, mediaByNativeID: [String: URL]) async throws
        -> RekordboxLinkReview
    {
        let workspace = try await model.service
        let library = await workspace.snapshot()
        let check = try checkIdle()
        let preview = try await links.prepare(
            export: selection.url, mediaByNativeID: mediaByNativeID, library: library, performance: model.performance,
            checkWorkAllowed: check)
        guard preview.exportRevision == selection.revision else { throw RekordboxLinkSetupError.staleReview }
        return preview
    }

    func save(_ preview: RekordboxLinkReview) async throws {
        let workspace = try await model.service
        let directory = storeDirectory
        let store = try await Self.fileWork.run { Result { try ExternalLibrarySyncStore(root: directory) } }.get()
        let library = await workspace.snapshot()
        let check = try checkIdle()
        _ = try await links.save(
            preview, in: store, library: library, performance: model.performance, checkWorkAllowed: check)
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
