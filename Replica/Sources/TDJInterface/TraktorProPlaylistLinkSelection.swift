import Foundation
import TDJCore

struct TraktorProPlaylistLinkSelection: Sendable {
    let state: ExternalLibrarySyncState
    let collection: CollectionPlaylists
    let sourceRevision: String
    let vendorPlaylists: [ExternalLibraryLinkCandidate<String>]
    let localPlaylists: [ExternalLibraryLinkCandidate<UUID>]

    init(
        state: ExternalLibrarySyncState, collection: CollectionPlaylists,
        document: TraktorProNMLDocument, checkWorkAllowed: () throws -> Void
    ) throws {
        self.state = state
        self.collection = collection
        sourceRevision = document.sourceRevision
        let linked = state.collectionLinks
        let nativeIDs = Set(linked?.playlists.map(\.identity.nativeID) ?? [])
        let localIDs = Set((linked?.playlists.map(\.localID) ?? []) + (linked?.folders.map(\.localID) ?? []))
        let candidates = try (document.playlists ?? []).compactMap {
            playlist -> ExternalLibraryLinkCandidate<String>? in
            try checkWorkAllowed()
            guard !nativeIDs.contains(playlist.nativeID) else { return nil }
            return .init(id: playlist.nativeID, title: (playlist.folderPath + [playlist.name]).joined(separator: " / "))
        }
        vendorPlaylists = ExternalLibraryLinkCandidate.distinguishDuplicateTitles(candidates) { $0 }
        let paths = try collection.folderPaths(checkWorkAllowed: checkWorkAllowed)
        localPlaylists = try ExternalLibraryLinkCandidate<UUID>.availableLocalRecords(
            collection.playlists, id: \.id, excluding: localIDs, checkWorkAllowed: checkWorkAllowed
        ) { playlist in
            let path = playlist.parentFolderID.flatMap { paths[$0] } ?? []
            return (path + [playlist.name]).joined(separator: " / ")
        }
    }

    func adding(nativeID: String, localID: UUID) throws -> ExternalLibrarySyncState {
        guard vendorPlaylists.contains(where: { $0.id == nativeID }),
            localPlaylists.contains(where: { $0.id == localID }),
            let name = collection.playlists.first(where: { $0.id == localID })?.name
        else { throw ExternalLibraryPlaylistLinkError.selectionUnavailable }
        return state.stagingPlaylistLink(nativeID: nativeID, localID: localID, name: name)
    }
}
