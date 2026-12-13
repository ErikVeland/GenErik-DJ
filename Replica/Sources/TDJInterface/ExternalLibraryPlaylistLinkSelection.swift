import Foundation
import TDJCore

enum ExternalLibraryPlaylistLinkError: LocalizedError, Equatable {
    case selectionUnavailable
    case staleReview

    var errorDescription: String? {
        switch self {
        case .selectionUnavailable: "Select an available record from each library."
        case .staleReview: "Review the playlist or folder link again."
        }
    }
}

struct ExternalLibraryLinkCandidate<ID: Hashable & Sendable>: Identifiable, Sendable {
    let id: ID
    let title: String

    static func distinguishDuplicateTitles(_ candidates: [Self], displayID: (ID) -> String) -> [Self] {
        let byTitle = Dictionary(grouping: candidates, by: \.title)
        return candidates.map { candidate in
            guard byTitle[candidate.title, default: []].count > 1 else { return candidate }
            return .init(id: candidate.id, title: "\(candidate.title) (\(displayID(candidate.id)))")
        }.sorted { $0.title < $1.title }
    }
}

extension ExternalLibraryLinkCandidate where ID == UUID {
    static func availableLocalRecords<Record>(
        _ records: [Record], id: KeyPath<Record, UUID>, excluding linked: Set<UUID>,
        checkWorkAllowed: () throws -> Void, title: (Record) throws -> String
    ) throws -> [Self] {
        let available = try records.compactMap { record -> Self? in
            try checkWorkAllowed()
            let id = record[keyPath: id]
            guard !linked.contains(id) else { return nil }
            return .init(id: id, title: try title(record))
        }
        return distinguishDuplicateTitles(available, displayID: \.uuidString)
    }
}

extension ExternalLibrarySyncState {
    /// Stages a link to an existing playlist with unknown common fields.
    func stagingPlaylistLink(
        nativeID: String, localID: UUID, name: String, recordFingerprint: String? = nil
    ) -> Self {
        let identity = ExternalPlaylistIdentity(libraryID: libraryID, nativeID: nativeID)
        var linked = collectionLinks?.playlists ?? []
        linked.append(.init(identity: identity, localID: localID, recordFingerprint: recordFingerprint))
        var playlists = commonSnapshot.playlists
        playlists.append(.init(identity: identity, name: name))
        return .init(
            kind: kind, libraryID: libraryID,
            commonSnapshot: .init(
                kind: kind, libraryID: libraryID, sourceRevision: commonSnapshot.sourceRevision,
                tracks: commonSnapshot.tracks, playlists: playlists),
            localRevision: localRevision, externalRevision: externalRevision, trackLinks: trackLinks,
            documentBookmark: documentBookmark,
            collectionLinks: .init(playlists: linked, folders: collectionLinks?.folders ?? []))
    }
}
