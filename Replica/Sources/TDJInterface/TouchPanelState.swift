import Foundation

enum TouchPanelEdge {
    case bottom, leading, trailing
    var horizontal: Bool { self != .bottom }
    func translation(horizontal: Double, vertical: Double) -> Double {
        switch self {
        case .bottom: -vertical
        case .leading: horizontal
        case .trailing: -horizontal
        }
    }
}

struct TouchPanelState {
    let minimumExtent: Double
    private(set) var extent: Double
    private(set) var rememberedExtent: Double
    private(set) var dragOrigin: Double?
    private var memoryAtDragStart = 0.0
    private var translation = 0.0
    var isDragging: Bool { dragOrigin != nil }
    func isAtStop(maximumExtent: Double) -> Bool {
        maximumExtent > 0 && (extent == 0 || extent == maximumExtent)
    }

    init(minimumExtent: Double, initialExtent: Double) {
        let minimum = minimumExtent.isFinite ? max(1, minimumExtent) : 1
        let initial = initialExtent.isFinite ? max(0, initialExtent) : 0
        self.minimumExtent = minimum
        extent = initial
        rememberedExtent = initial >= minimum ? initial : 0
    }

    mutating func beginDrag() {
        guard dragOrigin == nil else { return }
        dragOrigin = extent
        memoryAtDragStart = rememberedExtent
        translation = 0
    }

    mutating func updateDrag(translation: Double, maximumExtent: Double, layoutOffset: Double = 0) {
        guard let origin = dragOrigin, translation.isFinite, maximumExtent.isFinite, layoutOffset.isFinite else {
            return
        }
        self.translation = translation
        extent = min(max(0, maximumExtent), max(0, origin + translation + layoutOffset))
    }

    @discardableResult
    mutating func endDrag(velocity: Double, maximumExtent: Double) -> Bool {
        guard let origin = dragOrigin else { return false }
        guard velocity.isFinite, maximumExtent.isFinite else {
            cancelDrag()
            return false
        }
        let maximum = max(0, maximumExtent)
        if translation >= 12 && velocity >= 600 && extent < maximum {
            extent = min(maximum, max(minimumExtent, rememberedExtent > 0 ? rememberedExtent : maximum))
        } else if translation <= -12 && velocity <= -600 {
            extent = 0
        } else {
            let minimum = min(minimumExtent, maximum)
            extent = extent < minimum / 2 ? 0 : min(maximum, max(minimum, extent))
        }
        if extent > 0 { rememberedExtent = extent }
        dragOrigin = nil
        return extent != origin && isAtStop(maximumExtent: maximum)
    }

    mutating func cancelDrag() {
        guard let origin = dragOrigin else { return }
        extent = origin
        rememberedExtent = memoryAtDragStart
        dragOrigin = nil
    }

    mutating func setPresented(_ presented: Bool, maximumExtent: Double) {
        guard maximumExtent.isFinite else { return }
        cancelDrag()
        let maximum = max(0, maximumExtent)
        if presented {
            if extent > 0 {
                extent = min(maximum, max(minimumExtent, extent))
            } else {
                extent = min(maximum, max(minimumExtent, rememberedExtent > 0 ? rememberedExtent : maximum))
            }
        } else {
            if extent >= min(minimumExtent, maximum), extent > 0 { rememberedExtent = extent }
            extent = 0
        }
    }

    mutating func expand(maximumExtent: Double) {
        guard maximumExtent.isFinite else { return }
        cancelDrag()
        extent = max(0, maximumExtent)
        if extent > 0 { rememberedExtent = extent }
    }
}

enum LibraryWorkspaceShortcut: String, CaseIterable {
    case performance = "Performance"
    case browse = "Browse"
    case expand = "Expand"
}

