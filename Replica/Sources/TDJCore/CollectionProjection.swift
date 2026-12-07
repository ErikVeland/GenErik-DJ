import Foundation

public struct CollectionGroup: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let isAppPlaylist: Bool

    init(id: String, name: String, isAppPlaylist: Bool = false) {
        self.id = id
        self.name = name
        self.isAppPlaylist = isAppPlaylist
    }
}

public struct CollectionProjection: Sendable {
    public let tracks: [Track]
    public let groups: [CollectionGroup]
    private static let worker = AnalysisWorker()

    public static func build(
        tracks: [Track], suggestionIDs: [String]?, search: String, sort: CollectionSort, category: CollectionCategory,
        group: String?, playlists: CollectionPlaylists, catalog: MusicLibraryCatalog?
    ) async throws -> Self {
        try await worker.run { check in
            try check()
            var visibleTracks = tracks
            if try tracks.enumerated().contains(where: { index, track in
                if index.isMultiple(of: 256) { try check() }
                return track.nativeLibraryOnly == true
            }) {
                let localSources = Set((catalog?.items ?? []).lazy.filter(\.isOnDevice).map(\.source))
                visibleTracks = []
                visibleTracks.reserveCapacity(tracks.count)
                for (index, track) in tracks.enumerated() {
                    if index.isMultiple(of: 256) { try check() }
                    if track.nativeLibraryOnly != true
                        || (track.musicLibrarySources ?? []).contains(where: localSources.contains)
                    {
                        visibleTracks.append(track)
                    }
                }
            }
            let groups: [CollectionGroup]
            if category == .playlists {
                groups =
                    playlists.playlists.map { .init(id: $0.id.uuidString, name: $0.name, isAppPlaylist: true) }
                    + (catalog?.playlists.map { .init(id: "music:" + $0.id, name: $0.name) } ?? [])
            } else if category == .songs {
                groups = []
            } else {
                groups = Set(visibleTracks.map { category.value(for: $0) }).sorted {
                    $0.localizedStandardCompare($1) == .orderedAscending
                }.map { .init(id: $0, name: $0.isEmpty ? "Unknown" : $0) }
            }
            try check()
            let searching = search.contains { !$0.isWhitespace }
            var candidates = visibleTracks
            if !searching, let suggestionIDs {
                var lookup: [String: Track] = [:]
                let requested = Set(suggestionIDs)
                for (index, track) in visibleTracks.enumerated() {
                    if index.isMultiple(of: 256) { try check() }
                    if requested.contains(track.id) && lookup[track.id] == nil { lookup[track.id] = track }
                }
                candidates = suggestionIDs.compactMap { lookup[$0] }
            } else if !searching, let group {
                if category == .playlists {
                    if group.hasPrefix("music:"), let catalog {
                        let sources = Set(catalog.songs(playlistID: String(group.dropFirst(6))).map(\.source))
                        candidates = visibleTracks.filter { !sources.isDisjoint(with: $0.musicLibrarySources ?? []) }
                    } else {
                        let ids = playlists.playlists.first { $0.id.uuidString == group }?.trackIDs ?? []
                        let requested = Set(ids)
                        var byTrackID: [String: Track] = [:]
                        var bySourceID: [String: Track] = [:]
                        if !requested.isEmpty {
                            for (index, track) in visibleTracks.enumerated() {
                                if index.isMultiple(of: 256) { try check() }
                                if requested.contains(track.id) && byTrackID[track.id] == nil { byTrackID[track.id] = track }
                                for source in track.musicLibrarySources ?? []
                                where requested.contains(source.id) && bySourceID[source.id] == nil {
                                    bySourceID[source.id] = track
                                }
                            }
                        }
                        candidates = ids.compactMap { byTrackID[$0] ?? bySourceID[$0] }
                    }
                } else if category != .songs {
                    candidates = visibleTracks.filter { category.value(for: $0) == group }
                }
            }
            try check()
            let result = try CollectionBrowser.tracks(
                candidates, search: search, sort: suggestionIDs == nil || searching ? sort : nil,
                checkCancellation: check)
            try check()
            return Self(tracks: result, groups: groups)
        }
    }
}
