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
    let aligned: TrackArrangement?
}

struct DeckArrangementRead {
    let trackID: String
    let load: UUID?
    let audio: AnalysisAudioIdentity
    let task: Task<ArrangementCache?, Never>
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

    func sectionPresentation(deck: DeckID, track: Track, draft: TrackArrangement? = nil) -> TrackArrangement? {
        guard let timing = sectionColourTiming(deck: deck, track: track),
            let arrangement = draft ?? arrangements[track.id]
        else { return nil }
        let fileEnd = Double(track.analysis.frameCount)
        if draft != nil { return arrangement.barAlignedPresentation(on: timing, fileEnd: fileEnd) }
        if let cached = sectionColourCaches[deck], cached.trackID == track.id, cached.timing == timing,
            cached.fileEnd == fileEnd, cached.source == arrangement
        {
            return cached.aligned
        }
        let aligned = arrangement.barAlignedPresentation(on: timing, fileEnd: fileEnd)
        sectionColourCaches[deck] = .init(
            trackID: track.id, timing: timing, fileEnd: fileEnd, source: arrangement, aligned: aligned)
        return aligned
    }

    func arrangementURL(_ id: String) -> URL {
        CloudPreparationVault.arrangementURL(root: store.root, trackID: id)
    }
    private func readArrangementCache(track: Track) async -> ArrangementCache? {
        let url = arrangementURL(track.id)
        let analysis = track.analysis
        return await nativeMusic.arrangementFiles.run {
            guard let data = try? Data(contentsOf: url),
                let cache = try? JSONDecoder().decode(ArrangementCache.self, from: data),
                cache.content == analysis.contentSHA256,
                cache.arrangement.isValid(fileEnd: Double(analysis.frameCount))
            else { return nil }
            return cache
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
        track: Track, source: URL?, useSavedSharedReply: @escaping () -> Bool = {
            UserDefaults.standard.bool(forKey: ReplicaModel.useGlobalAnalysisKey)
        }
    ) async throws -> ArrangementCache? {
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
        if !usableCache, let recovered = try await recoverPendingLibraryArrangement(track: track, enabled: useSavedSharedReply) {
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
            let directory = store.root.appendingPathComponent(".native-source-" + UUID().uuidString, isDirectory: true)
            let pcm = directory.appendingPathComponent("structure.pcm")
            let result = await withStructurePCM(
                source: source, pcm: pcm, matching: analysis, context: context, files: files)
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
        files: BackgroundFileWork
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
                try await PCMCache.writeStructurePCM(source: source, destination: pcm, matching: analysis)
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
        guard arrangementVersions[id] != nil, !loaded.values.contains(id) else { return }
        arrangements[id] = nil
        arrangementVersions[id] = nil
        arrangementContexts[id] = nil
        arrangementOrigins[id] = nil
    }

    private func showLibraryArrangement(_ cache: ArrangementCache, track: Track) {
        guard loaded.values.contains(track.id) else {
            discardUnloadedArrangement(track.id)
            return
        }
        arrangements[track.id] = cache.arrangement
        arrangementVersions[track.id] = cache.version
        arrangementOrigins[track.id] = cache.migratedFromVersion
        arrangementContexts[track.id] = cache.context
        installSectionCues(cache.arrangement, track: track, cachedCues: cache.automaticCues)
    }

    private func showProvisionalArrangement(_ value: TrackArrangement, trackID: String) {
        guard !Task.isCancelled, !loadedArrangementIsPaused, arrangements[trackID] == nil,
            loaded.values.contains(trackID)
        else { return }
        arrangements[trackID] = value
        arrangementVersions[trackID] = 1
    }

    func prepareArrangement(deck: DeckID) async {
        await prepareArrangement(deck: deck, readCache: readArrangementCache)
    }

    func prepareArrangement(deck: DeckID, readCache: @escaping @MainActor (Track) async -> ArrangementCache?) async {
        guard !Task.isCancelled, !nativeMusic.closed, !isPreparingTrack(deck), let track = track(deck) else {
            return
        }
        let token = loadIdentity(deck)
        let id = track.id
        let analysis = track.analysis
        let canonical = library.track(id: id) ?? track
        let context = MusicalStructureContext(track: canonical)
        if let value = arrangements[id], arrangementVersions[id] == MusicalStructureAnalyzer.version,
            arrangementContexts[id] == context
        {
            installSectionCues(value, track: canonical)
            return
        }
        let audio = AnalysisAudioIdentity(analysis)
        let read: Task<ArrangementCache?, Never>
        if let pending = deckArrangementReads[deck], pending.trackID == id, pending.load == token,
            pending.audio == audio
        {
            read = pending.task
        } else {
            // A waveform update can cancel the view task while the file read waits.
            read = Task { await readCache(track) }
            deckArrangementReads[deck] = .init(trackID: id, load: token, audio: audio, task: read)
        }
        let old = await read.value
        if deckArrangementReads[deck]?.task == read { deckArrangementReads[deck] = nil }
        guard !Task.isCancelled, !nativeMusic.closed, !isPreparingTrack(deck),
            loaded[deck] == id, loadIdentity(deck) == token,
            self.track(deck).map({ AnalysisAudioIdentity($0.analysis) }) == audio
        else { return }
        if arrangements[id] == nil, let old {
            arrangements[id] = old.arrangement
            arrangementContexts[id] = old.context
            arrangementVersions[id] = old.isUsable(for: analysis, context: context) ? old.version : 1
            arrangementOrigins[id] = old.migratedFromVersion
        }
        if arrangementVersions[id] == MusicalStructureAnalyzer.version, arrangementContexts[id] == context,
            let value = arrangements[id]
        {
            installSectionCues(value, track: canonical, cachedCues: old?.automaticCues)
            return
        }
        guard !loadedArrangementIsPaused, !analysis.waveform.isEmpty else { return }
        structureAnalyzing.insert(id)
        let task: Task<ArrangementPreparationResult, Never>
        if let pending = arrangementTasks[id], !pending.isCancelled, arrangementTaskContexts[id] == context {
            task = pending
        } else {
            arrangementTasks[id]?.cancel()
            let pcm = BandWaveforms.cacheURL(track: track, store: store)
            let core = playback.core
            let needsPreview = arrangements[id] == nil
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
                        await self?.showProvisionalArrangement(preview, trackID: id)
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
            arrangementTasks[id] = task
            arrangementTaskContexts[id] = context
        }
        let result = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self, !self.loaded.values.contains(id) else { return }
                task.cancel()
            }
        }
        let finishedTask = arrangementTasks[id] == task
        if finishedTask {
            arrangementTasks[id] = nil
            arrangementTaskContexts[id] = nil
            structureAnalyzing.remove(id)
        }
        defer { if finishedTask { startNativeMusicAnalysis() } }
        guard !Task.isCancelled, !task.isCancelled, !loadedArrangementIsPaused, loaded[deck] == id,
            !isPreparingTrack(deck), loadIdentity(deck) == token,
            self.track(deck).map({ MusicalStructureContext(track: library.track(id: $0.id) ?? $0) }) == context
        else { return }
        switch result {
        case .ready(var value):
            if let previous = arrangements[id] { value.retainCorrections(from: previous) }
            guard value.isValid(fileEnd: Double(analysis.frameCount)) else {
                status = "Musical structure analysis returned invalid boundaries. Saved preparation is retained."
                return
            }
            arrangements[id] = value
            arrangementVersions[id] = MusicalStructureAnalyzer.version
            arrangementOrigins[id] = nil
            arrangementContexts[id] = context
            persistArrangement(trackID: id)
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
        guard let cues = performance.sectionCueUpdate(arrangement, track: track, cachedCues: cachedCues) else { return }
        let trackID = track.id
        var updated = performance
        updated.cues[trackID] = cues
        if updated.sectionCueTracks == nil { updated.sectionCueTracks = [] }
        updated.sectionCueTracks?.insert(trackID)
        performance = updated
        savePerformance(warmingCuePositionsFor: trackID)
    }
    func persistArrangement(trackID: String) {
        guard let value = arrangements[trackID],
            let track = DeckID.primary.compactMap({ self.track($0) }).first(where: { $0.id == trackID })
        else { return }
        let url = arrangementURL(trackID)
        let cache = ArrangementCache(
            version: arrangementVersions[trackID] ?? 1, content: track.analysis.contentSHA256,
            configuration: track.analysis.configurationID, context: arrangementContexts[trackID], arrangement: value,
            automaticCues: SectionCueAllocator.allocate(
                sections: value.sections, existing: [:], alreadyPrepared: false),
            rhythmProfile: track.analysis.acceptedDeepBeatAnalysis?.profile.id,
            migratedFromVersion: arrangementOrigins[trackID]
        )
        let writer = arrangementWriters[trackID] ?? CoalescingFileWriter<ArrangementCache>()
        arrangementWriters[trackID] = writer
        writer.enqueue(
            cache,
            write: { try $0.write(to: url) }, reportError: { [weak self] in self?.status = $0 })
    }
    @discardableResult func updateArrangement(_ value: TrackArrangement, deck: DeckID) -> Bool {
        guard let track = track(deck) else { return false }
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
        arrangements[track.id] = corrected
        persistArrangement(trackID: track.id)
        installSectionCues(corrected, track: library.track(id: track.id) ?? track)
        return true
    }
    func displayedLandmark(_ landmark: ArrangementLandmark, deck: DeckID) -> ArrangementLandmark? {
        guard let track = track(deck), let timing = sectionColourTiming(deck: deck, track: track) else { return landmark }
        return landmark.barAligned(on: timing, within: 0..<Double(track.analysis.frameCount))
    }
    func promoteLandmark(_ landmark: ArrangementLandmark, deck: DeckID) {
        guard let track = track(deck), landmark.state != .dismissed else { return }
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
        guard let track = track(deck), let arrangement = arrangements[track.id] else { return nil }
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
