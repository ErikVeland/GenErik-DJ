import Foundation
import TDJCore

/// A collection chosen once in Files stays linked. Every launch and activation reads it (never
/// writes it) and imports it again when its contents change, so later exports arrive automatically.
extension ReplicaModel {
    var collectionLinkURL: URL { store.root.appendingPathComponent("collection-link.bookmark") }

    func saveCollectionLink(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return }
        try? bookmark.write(to: collectionLinkURL, options: .atomic)
    }

    /// Resolves the linked file. Nil when nothing is linked or the link no longer resolves.
    nonisolated static func resolveCollectionLink(_ bookmark: Data) -> URL? {
        var stale = false
        return try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    func refreshLinkedCollection(checkWorkAllowed: @escaping @Sendable () throws -> Void) async throws -> Bool {
        try checkWorkAllowed()
        let link = collectionLinkURL
        let url: URL? = await nativeMusic.files.run {
            guard let bookmark = try? Data(contentsOf: link) else { return nil }
            return Self.resolveCollectionLink(bookmark)
        }
        guard let url else { return false }
        try checkWorkAllowed()
        do {
            let summary = try await importAccess.withAccess(to: url) {
                try await self.service.refreshLinkedTraktorCollection(url: url, checkWorkAllowed: checkWorkAllowed)
            }
            if let summary {
                traktorPreparationRecords = summary.document.entryCount
                logAnalysis("Linked collection updated: \(summary.document.entryCount) records")
            }
            return true
        } catch is WaveformWorkPaused {
            throw WaveformWorkPaused()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            logAnalysis("Linked collection not imported: \(error.localizedDescription)")
            return false
        }
    }
}
