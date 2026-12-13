import Foundation

public enum ExternalLibrarySyncTarget: String, Codable, Equatable, Sendable {
    case local
    case external
}

public enum ExternalLibrarySyncItemIdentity: Codable, Equatable, Hashable, Sendable {
    case track(ExternalTrackIdentity)
    case playlist(ExternalPlaylistIdentity)
}

public enum ExternalLibrarySyncField: String, Codable, Equatable, Sendable {
    case key
    case beatGrid
    case cues
    case memoryMarks
    case mediaIdentity
    case orderedTrackIDs
    case parentFolderID
    case recordPresence
}

public enum ExternalLibraryFieldValue: Codable, Equatable, Sendable {
    case key(ExternalFieldState<MusicalKey>)
    case beatGrid(ExternalFieldState<ExternalLibraryBeatGrid>)
    case cues(ExternalFieldState<[Int: PerformanceCue]>)
    case memoryMarks(ExternalFieldState<[PerformanceCue]>)
    case mediaIdentity(ExternalFieldState<String>)
    case orderedTrackIDs(ExternalFieldState<[String]>)
    case parentFolderID(ExternalFieldState<String>)
    case recordPresence(Bool)
}

public struct ExternalLibraryWriteFields: Codable, Equatable, Sendable {
    public var key: ExternalFieldState<MusicalKey> = .unknown
    public var beatGrid: ExternalFieldState<ExternalLibraryBeatGrid> = .unknown
    public var cues: ExternalFieldState<[Int: PerformanceCue]> = .unknown
    public var orderedTrackIDs: ExternalFieldState<[String]> = .unknown
    public var parentFolderID: ExternalFieldState<String> = .unknown
    public var memoryMarks: ExternalFieldState<[PerformanceCue]> {
        get { storedMemoryMarks ?? .unknown }
        set { storedMemoryMarks = newValue == .unknown ? nil : newValue }
    }
    private var storedMemoryMarks: ExternalFieldState<[PerformanceCue]>?

    private enum CodingKeys: String, CodingKey {
        case key, beatGrid, cues, orderedTrackIDs, parentFolderID
        case storedMemoryMarks = "memoryMarks"
    }

    public init() {}

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        key = try fields.decode(ExternalFieldState<MusicalKey>.self, forKey: .key)
        beatGrid = try fields.decode(ExternalFieldState<ExternalLibraryBeatGrid>.self, forKey: .beatGrid)
        cues = try fields.decode(ExternalFieldState<[Int: PerformanceCue]>.self, forKey: .cues)
        orderedTrackIDs = try fields.decode(ExternalFieldState<[String]>.self, forKey: .orderedTrackIDs)
        parentFolderID = try fields.decode(ExternalFieldState<String>.self, forKey: .parentFolderID)
        memoryMarks =
            try fields.decodeIfPresent(ExternalFieldState<[PerformanceCue]>.self, forKey: .storedMemoryMarks)
            ?? .unknown
    }

    public var isEmpty: Bool {
        key == .unknown && beatGrid == .unknown && cues == .unknown && orderedTrackIDs == .unknown
            && parentFolderID == .unknown && memoryMarks == .unknown
    }
}

public struct ExternalLibraryWriteProposal: Codable, Equatable, Sendable {
    public let target: ExternalLibrarySyncTarget
    public let itemIdentity: ExternalLibrarySyncItemIdentity
    public let expectedRevision: String
    public let fields: ExternalLibraryWriteFields

    public init(
        target: ExternalLibrarySyncTarget,
        itemIdentity: ExternalLibrarySyncItemIdentity,
        expectedRevision: String,
        fields: ExternalLibraryWriteFields
    ) {
        self.target = target
        self.itemIdentity = itemIdentity
        self.expectedRevision = expectedRevision
        self.fields = fields
    }
}

public struct ExternalLibrarySyncConflict: Codable, Equatable, Sendable {
    public let itemIdentity: ExternalLibrarySyncItemIdentity
    public let field: ExternalLibrarySyncField
    public let base: ExternalLibraryFieldValue
    public let local: ExternalLibraryFieldValue
    public let external: ExternalLibraryFieldValue

    public init(
        itemIdentity: ExternalLibrarySyncItemIdentity,
        field: ExternalLibrarySyncField,
        base: ExternalLibraryFieldValue,
        local: ExternalLibraryFieldValue,
        external: ExternalLibraryFieldValue
    ) {
        self.itemIdentity = itemIdentity
        self.field = field
        self.base = base
        self.local = local
        self.external = external
    }

