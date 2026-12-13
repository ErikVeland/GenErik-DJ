import Foundation

package enum ExternalLibraryLocalCueSyncError: Error, Equatable, LocalizedError {
    case invalidLink, staleRevision, invalidProposal, invalidCue

    package var errorDescription: String? {
        switch self {
        case .invalidLink: "The sync link does not match the local track."
        case .staleRevision: "Local preparation changed. Compare the libraries again."
        case .invalidProposal: "The cue update does not match the reviewed sync proposal."
        case .invalidCue: "A sync cue targets a grid slot or lies outside the track."
        }
    }
}

/// Captures and stages the local cue fields of existing linked tracks.
package struct ExternalLibraryLocalCueSync: Sendable {
    package struct Link: Encodable, Sendable {
        let identity: ExternalTrackIdentity
        let trackID: String
        let contentSHA256: String

        package init(identity: ExternalTrackIdentity, trackID: String, contentSHA256: String) {
            self.identity = identity
            self.trackID = trackID
            self.contentSHA256 = contentSHA256
        }
    }

    private struct LinkedTrack: Encodable {
        let link: Link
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

    private let kind: ExternalLibraryKind
    private let libraryID: String
    private let links: [Link]

    package init(kind: ExternalLibraryKind, libraryID: String, links: [Link]) {
        self.kind = kind
        self.libraryID = libraryID
        self.links = links
    }

    package func capture(library: LibrarySnapshot, performance: PerformancePreparation) throws
        -> ExternalLibrarySnapshot
    {
        let state = try captureState(library: library, performance: performance)
        return .init(
            kind: kind, libraryID: libraryID, sourceRevision: try state.revision(),
            tracks: state.tracks.map(\.snapshot), playlists: [])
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
        guard !libraryID.isEmpty, Set(links.map(\.identity)).count == links.count,
            Set(links.map(\.trackID)).count == links.count
        else { throw ExternalLibraryLocalCueSyncError.invalidLink }
        let linkedTracks = try links.sorted { $0.identity.nativeID < $1.identity.nativeID }.map { link in
            try checkWorkAllowed()
            guard link.identity.libraryID == libraryID, !link.identity.nativeID.isEmpty, !link.contentSHA256.isEmpty,
                let track = library.track(id: link.trackID), track.analysis.contentSHA256 == link.contentSHA256,
                track.analysis.sampleRate.isFinite, track.analysis.sampleRate > 0, track.analysis.frameCount > 0
            else { throw ExternalLibraryLocalCueSyncError.invalidLink }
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
        return .init(kind: kind, libraryID: libraryID, tracks: linkedTracks)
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
