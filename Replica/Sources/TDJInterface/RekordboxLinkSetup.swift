import Foundation
import TDJCore
import os

enum RekordboxLinkSetupError: LocalizedError, Equatable {
    case noSelection, unmatchedTrack, ambiguousTrack, staleReview, alreadyLinked

    var errorDescription: String? {
        switch self {
        case .noSelection: "Select a rekordbox export and audio files to link."
        case .unmatchedTrack: "A selected record and audio file lack an exact match in GenErik."
        case .ambiguousTrack: "More than one selected record or GenErik track matches the audio."
        case .staleReview: "The link review is out of date. Review the tracks again."
        case .alreadyLinked: "This rekordbox export has saved links."
        }
    }
}

struct RekordboxExportSelection: Sendable {
    struct Record: Identifiable, Sendable {
        let id: String
        let title: String
        let fileName: String
    }

    let url: URL
    let revision: String
    let records: [Record]
}

struct RekordboxLinkReview: Sendable {
    struct Match: Sendable {
        let nativeID: String
        let vendorTitle: String?
        let localTrackID: String
        let localTitle: String
    }

    let matches: [Match]
    var exportRevision: String { state.externalRevision }
    fileprivate let state: ExternalLibrarySyncState
    fileprivate let completeHotCueExport: Bool
    fileprivate let completeMemoryMarkExport: Bool
}

/// Verifies explicit record and file selections before the first link is saved.
struct RekordboxLinkSetup: Sendable {
    private let access: CoordinatedExternalLibraryFileAccess
    private let reader: RekordboxProviderReader
    private let work = BackgroundFileWork(label: "org.generikdj.rekordbox-link-setup")

    init(access: CoordinatedExternalLibraryFileAccess = .init()) {
        self.access = access
        reader = .init(access: access)
    }