    package var canAcceptExternalValue: Bool { incomingResolution != nil }

    fileprivate var incomingResolution: ExternalLibraryWriteFields? {
        var fields = ExternalLibraryWriteFields()
        switch (itemIdentity, field, external) {
        case (.track, .key, .key(.value(let key))):
            fields.key = .value(key)
        case (.track, .beatGrid, .beatGrid(let grid)) where grid != .unknown:
            fields.beatGrid = grid
        case (.track, .cues, .cues(let cues)) where cues != .unknown:
            fields.cues = cues
            if case .cues(let baseline) = base, case .cues(.value(let localSlots)) = local,
                case .value(let vendorSlots) = cues, let baseSlots = ExternalLibrarySyncMerger.hotCueSlots(baseline),
                let merged = ExternalLibrarySyncMerger.mergeHotCueSlots(
                    base: baseSlots, local: localSlots, external: vendorSlots, preferExternalOnConflict: true)
            {
                fields.cues = .value(merged)
            }
        case (.track, .memoryMarks, .memoryMarks(let marks)) where marks != .unknown:
            fields.memoryMarks = marks
        case (.playlist, .orderedTrackIDs, .orderedTrackIDs(let order)) where order != .unknown:
            fields.orderedTrackIDs = order
        case (.playlist, .parentFolderID, .parentFolderID(let folder)) where folder != .unknown:
            fields.parentFolderID = folder
        default:
            return nil
        }
        return fields
    }
}

public struct ExternalLibrarySyncProposal: Codable, Equatable, Sendable {
    public let localRevision: String
    public let externalRevision: String
    public let writes: [ExternalLibraryWriteProposal]
    public let conflicts: [ExternalLibrarySyncConflict]

    public init(
        localRevision: String,
        externalRevision: String,
        writes: [ExternalLibraryWriteProposal],
        conflicts: [ExternalLibrarySyncConflict]
    ) {
        self.localRevision = localRevision
        self.externalRevision = externalRevision
        self.writes = writes
        self.conflicts = conflicts
    }

    /// Stages only the selected conflict. The caller must first compare the current libraries again.
    package func acceptingExternalConflict(at index: Int) -> Self? {
        guard conflicts.indices.contains(index), let fields = conflicts[index].incomingResolution else { return nil }
        let conflict = conflicts[index]
        let edit = ExternalLibraryWriteProposal(
            target: .local, itemIdentity: conflict.itemIdentity, expectedRevision: localRevision, fields: fields)
        return .init(localRevision: localRevision, externalRevision: externalRevision, writes: [edit], conflicts: [])
    }
}

public enum ExternalLibrarySyncError: Error, Equatable, Sendable {
    case mismatchedLibrary
    case missingRevision
    case duplicateTrackIdentity(ExternalTrackIdentity)
    case duplicatePlaylistIdentity(ExternalPlaylistIdentity)
}

/// Reads a vendor library and applies only the external writes in a validated sync proposal.
public protocol ExternalLibraryAdapter: ExternalLibraryReader {
    func write(_ proposal: ExternalLibrarySyncProposal, to data: Data) throws -> Data
}

