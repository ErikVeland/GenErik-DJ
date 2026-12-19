import Foundation
import TDJCore
import Testing

@testable import TDJInterface

private func browserRequest(
    revision: Int = 1, version: UUID, catalogueVersion: UInt64 = 0, query: String = "", sort: CollectionSort? = .title,
    category: CollectionCategory = .songs, group: String? = nil, suggestionIDs: [String]? = nil
) -> LibraryBrowserRequest {
    .init(
        revision: revision, version: version, catalogueVersion: catalogueVersion, query: query, sort: sort,
        category: category, group: group,
        suggestionIDs: suggestionIDs)
}

@Test func backgroundLibraryAndCatalogueRefreshesKeepTheBrowserScrollPosition() {
    let version = UUID()
    let previous = browserRequest(version: version)
    let analysis = browserRequest(revision: 2, version: version)
    let catalogue = browserRequest(version: version, catalogueVersion: 1)
    #expect(analysis != previous)
    #expect(catalogue != previous)
    #expect(!analysis.resetsScroll(comparedTo: previous))
    #expect(!catalogue.resetsScroll(comparedTo: previous))
}

@Test func newBrowserContextsResetScrollAfterTheirResultsArrive() {
    let version = UUID()
    let previous = browserRequest(version: version)
    let changes = [
        browserRequest(version: version, query: "House"), browserRequest(version: version, sort: .bpm),
        browserRequest(version: version, category: .artists), browserRequest(version: version, group: "music:chosen"),
        browserRequest(version: version, suggestionIDs: ["b", "a"]),
    ]
    #expect(previous.resetsScroll(comparedTo: nil))
    #expect(!previous.resetsScroll(comparedTo: previous))
    for changed in changes { #expect(changed.resetsScroll(comparedTo: previous)) }
    let ranked = browserRequest(version: version, suggestionIDs: ["a", "b"])
    #expect(ranked.resetsScroll(comparedTo: changes.last))
}

@Test func libraryHeaderSwipeKeepsListAndKeyboardIndependent() {
    #expect(LibraryHeaderSwipeAction.resolve(horizontal: 60, vertical: 40, searchFocused: false) == .none)
    #expect(LibraryHeaderSwipeAction.resolve(horizontal: 0, vertical: -60, searchFocused: false) == .none)
    #expect(LibraryHeaderSwipeAction.resolve(horizontal: 0, vertical: 60, searchFocused: true) == .dismissKeyboard)
    #expect(LibraryHeaderSwipeAction.resolve(horizontal: 0, vertical: 60, searchFocused: false) == .closeLibrary)
}

@Test func librarySearchReusesOnlyMatchingUnscopedRows() {
    let version = UUID()
    let initial = browserRequest(version: version)
    var search = browserRequest(version: version, query: "House", sort: .artist)
    search.reversed = true
    #expect(search.canFilterAllEntries(from: initial))
    #expect(!search.canFilterAllEntries(from: nil))
    var hints = initial
    hints.hintsVersion += 1
    for changed in [
        hints, browserRequest(revision: 2, version: version), browserRequest(version: UUID()),
        browserRequest(version: version, catalogueVersion: 2), browserRequest(version: version, category: .artists),
        browserRequest(version: version, group: "chosen"), browserRequest(version: version, suggestionIDs: ["a"])
    ] {
        #expect(!search.canFilterAllEntries(from: changed))
        #expect(!changed.canFilterAllEntries(from: search))
    }
}


@Test func playlistPositionRemembersRealRowsIndependently() {
    var history = PlaylistScrollHistory()
    history.remember("track-7", in: "warm-up")
    history.remember("track-2", in: "peak")
    #expect(history.restore("warm-up", exists: ["track-8", "track-7"].contains) == "track-7")
    #expect(history.restore("peak", exists: ["track-2"].contains) == "track-2")
    #expect(history.restore("warm-up", exists: ["track-8"].contains) == nil)
    #expect(history.restore("new", exists: { _ in true }) == nil)
}


@Test func libraryShortcutKeepsAnOpenPlaylistButDoesNotInterceptSuggestions() {
    var panes = BrowserPaneStack()
    #expect(!panes.keepsPlaylistOnLibraryReopen(showingSuggestions: false))
    panes.select(.playlists)
    panes.open(group: "music:crate")
    #expect(panes.keepsPlaylistOnLibraryReopen(showingSuggestions: false))
    #expect(!panes.keepsPlaylistOnLibraryReopen(showingSuggestions: true))
    panes.back()
    #expect(!panes.keepsPlaylistOnLibraryReopen(showingSuggestions: false))
}
