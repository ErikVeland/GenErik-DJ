import CryptoKit
import Foundation

public struct ExternalLibraryRevision: Codable, Equatable, Hashable, Sendable {
    public let digest: String

    public init(data: Data) { self.init(sha256: SHA256.hash(data: data)) }

    package init(sha256: SHA256.Digest) {
        digest = sha256.map { String(format: "%02x", $0) }.joined()
    }

    static func isSHA256(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

/// A saved provider grant tied to the original selected file location.
package struct ExternalLibraryProviderBookmark: Codable, Equatable, Sendable {
    package let data: Data
    let fileName: String?
    private let location: ExternalLibraryRevision

    package init(data: Data, url: URL) {
        self.data = data
        fileName = url.lastPathComponent
        location = Self.location(of: url)
    }

    package func matches(_ url: URL) -> Bool {
        url.isFileURL && location == Self.location(of: url)
    }

    private static func location(of url: URL) -> ExternalLibraryRevision {
        .init(data: Data(url.standardizedFileURL.path.utf8))
    }
}

/// A reviewed link between an existing vendor record and an existing local track.
package struct ExternalLibraryTrackLink: Codable, Equatable, Sendable {
    private static let emptyLocation = analysisDigest(Data())

    package let identity: ExternalTrackIdentity
    package let trackID: String
    let contentSHA256: String
    let externalMediaRevision: ExternalLibraryRevision
    fileprivate let externalLocationSHA256: String
    package fileprivate(set) var providerBookmark: ExternalLibraryProviderBookmark?

    package init(
        identity: ExternalTrackIdentity, trackID: String, contentSHA256: String,
        externalLocation: String, externalMediaRevision: ExternalLibraryRevision
    ) {
        self.identity = identity
        self.trackID = trackID
        self.contentSHA256 = contentSHA256
        self.externalMediaRevision = externalMediaRevision
        externalLocationSHA256 = analysisDigest(Data(externalLocation.utf8))
    }

    package func matches(externalLocation: String) -> Bool {
        externalLocationSHA256 == analysisDigest(Data(externalLocation.utf8))
    }

    func localTrack(in library: LibrarySnapshot) -> Track? {
        guard let track = library.track(id: trackID), track.analysis.contentSHA256 == contentSHA256,
            track.analysis.sampleRate.isFinite, track.analysis.sampleRate > 0, track.analysis.frameCount > 0
        else { return nil }
        return track
    }

    fileprivate var isValid: Bool {
        !identity.libraryID.isEmpty && !identity.nativeID.isEmpty && !trackID.isEmpty
            && ExternalLibraryRevision.isSHA256(contentSHA256)
            && ExternalLibraryRevision.isSHA256(externalMediaRevision.digest)
            && ExternalLibraryRevision.isSHA256(externalLocationSHA256) && externalLocationSHA256 != Self.emptyLocation
    }
}

/// Links existing vendor records to their reviewed GenErik UUIDs.
package struct ExternalLibraryCollectionLinks: Codable, Equatable, Sendable {
    package struct Playlist: Codable, Equatable, Sendable {
        package let identity: ExternalPlaylistIdentity
        package let localID: UUID
        package let recordFingerprint: String?

        package init(identity: ExternalPlaylistIdentity, localID: UUID, recordFingerprint: String? = nil) {
            self.identity = identity
            self.localID = localID
            self.recordFingerprint = recordFingerprint
        }
    }

    package struct Folder: Codable, Equatable, Sendable {
        package let nativeID: String
        package let localID: UUID
        package let recordFingerprint: String?

        package init(nativeID: String, localID: UUID, recordFingerprint: String? = nil) {
            self.nativeID = nativeID
            self.localID = localID
            self.recordFingerprint = recordFingerprint
        }
    }

    package let playlists: [Playlist]
    package let folders: [Folder]

    package init(playlists: [Playlist], folders: [Folder]) {
        self.playlists = playlists
        self.folders = folders
    }

    func validate(libraryID: String, commonSnapshot: ExternalLibrarySnapshot) throws {
        let common = Set(commonSnapshot.playlists.map(\.identity))
        let localIDs = playlists.map(\.localID) + folders.map(\.localID)
        guard Set(localIDs).count == localIDs.count,
            Set(playlists.map(\.identity)).count == playlists.count,
            Set(folders.map(\.nativeID)).count == folders.count,
            common.count == commonSnapshot.playlists.count,
            playlists.allSatisfy({
                $0.identity.libraryID == libraryID && !$0.identity.nativeID.isEmpty && common.contains($0.identity)
            }), folders.allSatisfy({ !$0.nativeID.isEmpty }),
            (playlists.compactMap(\.recordFingerprint) + folders.compactMap(\.recordFingerprint))
                .allSatisfy(ExternalLibraryRevision.isSHA256)
        else { throw ExternalLibrarySyncStoreError.invalidState }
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
    package let documentBookmark: ExternalLibraryProviderBookmark?
    package let collectionLinks: ExternalLibraryCollectionLinks?
    private let storedTrackLinks: [ExternalLibraryTrackLink]?
    package var trackLinks: [ExternalLibraryTrackLink] { storedTrackLinks ?? [] }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, kind, libraryID, commonSnapshot, localRevision, externalRevision, documentBookmark
        case collectionLinks
        case storedTrackLinks = "trackLinks"
    }

    public init(
        kind: ExternalLibraryKind,
        libraryID: String,
        commonSnapshot: ExternalLibrarySnapshot,
        localRevision: String,
        externalRevision: String
    ) {
        self.init(
            kind: kind, libraryID: libraryID, commonSnapshot: commonSnapshot,
            localRevision: localRevision, externalRevision: externalRevision, trackLinks: [])
    }

    package init(
        kind: ExternalLibraryKind,
        libraryID: String,
        commonSnapshot: ExternalLibrarySnapshot,
        localRevision: String,
        externalRevision: String,
        trackLinks: [ExternalLibraryTrackLink],
        documentBookmark: ExternalLibraryProviderBookmark? = nil,
        collectionLinks: ExternalLibraryCollectionLinks? = nil
    ) {
        schemaVersion = Self.currentSchemaVersion
        self.kind = kind
        self.libraryID = libraryID
        self.commonSnapshot = commonSnapshot
        self.localRevision = localRevision
        self.externalRevision = externalRevision
        self.documentBookmark = documentBookmark
        self.collectionLinks = collectionLinks
        storedTrackLinks = trackLinks.isEmpty ? nil : trackLinks
    }

    package func withProviderBookmarks(
        document: ExternalLibraryProviderBookmark, mediaByNativeID: [String: ExternalLibraryProviderBookmark]
    ) throws -> Self {
        let links = try validatedTrackLinks()
        guard mediaByNativeID.keys.allSatisfy({ links[$0] != nil }) else {
            throw ExternalLibrarySyncStoreError.invalidState
        }
        let updated = trackLinks.map { link in
            guard let bookmark = mediaByNativeID[link.identity.nativeID] else { return link }
            var link = link
            link.providerBookmark = bookmark
            return link
        }
        return .init(
            kind: kind, libraryID: libraryID, commonSnapshot: commonSnapshot, localRevision: localRevision,
            externalRevision: externalRevision, trackLinks: updated, documentBookmark: document,
            collectionLinks: collectionLinks)
    }

    func withCommonSnapshot(_ snapshot: ExternalLibrarySnapshot) -> Self {
        .init(
            kind: kind, libraryID: libraryID, commonSnapshot: snapshot, localRevision: localRevision,
            externalRevision: externalRevision, trackLinks: trackLinks, documentBookmark: documentBookmark,
            collectionLinks: collectionLinks)
    }

    package func validatedTrackLinks() throws -> [String: ExternalLibraryTrackLink] {
        guard schemaVersion == Self.currentSchemaVersion,
            commonSnapshot.kind == kind, commonSnapshot.libraryID == libraryID,
            commonSnapshot.tracks.allSatisfy({ $0.identity.libraryID == libraryID }),
            commonSnapshot.playlists.allSatisfy({ $0.identity.libraryID == libraryID })
        else { throw ExternalLibrarySyncStoreError.invalidState }

        var linksByNativeID: [String: ExternalLibraryTrackLink] = [:]
        var localIDs = Set<String>()
        var externalLocations = Set<String>()
        for link in trackLinks {
            let nativeID = link.identity.nativeID
            guard link.isValid, link.identity.libraryID == libraryID, linksByNativeID[nativeID] == nil,
                localIDs.insert(link.trackID).inserted, externalLocations.insert(link.externalLocationSHA256).inserted
            else { throw ExternalLibrarySyncStoreError.invalidState }
            linksByNativeID[nativeID] = link
        }
        return linksByNativeID
    }
}

package struct ExternalLibrarySavedLink: Identifiable, Equatable, Sendable {
    package let id: String
    package let title: String
    package let trackCount: Int
}

public struct ExternalLibrarySyncStore: Sendable {
    private static let writeLock = NSLock()
    public let root: URL

    public init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    public func load(kind: ExternalLibraryKind, libraryID: String) throws -> ExternalLibrarySyncState? {
        let url = stateURL(kind: kind, libraryID: libraryID)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let state = try JSONDecoder().decode(ExternalLibrarySyncState.self, from: Data(contentsOf: url))
        guard state.kind == kind, state.libraryID == libraryID else { throw ExternalLibrarySyncStoreError.invalidState }
        _ = try state.validatedTrackLinks()
        try state.collectionLinks?.validate(libraryID: state.libraryID, commonSnapshot: state.commonSnapshot)
        return state
    }

    package func savedLinks(kind: ExternalLibraryKind, checkWorkAllowed: () throws -> Void) throws
        -> [ExternalLibrarySavedLink]
    {
        let urls = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        return try urls.compactMap { url -> ExternalLibrarySavedLink? in
            guard url.pathExtension == "json" else { return nil }
            try checkWorkAllowed()
            let state = try JSONDecoder().decode(ExternalLibrarySyncState.self, from: Data(contentsOf: url))
            guard state.kind == kind, let bookmark = state.documentBookmark, !state.trackLinks.isEmpty else {
                return nil
            }
            guard stateURL(kind: kind, libraryID: state.libraryID).lastPathComponent == url.lastPathComponent else {
                throw ExternalLibrarySyncStoreError.invalidState
            }
            _ = try state.validatedTrackLinks()
            try state.collectionLinks?.validate(libraryID: state.libraryID, commonSnapshot: state.commonSnapshot)
            return .init(
                id: state.libraryID, title: bookmark.fileName ?? kind.rawValue, trackCount: state.trackLinks.count)
        }.sorted { ($0.title, $0.id) < ($1.title, $1.id) }
    }

    public func save(_ state: ExternalLibrarySyncState) throws {
        try Self.writeLock.withLock { try write(state, checkWorkAllowed: {}) }
    }

    package func save(
        _ state: ExternalLibrarySyncState, replacing expected: ExternalLibrarySyncState?,
        checkWorkAllowed: () throws -> Void = {}
    ) throws {
        if let expected, state.kind != expected.kind || state.libraryID != expected.libraryID {
            throw ExternalLibrarySyncStoreError.invalidState
        }
        try Self.writeLock.withLock {
            try checkWorkAllowed()
            guard try load(kind: state.kind, libraryID: state.libraryID) == expected else {
                throw ExternalLibrarySyncStoreError.staleState
            }
            try write(state, checkWorkAllowed: checkWorkAllowed)
        }
    }

    private func write(_ state: ExternalLibrarySyncState, checkWorkAllowed: () throws -> Void) throws {
        _ = try state.validatedTrackLinks()
        try state.collectionLinks?.validate(libraryID: state.libraryID, commonSnapshot: state.commonSnapshot)
        let data = try JSONEncoder.sorted.encode(state)
        try checkWorkAllowed()
        try data.write(to: stateURL(kind: state.kind, libraryID: state.libraryID), options: .atomic)
    }

    private func stateURL(kind: ExternalLibraryKind, libraryID: String) -> URL {
        let key = analysisDigest(Data("\(kind.rawValue)\u{0}\(libraryID)".utf8))
        return root.appendingPathComponent("\(key).json", isDirectory: false)
    }
}

public enum ExternalLibrarySyncStoreError: Error, Equatable, Sendable {
    case invalidState
    case staleState
}
