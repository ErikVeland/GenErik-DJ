import Foundation

package enum ExternalLibraryLocalPreparationSyncError: LocalizedError, Equatable {
    case invalidLink, invalidProposal, staleRevision, protectedGrid, protectedKey, invalidGrid, unverifiedSave

    package var errorDescription: String? {
        switch self {
        case .invalidLink: "The sync link does not match the local track."
        case .invalidProposal: "The update does not match the reviewed proposal."
        case .staleRevision: "The local preparation changed. Compare the libraries again."
        case .protectedGrid: "Unload the track or unlock its grid before applying the update."
        case .protectedKey: "Unload the track before applying the key change."
        case .invalidGrid: "The reviewed grid does not fit the linked audio."
        case .unverifiedSave: "Could not verify the saved changes in GenErik."
        }
    }
}

/// Compares linked preparation and stages reviewed edits to the local library.
package struct ExternalLibraryLocalPreparationSync: Sendable {
    package enum Field: Sendable { case beatGrid, key }

    private struct GridState: Encodable {
        let rate: Double
        let frameCount: Int64
        let locked: Bool
        let mode: GridMode
        let manual: Bool
        let edited: Bool
    }

    private struct KeyState: Encodable {
        let correctedKey: MusicalKey?
        let authority: KeyAuthority?
    }

    private struct TrackCapture: Encodable {
        let link: ExternalLibraryTrackLink
        let snapshot: ExternalLibraryTrackSnapshot
        let grid: GridState?
        let key: KeyState?
    }

    private let state: ExternalLibrarySyncState
    private let links: [ExternalLibraryTrackLink]
    private let field: Field

    package init(state: ExternalLibrarySyncState, field: Field = .beatGrid) throws {
        _ = try state.validatedTrackLinks()
        self.state = state
        self.field = field
        links = state.trackLinks.sorted { $0.identity.nativeID < $1.identity.nativeID }
    }

    package func capture(library: LibrarySnapshot, checkWorkAllowed: () throws -> Void = {}) throws
        -> ExternalLibrarySnapshot
    {
        let library = links.isEmpty ? library : library.preparingTrackLookup()
        let tracks = try links.map { link in
            try checkWorkAllowed()
            guard let track = link.localTrack(in: library) else {
                throw ExternalLibraryLocalPreparationSyncError.invalidLink
            }
            let preparation = track.preparation
            var snapshot = ExternalLibraryTrackSnapshot(
                identity: link.identity, mediaIdentity: .value(link.contentSHA256))
            switch field {
            case .beatGrid:
                snapshot.beatGrid = try Self.observeGrid(track)
                return TrackCapture(
                    link: link, snapshot: snapshot,
                    grid: .init(
                        rate: track.analysis.sampleRate, frameCount: track.analysis.frameCount,
                        locked: preparation.gridLocked, mode: preparation.gridMode, manual: preparation.gridIsManual,
                        edited: preparation.gridWasEditedByUser == true), key: nil)
            case .key:
                snapshot.key = track.keyDecision.key.map(ExternalFieldState.value) ?? .unknown
                return TrackCapture(
                    link: link, snapshot: snapshot, grid: nil,
                    key: .init(correctedKey: preparation.correctedKey, authority: preparation.correctedKeyAuthority))
            }
        }
        let revision = ExternalLibraryRevision(data: try JSONEncoder.sorted.encode(tracks))
        try checkWorkAllowed()
        return .init(
            kind: state.kind, libraryID: state.libraryID, sourceRevision: revision.digest,
            tracks: tracks.map(\.snapshot), playlists: [])
    }

    package func compare(
        with external: ExternalLibrarySnapshot, library: LibrarySnapshot, checkWorkAllowed: () throws -> Void = {}
    ) throws -> ExternalLibrarySyncProposal {
        let local = try capture(library: library, checkWorkAllowed: checkWorkAllowed)
        let identities = Set(local.tracks.map(\.identity))
        func selectedFields(in source: ExternalLibrarySnapshot) throws -> ExternalLibrarySnapshot {
            let tracks = try source.tracks.compactMap { track -> ExternalLibraryTrackSnapshot? in
                try checkWorkAllowed()
                guard identities.contains(track.identity) else { return nil }
                return .init(
                    identity: track.identity, mediaIdentity: track.mediaIdentity,
                    key: field == .key ? track.key : .unknown,
                    beatGrid: field == .beatGrid ? track.beatGrid : .unknown)
            }
            return .init(
                kind: source.kind, libraryID: source.libraryID, sourceRevision: source.sourceRevision,
                tracks: tracks, playlists: [])
        }
        let proposal = try ExternalLibrarySyncMerger.propose(
            base: selectedFields(in: state.commonSnapshot), local: local, external: selectedFields(in: external))
        try checkWorkAllowed()
        return proposal
    }

    package func confirmedCheckpoint(
        for proposal: ExternalLibrarySyncProposal, external: ExternalLibrarySnapshot, savedLibrary: LibrarySnapshot,
        checkWorkAllowed: () throws -> Void
    ) throws -> ExternalLibrarySyncState {
        guard proposal.conflicts.isEmpty, external.kind == state.kind, external.libraryID == state.libraryID,
            external.sourceRevision == proposal.externalRevision
        else { throw ExternalLibraryLocalPreparationSyncError.invalidProposal }
        let saved = try capture(library: savedLibrary, checkWorkAllowed: checkWorkAllowed)
        let localTracks = try ExternalLibrarySyncMerger.trackMap(saved)
        let externalTracks = try ExternalLibrarySyncMerger.trackMap(external)
        for write in proposal.writes where write.target == .local {
            try checkWorkAllowed()
            guard case .track(let identity) = write.itemIdentity, let saved = localTracks[identity],
                verifies(write.fields, on: saved)
            else { throw ExternalLibraryLocalPreparationSyncError.unverifiedSave }
        }
        let base = state.commonSnapshot
        let tracks = try base.tracks.map { original in
            try checkWorkAllowed()
            guard case .value = original.mediaIdentity, let local = localTracks[original.identity],
                let vendor = externalTracks[original.identity], local.mediaIdentity == original.mediaIdentity,
                vendor.mediaIdentity == original.mediaIdentity
            else { return original }
            var updated = original
            switch field {
            case .beatGrid:
                if local.beatGrid != .unknown && local.beatGrid == vendor.beatGrid { updated.beatGrid = local.beatGrid }
            case .key:
                if local.key != .unknown && local.key == vendor.key { updated.key = local.key }
            }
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
        guard proposal.conflicts.isEmpty else { throw ExternalLibraryLocalPreparationSyncError.invalidProposal }
        let writes = proposal.writes.filter { $0.target == .local }
        guard !writes.isEmpty else { return nil }
        guard try capture(library: library, checkWorkAllowed: checkWorkAllowed).sourceRevision == proposal.localRevision
        else {
            throw ExternalLibraryLocalPreparationSyncError.staleRevision
        }
        let localIDs = Dictionary(uniqueKeysWithValues: links.map { ($0.identity, $0.trackID) })
        let indices = Dictionary(
            library.tracks.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var changed = library
        var applied = Set<ExternalTrackIdentity>()
        for write in writes {
            try checkWorkAllowed()
            let fields = write.fields
            guard write.expectedRevision == proposal.localRevision,
                fields.cues == .unknown, fields.memoryMarks == .unknown,
                fields.parentFolderID == .unknown, fields.orderedTrackIDs == .unknown,
                case .track(let identity) = write.itemIdentity, let id = localIDs[identity], let index = indices[id],
                applied.insert(identity).inserted
            else { throw ExternalLibraryLocalPreparationSyncError.invalidProposal }
            let track = library.tracks[index]
            switch field {
            case .beatGrid:
                guard fields.key == .unknown else { throw ExternalLibraryLocalPreparationSyncError.invalidProposal }
                guard !protectedTracks.contains(id), !track.preparation.gridLocked else {
                    throw ExternalLibraryLocalPreparationSyncError.protectedGrid
                }
                changed.tracks[index].preparation = try Self.preparation(applying: fields.beatGrid, to: track)
            case .key:
                guard fields.beatGrid == .unknown, case .value(let key) = fields.key else {
                    throw ExternalLibraryLocalPreparationSyncError.invalidProposal
                }
                guard !protectedTracks.contains(id) else { throw ExternalLibraryLocalPreparationSyncError.protectedKey }
                var preparation = track.preparation
                preparation.correctedKey = key
                changed.tracks[index].applyPreparationRecordingKeyChange(preparation)
            }
        }
        changed.revision += 1
        return changed
    }

    private func verifies(_ fields: ExternalLibraryWriteFields, on track: ExternalLibraryTrackSnapshot) -> Bool {
        switch field {
        case .beatGrid: fields.beatGrid != .unknown && track.beatGrid == fields.beatGrid
        case .key: fields.key != .unknown && track.key == fields.key
        }
    }

    private static func observeGrid(_ track: Track) throws -> ExternalFieldState<ExternalLibraryBeatGrid> {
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
            throw ExternalLibraryLocalPreparationSyncError.invalidProposal
        case .cleared:
            break
        case .value(let grid):
            switch grid.timing {
            case .fixed(let fixed):
                guard fits(fixed, track: track) else { throw ExternalLibraryLocalPreparationSyncError.invalidGrid }
                preparation.grid = fixed
            case .adaptive(let map):
                guard map.sampleRate == track.analysis.sampleRate else {
                    throw ExternalLibraryLocalPreparationSyncError.invalidGrid
                }
                do { try preparation.acceptAdaptive(map, frameCount: track.analysis.frameCount) } catch {
                    throw ExternalLibraryLocalPreparationSyncError.invalidGrid
                }
            }
        }
        return preparation
    }
}
