import Foundation

/// A preview binds all proposed changes to one library state. Applying it never writes external files.
public struct KeyImportPlan: Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public let trackID: String
        public let before: KeyDecision
        public let after: KeyDecision
        public let addsEvidence: Bool
    }
    public let policyVersion = KeyGovernancePolicy.version
    public let manifestSHA256: String
    public let expectedRevision: Int
    public let changes: [Change]
    private let expectedTracks: [Track]
    private let proposedTracks: [Track]

    public init(manifest: KeyImportManifest, library: LibrarySnapshot) throws {
        try manifest.validate()
        expectedRevision = library.revision
        manifestSHA256 = try KeyImportManifest.digest(manifest)
        var expected: [Track] = []
        var proposed: [Track] = []
        var changes: [Change] = []
        for entry in manifest.entries {
            guard var track = library.track(id: entry.contentSHA256) else {
                throw CoreError.invalidAudio("Every imported key needs an exact existing track identity.")
            }
            expected.append(track)
            let before = track.keyDecision
            var state = track.keyGovernance ?? .init()
            try state.validate(trackID: track.id)
            let observation = try KeyObservation(manifest: manifest, entry: entry, digest: manifestSHA256)
            let addsEvidence = !state.observations.contains { $0.id == observation.id }
            if addsEvidence {
                state.observations.append(observation)
                if observation.source == .mixedInKey && state.acceptedMixedInKeyID == nil {
                    state.acceptedMixedInKeyID = observation.id
                }
                track.keyGovernance = state
                state.events.append(.init(action: "import", observationID: observation.id, decision: track.keyDecision))
                track.keyGovernance = state
                try state.validate(trackID: track.id)
            }
            proposed.append(track)
            changes.append(
                .init(trackID: track.id, before: before, after: track.keyDecision, addsEvidence: addsEvidence))
        }
        expectedTracks = expected
        proposedTracks = proposed
        self.changes = changes
    }

    public func applying(to library: LibrarySnapshot) throws -> LibrarySnapshot {
        guard library.revision == expectedRevision else { throw CoreError.staleContext }
        return try stage(in: library, checkWorkAllowed: {}).snapshot
    }

    /**
     * Checks the reviewed track records again before an in-flight save retries.
     */
    func stage(in library: LibrarySnapshot, checkWorkAllowed: () throws -> Void) throws
        -> (snapshot: LibrarySnapshot, updates: [(index: Int, track: Track)])
    {
        var changed = library
        var updates: [(index: Int, track: Track)] = []
        for offset in expectedTracks.indices {
            try checkWorkAllowed()
            let expected = expectedTracks[offset]
            guard let index = library.trackIndex(id: expected.id), library.tracks[index] == expected else {
                throw CoreError.staleContext
            }
            guard changes[offset].addsEvidence else { continue }
            let proposed = proposedTracks[offset]
            changed.replaceTrack(at: index, with: proposed)
            updates.append((index, proposed))
        }
        if !updates.isEmpty { changed.revision += 1 }
        return (changed, updates)
    }
}
