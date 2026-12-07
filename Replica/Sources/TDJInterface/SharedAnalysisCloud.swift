import CloudKit
import Foundation
import TDJCore
import os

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
                        if case .failure(let error) = result, (error as? CKError)?.code != .partialFailure {
                            throw error
                        }
                        let collected = replies.withLock { $0 }
                        var payloads: [String: Data] = [:]
                        for name in names {
                            guard let reply = collected[name] else {
                                try result.get()
                                continue
                            }
                            do {
                                payloads[name] = try reply.get()
                            } catch let error as CKError where error.code == .unknownItem {
                                continue
                            }
                        }
                        return payloads
                    })
                }
                database.add(operation)
            }
        } onCancel: {
            operation.cancel()
        }
    }
}

extension ReplicaModel {
    static let useGlobalAnalysisKey = "useGlobalAnalysis"
    static let contributeGlobalAnalysisKey = "contributeGlobalAnalysis"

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

    func checkSharedAnalysisCatalogue() async throws {
        guard UserDefaults.standard.bool(forKey: Self.useGlobalAnalysisKey),
            let catalog = musicLibraryCatalog,
            Date() >= sharedAnalysisRetryAt, cloudPlaybackIsIdle else { return }

        if Date() >= sharedAnalysisNextRefresh {
            sharedAnalysisChecked.removeAll()
            sharedArrangementCurrent.removeAll()
            sharedAnalysisNextRefresh = Date().addingTimeInterval(3600)
        }
        let version = musicLibraryCatalogVersion
        let tracks = library.tracks
        let excluding = Set(loaded.values).union(nativeMusic.activeTrackID.map { [$0] } ?? [])
        let checked = sharedAnalysisChecked
        let current = sharedArrangementCurrent
        let root = store.root
        let (targets, structures, cached) = await cloudFiles.run {
            () -> ([String: [Track]], [String: [Track]], Set<String>) in
            let rhythm = SharedAnalysisCatalogue.targets(
                tracks: tracks, catalog: catalog, excluding: excluding, checked: checked)
            guard rhythm.count < SharedAnalysisCatalogue.batchSize else {
                return (rhythm, [:], Set<String>())
            }
            let selected = SharedAnalysisCatalogue.targets(
                tracks: tracks, catalog: catalog, excluding: excluding.union(current), checked: checked,
                limit: SharedAnalysisCatalogue.batchSize - rhythm.count
            ) { SharedTrackArrangement.recordName(for: $0.analysis) }

            var cached = Set<String>()
            let pending = selected.compactMapValues { candidates -> [Track]? in
                let missing = candidates.filter { track in
                    let url = CloudPreparationVault.arrangementURL(root: root, trackID: track.id)
                    guard let data = try? Data(contentsOf: url),
                        let existing = try? JSONDecoder().decode(ArrangementCache.self, from: data),
                        existing.isCurrent(for: track.analysis, context: .init(title: track.title, genre: track.genre)),
                        existing.automaticCues != nil,
                        existing.arrangement.isValid(fileEnd: Double(track.analysis.frameCount))
                    else { return true }
                    cached.insert(track.id)
                    return false
                }
                return missing.isEmpty ? nil : missing
            }
            return (rhythm, pending, cached)
        }
        try Task.checkCancellation()
        guard cloudPlaybackIsIdle, version == musicLibraryCatalogVersion else { return }
        sharedArrangementCurrent.formUnion(cached)
        let names = Array(targets.keys) + Array(structures.keys)
        guard !names.isEmpty else {
            if cached.isEmpty { sharedAnalysisRetryAt = Date().addingTimeInterval(300) }
            return
        }

        let payloads: [String: Data]
        do {
            payloads = try await SharedAnalysisCloud.fetch(names)
        } catch {
            try Task.checkCancellation()
            let retry = (error as? CKError)?.retryAfterSeconds ?? 0
            sharedAnalysisRetryAt = Date().addingTimeInterval(max(300, retry))
            logAnalysis("Shared catalogue lookup could not finish. \(Self.cloudErrorSummary(error))")
            return
        }
        let (matches, arrangements) = await cloudFiles.run {
            var results: [String: DeepBeatAnalysis] = [:]
            var arrangements: [String: SharedTrackArrangement] = [:]
            for (name, payload) in payloads {
                if let tracks = targets[name] {
                    for track in tracks {
                        results[track.id] = SharedAnalysisCatalogue.decode(payload, matching: track)
                    }
                } else if let incoming = try? SharedTrackArrangement.decode(payload), incoming.recordName == name {
                    arrangements[name] = incoming
                }
            }
            return (results, arrangements)
        }
        try Task.checkCancellation()
        guard UserDefaults.standard.bool(forKey: Self.useGlobalAnalysisKey),
            cloudPlaybackIsIdle, version == musicLibraryCatalogVersion, nativeMusic.loadOwners.isEmpty,
            preparingPlayback.isEmpty else { return }

        let protected = Set(loaded.values).union(nativeMusic.activeTrackID.map { [$0] } ?? [])
        if !matches.isEmpty {
            let oldRevision = library.revision
            adoptLibrary(try await service.adoptDeepAnalyses(matches, protectedTracks: protected, onlyMissing: true))
            if library.revision != oldRevision { logAnalysis("Shared catalogue saved deep analysis for playlist tracks.") }
        }
        for (name, tracks) in targets where !tracks.contains(where: { protected.contains($0.id) }) {
            sharedAnalysisChecked.insert(name)
        }
        for (name, candidates) in structures {
            guard !candidates.contains(where: { protected.contains($0.id) }) else { continue }
            if let incoming = arrangements[name] {
                for candidate in candidates {
                    try Task.checkCancellation()
                    guard UserDefaults.standard.bool(forKey: Self.useGlobalAnalysisKey),
                        cloudPlaybackIsIdle, version == musicLibraryCatalogVersion, nativeMusic.loadOwners.isEmpty,
                        preparingPlayback.isEmpty, let track = library.track(id: candidate.id), incoming.matches(track)
                    else { continue }
                    let cache = ArrangementCache(
                        version: incoming.version, content: track.analysis.contentSHA256,
                        configuration: track.analysis.configurationID, context: .init(title: track.title, genre: track.genre),
                        arrangement: incoming.arrangement, automaticCues: [:],
                        rhythmProfile: track.analysis.acceptedDeepBeatAnalysis?.profile.id)
                    try await saveSharedArrangement(cache, track: track)
                }
            }
            sharedAnalysisChecked.insert(name)
        }
    }
}
