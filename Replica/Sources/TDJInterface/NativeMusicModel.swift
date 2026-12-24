import Foundation
import TDJCore

@MainActor final class NativeMusicSessionState {
    var startupCloudRetry: Task<Void, Never>?
    var manualResumeRetry: Task<Void, Never>?
    var checkedStartupCloud = false
    var wanted = false
    // Successful exact checks, including definitive misses, are scoped to this run.
    var checkedPoolIdentities = Set<String>()
    var priorityPoolRetryAt = Date.distantPast
    var deferredDeepTracks = Set<String>()
    var deferredWaveformTracks = Set<String>()
    var activeTrackID: String?
    var closed = false
    var analysisCatalogVersion: UInt64?
    var finishedWithDeepCapability: Bool?
    var finishedAnalysis: (catalogVersion: UInt64, libraryRevision: Int)?
    var backgrounded = false
    var conditions = LibraryAnalysisConditions.initial
    var activePass: NativeMusicAnalysisQueue.Pass?
    var waitingForStructure: (catalogVersion: UInt64, libraryRevision: Int)?
    var backgroundRun: (id: UUID, report: (Int, Int) -> Void, systemProgress: ((Double) -> Void)?)?
    var analysisWorkFraction = 0.0
    var completedAnalysisJobs: [NativeMusicAnalysisQueue.Pass: Set<String>] = [:]
    var matchedAnalysisJobs: [String: String] = [:]
    var analysisReviews: [String: String] = [:]
    var analysisChecked = 0
    var analysisTotal = 0
    var analyses: [UUID: Task<Void, Never>] = [:]
    var loadOwners: [DeckID: UUID] = [:]
    // Keep the last selection if the load starts and stops between two touch events.
    var lastSelection: [DeckID: UUID] = [:]
    var loads: [UUID: Task<Void, Never>] = [:]
    var rootLoads: [UUID: Task<Void, Never>] = [:]
    var measurements: [AnalysisMeasurement.Record] = []
    var droppedMeasurements = 0
    var measurementLogUnavailable = false
    func resumeAnalysis(catalogVersion: UInt64) {
        if analysisCatalogVersion != catalogVersion || finishedAnalysis != nil {
            completedAnalysisJobs.removeAll()
            matchedAnalysisJobs.removeAll()
            analysisReviews.removeAll()
        }
        if analysisCatalogVersion != catalogVersion {
            checkedPoolIdentities.removeAll()
        }
        finishedAnalysis = nil
        analysisCatalogVersion = catalogVersion
    }

    /**
     * Keeps fallback load lookups independent of catalogue and coverage scans.
     */
    let loadLookup = BackgroundFileWork(label: "org.generikdj.native-music-load-lookup")
    /**
     * Opens and releases fallback playback files independently of library work.
     */
    let loadFiles = BackgroundFileWork(label: "org.generikdj.native-music-load-files")
    let analysisProjection = BackgroundFileWork(label: "org.generikdj.native-music-analysis-index")
    let files = BackgroundFileWork(label: "org.generikdj.native-music-files")
    var waveformIndexes = WaveformIndexes.shared
    // Keep saved sections in write order. A deck can read them while other library files are busy.
    let arrangementFiles = BackgroundFileWork(label: "org.generikdj.saved-arrangements")
}

@MainActor private final class NativeMusicLoadAttempt { var failure: Error? }

/**
 * Keeps only the newest waiting snapshot from a progressive waveform decode.
 */
@MainActor struct NativeWaveformPreviewDelivery {
    let continuation: AsyncStream<AudioAnalysis>.Continuation
    private let reader: Task<Void, Never>

    init(publish: @escaping @MainActor @Sendable (AudioAnalysis) -> Void) {
        let (values, continuation) = AsyncStream<AudioAnalysis>.makeStream(bufferingPolicy: .bufferingNewest(1))
        self.continuation = continuation
        reader = Task {
            for await value in values {
                guard !Task.isCancelled else { return }
                publish(value)
            }
        }
    }

    /**
     * Discards waiting snapshots before the full waveform can replace the preview.
     */
    func finish() {
        reader.cancel()
        continuation.finish()
    }
}

private struct NativeSourceOpening: Sendable {
    typealias Playback = (source: PreparedMusicLibraryAudio, opening: NativePlaybackOpening)
    let stages: [NativeLoadStage]
    let result: Result<Playback?, Error>

    static func start(_ item: MusicLibraryItem, provider: any ConcurrentMusicPlaybackSource) async -> Self {
        var stages = [NativeLoadStage("providerRequested")]
        do {
            try Task.checkCancellation()
            guard let source = try await provider.playbackSource(item) else {
                return Self(stages: stages, result: .success(nil))
            }
            stages.append(NativeLoadStage("sourceResolved"))
            let playback = try await open(item, source: source)
            stages.append(NativeLoadStage("openingWorkerResumed"))
            return Self(stages: stages, result: .success(playback))
        } catch {
            return Self(stages: stages, result: .failure(error))
        }
    }

    static func open(_ item: MusicLibraryItem, source: PreparedMusicLibraryAudio) async throws -> Playback {
        let opening = try await NativePlaybackOpening.open(url: source.url, sourceIdentity: item.source.id) {
            if source.temporary { try? FileManager.default.removeItem(at: source.url) }
        }
        return (source, opening)
    }
}

/**
 * Keeps decoded opening bins separate from the saved waveform.
 */
struct OpeningWaveformPreview {
    let bins: [WaveformBin]
    let frames: Int64
    let configuration: String

    func displayTrack(from track: Track) -> Track {
        var display = track
        display.analysis = track.analysis.replacingWaveform(
            bins, configurationID: configuration, frameCount: track.analysis.frameCount, decodedFrames: frames)
        display.analysis.waveformReference = nil
        return display
    }
}

extension NativePlaybackOpening {
    func matchesFullWaveformClock(_ saved: AudioAnalysis) -> Bool {
        analysis.frameCount == saved.frameCount && analysis.sampleRate == saved.sampleRate
            && analysis.channelCount == saved.channelCount
    }

    /**
     * Returns the opening bins in the saved waveform's frame and bin units.
     */
    func waveformOnSameClock(as saved: AudioAnalysis) -> OpeningWaveformPreview? {
        guard analysis.sampleRate == saved.sampleRate, analysis.waveformFramesPerBin == saved.waveformFramesPerBin,
            let frames = analysis.waveformDecodedFrames, frames > 0, frames <= saved.frameCount,
            !analysis.waveform.isEmpty
        else { return nil }
        return .init(bins: analysis.waveform, frames: frames, configuration: analysis.configurationID)
    }
}

private enum LibraryMatchingSource: String {
    case traktorBoth = "traktor"
    case traktorGrid, traktorKey, saved, fresh, failed

    init(reusing track: Track) {
        let originalGrid = track.traktorPreparation?.normalized.grid
        let usesTraktorGrid = originalGrid != nil && originalGrid == track.grid
        let usesTraktorKey = track.keyDecision.authority == .traktor
        self =
            switch (usesTraktorGrid, usesTraktorKey) {
            case (true, true): .traktorBoth
            case (true, false): .traktorGrid
            case (false, true): .traktorKey
            case (false, false): .saved
            }
    }
}

extension ReplicaModel {
    public func loadLibraryEntry(_ entry: LibraryBrowserEntry, deck: DeckID, revealImmediately: Bool = false) {
        #if os(iOS)
            if revealImmediately {
                logAnalysis("Browser load input: deck \(deck.rawValue.uppercased()), \(entry.title), available \(entry.canLoad), display \(controlDisplay[deck].phase), transport \(String(describing: playback.core.deckPhase(deck))).")
            }
        #endif
        if !libraryDeckCanLoad(deck) {
            status = "Deck \(deck.rawValue.uppercased()) is playing. Loading is limited to off-air decks."
            return
        }
        guard entry.canLoad else {
            status = entry.nativeItem?.availability.message ?? MusicLibraryError.missingAudio.localizedDescription
            return
        }
        if let item = entry.nativeItem, item.isOnDevice {
            loadNativeMusic(item, deck: deck, revealImmediately: revealImmediately)
        } else if let track = entry.track, track.nativeLibraryOnly != true {
            load(trackID: track.id, deck: deck, nativeMetadata: entry.nativeItem.map { .init(item: $0) }, revealImmediately: revealImmediately)
        } else if let item = entry.nativeItem {
            loadNativeMusic(item, deck: deck, revealImmediately: revealImmediately)
        } else if let track = entry.track {
            load(trackID: track.id, deck: deck, revealImmediately: revealImmediately)
        }
    }

    public func openNativeMusicLibrary() async {
        guard !nativeMusic.closed else { return }
        nativeMusic.wanted = true
        if analysisProgress == nil {
            analysisProgress = .init(done: 0, total: 0, title: "Reading local music catalogue…", isLibraryAnalysis: true)
        }
        await refreshMusicLibrary()
        guard !Task.isCancelled else { return }
        if let version = nativeMusic.analysisCatalogVersion, version != musicLibraryCatalogVersion {
            cancelNativeMusicAnalysis()
        }
        startNativeMusicAnalysis()
    }

