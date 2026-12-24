import Foundation
import TDJCore

struct ArrangementCache: Codable, Sendable {
    var version = 1
    var content: String
    var configuration: String
    var context: MusicalStructureContext? = nil
    var arrangement: TrackArrangement
    var automaticCues: [Int: PerformanceCue]? = nil
    var rhythmProfile: String? = nil
    var migratedFromVersion: Int? = nil

    func isCurrent(for analysis: AudioAnalysis, context: MusicalStructureContext) -> Bool {
        migratedFromVersion == nil && isUsable(for: analysis, context: context)
    }

    func isUsable(for analysis: AudioAnalysis, context: MusicalStructureContext) -> Bool {
        !arrangement.sections.isEmpty && version == MusicalStructureAnalyzer.version && content == analysis.contentSHA256
            && configuration == analysis.configurationID && self.context == context
            && rhythmProfile == analysis.acceptedDeepBeatAnalysis?.profile.id
            && (migratedFromVersion == nil || (version == 8 && migratedFromVersion == 6))
    }

    func write(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

extension PerformancePreparation {
    func sectionCueUpdate(
        _ arrangement: TrackArrangement, track: Track, cachedCues: [Int: PerformanceCue]?
    ) -> [Int: PerformanceCue]? {
        guard
            arrangement.sections.contains(where: {
                $0.role != .unknown || $0.behaviour != .sustaining || !$0.name.isEmpty
            })
        else { return nil }
        let trackID = track.id
        let old = self.cues[trackID] ?? [:]
        let prepared = sectionCueTracks?.contains(trackID) == true
        let sections = if let timing = track.timing {
            arrangement.barAlignedPresentation(on: timing, fileEnd: Double(track.analysis.frameCount))?.sections
                ?? arrangement.sections
        } else {
            arrangement.sections
        }
        let reuseCachedCues = old.isEmpty && !prepared && sections == arrangement.sections
        let candidates =
            (reuseCachedCues ? cachedCues : nil)
            ?? SectionCueAllocator.allocate(sections: sections, existing: old, alreadyPrepared: prepared)
        let deleted = traktorCueHistory?[trackID]?.protectedEmptySlots ?? []
        let cues = candidates.filter { old[$0.key] != nil || !deleted.contains($0.key) }
        guard cues != old || !prepared else { return nil }
        return cues
    }
}

struct SectionColourCache {
    let trackID: String
    let timing: BeatTiming
    let fileEnd: Double
    let source: TrackArrangement
    let aligned: ArrangementReadout?
}

struct DeckArrangementRead {
    struct Value: Sendable {
        let cache: ArrangementCache
        let fromSavedReply: Bool
    }

    let source: ArrangementSource
    let load: UUID?
    let context: MusicalStructureContext
    let task: Task<Value?, Never>
}

extension ReplicaModel {
    func sectionColourTiming(deck: DeckID, track: Track) -> BeatTiming? {
        guard pendingNativeSelection[deck] == nil else { return track.timing }
        if editing.contains(deck) { return gridInspectionTiming(deck) }
        guard let fixed = grid(deck) ?? track.grid else { return nil }
        if let playback = waveformTransport(deck) {
            return BeatTiming(fixed: fixed, adaptive: playback.adaptiveMap)
        }
        return BeatTiming(fixed: fixed, adaptive: track.adaptiveMap)
    }

    func sectionColourRanges(deck: DeckID, track: Track, draft: TrackArrangement? = nil) -> [ArrangementSection] {
        sectionPresentation(deck: deck, track: track, draft: draft)?.sections ?? []
    }

    func pendingSectionColourRanges(deck: DeckID, track: Track, timing: BeatTiming?) -> [ArrangementSection] {
        guard let timing else { return [] }
        return sectionReadout(deck: deck, track: track, timing: timing)?.arrangement.sections ?? []
    }

    func sectionPresentation(deck: DeckID, track: Track, draft: TrackArrangement? = nil) -> TrackArrangement? {
        guard let draft else { return sectionReadout(deck: deck, track: track)?.arrangement }
        guard track.arrangementSource != nil, let timing = sectionColourTiming(deck: deck, track: track) else {
            return nil
        }
        return draft.barAlignedPresentation(on: timing, fileEnd: Double(track.analysis.frameCount))
    }

    func sectionReadout(deck: DeckID, track: Track, timing: BeatTiming? = nil) -> ArrangementReadout? {
        guard let source = track.arrangementSource, let arrangement = arrangements[source],
            let timing = timing ?? sectionColourTiming(deck: deck, track: track)
        else { return nil }
        let fileEnd = Double(track.analysis.frameCount)
        if let cached = sectionColourCaches[deck], cached.trackID == track.id, cached.timing == timing,
            cached.fileEnd == fileEnd, cached.source == arrangement
        {
            return cached.aligned
        }
        let aligned = arrangement.barAlignedPresentation(on: timing, fileEnd: fileEnd).map { ArrangementReadout($0) }
        sectionColourCaches[deck] = .init(
            trackID: track.id, timing: timing, fileEnd: fileEnd, source: arrangement, aligned: aligned)
        return aligned
    }

    func arrangementURL(_ id: String) -> URL {
        CloudPreparationVault.arrangementURL(root: store.root, trackID: id)
    }

    nonisolated static func retainedArrangementURL(root: URL, source: ArrangementSource) -> URL {
        let digest = CloudPreparationVault.digest(Data((source.trackID + "|" + source.audio.key).utf8))
        let recovery = root.appendingPathComponent("RecoveryVersions", isDirectory: true)
        return CloudPreparationVault.arrangementURL(root: recovery, trackID: "recording-" + digest)
    }

    nonisolated static func matchingArrangementCache(
        _ data: Data?, source: ArrangementSource
    ) -> ArrangementCache? {
        guard let data, let cache = try? JSONDecoder().decode(ArrangementCache.self, from: data),
            cache.content == source.audio.sha256,
            cache.arrangement.isValid(fileEnd: Double(source.audio.frameCount))
        else { return nil }
        return cache
    }

    nonisolated static func latestArrangementCache(
        _ primary: ArrangementCache?, url: URL, retainedURL: URL?, source: ArrangementSource
    ) -> (cache: ArrangementCache?, retained: Bool) {
        guard let retainedURL,
            let retainedDate = try? retainedURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        else { return (primary, false) }
        if primary != nil, let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
            date > retainedDate
        {
            return (primary, false)
        }
        guard let retained = matchingArrangementCache(try? Data(contentsOf: retainedURL), source: source)
        else { return (primary, false) }
        return (retained, true)
    }

    private func readArrangementCache(track: Track) async -> ArrangementCache? {
        await readArrangement(track: track, allowSavedReply: false)?.cache
    }

    private func readArrangement(track: Track, allowSavedReply: Bool) async -> DeckArrangementRead.Value? {
        guard let source = track.arrangementSource else { return nil }
        let url = arrangementURL(track.id)
        let root = store.root
        let native = track.nativePlaybackIdentity != nil
        return await nativeMusic.arrangementFiles.run {
            let primary = Self.matchingArrangementCache(try? Data(contentsOf: url), source: source)
            let retained = native ? Self.retainedArrangementURL(root: root, source: source) : nil
            let previous = Self.latestArrangementCache(primary, url: url, retainedURL: retained, source: source).cache
            let fallback = previous.map { DeckArrangementRead.Value(cache: $0, fromSavedReply: false) }
            guard allowSavedReply, previous?.isUsable(for: track.analysis, context: .init(track: track)) != true
            else { return fallback }
            let pending = PendingSharedArrangement(root: root, track: track)
            guard let saved = pending.savedReply() else { return fallback }
            var cache = pending.cache(for: saved)
            if let previous {
                cache.arrangement.retainCorrections(from: previous.arrangement)
                guard cache.arrangement.isValid(fileEnd: Double(track.analysis.frameCount)) else { return fallback }
            }
            cache.automaticCues = nil
            return .init(cache: cache, fromSavedReply: true)
        }
    }

    func hasCurrentLibraryArrangement(_ track: Track) async -> Bool {
        await currentLibraryArrangement(track) != nil
    }

    func currentLibraryArrangement(_ track: Track) async -> ArrangementCache? {
        guard let cache = await readArrangementCache(track: track),
            cache.isCurrent(for: track.analysis, context: .init(track: track)), cache.automaticCues != nil
        else { return nil }
        return cache
    }

    func useCachedLibraryArrangement(_ cache: ArrangementCache, track: Track, source: String) {
        AnalysisMeasurement.current?.cacheHit("structureAndCues")
        AnalysisMeasurement.current?.update { $0.source = source }
        showLibraryArrangement(cache, track: track)
    }

    func prepareLibraryArrangement(
        track: Track, source: URL?, allowMusicExport: Bool = false, useSavedSharedReply: @escaping () -> Bool = {
            UserDefaults.standard.bool(forKey: ReplicaModel.useGlobalAnalysisKey)
        }
    ) async throws -> ArrangementCache? {
        guard track.arrangementSource != nil else { return nil }
        let analysis = track.analysis
        let context = MusicalStructureContext(track: track)
        let previous: ArrangementCache?
        do {
            let span = AnalysisMeasurement.begin("structureCacheLookup")
            defer { span?.finish() }
            previous = await readArrangementCache(track: track)
        }
        AnalysisMeasurement.current?.update { $0.structureVersion = MusicalStructureAnalyzer.version }
        try Task.checkCancellation()
        if let previous, previous.isCurrent(for: analysis, context: context), previous.automaticCues != nil {
            useCachedLibraryArrangement(previous, track: track, source: "structureCache")
            return previous
        }
        let usableCache = previous?.isUsable(for: analysis, context: context) == true && previous?.automaticCues != nil
        if let recovered = try await recoverPendingLibraryArrangement(
            track: track, allowMigratedReply: !usableCache, enabled: useSavedSharedReply
        ) {
            useCachedLibraryArrangement(recovered, track: track, source: "savedSharedArrangement")
            return recovered
        }

        var value: TrackArrangement
        if let previous, previous.isCurrent(for: analysis, context: context) {
            AnalysisMeasurement.current?.cacheHit("structure")
            AnalysisMeasurement.current?.update { $0.source = "structureCache" }
            value = previous.arrangement
        } else {
            guard let source else { return nil }
            AnalysisMeasurement.current?.update { $0.source = "structureFresh" }
            let files = nativeMusic.files
            let directory = MusicTemporaryDirectory.source.url(in: store.root)
            let pcm = directory.appendingPathComponent("structure.pcm")
            let result = await withStructurePCM(
                source: source, pcm: pcm, matching: analysis, context: context, files: files,
                allowMusicExport: allowMusicExport)
            switch result {
            case .ready(let arrangement): value = arrangement
            case .failed(let message): throw CoreError.invalidAudio(message)
            case .cancelled: throw CancellationError()
            }
            if let previous { value.retainCorrections(from: previous.arrangement) }
        }

        try Task.checkCancellation()
        guard value.isValid(fileEnd: Double(analysis.frameCount)) else {
            throw CoreError.invalidAudio("Musical structure analysis returned invalid boundaries.")
        }
        let cues = SectionCueAllocator.allocate(sections: value.sections, existing: [:], alreadyPrepared: false)
        let cache = ArrangementCache(
            version: MusicalStructureAnalyzer.version, content: analysis.contentSHA256,
            configuration: analysis.configurationID, context: context, arrangement: value, automaticCues: cues,
            rhythmProfile: analysis.acceptedDeepBeatAnalysis?.profile.id)
        let url = arrangementURL(track.id)
        do {
            let span = AnalysisMeasurement.begin("structurePersistence")
            defer { span?.finish() }
            try await nativeMusic.arrangementFiles.run { Result { try cache.write(to: url) } }.get()
        }
        try Task.checkCancellation()
        showLibraryArrangement(cache, track: track)
        return cache
    }

    private func withStructurePCM(
        source: URL, pcm: URL, matching analysis: AudioAnalysis, context: MusicalStructureContext,
        files: BackgroundFileWork, allowMusicExport: Bool
    ) async -> ArrangementPreparationResult {
        let directory = pcm.deletingLastPathComponent()
        let result: ArrangementPreparationResult
        do {
            try await files.run {
                Result { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
            }.get()
            do {
                let span = AnalysisMeasurement.begin("structurePCM")
                defer { span?.finish() }
                do {
                    try await PCMCache.writeStructurePCM(source: source, destination: pcm, matching: analysis)
                } catch TransportError.nativeSourceChanged where allowMusicExport && source.isFileURL {
                    // The saved identity can belong to Music's lossless export of this file.
                    try Task.checkCancellation()
                    let export = directory.appendingPathComponent("source.caf")
                    try await MusicLibraryAudio.decodeAsset(url: source, destination: export)
                    try await PCMCache.writeStructurePCM(source: export, destination: pcm, matching: analysis)
                }
            }
            do {
                let span = AnalysisMeasurement.begin("structureAnalysis")
                defer { span?.finish() }
                result = await ArrangementPreparationQueue.shared.prepare(
                    pcm: pcm, analysis: analysis, context: context)
            }
        } catch is CancellationError {
            result = .cancelled
        } catch {
            result = .failed(error.localizedDescription)
        }
        await files.run { try? FileManager.default.removeItem(at: directory) }
        return result
    }

    func discardUnloadedArrangement(_ id: String) {
        guard !loaded.values.contains(id) else { return }
        discardArrangements { $0.trackID == id }
    }

    func discardArrangements(where shouldRemove: (ArrangementSource) -> Bool) {
        for source in arrangements.remove(where: shouldRemove) {
            arrangementVersions[source] = nil
            arrangementContexts[source] = nil
            arrangementOrigins[source] = nil
        }
    }

    private func hasLoadedArrangement(_ source: ArrangementSource) -> Bool {
        loaded.contains { deck, id in id == source.trackID && track(deck)?.arrangementSource == source }
    }

    private func arrangementMetadata(for track: Track, source: ArrangementSource) -> Track {
        if let current = library.track(id: track.id), current.arrangementSource == source { return current }
        return track
    }

    private func showLibraryArrangement(_ cache: ArrangementCache, track: Track) {
        guard let source = track.arrangementSource, hasLoadedArrangement(source) else {
            discardUnloadedArrangement(track.id)
            return
        }
        arrangements[source] = cache.arrangement
        arrangementVersions[source] = cache.version
        arrangementOrigins[source] = cache.migratedFromVersion
        arrangementContexts[source] = cache.context
        installSectionCues(cache.arrangement, track: track, cachedCues: cache.automaticCues)
    }

    private func showProvisionalArrangement(_ value: TrackArrangement, source: ArrangementSource) {
        guard !Task.isCancelled, !loadedArrangementIsPaused, arrangements[source] == nil,
            hasLoadedArrangement(source)
        else { return }
        arrangements[source] = value
        arrangementVersions[source] = 1
    }

    func prepareArrangement(
        deck: DeckID, useSavedSharedReply: @escaping @MainActor () -> Bool = {
            UserDefaults.standard.bool(forKey: ReplicaModel.useGlobalAnalysisKey)
        }
    ) async {
        await prepareArrangement(deck: deck, readCache: readArrangement, useSavedSharedReply: useSavedSharedReply)
    }

    func prepareArrangement(
        deck: DeckID, readCache: @escaping @MainActor (Track, Bool) async -> DeckArrangementRead.Value?,
        useSavedSharedReply: @escaping @MainActor () -> Bool
    ) async {
        guard !Task.isCancelled, !nativeMusic.closed, !isPreparingTrack(deck), let track = track(deck),
            let source = track.arrangementSource
        else { return }
        let token = loadIdentity(deck)
        let id = track.id
        let analysis = track.analysis
        let canonical = arrangementMetadata(for: track, source: source)
        let context = MusicalStructureContext(track: canonical)
        if let value = arrangements[source], arrangementVersions[source] == MusicalStructureAnalyzer.version,
            arrangementContexts[source] == context
        {
            installSectionCues(value, track: canonical)
            return
        }
        var requestedTrack = canonical
        var requestedContext = context
        let result: DeckArrangementRead.Value?
        let mounted: Track
        let currentMetadata: Track
        let currentContext: MusicalStructureContext
        while true {
            let read: Task<DeckArrangementRead.Value?, Never>
            if let pending = deckArrangementReads[deck], pending.source == source, pending.load == token,
                pending.context == requestedContext
            {
                read = pending.task
            } else {
                // A waveform update can cancel the view task while the file read waits.
                read = Task { [requestedTrack] in
                    await readCache(requestedTrack, !nativeMusic.backgrounded && useSavedSharedReply())
                }
                deckArrangementReads[deck] = .init(source: source, load: token, context: requestedContext, task: read)
            }
            let reply = await read.value
            if deckArrangementReads[deck]?.task == read { deckArrangementReads[deck] = nil }
            guard !Task.isCancelled, !nativeMusic.closed, !isPreparingTrack(deck),
                loadIdentity(deck) == token, let current = self.track(deck), current.arrangementSource == source
            else { return }
            let metadata = arrangementMetadata(for: current, source: source)
            let alignment = MusicalStructureContext(track: metadata)
            if let reply, reply.fromSavedReply, !reply.cache.isUsable(for: current.analysis, context: alignment) {
                // A grid edit can change alignment while a saved reply waits for the file queue.
                guard alignment != requestedContext, !nativeMusic.backgrounded, useSavedSharedReply() else { return }
                requestedTrack = metadata
                requestedContext = alignment
                continue
            }
            result = reply
            mounted = current
            currentMetadata = metadata
            currentContext = alignment
            break
        }
        if let value = arrangements[source], arrangementVersions[source] == MusicalStructureAnalyzer.version,
            arrangementContexts[source] == currentContext
        {
            installSectionCues(value, track: currentMetadata)
            return
        }
        let old = result?.fromSavedReply == true && (nativeMusic.backgrounded || !useSavedSharedReply())
            ? nil : result?.cache
        if var current = old, current.isUsable(for: mounted.analysis, context: currentContext) {
            if let previous = arrangements[source], previous != current.arrangement {
                current.arrangement.retainCorrections(from: previous)
                guard current.arrangement.isValid(fileEnd: Double(mounted.analysis.frameCount)) else { return }
                current.automaticCues = nil
            }
            showLibraryArrangement(current, track: currentMetadata)
            return
        }
        if arrangements[source] == nil, let old {
            arrangements[source] = old.arrangement
            arrangementContexts[source] = old.context
            arrangementVersions[source] = 1
            arrangementOrigins[source] = old.migratedFromVersion
        }
        guard currentContext == context, !loadedArrangementIsPaused, !analysis.waveform.isEmpty else { return }
        structureAnalyzing.insert(id)
        let task: Task<ArrangementPreparationResult, Never>
        if let pending = arrangementTasks[source], !pending.isCancelled, arrangementTaskContexts[source] == context {
            task = pending
        } else {
            arrangementTasks[source]?.cancel()
            let pcm = BandWaveforms.cacheURL(track: track, store: store)
            let core = playback.core
            let needsPreview = arrangements[source] == nil
            let libraryWork = Array(nativeMusic.analyses.values)
            if !libraryWork.isEmpty { cancelNativeMusicAnalysis() }
            task = Task.detached(priority: .utility) { [weak self] in
                for work in libraryWork { await work.value }
                let playbackIsBusy: @Sendable () -> Bool = {
                    WaveformWork.isPaused(core, scope: .stoppedDecks)
                }
                if needsPreview {
                    do {
                        let preview = try TrackArrangement.waveformArrangement(analysis: analysis, context: context) {
                            try WaveformWork.check(core, scope: .stoppedDecks)
                        }
                        await self?.showProvisionalArrangement(preview, source: source)
                    } catch {
                        return .cancelled
                    }
                }
                guard !Task.isCancelled, !playbackIsBusy() else { return .cancelled }
                let deadline = Date().addingTimeInterval(30)
                while !BandWaveforms.hasCompleteCache(at: pcm, frameCount: analysis.frameCount) {
                    guard !Task.isCancelled, !playbackIsBusy() else { return .cancelled }
                    guard Date() < deadline else {
                        return .failed(
                            "The audio cache is not ready. Reload the track to retry musical structure analysis.")
                    }
                    try? await Task.sleep(for: .milliseconds(250))
                }
                return await ArrangementPreparationQueue.shared.prepare(
                    pcm: pcm, analysis: analysis, context: context, shouldStop: playbackIsBusy)
            }
            arrangementTasks[source] = task
            arrangementTaskContexts[source] = context
        }
        let prepared = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self, !self.hasLoadedArrangement(source) else { return }
                task.cancel()
            }
        }
        let finishedTask = arrangementTasks[source] == task
        if finishedTask {
            arrangementTasks[source] = nil
            arrangementTaskContexts[source] = nil
            if !arrangementTasks.keys.contains(where: { $0.trackID == id }) { structureAnalyzing.remove(id) }
        }
        defer { if finishedTask { startNativeMusicAnalysis() } }
        guard !Task.isCancelled, !task.isCancelled, !loadedArrangementIsPaused, !isPreparingTrack(deck),
            loadIdentity(deck) == token, let current = self.track(deck), current.arrangementSource == source,
            MusicalStructureContext(track: arrangementMetadata(for: current, source: source)) == context
        else { return }
        switch prepared {
        case .ready(var value):
            if let previous = arrangements[source] { value.retainCorrections(from: previous) }
            guard value.isValid(fileEnd: Double(analysis.frameCount)) else {
                status = "Musical structure analysis returned invalid boundaries. Saved preparation is retained."
                return
            }
            arrangements[source] = value
            arrangementVersions[source] = MusicalStructureAnalyzer.version
            arrangementOrigins[source] = nil
            arrangementContexts[source] = context
            persistArrangement(track: current, source: source)
            installSectionCues(value, track: canonical)
        case .failed(let message): status = message
        case .cancelled: break
        }
    }
    var arrangementPlaybackActive: Bool {
        DeckID.primary.contains {
            playbackSnapshot?[$0].phase.active == true || playbackSnapshot?[$0].touchActive == true
        }
    }
    private var loadedArrangementIsPaused: Bool {
        if nativeMusic.closed || nativeMusic.backgrounded || playback.isRecording || playback.recordingFinishing
            || !playWhenReady.isEmpty
        { return true }
        #if os(iOS)
            if playback.s2MicrophoneActive || playback.s3ExtEnabled || playback.s4InputChannels > 0
                || playback.core.previewGeneration != 0 || s2SampleLoad != nil
            { return true }
        #endif
        return WaveformWork.isPaused(playback.core, scope: .stoppedDecks)
    }

    func updateArrangementScheduling(wasPlaying: Bool) {
        let wasPaused = loadedArrangementWasPaused
        loadedArrangementWasPaused = loadedArrangementIsPaused
        if loadedArrangementWasPaused {
            for task in arrangementTasks.values { task.cancel() }
        } else if wasPlaying || wasPaused {
            for deck in DeckID.primary where loaded[deck] != nil {
                Task { [weak self] in await self?.prepareArrangement(deck: deck) }
            }
        }
        if playback.core.performanceWorkGate.isProtected || arrangementPlaybackActive {
            for task in gridDetectionTasks.values { task.cancel() }
        }
    }
    private func installSectionCues(
        _ arrangement: TrackArrangement, track: Track, cachedCues: [Int: PerformanceCue]? = nil
    ) {
        guard let source = track.arrangementSource, library.track(id: track.id)?.arrangementSource == source,
            let cues = performance.sectionCueUpdate(arrangement, track: track, cachedCues: cachedCues)
        else { return }
        let trackID = track.id
        var updated = performance
        updated.cues[trackID] = cues
        if updated.sectionCueTracks == nil { updated.sectionCueTracks = [] }
        updated.sectionCueTracks?.insert(trackID)
        performance = updated
        savePerformance(warmingCuePositionsFor: trackID)
    }
    private func persistArrangement(track: Track, source: ArrangementSource) {
        guard let value = arrangements[source] else { return }
        let trackID = track.id
        let current = library.track(id: trackID)
        let retain = track.nativePlaybackIdentity != nil && current.map { $0.arrangementSource != source } == true
        let url = retain ? Self.retainedArrangementURL(root: store.root, source: source) : arrangementURL(trackID)
        let cache = ArrangementCache(
            version: arrangementVersions[source] ?? 1, content: track.analysis.contentSHA256,
            configuration: track.analysis.configurationID, context: arrangementContexts[source], arrangement: value,
            automaticCues: SectionCueAllocator.allocate(
                sections: value.sections, existing: [:], alreadyPrepared: false),
            rhythmProfile: track.analysis.acceptedDeepBeatAnalysis?.profile.id,
            migratedFromVersion: arrangementOrigins[source]
        )
        let writer = arrangementWriters[url] ?? CoalescingFileWriter<ArrangementCache> { [weak self] finished in
            guard let self, self.arrangementWriters[url] === finished else { return }
            self.arrangementWriters[url] = nil
        }
        arrangementWriters[url] = writer
        writer.enqueue(
            cache,
            write: { try $0.write(to: url) }, reportError: { [weak self] in self?.status = $0 })
    }
    @discardableResult func updateArrangement(_ value: TrackArrangement, deck: DeckID) -> Bool {
        guard let track = track(deck), let source = track.arrangementSource else { return false }
        let end = Double(track.analysis.frameCount)
        guard
            value.sections.allSatisfy({
                $0.start.isFinite && $0.end.isFinite && $0.start >= 0 && $0.end > $0.start && $0.end <= end
            }),
            value.landmarks.allSatisfy({
                $0.frame.isFinite && $0.frame >= 0 && $0.frame <= end
                    && ($0.end.map { $0.isFinite && $0 <= end && $0 >= 0 } ?? true)
            })
        else {
            status = "Keep section boundaries and landmarks inside the track."
            return false
        }
        for landmark in value.landmarks {
            if let finish = landmark.end, finish <= landmark.frame {
                status = "Place the region end after its start."
                return false
            }
        }
        let sorted = value.sections.sorted { $0.start < $1.start }
        guard zip(sorted, sorted.dropFirst()).allSatisfy({ $0.end <= $1.start }) else {
            status = "Keep sections in order without overlap."
            return false
        }
        var corrected = value
        if let end = value.landmarks.first(where: { $0.kind == .musicalEnd && $0.locked && $0.state != .dismissed }) {
            corrected.musicalEnd = end.frame
            corrected.endIsEstimated = false
        }
        corrected.rhythmicEnd =
            value.landmarks.first(where: { $0.kind == .rhythmicEnd && $0.state != .dismissed })?.frame
        guard corrected.isValid(fileEnd: end) else {
            status = "Keep the rhythmic ending before the musical ending."
            return false
        }
        corrected.landmarks.sort { $0.frame < $1.frame }
        corrected.sections = sorted
        corrected.distinguishAdjacentSectionColours()
        arrangements[source] = corrected
        persistArrangement(track: track, source: source)
        installSectionCues(corrected, track: arrangementMetadata(for: track, source: source))
        return true
    }
    func displayedLandmark(_ landmark: ArrangementLandmark, deck: DeckID) -> ArrangementLandmark? {
        guard let track = track(deck), let timing = sectionColourTiming(deck: deck, track: track) else { return landmark }
        return landmark.barAligned(on: timing, within: 0..<Double(track.analysis.frameCount))
    }
    func promoteLandmark(_ landmark: ArrangementLandmark, deck: DeckID) {
        guard let track = track(deck), track.arrangementSource != nil, landmark.state != .dismissed else { return }
        guard let displayed = displayedLandmark(landmark, deck: deck) else {
            status = "Choose a landmark with room for a full bar."
            return
        }
        let cue = PerformanceCue(frame: displayed.frame, loopEnd: displayed.end)
        let lastFrame = Double(track.analysis.frameCount)
        guard cue.fits(before: lastFrame),
            (cue.loopEnd ?? 0) <= lastFrame
        else {
            status = "Keep the landmark inside the track and place a region end after its start."
            return
        }
        guard let slot = (0..<8).first(where: { performance.cues[track.id]?[$0] == nil }) else {
            status = "All hot cue slots are in use."
            return
        }
        performance.cues[track.id, default: [:]][slot] = cue
        savePerformance()
        status = "Added \(landmark.name) to hot cue \(slot+1)."
    }
    func arrangementStatus(deck: DeckID, prepareBars: Int = 32) -> ArrangementStatus? {
        guard let track = track(deck), let arrangement = arrangements[track] else { return nil }
        let state = playbackSnapshot?[deck]
        let reliable =
            track.preparation.gridIsManual || track.preparation.gridLocked || track.analysis.tempoConfidence >= 0.6
        return arrangement.status(
            frame: state?.sourceFrame ?? 0, continuingFrame: state?.continuingFrame,
            fileEnd: Double(track.analysis.frameCount), sampleRate: track.analysis.sampleRate,
            timing: state?.timing ?? timing(deck), reliableGrid: reliable, playing: state?.phase == .playing,
            rate: (state?.performanceRate ?? 1) * (state?.speed ?? 1), loop: state?.loopEnabled ?? false,
            slip: state?.fluxEnabled ?? false, prepareBars: prepareBars)
    }
    func arrangementAudible(deck: DeckID) -> Bool {
        guard let snapshot = playbackSnapshot else { return false }
        let state = snapshot[deck]
        let cross = deck == .a ? 1 - snapshot.crossfader : snapshot.crossfader
        return state.mixer.volume > 0.05 && state.mixer.gain > 0.01 && snapshot.masterGain > 0.01 && cross > 0.05
    }
}

#if os(macOS)
public enum OfflineArrangementPreparation {
    public static func analyze(
        source: URL, pcm: URL, analysis: AudioAnalysis, context: MusicalStructureContext
    ) async throws -> TrackArrangement {
        try await PCMCache.writeStructurePCM(source: source, destination: pcm, matching: analysis)
        let result = await AnalysisExecution.$offlineBatch.withValue(true) {
            await ArrangementPreparationQueue.shared.prepare(pcm: pcm, analysis: analysis, context: context)
        }
        switch result {
        case .ready(let arrangement): return arrangement
        case .cancelled: throw CancellationError()
        case .failed(let message): throw CoreError.invalidAudio(message)
        }
    }

