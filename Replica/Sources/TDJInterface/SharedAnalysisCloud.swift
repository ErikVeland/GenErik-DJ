import CloudKit
import Foundation
import TDJCore
import os

extension BackgroundFileWork {
    // The dispatch queue cannot see cancellation of the task that submitted a read.
    func readSharedAnalysis<Value: Sendable>(
        whileIdle gate: PerformanceWorkGate,
        _ read: @escaping @Sendable (@escaping @Sendable () throws -> Void) throws -> Value
    ) async throws -> Value {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await run {
                Result {
                    let check: @Sendable () throws -> Void = {
                        if cancelled.withLock({ $0 }) || gate.isProtected { throw CancellationError() }
                    }
                    try check()
                    let result = try read(check)
                    try check()
                    return result
                }
            }.get()
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }
}

enum SharedAnalysisCloud {
    static let recordType = "SharedAnalysisV1"
    static let field = "analysis"

    static func submit(name: String, payload: Data) async throws {
        try Task.checkCancellation()
        let record = CKRecord(recordType: "SharedAnalysisSubmissionV1",
            recordID: CKRecord.ID(recordName: "submission-" + name))
        record[field] = payload
        let operation = CKModifyRecordsOperation(recordsToSave: [record], recordIDsToDelete: nil)
        operation.savePolicy = .ifServerRecordUnchanged
        operation.configuration.qualityOfService = .background
        operation.configuration.timeoutIntervalForRequest = 3
        operation.configuration.timeoutIntervalForResource = 5
        let database = CKContainer(identifier: CloudPreparationSync.containerID).publicCloudDatabase
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                operation.modifyRecordsResultBlock = { continuation.resume(with: $0) }
                database.add(operation)
            }
        } onCancel: {
            operation.cancel()
        }
    }

    static func total() async throws -> Int? {
        let name = "shared-analysis-total-v1"
        let records = try await fetch([name], recordType: "SharedAnalysisTotalV1", field: "summary", qualityOfService: .utility)
        guard let data = records[name], data.count <= 128,
            let total = try? JSONDecoder().decode(Int.self, from: data), total >= 0 else { return nil }
        return total
    }

    static func fetch(
        _ names: [String], recordType: String = recordType, field: String = field,
        qualityOfService: QualityOfService = .background
    ) async throws -> [String: Data] {
        try Task.checkCancellation()
        let database = CKContainer(identifier: CloudPreparationSync.containerID).publicCloudDatabase
        let operation = CKFetchRecordsOperation(recordIDs: names.map { CKRecord.ID(recordName: $0) })
        operation.desiredKeys = [field]
        operation.configuration.qualityOfService = qualityOfService
        operation.configuration.timeoutIntervalForRequest = 3
        operation.configuration.timeoutIntervalForResource = 5

        let replies = OSAllocatedUnfairLock(initialState: [String: Result<Data?, Error>]())
        operation.perRecordResultBlock = { id, result in
            let reply = result.map { record in
                record.recordType == recordType ? record[field] as? Data : nil
            }
            replies.withLock { $0[id.recordName] = reply }
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                operation.fetchRecordsResultBlock = { result in
                    continuation.resume(with: Result {
                        try payloads(for: names, replies: replies.withLock { $0 }, result: result)
                    })
                }
                database.add(operation)
            }
        } onCancel: {
            operation.cancel()
        }
    }

    struct IncompletePage: Error {
        let payloads: [String: Data]
        let failure: CKError
        let retryAfter: TimeInterval
    }

    static func payloads(
        for names: [String], replies: [String: Result<Data?, Error>], result: Result<Void, Error>
    ) throws -> [String: Data] {
        var partial: CKError?
        if case .failure(let error) = result {
            guard let cloud = error as? CKError, cloud.code == .partialFailure else { throw error }
            partial = cloud
        }
        var retryAfter: TimeInterval?
        var payloads: [String: Data] = [:]
        for name in names {
            let failure = partial?.partialErrorsByItemID?[CKRecord.ID(recordName: name)]
            guard let reply = replies[name] ?? failure.map({ .failure($0) }) else {
                try result.get()
                continue
            }
            do {
                payloads[name] = try reply.get()
            } catch let error as CKError {
                switch error.code {
                case .unknownItem: continue
                case .requestRateLimited, .serviceUnavailable, .zoneBusy, .networkFailure, .networkUnavailable:
                    guard partial != nil, names.count > 1 else { throw error }
                    retryAfter = max(retryAfter ?? 0, error.retryAfterSeconds ?? 0)
                default: throw error
                }
            }
        }
        if let partial, let retryAfter {
            throw IncompletePage(payloads: payloads, failure: partial,
                                 retryAfter: max(retryAfter, partial.retryAfterSeconds ?? 0))
        }
        return payloads
    }
}

