import Foundation
import TDJCore

extension ReplicaModel {
    /// Applies a reviewed playlist change and records agreement after saving and checking both libraries again.
    func applyReviewedLocalPlaylistEdits(
        _ proposal: ExternalLibrarySyncProposal, state: ExternalLibrarySyncState,
        in syncStore: ExternalLibrarySyncStore, acceptingConflict index: Int? = nil,
        readExternal: @escaping @Sendable (@escaping ExternalLibrarySyncCheck) async throws -> ExternalLibrarySnapshot,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws {
        let core = playback.core
        let deckProtection = gridSyncDeckProtection()
        let workspace = store
        let check: ExternalLibrarySyncCheck = {
            try WaveformWork.check(core)
            try deckProtection.check()
            try checkWorkAllowed()
        }
        try checkPlaylistSyncIdle(check)
        let external = try await readExternal(check)
        try checkPlaylistSyncIdle(check)
        try await collectionPlaylists.update(checkWorkAllowed: check) { collection, verify in
            guard try syncStore.load(kind: state.kind, libraryID: state.libraryID) == state else {
                throw ExternalLibraryLocalPlaylistSyncError.staleReview
            }
            let library = try workspace.load(includeWaveforms: false)
            let adapter = try ExternalLibraryLocalPlaylistSync(state: state)
            return try adapter.stageReviewed(
                proposal, external: external, library: library, collection: collection, acceptingConflict: index,
                checkWorkAllowed: verify)
        }
        try checkPlaylistSyncIdle(check)
        let readBack = try await readExternal(check)
        try checkPlaylistSyncIdle(check)
        try await collectionPlaylists.withSavedCollection(checkWorkAllowed: check) { saved, verify in
            guard try syncStore.load(kind: state.kind, libraryID: state.libraryID) == state else {
                throw ExternalLibraryLocalPlaylistSyncError.staleReview
            }
            let library = try workspace.load(includeWaveforms: false)
            let adapter = try ExternalLibraryLocalPlaylistSync(state: state)
            let confirmed = try adapter.confirmedCheckpoint(
                for: proposal, external: readBack, library: library, savedCollection: saved, acceptingConflict: index,
                checkWorkAllowed: verify)
            if confirmed != state {
                try syncStore.save(confirmed, replacing: state, checkWorkAllowed: verify)
            }
        }
    }

    private func checkPlaylistSyncIdle(_ check: ExternalLibrarySyncCheck) throws {
        try check()
        guard preparingTrack.isEmpty, !recordingStarting, !recordingFinishing, !playback.isRecording else {
            throw WaveformWorkPaused()
        }
    }
}
