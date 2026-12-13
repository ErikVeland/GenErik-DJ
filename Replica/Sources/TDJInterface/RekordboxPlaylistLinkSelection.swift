import Foundation
import TDJCore

struct RekordboxPlaylistLinkSelection: Sendable {
    enum Kind: String, CaseIterable, Identifiable {
        case playlist = "Playlist"
        case folder = "Folder"

        var id: Self { self }
    }

    let reportURL: URL
    let state: ExternalLibrarySyncState
    let collection: CollectionPlaylists
    let exportRevision: String
    let vendorPlaylists: [ExternalLibraryLinkCandidate<String>]
    let vendorFolders: [ExternalLibraryLinkCandidate<String>]
    let localPlaylists: [ExternalLibraryLinkCandidate<UUID>]
    let localFolders: [ExternalLibraryLinkCandidate<UUID>]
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
            -> [ExternalLibraryLinkCandidate<String>]
        {
            try records.compactMap { path, record in
                try checkWorkAllowed()
                guard !linkedNativeIDs.contains(record.nativeID) else { return nil }
                return ExternalLibraryLinkCandidate(id: record.nativeID, title: path.joined(separator: " / "))
            }.sorted { ($0.title, $0.id) < ($1.title, $1.id) }
        }
        vendorPlaylists = try candidates(mapping.playlists)
        vendorFolders = try candidates(mapping.folders)
        nativeRecords = Dictionary(
            uniqueKeysWithValues: (Array(mapping.playlists.values) + mapping.folders.values).map {
                ($0.nativeID, $0)
            })

        let folderPaths = try collection.folderPaths(checkWorkAllowed: checkWorkAllowed)
        localPlaylists = try ExternalLibraryLinkCandidate<UUID>.availableLocalRecords(
            collection.playlists, id: \.id, excluding: linkedLocalIDs, checkWorkAllowed: checkWorkAllowed
        ) { playlist in
            let path = playlist.parentFolderID.flatMap { folderPaths[$0] } ?? []
            return (path + [playlist.name]).joined(separator: " / ")
        }
        localFolders = try ExternalLibraryLinkCandidate<UUID>.availableLocalRecords(
            collection.folders, id: \.id, excluding: linkedLocalIDs, checkWorkAllowed: checkWorkAllowed
        ) { folder in
            (folderPaths[folder.id] ?? [folder.name]).joined(separator: " / ")
        }
    }

    func adding(kind: Kind, nativeID: String, localID: UUID) throws -> ExternalLibrarySyncState {
        let vendor = kind == .playlist ? vendorPlaylists : vendorFolders
        let local = kind == .playlist ? localPlaylists : localFolders
        guard vendor.contains(where: { $0.id == nativeID }), local.contains(where: { $0.id == localID }),
            let record = nativeRecords[nativeID]
        else { throw ExternalLibraryPlaylistLinkError.selectionUnavailable }

        if kind == .playlist {
            guard let name = collection.playlists.first(where: { $0.id == localID })?.name else {
                throw ExternalLibraryPlaylistLinkError.selectionUnavailable
            }
            return state.stagingPlaylistLink(
                nativeID: nativeID, localID: localID, name: name, recordFingerprint: record.fingerprint)
        }
        var folders = state.collectionLinks?.folders ?? []
        folders.append(.init(nativeID: nativeID, localID: localID, recordFingerprint: record.fingerprint))
        return .init(
            kind: state.kind, libraryID: state.libraryID, commonSnapshot: state.commonSnapshot,
            localRevision: state.localRevision, externalRevision: state.externalRevision, trackLinks: state.trackLinks,
            documentBookmark: state.documentBookmark,
            collectionLinks: .init(playlists: state.collectionLinks?.playlists ?? [], folders: folders))
    }
}
