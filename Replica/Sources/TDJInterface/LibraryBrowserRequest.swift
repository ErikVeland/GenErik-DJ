import Foundation
import TDJCore

struct LibraryBrowserRequest: Hashable {
    let revision: Int
    let version: UUID
    let catalogueVersion: UInt64
    let query: String
    let sort: CollectionSort?
    var reversed: Bool = false
    let category: CollectionCategory
    let group: String?
    let suggestionIDs: [String]?
    var hintsVersion: UInt64 = 0

    func canFilterAllEntries(from previous: Self?) -> Bool {
        guard let previous, group == nil, suggestionIDs == nil else { return false }
        return previous.group == nil && previous.suggestionIDs == nil && category == previous.category
            && revision == previous.revision && version == previous.version
            && catalogueVersion == previous.catalogueVersion && hintsVersion == previous.hintsVersion
    }

    var playlistScrollID: String? {
        guard category == .playlists, suggestionIDs == nil,
            query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return group
    }

    func resetsScroll(comparedTo previous: Self?) -> Bool {
        guard let previous else { return true }
        return query != previous.query || sort != previous.sort || reversed != previous.reversed || category != previous.category
            || group != previous.group || suggestionIDs != previous.suggestionIDs
    }
}

enum LibraryHeaderSwipeAction: Equatable {
    case none, dismissKeyboard, closeLibrary

    static func resolve(horizontal: Double, vertical: Double, searchFocused: Bool) -> Self {
        guard vertical > 36, vertical > abs(horizontal) else { return .none }
        return searchFocused ? .dismissKeyboard : .closeLibrary
    }
}


/// Keep the visible row per playlist for this app session, including across browser layouts.
struct PlaylistScrollHistory {
    private var rows: [String: String] = [:]

    mutating func remember(_ row: String, in playlist: String) {
        rows[playlist] = row
    }

    func restore(_ playlist: String, exists: (String) -> Bool) -> String? {
        guard let row = rows[playlist], exists(row) else { return nil }
        return row
    }
}