    var libraryAnalysisNeedsWork: Bool {
        let state = nativeMusic
        return !state.closed && state.wanted
            && (state.finishedAnalysis?.catalogVersion != musicLibraryCatalogVersion
                || state.finishedAnalysis?.libraryRevision != library.revision
                || !state.deferredWaveformTracks.subtracting(Set(loaded.values)).isEmpty
                || !state.deferredDeepTracks.subtracting(Set(loaded.values)).isEmpty)
    }

    var libraryAnalysisCanResume: Bool {
        libraryAnalysisOwner == nil && libraryAnalysisNeedsWork
    }

    enum LibraryAnalysisResumeResult: Equatable {
        case needsEndConfirmation, waitingForStoppedDecks, requested
    }

    func requestLibraryAnalysisResume(confirmEndPerformance: Bool = false) -> LibraryAnalysisResumeResult {
        logAnalysis("Library analysis Resume tapped. Confirmed performance end: \(confirmEndPerformance).")
        if storeAccess.hasActivePerformance {
            guard confirmEndPerformance else { return .needsEndConfirmation }
            guard canEndPerformance else { return .waitingForStoppedDecks }
            endPerformance()
            guard !storeAccess.hasActivePerformance else { return .waitingForStoppedDecks }
        }
        guard libraryAnalysisPlaybackIsIdle else { return .waitingForStoppedDecks }
        // An automatic start may already have begun during End Performance.
        guard libraryAnalysisOwner == nil, libraryAnalysisNeedsWork else { return .requested }
        requestManualLibraryAnalysisStart()
        return .requested
    }

    private func publishManualResumeWaiting(_ message: String) {
        let prior = analysisProgress?.isLibraryAnalysis == true ? analysisProgress : nil
        let progress = PreparationImportProgress(done: prior?.done ?? 0, total: prior?.total ?? 0,
            message: message, title: "Library analysis", isLibraryAnalysis: true)
        if progress != analysisProgress {
            analysisProgress = progress
            if prior?.message != message { logAnalysis("Library analysis Resume: \(message)") }
        }
    }

    private var manualResumeWaitReason: String {
        let state = nativeMusic
        if state.waitingForStructure != nil, let message = state.conditions.pauseMessage { return message }
        if !state.loadOwners.isEmpty || !preparingPlayback.isEmpty { return "Waiting for deck load to finish." }
        if deckAnalysisIsRunning || !structureAnalyzing.isEmpty { return "Waiting for deck analysis to finish." }
        if macSourceTransferActive { return "Waiting for Mac analysis transfer." }
        if importing || musicLibraryRefreshing { return "Waiting for library refresh." }
        if musicLibraryCatalog == nil && musicLibraryError == nil { return "Waiting for the Music catalogue." }
        if cloudBusy && !cloudSyncIsAutomatic { return "Waiting for cloud sync to finish." }
        #if os(iOS) && !targetEnvironment(simulator)
            if !state.checkedStartupCloud { return "Checking saved cloud analysis first." }
        #endif
        if !state.analyses.isEmpty { return "Waiting for the previous analysis task to stop." }
        return "Preparing the analysis queue."
    }

