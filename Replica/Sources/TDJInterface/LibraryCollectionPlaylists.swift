import Foundation
import Observation
import TDJCore
import os

/// Shares one collection and one serial file queue across the browser layouts.
@MainActor @Observable final class LibraryCollectionPlaylists {
    struct FolderChoice: Identifiable, Sendable {
        let id: UUID
        let title: String
    }

    struct PlaylistPlacement: Sendable {
        let id: UUID
        let name: String
        let parentFolderID: UUID?
    }

    struct FolderChoices: Sendable {
        let folders: [FolderChoice]
        let playlist: PlaylistPlacement?
    }

    private(set) var value = CollectionPlaylists()
    private(set) var version = UUID()
    @ObservationIgnored private var publishedSequence: UInt64 = 0
    private let sequence = OSAllocatedUnfairLock(initialState: UInt64(0))
    private let worker = BackgroundFileWork(label: "org.generikdj.collection-playlists")
    private let url: URL

    init(root: URL) { url = root.appendingPathComponent("collection-playlists.json") }

    func load() async throws {
        try await update { collection, _ in collection }
    }

    func add(trackIDs: [String], to id: UUID? = nil, name: String = "") async throws {
        try await update { collection, _ in
            var updated = collection
            try updated.add(trackIDs: trackIDs, to: id, name: name)
            return updated
        }
    }

    func folderChoices(for playlistID: UUID?) async throws -> FolderChoices {
        try await withSavedCollection { collection, check in
            let playlist: PlaylistPlacement?
            if let playlistID {
                guard let record = collection.playlists.first(where: { $0.id == playlistID }) else {
                    throw CoreError.staleContext
                }
                playlist = .init(id: record.id, name: record.name, parentFolderID: record.parentFolderID)
            } else {
                playlist = nil
            }
            let titles = try collection.folderPaths(checkWorkAllowed: check).mapValues { $0.joined(separator: " / ") }
            let byTitle = Dictionary(grouping: titles.values, by: { $0 })
            let folders: [FolderChoice] = try titles.map { id, title in
                try check()
                let label = (byTitle[title]?.count ?? 0) > 1 ? "\(title) (\(id.uuidString))" : title
                return FolderChoice(id: id, title: label)
            }.sorted { first, second in
                let order = first.title.localizedStandardCompare(second.title)
                return order == .orderedSame ? first.id.uuidString < second.id.uuidString : order == .orderedAscending
            }
            return .init(folders: folders, playlist: playlist)
        }
    }

    func addFolder(named name: String, parentFolderID: UUID? = nil) async throws {
        try await update { collection, _ in
            var updated = collection
            try updated.addFolder(named: name, parentFolderID: parentFolderID)
            return updated
        }
    }

    func movePlaylist(_ playlist: PlaylistPlacement, to parentFolderID: UUID?) async throws {
        try await update { collection, _ in
            var updated = collection
            try updated.movePlaylist(id: playlist.id, from: playlist.parentFolderID, to: parentFolderID)
            return updated
        }
    }

    func update(
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {},
        _ transform: @escaping @Sendable (CollectionPlaylists, ExternalLibrarySyncCheck) throws -> CollectionPlaylists
    ) async throws {
        let url = self.url
        let sequence = self.sequence
        let (updated, number) = try await withSavedCollection(checkWorkAllowed: checkWorkAllowed) { current, check in
            let updated = try transform(current, check)
            if updated != current {
                try check()
                try updated.save(to: url)
            }
            let number = sequence.withLock { number -> UInt64 in
                number &+= 1
                return number
            }
            return (updated, number)
        }
        guard number > publishedSequence else { return }
        publishedSequence = number
        value = updated
        version = UUID()
    }

    /// Reads the latest saved collection without allowing another playlist edit during the check.
    func withSavedCollection<Output: Sendable>(
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {},
        _ action: @escaping @Sendable (CollectionPlaylists, ExternalLibrarySyncCheck) throws -> Output
    ) async throws -> Output {
        let url = self.url
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let check: ExternalLibrarySyncCheck = {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            try checkWorkAllowed()
        }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await worker.run {
                Result {
                    try check()
                    let saved = try CollectionPlaylists.load(from: url)
                    try check()
                    return try action(saved, check)
                }
            }.get()
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    func flush() async { await worker.run {} }
}