    func inspect(_ export: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws
        -> RekordboxExportSelection
    {
        do {
            let document = try await reader.readDocument(
                at: export, requireScope: true, checkWorkAllowed: checkWorkAllowed)
            try Task.checkCancellation()
            return try await work.run {
                Result {
                    let records = try document.tracks.compactMap { track -> RekordboxExportSelection.Record? in
                        try checkWorkAllowed()
                        guard let id = track.id else { return nil }
                        let fileName = (track.location as NSString).lastPathComponent
                        let name = track.attributes["Name"]
                        return .init(
                            id: String(id), title: name.flatMap { $0.isEmpty ? nil : $0 } ?? fileName,
                            fileName: fileName)
                    }
                    return RekordboxExportSelection(
                        url: export, revision: ExternalLibraryRevision(data: document.source).digest, records: records)
                }
            }.get()
        } catch let deferred as ExternalLibraryFileWorkDeferred {
            throw deferred.cause
        } catch ExternalLibraryFileAccessError.sizeLimitExceeded {
            throw RekordboxXMLReadError.limitExceeded
        }
    }

    func prepare(
        export: URL, mediaByNativeID: [String: URL], library: LibrarySnapshot, performance: PerformancePreparation,
        completeHotCueExport: Bool = false, completeMemoryMarkExport: Bool = false,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> RekordboxLinkReview {
        try Task.checkCancellation()
        try checkWorkAllowed()
        guard export.isFileURL, !mediaByNativeID.isEmpty, mediaByNativeID.values.allSatisfy(\.isFileURL) else {
            throw RekordboxLinkSetupError.noSelection
        }
        do {
            let document = try await reader.readDocument(
                at: export, requireScope: true, checkWorkAllowed: checkWorkAllowed)
            try Task.checkCancellation()
            let index = try await work.run {
                Result { () throws -> [String: [Track]] in
                    var index: [String: [Track]] = [:]
                    for track in library.tracks {
                        try checkWorkAllowed()
                        guard track.nativeSourceNeedsAnalysis != true else { continue }
                        index[track.analysis.contentSHA256, default: []].append(track)
                    }
                    return index
                }
            }.get()
            let path = ExternalLibraryRevision(data: Data(export.standardizedFileURL.path.utf8)).digest
            let libraryID = "rk:\(path)"
            let records = Dictionary(
                uniqueKeysWithValues: document.tracks.compactMap { record in
                    record.id.map { (String($0), record) }
                })
            var matches: [RekordboxLinkReview.Match] = []
            var links: [ExternalLibraryTrackLink] = []
            var localIDs = Set<String>()
            for (nativeID, url) in mediaByNativeID.sorted(by: { $0.key < $1.key }) {
                try Task.checkCancellation()
                try checkWorkAllowed()
                guard let record = records[nativeID] else { throw RekordboxLinkSetupError.unmatchedTrack }
                let fingerprint = try await access.fingerprint(
                    at: url, requireScope: true, checkWorkAllowed: checkWorkAllowed)
                guard let candidates = index[fingerprint.digest], let local = candidates.first else {
                    throw RekordboxLinkSetupError.unmatchedTrack
                }
                guard candidates.count == 1, localIDs.insert(local.id).inserted else {
                    throw RekordboxLinkSetupError.ambiguousTrack
                }
                matches.append(
                    .init(
                        nativeID: nativeID, vendorTitle: record.attributes["Name"], localTrackID: local.id,
                        localTitle: local.title))
                links.append(
                    .init(
                        identity: .init(libraryID: libraryID, nativeID: nativeID), trackID: local.id,
                        contentSHA256: fingerprint.digest, externalLocation: record.location,
                        externalMediaRevision: fingerprint))
            }

            let exportRevision = ExternalLibraryRevision(data: document.source).digest
            let localSelection = ExternalLibraryRevision(
                data: Data(matches.map(\.localTrackID).joined(separator: "\0").utf8))
            let common = ExternalLibrarySnapshot(
                kind: .rekordbox, libraryID: libraryID, sourceRevision: exportRevision, tracks: [], playlists: [])
            let pending = ExternalLibrarySyncState(
                kind: .rekordbox, libraryID: libraryID, commonSnapshot: common, localRevision: localSelection.digest,
                externalRevision: exportRevision, trackLinks: links)
            let authorised = try await reader.authoriseSelectedFiles(
                export: export, mediaByNativeID: mediaByNativeID, state: pending, checkWorkAllowed: checkWorkAllowed)
            let verified = try await verifiedState(
                authorised, library: library, performance: performance, completeHotCueExport: completeHotCueExport,
                completeMemoryMarkExport: completeMemoryMarkExport, checkWorkAllowed: checkWorkAllowed)
            return .init(
                matches: matches, state: verified, completeHotCueExport: completeHotCueExport,
                completeMemoryMarkExport: completeMemoryMarkExport)
        } catch let deferred as ExternalLibraryFileWorkDeferred {
            throw deferred.cause
        } catch ExternalLibraryFileAccessError.sizeLimitExceeded {
            throw RekordboxXMLReadError.limitExceeded
        }
    }

    func save(
        _ review: RekordboxLinkReview, in store: ExternalLibrarySyncStore, library: LibrarySnapshot,
        performance: PerformancePreparation, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySyncState {
        let state = try await verifiedState(
            review.state, library: library, performance: performance, completeHotCueExport: review.completeHotCueExport,
            completeMemoryMarkExport: review.completeMemoryMarkExport, checkWorkAllowed: checkWorkAllowed)
        try Task.checkCancellation()
        try checkWorkAllowed()
        let matches = await work.run { state == review.state }
        guard matches else { throw RekordboxLinkSetupError.staleReview }
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let check: ExternalLibrarySyncCheck = {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            try checkWorkAllowed()
        }
        do {
            try await withTaskCancellationHandler {
                try await work.run { Result { try store.save(state, replacing: nil, checkWorkAllowed: check) } }.get()
            } onCancel: {
                cancelled.withLock { $0 = true }
            }
        } catch ExternalLibrarySyncStoreError.staleState {
            throw RekordboxLinkSetupError.alreadyLinked
        }
        return state
    }

    private func verifiedState(
        _ state: ExternalLibrarySyncState, library: LibrarySnapshot, performance: PerformancePreparation,
        completeHotCueExport: Bool, completeMemoryMarkExport: Bool, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySyncState {
        let external = try await reader.readSaved(
            state: state, library: library, completeHotCueExport: completeHotCueExport,
            completeMemoryMarkExport: completeMemoryMarkExport, checkWorkAllowed: checkWorkAllowed)
        guard external.sourceRevision == state.externalRevision else { throw RekordboxLinkSetupError.staleReview }
        return try await work.run {
            Result {
                let cues = try ExternalLibraryLocalCueSync(state: state).capture(
                    library: library, performance: performance, checkWorkAllowed: checkWorkAllowed)
                let grid = try ExternalLibraryLocalPreparationSync(state: state).capture(
                    library: library, checkWorkAllowed: checkWorkAllowed)
                let externalTracks = try ExternalLibrarySyncMerger.trackMap(external)
                let localGrids = try ExternalLibrarySyncMerger.trackMap(grid)
                let tracks = try cues.tracks.map { local in
                    try checkWorkAllowed()
                    guard let remote = externalTracks[local.identity], remote.mediaIdentity == local.mediaIdentity,
                        let localGrid = localGrids[local.identity]
                    else { throw RekordboxLinkSetupError.staleReview }
                    return ExternalLibraryTrackSnapshot(
                        identity: local.identity, mediaIdentity: local.mediaIdentity,
                        beatGrid: localGrid.beatGrid == remote.beatGrid ? remote.beatGrid : .unknown,
                        cues: local.cues == remote.cues ? remote.cues : .unknown,
                        memoryMarks: local.memoryMarks == remote.memoryMarks ? remote.memoryMarks : .unknown)
                }
                let common = ExternalLibrarySnapshot(
                    kind: state.kind, libraryID: state.libraryID, sourceRevision: external.sourceRevision,
                    tracks: tracks, playlists: [])
                let revision = ExternalLibraryRevision(data: Data((cues.sourceRevision + grid.sourceRevision).utf8))
                return .init(
                    kind: state.kind, libraryID: state.libraryID, commonSnapshot: common,
                    localRevision: revision.digest,
                    externalRevision: external.sourceRevision, trackLinks: state.trackLinks,
                    documentBookmark: state.documentBookmark, collectionLinks: state.collectionLinks)
            }
        }.get()
    }
}