public enum ExternalLibrarySyncMerger {
    public static func propose(
        base: ExternalLibrarySnapshot,
        local: ExternalLibrarySnapshot,
        external: ExternalLibrarySnapshot
    ) throws -> ExternalLibrarySyncProposal {
        guard base.kind == local.kind, base.kind == external.kind,
            base.libraryID == local.libraryID, base.libraryID == external.libraryID
        else { throw ExternalLibrarySyncError.mismatchedLibrary }
        guard !base.sourceRevision.isEmpty, !local.sourceRevision.isEmpty, !external.sourceRevision.isEmpty else {
            throw ExternalLibrarySyncError.missingRevision
        }

        let baseTracks = try trackMap(base)
        let localTracks = try trackMap(local)
        let externalTracks = try trackMap(external)
        let basePlaylists = try playlistMap(base)
        let localPlaylists = try playlistMap(local)
        let externalPlaylists = try playlistMap(external)

        var localWrites: [ExternalLibraryWriteProposal] = []
        var externalWrites: [ExternalLibraryWriteProposal] = []
        var conflicts: [ExternalLibrarySyncConflict] = []
        var linkedTrackIDs = Set<String>()

        for identity in baseTracks.keys.sorted(by: trackIdentityOrder) {
            guard let baseTrack = baseTracks[identity] else { continue }
            guard let localTrack = localTracks[identity], let externalTrack = externalTracks[identity] else {
                let localPresent = localTracks[identity] != nil
                let externalPresent = externalTracks[identity] != nil
                if localPresent != externalPresent {
                    conflicts.append(
                        .init(
                            itemIdentity: .track(identity), field: .recordPresence, base: .recordPresence(true),
                            local: .recordPresence(localPresent), external: .recordPresence(externalPresent)))
                }
                continue
            }

            if mediaIdentityUnverifiedOrChanged(
                base: baseTrack.mediaIdentity, local: localTrack.mediaIdentity,
                external: externalTrack.mediaIdentity)
            {
                conflicts.append(
                    .init(
                        itemIdentity: .track(identity), field: .mediaIdentity,
                        base: .mediaIdentity(baseTrack.mediaIdentity), local: .mediaIdentity(localTrack.mediaIdentity),
                        external: .mediaIdentity(externalTrack.mediaIdentity)))
                continue
            }
            linkedTrackIDs.insert(identity.nativeID)

            var localFields = ExternalLibraryWriteFields()
            var externalFields = ExternalLibraryWriteFields()
            mergeField(
                base: baseTrack.key, local: localTrack.key, external: externalTrack.key, field: .key,
                identity: .track(identity), wrap: ExternalLibraryFieldValue.key,
                setLocal: { localFields.key = $0 }, setExternal: { externalFields.key = $0 }, conflicts: &conflicts)
            mergeField(
                base: baseTrack.beatGrid, local: localTrack.beatGrid, external: externalTrack.beatGrid,
                field: .beatGrid, identity: .track(identity), wrap: ExternalLibraryFieldValue.beatGrid,
                setLocal: { localFields.beatGrid = $0 }, setExternal: { externalFields.beatGrid = $0 },
                conflicts: &conflicts)
            mergeCues(
                base: baseTrack.cues, local: localTrack.cues, external: externalTrack.cues, identity: .track(identity),
                setLocal: { localFields.cues = $0 }, setExternal: { externalFields.cues = $0 },
                conflicts: &conflicts)
            mergeField(
                base: baseTrack.memoryMarks, local: localTrack.memoryMarks, external: externalTrack.memoryMarks,
                field: .memoryMarks, identity: .track(identity), wrap: ExternalLibraryFieldValue.memoryMarks,
                setLocal: { localFields.memoryMarks = $0 }, setExternal: { externalFields.memoryMarks = $0 },
                conflicts: &conflicts)
            appendWrites(
                identity: .track(identity), localFields: localFields, externalFields: externalFields,
                localRevision: local.sourceRevision, externalRevision: external.sourceRevision,
                localWrites: &localWrites, externalWrites: &externalWrites)
        }

        for identity in basePlaylists.keys.sorted(by: playlistIdentityOrder) {
            guard let basePlaylist = basePlaylists[identity] else { continue }
            guard let localPlaylist = localPlaylists[identity], let externalPlaylist = externalPlaylists[identity]
            else {
                let localPresent = localPlaylists[identity] != nil
                let externalPresent = externalPlaylists[identity] != nil
                if localPresent != externalPresent {
                    conflicts.append(
                        .init(
                            itemIdentity: .playlist(identity), field: .recordPresence, base: .recordPresence(true),
                            local: .recordPresence(localPresent), external: .recordPresence(externalPresent)))
                }
                continue
            }

            var localFields = ExternalLibraryWriteFields()
            var externalFields = ExternalLibraryWriteFields()
            mergeField(
                base: basePlaylist.orderedTrackIDs, local: localPlaylist.orderedTrackIDs,
                external: externalPlaylist.orderedTrackIDs, field: .orderedTrackIDs,
                identity: .playlist(identity), wrap: ExternalLibraryFieldValue.orderedTrackIDs,
                setLocal: { localFields.orderedTrackIDs = $0 }, setExternal: { externalFields.orderedTrackIDs = $0 },
                conflicts: &conflicts)
            if !playlistOrderUsesLinkedTracks(localFields.orderedTrackIDs, replacing: localPlaylist.orderedTrackIDs,
                                             isLinked: linkedTrackIDs.contains)
                || !playlistOrderUsesLinkedTracks(externalFields.orderedTrackIDs, replacing: externalPlaylist.orderedTrackIDs,
                                                  isLinked: linkedTrackIDs.contains)
            {
                localFields.orderedTrackIDs = .unknown
                externalFields.orderedTrackIDs = .unknown
                conflicts.append(
                    .init(
                        itemIdentity: .playlist(identity), field: .orderedTrackIDs,
                        base: .orderedTrackIDs(basePlaylist.orderedTrackIDs),
                        local: .orderedTrackIDs(localPlaylist.orderedTrackIDs),
                        external: .orderedTrackIDs(externalPlaylist.orderedTrackIDs)))
            }
            mergeField(
                base: basePlaylist.parentFolderID, local: localPlaylist.parentFolderID,
                external: externalPlaylist.parentFolderID, field: .parentFolderID,
                identity: .playlist(identity), wrap: ExternalLibraryFieldValue.parentFolderID,
                setLocal: { localFields.parentFolderID = $0 }, setExternal: { externalFields.parentFolderID = $0 },
                conflicts: &conflicts)
            appendWrites(
                identity: .playlist(identity), localFields: localFields, externalFields: externalFields,
                localRevision: local.sourceRevision, externalRevision: external.sourceRevision,
                localWrites: &localWrites, externalWrites: &externalWrites)
        }

        return ExternalLibrarySyncProposal(
            localRevision: local.sourceRevision, externalRevision: external.sourceRevision,
            writes: localWrites + externalWrites, conflicts: conflicts)
    }

