import Foundation
import Observation
import TDJCore

/**
 * Publishes the new selection to browser controls and to the rows whose highlights change.
 */
@MainActor final class LibraryTrackSelection: Observable {
    private let observation = ObservationRegistrar()
    private var selectedID: String?
    private var displayedSelectionID: String?
    private(set) var revision: UInt64 = 0

    var id: String? {
        get {
            observation.access(self, keyPath: \.id)
            return selectedID
        }
        set {
            setSelection(newValue)
            restoreDisplay()
        }
    }

    var displayedID: String? {
        observation.access(self, keyPath: \.displayedID)
        return displayedSelectionID
    }

    /**
     * Clears the load target while the closed browser clips its previous selection.
     */
    func dismissKeepingDisplay() { setSelection(nil) }

    func restoreDisplay() {
        guard displayedSelectionID != selectedID else { return }
        let previous = displayedSelectionID.map { id in \LibraryTrackSelection.[id] }
        let next = selectedID.map { id in \LibraryTrackSelection.[id] }
        if let previous { observation.willSet(self, keyPath: previous) }
        if let next { observation.willSet(self, keyPath: next) }
        observation.withMutation(of: self, keyPath: \.displayedID) { displayedSelectionID = selectedID }
        if let next { observation.didSet(self, keyPath: next) }
        if let previous { observation.didSet(self, keyPath: previous) }
    }

    private func setSelection(_ id: String?) {
        guard selectedID != id else { return }
        observation.withMutation(of: self, keyPath: \.id) {
            selectedID = id
            revision &+= 1
        }
    }

    subscript(_ trackID: String) -> Bool {
        observation.access(self, keyPath: \LibraryTrackSelection.[trackID])
        return displayedSelectionID == trackID
    }
}

/// Browser panes slide like the original: choosing a playlist, artist, album or genre slides its
/// songs in from the right; a rightward swipe tracks the finger 1:1 and returns on release.
struct BrowserPaneStack: Equatable {
    private(set) var category: CollectionCategory = .songs
    private(set) var group: String?
    /// Horizontal offset of the top pane in points while a back swipe is held.
    private(set) var dragOffset: Double = 0
    static let flickVelocity = 600.0

    /// Category root is pane 0; an opened group is pane 1.
    var depth: Int { group == nil ? 0 : 1 }

    mutating func select(_ category: CollectionCategory) {
        self.category = category
        group = nil
        dragOffset = 0
    }
    mutating func open(group id: String) {
        guard category != .songs else { return }
        group = id
        dragOffset = 0
    }
    func keepsPlaylistOnLibraryReopen(showingSuggestions: Bool) -> Bool {
        !showingSuggestions && category == .playlists && group != nil
    }

    mutating func back() {
        group = nil
        dragOffset = 0
    }

    mutating func dragChanged(translation: Double) {
        guard depth > 0, translation.isFinite else {
            dragOffset = 0
            return
        }
        dragOffset = max(0, translation)
    }
    /// Returns true when the swipe went back a pane.
    @discardableResult mutating func dragEnded(translation: Double, velocity: Double, width: Double) -> Bool {
        defer { dragOffset = 0 }
        guard depth > 0, translation.isFinite, velocity.isFinite else { return false }
        let returns = translation >= max(1, width) / 3 || (translation > 12 && velocity >= Self.flickVelocity)
        if returns { group = nil }
        return returns
    }
}
