import Foundation

public struct MusicLibrarySource: Codable, Hashable, Sendable, Identifiable {
    public enum Platform: String, Codable, Sendable { case macMusic, iosMusic }
    public let platform: Platform
    public let persistentID: String
    public var id: String { "\(platform.rawValue):\(persistentID)" }
    public init(platform: Platform, persistentID: String) {
        self.platform = platform
        self.persistentID = persistentID
    }
}

public struct MusicLibraryItem: Codable, Sendable, Identifiable, Equatable {
    public enum Availability: String, Codable, Sendable {
        case available, notDownloaded, protected, unavailable
        public var message: String {
            switch self {
            case .available: return "Available on this device"
            case .notDownloaded: return "Download this song in Music to load it on a deck."
            case .protected: return "Protected audio cannot be used for mixing."
            case .unavailable: return "Local audio is unavailable. Refresh after syncing in Music."
            }
        }
    }
    public let source: MusicLibrarySource
    public var id: String { source.id }
    public let title: String
    public let artist: String
    public let album: String
    public let genre: String?
    public let dateAdded: Date?
    public let duration: Double
    public let assetURL: URL?
    public let availability: Availability
    public var isOnDevice: Bool {
        guard availability == .available, let assetURL else { return false }
        switch source.platform {
        case .macMusic: return assetURL.isFileURL
        case .iosMusic: return assetURL.isFileURL || assetURL.scheme?.lowercased() == "ipod-library"
        }
    }
    public init(
        source: MusicLibrarySource, title: String, artist: String, album: String = "", genre: String? = nil,
        duration: Double = 0, dateAdded: Date? = nil, assetURL: URL?, availability: Availability
    ) {
        self.source = source
        self.title = title
        self.artist = artist
        self.album = album
        self.genre = genre
        self.duration = duration
        self.dateAdded = dateAdded
        self.assetURL = assetURL
        self.availability = availability
    }
}

public struct MusicLibraryPlaylist: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let name: String
    public let itemIDs: [String]
    public init(id: String, name: String, itemIDs: [String]) {
        self.id = id
        self.name = name
        self.itemIDs = itemIDs
    }
}

public struct MusicLibraryCatalog: Codable, Sendable, Equatable {
    private enum CodingKeys: String, CodingKey { case items, playlists, deviceAdditions }
    public let items: [MusicLibraryItem]
    public let playlists: [MusicLibraryPlaylist]
    public let onDeviceItemCount: Int
    private let sourcePositions: [MusicLibrarySource: Int]
    package private(set) var deviceAdditions: [String: Date] = [:]
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            items: values.decode([MusicLibraryItem].self, forKey: .items),
            playlists: values.decode([MusicLibraryPlaylist].self, forKey: .playlists))
        deviceAdditions = try values.decodeIfPresent([String: Date].self, forKey: .deviceAdditions) ?? [:]
    }
    public init(items: [MusicLibraryItem], playlists: [MusicLibraryPlaylist]) {
        self.items = items
        var count = 0
        var localItemIDs = Set<String>()
        var positions = [MusicLibrarySource: Int](minimumCapacity: items.count)
        for (index, item) in items.enumerated() {
            if positions[item.source] == nil { positions[item.source] = index }
            if item.isOnDevice {
                count += 1
                localItemIDs.insert(item.id)
            }
        }
        onDeviceItemCount = count
        sourcePositions = positions
        self.playlists = playlists.compactMap { playlist in
            let localIDs = playlist.itemIDs.filter(localItemIDs.contains)
            guard !localIDs.isEmpty else { return nil }
            return MusicLibraryPlaylist(id: playlist.id, name: playlist.name, itemIDs: localIDs)
        }
    }

    package func firstItem(matching sources: [MusicLibrarySource]) -> MusicLibraryItem? {
        sources.lazy.compactMap { sourcePositions[$0] }.min().map { items[$0] }
    }

    func containsDownload(_ source: MusicLibrarySource) -> Bool {
        guard let position = sourcePositions[source] else { return false }
        return items[position].isOnDevice
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.items == rhs.items && lhs.playlists == rhs.playlists && lhs.deviceAdditions == rhs.deviceAdditions
    }

    public func songs(playlistID: String? = nil, search: String = "") -> [MusicLibraryItem] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidates: [MusicLibraryItem]
        if query.isEmpty, let playlistID {
            let lookup = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var seen: Set<String> = []
            candidates =
                playlists.first { $0.id == playlistID }?.itemIDs.compactMap { id in
                    seen.insert(id).inserted ? lookup[id] : nil
                } ?? []
        } else {
            candidates = items
        }
        return candidates.filter {
            $0.isOnDevice
                && (query.isEmpty || $0.title.localizedStandardContains(query)
                    || $0.artist.localizedStandardContains(query) || $0.album.localizedStandardContains(query))
        }
    }

    package func trackingDeviceAdditions(previous: Self, now: Date) -> Self {
        let previousLocal = Set(previous.items.lazy.filter(\.isOnDevice).map(\.id))
        let cutoff = now.addingTimeInterval(-BrowserRecommendations.newDownloadWindow)
        var updated = self
        updated.deviceAdditions = [:]
        for item in items where item.isOnDevice {
            if !previousLocal.contains(item.id) {
                updated.deviceAdditions[item.id] = now
            } else if let added = previous.deviceAdditions[item.id], added > cutoff {
                updated.deviceAdditions[item.id] = added
            }
        }
        return updated
    }
}

public struct MusicLibraryImportMetadata: Sendable {
    public let source: MusicLibrarySource
    public let title: String
    public let artist: String
    public let album: String
    public let genre: String?
    public let dateAdded: Date?
    public let artwork: Data?
    public init(item: MusicLibraryItem, artwork: Data? = nil) {
        source = item.source
        title = item.title
        artist = item.artist
        album = item.album
        genre = item.genre
        dateAdded = item.dateAdded
        self.artwork = artwork
    }
}

public enum MusicLibraryError: Error, LocalizedError, Equatable {
    case permissionDenied, restricted, unavailable, protected, missingAudio
    case decoding(String)
    public var errorDescription: String? {
        switch self {
        case .permissionDenied: return "Allow GenErik DJ to access your music library in Settings, then refresh."
        case .restricted: return "Music library access is restricted on this device."
        case .unavailable:
            return "The music library is unavailable. Open Music and check your local library, then refresh."
        case .protected: return "This song has protected audio and cannot be used for mixing."
        case .missingAudio:
            return "This song has no accessible local audio. Download or sync it in Music, then refresh."
        case .decoding(let message): return "Cannot prepare this library song: \(message)"
        }
    }
}
