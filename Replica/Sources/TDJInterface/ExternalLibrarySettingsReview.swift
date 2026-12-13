import Foundation
import TDJCore

enum ExternalLibrarySettingsReviewError: LocalizedError, Equatable {
    case coverageRequired, unresolvedConflicts, conflictValueUnavailable

    var errorDescription: String? {
        switch self {
        case .coverageRequired: "Confirm which cues the export includes."
        case .unresolvedConflicts: "Resolve the conflicts before applying changes."
        case .conflictValueUnavailable: "Select a conflict with a verified library value."
        }
    }
}

struct ExternalLibrarySettingsReview: Sendable {
    enum Source: Sendable {
        case preparation(ExternalLibraryPreparationReview)
        case cues(ExternalLibraryCueReview)
        case playlists(ExternalLibraryPlaylistReview)

        var proposal: ExternalLibrarySyncProposal {
            switch self {
            case .preparation(let review): review.proposal
            case .cues(let review): review.proposal
            case .playlists(let review): review.proposal
            }
        }

        var trackLinks: [ExternalLibraryTrackLink] {
            switch self {
            case .preparation(let review): review.trackLinks
            case .cues(let review): review.trackLinks
            case .playlists(let review): review.state.trackLinks
            }
        }

        var playlistReview: ExternalLibraryPlaylistReview? {
            if case .playlists(let review) = self { return review }
            return nil
        }
    }

    struct TrackLabel: Sendable {
        let title: String
        let recordID: String
        let sampleRate: Double?
    }

    struct Change: Identifiable, Sendable {
        let id: Int
        let destination: ExternalLibrarySyncTarget
        let track: TrackLabel
        let field: ExternalLibrarySyncField
        let value: String
    }

    struct Conflict: Identifiable, Sendable {
        let id: Int
        let track: TrackLabel
        let field: ExternalLibrarySyncField
        let common: String
        let local: String
        let external: String
        let canUseExternal: Bool
    }

    let source: Source
    let localChanges: [Change]
    let externalChanges: [Change]
    let conflicts: [Conflict]
    var canConfirmMatches: Bool {
        if case .preparation(let review) = source { return review.canConfirmMatches }
        return source.playlistReview?.canConfirmMatches ?? false
    }
    var hasVerifiedKeys: Bool? {
        if case .preparation(let review) = source { return review.hasVerifiedKeys }
        return nil
    }
    var hasVerifiedGrids: Bool? {
        if case .preparation(let review) = source { return review.hasVerifiedGrids }
        return nil
    }
    var hasUnlinkedDestination: Bool { source.playlistReview?.hasUnlinkedDestination ?? false }
    var matchingFields: String { source.playlistReview == nil ? "keys" : "playlist fields" }
    var canApply: Bool { conflicts.isEmpty && !hasUnlinkedDestination && (!localChanges.isEmpty || canConfirmMatches) }

    init(source: Source, library: LibrarySnapshot, checkWorkAllowed: () throws -> Void) throws {
        self.source = source
        let ids = Dictionary(uniqueKeysWithValues: source.trackLinks.map { ($0.identity, $0.trackID) })
        func label(_ identity: ExternalLibrarySyncItemIdentity) -> TrackLabel {
            switch identity {
            case .track(let record):
                let track = ids[record].flatMap { library.track(id: $0) }
                return .init(
                    title: track?.title ?? "Track \(record.nativeID)", recordID: record.nativeID,
                    sampleRate: track?.analysis.sampleRate)
            case .playlist(let record):
                return .init(
                    title: source.playlistReview?.playlistTitles[record] ?? "Playlist \(record.nativeID)",
                    recordID: record.nativeID, sampleRate: nil)
            }
        }

        func describe(_ value: ExternalLibraryFieldValue, rate: Double?, target: ExternalLibrarySyncTarget) throws
            -> String
        {
            if let review = source.playlistReview {
                switch value {
                case .orderedTrackIDs(let state):
                    return try review.describeOrder(state, checkWorkAllowed: checkWorkAllowed)
                case .parentFolderID(let state):
                    return review.describeFolder(state, library: target)
                default: break
                }
            }
            return Self.describe(value, rate: rate)
        }

        var changes: [Change] = []
        for write in source.proposal.writes {
            try checkWorkAllowed()
            let track = label(write.itemIdentity)
            func append(_ field: ExternalLibrarySyncField, value: ExternalLibraryFieldValue) throws {
                changes.append(
                    .init(
                        id: changes.count, destination: write.target, track: track, field: field,
                        value: try describe(value, rate: track.sampleRate, target: write.target)))
            }
            if write.fields.beatGrid != .unknown { try append(.beatGrid, value: .beatGrid(write.fields.beatGrid)) }
            if write.fields.key != .unknown { try append(.key, value: .key(write.fields.key)) }
            if write.fields.cues != .unknown { try append(.cues, value: .cues(write.fields.cues)) }
            if write.fields.memoryMarks != .unknown {
                try append(.memoryMarks, value: .memoryMarks(write.fields.memoryMarks))
            }
            if write.fields.orderedTrackIDs != .unknown {
                try append(.orderedTrackIDs, value: .orderedTrackIDs(write.fields.orderedTrackIDs))
            }
            if write.fields.parentFolderID != .unknown {
                try append(.parentFolderID, value: .parentFolderID(write.fields.parentFolderID))
            }
        }
        localChanges = changes.filter { $0.destination == .local }
        externalChanges = changes.filter { $0.destination == .external }
        conflicts = try source.proposal.conflicts.enumerated().map { index, conflict in
            try checkWorkAllowed()
            let track = label(conflict.itemIdentity)
            return .init(
                id: index, track: track, field: conflict.field,
                common: try describe(conflict.base, rate: track.sampleRate, target: .local),
                local: try describe(conflict.local, rate: track.sampleRate, target: .local),
                external: try describe(conflict.external, rate: track.sampleRate, target: .external),
                canUseExternal: source.playlistReview?.availableConflictChoices.contains(index)
                    ?? conflict.canAcceptExternalValue)
        }
    }

