import CryptoKit
import Foundation

public struct ExternalLibraryRevision: Codable, Equatable, Hashable, Sendable {
    public let digest: String

    public init(data: Data) { self.init(sha256: SHA256.hash(data: data)) }

    package init(sha256: SHA256.Digest) {
        digest = sha256.map { String(format: "%02x", $0) }.joined()
    }
}

/// A reviewed link between an existing vendor record and an existing local track.
package struct ExternalLibraryTrackLink: Codable, Equatable, Sendable {
    private static let emptyLocation = analysisDigest(Data())

    let identity: ExternalTrackIdentity
    let trackID: String
    let contentSHA256: String
    let externalMediaRevision: ExternalLibraryRevision
    fileprivate let externalLocationSHA256: String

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
            && Self.isSHA256(contentSHA256) && Self.isSHA256(externalMediaRevision.digest)
            && Self.isSHA256(externalLocationSHA256) && externalLocationSHA256 != Self.emptyLocation
    }

    private static func isSHA256(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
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
    private let storedTrackLinks: [ExternalLibraryTrackLink]?
    package var trackLinks: [ExternalLibraryTrackLink] { storedTrackLinks ?? [] }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, kind, libraryID, commonSnapshot, localRevision, externalRevision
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
        trackLinks: [ExternalLibraryTrackLink]
    ) {
        schemaVersion = Self.currentSchemaVersion
        self.kind = kind
        self.libraryID = libraryID
        self.commonSnapshot = commonSnapshot
        self.localRevision = localRevision
        self.externalRevision = externalRevision
        storedTrackLinks = trackLinks.isEmpty ? nil : trackLinks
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
        guard state.kind == kind, state.libraryID == libraryID else { throw ExternalLibrarySyncStoreError.invalidState }
        _ = try state.validatedTrackLinks()
        return state
    }

    public func save(_ state: ExternalLibrarySyncState) throws {
        _ = try state.validatedTrackLinks()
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
