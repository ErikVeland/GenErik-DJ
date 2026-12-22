import Foundation
import TDJCore

extension ReplicaModel {
    func startAutomaticPreparationSharing() {
        startMacAnalysisSourceTransfer()
        guard automaticCloudLoop == nil, !nativeMusic.closed else { return }
        automaticCloudLoop = Task { [weak self] in
            while !Task.isCancelled {
                var delay = 30
                if let self, !self.nativeMusic.closed, !self.nativeMusic.backgrounded, self.canSyncCloud {
                    if Date() >= self.automaticCloudRetryAt {
                        self.startCloudSync(automatic: true)
                    } else {
                        #if os(iOS)
                        if self.canContinueSharedAnalysis {
                            await self.readNextSharedAnalysisPage()
                            delay = 3
                        }
                        #endif
                    }
                }
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            }
        }
    }

    func stopAutomaticPreparationSharing() {
        stopMacAnalysisSourceTransfer()
        automaticCloudLoop?.cancel()
        automaticCloudLoop = nil
        cancelCloudSyncForPlayback()
    }

    func adoptAutomaticCloudResults(_ result: CloudPreparationSync.Result) async throws {
        if automaticCloudAccount != result.root {
            automaticCloudAccount = result.root
            automaticCloudRead.removeAll()
        }
        let tracks = library.tracks
        let byHash = await cloudFiles.run { Dictionary(grouping: tracks, by: { $0.analysis.contentSHA256 }) }
        var chunk: [CloudPreparationVault.Revision] = []
        let missingDeep = Set(tracks.lazy.filter { $0.analysis.deepBeatAnalysis == nil }.map { $0.analysis.contentSHA256 })
        let ordered = result.revisions.filter { missingDeep.contains($0.audioSHA256) }
            + result.revisions.filter { !missingDeep.contains($0.audioSHA256) }
        for revision in ordered where revision.automaticAnalysis == true
            && !automaticCloudRead.contains(revision.id) && byHash[revision.audioSHA256] != nil {
            chunk.append(revision)
            if chunk.count == 8 {
                try await adoptCloudBatch(chunk, root: result.root, byHash: byHash)
                chunk.removeAll(keepingCapacity: true)
            }
        }
        if !chunk.isEmpty { try await adoptCloudBatch(chunk, root: result.root, byHash: byHash) }
    }

    private func adoptCloudBatch(_ revisions: [CloudPreparationVault.Revision], root: URL,
        byHash: [String: [Track]]) async throws {
        var pending: [String: DeepBeatAnalysis] = [:]
        var pendingTracks: [String: Track] = [:]
        var batch: [(id: String, archive: CloudPreparationArchive, tracks: [String], deferred: Bool)] = []
        for revision in revisions {
            try Task.checkCancellation()
            guard cloudPlaybackIsIdle, !nativeMusic.backgrounded, !nativeMusic.closed else { throw CancellationError() }
            let matches = byHash[revision.audioSHA256] ?? []
            guard !matches.isEmpty else { continue }

            let read = await cloudFiles.run {
                Result { try CloudPreparationVault(root: root).read(revision.id) }
            }
            guard case .success(var archive) = read else {
                automaticCloudRead.insert(revision.id)
                logAnalysis("A shared analysis failed its integrity check. Its saved file was retained.")
                continue
            }
            // Legacy exports use their cloud revision date until they carry a completion date.
            if archive.track.analysis.deepBeatAnalysis?.completedAt == nil {
                var source = archive.track
                source.analysis.deepBeatAnalysis?.completedAt = revision.savedAt
                archive = .analysisOnly(track: source, arrangement: archive.arrangement)
            }
            var deferred = false
            for match in matches {
                try Task.checkCancellation()
                guard cloudPlaybackIsIdle else { throw CancellationError() }
                guard !sharedAnalysisTrackIsProtected(match.id), nativeMusic.loadOwners.isEmpty,
                    preparingPlayback.isEmpty, let local = library.track(id: match.id), archive.matches(local)
                else {
                    deferred = true
                    continue
                }
                let baseline = pendingTracks[local.id] ?? local
                let merged = try archive.automaticallyMergedTrack(matching: baseline)
                let store = store
                let performance = performance
                if merged != baseline {
                    if pendingTracks[local.id] == nil {
                        try await cloudFiles.run {
                            Result {
                                let history = try CloudPreparationVault(
                                    root: store.root.appendingPathComponent("RecoveryVersions"))
                                try history.retain(
                                    CloudPreparationVault.capture(store: store, track: local, performance: performance))
                            }
                        }.get()
                    }
                    try Task.checkCancellation()
                    guard cloudPlaybackIsIdle, !sharedAnalysisTrackIsProtected(local.id), nativeMusic.loadOwners.isEmpty
                    else {
                        deferred = true
                        continue
                    }
                    if let deep = archive.track.analysis.deepBeatAnalysis {
                        pending[local.id] = deep
                        pendingTracks[local.id] = merged
                    }
                }
            }
            batch.append((revision.id, archive, matches.map(\.id), deferred))
        }
        try Task.checkCancellation()
        guard cloudPlaybackIsIdle, nativeMusic.loadOwners.isEmpty, preparingPlayback.isEmpty else { throw CancellationError() }
        var protected = Set(loaded.values)
        if let active = nativeMusic.activeTrackID { protected.insert(active) }
        if !pending.isEmpty {
            adoptLibrary(try await service.adoptDeepAnalyses(
                pending, protectedTracks: protected, workGate: playback.core.performanceWorkGate))
            logAnalysis("Cloud adoption saved a batch of deep analysis results.")
        }
        for entry in batch {
            var deferred = entry.deferred
            for id in entry.tracks {
                try Task.checkCancellation()
                guard cloudPlaybackIsIdle, !protected.contains(id), !sharedAnalysisTrackIsProtected(id),
                    nativeMusic.loadOwners.isEmpty, preparingPlayback.isEmpty,
                    let local = library.track(id: id)
                else {
                    deferred = true
                    continue
                }
                try await adoptSharedArrangement(entry.archive, track: local)
            }
            if !deferred { automaticCloudRead.insert(entry.id) }
        }
    }