    private enum FieldMerge<Value: Sendable> {
        case unchanged
        case writeLocal(ExternalFieldState<Value>)
        case writeExternal(ExternalFieldState<Value>)
        case conflict
    }

    fileprivate typealias CueMap = [Int: PerformanceCue]

    fileprivate static func hotCueSlots(_ state: ExternalFieldState<CueMap>) -> CueMap? {
        switch state {
        case .value(let slots): slots
        case .cleared: [:]
        case .unknown: nil
        }
    }

    private static func mergeCues(
        base: ExternalFieldState<CueMap>,
        local: ExternalFieldState<CueMap>,
        external: ExternalFieldState<CueMap>,
        identity: ExternalLibrarySyncItemIdentity,
        setLocal: (ExternalFieldState<CueMap>) -> Void,
        setExternal: (ExternalFieldState<CueMap>) -> Void,
        conflicts: inout [ExternalLibrarySyncConflict]
    ) {
        if local == external { return }
        guard let baseSlots = hotCueSlots(base), case .value(let localSlots) = local,
            case .value(let externalSlots) = external
        else {
            mergeField(
                base: base, local: local, external: external, field: .cues, identity: identity,
                wrap: ExternalLibraryFieldValue.cues, setLocal: setLocal, setExternal: setExternal,
                conflicts: &conflicts)
            return
        }

        guard let merged = mergeHotCueSlots(base: baseSlots, local: localSlots, external: externalSlots) else {
            conflicts.append(
                .init(
                    itemIdentity: identity, field: .cues, base: .cues(base), local: .cues(local),
                    external: .cues(external)))
            return
        }
        if merged != localSlots { setLocal(.value(merged)) }
        if merged != externalSlots { setExternal(.value(merged)) }
    }

    fileprivate static func mergeHotCueSlots(
        base: CueMap, local: CueMap, external: CueMap, preferExternalOnConflict: Bool = false
    ) -> CueMap? {
        var merged = local
        for slot in Set(base.keys).union(external.keys) where external[slot] != base[slot] {
            guard preferExternalOnConflict || local[slot] == base[slot] || local[slot] == external[slot] else {
                return nil
            }
            merged[slot] = external[slot]
        }
        return merged
    }

    private static func mergeField<Value: Equatable & Sendable>(
        base: ExternalFieldState<Value>,
        local: ExternalFieldState<Value>,
        external: ExternalFieldState<Value>,
        field: ExternalLibrarySyncField,
        identity: ExternalLibrarySyncItemIdentity,
        wrap: (ExternalFieldState<Value>) -> ExternalLibraryFieldValue,
        setLocal: (ExternalFieldState<Value>) -> Void,
        setExternal: (ExternalFieldState<Value>) -> Void,
        conflicts: inout [ExternalLibrarySyncConflict]
    ) {
        switch fieldMerge(base: base, local: local, external: external) {
        case .unchanged:
            break
        case .writeLocal(let value):
            setLocal(value)
        case .writeExternal(let value):
            setExternal(value)
        case .conflict:
            conflicts.append(
                .init(
                    itemIdentity: identity, field: field, base: wrap(base), local: wrap(local), external: wrap(external)
                ))
        }
    }

