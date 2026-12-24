import Foundation

private final class LibraryBrowserStorage: Sendable {
    let version = UUID()
    let entries: [LibraryBrowserEntry]
    let allEntries: [LibraryBrowserEntry]
    let rows: [String: Int]
    let allRows: [String: Int]
    let groups: [CollectionGroup]
    let groupSource: LibraryGroupSource
    let playlistTargets: LibraryGroupSource
    let selectedGroup: CollectionGroup?
    private static let retirement = DispatchQueue(label: "org.generikdj.browser-retirement", qos: .background)
    init(
        entries: [LibraryBrowserEntry], allEntries: [LibraryBrowserEntry], groups: [CollectionGroup],
        groupSource: LibraryGroupSource, playlistTargets: LibraryGroupSource, selectedGroup: CollectionGroup?,
        allRows: [String: Int], usesAllRows: Bool, check: @Sendable () throws -> Void
    ) throws {
        self.entries = entries
        self.allEntries = allEntries
        self.allRows = allRows
        if usesAllRows {
            rows = allRows
        } else {
            var lookup = [String: Int](minimumCapacity: entries.count)
            for index in entries.indices {
                if index & 255 == 0 { try check() }
                lookup[entries[index].id] = index
            }
            rows = lookup
        }
        self.groups = groups
        self.selectedGroup = selectedGroup
        self.groupSource = groupSource
        self.playlistTargets = playlistTargets
    }
    deinit {
        let entries = self.entries
        let allEntries = self.allEntries
        let rows = self.rows
        let allRows = self.allRows
        let groups = self.groups
        Self.retirement.async(qos: .background, flags: .enforceQoS) {
            withExtendedLifetime((entries, allEntries, rows, allRows, groups)) {}
        }
    }
}

public struct LibraryBrowserProjection: Sendable {
    private let storage: LibraryBrowserStorage
    package var version: UUID { storage.version }
    public var entries: [LibraryBrowserEntry] { storage.entries }
    public var allEntries: [LibraryBrowserEntry] { storage.allEntries }
    public var groups: [CollectionGroup] { storage.groups }
    public var groupSource: LibraryGroupSource { storage.groupSource }
    public var playlistTargets: LibraryGroupSource { storage.playlistTargets }
    public var selectedGroup: CollectionGroup? { storage.selectedGroup }
    private static let worker = AnalysisWorker()

    package func rowIndex(for id: String?) -> Int? {
        id.flatMap { storage.rows[$0] }
    }

    package func prepList(for ids: [String]) -> (entries: [LibraryBrowserEntry], unavailable: [String]) {
        var queued: [LibraryBrowserEntry] = []
        var unavailable: [String] = []
        for id in ids {
            if let index = storage.rows[id] {
                queued.append(entries[index])
            } else if let index = storage.allRows[id] {
                queued.append(allEntries[index])
            } else {
                unavailable.append(id)
            }
        }
        return (queued, unavailable)
    }