/**
 * Retains verified rhythm replies until the library saves them.
 */
struct PendingSharedRhythm: Sendable {
    let root: URL

    private var directory: URL { root.appendingPathComponent(".shared-rhythm-pending-v1", isDirectory: true) }

    func read(_ name: String) -> Data? {
        try? Data(contentsOf: directory.appendingPathComponent(name), options: .mappedIfSafe)
    }

    func retain(_ data: Data, named name: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appendingPathComponent(name), options: .atomic)
    }

    func remove(_ name: String, matching data: Data) {
        guard read(name) == data else { return }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
    }
}

// Alignment can merge adjacent sections. Keep the original reply off the deck's read path.
struct PendingSharedArrangement: Sendable {
    let root: URL
    let track: Track

    private var directory: URL { root.appendingPathComponent(".shared-analysis-pending", isDirectory: true) }

    private func file(_ name: String) -> URL {
        directory.appendingPathComponent(CloudPreparationVault.digest(Data(track.id.utf8)) + "." + name)
    }

    var hasSavedReply: Bool {
        let files = FileManager.default
        guard files.fileExists(atPath: directory.path) else { return false }
        return SharedTrackArrangement.lookupNames(for: track.analysis).contains { files.fileExists(atPath: file($0).path) }
    }

    var needsRhythm: Bool {
        DeepAnalysisProfile.current.needsAnalysis(after: track.analysis.deepBeatAnalysis)
    }

    func needsOriginal(for cache: ArrangementCache) -> Bool {
        guard needsRhythm, track.mayRefreshAutomaticGrid else { return false }
        let names = cache.migratedFromVersion == nil
            ? [SharedTrackArrangement.recordName(for: track.analysis)]
            : SharedTrackArrangement.lookupNames(for: track.analysis)
        return !names.contains { name in
            guard let data = try? Data(contentsOf: file(name), options: .mappedIfSafe) else { return false }
            return SharedTrackArrangement.validatedSource(data, named: name, for: track) != nil
        }
    }

    func retain(_ result: SharedTrackArrangement.Resolution) throws {
        let url = file(result.recordName)
        if (try? Data(contentsOf: url, options: .mappedIfSafe)) == result.source { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try result.source.write(to: url, options: .atomic)
    }

    func savedReply(excluding recordName: String? = nil) -> SharedTrackArrangement.Resolution? {
        for name in SharedTrackArrangement.lookupNames(for: track.analysis) where name != recordName {
            guard let data = try? Data(contentsOf: file(name), options: .mappedIfSafe),
                let saved = SharedTrackArrangement.resolve([name: data], for: track) else { continue }
            return saved
        }
        return nil
    }

    func resolve(
        _ replies: [String: Data], checkWorkAllowed: () throws -> Void
    ) throws -> SharedTrackArrangement.Resolution? {
        let remote = SharedTrackArrangement.resolve(replies, for: track)
        // A load can interrupt the cache write after the original reply reaches disk.
        if remote?.version != MusicalStructureAnalyzer.version,
            let saved = savedReply(excluding: remote?.recordName), saved.version > (remote?.version ?? 0)
        {
            return saved
        }
        if let remote {
            try checkWorkAllowed()
            try retain(remote)
        }
        return remote
    }

    func remove() {
        for name in SharedTrackArrangement.lookupNames(for: track.analysis) {
            try? FileManager.default.removeItem(at: file(name))
        }
    }

    func removeRecovered(_ result: SharedTrackArrangement.Resolution) {
        let url = file(result.recordName)
        guard (try? Data(contentsOf: url, options: .mappedIfSafe)) == result.source else { return }
        try? FileManager.default.removeItem(at: url)
    }

    func cache(for result: SharedTrackArrangement.Resolution) -> ArrangementCache {
        ArrangementCache(
            version: MusicalStructureAnalyzer.version, content: track.analysis.contentSHA256,
            configuration: track.analysis.configurationID, context: .init(track: track),
            arrangement: result.arrangement, automaticCues: [:],
            rhythmProfile: track.analysis.acceptedDeepBeatAnalysis?.profile.id,
            migratedFromVersion: result.version == MusicalStructureAnalyzer.version ? nil : result.version)
    }
}

extension ReplicaModel {
    static let useGlobalAnalysisKey = "useGlobalAnalysis"
    static let includeOtherDownloadsKey = "globalAnalysisIncludeOtherDownloads"
    static let contributeGlobalAnalysisKey = "contributeGlobalAnalysis"

