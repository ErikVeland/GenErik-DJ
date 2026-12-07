import Foundation

public enum CollectionSort: String, CaseIterable, Sendable {
    case title = "Title"
    case artist = "Artist"
    case album = "Album"
    case key = "Key"
    case bpm = "BPM"
    case dateAdded = "Date Added"
}
public enum CollectionBrowser {
    public static func tracks(_ tracks: [Track], search: String, sort: CollectionSort?) -> [Track] {
        Self.tracks(tracks, search: search, sort: sort, checkCancellation: {})
    }

    static func tracks(
        _ tracks: [Track], search: String, sort: CollectionSort?, checkCancellation: () throws -> Void
    ) rethrows -> [Track] {
        try checkCancellation()
        let words = search.split(whereSeparator: \.isWhitespace).map(String.init)
        if words.isEmpty, sort == nil { return tracks }
        let filtered = try tracks.indices.filter { index in
            if index.isMultiple(of: 256) { try checkCancellation() }
            if words.isEmpty { return true }
            let track = tracks[index]
            let fields = [track.title, track.artist, track.album ?? "", track.genre ?? ""]
            return words.allSatisfy { word in fields.contains { $0.localizedStandardContains(word) } }
        }
        guard let sort else { return try materialize(filtered, checkCancellation: checkCancellation) }
        var comparisons = 0
        let ordered = try filtered.sorted { a, b in
            if comparisons.isMultiple(of: 256) { try checkCancellation() }
            comparisons += 1
            let first = tracks[a]
            let second = tracks[b]
            switch sort {
            case .title, .artist, .album:
                let left = sort == .title ? first.title : sort == .artist ? first.artist : (first.album ?? "")
                let right = sort == .title ? second.title : sort == .artist ? second.artist : (second.album ?? "")
                let order = left.localizedStandardCompare(right)
                if order != .orderedSame { return order == .orderedAscending }
            case .dateAdded:
                let left = first.dateAdded ?? .distantPast
                let right = second.dateAdded ?? .distantPast
                if left != right { return left > right }
            case .key:
                let left = first.key?.name
                let right = second.key?.name
                if left != right {
                    guard let left else { return false }
                    guard let right else { return true }
                    return left.localizedStandardCompare(right) == .orderedAscending
                }
            case .bpm:
                let left = first.bpm ?? .infinity
                let right = second.bpm ?? .infinity
                if left != right { return left < right }
            }
            return a < b
        }
        return try materialize(ordered, checkCancellation: checkCancellation)

        func materialize(_ indices: [Int], checkCancellation: () throws -> Void) rethrows -> [Track] {
            try indices.enumerated().map { offset, index in
                if offset.isMultiple(of: 256) { try checkCancellation() }
                return tracks[index]
            }
        }
    }
}
