import CryptoKit
import Foundation

public struct ExternalLibraryRevision: Codable, Equatable, Hashable, Sendable {
    public let digest: String

    public init(data: Data) { self.init(sha256: SHA256.hash(data: data)) }

    package init(sha256: SHA256.Digest) {
        digest = sha256.map { String(format: "%02x", $0) }.joined()
    }
}

public struct ExternalLibrarySyncState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let kind: ExternalLibraryKind
    public let libraryID: String
    public let commonSnapshot: ExternalLibrarySnapshot
    public let localRevision: String
    public let externalRevision: String

    public init(
        kind: ExternalLibraryKind,
        libraryID: String,
        commonSnapshot: ExternalLibrarySnapshot,
        localRevision: String,
        externalRevision: String
    ) {
        schemaVersion = Self.currentSchemaVersion
        self.kind = kind
        self.libraryID = libraryID
        self.commonSnapshot = commonSnapshot
        self.localRevision = localRevision
        self.externalRevision = externalRevision
    }
}

public struct ExternalLibrarySyncStore: Sendable {
    public let root: URL

    public init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    public func load(kind: ExternalLibraryKind, libraryID: String) throws -> ExternalLibrarySyncState? {
        let url = stateURL(kind: kind, libraryID: libraryID)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let state = try JSONDecoder().decode(ExternalLibrarySyncState.self, from: Data(contentsOf: url))
        guard state.schemaVersion == ExternalLibrarySyncState.currentSchemaVersion,
            state.kind == kind, state.libraryID == libraryID,
            state.commonSnapshot.kind == kind, state.commonSnapshot.libraryID == libraryID,
            state.commonSnapshot.tracks.allSatisfy({ $0.identity.libraryID == libraryID }),
            state.commonSnapshot.playlists.allSatisfy({ $0.identity.libraryID == libraryID })
        else { throw ExternalLibrarySyncStoreError.invalidState }
        return state
    }

    public func save(_ state: ExternalLibrarySyncState) throws {
        guard state.schemaVersion == ExternalLibrarySyncState.currentSchemaVersion,
            state.commonSnapshot.kind == state.kind, state.commonSnapshot.libraryID == state.libraryID,
            state.commonSnapshot.tracks.allSatisfy({ $0.identity.libraryID == state.libraryID }),
            state.commonSnapshot.playlists.allSatisfy({ $0.identity.libraryID == state.libraryID })
        else { throw ExternalLibrarySyncStoreError.invalidState }
        try JSONEncoder.sorted.encode(state).write(
            to: stateURL(kind: state.kind, libraryID: state.libraryID), options: .atomic)
    }

    private func stateURL(kind: ExternalLibraryKind, libraryID: String) -> URL {
        let key = analysisDigest(Data("\(kind.rawValue)\u{0}\(libraryID)".utf8))
        return root.appendingPathComponent("\(key).json", isDirectory: false)
    }
}

public enum ExternalLibrarySyncStoreError: Error, Equatable, Sendable {
    case invalidState
}
