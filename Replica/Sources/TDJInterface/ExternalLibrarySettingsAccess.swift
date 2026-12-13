import Foundation

extension ReplicaModel {
    var externalLibrarySyncDirectory: URL {
        store.root.appendingPathComponent("external-library-sync", isDirectory: true)
    }

    /// Defers library work while playback, deck loading or recording needs priority.
    func externalLibrarySyncCheck() throws -> ExternalLibrarySyncCheck {
        let core = playback.core
        try WaveformWork.check(core)
        guard preparingTrack.isEmpty, !recordingStarting, !recordingFinishing, !playback.isRecording else {
            throw WaveformWorkPaused()
        }
        let selection = gridSyncDeckProtection()
        return {
            try WaveformWork.check(core)
            try selection.check()
        }
    }
}