    public static func build(
        tracks: [Track], suggestionIDs: [String]?, search: String, sort: CollectionSort?, reversed: Bool = false,
        category: CollectionCategory,
        group: String?, playlists: CollectionPlaylists, catalog: MusicLibraryCatalog?, previous: Self? = nil,
        hints: [String: BrowserPreparationHint] = [:]
    ) async throws -> Self {
        try await worker.run { check in
            try buildOnWorker(
                tracks: tracks, suggestionIDs: suggestionIDs, search: search, sort: sort, reversed: reversed,
                category: category, group: group, playlists: playlists, catalog: catalog, previous: previous, hints: hints, check: check)
        }
    }
    package static func build(
        librarySource: BackgroundOwnedValue<LibrarySnapshot>, catalogSource: BackgroundOwnedValue<MusicLibraryCatalog>?,
        suggestionIDs: [String]?, search: String, sort: CollectionSort?, reversed: Bool = false,
        category: CollectionCategory, group: String?,
        playlists: CollectionPlaylists, previous: Self? = nil, hints: [String: BrowserPreparationHint] = [:]
    ) async throws -> Self {
        try await worker.run { check in
            let tracks = librarySource.withValue { $0.tracks }
            let catalog = catalogSource?.withValue { $0 }
            return try buildOnWorker(
                tracks: tracks, suggestionIDs: suggestionIDs, search: search, sort: sort, reversed: reversed,
                category: category, group: group, playlists: playlists, catalog: catalog, previous: previous, hints: hints, check: check)
        }
    }
    private static func buildOnWorker(
        tracks: [Track], suggestionIDs: [String]?, search: String, sort: CollectionSort?, reversed: Bool = false,
        category: CollectionCategory,
        group: String?, playlists: CollectionPlaylists, catalog: MusicLibraryCatalog?, previous: Self?,
        hints: [String: BrowserPreparationHint] = [:], check: @Sendable () throws -> Void
    ) throws -> Self {
        try check()
        var steps = 0
        func tick() throws {
            steps &+= 1
            if steps & 255 == 0 { try check() }
        }
        var byTrack: [String: Int] = [:]
        var bySourceID: [String: Int] = [:]
        for (index, track) in tracks.enumerated() {
            try tick()
            if byTrack[track.id] == nil { byTrack[track.id] = index }
            for source in track.musicLibrarySources ?? [] where bySourceID[source.id] == nil {
                bySourceID[source.id] = index
            }
        }
        var all: [LibraryBrowserEntry] = []
        var byNative: [String: Int] = [:]
        var represented: Set<String> = []
        var itemsBySource: [MusicLibrarySource: Int] = [:]
        for item in catalog?.items ?? [] {
            try tick()
            guard item.isOnDevice || (item.source.platform == .iosMusic && item.availability == .notDownloaded) else { continue }
            guard byNative[item.id] == nil else { continue }
            let track = bySourceID[item.source.id].map { tracks[$0] }
            let entry = LibraryBrowserEntry(nativeItem: item, track: track, hint: hints[item.id])
            guard entry.canLoad else { continue }
            byNative[item.id] = all.count
            itemsBySource[item.source] = all.count
            all.append(entry)
            if let track { represented.insert(track.id) }
        }
        func nativeEntry(_ id: String) throws -> LibraryBrowserEntry? {
            try tick()
            return byNative[id].map { all[$0] }
        }
        func canonical(_ track: Track) -> LibraryBrowserEntry? {
            guard track.nativeLibraryOnly == true else { return .init(track: track) }
            let items = (track.musicLibrarySources ?? []).compactMap { source in
                itemsBySource[source].flatMap { all[$0].nativeItem }
            }
            if let item = items.first(where: \.isOnDevice) { return .init(track: track, nativeItem: item) }
            return nil
        }
        let nativeCount = all.count
        for track in tracks where !represented.contains(track.id) {
            try tick()
            if let entry = canonical(track) { all.append(entry) }
        }
        let playlistTargets = try playlists.playlistGroups(checkCancellation: tick)
        let groups: [CollectionGroup]
        if category == .playlists {
            var values = playlistTargets
            for playlist in catalog?.playlists ?? [] where playlist.itemIDs.contains(where: { byNative[$0] != nil }) {
                try tick()
                values.append(.init(id: "music:" + playlist.id, name: playlist.name))
            }
            groups = values
        } else if category == .songs {
            groups = []
        } else {
            var values: Set<String> = []
            for entry in all {
                try tick()
                values.insert(categoryValue(entry, category: category))
            }
            groups = try values.sorted { a, b in
                try tick()
                return a.localizedStandardCompare(b) == .orderedAscending
            }.map { .init(id: $0, name: $0.isEmpty ? "Unknown" : $0) }
        }
        func resolveEntry(_ id: String) throws -> LibraryBrowserEntry? {
            if let index = byTrack[id] { return canonical(tracks[index]) }
            if let native = try nativeEntry(id) { return native }
            return bySourceID[id].flatMap { canonical(tracks[$0]) }?.withOccurrenceID(id)
        }
        func resolve(_ ids: [String]) throws -> [LibraryBrowserEntry] {
            var result: [LibraryBrowserEntry] = []
            var seen: Set<String> = []
            for id in ids {
                try tick()
                if let entry = try resolveEntry(id), seen.insert(entry.id).inserted { result.append(entry) }
            }
            return result
        }
        let words = search.split(whereSeparator: \.isWhitespace).map(String.init)
        var candidates: [LibraryBrowserEntry]?
        if words.isEmpty, let suggestionIDs {
            candidates = try resolve(suggestionIDs)
        } else if words.isEmpty, let group {
            if category == .playlists {
                if group.hasPrefix("music:") {
                    let id = String(group.dropFirst(6))
                    let occurrences = try LibraryPlaylistOccurrences.build(
                        playlistID: id, itemIDs: catalog?.playlists.first { $0.id == id }?.itemIDs ?? [],
                        checkCancellation: check)
                    var rows: [LibraryBrowserEntry] = []
                    rows.reserveCapacity(occurrences.count)
                    for occurrence in occurrences {
                        try tick()
                        if let entry = try nativeEntry(occurrence.membershipID) {
                            rows.append(entry.withOccurrenceID(occurrence.id))
                        }
                    }
                    candidates = rows
                } else {
                    let ids = playlists.playlists.first { $0.id.uuidString == group }?.trackIDs ?? []
                    var rows: [LibraryBrowserEntry] = []
                    rows.reserveCapacity(ids.count)
                    var counts: [String: Int] = [:]
                    for id in ids {
                        try tick()
                        guard let entry = try resolveEntry(id) else { continue }
                        let ordinal = counts[entry.id, default: 0]
                        counts[entry.id] = ordinal + 1
                        if ordinal == 0 {
                            rows.append(entry)
                        } else {
                            let rowID = LibraryPlaylistOccurrences.rowID(playlistID: group, itemID: entry.id, ordinal: ordinal)
                            rows.append(entry.withOccurrenceID(rowID))
                        }
                    }
                    candidates = rows
                }
            } else if category != .songs {
                candidates = try all.filter { entry in
                    try tick()
                    return categoryValue(entry, category: category) == group
                }
            }
        }
        // Resolve native playlist members before extending the Music index to local files.
        for index in nativeCount..<all.count {
            try tick()
            byNative[all[index].id] = index
        }
        let result = try matchingEntries(
            candidates ?? all, words: words, sort: suggestionIDs == nil || !words.isEmpty ? sort : nil,
            reversed: reversed, check: check)
        try check()
        let source = try LibraryGroupSource.prepared(
            groups: groups, sortByName: false, reusing: previous?.groupSource, checkCancellation: check)
        let targets = try LibraryGroupSource.prepared(
            groups: playlistTargets, sortByName: false, reusing: previous?.playlistTargets, checkCancellation: check)
        return Self(
            storage: try .init(
                entries: result, allEntries: all, groups: groups, groupSource: source, playlistTargets: targets,
                selectedGroup: source.group(for: group), allRows: byNative,
                usesAllRows: candidates == nil && words.isEmpty && sort == nil, check: check))
    }

