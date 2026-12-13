import Foundation

package enum TraktorProPlaylistReadError: LocalizedError, Equatable {
    case invalidStructure
    case ambiguousIdentity

    package var errorDescription: String? {
        switch self {
        case .invalidStructure: "Use a Traktor Pro capture with a complete playlist tree."
        case .ambiguousIdentity: "Resolve duplicate playlist identifiers in the Traktor Pro collection."
        }
    }
}

/// Preserves playlist identity, its observed folder path and the order of all member positions.
package struct TraktorProPlaylist: Sendable {
    package struct Member: Sendable {
        package let kind: String?
        package let trackID: String?
    }

    package let nativeID: String
    package let name: String
    package let folderPath: [String]
    package let members: [Member]?

    static func read(
        _ section: TraktorNMLElement, tracks: [TraktorProNMLDocument.Record], checkWorkAllowed: () throws -> Void
    ) throws -> [Self] {
        guard section.children.count == 1, let root = section.children.first, root.attributes["TYPE"] == "FOLDER",
            root.attributes["NAME"] == "$ROOT"
        else { throw TraktorProPlaylistReadError.invalidStructure }

        var tracksByKey: [Data: String] = [:]
        var seenKeys = Set<Data>()
        for record in tracks {
            try checkWorkAllowed()
            let key = record.playlistKey
            tracksByKey[key] = seenKeys.insert(key).inserted ? record.nativeID : nil
        }
        var playlists: [Self] = []
        var seenIDs = Set<String>()
        func collect(_ node: TraktorNMLElement, folderPath: [String]) throws {
            try checkWorkAllowed()
            guard node.name == "NODE", let name = node.attributes["NAME"], !name.isEmpty else {
                throw TraktorProPlaylistReadError.invalidStructure
            }
            switch node.attributes["TYPE"] {
            case "FOLDER":
                for child in try folderChildren(node) { try collect(child, folderPath: folderPath + [name]) }
            case "PLAYLIST":
                guard node.children.count == 1, let playlist = node.children.first, playlist.name == "PLAYLIST" else {
                    throw TraktorProPlaylistReadError.invalidStructure
                }
                guard playlist.attributes["TYPE"] == "LIST" else { return }
                guard let id = playlist.attributes["UUID"]?.lowercased(), id.utf8.count == 32,
                    id.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
                    id.utf8.contains(where: { $0 != 48 })
                else { throw TraktorProPlaylistReadError.invalidStructure }
                guard seenIDs.insert(id).inserted else { throw TraktorProPlaylistReadError.ambiguousIdentity }
                let members = try readMembers(playlist, tracksByKey: tracksByKey, checkWorkAllowed: checkWorkAllowed)
                playlists.append(.init(nativeID: id, name: name, folderPath: folderPath, members: members))
            default:
                break
            }
        }

        for node in try folderChildren(root) { try collect(node, folderPath: []) }
        return playlists
    }

    private static func folderChildren(_ folder: TraktorNMLElement) throws -> [TraktorNMLElement] {
        guard folder.name == "NODE", folder.children.count == 1, let nodes = folder.children.first,
            nodes.name == "SUBNODES", nodes.attributes["COUNT"].flatMap(Int.init) == nodes.children.count
        else { throw TraktorProPlaylistReadError.invalidStructure }
        return nodes.children
    }

    private static func readMembers(
        _ playlist: TraktorNMLElement, tracksByKey: [Data: String], checkWorkAllowed: () throws -> Void
    ) throws -> [Member]? {
        guard playlist.attributes["ENTRIES"].flatMap(Int.init) == playlist.children.count else { return nil }
        return try playlist.children.map { entry in
            try checkWorkAllowed()
            guard entry.name == "ENTRY", entry.children.count == 1,
                let key = entry.children.first, key.name == "PRIMARYKEY"
            else { return .init(kind: nil, trackID: nil) }
            let kind = key.attributes["TYPE"]
            let trackID = kind == "TRACK" ? key.attributes["KEY"].flatMap { tracksByKey[Data($0.utf8)] } : nil
            return .init(kind: kind, trackID: trackID)
        }
    }
}
