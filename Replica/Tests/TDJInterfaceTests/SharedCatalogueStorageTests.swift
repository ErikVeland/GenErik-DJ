#if os(macOS)
    import Foundation
    import Testing

    @testable import TDJCore
    @testable import TDJInterface

    @Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_RHYTHM_RECOVERY_FIXTURE"] != nil))
    @MainActor func sharedCatalogueRecoversInterruptedRhythmSaveOffline() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["TDJ_RHYTHM_RECOVERY_FIXTURE"])
        let archive = URL(fileURLWithPath: path, isDirectory: true)
        let catalogue = try JSONDecoder().decode(MusicLibraryCatalog.self,
            from: Data(contentsOf: archive.appendingPathComponent("catalog.json")))
        let files = FileManager.default
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        let fixture = try WorkspaceStore(root: root.appendingPathComponent("Source"))
        try files.copyItem(at: archive.appendingPathComponent("library.json"), to: fixture.libraryURL)
        try files.copyItem(at: archive.appendingPathComponent("Waveforms"), to: fixture.waveformDirectory)
        let store = try WorkspaceStore(root: root.appendingPathComponent("Replay"))
        let replies = archive.appendingPathComponent("Replies")
        func readReply(_ name: String) -> Data? {
            try? Data(contentsOf: replies.appendingPathComponent(name + ".payload"))
        }
        var baseline = LibrarySnapshot()
        var sectionReplies: [String: Data] = [:]
        var rhythmReplies: [String: Data] = [:]
        for track in try fixture.load(includeWaveforms: false).tracks {
            guard DeepAnalysisProfile.current.needsAnalysis(after: track.analysis.deepBeatAnalysis),
                  track.musicLibrarySources?.contains(where: catalogue.containsPlaylistDownload) == true,
                  let reference = track.analysis.waveformReference,
                  FileManager.default.fileExists(atPath: fixture.waveformDirectory.appendingPathComponent(reference).path)
            else { continue }
            let rhythm = SharedAnalysisCatalogue.recordName(for: track.analysis)
            guard rhythmReplies[rhythm] == nil, let data = readReply(rhythm),
                  SharedAnalysisCatalogue.decode(data, matching: track) != nil else { continue }
            let structures = Dictionary(uniqueKeysWithValues: SharedTrackArrangement.lookupNames(for: track.analysis)
                .compactMap { name in readReply(name).map { (name, $0) } })
            guard SharedTrackArrangement.resolve(structures, for: track) != nil else { continue }
            baseline.tracks.append(try fixture.hydrate(track))
            sectionReplies.merge(structures) { prior, _ in prior }
            rhythmReplies[rhythm] = data
            if rhythmReplies.count == 5 { break }
        }
        try #require(baseline.tracks.count == 5)
        let mismatch = try #require(baseline.tracks.last)
        let mismatchName = SharedAnalysisCatalogue.recordName(for: mismatch.analysis)
        let verified = try #require(baseline.tracks.first)
        let otherRhythm = try #require(rhythmReplies[SharedAnalysisCatalogue.recordName(for: verified.analysis)])
        rhythmReplies[mismatchName] = otherRhythm
        try store.save(baseline)
        let first = try ReplicaModel(root: store.root, playback: PlaybackController(offline: true), automaticTraktorSources: [])
        first.musicLibraryCatalog = catalogue
        let blocked = first.arrangementURL(verified.id)
        let cursor = store.root.appendingPathComponent(".shared-analysis-offset-v1.json")
        try files.createDirectory(at: blocked, withIntermediateDirectories: true)
        let started = Date()
        await #expect(throws: CocoaError.self) {
            try await first.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
                sectionReplies.filter { names.contains($0.key) }
            }
        }
        #expect(!files.fileExists(atPath: cursor.path))
        #expect(first.sharedAnalysisRetryAt >= started.addingTimeInterval(300))
        for track in baseline.tracks.dropFirst() {
            let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: first.arrangementURL(track.id)))
            #expect(saved.isUsable(for: track.analysis, context: .init(track: track)))
            #expect(saved.automaticCues != nil)
        }
        try files.removeItem(at: blocked)
        first.sharedAnalysisRetryAt = .distantPast
        try await first.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
            sectionReplies.filter { names.contains($0.key) }
        }

        let backup = store.root.appendingPathComponent("library-test-backup.json")
        try files.moveItem(at: store.libraryURL, to: backup)
        try files.createDirectory(at: store.libraryURL, withIntermediateDirectories: false)
        first.sharedAnalysisRetryAt = .distantPast
        await #expect(throws: CocoaError.self) {
            try await first.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
                try #require(Set(rhythmReplies.keys).isSubset(of: Set(names)))
                return rhythmReplies
            }
        }
        try files.removeItem(at: store.libraryURL)
        try files.moveItem(at: backup, to: store.libraryURL)
        await first.finishForShutdown()

        let pending = PendingSharedRhythm(root: store.root)
        let acceptedNames = Set(rhythmReplies.keys).subtracting([mismatchName])
        #expect(pending.read(mismatchName) == nil)
        for name in acceptedNames { #expect(pending.read(name) == rhythmReplies[name]) }
        for track in baseline.tracks where acceptedNames.contains(SharedAnalysisCatalogue.recordName(for: track.analysis)) {
            try #require(PendingSharedArrangement(root: store.root, track: track).hasSavedReply)
            try files.removeItem(at: CloudPreparationVault.arrangementURL(root: store.root, trackID: track.id))
        }
        let libraryBytes = try Data(contentsOf: store.libraryURL)
        let cursorBeforeRecovery = try? Data(contentsOf: cursor)
        let recovered = try ReplicaModel(root: store.root, playback: PlaybackController(offline: true), automaticTraktorSources: [])
        recovered.musicLibraryCatalog = catalogue
        let recoveryStarted = ContinuousClock.now
        try await recovered.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
            #expect(acceptedNames.isDisjoint(with: names))
            let saved = try store.load(includeWaveforms: false)
            let restored = baseline.tracks.filter { track in
                let name = SharedAnalysisCatalogue.recordName(for: track.analysis)
                guard acceptedNames.contains(name), let data = rhythmReplies[name],
                    let expected = SharedAnalysisCatalogue.decode(data, matching: track)
                else { return false }
                return saved.track(id: track.id)?.analysis.deepBeatAnalysis == expected
            }
            let playable = restored.filter { track in
                guard let current = saved.track(id: track.id),
                    let data = try? Data(contentsOf: CloudPreparationVault.arrangementURL(root: store.root, trackID: track.id)),
                    let cache = try? JSONDecoder().decode(ArrangementCache.self, from: data)
                else { return false }
                return cache.isUsable(for: current.analysis, context: .init(track: current))
                    && cache.automaticCues?.isEmpty == false
            }
            print("Retained rhythm readback before lookup expected=\(acceptedNames.count) saved=\(restored.count) "
                + "playable=\(playable.count) elapsed=\(recoveryStarted.duration(to: .now))")
            #expect(restored.count == acceptedNames.count)
            #expect(playable.count == acceptedNames.count)
            throw URLError(.notConnectedToInternet)
        }
        await recovered.finishForShutdown()

        #expect(try Data(contentsOf: store.libraryURL) == libraryBytes)
        #expect((try? Data(contentsOf: cursor)) == cursorBeforeRecovery)
        let reopened = try store.load()
        for before in baseline.tracks {
            let after = try #require(reopened.track(id: before.id))
            if before.id == mismatch.id {
                #expect(DeepAnalysisProfile.current.needsAnalysis(after: after.analysis.deepBeatAnalysis))
                continue
            }
            let name = SharedAnalysisCatalogue.recordName(for: before.analysis)
            let data = try #require(rhythmReplies[name])
            let expected = try #require(SharedAnalysisCatalogue.decode(data, matching: before))
            #expect(after.analysis.deepBeatAnalysis == expected)
            #expect(expected.coveredFrames == after.analysis.frameCount)
            #expect(!before.analysis.waveform.isEmpty)
            #expect(after.analysis.waveform == before.analysis.waveform)
            #expect(after.preparation.correctedKey == before.preparation.correctedKey)
            if before.preparation.gridIsManual || before.preparation.gridLocked { #expect(after.grid == before.grid) }
            let arrangement = try JSONDecoder().decode(ArrangementCache.self,
                from: Data(contentsOf: CloudPreparationVault.arrangementURL(root: store.root, trackID: after.id)))
            #expect(arrangement.isUsable(for: after.analysis, context: .init(track: after)))
            #expect(arrangement.automaticCues != nil)
            #expect(pending.read(name) == nil)
        }
    }

    /// Use saved replies in a temporary library. Keep the audit away from Music assets.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["TDJ_POOL_STORAGE_FIXTURE"] != nil))
    @MainActor func sharedCatalogueStorageReplay() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["TDJ_POOL_STORAGE_FIXTURE"])
        let fixture = URL(fileURLWithPath: path, isDirectory: true)
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        let store = try WorkspaceStore(root: root)
        try files.copyItem(at: fixture.appendingPathComponent("library.json"), to: store.libraryURL)
        let waves = fixture.appendingPathComponent("Waveforms").resolvingSymlinksInPath()
        let includesWaves = files.fileExists(atPath: waves.path)
        if includesWaves { try files.copyItem(at: waves, to: store.waveformDirectory) }
        let original = try store.load(includeWaveforms: false)
        try #require(!original.tracks.isEmpty)
        let catalog = try JSONDecoder().decode(
            MusicLibraryCatalog.self, from: Data(contentsOf: fixture.appendingPathComponent("catalog.json")))
        let available = Set(try files.contentsOfDirectory(atPath: path))
        func reply(_ name: String) throws -> Data? {
            let file = name + ".payload"
            guard available.contains(file) else { return nil }
            return try Data(contentsOf: fixture.appendingPathComponent(file))
        }

        let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
        model.musicLibraryCatalog = catalog
        let cursor = root.appendingPathComponent(".shared-analysis-offset-v1.json")
        let sectionsFirst = ProcessInfo.processInfo.environment["TDJ_POOL_SECTIONS_FIRST"] == "1"
        let partial = ProcessInfo.processInfo.environment["TDJ_POOL_PARTIAL"] == "1"
        var pages = 0
        var retries = 0
        func scan(_ model: ReplicaModel, prefix: String?) async throws {
            var start = 0
            model.sharedAnalysisRetryAt = .distantPast
            repeat {
                let before = partial ? (try? Data(contentsOf: cursor)) : nil
                var retry = false
                for attempt in 0...1 {
                    try await model.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) { names in
                        try #require(names.count <= SharedAnalysisCatalogue.batchSize)
                        guard let prefix else { return [:] }
                        var replies: [String: Data] = [:]
                        for name in names where prefix.isEmpty || name.hasPrefix(prefix) { replies[name] = try reply(name) }
                        guard partial, attempt == 0, replies.count > 1, let delayed = replies.keys.min() else { return replies }
                        retry = true
                        return try sharedCatalogueTestReplies(for: names, payloads: replies, delaying: delayed)
                    }
                    guard attempt == 0, retry else { break }
                    try #require((try? Data(contentsOf: cursor)) == before)
                    try #require(model.sharedAnalysisRetryAt > Date())
                    model.sharedAnalysisRetryAt = .distantPast
                    retries += 1
                }
                let next = try JSONDecoder().decode(Int.self, from: Data(contentsOf: cursor))
                try #require(next == 0 || (next > start && next < original.tracks.count))
                start = next
                pages += 1
            } while start != 0
        }
        if sectionsFirst {
            try await scan(model, prefix: "structure-")
            var expected = 0, retained = 0
            for track in model.library.tracks {
                let pending = PendingSharedArrangement(root: root, track: track)
                guard DeepAnalysisProfile.current.needsAnalysis(after: track.analysis.deepBeatAnalysis),
                    track.musicLibrarySources?.contains(where: catalog.containsPlaylistDownload) == true,
                    SharedTrackArrangement.lookupNames(for: track.analysis).contains(where: {
                        available.contains($0 + ".payload")
                    })
                else { continue }
                expected += 1
                if pending.hasSavedReply { retained += 1 }
            }
            print("Original arrangement replies expected=\(expected) retained=\(retained)")
            #expect(retained == expected)
            try await scan(model, prefix: "deep-")
        } else {
            try await scan(model, prefix: "")
        }
        if partial {
            try #require(retries > 0)
            print("Temporary record failures=\(retries)")
        }
        await model.finishForShutdown()

        var repaired = Set<String>()
        let repairs = fixture.appendingPathComponent("RepairedWaveforms")
        if files.fileExists(atPath: repairs.path) {
            let tracks = try store.load(includeWaveforms: false).tracks
            let references = Set(tracks.compactMap { $0.analysis.waveformReference })
            try files.createDirectory(at: store.waveformDirectory, withIntermediateDirectories: true)
            for name in try files.contentsOfDirectory(atPath: repairs.path) where name.hasSuffix(".tdjwave") {
                try #require(references.contains(name))
                let destination = store.waveformDirectory.appendingPathComponent(name)
                try files.copyItem(at: repairs.appendingPathComponent(name), to: destination)
                repaired.insert(name)
            }
            try #require(!repaired.isEmpty)
            if sectionsFirst {
                let pending = root.appendingPathComponent(".shared-analysis-pending")
                let waiting = try files.contentsOfDirectory(atPath: pending.path)
                try #require(!waiting.isEmpty && tracks.allSatisfy { $0.analysis.deepBeatAnalysis != nil })
                let retry = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
                retry.musicLibraryCatalog = catalog
                let libraryRecovery = ProcessInfo.processInfo.environment["TDJ_POOL_REPAIR_LIBRARY"] == "1"
                if libraryRecovery || ProcessInfo.processInfo.environment["TDJ_POOL_REPAIR_OFFLINE"] == "1" {
                    let index = try #require(tracks.firstIndex { track in
                        let prefix = CloudPreparationVault.digest(Data(track.id.utf8)) + "."
                        return waiting.contains { $0.hasPrefix(prefix) }
                    })
                    let position = try JSONEncoder().encode(index)
                    try position.write(to: cursor, options: .atomic)
                    let track = tracks[index]
                    let names = SharedTrackArrangement.lookupNames(for: track.analysis)
                    if ProcessInfo.processInfo.environment["TDJ_POOL_CORRUPT_RECOVERY_WAVEFORM"] == "1" {
                        let reference = try #require(track.analysis.waveformReference)
                        let wave = store.waveformDirectory.appendingPathComponent(reference)
                        let verified = try Data(contentsOf: wave)
                        _ = try store.hydrate(track)
                        var damaged = verified
                        damaged[damaged.startIndex + 40] ^= 1
                        try damaged.write(to: wave, options: .atomic)
                        let arrangement = retry.arrangementURL(track.id)
                        let original = try Data(contentsOf: arrangement)
                        try await retry.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) {
                            requested in
                            #expect(requested.contains(where: names.contains))
                            return [:]
                        }
                        #expect(try Data(contentsOf: cursor) != position)
                        #expect(try Data(contentsOf: arrangement) == original)
                        #expect(try Data(contentsOf: wave) == damaged)
                        #expect(try files.contentsOfDirectory(atPath: pending.path).sorted() == waiting.sorted())
                        try verified.write(to: wave, options: .atomic)
                        try position.write(to: cursor, options: .atomic)
                        retry.sharedAnalysisRetryAt = .distantPast
                        print("Damaged waveform deferred index=\(index) pending=\(waiting.count)")
                    }
                    if libraryRecovery {
                        let retryAt = Date().addingTimeInterval(300)
                        retry.sharedAnalysisRetryAt = retryAt
                        retry.libraryAnalysisOwner = UUID()
                        retry.nativeMusic.activeTrackID = track.id
                        let saved = try await retry.prepareLibraryArrangement(
                            track: track, source: nil, useSavedSharedReply: { true })
                        try #require(saved != nil)
                        #expect(retry.sharedAnalysisRetryAt == retryAt)
                        retry.libraryAnalysisOwner = nil
                        retry.nativeMusic.activeTrackID = nil
                    } else {
                        try await retry.checkSharedAnalysisCatalogue(includeOtherDownloads: { false }, enabled: { true }) {
                            requested in
                            #expect(requested.contains(where: names.contains))
                            throw URLError(.notConnectedToInternet)
                        }
                        #expect(retry.sharedAnalysisRetryAt > Date())
                    }
                    #expect(try Data(contentsOf: cursor) == position)
                    let remaining = try files.contentsOfDirectory(atPath: pending.path)
                    #expect(remaining.count < waiting.count)
                    let path = libraryRecovery ? "Local library repair" : "Offline repair"
                    print("\(path) index=\(index) remaining=\(remaining.count)")
                    try Data("0".utf8).write(to: cursor, options: .atomic)
                }
                try await scan(retry, prefix: nil)
                await retry.finishForShutdown()
                #expect(try files.contentsOfDirectory(atPath: pending.path).isEmpty)
                print("Waveform repair pending=\(waiting.count) restored=\(repaired.count) newReplies=0")
            }
        }

        let output = root.appendingPathComponent("audit")
        try await DeviceAnalysisAudit.run(root: root, catalog: .init(items: [], playlists: []), output: output)
        let flags = try JSONDecoder().decode(
            [String: [String]].self, from: Data(contentsOf: output.appendingPathComponent("stored.json")))
        let reopened = try store.load(includeWaveforms: false)
        try #require(reopened.tracks.count == original.tracks.count)
        let deck = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
        var adopted = 0, upgraded = 0, retainedOlder = 0, existing = 0, sections = 0, cues = 0
        for before in original.tracks {
            let after = try #require(reopened.track(id: before.id))
            let issues = try #require(flags[after.id])
            let deep = try #require(after.analysis.deepBeatAnalysis)
            let previous = before.analysis.deepBeatAnalysis
            if let previous, !DeepAnalysisProfile.current.needsAnalysis(after: previous) {
                #expect(deep == previous)
                existing += 1
            } else {
                let data = try #require(try reply(SharedAnalysisCatalogue.recordName(for: before.analysis)))
                #expect(SharedAnalysisCatalogue.decode(data, matching: before) == deep)
                if previous == nil {
                    adopted += 1
                } else if deep == previous {
                    retainedOlder += 1
                } else {
                    upgraded += 1
                }
            }
            #expect(deep.coveredFrames == after.analysis.frameCount)
            #expect(after.preparation.correctedKey == before.preparation.correctedKey)
            if before.preparation.gridLocked || before.preparation.gridIsManual { #expect(after.grid == before.grid) }
            if includesWaves || after.analysis.waveformReference.map(repaired.contains) == true {
                #expect(!issues.contains("waveform"))
            }
            let names = SharedTrackArrangement.lookupNames(for: after.analysis)
            if names.contains(where: { available.contains($0 + ".payload") }) {
                let saved = try JSONDecoder().decode(
                    ArrangementCache.self, from: Data(contentsOf: model.arrangementURL(after.id)))
                let usable = saved.isUsable(for: after.analysis, context: .init(track: after))
                var direct: [String: Data] = [:]
                for name in names { direct[name] = try reply(name) }
                let expected = try #require(SharedTrackArrangement.resolve(direct, for: after))
                #expect(saved.arrangement == expected.arrangement)
                #expect(saved.automaticCues == SectionCueAllocator.allocate(
                    sections: expected.arrangement.sections, existing: [:], alreadyPrepared: false))
                print("Stored timing id=\(after.id) gridChanged=\(before.grid != after.grid) usable=\(usable) "
                    + "sections=\(saved.arrangement.sections.count) cues=\(saved.automaticCues?.count ?? 0)")
                #expect(usable)
                #expect(!issues.contains("structureOrCues"))
                #expect(!issues.contains("cueImportFailed"))
                deck.loaded[.a] = after.id
                if after.traktorPreparation != nil {
                    try deck.performance.installTraktorCues(for: after)
                } else if let grid = after.grid {
                    deck.synchronizeGridCue(trackID: after.id, grid: grid)
                }
                await deck.prepareArrangement(deck: .a)
                #expect(deck.arrangements[after] == saved.arrangement)
                let slots = deck.performance.cues[after.id] ?? [:]
                let actionable = slots.filter { slot, cue in
                    (0..<8).contains(slot) && cue.category != .grid && cue.fits(before: Double(after.analysis.frameCount))
                }
                print("Stored deck id=\(after.id) slots=\(slots.count) actionable=\(actionable.count)")
                #expect(issues.contains("noActionableCue") == actionable.isEmpty)
                if actionable.isEmpty {
                    let timing = try #require(after.timing)
                    let aligned = try #require(saved.arrangement.barAlignedPresentation(
                        on: timing, fileEnd: Double(after.analysis.frameCount)))
                    let marker = try #require(slots.values.first)
                    let boundary = try #require(aligned.sections.first)
                    #expect(slots.count == 1 && marker.category == .grid)
                    #expect(saved.automaticCues?.count == 1 && saved.arrangement.sections.count == 1)
                    #expect(aligned.sections.count == 1 && abs(marker.frame - boundary.start) < 1)
                }
                deck.loaded[.a] = nil
                deck.discardUnloadedArrangement(after.id)
                if !issues.contains("structureOrCues") { sections += 1 }
                if !issues.contains("noActionableCue") { cues += 1 }
            }
            print("Stored track id=\(after.id) issues=\(issues.joined(separator: ","))")
        }
        await deck.finishForShutdown()
        print("Stored replay pages=\(pages) adopted=\(adopted) upgraded=\(upgraded) retainedOlder=\(retainedOlder) existing=\(existing) "
            + "sections=\(sections) cues=\(cues) waves=\(includesWaves)")
    }
#endif
