import Foundation

package enum ExternalLibraryLocalCueSyncError: Error, Equatable, LocalizedError {
    case invalidLink, staleRevision, invalidProposal, invalidCue, unverifiedSave

    package var errorDescription: String? {
        switch self {
        case .invalidLink: "The sync link does not match the local track."
        case .staleRevision: "Local preparation changed. Compare the libraries again."
        case .invalidProposal: "The cue update does not match the reviewed sync proposal."
        case .invalidCue: "A sync cue targets a grid slot or lies outside the track."
        case .unverifiedSave: "The saved GenErik cues could not be verified."
        }
    }
}

/// Captures and stages the local cue fields of existing linked tracks.
package struct ExternalLibraryLocalCueSync: Sendable {
    private struct LinkedTrack: Encodable {
        let link: ExternalLibraryTrackLink
        let mediaFilename: String
        let sampleRate: Double
        let frameCount: Int64
        let slots: [Int: PerformanceCue]
        let memoryMarks: [PerformanceCue]

        var gridSlots: [Int: PerformanceCue] { slots.filter { $0.value.category == .grid } }
        var hotCues: [Int: PerformanceCue] { slots.filter { $0.value.category != .grid } }

        var snapshot: ExternalLibraryTrackSnapshot {
            let hotCues = self.hotCues
            return .init(
                identity: link.identity, mediaIdentity: .value(link.contentSHA256),
                cues: hotCues.isEmpty ? .cleared : .value(hotCues),
                memoryMarks: memoryMarks.isEmpty ? .cleared : .value(memoryMarks))
        }
    }

    private struct CapturedState: Encodable {
        let kind: ExternalLibraryKind
        let libraryID: String
        let tracks: [LinkedTrack]

        func revision() throws -> String {
            ExternalLibraryRevision(data: try JSONEncoder.sorted.encode(self)).digest
        }
    }

    private let syncState: ExternalLibrarySyncState

    package init(state: ExternalLibrarySyncState) throws {
        _ = try state.validatedTrackLinks()
        syncState = state
    }

    package func capture(
        library: LibrarySnapshot, performance: PerformancePreparation, checkWorkAllowed: () throws -> Void = {}
    ) throws
        -> ExternalLibrarySnapshot
    {
        let state = try captureState(library: library, performance: performance, checkWorkAllowed: checkWorkAllowed)
        return .init(
            kind: syncState.kind, libraryID: syncState.libraryID, sourceRevision: try state.revision(),
            tracks: state.tracks.map(\.snapshot), playlists: [])
    }

    package func compare(
        with external: ExternalLibrarySnapshot, library: LibrarySnapshot, performance: PerformancePreparation,
        includeHotCues: Bool, includeMemoryMarks: Bool, checkWorkAllowed: () throws -> Void
    ) throws -> ExternalLibrarySyncProposal {
        try checkWorkAllowed()
        let local = try capture(library: library, performance: performance, checkWorkAllowed: checkWorkAllowed)
        let linkedIDs = Set(local.tracks.map(\.identity))
        func cueFields(in source: ExternalLibrarySnapshot) throws -> ExternalLibrarySnapshot {
            let tracks = try source.tracks.compactMap { track -> ExternalLibraryTrackSnapshot? in
                try checkWorkAllowed()
                guard linkedIDs.contains(track.identity) else { return nil }
                return .init(
                    identity: track.identity, mediaIdentity: track.mediaIdentity,
                    cues: includeHotCues ? track.cues : .unknown,
                    memoryMarks: includeMemoryMarks ? track.memoryMarks : .unknown)
            }
            return .init(
                kind: source.kind, libraryID: source.libraryID, sourceRevision: source.sourceRevision,
                tracks: tracks, playlists: [])
        }

        let proposal = try ExternalLibrarySyncMerger.propose(
            base: cueFields(in: syncState.commonSnapshot), local: cueFields(in: local),
            external: cueFields(in: external))
        try checkWorkAllowed()
        return proposal
    }

    /// Advance cue fields that the saved local state and verified vendor export both report.
    package func confirmedCheckpoint(
        for proposal: ExternalLibrarySyncProposal, external: ExternalLibrarySnapshot, library: LibrarySnapshot,
        savedPerformance: PerformancePreparation, includeHotCues: Bool, includeMemoryMarks: Bool,
        checkWorkAllowed: () throws -> Void
    ) throws -> ExternalLibrarySyncState {
        guard proposal.conflicts.isEmpty, external.kind == syncState.kind, external.libraryID == syncState.libraryID,
            external.sourceRevision == proposal.externalRevision
        else { throw ExternalLibraryLocalCueSyncError.invalidProposal }
        let saved = try capture(library: library, performance: savedPerformance, checkWorkAllowed: checkWorkAllowed)
        let localTracks = try ExternalLibrarySyncMerger.trackMap(saved)
        let vendorTracks = try ExternalLibrarySyncMerger.trackMap(external)
        var writtenCueTracks = Set<ExternalTrackIdentity>()
        for write in proposal.writes where write.target == .local {
            try checkWorkAllowed()
            guard case .track(let identity) = write.itemIdentity, let track = localTracks[identity],
                write.fields.cues == .unknown
                    || Self.replacement(write.fields.cues, empty: [:]) == Self.replacement(track.cues, empty: [:]),
                write.fields.memoryMarks == .unknown
                    || Self.replacement(write.fields.memoryMarks, empty: [])
                        == Self.replacement(track.memoryMarks, empty: [])
            else { throw ExternalLibraryLocalCueSyncError.unverifiedSave }
            if write.fields.cues != .unknown { writtenCueTracks.insert(identity) }
        }

        let base = syncState.commonSnapshot
        let tracks = try base.tracks.map { track in
            try checkWorkAllowed()
            guard case .value = track.mediaIdentity,
                let local = localTracks[track.identity], let vendor = vendorTracks[track.identity],
                local.mediaIdentity == track.mediaIdentity, vendor.mediaIdentity == track.mediaIdentity
            else { return track }
            var updated = track
            if includeHotCues, let localSlots = Self.replacement(local.cues, empty: [:]),
                let vendorSlots = Self.replacement(vendor.cues, empty: [:])
            {
                if localSlots == vendorSlots {
                    updated.cues = localSlots.isEmpty ? .cleared : .value(localSlots)
                } else if writtenCueTracks.contains(track.identity),
                    var agreed = Self.replacement(track.cues, empty: [:])
                {
                    let slots = Set(agreed.keys).union(localSlots.keys).union(vendorSlots.keys)
                    for slot in slots where localSlots[slot] == vendorSlots[slot] { agreed[slot] = localSlots[slot] }
                    updated.cues = agreed.isEmpty ? .cleared : .value(agreed)
                }
            }
            if includeMemoryMarks, let value = Self.replacement(local.memoryMarks, empty: []),
                value == Self.replacement(vendor.memoryMarks, empty: [])
            {
                updated.memoryMarks = value.isEmpty ? .cleared : .value(value)
            }
            return updated
        }
        let checkpoint = ExternalLibrarySnapshot(
            kind: base.kind, libraryID: base.libraryID, sourceRevision: base.sourceRevision,
            tracks: tracks, playlists: base.playlists)
        return .init(
            kind: syncState.kind, libraryID: syncState.libraryID, commonSnapshot: checkpoint,
            localRevision: syncState.localRevision, externalRevision: syncState.externalRevision,
            trackLinks: syncState.trackLinks, documentBookmark: syncState.documentBookmark)
    }

    /// Call with the latest state inside the local preparation writer's transaction.
    package func stage(
        _ proposal: ExternalLibrarySyncProposal, library: LibrarySnapshot, performance: PerformancePreparation,
        checkWorkAllowed: () throws -> Void = {}
    ) throws -> PerformancePreparation {
        try checkWorkAllowed()
        guard proposal.conflicts.isEmpty else { throw ExternalLibraryLocalCueSyncError.invalidProposal }
        let state = try captureState(library: library, performance: performance, checkWorkAllowed: checkWorkAllowed)
        try checkWorkAllowed()
        guard try state.revision() == proposal.localRevision else {
            throw ExternalLibraryLocalCueSyncError.staleRevision
        }
        let tracks = Dictionary(uniqueKeysWithValues: state.tracks.map { ($0.link.identity, $0) })
        var updated = performance
        var applied = Set<ExternalTrackIdentity>()
        for write in proposal.writes where write.target == .local {
            try checkWorkAllowed()
            let fields = write.fields
            guard write.expectedRevision == proposal.localRevision, !fields.isEmpty,
                fields.key == .unknown, fields.beatGrid == .unknown,
                fields.orderedTrackIDs == .unknown, fields.parentFolderID == .unknown,
                case .track(let identity) = write.itemIdentity, let track = tracks[identity],
                applied.insert(identity).inserted
            else { throw ExternalLibraryLocalCueSyncError.invalidProposal }
            if let cues = Self.replacement(fields.cues, empty: [:]) {
                try Self.stageCues(cues, clearing: fields.cues == .cleared, track: track, performance: &updated)
            }
            if let marks = Self.replacement(fields.memoryMarks, empty: []) {
                guard marks.allSatisfy({ $0.category != .grid && $0.fits(before: Double(track.frameCount)) })
                else { throw ExternalLibraryLocalCueSyncError.invalidCue }
                if updated.memoryMarksByTrack == nil { updated.memoryMarksByTrack = [:] }
                updated.memoryMarksByTrack?[track.link.trackID] = marks
            }
        }
        try checkWorkAllowed()
        return updated
    }

    private func captureState(
        library: LibrarySnapshot, performance: PerformancePreparation, checkWorkAllowed: () throws -> Void = {}
    ) throws -> CapturedState {
        guard !syncState.libraryID.isEmpty else { throw ExternalLibraryLocalCueSyncError.invalidLink }
        let links = syncState.trackLinks
        let library = links.isEmpty ? library : library.preparingTrackLookup()
        let linkedTracks = try links.sorted { $0.identity.nativeID < $1.identity.nativeID }.map { link in
            try checkWorkAllowed()
            guard let track = link.localTrack(in: library) else { throw ExternalLibraryLocalCueSyncError.invalidLink }
            let frameLimit = Double(track.analysis.frameCount)
            let slots = performance.cues[link.trackID] ?? [:]
            let memoryMarks = performance.memoryMarksByTrack?[link.trackID] ?? []
            guard slots.allSatisfy({ (0..<8).contains($0.key) && $0.value.fits(before: frameLimit) }),
                memoryMarks.allSatisfy({ $0.category != .grid && $0.fits(before: frameLimit) })
            else { throw ExternalLibraryLocalCueSyncError.invalidCue }
            return LinkedTrack(
                link: link, mediaFilename: track.mediaFilename, sampleRate: track.analysis.sampleRate,
                frameCount: track.analysis.frameCount, slots: slots, memoryMarks: memoryMarks)
        }
        return .init(kind: syncState.kind, libraryID: syncState.libraryID, tracks: linkedTracks)
    }

    private static func replacement<Value: Sendable>(_ field: ExternalFieldState<Value>, empty: Value) -> Value? {
        switch field {
        case .unknown: nil
        case .cleared: empty
        case .value(let value): value
        }
    }

    private static func stageCues(
        _ cues: [Int: PerformanceCue], clearing: Bool, track: LinkedTrack, performance: inout PerformancePreparation
    ) throws {
        let reserved = track.gridSlots
        guard
            cues.allSatisfy({
                (0..<8).contains($0.key) && reserved[$0.key] == nil
                    && $0.value.category != .grid && $0.value.fits(before: Double(track.frameCount))
            })
        else { throw ExternalLibraryLocalCueSyncError.invalidCue }
        performance.cues[track.link.trackID] = cues.merging(reserved) { _, gridCue in gridCue }
        if var history = performance.traktorCueHistory?[track.link.trackID] {
            let cleared =
                clearing
                ? Set(0..<8).subtracting(reserved.keys)
                : Set(track.hotCues.keys).subtracting(cues.keys)
            history.protectedEmptySlots.formUnion(cleared)
            performance.traktorCueHistory?[track.link.trackID] = history
        }
    }
}
