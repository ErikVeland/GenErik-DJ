import Foundation
import TDJCore

enum ExternalLibraryInitialLink {
    /// Records a common value only when the selected external media and local preparation still agree.
    static func checkpoint(
        state: ExternalLibrarySyncState, external: ExternalLibrarySnapshot,
        library: LibrarySnapshot, performance: PerformancePreparation, checkWorkAllowed: ExternalLibrarySyncCheck
    ) throws -> ExternalLibrarySyncState? {
        guard external.sourceRevision == state.externalRevision else { return nil }
        let cues = try ExternalLibraryLocalCueSync(state: state).capture(
            library: library, performance: performance, checkWorkAllowed: checkWorkAllowed)
        let grid = try ExternalLibraryLocalPreparationSync(state: state).capture(
            library: library, checkWorkAllowed: checkWorkAllowed)
        let externalTracks = try ExternalLibrarySyncMerger.trackMap(external)
        let localGrids = try ExternalLibrarySyncMerger.trackMap(grid)
        var tracks: [ExternalLibraryTrackSnapshot] = []
        for local in cues.tracks {
            try checkWorkAllowed()
            guard let remote = externalTracks[local.identity], remote.mediaIdentity == local.mediaIdentity,
                let localGrid = localGrids[local.identity]
            else { return nil }
            tracks.append(
                .init(
                    identity: local.identity, mediaIdentity: local.mediaIdentity,
                    beatGrid: localGrid.beatGrid == remote.beatGrid ? remote.beatGrid : .unknown,
                    cues: local.cues == remote.cues ? remote.cues : .unknown,
                    memoryMarks: local.memoryMarks == remote.memoryMarks ? remote.memoryMarks : .unknown))
        }
        let common = ExternalLibrarySnapshot(
            kind: state.kind, libraryID: state.libraryID, sourceRevision: external.sourceRevision,
            tracks: tracks, playlists: [])
        let revision = ExternalLibraryRevision(data: Data((cues.sourceRevision + grid.sourceRevision).utf8))
        return .init(
            kind: state.kind, libraryID: state.libraryID, commonSnapshot: common,
            localRevision: revision.digest, externalRevision: external.sourceRevision, trackLinks: state.trackLinks,
            documentBookmark: state.documentBookmark, collectionLinks: state.collectionLinks)
    }
}
