import Foundation
import TDJCore

struct RekordboxPlaylistReview: Sendable {
    let proposal: ExternalLibrarySyncProposal
    let state: ExternalLibrarySyncState
    let store: ExternalLibrarySyncStore
    let reportURL: URL
    let canConfirmMatches: Bool
    let hasUnlinkedDestination: Bool
    let availableConflictChoices: Set<Int>
    let playlistTitles: [ExternalPlaylistIdentity: String]
    private let localFolders: [String: String]
    private let vendorFolders: [String: String]
    private let trackTitles: [String: String]

    init(
        state: ExternalLibrarySyncState, store: ExternalLibrarySyncStore, reportURL: URL,
        external: ExternalLibrarySnapshot, mapping: RekordboxPlaylistIdentityCapture.Mapping,
        library: LibrarySnapshot, collection: CollectionPlaylists, checkWorkAllowed: () throws -> Void
    ) throws {
        self.state = state
        self.store = store
        self.reportURL = reportURL
        let adapter = try ExternalLibraryLocalPlaylistSync(state: state)
        let comparison = try adapter.review(
            with: external, library: library, collection: collection, checkWorkAllowed: checkWorkAllowed)
        proposal = comparison.proposal
        availableConflictChoices = comparison.availableConflictChoices
        if proposal.conflicts.isEmpty, !proposal.writes.contains(where: { $0.target == .local }) {
            let confirmed = try adapter.confirmedCheckpoint(
                for: proposal, external: external, library: library, savedCollection: collection,
                checkWorkAllowed: checkWorkAllowed)
            canConfirmMatches = confirmed != state
        } else {
            canConfirmMatches = false
        }

        let paths = try collection.folderPaths(checkWorkAllowed: checkWorkAllowed)
        let localFolders = try (state.collectionLinks?.folders ?? []).compactMap { link -> (String, String)? in
            try checkWorkAllowed()
            return paths[link.localID].map { (link.nativeID, $0.joined(separator: " / ")) }
        }
        self.localFolders = Dictionary(uniqueKeysWithValues: localFolders)
        vendorFolders = Dictionary(
            uniqueKeysWithValues: try mapping.folders.map { path, record in
                try checkWorkAllowed()
                return (record.nativeID, path.joined(separator: " / "))
            })
        let folderIDs = Set(localFolders.map(\.0))
        hasUnlinkedDestination = proposal.writes.contains { write in
            guard write.target == .local, case .value(let id) = write.fields.parentFolderID else { return false }
            return !folderIDs.contains(id)
        }

        let local = Dictionary(uniqueKeysWithValues: collection.playlists.map { ($0.id, $0) })
        var titles = Dictionary(uniqueKeysWithValues: external.playlists.map { ($0.identity, $0.name) })
        for link in state.collectionLinks?.playlists ?? [] {
            try checkWorkAllowed()
            guard let record = local[link.localID] else { continue }
            let path = record.parentFolderID.flatMap { paths[$0] } ?? []
            titles[link.identity] = (path + [record.name]).joined(separator: " / ")
        }
        playlistTitles = titles

        let library = library.preparingTrackLookup()
        trackTitles = Dictionary(
            uniqueKeysWithValues: try state.trackLinks.compactMap { link in
                try checkWorkAllowed()
                return library.track(id: link.trackID).map { (link.identity.nativeID, $0.title) }
            })
    }

    func describeOrder(_ field: ExternalFieldState<[String]>, checkWorkAllowed: () throws -> Void) throws -> String {
        switch field {
        case .unknown: return "Unknown"
        case .cleared: return "Empty playlist"
        case .value(let ids):
            if ids.isEmpty { return "Empty playlist" }
            return try ids.enumerated().map { index, id in
                try checkWorkAllowed()
                return "\(index + 1). \(trackTitles[id] ?? "Track \(id)")"
            }.joined(separator: "\n")
        }
    }

    func describeFolder(_ field: ExternalFieldState<String>, library: ExternalLibrarySyncTarget) -> String {
        switch field {
        case .unknown: "Unknown"
        case .cleared: "Root"
        case .value(let id):
            switch library {
            case .local: localFolders[id] ?? vendorFolders[id].map { "Unlinked folder · \($0)" } ?? "Unlinked folder"
            case .external: vendorFolders[id] ?? "Unverified folder"
            }
        }
    }
}