    func sharedAnalysisTrackIsProtected(_ id: String) -> Bool {
        loaded.values.contains(id) || nativeMusic.activeTrackID == id
    }

    private func adoptSharedArrangement(_ archive: CloudPreparationArchive, track: Track) async throws {
        guard archive.automaticAnalysis == true, archive.matches(track), let data = archive.arrangement else { return }
        let decoded = await nativeMusic.files.run { try? JSONDecoder().decode(ArrangementCache.self, from: data) }
        guard let incoming = decoded,
            incoming.isCurrent(for: track.analysis, context: .init(track: track))
        else { return }
        try await saveSharedArrangement(incoming, track: track)
    }

    @discardableResult func saveSharedArrangement(
        _ incoming: ArrangementCache, track: Track, libraryJobIsCurrent: (() -> Bool)? = nil
    ) async throws -> ArrangementCache? {
        guard let source = track.arrangementSource,
            CloudPreparationArchive.hasAudioIdentity(track),
            incoming.arrangement.isValid(fileEnd: Double(track.analysis.frameCount))
        else { return nil }
        let url = arrangementURL(track.id)
        let retainedURL = track.nativePlaybackIdentity.map { _ in
            Self.retainedArrangementURL(root: store.root, source: source)
        }
        await arrangementWriters[url]?.flush()
        if let retainedURL { await arrangementWriters[retainedURL]?.flush() }
        try Task.checkCancellation()
        let readPrevious: @Sendable () throws -> Data? = {
            do { return try Data(contentsOf: url) }
            catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
        }
        let (previousBytes, matchingPrimary, previous) = try await nativeMusic.arrangementFiles.run {
            Result {
                let bytes = try readPrevious()
                let matching = Self.matchingArrangementCache(bytes, source: source)
                let latest = Self.latestArrangementCache(matching, url: url, retainedURL: retainedURL, source: source)
                return (bytes, matching != nil, latest)
            }
        }.get()
        let usable = previous.cache.flatMap { cache in
            cache.isUsable(for: track.analysis, context: .init(track: track))
                && cache.automaticCues != nil
                && (cache.migratedFromVersion == nil || incoming.migratedFromVersion != nil) ? cache : nil
        }
        if let usable, !previous.retained { return usable }
        let saved: ArrangementCache
        if let usable {
            saved = usable
        } else {
            saved = await nativeMusic.files.run {
                var candidate = incoming
                if let cache = previous.cache { candidate.arrangement.retainCorrections(from: cache.arrangement) }
                candidate.automaticCues = SectionCueAllocator.allocate(
                    sections: candidate.arrangement.sections, existing: [:], alreadyPrepared: false)
                return candidate
            }
        }
        try Task.checkCancellation()
        guard cloudPlaybackIsIdle, !loaded.values.contains(track.id), nativeMusic.loadOwners.isEmpty,
            libraryJobIsCurrent?() ?? (nativeMusic.activeTrackID != track.id),
            let current = library.track(id: track.id),
            current.arrangementSource == source,
            CloudPreparationArchive.hasAudioIdentity(current),
            incoming.isUsable(for: current.analysis, context: .init(track: current))
        else {
            throw CancellationError()
        }
        guard saved.arrangement.isValid(fileEnd: Double(current.analysis.frameCount)) else { return nil }
        let store = store
        let performance = performance
        let workGate = playback.core.performanceWorkGate
        try await nativeMusic.arrangementFiles.run {
            Result {
                guard !workGate.isProtected, try readPrevious() == previousBytes else { throw CancellationError() }
                if let previousBytes {
                    let recovery = store.root.appendingPathComponent("RecoveryVersions", isDirectory: true)
                    if matchingPrimary {
                        let history = try CloudPreparationVault(root: recovery)
                        try history.retain(
                            CloudPreparationVault.capture(store: store, track: current, performance: performance))
                    } else {
                        let retained = CloudPreparationVault.arrangementURL(
                            root: recovery, trackID: CloudPreparationVault.digest(previousBytes))
                        try FileManager.default.createDirectory(
                            at: retained.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try previousBytes.write(to: retained, options: .atomic)
                    }
                }
                if workGate.isProtected { throw CancellationError() }
                try saved.write(to: url)
            }
        }.get()
        discardUnloadedArrangement(track.id)
        return saved
    }
}
