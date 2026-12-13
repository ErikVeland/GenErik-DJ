import Foundation

package enum ExternalLibraryLocalGridSyncError: LocalizedError, Equatable {
    case invalidLink, invalidProposal, staleRevision, protectedGrid, invalidGrid, unverifiedSave

    package var errorDescription: String? {
        switch self {
        case .invalidLink: "The sync link does not match the local track."
        case .invalidProposal: "The grid update does not match the reviewed proposal."
        case .staleRevision: "The local grid changed. Compare the libraries again."
        case .protectedGrid: "Unload the track or unlock its grid before applying the update."
        case .invalidGrid: "The reviewed grid does not fit the linked audio."
        case .unverifiedSave: "The saved GenErik grid could not be verified."
        }
    }
}

/// Compares linked grids and stages reviewed edits to the local library.
package struct ExternalLibraryLocalGridSync: Sendable {
    private struct TrackGrid: Encodable {
        let link: ExternalLibraryTrackLink
        let rate: Double
        let frameCount: Int64
        let locked: Bool
        let mode: GridMode
        let manual: Bool
        let edited: Bool
        let grid: ExternalFieldState<ExternalLibraryBeatGrid>

        var snapshot: ExternalLibraryTrackSnapshot {
            .init(identity: link.identity, mediaIdentity: .value(link.contentSHA256), beatGrid: grid)
        }
    }

    private let state: ExternalLibrarySyncState
    private let links: [ExternalLibraryTrackLink]

    package init(state: ExternalLibrarySyncState) throws {
        _ = try state.validatedTrackLinks()
        self.state = state
        links = state.trackLinks.sorted { $0.identity.nativeID < $1.identity.nativeID }
    }

    package func capture(library: LibrarySnapshot, checkWorkAllowed: () throws -> Void = {}) throws
        -> ExternalLibrarySnapshot
    {
        let library = links.isEmpty ? library : library.preparingTrackLookup()
        let grids = try links.map { link in
            try checkWorkAllowed()
            guard let track = link.localTrack(in: library) else { throw ExternalLibraryLocalGridSyncError.invalidLink }
            let preparation = track.preparation
            return TrackGrid(
                link: link, rate: track.analysis.sampleRate, frameCount: track.analysis.frameCount,
                locked: preparation.gridLocked, mode: preparation.gridMode, manual: preparation.gridIsManual,
                edited: preparation.gridWasEditedByUser == true, grid: try Self.observe(track))
        }
        let revision = ExternalLibraryRevision(data: try JSONEncoder.sorted.encode(grids))
        try checkWorkAllowed()
        return .init(
            kind: state.kind, libraryID: state.libraryID, sourceRevision: revision.digest,
            tracks: grids.map(\.snapshot), playlists: [])
    }

    package func compare(
        with external: ExternalLibrarySnapshot, library: LibrarySnapshot, checkWorkAllowed: () throws -> Void = {}
    ) throws -> ExternalLibrarySyncProposal {
        let local = try capture(library: library, checkWorkAllowed: checkWorkAllowed)
        let identities = Set(local.tracks.map(\.identity))
        func gridFields(in source: ExternalLibrarySnapshot) throws -> ExternalLibrarySnapshot {
            let tracks = try source.tracks.compactMap { track -> ExternalLibraryTrackSnapshot? in
                try checkWorkAllowed()
                guard identities.contains(track.identity) else { return nil }
                return .init(identity: track.identity, mediaIdentity: track.mediaIdentity, beatGrid: track.beatGrid)
            }
            return .init(
                kind: source.kind, libraryID: source.libraryID, sourceRevision: source.sourceRevision,
                tracks: tracks, playlists: [])
        }
        let proposal = try ExternalLibrarySyncMerger.propose(
            base: gridFields(in: state.commonSnapshot), local: local, external: gridFields(in: external))
        try checkWorkAllowed()
        return proposal
    }

    package func confirmedCheckpoint(
        for proposal: ExternalLibrarySyncProposal, external: ExternalLibrarySnapshot, savedLibrary: LibrarySnapshot,
        checkWorkAllowed: () throws -> Void
    ) throws -> ExternalLibrarySyncState {
        guard proposal.conflicts.isEmpty, external.kind == state.kind, external.libraryID == state.libraryID,
            external.sourceRevision == proposal.externalRevision
        else { throw ExternalLibraryLocalGridSyncError.invalidProposal }
        let saved = try capture(library: savedLibrary, checkWorkAllowed: checkWorkAllowed)
        let localTracks = try ExternalLibrarySyncMerger.trackMap(saved)
        let externalTracks = try ExternalLibrarySyncMerger.trackMap(external)
        for write in proposal.writes where write.target == .local {
            try checkWorkAllowed()
            guard case .track(let identity) = write.itemIdentity, write.fields.beatGrid != .unknown,
                localTracks[identity]?.beatGrid == write.fields.beatGrid
            else { throw ExternalLibraryLocalGridSyncError.unverifiedSave }
        }
        let base = state.commonSnapshot
        let tracks = try base.tracks.map { original in
            try checkWorkAllowed()
            guard case .value = original.mediaIdentity, let local = localTracks[original.identity],
                let vendor = externalTracks[original.identity], local.mediaIdentity == original.mediaIdentity,
                vendor.mediaIdentity == original.mediaIdentity, local.beatGrid != .unknown,
                local.beatGrid == vendor.beatGrid
            else { return original }
            var updated = original
            updated.beatGrid = local.beatGrid
            return updated
        }
        let checkpoint = ExternalLibrarySnapshot(
            kind: base.kind, libraryID: base.libraryID, sourceRevision: base.sourceRevision,
            tracks: tracks, playlists: base.playlists)
        return .init(
            kind: state.kind, libraryID: state.libraryID, commonSnapshot: checkpoint,
            localRevision: state.localRevision,
            externalRevision: state.externalRevision, trackLinks: state.trackLinks,
            documentBookmark: state.documentBookmark)
    }

    func stage(
        _ proposal: ExternalLibrarySyncProposal, library: LibrarySnapshot, protectedTracks: Set<String>,
        checkWorkAllowed: () throws -> Void
    ) throws -> LibrarySnapshot? {
        guard proposal.conflicts.isEmpty else { throw ExternalLibraryLocalGridSyncError.invalidProposal }
        let writes = proposal.writes.filter { $0.target == .local }
        guard !writes.isEmpty else { return nil }
        guard try capture(library: library, checkWorkAllowed: checkWorkAllowed).sourceRevision == proposal.localRevision
        else {
            throw ExternalLibraryLocalGridSyncError.staleRevision
        }
        let localIDs = Dictionary(uniqueKeysWithValues: links.map { ($0.identity, $0.trackID) })
        let indices = Dictionary(
            library.tracks.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var changed = library
        var applied = Set<ExternalTrackIdentity>()
        for write in writes {
            try checkWorkAllowed()
            let fields = write.fields
            guard write.expectedRevision == proposal.localRevision, fields.beatGrid != .unknown,
                fields.cues == .unknown, fields.memoryMarks == .unknown, fields.key == .unknown,
                fields.parentFolderID == .unknown, fields.orderedTrackIDs == .unknown,
                case .track(let identity) = write.itemIdentity, let id = localIDs[identity], let index = indices[id],
                applied.insert(identity).inserted
            else { throw ExternalLibraryLocalGridSyncError.invalidProposal }
            let track = library.tracks[index]
            guard !protectedTracks.contains(id), !track.preparation.gridLocked else {
                throw ExternalLibraryLocalGridSyncError.protectedGrid
            }
            changed.tracks[index].preparation = try Self.preparation(applying: fields.beatGrid, to: track)
        }
        changed.revision += 1
        return changed
    }

    private static func observe(_ track: Track) throws -> ExternalFieldState<ExternalLibraryBeatGrid> {
        let preparation = track.preparation
        if let map = track.adaptiveMap, track.grid != nil {
            return .value(try .init(adaptive: map, frameCount: track.analysis.frameCount))
        }
        if preparation.gridMode == .adaptive || (preparation.gridMode == .automatic && preparation.adaptiveMap != nil) {
            return .unknown
        }
        if let grid = track.grid {
            return fits(grid, track: track) ? .value(.init(fixed: grid)) : .unknown
        }
        return preparation.gridIsManual && preparation.gridWasEditedByUser == true ? .cleared : .unknown
    }

    private static func fits(_ grid: BeatGrid, track: Track) -> Bool {
        grid.sampleRate == track.analysis.sampleRate && (20...BeatGridMap.fastestSupportedBPM).contains(grid.bpm)
            && grid.anchorFrame < Double(track.analysis.frameCount)
    }

    private static func preparation(applying field: ExternalFieldState<ExternalLibraryBeatGrid>, to track: Track) throws
        -> Preparation
    {
        var preparation = track.preparation
        preparation.grid = nil
        preparation.adaptiveMap = nil
        preparation.gridMode = .fixed
        preparation.gridIsManual = true
        preparation.gridWasEditedByUser = true
        switch field {
        case .unknown:
            throw ExternalLibraryLocalGridSyncError.invalidProposal
        case .cleared:
            break
        case .value(let grid):
            switch grid.timing {
            case .fixed(let fixed):
                guard fits(fixed, track: track) else { throw ExternalLibraryLocalGridSyncError.invalidGrid }
                preparation.grid = fixed
            case .adaptive(let map):
                guard map.sampleRate == track.analysis.sampleRate else {
                    throw ExternalLibraryLocalGridSyncError.invalidGrid
                }
                do { try preparation.acceptAdaptive(map, frameCount: track.analysis.frameCount) } catch {
                    throw ExternalLibraryLocalGridSyncError.invalidGrid
                }
            }
        }
        return preparation
    }
}