    static func title(for field: ExternalLibrarySyncField) -> String {
        switch field {
        case .key: "Key"
        case .beatGrid: "Beat grid"
        case .cues: "Hot Cues"
        case .memoryMarks: "Memory cues and loops"
        case .mediaIdentity: "Linked audio"
        case .orderedTrackIDs: "Playlist order"
        case .parentFolderID: "Playlist folder"
        case .recordPresence: "Record availability"
        }
    }

    private static func describe(_ value: ExternalLibraryFieldValue, rate: Double?) -> String {
        switch value {
        case .key(let state): describe(state, using: KeyNotation.musical.format)
        case .beatGrid(let state): describe(state, using: describeGrid)
        case .cues(let state):
            describe(state) { slots in
                (0..<8).map { slot in
                    "Slot \(slot + 1) · \(slots[slot].map { describeCue($0, rate: rate) } ?? "Empty")"
                }.joined(separator: "\n")
            }
        case .memoryMarks(let state):
            describe(state) { marks in
                marks.isEmpty ? "Empty" : marks.map { describeCue($0, rate: rate) }.joined(separator: "\n")
            }
        case .mediaIdentity(let state): describe(state) { String($0.prefix(12)) }
        case .orderedTrackIDs(let state): describe(state) { $0.joined(separator: ", ") }
        case .parentFolderID(let state): describe(state) { $0 }
        case .recordPresence(let present): present ? "Present" : "Missing"
        }
    }

    private static func describe<Value: Sendable>(
        _ state: ExternalFieldState<Value>, using describeValue: (Value) -> String
    ) -> String {
        switch state {
        case .unknown: "Unknown"
        case .cleared: "Clear"
        case .value(let value): describeValue(value)
        }
    }

    private static func describeGrid(_ grid: ExternalLibraryBeatGrid) -> String {
        switch grid.timing {
        case .fixed(let fixed):
            let frame = fixed.frame(atBeat: Double(fixed.downbeatOffset))
            return "\(String(format: "%.3f", fixed.bpm)) BPM · beat 1 at \(time(frame, rate: fixed.sampleRate))"
        case .adaptive(let map):
            let frame = map.frame(atBeat: Double(map.downbeatOffset))
            return
                (["Adaptive grid · beat 1 at \(time(frame, rate: map.sampleRate))"]
                + map.anchors.map { anchor in
                    "Beat \(String(format: "%g", anchor.beat)) · \(time(anchor.frame, rate: map.sampleRate))"
                }).joined(separator: "\n")
        }
    }

    private static func describeCue(_ cue: PerformanceCue, rate: Double?) -> String {
        let start = time(cue.frame, rate: rate)
        let position = cue.loopEnd.map { "\(start) – \(time($0, rate: rate))" } ?? start
        let name = cue.sectionName ?? (cue.loopEnd == nil ? "Cue" : "Loop")
        return "\(name) · \(position)"
    }

    private static func time(_ frame: Double, rate: Double?) -> String {
        guard let rate, rate > 0 else { return String(format: "%g frames", frame) }
        return String(format: "%.3f s", frame / rate)
    }
}