    /**
     * Recovers a verified rhythm reply during idle matching, before detailed analysis may pause for power.
     */
    func recoverPendingLibraryRhythm(_ track: Track, enabled: () -> Bool) async throws -> Track {
        guard let owner = libraryAnalysisOwner, CloudPreparationArchive.hasAudioIdentity(track),
            DeepAnalysisProfile.current.needsAnalysis(after: track.analysis.deepBeatAnalysis)
        else { return track }
        func jobIsCurrent() -> Bool {
            enabled() && !nativeMusic.closed && !nativeMusic.backgrounded
                && nativeMusic.conditions.permitsSavedPreparationRecovery && libraryAnalysisOwner == owner
                && nativeMusic.activeTrackID == track.id && cloudPlaybackIsIdle && !loaded.values.contains(track.id)
        }
        guard jobIsCurrent() else { return track }
        let pending = PendingSharedRhythm(root: store.root)
        let name = SharedAnalysisCatalogue.recordName(for: track.analysis)
        let workGate = playback.core.performanceWorkGate
        let reply: (Data, DeepBeatAnalysis)? = try await cloudFiles.readSharedAnalysis(whileIdle: workGate) { _ in
            guard let data = pending.read(name), let result = SharedAnalysisCatalogue.decode(data, matching: track)
            else { return nil }
            return (data, result)
        }
        guard let (data, result) = reply, jobIsCurrent() else { return track }
        do {
            adoptLibrary(try await service.adoptSharedDeepAnalyses(
                [track.id: result], protectedTracks: Set(loaded.values), workGate: workGate))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            logAnalysis("Saved rhythm could not be recovered for \(track.title). \(error.localizedDescription)")
            return track
        }
        guard let saved = library.track(id: track.id), saved.analysis.deepBeatAnalysis == result else { return track }
        AnalysisMeasurement.current?.cacheHit("savedSharedRhythm")
        if jobIsCurrent() {
            let tracks = library.tracks
            try await cloudFiles.readSharedAnalysis(whileIdle: workGate) { check in
                let anotherRecordingNeedsReply = try tracks.contains { candidate in
                    try check()
                    return AnalysisAudioIdentity(candidate.analysis) == result.audio
                        && DeepAnalysisProfile.current.needsAnalysis(after: candidate.analysis.deepBeatAnalysis)
                        && CloudPreparationArchive.hasAudioIdentity(candidate)
                }
                if !anotherRecordingNeedsReply {
                    try check()
                    pending.remove(name, matching: data)
                }
            }
        }
        return saved
    }

    func recoverPendingLibraryArrangement(
        track: Track, allowMigratedReply: Bool = true, enabled: @escaping () -> Bool
    ) async throws -> ArrangementCache? {
        let pending = PendingSharedArrangement(root: store.root, track: track)
        guard let owner = libraryAnalysisOwner, !pending.needsRhythm else { return nil }
        func jobIsCurrent() -> Bool {
            enabled() && !nativeMusic.closed && !nativeMusic.backgrounded && libraryAnalysisOwner == owner
                && nativeMusic.activeTrackID == track.id
        }
        guard jobIsCurrent(), cloudPlaybackIsIdle, !loaded.values.contains(track.id) else { return nil }
        let workGate = playback.core.performanceWorkGate
        let result = try await cloudFiles.readSharedAnalysis(whileIdle: workGate) { check in
            try pending.resolve([:], checkWorkAllowed: check)
        }
        guard let result, allowMigratedReply || result.version == MusicalStructureAnalyzer.version, jobIsCurrent()
        else { return nil }
        guard let saved = try await saveSharedArrangement(pending.cache(for: result), track: track,
                                                          libraryJobIsCurrent: jobIsCurrent)
        else { return nil }
        try Task.checkCancellation()
        if jobIsCurrent() {
            await cloudFiles.run {
                if !workGate.isProtected { pending.removeRecovered(result) }
            }
        }
        return saved
    }

