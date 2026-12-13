import Foundation
import TDJCore

@MainActor struct TraktorProLinkSettings {
    struct LinkedAccess: Equatable, Sendable {
        let available: Int
        let total: Int
    }

    private static let work = BackgroundFileWork(label: "org.generikdj.traktor-pro-link-settings")
    private let model: ReplicaModel
    private let setup: TraktorProLinkSetup
    private let reader: TraktorProProviderReader

    init(model: ReplicaModel, access: CoordinatedExternalLibraryFileAccess = .init()) {
        self.model = model
        setup = .init(access: access)
        reader = .init(access: access)
    }

    func savedLinks() async throws -> [ExternalLibrarySavedLink] {
        let check = try model.externalLibrarySyncCheck()
        let directory = model.externalLibrarySyncDirectory
        return try await Self.work.run {
            Result {
                try ExternalLibrarySyncStore(root: directory).savedLinks(kind: .traktorPro, checkWorkAllowed: check)
            }
        }.get()
    }

    func inspect(_ collection: URL) async throws -> TraktorProLinkSetup.Selection {
        try await setup.inspect(collection, checkWorkAllowed: model.externalLibrarySyncCheck())
    }

    func prepare(_ selection: TraktorProLinkSetup.Selection, mediaByNativeID: [String: URL]) async throws
        -> TraktorProLinkSetup.Review
    {
        let check = try model.externalLibrarySyncCheck()
        let workspace = try await model.service
        let library = await workspace.snapshot()
        _ = try model.externalLibrarySyncCheck()
        return try await setup.prepare(
            selection, mediaByNativeID: mediaByNativeID, library: library, performance: model.performance,
            checkWorkAllowed: check)
    }

    func save(_ review: TraktorProLinkSetup.Review) async throws {
        let check = try model.externalLibrarySyncCheck()
        let directory = model.externalLibrarySyncDirectory
        let store = try await Self.work.run { Result { try ExternalLibrarySyncStore(root: directory) } }.get()
        let workspace = try await model.service
        let library = await workspace.snapshot()
        _ = try model.externalLibrarySyncCheck()
        _ = try await setup.save(
            review, in: store, library: library, performance: model.performance, checkWorkAllowed: check)
    }

    func checkSavedLink(_ libraryID: String) async throws -> LinkedAccess {
        let check = try model.externalLibrarySyncCheck()
        let directory = model.externalLibrarySyncDirectory
        let state = try await Self.work.run {
            Result {
                try check()
                guard
                    let state = try ExternalLibrarySyncStore(root: directory).load(
                        kind: .traktorPro, libraryID: libraryID)
                else { throw TraktorProProviderAccessError.savedCollectionUnavailable }
                return state
            }
        }.get()
        let workspace = try await model.service
        let library = await workspace.snapshot()
        _ = try model.externalLibrarySyncCheck()
        let snapshot = try await reader.readSaved(state: state, library: library, checkWorkAllowed: check)
        return try await Self.work.run {
            Result {
                var available = 0
                for track in snapshot.tracks {
                    try check()
                    if case .value = track.mediaIdentity { available += 1 }
                }
                return LinkedAccess(available: available, total: state.trackLinks.count)
            }
        }.get()
    }
}
