import Foundation

public struct CollectionPlaylist: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var trackIDs: [String]
    public fileprivate(set) var parentFolderID: UUID? = nil
}

package struct CollectionPlaylistFolder: Codable, Equatable, Sendable {
    package let id: UUID
    package let name: String
    package let parentFolderID: UUID?
}

public struct CollectionPlaylists: Codable, Equatable, Sendable {
    public private(set) var playlists: [CollectionPlaylist] = []
    private var storedFolders: [CollectionPlaylistFolder]?
    package var folders: [CollectionPlaylistFolder] { storedFolders ?? [] }

    private enum CodingKeys: String, CodingKey {
        case playlists
        case storedFolders = "folders"
    }

    public init() {}

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        playlists = try fields.decode([CollectionPlaylist].self, forKey: .playlists)
        if let folders = try fields.decodeIfPresent([CollectionPlaylistFolder].self, forKey: .storedFolders),
            !folders.isEmpty
        {
            storedFolders = folders
        }
        try validateHierarchy()
    }

    public mutating func add(trackIDs: [String], to id: UUID? = nil, name: String = "") throws {
        if let id {
            guard let index = playlists.firstIndex(where: { $0.id == id }) else { throw CoreError.staleContext }
            var seen = Set(playlists[index].trackIDs)
            playlists[index].trackIDs += trackIDs.filter { seen.insert($0).inserted }
        } else {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw CoreError.invalidWorkspace("Enter a playlist name.") }
            var seen = Set<String>()
            playlists.append(.init(id: UUID(), name: name, trackIDs: trackIDs.filter { seen.insert($0).inserted }))
        }
    }

    package mutating func addFolder(named name: String, parentFolderID: UUID? = nil) throws -> UUID {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw CoreError.invalidWorkspace("Enter a playlist folder name.") }
        try checkParent(parentFolderID)
        let folder = CollectionPlaylistFolder(id: UUID(), name: name, parentFolderID: parentFolderID)
        storedFolders = folders + [folder]
        return folder.id
    }

    /// Changes placement while retaining the current membership and track order.
    package mutating func movePlaylist(id: UUID, from expectedParentID: UUID?, to parentFolderID: UUID?) throws {
        guard let index = playlists.firstIndex(where: { $0.id == id }),
            playlists[index].parentFolderID == expectedParentID
        else { throw CoreError.staleContext }
        try checkParent(parentFolderID)
        playlists[index].parentFolderID = parentFolderID
    }

    /// Applies the exact reviewed membership and placement to an existing playlist.
    package mutating func applyReviewedPlaylist(
        _ reviewed: CollectionPlaylist, trackIDs: [String], parentFolderID: UUID?
    ) throws {
        guard let index = playlists.firstIndex(where: { $0.id == reviewed.id }), playlists[index] == reviewed else {
            throw CoreError.staleContext
        }
        try checkParent(parentFolderID)
        guard trackIDs.allSatisfy({ !$0.isEmpty }) else {
            throw CoreError.invalidWorkspace("Use valid playlist tracks.")
        }
        playlists[index].trackIDs = trackIDs
        playlists[index].parentFolderID = parentFolderID
    }

    func playlistGroups(checkCancellation: () throws -> Void) throws -> [CollectionGroup] {
        let foldersByID = Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0) })
        return try playlists.map { playlist in
            try checkCancellation()
            let id = playlist.id.uuidString
            guard playlist.parentFolderID != nil else {
                return .init(id: id, name: playlist.name, isAppPlaylist: true)
            }
            let path = try Self.folderPath(to: playlist.parentFolderID, in: foldersByID, check: checkCancellation)
            return .init(id: id, name: (path + [playlist.name]).joined(separator: " / "), isAppPlaylist: true)
        }
    }

    package func folderPaths(checkWorkAllowed: () throws -> Void) throws -> [UUID: [String]] {
        let byID = Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0) })
        return try byID.mapValues { folder in
            try Self.folderPath(to: folder.id, in: byID, check: checkWorkAllowed)
        }
    }

    private static func folderPath(
        to folderID: UUID?, in folders: [UUID: CollectionPlaylistFolder], check: () throws -> Void
    ) throws -> [String] {
        var parents: [String] = []
        var parent = folderID
        while let folder = parent.flatMap({ folders[$0] }) {
            try check()
            parents.append(folder.name)
            parent = folder.parentFolderID
        }
        return parents.reversed()
    }

    public static func load(from url: URL) throws -> Self {
        guard FileManager.default.fileExists(atPath: url.path) else { return .init() }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
    public func save(to url: URL) throws { try JSONEncoder().encode(self).write(to: url, options: .atomic) }

    private func checkParent(_ parent: UUID?) throws {
        if let parent, !folders.contains(where: { $0.id == parent }) {
            throw CoreError.invalidWorkspace("Select an existing playlist folder.")
        }
    }

    private func validateHierarchy() throws {
        let error = CoreError.invalidWorkspace("Invalid saved collection playlists.")
        let folders = self.folders
        let ids = playlists.map(\.id) + folders.map(\.id)
        guard Set(ids).count == ids.count,
            playlists.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
            folders.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { throw error }

        let foldersByID = Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0) })
        for playlist in playlists {
            if let parent = playlist.parentFolderID, foldersByID[parent] == nil { throw error }
        }
        var validated = Set<UUID>()
        for folder in folders {
            var path = Set<UUID>()
            var cursor: UUID? = folder.id
            while let id = cursor, !validated.contains(id) {
                guard path.insert(id).inserted, let next = foldersByID[id] else { throw error }
                cursor = next.parentFolderID
            }
            validated.formUnion(path)
        }
    }
}

public enum CollectionCategory: String, CaseIterable, Sendable {
    case songs = "Songs"
    case playlists = "Playlists"
    case artists = "Artists"
    case albums = "Albums"
    case genre = "Genre"
    public func value(for track: Track) -> String {
        switch self {
        case .artists: return track.artist
        case .albums: return track.album ?? ""
        case .genre: return track.genre ?? ""
        default: return ""
        }
    }
}