    func refreshSharedAnalysisTotal() {
        guard sharedAnalysisTotalTask == nil, !storeAccess.hasActivePerformance,
            !playback.core.performanceWorkGate.isProtected, !playback.isRecording, !playback.recordingFinishing
        else { return }
        if let snapshot = playback.core.snapshot(),
            DeckID.allCases.contains(where: { snapshot[$0].phase.active || snapshot[$0].touchActive })
        {
            return
        }
        sharedAnalysisTotalTask = Task {
            defer { sharedAnalysisTotalTask = nil }
            let started = ContinuousClock.now
            do {
                let total = try await SharedAnalysisCloud.total()
                try Task.checkCancellation()
                sharedAnalysisTotalIsCurrent = total != nil
                if let total {
                    if sharedAnalysisTotal != total {
                        nativeMusic.checkedPoolIdentities.removeAll()
                        nativeMusic.priorityPoolRetryAt = .distantPast
                    }
                    sharedAnalysisTotal = total
                    logAnalysis("Global analysis total received after \(started.duration(to: .now)).")
                } else {
                    logAnalysis("Global analysis total record is missing or invalid.")
                }
            } catch {
                guard !Task.isCancelled else { return }
                sharedAnalysisTotalIsCurrent = false
                logAnalysis("Global analysis total lookup failed after \(started.duration(to: .now)). \(Self.cloudErrorSummary(error))")
            }
        }
    }

    func contributeSharedAnalysis() async throws {
        guard UserDefaults.standard.bool(forKey: Self.contributeGlobalAnalysisKey),
            Date() >= sharedAnalysisNextSubmission, cloudPlaybackIsIdle else { return }
        sharedAnalysisNextSubmission = Date().addingTimeInterval(60)
        let snapshot = library.tracks
        let excluded = sharedAnalysisSubmitted
        let submission = await cloudFiles.run { () -> (String, Data)? in
            for track in snapshot where track.analysis.deepBeatAnalysis != nil {
                let name = SharedAnalysisCatalogue.recordName(for: track.analysis)
                if !excluded.contains(name), let payload = SharedAnalysisCatalogue.contribution(for: track) {
                    return (name, payload)
                }
            }
            return nil
        }
        guard let (name, payload) = submission else { return }
        try Task.checkCancellation()
        guard UserDefaults.standard.bool(forKey: Self.contributeGlobalAnalysisKey), cloudPlaybackIsIdle else { return }
        do {
            if try await SharedAnalysisCloud.fetch([name])[name] != nil {
                sharedAnalysisSubmitted.insert(name)
                return
            }
            try Task.checkCancellation()
            guard UserDefaults.standard.bool(forKey: Self.contributeGlobalAnalysisKey),
                cloudPlaybackIsIdle else { return }
            try await SharedAnalysisCloud.submit(name: name, payload: payload)
            sharedAnalysisSubmitted.insert(name)
        } catch {
            try Task.checkCancellation()
            let cloudError = error as? CKError
            let partial = cloudError?.partialErrorsByItemID?.values.first as? CKError
            if cloudError?.code == .serverRecordChanged || partial?.code == .serverRecordChanged {
                sharedAnalysisSubmitted.insert(name)
            } else {
                sharedAnalysisNextSubmission = Date().addingTimeInterval(max(300, cloudError?.retryAfterSeconds ?? 0))
                throw error
            }
        }
    }

    var canContinueSharedAnalysis: Bool {
        sharedAnalysisPageTask == nil && Date() >= sharedAnalysisRetryAt
            && UserDefaults.standard.bool(forKey: Self.useGlobalAnalysisKey)
            && musicLibraryCatalog != nil && nativeMusic.loadOwners.isEmpty && preparingPlayback.isEmpty
    }