    private static func fieldMerge<Value: Equatable & Sendable>(
        base: ExternalFieldState<Value>, local: ExternalFieldState<Value>, external: ExternalFieldState<Value>
    ) -> FieldMerge<Value> {
        if local == .unknown || external == .unknown {
            let localChanged = local != .unknown && local != base
            let externalChanged = external != .unknown && external != base
            return localChanged || externalChanged ? .conflict : .unchanged
        }
        if local == external { return .unchanged }
        let localChanged = local != base
        let externalChanged = external != base
        if localChanged && externalChanged { return .conflict }
        if localChanged { return .writeExternal(local) }
        if externalChanged { return .writeLocal(external) }
        return .unchanged
    }

    private static func appendWrites(
        identity: ExternalLibrarySyncItemIdentity,
        localFields: ExternalLibraryWriteFields,
        externalFields: ExternalLibraryWriteFields,
        localRevision: String,
        externalRevision: String,
        localWrites: inout [ExternalLibraryWriteProposal],
        externalWrites: inout [ExternalLibraryWriteProposal]
    ) {
        if !localFields.isEmpty {
            localWrites.append(
                .init(
                    target: .local, itemIdentity: identity, expectedRevision: localRevision, fields: localFields))
        }
        if !externalFields.isEmpty {
            externalWrites.append(
                .init(
                    target: .external, itemIdentity: identity, expectedRevision: externalRevision,
                    fields: externalFields))
        }
    }

    package static func trackMap(_ snapshot: ExternalLibrarySnapshot) throws -> [ExternalTrackIdentity:
        ExternalLibraryTrackSnapshot]
    {
        var result: [ExternalTrackIdentity: ExternalLibraryTrackSnapshot] = [:]
        for track in snapshot.tracks {
            guard track.identity.libraryID == snapshot.libraryID else {
                throw ExternalLibrarySyncError.mismatchedLibrary
            }
            guard result.updateValue(track, forKey: track.identity) == nil else {
                throw ExternalLibrarySyncError.duplicateTrackIdentity(track.identity)
            }
        }
        return result
    }

    package static func playlistMap(
        _ snapshot: ExternalLibrarySnapshot
    ) throws -> [ExternalPlaylistIdentity: ExternalLibraryPlaylistSnapshot] {
        var result: [ExternalPlaylistIdentity: ExternalLibraryPlaylistSnapshot] = [:]
        for playlist in snapshot.playlists {
            guard playlist.identity.libraryID == snapshot.libraryID else {
                throw ExternalLibrarySyncError.mismatchedLibrary
            }
            guard result.updateValue(playlist, forKey: playlist.identity) == nil else {
                throw ExternalLibrarySyncError.duplicatePlaylistIdentity(playlist.identity)
            }
        }
        return result
    }

    /// Existing memberships can move in the order. New members must already have a track link.
    package static func playlistOrderUsesLinkedTracks(
        _ order: ExternalFieldState<[String]>, replacing existingOrder: ExternalFieldState<[String]>,
        isLinked: (String) -> Bool
    ) -> Bool {
        guard case .value(let ids) = order else { return true }
        let existing: Set<String>
        if case .value(let members) = existingOrder { existing = Set(members) } else { existing = [] }
        return ids.allSatisfy { existing.contains($0) || isLinked($0) }
    }

    private static func mediaIdentityUnverifiedOrChanged(
        base: ExternalFieldState<String>, local: ExternalFieldState<String>, external: ExternalFieldState<String>
    ) -> Bool {
        guard case .value(let baseIdentity) = base, case .value(let localIdentity) = local,
            case .value(let externalIdentity) = external
        else { return true }
        return baseIdentity.isEmpty || localIdentity != baseIdentity || externalIdentity != baseIdentity
    }

    private static func trackIdentityOrder(_ left: ExternalTrackIdentity, _ right: ExternalTrackIdentity) -> Bool {
        left.libraryID == right.libraryID ? left.nativeID < right.nativeID : left.libraryID < right.libraryID
    }

    private static func playlistIdentityOrder(_ left: ExternalPlaylistIdentity, _ right: ExternalPlaylistIdentity)
        -> Bool
    {
        left.libraryID == right.libraryID ? left.nativeID < right.nativeID : left.libraryID < right.libraryID
    }
}
