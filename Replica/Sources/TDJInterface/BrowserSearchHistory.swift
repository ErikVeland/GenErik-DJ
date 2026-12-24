import Foundation
import SwiftUI
import TDJCore

/// Recent committed queries stay on this device and do not participate in library projection.
enum BrowserSearchHistory {
    static let key = "browser.recentSearches"
    static let limit = 12

    static func inserting(_ query: String, into history: [String]) -> [String] {
        let term = String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(256))
        guard !term.isEmpty else { return history }
        return Array(([term] + history.filter {
            $0.compare(term, options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame
        }).prefix(limit))
    }

    static func decode(_ data: Data) -> [String] {
        (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }

    static func record(_ query: String, defaults: UserDefaults = .standard) {
        let old = decode(defaults.data(forKey: key) ?? Data())
        let recent = inserting(query, into: old)
        guard recent != old, let data = try? JSONEncoder().encode(recent) else { return }
        defaults.set(data, forKey: key)
    }
}

struct BrowserSearchHistoryMenu: View {
    @AppStorage(BrowserSearchHistory.key) private var data = Data()
    let reuse: (String) -> Void

    var body: some View {
        Menu {
            let recent = BrowserSearchHistory.decode(data)
            if recent.isEmpty {
                Text("No recent searches")
            } else {
                ForEach(recent, id: \.self) { term in
                    Button(term, systemImage: "clock") { reuse(term) }
                }
                Divider()
                Button(role: .destructive) { data = Data() } label: {
                    Label("Clear search history", systemImage: "trash")
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "clock.arrow.circlepath")
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }.frame(width: 44, height: 44).foregroundStyle(PerformancePalette.secondaryText)
        }.accessibilityLabel("Recent searches")
    }
}

struct BrowserSortMenuItems: View {
    let selected: CollectionSort?
    let showsPlaylistOrder: Bool
    let select: (CollectionSort?) -> Void

    var body: some View {
        if showsPlaylistOrder {
            Button { select(nil) } label: {
                Label(selected == nil ? "Playlist order ✓" : "Playlist order", systemImage: "music.note.list")
            }
        }
        ForEach(CollectionSort.allCases, id: \.self) { item in
            Button { select(item) } label: {
                Label(selected == item ? item.rawValue + " ✓" : item.rawValue, systemImage: item.symbolName)
            }.accessibilityAddTraits(selected == item ? .isSelected : [])
        }
    }
}
