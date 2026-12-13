import Foundation

package enum ExternalLibraryLocalPlaylistSyncError: LocalizedError, Equatable {
    case linksUnavailable, unresolvedConflicts, staleReview, unverifiedMember, unverifiedFolder, unverifiedSave
    case conflictValueUnavailable

    package var errorDescription: String? {
        switch self {
        case .linksUnavailable: "Select linked playlists."
        case .unresolvedConflicts: "Resolve the playlist conflicts before applying changes."
        case .staleReview: "The playlist review is out of date. Compare the libraries again."
        case .unverifiedMember: "Verify the linked tracks before replacing the playlist order."
        case .unverifiedFolder: "Link the destination folder before moving the playlist."
        case .unverifiedSave: "Could not verify the saved playlist changes."
        case .conflictValueUnavailable: "Select a playlist conflict with a verified library value."
        }
    }
}

/// Compares verified playlist links and stages changes to existing GenErik records.
package struct ExternalLibraryLocalPlaylistSync: Sendable {
    private struct Entry: Encodable {
        let record: CollectionPlaylist
        let fields: ExternalLibraryPlaylistSnapshot
    }

    private struct Capture: Encodable {
        let entries: [Entry]
        let tracks: [ExternalLibraryTrackSnapshot]
        let folders: [CollectionPlaylistFolder]
    }

    private struct Comparison {
        let proposal: ExternalLibrarySyncProposal
        let capture: Capture
        let verifiedTracks: [String: ExternalLibraryTrackLink]
        let linkedFolders: [String: UUID]
    }

    private let state: ExternalLibrarySyncState
    private let playlistLinks: [ExternalLibraryCollectionLinks.Playlist]
    private let folderLinks: [ExternalLibraryCollectionLinks.Folder]
    private let trackLinks: [ExternalLibraryTrackLink]
    private var comparesFolderPlacement: Bool { state.kind != .traktorPro }

    package init(state: ExternalLibrarySyncState) throws {
        _ = try state.validatedTrackLinks()
        guard let links = state.collectionLinks, !links.playlists.isEmpty else {
            throw ExternalLibraryLocalPlaylistSyncError.linksUnavailable
        }
        try links.validate(libraryID: state.libraryID, commonSnapshot: state.commonSnapshot)
        self.state = state
        playlistLinks = links.playlists.sorted { $0.identity.nativeID < $1.identity.nativeID }
        folderLinks = links.folders.sorted { $0.nativeID < $1.nativeID }
        trackLinks = state.trackLinks.sorted { $0.identity.nativeID < $1.identity.nativeID }
    }

    package func compare(
        with external: ExternalLibrarySnapshot, library: LibrarySnapshot, collection: CollectionPlaylists,
        checkWorkAllowed: () throws -> Void = {}
    ) throws -> ExternalLibrarySyncProposal {
        try comparison(with: external, library: library, collection: collection, checkWorkAllowed: checkWorkAllowed)
            .proposal
    }

    package func review(
        with external: ExternalLibrarySnapshot, library: LibrarySnapshot, collection: CollectionPlaylists,
        checkWorkAllowed: () throws -> Void = {}
    ) throws -> (proposal: ExternalLibrarySyncProposal, availableConflictChoices: Set<Int>) {
        let current = try comparison(
            with: external, library: library, collection: collection, checkWorkAllowed: checkWorkAllowed)
        var choices = Set<Int>()
        for (index, conflict) in current.proposal.conflicts.enumerated() {
            try checkWorkAllowed()
            if try canAccept(conflict, in: current, checkWorkAllowed: checkWorkAllowed) { choices.insert(index) }
        }
        return (current.proposal, choices)
    }

    /// Rechecks both input snapshots and stages only the reviewed GenErik changes.
    package func stageReviewed(
        _ reviewed: ExternalLibrarySyncProposal, external: ExternalLibrarySnapshot, library: LibrarySnapshot,
        collection: CollectionPlaylists, acceptingConflict index: Int? = nil, checkWorkAllowed: () throws -> Void = {}
    ) throws -> CollectionPlaylists {
        let edits = try reviewedEdits(in: reviewed, acceptingConflict: index)
        let current = try comparison(
            with: external, library: library, collection: collection, checkWorkAllowed: checkWorkAllowed)
        guard current.proposal == reviewed else { throw ExternalLibraryLocalPlaylistSyncError.staleReview }
        if let index, try !canAccept(current.proposal.conflicts[index], in: current, checkWorkAllowed: checkWorkAllowed)
        {
            throw ExternalLibraryLocalPlaylistSyncError.conflictValueUnavailable
        }
        let records = Dictionary(uniqueKeysWithValues: current.capture.entries.map { ($0.fields.identity, $0.record) })
        var staged = collection
        for write in edits.writes where write.target == .local {
            try checkWorkAllowed()
            guard case .playlist(let identity) = write.itemIdentity, let record = records[identity] else {
                throw ExternalLibraryLocalPlaylistSyncError.staleReview
            }
            let order: [String]
            switch write.fields.orderedTrackIDs {
            case .unknown: order = record.trackIDs
            case .cleared: order = []
            case .value(let ids):
                order = try ids.map { id in
                    try checkWorkAllowed()
                    guard let link = current.verifiedTracks[id] else {
                        throw ExternalLibraryLocalPlaylistSyncError.unverifiedMember
                    }
                    return link.trackID
                }
            }
            let parent: UUID?
            switch write.fields.parentFolderID {
            case .unknown: parent = record.parentFolderID
            case .cleared: parent = nil
            case .value(let id):
                guard let folder = current.linkedFolders[id] else {
                    throw ExternalLibraryLocalPlaylistSyncError.unverifiedFolder
                }
                parent = folder
            }
            try staged.applyReviewedPlaylist(record, trackIDs: order, parentFolderID: parent)
        }
        try checkWorkAllowed()
        return staged
    }

    /// Advances only fields that agree in the saved collection and current vendor snapshot.
    package func confirmedCheckpoint(
        for proposal: ExternalLibrarySyncProposal, external: ExternalLibrarySnapshot, library: LibrarySnapshot,
        savedCollection: CollectionPlaylists, acceptingConflict index: Int? = nil,
        checkWorkAllowed: () throws -> Void = {}
    ) throws -> ExternalLibrarySyncState {
        guard index != nil || proposal.conflicts.isEmpty, external.kind == state.kind,
            external.libraryID == state.libraryID,
            external.sourceRevision == proposal.externalRevision
        else { throw ExternalLibraryLocalPlaylistSyncError.staleReview }
        let edits = try reviewedEdits(in: proposal, acceptingConflict: index)
        let agreements = try agreements(
            external: external, library: library, savedCollection: savedCollection, checkWorkAllowed: checkWorkAllowed)
        var confirmed = index == nil ? agreements : [:]
        for write in edits.writes where write.target == .local {
            try checkWorkAllowed()
            guard case .playlist(let identity) = write.itemIdentity, let agreement = agreements[identity],
                write.fields.orderedTrackIDs == .unknown
                    || Self.order(write.fields.orderedTrackIDs) == agreement.orderedTrackIDs,
                write.fields.parentFolderID == .unknown || write.fields.parentFolderID == agreement.parentFolderID
            else { throw ExternalLibraryLocalPlaylistSyncError.unverifiedSave }
            if index != nil {
                var fields = write.fields
                fields.orderedTrackIDs = Self.order(fields.orderedTrackIDs)
                confirmed[identity] = fields
            }
        }
        return try recordAgreements(confirmed, checkWorkAllowed: checkWorkAllowed)
    }

    private func reviewedEdits(in review: ExternalLibrarySyncProposal, acceptingConflict index: Int?) throws
        -> ExternalLibrarySyncProposal
    {
        if let index {
            guard let selected = review.acceptingExternalConflict(at: index),
                case .playlist = review.conflicts[index].itemIdentity
            else { throw ExternalLibraryLocalPlaylistSyncError.conflictValueUnavailable }
            return selected
        }
        guard review.conflicts.isEmpty else { throw ExternalLibraryLocalPlaylistSyncError.unresolvedConflicts }
        return review
    }

    private func canAccept(
        _ conflict: ExternalLibrarySyncConflict, in current: Comparison, checkWorkAllowed: () throws -> Void
    ) throws -> Bool {
        guard case .playlist = conflict.itemIdentity else { return false }
        switch (conflict.field, conflict.local, conflict.external) {
        case (.orderedTrackIDs, .orderedTrackIDs(let local), .orderedTrackIDs(let external)):
            guard case .value(let existing) = Self.order(local), case .value(let incoming) = Self.order(external) else {
                return false
            }
            for members in [existing, incoming] {
                for id in members {
                    try checkWorkAllowed()
                    if current.verifiedTracks[id] == nil { return false }
                }
            }
            return true
        case (.parentFolderID, .parentFolderID, .parentFolderID(let destination)):
            switch destination {
            case .unknown: return false
            case .cleared: return true
            case .value(let id): return current.linkedFolders[id] != nil
            }
        default:
            return false
        }
    }

    /// Starts the checkpoint for one new link using fields that already agree.
    package func establishAgreement(
        for identity: ExternalPlaylistIdentity, external: ExternalLibrarySnapshot, library: LibrarySnapshot,
        savedCollection: CollectionPlaylists, checkWorkAllowed: () throws -> Void
    ) throws -> ExternalLibrarySyncState {
        guard external.kind == state.kind, external.libraryID == state.libraryID else {
            throw ExternalLibraryLocalPlaylistSyncError.staleReview
        }
        let agreements = try agreements(
            external: external, library: library, savedCollection: savedCollection, checkWorkAllowed: checkWorkAllowed)
        guard let agreement = agreements[identity] else { throw ExternalLibraryLocalPlaylistSyncError.staleReview }
        return try recordAgreements([identity: agreement], checkWorkAllowed: checkWorkAllowed)
    }

    private func agreements(
        external: ExternalLibrarySnapshot, library: LibrarySnapshot, savedCollection: CollectionPlaylists,
        checkWorkAllowed: () throws -> Void
    ) throws -> [ExternalPlaylistIdentity: ExternalLibraryWriteFields] {
        let saved = try capture(library: library, collection: savedCollection, checkWorkAllowed: checkWorkAllowed)
        let verified = try verifiedTracks(local: saved.tracks, external: external, checkWorkAllowed: checkWorkAllowed)
        let externalPlaylists = try ExternalLibrarySyncMerger.playlistMap(external)
        var agreements: [ExternalPlaylistIdentity: ExternalLibraryWriteFields] = [:]
        for entry in saved.entries {
            try checkWorkAllowed()
            let local = entry.fields
            guard let vendor = externalPlaylists[local.identity] else { continue }
            var agreement = ExternalLibraryWriteFields()
            if case .value(let ids) = local.orderedTrackIDs, local.orderedTrackIDs == Self.order(vendor.orderedTrackIDs)
            {
                var allVerified = true
                for id in ids {
                    try checkWorkAllowed()
                    if verified[id] == nil {
                        allVerified = false
                        break
                    }
                }
                if allVerified { agreement.orderedTrackIDs = local.orderedTrackIDs }
            }
            if comparesFolderPlacement, local.parentFolderID == vendor.parentFolderID {
                agreement.parentFolderID = local.parentFolderID
            }
            agreements[local.identity] = agreement
        }
        return agreements
    }

    private func recordAgreements(
        _ agreements: [ExternalPlaylistIdentity: ExternalLibraryWriteFields], checkWorkAllowed: () throws -> Void
    ) throws -> ExternalLibrarySyncState {
        let base = state.commonSnapshot
        let playlists = try base.playlists.map { previous in
            try checkWorkAllowed()
            guard let agreement = agreements[previous.identity] else { return previous }
            var changed = previous
            if agreement.orderedTrackIDs != .unknown { changed.orderedTrackIDs = agreement.orderedTrackIDs }
            if agreement.parentFolderID != .unknown { changed.parentFolderID = agreement.parentFolderID }
            return changed
        }
        return state.withCommonSnapshot(
            .init(
                kind: base.kind, libraryID: base.libraryID, sourceRevision: base.sourceRevision, tracks: base.tracks,
                playlists: playlists))
    }

    private func capture(library: LibrarySnapshot, collection: CollectionPlaylists, checkWorkAllowed: () throws -> Void)
        throws -> Capture
    {
        let library = library.preparingTrackLookup()
        var tracks: [ExternalLibraryTrackSnapshot] = []
        var nativeIDs: [String: String] = [:]
        for link in trackLinks {
            try checkWorkAllowed()
            guard link.localTrack(in: library) != nil else { continue }
            tracks.append(.init(identity: link.identity, mediaIdentity: .value(link.contentSHA256)))
            nativeIDs[link.trackID] = link.identity.nativeID
        }
        let foldersByID = Dictionary(uniqueKeysWithValues: collection.folders.map { ($0.id, $0) })
        let folders = folderLinks.compactMap { foldersByID[$0.localID] }
        let nativeFolders = Dictionary(uniqueKeysWithValues: folderLinks.map { ($0.localID, $0.nativeID) })
        let playlistsByID = Dictionary(uniqueKeysWithValues: collection.playlists.map { ($0.id, $0) })
        let entries = try playlistLinks.compactMap { link -> Entry? in
            try checkWorkAllowed()
            guard let playlist = playlistsByID[link.localID] else { return nil }
            let mapped = try playlist.trackIDs.compactMap { id -> String? in
                try checkWorkAllowed()
                return nativeIDs[id]
            }
            let order: ExternalFieldState<[String]> =
                mapped.count == playlist.trackIDs.count ? .value(mapped) : .unknown
            let parent: ExternalFieldState<String>
            if !comparesFolderPlacement {
                parent = .unknown
            } else if let id = playlist.parentFolderID {
                parent = nativeFolders[id].map(ExternalFieldState.value) ?? .unknown
            } else {
                parent = .cleared
            }
            return .init(
                record: playlist,
                fields: .init(
                    identity: link.identity, name: playlist.name, parentFolderID: parent, orderedTrackIDs: order))
        }
        return .init(entries: entries, tracks: tracks, folders: folders)
    }

    private func verifiedTracks(
        local: [ExternalLibraryTrackSnapshot], external: ExternalLibrarySnapshot, checkWorkAllowed: () throws -> Void
    ) throws -> [String: ExternalLibraryTrackLink] {
        let common = try ExternalLibrarySyncMerger.trackMap(state.commonSnapshot)
        let vendor = try ExternalLibrarySyncMerger.trackMap(external)
        let localMedia = Dictionary(uniqueKeysWithValues: local.map { ($0.identity, $0.mediaIdentity) })
        var result: [String: ExternalLibraryTrackLink] = [:]
        for link in trackLinks {
            try checkWorkAllowed()
            let media = ExternalFieldState.value(link.contentSHA256)
            if common[link.identity]?.mediaIdentity == media, localMedia[link.identity] == media,
                vendor[link.identity]?.mediaIdentity == media
            {
                result[link.identity.nativeID] = link
            }
        }
        return result
    }

    private func comparison(
        with external: ExternalLibrarySnapshot, library: LibrarySnapshot, collection: CollectionPlaylists,
        checkWorkAllowed: () throws -> Void
    ) throws -> Comparison {
        let capture = try capture(library: library, collection: collection, checkWorkAllowed: checkWorkAllowed)
        let verified = try verifiedTracks(local: capture.tracks, external: external, checkWorkAllowed: checkWorkAllowed)
        // The merger uses these tracks to check new members. Playlist review leaves track preparation out of scope.
        let tracks = capture.tracks.filter { verified[$0.identity.nativeID] != nil }
        let identities = Set(playlistLinks.map(\.identity))
        func scoped(_ source: ExternalLibrarySnapshot) throws -> ExternalLibrarySnapshot {
            let playlists = try source.playlists.compactMap { playlist -> ExternalLibraryPlaylistSnapshot? in
                try checkWorkAllowed()
                guard identities.contains(playlist.identity) else { return nil }
                var entry = playlist
                entry.orderedTrackIDs = Self.order(entry.orderedTrackIDs)
                if !comparesFolderPlacement { entry.parentFolderID = .unknown }
                return entry
            }
            return .init(
                kind: source.kind, libraryID: source.libraryID, sourceRevision: source.sourceRevision, tracks: tracks,
                playlists: playlists)
        }
        let local = ExternalLibrarySnapshot(
            kind: state.kind, libraryID: state.libraryID,
            sourceRevision: ExternalLibraryRevision(data: try JSONEncoder.sorted.encode(capture)).digest,
            tracks: tracks, playlists: capture.entries.map(\.fields))
        let proposal = try ExternalLibrarySyncMerger.propose(
            base: scoped(state.commonSnapshot), local: local, external: scoped(external))
        let folderIDs = Set(capture.folders.map(\.id))
        let linkedFolders = Dictionary(
            uniqueKeysWithValues: try folderLinks.compactMap { link -> (String, UUID)? in
                try checkWorkAllowed()
                return folderIDs.contains(link.localID) ? (link.nativeID, link.localID) : nil
            })
        try checkWorkAllowed()
        return .init(proposal: proposal, capture: capture, verifiedTracks: verified, linkedFolders: linkedFolders)
    }

    private static func order(_ field: ExternalFieldState<[String]>) -> ExternalFieldState<[String]> {
        field == .cleared ? .value([]) : field
    }
}