    // Use the idle interval between private syncs. Only one page can be in flight.
    func readNextSharedAnalysisPage() async {
        guard canSyncCloud, canContinueSharedAnalysis else { return }
        let task = Task {
            do { try await checkSharedAnalysisCatalogue() }
            catch is CancellationError { return }
            catch {
                logAnalysis("Shared catalogue could not save its results. \(Self.cloudErrorSummary(error))")
            }
        }
        sharedAnalysisPageTask = task
        defer { sharedAnalysisPageTask = nil }
        await task.value
    }

    func checkSharedAnalysisCatalogue(
        includeOtherDownloads: @escaping () -> Bool = {
            UserDefaults.standard.bool(forKey: ReplicaModel.includeOtherDownloadsKey)
        },
        enabled: @escaping () -> Bool = { UserDefaults.standard.bool(forKey: ReplicaModel.useGlobalAnalysisKey) },
        fetch: ([String]) async throws -> [String: Data] = { try await SharedAnalysisCloud.fetch($0) }
    ) async throws {
        do {
            try await applySharedAnalysisPage(includeOtherDownloads: includeOtherDownloads, enabled: enabled, fetch: fetch)
        } catch {
            if !Task.isCancelled, !(error is CancellationError) {
                // A partial reply can require a longer wait than a local write failure.
                sharedAnalysisRetryAt = max(sharedAnalysisRetryAt, Date().addingTimeInterval(300))
            }
            throw error
        }
    }

    /// Run the same verified, bounded catalogue adoption before the local decode pass.
    /// A normal page continues in the background. Priority lookups never move its cursor.
    func primeLibrarySharedAnalysis(_ tracks: [Track], enabled: @escaping () -> Bool) async {
        guard enabled(), !nativeMusic.backgrounded, !Task.isCancelled else { return }
        let includeOther = UserDefaults.standard.bool(forKey: Self.includeOtherDownloadsKey)
        let candidates = tracks.filter { track in
            CloudPreparationArchive.hasAudioIdentity(track)
                && !loaded.values.contains(track.id)
                && nativeMusic.checkedPoolIdentities.contains(AnalysisAudioIdentity(track.analysis).key) == false
        }
        // Each recording has at most three lookup names. Five tracks fit the bounded page.
        for start in stride(from: 0, to: candidates.count, by: 5) {
            guard !Task.isCancelled, enabled(), cloudPlaybackIsIdle,
                !nativeMusic.backgrounded, Date() >= nativeMusic.priorityPoolRetryAt else { return }
            let chunk = Array(candidates[start..<min(start + 5, candidates.count)])
            do {
                try await applySharedAnalysisPage(includeOtherDownloads: { includeOther },
                    enabled: enabled, fetch: { try await SharedAnalysisCloud.fetch($0) },
                    priorityTracks: chunk)
            } catch {
                if !Task.isCancelled, !(error is CancellationError) {
                    nativeMusic.priorityPoolRetryAt = max(nativeMusic.priorityPoolRetryAt, Date().addingTimeInterval(300))
                    logAnalysis("Priority pool lookup deferred. " + Self.cloudErrorSummary(error))
                }
                return
            }
            if Task.isCancelled { return }
        }
    }

