import Foundation
import TDJCore
import os

enum TraktorProLinkSetupError: LocalizedError, Equatable {
    case noSelection, unmatchedTrack, ambiguousTrack, staleReview, alreadyLinked

    var errorDescription: String? {
        switch self {
        case .noSelection: "Select the audio files for the Traktor Pro records."
        case .unmatchedTrack: "Select the named audio file with an exact match in GenErik."
        case .ambiguousTrack: "Select one Traktor Pro record for each matching GenErik track."
        case .staleReview: "Review this Traktor Pro collection again."
        case .alreadyLinked: "This Traktor Pro collection has saved links."
        }
    }
}

/// Prepares and rechecks explicit track links for a Traktor Pro qualification collection.
struct TraktorProLinkSetup: Sendable {
    struct Selection: Sendable {
        struct Record: Identifiable, Sendable {
            let id: String
            let title: String
            let fileName: String
            fileprivate let locationKey: String
        }

        let records: [Record]
        fileprivate let collection: URL
        fileprivate let revision: String
    }

    struct Review: Sendable {
        struct Match: Sendable {
            let nativeID: String
            let vendorTitle: String
            let fileName: String
            let localTitle: String
        }

        let matches: [Match]
        fileprivate let state: ExternalLibrarySyncState
        fileprivate let completeHotCueExport: Bool
        fileprivate let completeMemoryMarkExport: Bool
    }

    private let access: CoordinatedExternalLibraryFileAccess
    private let reader: TraktorProProviderReader
    private let work = BackgroundFileWork(label: "org.generikdj.traktor-pro-link-setup")

    init(access: CoordinatedExternalLibraryFileAccess = .init()) {
        self.access = access
        reader = .init(access: access)
    }

    func inspect(_ collection: URL, checkWorkAllowed: @escaping ExternalLibrarySyncCheck) async throws -> Selection {
        try await CoordinatedExternalLibraryFileAccess.withReadCheck(checkWorkAllowed) { check in
            let document = try await reader.inspect(collection, checkWorkAllowed: check)
            return try await work.run {
                Result {
                    let records = try document.records.compactMap { record -> Selection.Record? in
                        try check()
                        guard let id = record.nativeID else { return nil }
                        let name = record.raw.attributes["TITLE"].flatMap { $0.isEmpty ? nil : $0 }
                        return .init(
                            id: id, title: name ?? record.fileName, fileName: record.fileName,
                            locationKey: record.locationKey)
                    }
                    return Selection(records: records, collection: collection, revision: document.sourceRevision)
                }
            }.get()
        }
    }

    func prepare(
        _ selection: Selection, mediaByNativeID: [String: URL], library: LibrarySnapshot,
        performance: PerformancePreparation, completeHotCueExport: Bool = false, completeMemoryMarkExport: Bool = false,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> Review {
        try await CoordinatedExternalLibraryFileAccess.withReadCheck(checkWorkAllowed) { check in
            guard !mediaByNativeID.isEmpty, mediaByNativeID.values.allSatisfy(\.isFileURL) else {
                throw TraktorProLinkSetupError.noSelection
            }
            let (records, localTracks) = try await work.run {
                Result {
                    var records: [String: Selection.Record] = [:]
                    for record in selection.records {
                        try check()
                        if mediaByNativeID[record.id] != nil { records[record.id] = record }
                    }
                    var tracks: [String: [Track]] = [:]
                    for track in library.tracks {
                        try check()
                        guard track.nativeSourceNeedsAnalysis != true else { continue }
                        tracks[track.analysis.contentSHA256, default: []].append(track)
                    }
                    return (records, tracks)
                }
            }.get()
            let path = ExternalLibraryRevision(data: Data(selection.collection.standardizedFileURL.path.utf8))
            let libraryID = "tp:\(path.digest)"
            var matches: [Review.Match] = []
            var links: [ExternalLibraryTrackLink] = []
            var localIDs = Set<String>()
            for (id, url) in mediaByNativeID.sorted(by: { $0.key < $1.key }) {
                try check()
                guard let record = records[id], record.fileName == url.lastPathComponent else {
                    throw TraktorProLinkSetupError.unmatchedTrack
                }
                let fingerprint = try await access.fingerprint(at: url, requireScope: true, checkWorkAllowed: check)
                guard let candidates = localTracks[fingerprint.digest], let local = candidates.first else {
                    throw TraktorProLinkSetupError.unmatchedTrack
                }
                guard candidates.count == 1, localIDs.insert(local.id).inserted else {
                    throw TraktorProLinkSetupError.ambiguousTrack
                }
                matches.append(
                    .init(nativeID: id, vendorTitle: record.title, fileName: record.fileName, localTitle: local.title))
                links.append(
                    .init(
                        identity: .init(libraryID: libraryID, nativeID: id), trackID: local.id,
                        contentSHA256: fingerprint.digest, externalLocation: record.locationKey,
                        externalMediaRevision: fingerprint))
            }
            let common = ExternalLibrarySnapshot(
                kind: .traktorPro, libraryID: libraryID, sourceRevision: selection.revision, tracks: [], playlists: [])
            let pending = ExternalLibrarySyncState(
                kind: .traktorPro, libraryID: libraryID, commonSnapshot: common, localRevision: "",
                externalRevision: selection.revision, trackLinks: links)
            let authorised = try await reader.authoriseSelectedFiles(
                collection: selection.collection, mediaByNativeID: mediaByNativeID, state: pending,
                checkWorkAllowed: check)
            let verified = try await verify(
                authorised, library: library, performance: performance, completeHotCueExport: completeHotCueExport,
                completeMemoryMarkExport: completeMemoryMarkExport, checkWorkAllowed: check)
            return .init(
                matches: matches, state: verified, completeHotCueExport: completeHotCueExport,
                completeMemoryMarkExport: completeMemoryMarkExport)
        }
    }

    func save(
        _ review: Review, in store: ExternalLibrarySyncStore, library: LibrarySnapshot,
        performance: PerformancePreparation, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySyncState {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let check: ExternalLibrarySyncCheck = {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            try checkWorkAllowed()
        }
        do {
            return try await withTaskCancellationHandler {
                try Task.checkCancellation()
                let verified = try await verify(
                    review.state, library: library, performance: performance,
                    completeHotCueExport: review.completeHotCueExport,
                    completeMemoryMarkExport: review.completeMemoryMarkExport,
                    checkWorkAllowed: check)
                return try await work.run {
                    Result {
                        guard verified == review.state else { throw TraktorProLinkSetupError.staleReview }
                        try store.save(verified, replacing: nil, checkWorkAllowed: check)
                        return verified
                    }
                }.get()
            } onCancel: {
                cancelled.withLock { $0 = true }
            }
        } catch ExternalLibrarySyncStoreError.staleState {
            throw TraktorProLinkSetupError.alreadyLinked
        }
    }

    private func verify(
        _ state: ExternalLibrarySyncState, library: LibrarySnapshot, performance: PerformancePreparation,
        completeHotCueExport: Bool, completeMemoryMarkExport: Bool, checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySyncState {
        let external = try await reader.readSaved(
            state: state, library: library, completeHotCueExport: completeHotCueExport,
            completeMemoryMarkExport: completeMemoryMarkExport, checkWorkAllowed: checkWorkAllowed)
        return try await work.run {
            Result {
                guard
                    let verified = try ExternalLibraryInitialLink.checkpoint(
                        state: state, external: external, library: library, performance: performance,
                        checkWorkAllowed: checkWorkAllowed)
                else { throw TraktorProLinkSetupError.staleReview }
                return verified
            }
        }.get()
    }
}