    package func filteringAllEntries(search: String, sort: CollectionSort?, reversed: Bool) async throws -> Self {
        try await Self.worker.run { check in
            let words = search.split(whereSeparator: \.isWhitespace).map(String.init)
            let rows = try Self.matchingEntries(allEntries, words: words, sort: sort, reversed: reversed, check: check)
            return Self(storage: try .init(
                entries: rows, allEntries: allEntries, groups: groups, groupSource: groupSource,
                playlistTargets: playlistTargets, selectedGroup: selectedGroup, allRows: storage.allRows,
                usesAllRows: words.isEmpty && sort == nil, check: check))
        }
    }

    private static func matchingEntries(
        _ candidates: [LibraryBrowserEntry], words: [String], sort: CollectionSort?, reversed: Bool,
        check: @Sendable () throws -> Void
    ) throws -> [LibraryBrowserEntry] {
        try check()
        if words.isEmpty && sort == nil { return candidates }
        var steps = 0
        func tick() throws {
            steps &+= 1
            if steps & 255 == 0 { try check() }
        }
        var indices: [Int] = []
        for index in candidates.indices {
            try tick()
            let entry = candidates[index]
            if words.allSatisfy({ word in
                [entry.title, entry.artist, entry.album, entry.genre ?? ""].contains {
                    $0.localizedStandardContains(word)
                }
            }) {
                indices.append(index)
            }
        }
        if let sort {
            indices = try indices.sorted { a, b in
                try tick()
                let left = candidates[a]
                let right = candidates[b]
                switch sort {
                case .title, .artist, .album:
                    let lhs = sort == .title ? left.title : sort == .artist ? left.artist : left.album
                    let rhs = sort == .title ? right.title : sort == .artist ? right.artist : right.album
                    let order = lhs.localizedStandardCompare(rhs)
                    if order != .orderedSame { return reversed ? order == .orderedDescending : order == .orderedAscending }
                case .dateAdded:
                    let lhs = left.nativeItem?.dateAdded ?? left.track?.dateAdded
                    let rhs = right.nativeItem?.dateAdded ?? right.track?.dateAdded
                    if lhs != rhs {
                        guard let lhs else { return false }
                        guard let rhs else { return true }
                        return reversed ? lhs < rhs : lhs > rhs
                    }
                case .key:
                    let lhs = left.key?.name
                    let rhs = right.key?.name
                    if lhs != rhs {
                        guard let lhs else { return false }
                        guard let rhs else { return true }
                        let order = lhs.localizedStandardCompare(rhs)
                        return reversed ? order == .orderedDescending : order == .orderedAscending
                    }
                case .duration:
                    let lhs = left.duration
                    let rhs = right.duration
                    if lhs != rhs {
                        guard let lhs else { return false }
                        guard let rhs else { return true }
                        return reversed ? lhs > rhs : lhs < rhs
                    }
                case .bpm:
                    let lhs = left.bpm
                    let rhs = right.bpm
                    if lhs != rhs {
                        guard let lhs else { return false }
                        guard let rhs else { return true }
                        return reversed ? lhs > rhs : lhs < rhs
                    }
                }
                return a < b
            }
        }
        var result: [LibraryBrowserEntry] = []
        result.reserveCapacity(indices.count)
        for index in indices {
            try tick()
            result.append(candidates[index])
        }
        return result
    }