    private func applySharedAnalysisPage(
        includeOtherDownloads: @escaping () -> Bool, enabled: @escaping () -> Bool,
        fetch: ([String]) async throws -> [String: Data], priorityTracks: [Track]? = nil
    ) async throws {
        let allDownloads = includeOtherDownloads()
        var canReadSharedAnalysis: Bool {
            enabled() && allDownloads == includeOtherDownloads()
                && cloudPlaybackIsIdle && !nativeMusic.closed && !nativeMusic.backgrounded
                && !macSourceTransferActive && nativeMusic.loadOwners.isEmpty && preparingPlayback.isEmpty
        }
        try Task.checkCancellation()
        guard canReadSharedAnalysis, let catalog = musicLibraryCatalog,
            allDownloads ? catalog.onDeviceItemCount > 0 : !catalog.playlists.isEmpty,
            !library.tracks.isEmpty, priorityTracks != nil || Date() >= sharedAnalysisRetryAt else { return }
        let version = musicLibraryCatalogVersion
        let tracks = priorityTracks ?? library.tracks
        let excluding = Set(loaded.values).union(nativeMusic.activeTrackID.map { [$0] } ?? [])
        let root = store.root
        let cursor = root.appendingPathComponent(allDownloads
            ? ".shared-analysis-downloads-offset-v1.json" : ".shared-analysis-offset-v1.json")
        let workGate = playback.core.performanceWorkGate
        let pendingRhythm = PendingSharedRhythm(root: root)
        let (page, retainedRhythm, retainedStructures) = try await cloudFiles.readSharedAnalysis(whileIdle: workGate) { check in
            let start = priorityTracks == nil ? (try? JSONDecoder().decode(Int.self, from: Data(contentsOf: cursor))) ?? 0 : 0
            let page = try SharedAnalysisCatalogue.page(
                tracks: tracks, catalog: catalog, excluding: excluding, start: start,
                includeOtherDownloads: allDownloads, checkWorkAllowed: check
            ) { track in
                let url = CloudPreparationVault.arrangementURL(root: root, trackID: track.id)
                guard let data = try? Data(contentsOf: url),
                    let existing = try? JSONDecoder().decode(ArrangementCache.self, from: data),
                    existing.isUsable(for: track.analysis, context: .init(track: track)),
                    existing.automaticCues != nil,
                    existing.arrangement.isValid(fileEnd: Double(track.analysis.frameCount))
                else { return .missing }
                if PendingSharedArrangement(root: root, track: track).needsOriginal(for: existing) { return .missing }
                return existing.migratedFromVersion == nil ? .current : .migrated
            }
            var retained: [String: Data] = [:]
            for (name, tracks) in page.rhythm {
                try check()
                guard let track = tracks.first, let data = pendingRhythm.read(name),
                      SharedAnalysisCatalogue.decode(data, matching: track) != nil else { continue }
                retained[name] = data
            }
            var checkedStructures = Set<String>()
            var retainedStructures = Set<String>()
            for track in page.structures + page.rhythm.values.flatMap({ $0 }) {
                guard checkedStructures.insert(track.id).inserted else { continue }
                try check()
                if PendingSharedArrangement(root: root, track: track).hasSavedReply {
                    retainedStructures.insert(track.id)
                }
            }
            return (page, retained, retainedStructures)
        }
        try Task.checkCancellation()
        guard canReadSharedAnalysis, version == musicLibraryCatalogVersion else { return }
        var firstSaveError: Error?
        var rhythmAwaitingSave = Set<String>()
        func rememberSaveFailure(_ error: Error) throws {
            try Task.checkCancellation()
            guard !(error is CancellationError), canReadSharedAnalysis, version == musicLibraryCatalogVersion else {
                throw error
            }
            firstSaveError = firstSaveError ?? error
        }

        func saveRhythm(_ payloads: [String: Data], alreadyRetained: Bool) async throws -> Set<String> {
            guard !payloads.isEmpty else { return [] }
            let matches: [String: DeepBeatAnalysis] = try await cloudFiles.readSharedAnalysis(
                whileIdle: workGate
            ) { check in
                var results: [String: DeepBeatAnalysis] = [:]
                for (name, targets) in page.rhythm {
                    guard let payload = payloads[name] else { continue }
                    var verified = false
                    for track in targets {
                        try check()
                        if let result = SharedAnalysisCatalogue.decode(payload, matching: track) {
                            results[track.id] = result
                            verified = true
                        }
                    }
                    if verified && !alreadyRetained {
                        try check()
                        try? pendingRhythm.retain(payload, named: name)
                    }
                }
                return results
            }
            try Task.checkCancellation()
            guard canReadSharedAnalysis, version == musicLibraryCatalogVersion, !matches.isEmpty else { return [] }
            let protected = Set(loaded.values).union(nativeMusic.activeTrackID.map { [$0] } ?? [])
            let oldRevision = library.revision
            do {
                adoptLibrary(try await service.adoptSharedDeepAnalyses(
                    matches, protectedTracks: protected, workGate: workGate))
            } catch {
                try rememberSaveFailure(error)
                rhythmAwaitingSave.formUnion(matches.keys)
                return []
            }
            if library.revision != oldRevision { logAnalysis("Shared catalogue saved deep analysis for playlist tracks.") }
            let completed: [String] = page.rhythm.compactMap { name, targets in
                targets.allSatisfy { track in
                    if let expected = matches[track.id] {
                        return library.track(id: track.id)?.analysis.deepBeatAnalysis == expected
                    }
                    return false
                } ? name : nil
            }
            if !completed.isEmpty {
                await cloudFiles.run {
                    for name in completed {
                        guard !workGate.isProtected else { return }
                        if let data = payloads[name] { pendingRhythm.remove(name, matching: data) }
                    }
                }
            }
            return Set(matches.keys)
        }

        func saveArrangement(for candidate: Track, replies: [String: Data], beforeLookup: Bool) async throws -> Int? {
            try Task.checkCancellation()
            guard canReadSharedAnalysis, version == musicLibraryCatalogVersion else { return nil }
            guard !sharedAnalysisTrackIsProtected(candidate.id), let track = library.track(id: candidate.id) else {
                return nil
            }
            let pending = PendingSharedArrangement(root: root, track: track)
            guard !beforeLookup || !pending.needsRhythm else { return nil }
            let resolved = try await cloudFiles.readSharedAnalysis(whileIdle: workGate) { check in
                try pending.resolve(replies, checkWorkAllowed: check)
            }
            // Resolve and retain the reply before checking whether its rhythm save can proceed.
            guard let result = resolved, !rhythmAwaitingSave.contains(track.id) || !pending.needsRhythm else { return nil }
            try Task.checkCancellation()
            guard canReadSharedAnalysis, version == musicLibraryCatalogVersion else { return nil }
            let saved: ArrangementCache?
            do {
                saved = try await saveSharedArrangement(pending.cache(for: result), track: track) {
                    canReadSharedAnalysis && version == self.musicLibraryCatalogVersion
                        && !self.sharedAnalysisTrackIsProtected(track.id)
                }
            } catch {
                guard !Task.isCancelled, canReadSharedAnalysis, version == musicLibraryCatalogVersion,
                    !sharedAnalysisTrackIsProtected(track.id) else { throw error }
                let fileError = error as? CocoaError
                let waveformPath = track.analysis.waveformReference.map {
                    store.waveformDirectory.appendingPathComponent($0).path
                }
                let missingWaveform = fileError?.code == .fileReadNoSuchFile && waveformPath != nil
                    && fileError?.filePath == waveformPath
                guard error is DamagedWaveformCache || missingWaveform else { throw error }
                // Retry the saved reply after waveform repair.
                return nil
            }
            guard let saved else { return nil }
            try Task.checkCancellation()
            if !pending.needsRhythm, canReadSharedAnalysis, version == musicLibraryCatalogVersion {
                await cloudFiles.run {
                    guard !workGate.isProtected else { return }
                    if beforeLookup && result.version != MusicalStructureAnalyzer.version {
                        pending.removeRecovered(result)
                    } else {
                        pending.remove()
                    }
                }
            }
            return saved.migratedFromVersion ?? MusicalStructureAnalyzer.version
        }

        var candidates = page.structures
        var candidateIDs = Set(candidates.map(\.id))
        func addArrangementsAffectedByRhythm(_ tracks: Set<String>) {
            // A new downbeat can invalidate sections that were current at the start of the page.
            for prior in page.rhythm.values.joined() where tracks.contains(prior.id) {
                if candidateIDs.insert(prior.id).inserted { candidates.append(prior) }
            }
        }

        // Recover replies already on disk before an unrelated network request can wait or fail.
        let recovered = try await saveRhythm(retainedRhythm, alreadyRetained: true)
        addArrangementsAffectedByRhythm(recovered)
        var recoveredVersions: [String: Int] = [:]
        for candidate in candidates where retainedStructures.contains(candidate.id) {
            do {
                if let saved = try await saveArrangement(for: candidate, replies: [:], beforeLookup: true) {
                    recoveredVersions[candidate.id] = saved
                }
            } catch {
                try Task.checkCancellation()
                guard !(error is CancellationError), canReadSharedAnalysis, version == musicLibraryCatalogVersion else {
                    throw error
                }
                // Keep the original reply for the normal save after lookup.
            }
        }
        try Task.checkCancellation()
        guard canReadSharedAnalysis, version == musicLibraryCatalogVersion else { return }
        var requestedNames = page.names.subtracting(retainedRhythm.keys)
        let rhythmWriteFailed = firstSaveError != nil
        if rhythmWriteFailed || !recoveredVersions.isEmpty {
            var needed = rhythmWriteFailed ? [] : Set(page.rhythm.keys)
            for candidate in candidates {
                if rhythmWriteFailed {
                    // A section with complete local rhythm can save without a library write.
                    guard let track = library.track(id: candidate.id),
                        !DeepAnalysisProfile.current.needsAnalysis(after: track.analysis.deepBeatAnalysis)
                    else { continue }
                }
                if let saved = recoveredVersions[candidate.id] {
                    if saved != MusicalStructureAnalyzer.version {
                        needed.insert(SharedTrackArrangement.recordName(for: candidate.analysis))
                    }
                } else {
                    needed.formUnion(SharedTrackArrangement.lookupNames(for: candidate.analysis))
                }
            }
            requestedNames.formIntersection(needed)
        }
        if requestedNames.isEmpty, let firstSaveError { throw firstSaveError }
        let downloaded: [String: Data]
        let lookupSucceeded: Bool
        do {
            downloaded = requestedNames.isEmpty ? [:] : try await fetch(Array(requestedNames))
            lookupSucceeded = true
        } catch {
            try Task.checkCancellation()
            let incomplete = error as? SharedAnalysisCloud.IncompletePage
            let retry = incomplete?.retryAfter ?? (error as? CKError)?.retryAfterSeconds ?? 0
            if priorityTracks != nil { nativeMusic.priorityPoolRetryAt = Date().addingTimeInterval(max(300, retry)) }
            else { sharedAnalysisRetryAt = Date().addingTimeInterval(max(300, retry)) }
            logAnalysis("Shared catalogue lookup could not finish. \(Self.cloudErrorSummary(incomplete?.failure ?? error))")
            guard !(error is CancellationError), (error as? CKError)?.code != .operationCancelled else { return }
            // Keep the cursor on this page. Check each successful reply against the local recording.
            downloaded = incomplete?.payloads ?? [:]
            guard !downloaded.isEmpty || !retainedRhythm.isEmpty || !candidates.isEmpty else { return }
            lookupSucceeded = false
        }
        try Task.checkCancellation()
        guard canReadSharedAnalysis, version == musicLibraryCatalogVersion else { return }
        let delivered = try await saveRhythm(
            downloaded.filter { retainedRhythm[$0.key] == nil }, alreadyRetained: false)
        try Task.checkCancellation()
        guard canReadSharedAnalysis, version == musicLibraryCatalogVersion else { return }
        let payloads = retainedRhythm.merging(downloaded) { saved, _ in saved }
        addArrangementsAffectedByRhythm(delivered)
        for candidate in candidates {
            if let saved = recoveredVersions[candidate.id] {
                let currentName = SharedTrackArrangement.recordName(for: candidate.analysis)
                if saved == MusicalStructureAnalyzer.version || payloads[currentName] == nil { continue }
            }
            do {
                _ = try await saveArrangement(for: candidate, replies: payloads, beforeLookup: false)
            } catch {
                // Save the rest of this page before reporting the failed write.
                try rememberSaveFailure(error)
            }
        }
        try Task.checkCancellation()
        if let firstSaveError { throw firstSaveError }
        guard lookupSucceeded, canReadSharedAnalysis, version == musicLibraryCatalogVersion else { return }
        if priorityTracks != nil {
            nativeMusic.checkedPoolIdentities.formUnion(tracks.map { AnalysisAudioIdentity($0.analysis).key })
            return
        }
        try await cloudFiles.run {
            Result { try JSONEncoder().encode(page.nextIndex).write(to: cursor, options: .atomic) }
        }.get()
        if page.nextIndex == 0 { sharedAnalysisRetryAt = Date().addingTimeInterval(3600) }
    }
}
