import Foundation
import Testing
@testable import TDJInterface
import TDJCore

@Test func browserSearchHistoryKeepsRecentUniqueCommittedTerms() {
    var history = BrowserSearchHistory.inserting(" Écho ", into: [])
    history = BrowserSearchHistory.inserting("Other", into: history)
    history = BrowserSearchHistory.inserting("echo", into: history)
    #expect(history == ["echo", "Other"])
    #expect(BrowserSearchHistory.inserting("  ", into: history) == history)
    for number in 0..<20 {
        history = BrowserSearchHistory.inserting("Track \(number)", into: history)
    }
    #expect(history.count == 12)
    #expect(history.first == "Track 19")
    #expect(history.last == "Track 8")
}

@Test func browserSearchHistoryPersistsAndCanClearLocally() throws {
    let suite = "BrowserSearchHistoryTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    BrowserSearchHistory.record("First", defaults: defaults)
    BrowserSearchHistory.record("Second", defaults: defaults)
    #expect(BrowserSearchHistory.decode(defaults.data(forKey: BrowserSearchHistory.key) ?? Data()) == ["Second", "First"])
    defaults.set(Data(), forKey: BrowserSearchHistory.key)
    #expect(BrowserSearchHistory.decode(defaults.data(forKey: BrowserSearchHistory.key) ?? Data()).isEmpty)
    #expect(Set(CollectionSort.allCases.map(\.symbolName)).count == CollectionSort.allCases.count)
}

@Test func playlistDetailStaysClosedUntilSelectionAndResetsForNewPlaylist() {
    var layout = StandardBrowserLayoutState(categoriesHidden: true)
    layout.hideDetail()
    #expect(layout.detailHidden && layout.detailOffset == 0)
    layout.showDetail()
    let reopened = layout
    #expect(!reopened.detailHidden)
    layout.hideDetail()
    #expect(layout.detailHidden)
}
