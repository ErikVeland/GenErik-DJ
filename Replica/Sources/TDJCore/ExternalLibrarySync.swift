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
    public var beatGrid: ExternalFieldState<BeatGrid>

    /// A value covers every sync-owned slot. Use unknown when the reader cannot verify empty slots.
    public var cues: ExternalFieldState<[Int: PerformanceCue]>

    public init(
        identity: ExternalTrackIdentity,
        mediaIdentity: ExternalFieldState<String> = .unknown,
        key: ExternalFieldState<MusicalKey> = .unknown,
        beatGrid: ExternalFieldState<BeatGrid> = .unknown,
        cues: ExternalFieldState<[Int: PerformanceCue]> = .unknown
    ) {
        self.identity = identity
        self.mediaIdentity = mediaIdentity
        self.key = key
        self.beatGrid = beatGrid
        self.cues = cues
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