    private func requestManualLibraryAnalysisStart() {
        let state = nativeMusic
        publishManualResumeWaiting(manualResumeWaitReason)
        startNativeMusicAnalysis()
        guard libraryAnalysisOwner == nil, libraryAnalysisNeedsWork,
            state.manualResumeRetry == nil else { return }
        // Resume is a queued request, not a silent one-shot attempt. Do not compete with playback.
        state.manualResumeRetry = Task { [weak self] in
            defer { self?.nativeMusic.manualResumeRetry = nil }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self, !self.nativeMusic.closed, !self.nativeMusic.backgrounded,
                    self.libraryAnalysisOwner == nil, self.libraryAnalysisNeedsWork,
                    self.libraryAnalysisPlaybackIsIdle else { return }
                self.publishManualResumeWaiting(self.manualResumeWaitReason)
                if self.manualResumeWaitReason == "Waiting for the Music catalogue." {
                    await self.openNativeMusicLibrary()
                } else {
                    self.startNativeMusicAnalysis()
                }
                if self.nativeMusic.waitingForStructure != nil && self.nativeMusic.conditions.pauseMessage != nil {
                    // The existing power and thermal observer restarts the queue when conditions recover.
                    return
                }
            }
        }
    }

    func setLibraryAnalysisBackgrounded(_ backgrounded: Bool) {
        nativeMusic.backgrounded = backgrounded
        if !backgrounded && AnalysisExecution.supportsAcceleration {
            nativeMusic.finishedAnalysis = nil
            nativeMusic.completedAnalysisJobs[.deep] = nil
        }
        // Restart with CPU-only analysis when the app enters the background.
        if backgrounded {
            cancelNativeMusicAnalysis()
            macSourceTransferWork?.cancel()
        }
    }

    func beginBackgroundLibraryAnalysis(
        systemProgress: ((Double) -> Void)? = nil, report: @escaping (Int, Int) -> Void
    ) -> UUID? {
        let state = nativeMusic
        guard !state.closed, state.backgroundRun == nil, !arrangementPlaybackActive, libraryAnalysisPlaybackIsIdle
        else { return nil }
        let id = UUID()
        state.backgroundRun = (id, report, systemProgress)
        if libraryAnalysisOwner != nil || musicLibraryRefreshing { systemProgress?(state.analysisWorkFraction) }
        report(state.analysisChecked, state.analysisTotal)
        return id
    }

    func runBackgroundLibraryAnalysis(_ id: UUID) async -> Bool {
        let state = nativeMusic
        guard state.backgroundRun?.id == id, !Task.isCancelled else { return false }
        if musicLibraryCatalog == nil, musicLibraryError == nil {
            await openNativeMusicLibrary()
        } else {
            state.wanted = true
            startNativeMusicAnalysis()
        }
        while !Task.isCancelled, state.backgroundRun?.id == id, let task = state.analyses.values.first {
            await task.value
        }
        return !Task.isCancelled && !state.closed && state.backgroundRun?.id == id && !libraryAnalysisNeedsWork
    }

    func endBackgroundLibraryAnalysis(_ id: UUID) {
        guard nativeMusic.backgroundRun?.id == id else { return }
        nativeMusic.backgroundRun = nil
        if nativeMusic.backgrounded { cancelNativeMusicAnalysis() }
    }

    func reportLibraryWork(_ fraction: Double) {
        let state = nativeMusic
        guard fraction > state.analysisWorkFraction else { return }
        state.analysisWorkFraction = fraction
        state.backgroundRun?.systemProgress?(fraction)
    }

    private func libraryWorkObserver(
        token: UUID, checked: Int, range: ClosedRange<Double>
    ) -> (@Sendable (Double) -> Void)? {
        guard nativeMusic.backgroundRun?.systemProgress != nil else { return nil }
        return { [weak self] fraction in
            Task { @MainActor in
                guard let self, self.libraryAnalysisOwner == token, self.nativeMusic.analysisChecked == checked
                else { return }
                self.reportLibraryWork(range.lowerBound + (range.upperBound - range.lowerBound) * fraction)
            }
        }
    }

    func cancelNativeMusicAnalysis() {
        guard let owner = libraryAnalysisOwner else { return }
        nativeMusic.analyses[owner]?.cancel()
        libraryAnalysisOwner = nil
        musicLibraryProgress = ""
        if let progress = analysisProgress {
            analysisProgress = .init(
                done: progress.done, total: progress.total,
                message: progress.total > 0 ? "Paused at \(progress.done) of \(progress.total)" : nil,
                title: progress.total > 0 ? progress.title : "Analysis paused",
                isLibraryAnalysis: true)
        }
    }

    public func startNativeMusicAnalysis() {
        startNativeMusicAnalysis(useSavedSharedReply: { UserDefaults.standard.bool(forKey: Self.useGlobalAnalysisKey) })
    }

    func startNativeMusicAnalysis(useSavedSharedReply: @escaping () -> Bool) {
        let state = nativeMusic
        #if os(iOS) && !targetEnvironment(simulator)
            if state.wanted, !state.closed, !state.checkedStartupCloud {
                guard !musicLibraryRefreshing, musicLibraryCatalog != nil || musicLibraryError != nil else { return }
                if storeAccess.hasActivePerformance {
                    analysisProgress?.title = "Analysis paused during performance. Use End Performance in the mixer to resume."
                    return
                }
                if !cloudBusy, Date() >= automaticCloudRetryAt, !state.backgrounded {
                    startCloudSync(automatic: true)
                }
                if !cloudBusy, state.startupCloudRetry == nil {
                    state.startupCloudRetry = Task { [weak self] in
                        try? await Task.sleep(for: .seconds(3))
                        state.startupCloudRetry = nil
                        guard let self, !state.closed, !self.cloudBusy, !state.checkedStartupCloud else { return }
                        if !self.storeAccess.hasActivePerformance {
                            state.checkedStartupCloud = true
                            self.analysisProgress?.title = "Waiting for local analysis"
                        }
                        self.startNativeMusicAnalysis()
                    }
                }
                let title = cloudBusy ? cloudStatus : "Checking whether iCloud sync can start…"
                if analysisProgress?.isLibraryAnalysis == true, analysisProgress?.title != title {
                    analysisProgress?.title = title
                }
                return
            }
        #endif
        guard state.wanted, !state.closed, !macSourceTransferActive, !arrangementPlaybackActive, libraryAnalysisPlaybackIsIdle,
            !deckAnalysisIsRunning, structureAnalyzing.isEmpty, !cloudBusy || cloudSyncIsAutomatic,
            !state.backgrounded || (state.backgroundRun != nil && libraryAnalysisPlaybackIsIdle),
            !importing, !musicLibraryRefreshing, libraryAnalysisOwner == nil, state.analyses.isEmpty,
            state.loadOwners.isEmpty, preparingPlayback.isEmpty,
            musicLibraryCatalog != nil || musicLibraryError != nil
        else { return }
        let version = musicLibraryCatalogVersion
        let deepCapable = AnalysisExecution.supportsAcceleration && !state.backgrounded
        if let finished = state.finishedAnalysis, finished.catalogVersion == version,
            state.finishedWithDeepCapability == deepCapable,
            finished.libraryRevision == library.revision,
            state.deferredDeepTracks.subtracting(Set(loaded.values)).isEmpty,
            state.deferredWaveformTracks.subtracting(Set(loaded.values)).isEmpty
        {
            if analysisProgress?.total == 0, musicLibraryError == nil { analysisProgress = nil }
            return
        }

        if let waiting = state.waitingForStructure, waiting.catalogVersion == version,
            waiting.libraryRevision == library.revision, let message = state.conditions.pauseMessage
        {
            analysisProgress?.message = message
            return
        }
        state.waitingForStructure = nil
        let token = UUID()
        var priorityTracks = Set(loaded.values)
        if let trackID = ProcessInfo.processInfo.environment["GENERIK_DJ_ANALYSIS_PRIORITY_TRACK"] {
            priorityTracks.insert(trackID)
        }
        let queue = NativeMusicAnalysisQueue(
            catalog: musicLibraryCatalog ?? .init(items: [], playlists: []), tracks: library.tracks,
            loaded: priorityTracks, mediaDirectory: store.mediaDirectory, worker: state.analysisProjection,
            includeDeep: deepCapable)
        state.resumeAnalysis(catalogVersion: version)
        libraryAnalysisOwner = token
        analysisProgress = .init(done: 0, total: 0, title: "Preparing the analysis queue…", isLibraryAnalysis: true)
        state.analysisChecked = 0
        state.analysisTotal = 0
        if state.analysisWorkFraction >= 0.032 {
            state.analysisWorkFraction = 0
            state.backgroundRun?.systemProgress?(0)
        }
        state.analyses[token] = Task(priority: .background) { [weak self] in
            guard let self else {
                await queue.finish()
                state.analyses[token] = nil
                return
            }
            defer {
                state.analyses[token] = nil
                state.activePass = nil
                state.activeTrackID = nil
                if libraryAnalysisOwner == token {
                    libraryAnalysisOwner = nil
                    musicLibraryProgress = ""
                }
                let conditionsRecovered = state.waitingForStructure != nil && state.conditions.pauseMessage == nil
                if Task.isCancelled || conditionsRecovered, libraryAnalysisOwner == nil {
                    startNativeMusicAnalysis(useSavedSharedReply: useSavedSharedReply)
                }
            }
            await removeStaleNativeSources()
            guard !Task.isCancelled, libraryAnalysisOwner == token else {
                await queue.finish()
                return
            }
            reportLibraryWork(0.032)
            let batches = await queue.prepare(
                progress: libraryWorkObserver(token: token, checked: 0, range: 0.032...0.06))
            guard !Task.isCancelled, libraryAnalysisOwner == token else {
                await queue.finish()
                return
            }
            let count = batches.filter { $0.pass == .matching }.reduce(0) { $0 + $1.range.count }
            let total = batches.reduce(0) { $0 + $1.range.count }
            state.analysisTotal = total
            state.backgroundRun?.report(0, total)
            reportLibraryWork(0.06)
            if count > 0 { logAnalysis("Analysis queue: \(count) songs") }
            if let mixes = batches.first(where: { $0.isMix }) {
                logAnalysis(
                    "Checking \(mixes.range.count) mixes over 19 minutes after all ordinary-track analysis passes."
                )
            }
            var matched = state.matchedAnalysisJobs
            var review = state.analysisReviews
            defer {
                state.matchedAnalysisJobs = matched
                state.analysisReviews = review
            }
            var stoppedEarly = false
            batches: for batch in batches {
                let pass = batch.pass
                let resumed = await queue.begin(batch, completed: state.completedAnalysisJobs[pass] ?? [])
                guard !Task.isCancelled, libraryAnalysisOwner == token else { break }
                state.activePass = pass
                let batchCount = batch.range.count
                let passStart = state.analysisChecked
                state.analysisChecked += resumed
                if resumed == batchCount { continue }
                let title = batch.title
                var matchingCounts: [LibraryMatchingSource: Int] = [:]
                @MainActor func logMatchingSummary() {
                    logAnalysis(
                        "\(batch.isMix ? "Mixes over 19 min · " : "")Pass 1 summary \(state.analysisChecked - passStart) of \(batchCount) · "
                            + "resumed \(resumed), Traktor both \(matchingCounts[.traktorBoth, default: 0]), "
                            + "grid only \(matchingCounts[.traktorGrid, default: 0]), "
                            + "key only \(matchingCounts[.traktorKey, default: 0]), "
                            + "saved GenErik \(matchingCounts[.saved, default: 0]), "
                            + "fresh analysis \(matchingCounts[.fresh, default: 0]), "
                            + "failed \(matchingCounts[.failed, default: 0])")
                }
                defer { if pass == .matching { logMatchingSummary() } }
                analysisProgress = .init(
                    done: resumed, total: batchCount, title: title, isLibraryAnalysis: true)
                if resumed > 0 { logAnalysis("Resuming \(title) at \(resumed) of \(batchCount).") }
                // Check the exact cloud identity only for a genuine missing
                // result, never sweep an entire batch before useful work can run.
                guard !Task.isCancelled, libraryAnalysisOwner == token else { break }
                while let job = await queue.next() {
                    guard !Task.isCancelled, libraryAnalysisOwner == token else { break }
                    if !libraryAnalysisPlaybackIsIdle {
                        cancelNativeMusicAnalysis()
                        break
                    }
                    #if os(iOS) && !targetEnvironment(simulator)
                        if pass != .matching, useSavedSharedReply(),
                            let trackID = matched[job.id] ?? job.trackID,
                            let track = library.track(id: trackID), !loaded.values.contains(trackID) {
                            let needsLocal: Bool
                            if pass == .deep {
                                needsLocal = DeepAnalysisProfile.current.needsAnalysis(after: track.analysis.deepBeatAnalysis)
                            } else {
                                needsLocal = await currentLibraryArrangement(track) == nil
                            }
                            if needsLocal {
                                analysisProgress?.message = "Checking exact saved cloud result"
                                // The public lookup excludes the active track. Perform
                                // the one bounded exact lookup before claiming the job.
                                await primeLibrarySharedAnalysis([track], enabled: useSavedSharedReply)
                                analysisProgress?.message = nil
                            }
                        }
                    #endif
                    guard !Task.isCancelled, libraryAnalysisOwner == token, libraryAnalysisPlaybackIsIdle else {
                        if !libraryAnalysisPlaybackIsIdle { cancelNativeMusicAnalysis() }
                        break batches
                    }
                    state.activeTrackID = matched[job.id] ?? job.trackID
                    defer { state.activeTrackID = nil }
                    let measurement = AnalysisMeasurement(
                        runID: token.uuidString, jobID: job.id,
                        pass: pass == .matching ? "matching" : pass == .deep ? "deep" : "structure",
                        duration: job.duration)
                    var preparedStructure: (cache: ArrangementCache, source: String)?
                    if pass != .matching, let trackID = matched[job.id], let track = library.track(id: trackID),
                        let message = state.conditions.pauseMessage
                    {
                        let cached: Bool
                        if pass == .deep {
                            cached = !DeepAnalysisProfile.current.needsAnalysis(after: track.analysis.deepBeatAnalysis)
                                || loaded.values.contains(trackID)
                        } else {
                            do {
                                preparedStructure = try await prepareSavedLibraryStructure(
                                    track, useSavedSharedReply: useSavedSharedReply)
                            } catch is CancellationError {
                                cancelNativeMusicAnalysis()
                                break batches
                            } catch {
                                logAnalysis("Saved sections could not be recovered for \(track.title). \(error.localizedDescription)")
                            }
                            cached = preparedStructure != nil
                        }
                        if !cached {
                            #if os(iOS) && !targetEnvironment(simulator)
                                if pass == .structure, job.isMix, !AnalysisExecution.supportsAcceleration,
                                    DeepAnalysisProfile.current.needsAnalysis(after: track.analysis.deepBeatAnalysis)
                                {
                                    state.completedAnalysisJobs[pass, default: []].insert(job.id)
                                    state.analysisChecked += 1
                                    analysisProgress?.done = state.analysisChecked - passStart
                                    state.backgroundRun?.report(state.analysisChecked, total)
                                    continue
                                }
                            #endif
                            state.waitingForStructure = (version, library.revision)
                            analysisProgress?.message = message
                            stoppedEarly = true
                            break batches
                        }
                    }
                    guard !Task.isCancelled, libraryAnalysisOwner == token else { break batches }
                    analysisProgress?.message = nil
                    musicLibraryProgress = "\(pass.title) for \(job.title)"
                    var matchingSource = LibraryMatchingSource.failed
                    var outcome = "success"
                    let trackShare = 0.94 / Double(max(1, total))
                    let trackStart = 0.06 + Double(state.analysisChecked) * trackShare
                    let observer = libraryWorkObserver(
                        token: token, checked: state.analysisChecked, range: trackStart...(trackStart + trackShare))
                    let issue = await withTaskCancellationHandler {
                        await AnalysisWorkProgress.$observer.withValue(observer) {
                            await AnalysisExecution.$foregroundLibrary.withValue(!state.backgrounded) {
                                await AnalysisMeasurement.$current.withValue(measurement) {
                                    do {
                                        switch pass {
                                        case .matching:
                                            let (matchedTrack, source) = try await prepareLibraryMatching(job)
                                            try Task.checkCancellation()
                                            guard libraryAnalysisOwner == token else { throw CancellationError() }
                                            state.activeTrackID = matchedTrack.id
                                            let track = try await recoverPendingLibraryRhythm(
                                                matchedTrack, enabled: useSavedSharedReply)
                                            matchingSource = source
                                            measurement.capture(track.analysis)
                                            measurement.update { $0.source = source.rawValue }
                                            matched[job.id] = track.id
                                            return libraryMatchingIssue(track)
                                        case .deep:
                                            if let trackID = matched[job.id], let track = library.track(id: trackID) {
                                                guard !loaded.values.contains(trackID) else {
                                                    state.deferredDeepTracks.insert(trackID)
                                                    return nil
                                                }
                                                state.deferredDeepTracks.remove(trackID)
                                                let result = try await prepareLibraryDeepAnalysis(job, track: track)
                                                try Task.checkCancellation()
                                                adoptLibrary(
                                                    try await service.adoptDeepAnalysis(
                                                        result, trackID: trackID, protectedTracks: Set(loaded.values),
                                                        workGate: playback.core.performanceWorkGate))
                                                return result.needsReview(for: track)
                                                    ? "Deep beat evidence needs review." : nil
                                            }
                                            outcome = "skipped"
                                            return nil
                                        case .structure:
                                            if let trackID = matched[job.id] {
                                                guard let track = library.track(id: trackID) else {
                                                    throw CoreError.staleContext
                                                }
                                                measurement.capture(track.analysis)
                                                let arrangement: ArrangementCache
                                                if let preparedStructure {
                                                    arrangement = preparedStructure.cache
                                                    guard arrangement.isUsable(for: track.analysis, context: .init(track: track)) else {
                                                        cancelNativeMusicAnalysis()
                                                        throw CancellationError()
                                                    }
                                                    useCachedLibraryArrangement(arrangement, track: track,
                                                                                source: preparedStructure.source)
                                                } else {
                                                    #if os(iOS) && !targetEnvironment(simulator)
                                                        if job.isMix && !AnalysisExecution.supportsAcceleration
                                                            && DeepAnalysisProfile.current.needsAnalysis(after: track.analysis.deepBeatAnalysis)
                                                        {
                                                            if let cached = try await prepareSavedLibraryStructure(track, useSavedSharedReply: useSavedSharedReply) {
                                                                useCachedLibraryArrangement(cached.cache, track: track, source: cached.source)
                                                                return nil
                                                            }
                                                            outcome = "deferredUnsupported"
                                                            return nil
                                                        }
                                                    #endif
                                                    arrangement = try await prepareLibraryStructure(
                                                        job, track: track, useSavedSharedReply: useSavedSharedReply)
                                                }
                                                return arrangement.automaticCues?.isEmpty != false
                                                    ? "No reliable section starts were found for hot cues." : nil
                                            }
                                            outcome = "skipped"
                                            return nil
                                        }
                                    } catch {
                                        outcome = error is CancellationError ? "cancelled" : "failed"
                                        return error.localizedDescription
                                    }
                                }
                            }
                        }
                    } onCancel: {
                        measurement.requestCancellation()
                    }
                    if Task.isCancelled { outcome = "cancelled" }
                    if state.measurements.count < 128 {
                        state.measurements.append(measurement.finish(outcome: outcome))
                    } else {
                        state.droppedMeasurements += 1
                    }
                    if outcome == "cancelled" {
                        if pass == .matching, libraryAnalysisOwner == token { cancelNativeMusicAnalysis() }
                        stoppedEarly = true
                        break batches
                    }
                    guard !Task.isCancelled, libraryAnalysisOwner == token else { break }
                    await flushLibraryMeasurements()
                    guard !Task.isCancelled, libraryAnalysisOwner == token else { break }
                    if pass == .deep, outcome == "success", let trackID = matched[job.id],
                        let current = library.track(id: trackID)
                    {
                        review[job.id] = libraryMatchingIssue(current)
                    }
                    if let issue {
                        if review[job.id] == nil { review[job.id] = issue }
                        logAnalysis("Review \(job.title) (\(pass.title)): \(issue)")
                    }
                    let warning = review[job.id].map { LibraryAnalysisWarning(title: job.title, message: $0) }
                    if libraryAnalysisWarnings[job.id] != warning { libraryAnalysisWarnings[job.id] = warning }
                    state.completedAnalysisJobs[pass, default: []].insert(job.id)
                    state.analysisChecked += 1
                    let checked = state.analysisChecked - passStart
                    if pass == .matching {
                        matchingCounts[matchingSource, default: 0] += 1
                        if checked.isMultiple(of: 100), checked < batchCount { logMatchingSummary() }
                    }
                    analysisProgress?.done = checked
                    state.backgroundRun?.report(state.analysisChecked, total)
                    reportLibraryWork(0.06 + Double(state.analysisChecked) * trackShare)
                    if checked == 1 {
                        logAnalysis("\(title) \(checked) of \(batchCount) after checking \(job.title)")
                    }
                }
            }
            await queue.finish()
            await flushLibraryMeasurements(force: true)
            guard !Task.isCancelled, libraryAnalysisOwner == token, !stoppedEarly else { return }
            state.waitingForStructure = nil
            state.finishedAnalysis = (version, library.revision)
            state.finishedWithDeepCapability = deepCapable
            let currentTracks = Set(library.tracks.map(\.id))
            state.deferredDeepTracks.formIntersection(currentTracks)
            state.deferredWaveformTracks.formIntersection(currentTracks)
            if !state.deferredWaveformTracks.isEmpty {
                let deferred = state.deferredWaveformTracks.union(state.deferredDeepTracks)
                analysisProgress = .init(done: max(0, count - deferred.count), total: count,
                    message: "Unload the prepared decks to finish their waveform and analysis.", title: "Library preparation",
                    isLibraryAnalysis: true)
            } else if !state.deferredDeepTracks.isEmpty {
                analysisProgress = .init(
                    done: max(0, count - state.deferredDeepTracks.count), total: count,
                    message: "Deep analysis will continue when the remaining loaded tracks are unloaded.",
                    title: "Deep analysis", isLibraryAnalysis: true)
            } else if !review.isEmpty {
                analysisProgress = .init(
                    done: count, total: count,
                    message: "\(count - review.count) of \(count) tracks ready. \(review.count) need review.",
                    title: "Library analysis", isLibraryAnalysis: true)
            } else if let error = musicLibraryError, musicLibraryCatalog == nil {
                analysisProgress = .init(
                    done: 0, total: 0, message: error, title: "Library analysis",
                    isLibraryAnalysis: true)
            } else {
                analysisProgress = nil
            }
        }
    }

    private var libraryAnalysisPlaybackIsIdle: Bool {
        guard !storeAccess.hasActivePerformance, !playback.core.performanceWorkGate.isProtected else { return false }
        if playback.core.playingPads != 0 { return false }
        #if os(iOS)
            if playback.s2MicrophoneActive || playback.s3ExtEnabled || playback.s4InputChannels > 0
                || playback.core.loopRecorderState.isActive
                || playback.core.previewGeneration != 0 || s2SampleLoad != nil {
                return false
            }
        #endif
        guard !playback.isRecording, !playback.recordingFinishing, let snapshot = playback.core.snapshot() else {
            return false
        }
        return !DeckID.allCases.contains { snapshot[$0].phase.active || snapshot[$0].touchActive }
    }

    func flushLibraryMeasurements(force: Bool = false) async {
        let state = nativeMusic
        while !state.measurements.isEmpty, force || state.measurements.count >= 16 {
            guard !Task.isCancelled, libraryAnalysisPlaybackIsIdle, state.loadOwners.isEmpty,
                preparingPlayback.isEmpty, !deckAnalysisIsRunning, !importing, !state.measurementLogUnavailable
            else { return }
            let records = Array(state.measurements.prefix(16))
            let url = store.root.appendingPathComponent("analysis-measurements.jsonl")
            let result = await state.files.run { Result { try AnalysisMeasurementLog.append(records, to: url) } }
            guard case .success(true) = result else {
                state.measurementLogUnavailable = true
                logAnalysis(
                    "Analysis measurement log is full or unavailable. Export the saved log before another baseline.")
                return
            }
            state.measurements.removeFirst(records.count)
        }
        if state.droppedMeasurements > 0, !Task.isCancelled, libraryAnalysisPlaybackIsIdle {
            logAnalysis("Analysis measurement buffer omitted \(state.droppedMeasurements) attempts.")
            state.droppedMeasurements = 0
        }
    }

    private func libraryMatchingIssue(_ track: Track) -> String? {
        if track.analysis.waveformDecodedFrames != nil
            || (track.analysis.waveformReference == nil && track.analysis.waveform.isEmpty)
        {
            return "Full waveform is not cached yet."
        }
        let usesAutomaticGrid = track.mayRefreshAutomaticGrid && track.traktorPreparation?.normalized.grid == nil
        if track.grid == nil || (usesAutomaticGrid && track.analysis.bpm == nil) {
            return "No reliable beat grid was found."
        }
        if usesAutomaticGrid, track.automaticBarGrid == nil { return "Check the downbeat." }
        if track.key == nil || track.keyDecision.needsReview { return "Check the musical key." }
        return nil
    }

    /// A matching rhythm/key result does not prove that its waveform exists on this device.
    private func checkWaveformAnalysisIdle(_ track: Track) throws {
        try Task.checkCancellation()
        guard libraryAnalysisPlaybackIsIdle, !arrangementPlaybackActive, nativeMusic.loadOwners.isEmpty,
            preparingPlayback.isEmpty, !loaded.values.contains(track.id) else { throw CancellationError() }
    }

    private func verifiedNativeWaveform(
        _ track: Track, item: MusicLibraryItem, source: PreparedMusicLibraryAudio
    ) async throws -> Track {
        try checkWaveformAnalysisIdle(track)
        let (_, opening) = try await NativeSourceOpening.open(item, source: source)
        guard opening.matchesRegisteredSource(of: track)
                || opening.matchesLinkedMusic(of: track, item: item, catalog: musicLibraryCatalog),
            opening.matchesFullWaveformClock(track.analysis)
        else { throw TransportError.nativeSourceChanged }
        let core = playback.core
        let full = try await opening.waveform(
            cache: nil, matching: track.analysis,
            waitUntilIdle: { try await WaveformWork.waitUntilIdle(core, scope: .stoppedDecks) }
        ) { _ in }
        try checkWaveformAnalysisIdle(track)
        let snapshot: LibrarySnapshot?
        if track.analysis.waveformDecodedFrames != nil {
            snapshot = try await service.updateNativeWaveform(full, matching: track)
        } else {
            let recovered = track.analysis.replacingWaveform(full.waveform)
            snapshot = try await service.persistRecoveredWaveform(recovered, matching: track)
        }
        guard let snapshot, let updated = snapshot.track(id: track.id) else { throw CoreError.staleContext }
        adoptLibrary(snapshot)
        return updated
    }

    /// Complete or repair a waveform during idle library analysis, before the matching pass finishes.
    func prepareLibraryWaveform(_ track: Track, item: MusicLibraryItem? = nil) async throws -> Track {
        let analysis = track.analysis
        if loaded.values.contains(track.id) {
            if analysis.waveformDecodedFrames != nil
                || (analysis.waveformReference == nil && analysis.waveform.isEmpty)
            {
                nativeMusic.deferredWaveformTracks.insert(track.id)
            }
            return track
        }
        nativeMusic.deferredWaveformTracks.remove(track.id)
        if analysis.waveformDecodedFrames == nil, !analysis.waveform.isEmpty { return track }
        try checkWaveformAnalysisIdle(track)
        if analysis.waveformDecodedFrames == nil, let reference = analysis.waveformReference {
            let file = store.waveformDirectory.appendingPathComponent(reference)
            let exists = await nativeMusic.files.run { FileManager.default.fileExists(atPath: file.path) }
            if exists, try await !store.waveformCacheIsDamaged(track) { return track }
        }
        // Very short native files can already have every bin from the opening read.
        // Promote a verified complete cache without ever opening the audio again.
        if analysis.waveformDecodedFrames == analysis.frameCount, track.hasRegisteredNativePlayback {
            let store = self.store
            let hydrated = await nativeMusic.files.run { try? store.hydrate(track) }
            if let hydrated, analysis.waveformFramesPerBin > 0, analysis.frameCount > 0,
                hydrated.analysis.waveform.count == 1 + (analysis.frameCount - 1) / Int64(analysis.waveformFramesPerBin)
            {
                try checkWaveformAnalysisIdle(track)
                let full = analysis.replacingWaveform(
                    hydrated.analysis.waveform, configurationID: analysis.configurationID + "-waveform",
                    frameCount: analysis.frameCount, decodedFrames: nil)
                if let updated = try await service.updateNativeWaveform(full, matching: track),
                    let ready = updated.track(id: track.id)
                {
                    adoptLibrary(updated)
                    return ready
                }
                throw CoreError.staleContext
            }
        }
        if let item, track.hasRegisteredNativePlayback,
            analysis.waveformDecodedFrames != nil || analysis.configurationID.hasPrefix("native-")
        {
            // The registered playback fingerprint and revision must match. Do not assume a
            // first-minute search hint belongs to the currently downloaded recording.
            if let source = try await musicLibraryProvider.playbackSource(item) {
                return try await verifiedNativeWaveform(track, item: item, source: source)
            }
            return try await withNativeAudio(item) { prepared in
                try await self.verifiedNativeWaveform(track, item: item, source: prepared)
            }
        }
        guard analysis.waveformDecodedFrames == nil else { throw TransportError.nativeSourceChanged }
        func restore(from url: URL, export: URL? = nil) async throws -> Track {
            try checkWaveformAnalysisIdle(track)
            let worker = AnalysisWorker.shared
            let rebuilt: AudioAnalysis
            if let export {
                if let direct = try await worker.rebuildWaveformIfSourceMatches(url: url, matching: analysis) {
                    rebuilt = direct
                } else {
                    // A saved Music analysis can use the lossless export of this file.
                    try checkWaveformAnalysisIdle(track)
                    try await MusicLibraryAudio.decodeAsset(url: url, destination: export)
                    try checkWaveformAnalysisIdle(track)
                    rebuilt = try await worker.rebuildWaveform(url: export, matching: analysis)
                }
            } else {
                rebuilt = try await worker.rebuildWaveform(url: url, matching: analysis)
            }
            try checkWaveformAnalysisIdle(track)
            guard let snapshot = try await service.persistRecoveredWaveform(rebuilt, matching: track),
                let updated = snapshot.track(id: track.id) else { throw CoreError.staleContext }
            adoptLibrary(snapshot)
            return updated
        }
        if let item {
            let directory = MusicTemporaryDirectory.source.url(in: store.root)
            return try await withNativeAudio(item, directory: directory) { prepared in
                let export = !prepared.temporary && prepared.url.isFileURL
                    ? directory.appendingPathComponent("waveform.caf") : nil
                return try await restore(from: prepared.url, export: export)
            }
        }
        guard track.nativeLibraryOnly != true else { throw MusicLibraryError.missingAudio }
        return try await restore(from: store.mediaDirectory.appendingPathComponent(track.mediaFilename))
    }

    private func prepareLibraryMatching(_ job: NativeMusicAnalysisQueue.Job) async throws
        -> (Track, LibraryMatchingSource)
    {
        let lookup = AnalysisMeasurement.begin("identityLookup")
        switch job {
        case .managed(let track):
            let current = library.track(id: track.id) ?? track
            lookup?.finish()
            guard current.needsCurrentLibraryAnalysis else {
                AnalysisMeasurement.current?.cacheHit("savedMatching")
                let prepared = try await prepareLibraryWaveform(current)
                return (prepared, .init(reusing: prepared))
            }
            let snapshot = try await service.reanalyze(
                trackID: track.id, configuration: analysisConfiguration, workGate: playback.core.performanceWorkGate)
            adoptLibrary(snapshot)
            guard let updated = snapshot.track(id: track.id) else { throw CoreError.staleContext }
            return (updated, .fresh)
        case .native(let item, let known):
            var track = known.flatMap { library.track(id: $0.id) }
            if track == nil { track = await preparedNativeTrack(item, worker: nativeMusic.analysisProjection) }
            lookup?.finish()
            if let track, CloudPreparationArchive.hasAudioIdentity(track), !track.needsCurrentLibraryAnalysis {
                let prepared = try await prepareLibraryWaveform(track, item: item)
                AnalysisMeasurement.current?.cacheHit("savedMatching")
                return (prepared, .init(reusing: prepared))
            }
            let needsFullSource = track.map { !CloudPreparationArchive.hasAudioIdentity($0) } ?? false
            return try await withNativeAudio(item) { prepared in
                let (snapshot, reusedTraktor) = try await self.service.prepareNativeLibraryMatching(
                    url: prepared.url, musicLibrary: prepared.metadata, sourceChanged: needsFullSource,
                    configuration: self.analysisConfiguration, workGate: self.playback.core.performanceWorkGate)
                self.adoptLibrary(snapshot)
                guard let updated = await self.preparedNativeTrack(item, worker: nativeMusic.analysisProjection) else {
                    throw MusicLibraryError.missingAudio
                }
                let ready = try await self.prepareLibraryWaveform(updated, item: item)
                return (ready, reusedTraktor ? .init(reusing: ready) : .fresh)
            }
        }
    }

    private func prepareLibraryDeepAnalysis(_ job: NativeMusicAnalysisQueue.Job, track: Track) async throws
        -> DeepBeatAnalysis
    {
        if let saved = track.analysis.deepBeatAnalysis, !DeepAnalysisProfile.current.needsAnalysis(after: saved) {
            return saved
        }
        let root = store.root
        let token = libraryAnalysisOwner
        let progress: @Sendable (Int, Int) -> Void = { [weak self] done, total in
            Task { @MainActor in
                guard let self, self.libraryAnalysisOwner == token else { return }
                self.analysisProgress?.message = "\(track.title) · saved window \(done) of \(total)"
            }
        }
        switch job {
        case .managed:
            return try await AnalysisWorker.shared.deepBeatAnalysis(
                url: store.mediaDirectory.appendingPathComponent(track.mediaFilename), matching: track.analysis,
                root: root, progress: progress)
        case .native(let item, _):
            return try await withNativeAudio(item) { prepared in
                try await AnalysisWorker.shared.deepBeatAnalysis(
                    url: prepared.url, matching: track.analysis, root: root, progress: progress)
            }
        }
    }

    private func prepareSavedLibraryStructure(
        _ track: Track, useSavedSharedReply: @escaping () -> Bool
    ) async throws -> (cache: ArrangementCache, source: String)? {
        if let cache = await currentLibraryArrangement(track) { return (cache, "structureCache") }
        guard nativeMusic.conditions.permitsSavedPreparationRecovery else { return nil }
        if let recovered = try await recoverPendingLibraryArrangement(track: track, enabled: {
            self.nativeMusic.conditions.permitsSavedPreparationRecovery && useSavedSharedReply()
        }) {
            return (recovered, "savedSharedArrangement")
        }
        return nil
    }

    private func prepareLibraryStructure(
        _ job: NativeMusicAnalysisQueue.Job, track: Track, useSavedSharedReply: @escaping () -> Bool
    ) async throws
        -> ArrangementCache
    {
        let span = AnalysisMeasurement.begin("pass2Total")
        defer { span?.finish() }
        switch job {
        case .managed:
            let source = store.mediaDirectory.appendingPathComponent(track.mediaFilename)
            guard let arrangement = try await prepareLibraryArrangement(
                track: track, source: source, useSavedSharedReply: useSavedSharedReply) else {
                throw MusicLibraryError.missingAudio
            }
            return arrangement
        case .native(let item, _):
            if let arrangement = try await prepareLibraryArrangement(
                track: track, source: nil, useSavedSharedReply: useSavedSharedReply) { return arrangement }
            return try await withNativeAudio(item) { prepared in
                guard
                    let arrangement = try await self.prepareLibraryArrangement(
                        track: track, source: prepared.url, allowMusicExport: !prepared.temporary,
                        useSavedSharedReply: useSavedSharedReply)
                else { throw MusicLibraryError.missingAudio }
                return arrangement
            }
        }
    }

    public func flushNativeMusicAnalysis() async {
        while !nativeMusic.analyses.isEmpty { for task in Array(nativeMusic.analyses.values) { await task.value } }
    }

    public func flushNativeMusicLoads() async {
        while !nativeMusic.loads.isEmpty { for task in Array(nativeMusic.loads.values) { await task.value } }
    }

    private func preparedNativeTrack(_ item: MusicLibraryItem, worker: BackgroundFileWork) async -> Track? {
        let source = libraryReadSource()
        return await worker.run {
            source.withValue { $0.track(for: item.source) }
        }
    }

    public func loadNativeMusic(_ item: MusicLibraryItem, deck: DeckID, revealImmediately: Bool = false) {
        cancelCloudSyncForPlayback()
        beginNativeMusicLoad(deck: deck, selection: item, libraryPresentation: currentLibraryLoadPresentation(explicit: revealImmediately), revealImmediately: revealImmediately)
    }

    @discardableResult private func beginNativeMusicLoad(
        deck: DeckID, selection: MusicLibraryItem? = nil, libraryPresentation: LibraryLoadPresentation? = nil,
        recalledTrackID: String? = nil, revealImmediately: Bool = false, resolve: (@MainActor @Sendable () async -> MusicLibraryItem?)? = nil
    ) -> Task<Void, Never>? {
        let selectionStage = NativeLoadStage("selection")
        let selectionCPU = PerformanceHealthRecorder.mainThreadCPUNanoseconds()
        let selectedAt = deck == .b && selection?.isOnDevice == true ? PerformanceHealthRecorder.musicCueClock() : nil
        let state = nativeMusic
        let recalling = recalledTrackID != nil
        guard !state.closed else { return nil }
        let snapshot = playback.core.snapshot()
        guard snapshot?[deck].phase.active != true else {
            status = TransportError.protectedDeck.localizedDescription
            return nil
        }
        if !recalling { interruptDeckRecall(replacing: deck) }
        pauseBrowserArtwork()
        cancelNativeMusicAnalysis()
        cancelNativeMusicLoad(deck: deck)
        cancelDeckLoadIntent(deck: deck)
        let token = UUID()
        state.loadOwners[deck] = token
        if selection != nil { state.lastSelection[deck] = token }
        performanceHealth.beginLoad(token, deck: deck, peerPlaying: snapshot?[deck.opposite].phase == .playing,
                                    stage: selectionStage, selectionCPUNanoseconds: selectionCPU)
        performanceDisplayFrames?.loadRecorder = performanceHealth
        if let selectedAt, snapshot?.a.phase == .playing {
            performanceHealth.recordMusicSelection(owner: token, at: selectedAt)
        }
        preparingNativeMusic.insert(deck)
        pendingNativeSelection[deck] = selection
        performanceHealth.markLoad(token, "pendingPublished")
        let immediateExpandedHandoff = activeLibraryWorkspace?.panel.selectedShortcut == .expand
        if !recalling, let selection, selection.isOnDevice,
            revealImmediately || immediateExpandedHandoff || NativeAnalysisPlan.isMix(duration: selection.duration)
        {
            // An explicit expanded-browser load shows the pending deck immediately.
            // The audio and verified waveform continue to prepare independently.
            revealDeck(for: libraryPresentation, deck: deck, nativeLoadOwner: token)
        }
        if let selection, let known = preparedTrack(for: selection) {
            let indexes = state.waveformIndexes
            let cached = cachedNativePreview(for: known) ?? indexes.savedPreview(for: known)
            let needsIndex = cached.map { indexes.savedOverviewNeedsPreparation(for: $0) } ?? false
            var preview = cached ?? known
            if needsIndex { preview.analysis = preview.analysis.replacingWaveform([]) }
            pendingNativeWaveforms[deck] = preview
            if cached != nil, selection.isOnDevice, known.hasRegisteredNativePlayback {
                revealDeck(for: libraryPresentation, deck: deck, nativeLoadOwner: token)
            }

            let needsRead = cached == nil && known.analysis.waveform.isEmpty && known.analysis.waveformReference != nil
            let canReveal = cached == nil && selection.isOnDevice && known.hasRegisteredNativePlayback
                && known.analysis.waveformDecodedFrames == nil
                && libraryPresentation != nil && libraryPresentation == currentLibraryLoadPresentation(explicit: libraryPresentation?.explicit == true)
            if needsRead || needsIndex || (canReveal && !known.analysis.waveform.isEmpty) {
                let task = Task<Track?, Never> { [weak self] in
                    guard let self else { return nil }
                    defer { if state.loadOwners[deck] == token { nativePreviewReads[deck] = nil } }
                    let hydrated: Track? = if needsRead { try? await store.hydrateAsync(known) } else { cached ?? known }
                    guard let hydrated, !Task.isCancelled else { return nil }
                    if (needsRead || needsIndex), indexes.savedOverviewNeedsPreparation(for: hydrated) {
                        if needsRead, state.loadOwners[deck] == token, pendingNativeSelection[deck] != nil,
                            let opening = WaveformIndexes.savedOpening(for: hydrated)
                        {
                            pendingNativeSavedOpening[deck] = .init(track: hydrated, preview: opening)
                            performanceHealth.markLoad(token, "savedOpeningPublished")
                        }
                        _ = await indexes.load(hydrated.analysis, nativeFingerprint: hydrated.nativeAudioFingerprint)
                    }
                    guard !Task.isCancelled else { return nil }
                    guard state.loadOwners[deck] == token, pendingNativeSelection[deck] != nil else { return hydrated }
                    if needsRead || needsIndex { pendingNativeWaveforms[deck] = hydrated }
                    if canReveal, !hydrated.analysis.waveform.isEmpty {
                        revealDeck(for: libraryPresentation, deck: deck, nativeLoadOwner: token)
                    }
                    return hydrated
                }
                nativePreviewReads[deck] = .init(track: known, task: task)
            }
        }
        if !recalling { status = selection.map { "Preparing \($0.title)…" } ?? "Preparing track…" }
        let finish: @MainActor @Sendable (NativeSourceOpening?) async -> Void = { [weak self] started in
            guard let self else {
                state.loads[token] = nil
                return
            }
            defer {
                performanceHealth.finishLoad(token, deck: deck)
                state.loads[token] = nil
                state.rootLoads[token] = nil
                if state.loadOwners[deck] == token {
                    state.loadOwners[deck] = nil
                    pendingNativeSelection[deck] = nil
                    pendingNativeWaveforms[deck] = nil
                    pendingNativeSavedOpening[deck] = nil
                    nativePreviewReads.removeValue(forKey: deck)?.task.cancel()
                    preparingNativeMusic.remove(deck)
                    if Task.isCancelled { cancelDeckLoadIntent(deck: deck) }
                    if !recalling { scheduleDeckAnalysis(deck: deck) }
                }
                if state.loadOwners.isEmpty { startNativeMusicAnalysis() }
                scheduleDeckRecall()
            }
            var selectedID: String?
            var selectedTitle = selection?.title ?? "Music track"
            do {
                let item = if let resolve { await resolve() } else { selection }
                try Task.checkCancellation()
                guard state.loadOwners[deck] == token else { throw CancellationError() }
                guard let item else { throw MusicLibraryError.missingAudio }
                if resolve != nil { pendingNativeSelection[deck] = item }
                selectedID = item.id
                selectedTitle = item.title
                if !recalling, selection?.title != item.title { status = "Preparing \(item.title)…" }
                let direct: NativeSourceOpening.Playback?
                if let started {
                    performanceHealth.markLoad(token, "sourceResultReceived")
                    performanceHealth.recordLoadStages(started.stages, owner: token)
                    direct = try started.result.get()
                } else {
                    performanceHealth.markLoad(token, "providerRequested")
                    if item.isOnDevice, let source = try await musicLibraryProvider.playbackSource(item) {
                        performanceHealth.markLoad(token, "sourceResolved")
                        direct = try await NativeSourceOpening.open(item, source: source)
                    } else {
                        direct = nil
                    }
                }
                if let opening = direct?.opening {
                    try Task.checkCancellation()
                    guard state.loadOwners[deck] == token else { throw CancellationError() }
                    performanceHealth.opened(opening, owner: token)
                    try updatePendingNativeWaveform(after: opening, item: item, deck: deck)
                    revealDeck(for: libraryPresentation, deck: deck, nativeLoadOwner: token)
                }
                if !workspaceReady {
                    _ = try await service
                    try Task.checkCancellation()
                    guard state.loadOwners[deck] == token else { throw CancellationError() }
                }
                if let (source, opening) = direct {
                    let track: Track
                    if let known = preparedTrack(for: item),
                        opening.matchesRegisteredSource(of: known)
                            || opening.matchesLinkedMusic(of: known, item: item, catalog: musicLibraryCatalog),
                        recalledTrackID == nil || known.id == recalledTrackID
                    {
                        performanceHealth.markLoad(token, "registrationReused")
                        track = known
                    } else {
                        performanceHealth.markLoad(token, "registrationRequested")
                        if recalling { throw TransportError.nativeSourceChanged }
                        let registration = try await service.registerNativeSelection(
                            analysis: opening.analysis, metadata: source.metadata,
                            audioFingerprint: opening.audioFingerprint)
                        performanceHealth.recordLoadStages(registration.stages, owner: token)
                        performanceHealth.markLoad(token, "registrationReturned")
                        adoptLibrary(registration.snapshot)
                        performanceHealth.markLoad(token, "registrationAdopted")
                        try Task.checkCancellation()
                        guard state.loadOwners[deck] == token else { throw CancellationError() }
                        guard let registered = preparedTrack(for: item) else { throw TransportError.stale }
                        track = registered
                    }
                    try await loadOwnedNativeTrack(
                        track, deck: deck, sourceURL: source.url, metadata: source.metadata, token: token,
                        opening: opening, libraryPresentation: libraryPresentation, recalling: recalling)
                } else if item.isOnDevice {
                    let directory = MusicTemporaryDirectory.source.url(in: store.root)
                    try await withNativeAudio(item, directory: directory, fileWorker: state.loadFiles) { prepared in
                        @MainActor func analyseExport(checked: VerifiedMusicExport? = nil) async throws -> VerifiedMusicExport? {
                            let result = try await self.service.analyzeNativeMusicForPlayback(
                                url: prepared.url, musicLibrary: prepared.metadata,
                                temporaryDirectory: prepared.temporary ? directory : nil,
                                preservePreparationFor: Set(self.loaded.values), checkedExport: checked)
                            try Task.checkCancellation()
                            guard state.loadOwners[deck] == token else { throw CancellationError() }
                            self.adoptLibrary(result.snapshot)
                            return result.verifiedExport
                        }
                        var track = await self.preparedNativeTrack(item, worker: state.loadLookup)
                        var verifiedExport: VerifiedMusicExport?
                        if recalling, track?.id != recalledTrackID { throw TransportError.nativeSourceChanged }
                        var differentClock = false
                        if let track, prepared.temporary, !recalling {
                            let span = AnalysisMeasurement.begin("exportClockCheck")
                            differentClock = await state.loadFiles.run {
                                MusicLibraryAudio.exportHasDifferentPCMClock(
                                    url: prepared.url, sampleRate: track.analysis.sampleRate,
                                    frameCount: track.analysis.frameCount)
                            }
                            span?.finish()
                            try Task.checkCancellation()
                            guard state.loadOwners[deck] == token else { throw CancellationError() }
                            if differentClock { performanceHealth.markLoad(token, "exportClockMismatch") }
                        }
                        let usesRegisteredExport = track != nil && !differentClock
                        if !usesRegisteredExport {
                            verifiedExport = try await analyseExport()
                            track = await self.preparedNativeTrack(item, worker: state.loadLookup)
                        }
                        try Task.checkCancellation()
                        guard state.loadOwners[deck] == token, let track else { throw CancellationError() }
                        do {
                            try await self.loadOwnedNativeTrack(
                                track, deck: deck, sourceURL: prepared.url, metadata: prepared.metadata, token: token,
                                verifiedExport: verifiedExport,
                                temporaryExportDirectory: usesRegisteredExport && prepared.temporary && !recalling ? directory : nil,
                                libraryPresentation: libraryPresentation, recalling: recalling)
                        } catch where !recalling && !differentClock &&
                            ((error as? TransportError) == .nativeSourceChanged || error is VerifiedMusicExport.RecordingMismatch) {
                            try Task.checkCancellation()
                            guard state.loadOwners[deck] == token else { throw CancellationError() }
                            self.preparingNativeMusic.insert(deck)
                            self.status = "Preparing \(item.title)…"
                            let checked = (error as? VerifiedMusicExport.RecordingMismatch)?.checkedExport
                            if checked != nil { performanceHealth.markLoad(token, "exportIdentityMismatch") }
                            let verification = try await analyseExport(checked: checked)
                            guard let replacement = await self.preparedNativeTrack(item, worker: state.loadLookup) else {
                                throw TransportError.stale
                            }
                            try await self.loadOwnedNativeTrack(
                                replacement, deck: deck, sourceURL: prepared.url, metadata: prepared.metadata,
                                token: token, verifiedExport: verification, libraryPresentation: libraryPresentation,
                                recalling: recalling)
                        }
                    }
                } else if !recalling, let track = await preparedNativeTrack(item, worker: state.loadLookup),
                          track.nativeLibraryOnly != true {
                    try Task.checkCancellation()
                    guard state.loadOwners[deck] == token else { throw CancellationError() }
                    try await loadOwnedNativeTrack(
                        track, deck: deck, sourceURL: nil, metadata: .init(item: item), token: token,
                        libraryPresentation: libraryPresentation)
                } else {
                    throw MusicLibraryError.missingAudio
                }
                musicLibraryNotices.setFailure(nil, for: item.id)
                if status == "Preparing \(item.title)…" { status = "" }
                if !recalling, NativeAnalysisPlan.isMix(duration: item.duration), let id = loaded[deck] {
                    await applyAnalysisHintIfNeeded(trackID: id)
                }
            } catch is CancellationError {} catch {
                guard state.loadOwners[deck] == token else { return }
                cancelDeckLoadIntent(deck: deck)
                if let selectedID { musicLibraryNotices.setFailure(error.localizedDescription, for: selectedID) }
                reportTrackLoadFailure(deck: deck, title: selectedTitle, error: error)
            }
        }
        let work: Task<Void, Never>
        if resolve == nil, let selection, selection.isOnDevice,
            let provider = musicLibraryProvider as? any ConcurrentMusicPlaybackSource
        {
            // Keep one task per selection so a replacement cancels both opening and adoption.
            work = Task.detached(priority: recalling ? .utility : .userInitiated) {
                let started = await NativeSourceOpening.start(selection, provider: provider)
                await finish(started)
            }
        } else {
            work = Task(priority: recalling ? .utility : nil) { await finish(nil) }
        }
        state.loads[token] = work
        return work
    }

    /**
     * Uses the decoder preview when the opened source has no matching saved waveform to show.
     */
    func updatePendingNativeWaveform(after opening: NativePlaybackOpening, item: MusicLibraryItem, deck: DeckID) throws {
        if let saved = pendingNativeWaveforms[deck],
            opening.matchesRegisteredSource(of: saved)
                || opening.matchesLinkedMusic(of: saved, item: item, catalog: musicLibraryCatalog)
        {
            if !saved.analysis.waveform.isEmpty || pendingNativeSavedOpening[deck] != nil
                || cachedNativePreview(for: saved) != nil { return }
            if let waveform = opening.waveformOnSameClock(as: saved.analysis) {
                pendingNativeWaveforms[deck] = waveform.displayTrack(from: saved)
                return
            }
        } else {
            nativePreviewReads.removeValue(forKey: deck)?.task.cancel()
            pendingNativeSavedOpening[deck] = nil
        }
        var preview = try Track(
            title: item.title, artist: item.artist,
            mediaFilename: opening.analysis.contentSHA256 + ".native", analysis: opening.analysis)
        preview.nativeLibraryOnly = true
        preview.musicLibrarySources = [item.source]
        preview.nativeAudioFingerprint = opening.audioFingerprint
        pendingNativeWaveforms[deck] = preview
    }

    private func loadOwnedNativeTrack(
        _ track: Track, deck: DeckID, sourceURL: URL?, metadata: MusicLibraryImportMetadata, token: UUID,
        asset: PCMAsset? = nil, opening: NativePlaybackOpening? = nil,
        verifiedExport: VerifiedMusicExport? = nil, temporaryExportDirectory: URL? = nil,
        libraryPresentation: LibraryLoadPresentation? = nil, recalling: Bool = false
    ) async throws {
        // Let queued controls update before the deck header changes. Recheck the load on return.
        if opening != nil, !recalling { await Task.yield() }
        try Task.checkCancellation()
        guard nativeMusic.loadOwners[deck] == token else { throw CancellationError() }
        performanceHealth.markLoad(token, "loadRequested")
        let attempt = NativeMusicLoadAttempt()
        let root = loadPreparedTrack(
            trackID: track.id, deck: deck, sourceURL: sourceURL, nativeMetadata: metadata, nativeLoadOwner: token,
            preparedAsset: asset, opening: opening, verifiedExport: verifiedExport,
            temporaryExportDirectory: temporaryExportDirectory,
            libraryPresentation: libraryPresentation, recalling: recalling, onFailure: { attempt.failure = $0 })
        if let failure = attempt.failure { throw failure }
        guard let root else { throw TransportError.stale }
        nativeMusic.rootLoads[token] = root
        // Keep the pending view mounted until the transport task starts. Replacing
        // the header and drawing before then can delay the task behind layout work.
        await withTaskCancellationHandler {
            await root.value
        } onCancel: {
            root.cancel()
        }
        try Task.checkCancellation()
        guard nativeMusic.loadOwners[deck] == token else { throw CancellationError() }
        if let failure = attempt.failure { throw failure }
        refreshPlayback()
    }

    @discardableResult func loadNativeTrack(
        _ track: Track, deck: DeckID, libraryPresentation: LibraryLoadPresentation? = nil, recalling: Bool = false,
        revealImmediately: Bool = false
    ) -> Task<Void, Never>? {
        let sources = track.musicLibrarySources ?? []
        let recalledTrackID = recalling ? track.id : nil
        // Start a known download during the first layout, just like a selection from Music.
        if let item = musicLibraryCatalog?.firstDownload(matching: sources) {
            return beginNativeMusicLoad(
                deck: deck, selection: item, libraryPresentation: libraryPresentation, recalledTrackID: recalledTrackID,
                revealImmediately: revealImmediately)
        }
        let selection = sources.first.map {
            MusicLibraryItem(
                source: $0, title: track.title, artist: track.artist, album: track.album ?? "",
                duration: track.analysis.duration, assetURL: nil, availability: .unavailable)
        }
        return beginNativeMusicLoad(
            deck: deck, selection: selection, libraryPresentation: libraryPresentation,
            recalledTrackID: recalledTrackID, revealImmediately: revealImmediately
        ) {
            if let item = self.musicLibraryCatalog?.firstDownload(matching: sources) { return item }
            guard recalling, !Task.isCancelled, let refresh = self.musicLibraryRefreshTask else { return nil }
            await refresh.value
            guard !Task.isCancelled else { return nil }
            return self.musicLibraryCatalog?.firstDownload(matching: sources)
        }
    }

    func cancelNativeMusicLoad(deck: DeckID) {
        guard let old = nativeMusic.loadOwners.removeValue(forKey: deck) else { return }
        pendingNativeSelection[deck] = nil
        pendingNativeWaveforms[deck] = nil
        pendingNativeSavedOpening[deck] = nil
        nativePreviewReads.removeValue(forKey: deck)?.task.cancel()
        preparingNativeMusic.remove(deck)
        nativeMusic.loads[old]?.cancel()
        nativeMusic.rootLoads[old]?.cancel()
    }

    func cancelPendingNativeMusicLoads() {
        for task in nativeMusic.loads.values { task.cancel() }
        for task in nativeMusic.rootLoads.values { task.cancel() }
        nativeMusic.loadOwners.removeAll()
        pendingNativeSelection.removeAll()
        pendingNativeWaveforms.removeAll()
        pendingNativeSavedOpening.removeAll()
        for read in nativePreviewReads.values { read.task.cancel() }
        nativePreviewReads.removeAll()
        preparingNativeMusic.removeAll()
    }

    func beginNativeMusicShutdown() {
        nativeMusic.closed = true
        nativeMusic.wanted = false
        nativeMusic.manualResumeRetry?.cancel()
        nativeMusic.manualResumeRetry = nil
        cancelNativeMusicAnalysis()
        cancelPendingNativeMusicLoads()
    }

    func withNativeAudio<Value: Sendable>(
        _ item: MusicLibraryItem, directory: URL? = nil, fileWorker: BackgroundFileWork? = nil,
        perform: @MainActor (PreparedMusicLibraryAudio) async throws -> Value
    ) async throws -> Value {
        let directory = directory ?? MusicTemporaryDirectory.source.url(in: store.root)
        let files = fileWorker ?? nativeMusic.files
        do {
            let prepared: PreparedMusicLibraryAudio
            do {
                let span = AnalysisMeasurement.begin("sourcePreparation")
                defer { span?.finish() }
                prepared = try await musicLibraryProvider.prepare(item, in: directory)
            }
            let scoped = await files.run { prepared.url.startAccessingSecurityScopedResource() }
            let outcome: Result<Value, Error>
            do {
                try Task.checkCancellation()
                outcome = .success(try await perform(prepared))
            } catch { outcome = .failure(error) }
            await files.run {
                if scoped { prepared.url.stopAccessingSecurityScopedResource() }
                if prepared.temporary { try? FileManager.default.removeItem(at: prepared.url) }
                try? FileManager.default.removeItem(at: directory)
            }
            return try outcome.get()
        } catch {
            await files.run { try? FileManager.default.removeItem(at: directory) }
            throw error
        }
    }
}
