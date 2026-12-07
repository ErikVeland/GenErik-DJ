import Foundation

enum BrowserPresentation {
    case standard, frontPhone, innerPhone

    /// Identify the Duo inside display by its short edge before checking orientation.
    static func select(isPhone: Bool, windowWidth: Double, windowHeight: Double) -> Self {
        guard isPhone, windowWidth.isFinite, windowHeight.isFinite, windowWidth > 0, windowHeight > 0
        else { return .standard }
        if min(windowWidth, windowHeight) >= 600 { return .innerPhone }
        return windowWidth <= windowHeight ? .frontPhone : .standard
    }
}

enum LibraryBrowserPresentation: Equatable {
    case content, loading, empty, noMatches
    case failed(String)

    static func resolve(
        count: Int, catalogueReady: Bool, catalogueRefreshing: Bool, projecting: Bool, requestReady: Bool,
        hasQuery: Bool, error: String?
    ) -> Self {
        if count > 0 { return .content }
        if catalogueRefreshing || projecting || !requestReady { return .loading }
        if let error { return .failed(error) }
        if !catalogueReady { return .loading }
        return hasQuery ? .noMatches : .empty
    }
}
