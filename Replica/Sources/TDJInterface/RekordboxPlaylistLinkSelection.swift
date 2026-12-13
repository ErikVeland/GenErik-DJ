import Foundation
import TDJCore

enum RekordboxPlaylistLinkError: LocalizedError, Equatable {
    case selectionUnavailable
    case staleReview

    var errorDescription: String? {
        switch self {
        case .selectionUnavailable: "Select an available record from each library."
        case .staleReview: "Review the playlist or folder link again."
        }
    }
}

struct RekordboxPlaylistLinkSelection: Sendable {
    enum Kind: String, CaseIterable, Identifiable {
        case playlist = "Playlist"
        case folder = "Folder"

        var id: Self { self }
    }

    struct Candidate<ID: Hashable & Sendable>: Identifiable, Sendable {
        let id: ID
        let title: String
    }

    let reportURL: URL
    let state: ExternalLibrarySyncState
    let collection: CollectionPlaylists
    let exportRevision: String
    let vendorPlaylists: [Candidate<String>]
    let vendorFolders: [Candidate<String>]
    let localPlaylists: [Candidate<UUID>]
    let localFolders: [Candidate<UUID>]
    private let nativeRecords: [String: RekordboxPlaylistIdentityCapture.Mapping.Identity]

    init(
        reportURL: URL, state: ExternalLibrarySyncState, collection: CollectionPlaylists,
        mapping: RekordboxPlaylistIdentityCapture.Mapping, checkWorkAllowed: () throws -> Void
    ) throws {
        self.reportURL = reportURL
        self.state = state
        self.collection = collection
        exportRevision = mapping.exportRevision

        let linkedPlaylists = state.collectionLinks?.playlists ?? []
        let linkedFolders = state.collectionLinks?.folders ?? []
        let linkedNativeIDs = Set(linkedPlaylists.map(\.identity.nativeID) + linkedFolders.map(\.nativeID))
        let linkedLocalIDs = Set(linkedPlaylists.map(\.localID) + linkedFolders.map(\.localID))
        func candidates(_ records: [[String]: RekordboxPlaylistIdentityCapture.Mapping.Identity]) throws
            -> [Candidate<String>]
        {
            try records.compactMap { path, record in
                try checkWorkAllowed()
                guard !linkedNativeIDs.contains(record.nativeID) else { return nil }
                return Candidate(id: record.nativeID, title: path.joined(separator: " / "))
            }.sorted { ($0.title, $0.id) < ($1.title, $1.id) }
        }
        vendorPlaylists = try candidates(mapping.playlists)
        vendorFolders = try candidates(mapping.folders)
        nativeRecords = Dictionary(
            uniqueKeysWithValues: (Array(mapping.playlists.values) + mapping.folders.values).map {
                ($0.nativeID, $0)
            })

        let byID = Dictionary(uniqueKeysWithValues: collection.folders.map { ($0.id, $0) })
        func title(_ leaf: String, parent: UUID?) throws -> String {
            var path = [leaf]
            var ancestor = parent
            while let folder = ancestor.flatMap({ byID[$0] }) {
                try checkWorkAllowed()
                path.append(folder.name)
                ancestor = folder.parentFolderID
            }
            return path.reversed().joined(separator: " / ")
        }
        localPlaylists = try Self.availableLocalRecords(
            collection.playlists, id: \.id, excluding: linkedLocalIDs, checkWorkAllowed: checkWorkAllowed
        ) { try title($0.name, parent: $0.parentFolderID) }
        localFolders = try Self.availableLocalRecords(
            collection.folders, id: \.id, excluding: linkedLocalIDs, checkWorkAllowed: checkWorkAllowed
        ) { try title($0.name, parent: $0.parentFolderID) }
    }

    func adding(kind: Kind, nativeID: String, localID: UUID) throws -> ExternalLibrarySyncState {
        let vendor = kind == .playlist ? vendorPlaylists : vendorFolders
        let local = kind == .playlist ? localPlaylists : localFolders
        guard vendor.contains(where: { $0.id == nativeID }), local.contains(where: { $0.id == localID }),
            let record = nativeRecords[nativeID]
        else { throw RekordboxPlaylistLinkError.selectionUnavailable }

        var playlists = state.collectionLinks?.playlists ?? []
        var folders = state.collectionLinks?.folders ?? []
        let base = state.commonSnapshot
        var commonPlaylists = base.playlists
        switch kind {
        case .playlist:
            guard let name = collection.playlists.first(where: { $0.id == localID })?.name else {
                throw RekordboxPlaylistLinkError.selectionUnavailable
            }
            let identity = ExternalPlaylistIdentity(libraryID: state.libraryID, nativeID: nativeID)
            commonPlaylists.append(.init(identity: identity, name: name))
            playlists.append(.init(identity: identity, localID: localID, recordFingerprint: record.fingerprint))
        case .folder:
            folders.append(.init(nativeID: nativeID, localID: localID, recordFingerprint: record.fingerprint))
        }
        return .init(
            kind: state.kind, libraryID: state.libraryID,
            commonSnapshot: .init(
                kind: base.kind, libraryID: base.libraryID, sourceRevision: base.sourceRevision,
                tracks: base.tracks, playlists: commonPlaylists),
            localRevision: state.localRevision, externalRevision: state.externalRevision, trackLinks: state.trackLinks,
            documentBookmark: state.documentBookmark, collectionLinks: .init(playlists: playlists, folders: folders))
    }

    private static func availableLocalRecords<Record>(
        _ records: [Record], id: KeyPath<Record, UUID>, excluding linked: Set<UUID>,
        checkWorkAllowed: () throws -> Void,
        title: (Record) throws -> String
    ) throws -> [Candidate<UUID>] {
        let records = try records.compactMap { record -> Candidate<UUID>? in
            try checkWorkAllowed()
            let id = record[keyPath: id]
            guard !linked.contains(id) else { return nil }
            return .init(id: id, title: try title(record))
        }
        let byTitle = Dictionary(grouping: records, by: \.title)
        return records.map { record in
            guard byTitle[record.title, default: []].count > 1 else { return record }
            return .init(id: record.id, title: "\(record.title) (\(record.id.uuidString))")
        }.sorted { $0.title < $1.title }
    }
}