    public static func selectedIDs(selection: Set<String>, tracks: [Track], catalog: MusicLibraryCatalog?) async throws
        -> [String]
    {
        try await worker.run { check in
            try selectedIDsOnWorker(selection: selection, tracks: tracks, catalog: catalog, check: check)
        }
    }
    package static func selectedIDs(
        selection: Set<String>, librarySource: BackgroundOwnedValue<LibrarySnapshot>,
        catalogSource: BackgroundOwnedValue<MusicLibraryCatalog>?
    ) async throws -> [String] {
        try await worker.run { check in
            let tracks = librarySource.withValue { $0.tracks }
            let catalog = catalogSource?.withValue { $0 }
            return try selectedIDsOnWorker(selection: selection, tracks: tracks, catalog: catalog, check: check)
        }
    }
    private static func selectedIDsOnWorker(
        selection: Set<String>, tracks: [Track], catalog: MusicLibraryCatalog?, check: @Sendable () throws -> Void
    ) throws -> [String] {
        var ids: [String] = []
        var seen: Set<String> = []
        let localItems = (catalog?.items ?? []).filter(\.isOnDevice)
        let localItemIDs = Set(localItems.map(\.id))
        let localSources = Set(localItems.map(\.source))
        for track in tracks {
            try check()
            let hasLocalSource = (track.musicLibrarySources ?? []).contains(where: { localSources.contains($0) })
            if track.nativeLibraryOnly != true || hasLocalSource {
                if selection.contains(track.id), seen.insert(track.id).inserted { ids.append(track.id) }
            }
        }
        for item in localItems {
            try check()
            if selection.contains(item.id), seen.insert(item.id).inserted { ids.append(item.id) }
        }
        for track in tracks where track.nativeLibraryOnly != true {
            try check()
            for source in track.musicLibrarySources ?? [] where !localItemIDs.contains(source.id) {
                try check()
                if selection.contains(source.id), seen.insert(track.id).inserted { ids.append(track.id) }
            }
        }
        for track in tracks {
            try check()
            for source in track.musicLibrarySources ?? [] {
                try check()
                let id = source.id
                if localItemIDs.contains(id), selection.contains(id), seen.insert(id).inserted { ids.append(id) }
            }
        }
        return ids
    }
    private static func categoryValue(_ entry: LibraryBrowserEntry, category: CollectionCategory) -> String {
        switch category {
        case .artists: return entry.artist
        case .albums: return entry.album
        case .genre: return entry.genre ?? ""
        default: return ""
        }
    }
}

public struct LibraryBrowserRowWindow: Sendable {
    public static let rowHeight = 58.0
    public static let maximumRows = 128
    public let range: Range<Int>
    public let topHeight: Double
    public let bottomHeight: Double
    public init(count: Int, offset: Double, viewportHeight: Double) {
        let count = max(0, count)
        let height = viewportHeight.isFinite ? max(0, viewportHeight) : 0
        guard count > 0 else {
            range = 0..<0
            topHeight = 0
            bottomHeight = 0
            return
        }
        let offset = offset.isFinite ? max(0, offset) : 0
        let position = min(offset, max(0, Double(count) * Self.rowHeight - height))
        let first = min(count - 1, Int(position / Self.rowHeight))
        let visible = Int(min(Double(Self.maximumRows - 24), ceil(height / Self.rowHeight) + 1))
        let lower = max(0, first - 12)
        let upper = min(count, first + visible + 12)
        range = lower..<min(upper, lower + Self.maximumRows)
        topHeight = Double(range.lowerBound) * Self.rowHeight
        bottomHeight = Double(count - range.upperBound) * Self.rowHeight
    }
}

/// Every index a lazy browser list renders, first to last. Rows are fixed at LibraryBrowserRowWindow.rowHeight.
public struct LibraryBrowserRows: Sendable, Equatable {
    public let count: Int
    public init(count: Int) { self.count = max(0, count) }
    public var indices: Range<Int> { 0..<count }
    public var contentHeight: Double { Double(count) * LibraryBrowserRowWindow.rowHeight }
}