struct LibraryPanelState {
    enum Orientation { case portrait, landscape }
    private var portrait = TouchPanelState(minimumExtent: 132, initialExtent: 0)
    private var landscape = TouchPanelState(minimumExtent: 132, initialExtent: 0)
    private(set) var orientation = Orientation.landscape
    private(set) var maximumExtent = 0.0
    private var handleExtent = 44.0
    private var panel: TouchPanelState {
        get { orientation == .portrait ? portrait : landscape }
        set { if orientation == .portrait { portrait = newValue } else { landscape = newValue } }
    }
    var extent: Double { panel.extent }
    var isAtStop: Bool { panel.isAtStop(maximumExtent: maximumExtent) }
    var isAtClosedStop: Bool { !isDragging && extent == 0 }
    var contentHeight: Double { max(extent, panel.dragOrigin ?? extent) }
    // Keep the song list at its last open height while the outer panel clips it.
    var tabletContentHeight: Double {
        guard extent == 0 || panel.dragOrigin == 0 else { return contentHeight }
        return max(contentHeight, min(maximumExtent, panel.rememberedExtent))
    }
    var isDragging: Bool { panel.isDragging }
    var acceptsContentInput: Bool { extent > 0 && extent >= min(panel.minimumExtent, maximumExtent) }
    private var initialExtent: Double {
        max(0, maximumExtent - 2 * AdaptivePerformanceLayout.minimumCompactDeckHeight - handleExtent)
    }
    private var browseExtent: Double {
        min(initialExtent, max(panel.minimumExtent, maximumExtent / 2))
    }
    var selectedShortcut: LibraryWorkspaceShortcut? {
        if extent == 0 { return .performance }
        if abs(extent - maximumExtent) < 0.5 { return .expand }
        if abs(extent - browseExtent) < 0.5 { return .browse }
        return nil
    }

    mutating func apply(_ shortcut: LibraryWorkspaceShortcut) {
        switch shortcut {
        case .performance: setPresented(false)
        case .browse: panel.expand(maximumExtent: browseExtent)
        case .expand: present(fullyExpanded: true)
        }
    }

    mutating func updateViewport(width: Double, height: Double, presented: Bool, handleExtent: Double = 44) {
        self.handleExtent = handleExtent
        let dragging = isDragging
        let expanded = !dragging && selectedShortcut == .expand
        panel.cancelDrag()
        let visible = dragging ? extent > 0 : presented
        orientation = width < height ? .portrait : .landscape
        maximumExtent = AdaptivePerformanceLayout.maximumLibraryExtent(available: height, handleExtent: handleExtent)
        // Keep the expanded stop when the keyboard takes space and returns it.
        if visible && expanded { present(fullyExpanded: true) } else { setPresented(visible) }
    }

    mutating func setPresented(_ presented: Bool) {
        let limit = presented && panel.rememberedExtent == 0 ? initialExtent : maximumExtent
        panel.setPresented(presented, maximumExtent: limit)
    }

    mutating func present(fullyExpanded: Bool) {
        if fullyExpanded { panel.expand(maximumExtent: maximumExtent) } else { setPresented(true) }
    }

    mutating func makeRoom(by points: Double) {
        guard points.isFinite, points > 0, extent > 0 else { return }
        panel.expand(maximumExtent: max(min(132, maximumExtent), extent - points))
    }

    mutating func adjust(by delta: Double) {
        guard delta.isFinite else { return }
        if extent == 0, delta > 0 {
            setPresented(true)
        } else if extent <= min(132, maximumExtent), delta < 0 {
            setPresented(false)
        } else {
            beginDrag()
            updateDrag(translation: delta)
            endDrag(velocity: 0)
        }
    }

    mutating func beginDrag() { panel.beginDrag() }
    mutating func updateDrag(translation: Double) {
        panel.updateDrag(translation: translation, maximumExtent: maximumExtent)
    }
    @discardableResult
    mutating func endDrag(velocity: Double) -> Bool { panel.endDrag(velocity: velocity, maximumExtent: maximumExtent) }
    mutating func cancelDrag() { panel.cancelDrag() }
}
