import Foundation

public enum ExternalLibraryKind: String, Codable, CaseIterable, Sendable {
    case rekordbox
    case traktorPro
    case serato
}

/// A field observed in a library, with unsupported or unobserved data kept distinct from a deliberate clear.
public enum ExternalFieldState<Value: Sendable>: Sendable {
    case unknown
    case cleared
    case value(Value)
}

extension ExternalFieldState: Equatable where Value: Equatable {}
extension ExternalFieldState: Codable where Value: Codable {}

/**
 * A fixed or adaptive timeline. Sync compares and replaces the whole grid.
 */
public struct ExternalLibraryBeatGrid: Codable, Equatable, Sendable {
    public enum Timing: Equatable, Sendable {
        case fixed(BeatGrid)
        case adaptive(BeatGridMap)
    }

    public let timing: Timing

    public init(fixed grid: BeatGrid) {
        timing = .fixed(grid)
    }

    public init(adaptive grid: BeatGridMap, frameCount: Int64 = .max) throws {
        try grid.validate(frameCount: frameCount)
        timing = .adaptive(grid)
    }

    private enum CodingKeys: String, CodingKey { case adaptive, bpm, anchorFrame, sampleRate, downbeatOffset }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if values.contains(.adaptive) {
            guard values.allKeys.count == 1 else { throw CoreError.invalidGrid }
            try self.init(adaptive: values.decode(BeatGridMap.self, forKey: .adaptive))
        } else {
            // Existing snapshots store the fixed grid directly inside the field value.
            self.init(fixed: try BeatGrid(from: decoder))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch timing {
        case .fixed(let grid):
            try grid.encode(to: encoder)
        case .adaptive(let grid):
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(grid, forKey: .adaptive)
        }
    }
}

public struct ExternalTrackIdentity: Codable, Equatable, Hashable, Sendable {
    public let libraryID: String
    public let nativeID: String

    public init(libraryID: String, nativeID: String) {
        self.libraryID = libraryID
        self.nativeID = nativeID
    }
}

public struct ExternalLibraryTrackSnapshot: Codable, Equatable, Sendable {
    public let identity: ExternalTrackIdentity
    public var mediaIdentity: ExternalFieldState<String>
    public var key: ExternalFieldState<MusicalKey>
    public var beatGrid: ExternalFieldState<ExternalLibraryBeatGrid>

    /// A value covers every sync-owned slot. Use unknown when the reader cannot verify empty slots.
    public var cues: ExternalFieldState<[Int: PerformanceCue]>

    /// An observed, ordered list of memory cues and loops, including repeated marks.
    public var memoryMarks: ExternalFieldState<[PerformanceCue]> {
        get { storedMemoryMarks ?? .unknown }
        set { storedMemoryMarks = newValue == .unknown ? nil : newValue }
    }
    private var storedMemoryMarks: ExternalFieldState<[PerformanceCue]>?

    private enum CodingKeys: String, CodingKey {
        case identity, mediaIdentity, key, beatGrid, cues
        case storedMemoryMarks = "memoryMarks"
    }

    public init(
        identity: ExternalTrackIdentity,
        mediaIdentity: ExternalFieldState<String> = .unknown,
        key: ExternalFieldState<MusicalKey> = .unknown,
        beatGrid: ExternalFieldState<ExternalLibraryBeatGrid> = .unknown,
        cues: ExternalFieldState<[Int: PerformanceCue]> = .unknown,
        memoryMarks: ExternalFieldState<[PerformanceCue]> = .unknown
    ) {
        self.identity = identity
        self.mediaIdentity = mediaIdentity
        self.key = key
        self.beatGrid = beatGrid
        self.cues = cues
        self.memoryMarks = memoryMarks
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            identity: fields.decode(ExternalTrackIdentity.self, forKey: .identity),
            mediaIdentity: fields.decode(ExternalFieldState<String>.self, forKey: .mediaIdentity),
            key: fields.decode(ExternalFieldState<MusicalKey>.self, forKey: .key),
            beatGrid: fields.decode(ExternalFieldState<ExternalLibraryBeatGrid>.self, forKey: .beatGrid),
            cues: fields.decode(ExternalFieldState<[Int: PerformanceCue]>.self, forKey: .cues),
            memoryMarks: fields.decodeIfPresent(ExternalFieldState<[PerformanceCue]>.self, forKey: .storedMemoryMarks)
                ?? .unknown)
    }
}

public struct ExternalLibraryPlaylistSnapshot: Codable, Equatable, Sendable {
    public let identity: ExternalPlaylistIdentity
    public let name: String
    public var parentFolderID: ExternalFieldState<String>
    public var orderedTrackIDs: ExternalFieldState<[String]>

    public init(
        identity: ExternalPlaylistIdentity,
        name: String,
        parentFolderID: ExternalFieldState<String> = .unknown,
        orderedTrackIDs: ExternalFieldState<[String]> = .unknown
    ) {
        self.identity = identity
        self.name = name
        self.parentFolderID = parentFolderID
        self.orderedTrackIDs = orderedTrackIDs
    }
}

public struct ExternalLibrarySnapshot: Codable, Equatable, Sendable {
    public let kind: ExternalLibraryKind
    public let libraryID: String
    public let sourceRevision: String
    public let tracks: [ExternalLibraryTrackSnapshot]
    public let playlists: [ExternalLibraryPlaylistSnapshot]

    public init(
        kind: ExternalLibraryKind,
        libraryID: String,
        sourceRevision: String,
        tracks: [ExternalLibraryTrackSnapshot],
        playlists: [ExternalLibraryPlaylistSnapshot]
    ) {
        self.kind = kind
        self.libraryID = libraryID
        self.sourceRevision = sourceRevision
        self.tracks = tracks
        self.playlists = playlists
    }
}

public protocol ExternalLibraryReader: Sendable {
    func read(_ data: Data) throws -> ExternalLibrarySnapshot
}

public struct ExternalPlaylistIdentity: Codable, Equatable, Hashable, Sendable {
    public let libraryID: String
    public let nativeID: String

    public init(libraryID: String, nativeID: String) {
        self.libraryID = libraryID
        self.nativeID = nativeID
    }
}