    public static func saved(_ data: Data, matching track: Track) -> TrackArrangement? {
        guard let cache = try? JSONDecoder().decode(ArrangementCache.self, from: data),
            cache.isCurrent(for: track.analysis, context: .init(track: track)),
            cache.automaticCues != nil
        else { return nil }
        return cache.arrangement
    }
}
#endif

enum ArrangementPreparationResult: Sendable {
    case ready(TrackArrangement)
    case failed(String)
    case cancelled
}

/// Serial preparation keeps two deck loads from running classifiers together.
private actor ArrangementPreparationQueue {
    static let shared = ArrangementPreparationQueue()
    func prepare(pcm: URL, analysis: AudioAnalysis, context: MusicalStructureContext,
                 shouldStop: @escaping @Sendable () -> Bool = { false }) async
        -> ArrangementPreparationResult
    {
        let cancellation = VocalInferenceCancellation(shouldStop: shouldStop)
        return await withTaskCancellationHandler {
            do {
                try Task.checkCancellation()
                let features = try MusicalStructureAnalyzer.analyze(
                    pcm: pcm, analysis: analysis, checkCancellation: cancellation.check)
                var phrases = [VocalPhrase]()
                if features.filter({ ($0.vocal ?? 0) >= 0.3 }).count >= 3 {
                    guard let model = VocalPhraseRecognizer.bundledModel else {
                        return .failed("The offline vocal model is missing. Reinstall the app to restore it.")
                    }
                    phrases = try VocalPhraseRecognizer.phrases(
                        pcm: pcm, analysis: analysis, model: model, cancellation: cancellation)
                    let prepared = try VocalPhraseRecognizer.refine(
                        pcm: pcm, analysis: analysis, features: features, context: context, initial: phrases,
                        model: model, cancellation: cancellation)
                    return .ready(prepared.arrangement)
                }
                try cancellation.check()
                return .ready(
                    TrackArrangement.prepare(
                        analysis: analysis, features: features, context: context, vocalPhrases: phrases))
            } catch is CancellationError { return .cancelled } catch {
                return .failed("Musical structure analysis failed: \(error.localizedDescription)")
            }
        } onCancel: {
            cancellation.cancel()
        }
    }
}
