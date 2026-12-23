import Foundation

public struct LibraryPlaylistOccurrence: Sendable, Identifiable {
    public let id: String
    public let membershipID: String
}
public enum LibraryPlaylistOccurrences {
    private static let rowIDPrefix = "playlist:"

    public static func isRowID(_ id: String) -> Bool {
        id.hasPrefix(rowIDPrefix)
    }

    public static func build(
        playlistID: String, itemIDs: [String],
        checkCancellation: @Sendable () throws -> Void = { try Task.checkCancellation() }
    ) throws -> [LibraryPlaylistOccurrence] {
        try checkCancellation()
        var counts: [String: Int] = [:]
        var result: [LibraryPlaylistOccurrence] = []
        result.reserveCapacity(itemIDs.count)
        for (index, id) in itemIDs.enumerated() {
            if index & 255 == 0 { try checkCancellation() }
            let ordinal = counts[id, default: 0]
            counts[id] = ordinal + 1
            result.append(.init(id: rowID(playlistID: playlistID, itemID: id, ordinal: ordinal), membershipID: id))
        }
        try checkCancellation()
        return result
    }

    static func rowID(playlistID: String, itemID: String, ordinal: Int) -> String {
        "\(rowIDPrefix)\(playlistID.utf8.count):\(playlistID):\(itemID.utf8.count):\(itemID):\(ordinal)"
    }
}
