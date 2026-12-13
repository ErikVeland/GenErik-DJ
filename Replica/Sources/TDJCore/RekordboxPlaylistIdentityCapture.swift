import Foundation

package enum RekordboxPlaylistIdentityError: LocalizedError, Equatable {
    case invalidCapture
    case staleExport
    case unverifiedRecord
    case captureUnavailable

    package var errorDescription: String? {
        switch self {
        case .invalidCapture: "Use a playlist identity report from the rekordbox capture comparison."
        case .staleExport: "Use the playlist identity report for this rekordbox export."
        case .unverifiedRecord: "Review the rekordbox playlist or folder link again."
        case .captureUnavailable: "Select the rekordbox playlist identity report again."
        }
    }
}

/// Pairs current XML paths with existing playlist and folder records from a native capture.
package struct RekordboxPlaylistIdentityCapture: Decodable, Sendable {
    package struct Mapping: Sendable {
        package struct Identity: Equatable, Sendable {
            package let nativeID: String
            package let fingerprint: String
        }

        package let exportRevision: String
        package let playlists: [[String]: Identity]
        package let folders: [[String]: Identity]
    }

    private struct Record: Decodable, Sendable {
        let nativeID: String
        let recordFingerprint: String
        let pathFingerprint: String
        let memberCount: Int?

        var identity: Mapping.Identity { .init(nativeID: nativeID, fingerprint: recordFingerprint) }

        private enum CodingKeys: String, CodingKey {
            case nativeID = "native_id"
            case recordFingerprint = "record_fingerprint"
            case pathFingerprint = "path_fingerprint"
            case memberCount = "member_count"
        }
    }

    private let schemaVersion: Int
    private let xmlSHA256: String
    private let playlists: [Record]
    private let folders: [Record]

    private enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case xmlSHA256 = "xml_sha256"
        case playlists, folders
    }

    package static func read(_ data: Data) throws -> Self {
        guard let capture = try? JSONDecoder().decode(Self.self, from: data), capture.schemaVersion == 1,
            ExternalLibraryRevision.isSHA256(capture.xmlSHA256),
            capture.playlists.allSatisfy({ ($0.memberCount ?? -1) >= 0 }),
            capture.folders.allSatisfy({ $0.memberCount == nil })
        else { throw RekordboxPlaylistIdentityError.invalidCapture }
        return capture
    }

    package func mapping(
        for document: RekordboxXMLDocument, state: ExternalLibrarySyncState, checkWorkAllowed: () throws -> Void
    ) throws -> Mapping {
        try checkWorkAllowed()
        guard ExternalLibraryRevision(data: document.source).digest == xmlSHA256 else {
            throw RekordboxPlaylistIdentityError.staleExport
        }
        try state.collectionLinks?.validate(libraryID: state.libraryID, commonSnapshot: state.commonSnapshot)
        let links = state.collectionLinks?.playlists ?? []
        var byID: [String: Record] = [:]
        var byPath: [String: Record] = [:]
        for record in playlists + folders {
            try checkWorkAllowed()
            guard !record.nativeID.isEmpty, ExternalLibraryRevision.isSHA256(record.pathFingerprint),
                ExternalLibraryRevision.isSHA256(record.recordFingerprint),
                byID.updateValue(record, forKey: record.nativeID) == nil,
                byPath.updateValue(record, forKey: record.pathFingerprint) == nil
            else { throw RekordboxPlaylistIdentityError.invalidCapture }
        }
        for link in links {
            try checkWorkAllowed()
            if let record = byID[link.identity.nativeID],
                record.memberCount == nil || link.recordFingerprint != record.recordFingerprint
            {
                throw RekordboxPlaylistIdentityError.unverifiedRecord
            }
        }
        for link in state.collectionLinks?.folders ?? [] {
            try checkWorkAllowed()
            if let record = byID[link.nativeID],
                record.memberCount != nil || link.recordFingerprint != record.recordFingerprint
            {
                throw RekordboxPlaylistIdentityError.unverifiedRecord
            }
        }

        var playlistIDs: [[String]: Mapping.Identity] = [:]
        var folderIDs: [[String]: Mapping.Identity] = [:]
        for playlist in document.playlists {
            try checkWorkAllowed()
            guard let record = byPath.removeValue(forKey: Self.fingerprint(playlist.path)) else { continue }
            guard record.memberCount == playlist.trackLocations.count else {
                throw RekordboxPlaylistIdentityError.invalidCapture
            }
            playlistIDs[playlist.path] = record.identity
        }
        for path in document.folderPaths {
            try checkWorkAllowed()
            guard let record = byPath.removeValue(forKey: Self.fingerprint(path)) else { continue }
            guard record.memberCount == nil else { throw RekordboxPlaylistIdentityError.invalidCapture }
            folderIDs[path] = record.identity
        }
        guard byPath.isEmpty else { throw RekordboxPlaylistIdentityError.invalidCapture }
        return .init(exportRevision: xmlSHA256, playlists: playlistIDs, folders: folderIDs)
    }

    private static func fingerprint(_ parts: [String]) -> String {
        var data = Data()
        for part in parts {
            data.append(contentsOf: "\(part.utf8.count):".utf8)
            data.append(contentsOf: part.utf8)
        }
        return ExternalLibraryRevision(data: data).digest
    }
}
