import Combine
import Foundation
import Observation
import TDJCore
import os
#if os(iOS)
    import UIKit
#endif

enum PlaybackInputSource: Equatable { case touch, controller }

@MainActor @Observable public final class ReplicaModel {
    let controllerInput = ControllerMIDIConnection()
    @ObservationIgnored lazy var hardwareControlIngress = HardwareControlIngress(core: playback.core, onAccepted: { [weak self] time, session in
        Task { @MainActor [weak self] in self?.hardwareDidAcceptReceipt(at: time, session: session) }
    }, onFailure: { [weak self] message in
        Task { @MainActor [weak self] in self?.status = message }
    })
    private func hardwareDidAcceptReceipt(at time: Date, session: Date?) {
        hardwareControlIngress.finishPresentationReceipt()
        if storeAccess.performanceSessionStart == session {
            storeAccess.beginControllerUse(now: time)
        }
        // Running output publishes the native snapshot. Stopped output uses
        // the existing idle consumer, which must never race an audio callback.
        if !playback.outputActive {
            playback.core.processControlsWhileIdle()
            refreshPlayback()
        }
    }
    func configureHardwareIngressAccess() {
        let ingress = hardwareControlIngress
        ingress.updateAccess(storeAccess.hardwareAccessPolicy)
        storeAccess.hardwareAccessDidChange = { [weak ingress] in ingress?.updateAccess($0) }
    }

    let effectDisplay = EffectControlDisplay()
    var effects: [DeckID: [Int: EffectControl]] = [:] { didSet { effectDisplay.publish(effects) } }
    var selectedEffectSlots: [DeckID: Int] = [:]
    let performancePersistence = CoalescingFileWriter<PerformancePreparation>()
    let effectsPersistence = CoalescingFileWriter<[DeckID: [Int: EffectControl]]>()
    let queuePersistence = CoalescingFileWriter<[String]>()
    let arrangements = TrackArrangementValues()
    @ObservationIgnored var sectionColourCaches: [DeckID: SectionColourCache] = [:]
    @ObservationIgnored var arrangementCueCaches: [DeckID: ArrangementCueCache] = [:]
    @ObservationIgnored private var previousArrangementSources: [DeckID: ArrangementSource] = [:]
    var structureAnalyzing: Set<String> = []
    @ObservationIgnored var loadedArrangementWasPaused = false
    @ObservationIgnored var arrangementVersions: [ArrangementSource: Int] = [:]
    @ObservationIgnored var arrangementOrigins: [ArrangementSource: Int] = [:]
    @ObservationIgnored var arrangementContexts: [ArrangementSource: MusicalStructureContext] = [:]
    @ObservationIgnored var arrangementTaskContexts: [ArrangementSource: MusicalStructureContext] = [:]
    @ObservationIgnored var deckArrangementReads: [DeckID: DeckArrangementRead] = [:]
    @ObservationIgnored var arrangementTasks: [ArrangementSource: Task<ArrangementPreparationResult, Never>] = [:]
    @ObservationIgnored var arrangementWriters: [URL: CoalescingFileWriter<ArrangementCache>] = [:]
    @ObservationIgnored private var validatedTraktorCueStates: [DeckID: TraktorLoadCueState] = [:]
    @ObservationIgnored private(set) var localCueInputGeneration: UInt64 = 0
    public var performance = PerformancePreparation() {
        didSet {
            localCueInputGeneration &+= 1
            for (deck, trackID) in loaded {
                controlDisplay[deck].updateCues(performance.cues[trackID] ?? [:], trackID: trackID)
            }
        }
    }
    var analysisConfiguration: AnalysisConfiguration { performance.tempoDetectionRange.configuration }
    let recoveryState = RecoveryState()
    public var frozen: Set<DeckID> = []
    var frozenOnLoad: Set<DeckID> = []
    @ObservationIgnored var controllerJogTouched: Set<DeckID> = []
    @ObservationIgnored var s2MK2ScratchDeadlines: [DeckID: ContinuousClock.Instant] = [:]
    @ObservationIgnored var s2MK2ScratchTasks: [DeckID: Task<Void, Never>] = [:]
    @ObservationIgnored var s2MK2Coasting: Set<DeckID> = []
    @ObservationIgnored var controllerJogTouchCommandDeck: DeckID?
    @ObservationIgnored var controllerCueContacts: [DeckID: ControllerCueContact] = [:]
    struct HotcuePreviewContact {
        enum FreezeDrag {
            case holdingPad, releasedPad
        }

        let slot: Int
        let generation: UInt64
        let frame: Double
        let quantum: Double
        let loop: Range<Double>?
        let slicingLoopEnd: Double?
        var freezeWaveform: ObjectIdentifier? = nil
        var freezeDrag: FreezeDrag? = nil
        var promoted = false
    }
    var hotcuePreviewContacts: [DeckID: HotcuePreviewContact] = [:]
    struct SlicerWaveformContact {
        let owner: ObjectIdentifier
        let ordinaryFreeze: Bool
    }
    @ObservationIgnored var slicerWaveformContacts: [DeckID: SlicerWaveformContact] = [:]
    @ObservationIgnored private var freezeWaveformWindows: [DeckID: (owner: ObjectIdentifier, span: Double)] = [:]
    @ObservationIgnored var controllerPausedJogs: [DeckID: (generation: UInt64, resolution: Double, frame: Double)] = [:]
    @ObservationIgnored var controllerCountJogs: [DeckID: ControllerCountJogMotion] = [:]
    @ObservationIgnored var controllerCountJogTasks: [DeckID: Task<Void, Never>] = [:]
    @ObservationIgnored var controllerCountJogTokens: [DeckID: UUID] = [:]
    @ObservationIgnored var controllerLoopStarts: [DeckID: (generation: UInt64, frame: Double)] = [:]
    @ObservationIgnored var controllerLoopDivisions: [DeckID: ControllerLoopDivision] = [:]
    @ObservationIgnored var controllerJogBendOffsets: [DeckID: Double] = [:]
    @ObservationIgnored var controllerJogBendTasks: [DeckID: Task<Void, Never>] = [:]
    @ObservationIgnored var controllerJogBendTokens: [DeckID: UUID] = [:]
    @ObservationIgnored var controllerPitchBendButtons: [DeckID: ControllerPitchBendButtons] = [:]
    @ObservationIgnored var controllerPitchBendCommandDeck: DeckID?
    public var filterLocked: Set<DeckID> = []
    public var superSlicerFamilies: [DeckID: SuperSlicerFamily] = [:]
    var superSlicerRows: [DeckID: Int] = [:]
    private(set) var browserTrackRevision = 0
    @ObservationIgnored private var storedLibrary: LibrarySnapshot
    @ObservationIgnored private let libraryObservation = ObservationRegistrar()
    @ObservationIgnored public var library: LibrarySnapshot {
        _read {
            libraryObservation.access(self, keyPath: \.library)
            yield storedLibrary
        }
        set {
            let notify = storedLibrary != newValue
            let retiring = BackgroundOwnedValue(storedLibrary)
            withExtendedLifetime(retiring) {
                if notify {
                    libraryObservation.withMutation(of: self, keyPath: \.library) {
                        let changedTracks = !storedLibrary.sharesIndexedTracks(with: newValue)
                        storedLibrary = newValue
                        if changedTracks { browserTrackRevision &+= 1 }
                        localCueInputGeneration &+= 1
                        loadedTrackCache.removeAll(keepingCapacity: true)
                    }
                } else {
                    storedLibrary = newValue
                    loadedTrackCache.removeAll(keepingCapacity: true)
                }
            }
        }
        _modify {
            libraryObservation.access(self, keyPath: \.library)
            libraryObservation.willSet(self, keyPath: \.library)
            defer {
                browserTrackRevision &+= 1
                localCueInputGeneration &+= 1
                loadedTrackCache.removeAll(keepingCapacity: true)
                libraryObservation.didSet(self, keyPath: \.library)
            }
            yield &storedLibrary
        }
    }
    func libraryReadSource() -> BackgroundOwnedValue<LibrarySnapshot> {
        libraryObservation.access(self, keyPath: \.library)
        return BackgroundOwnedValue(storedLibrary)
    }
    func catalogReadSource() -> BackgroundOwnedValue<MusicLibraryCatalog>? {
        _ = musicLibraryCatalogVersion
        return storedMusicLibraryCatalog.map { BackgroundOwnedValue($0) }
    }
    private struct WaveformLoadSource: Hashable {
        let trackID: String
        let audio: AnalysisAudioIdentity
        let configuration: String
        let reference: String?
        let framesPerBin: Int
        let openingFingerprint: String?

        init(_ track: Track) {
            trackID = track.id
            audio = .init(track.analysis)
            configuration = track.analysis.configurationID
            reference = track.analysis.waveformReference
            framesPerBin = track.analysis.waveformFramesPerBin
            openingFingerprint = configuration.hasPrefix("native-") ? track.nativeAudioFingerprint : nil
        }
    }

    struct SavedWaveformOpening {
        private let source: WaveformLoadSource
        let preview: OpeningWaveformPreview
        let display: Track

        init(track: Track, preview: OpeningWaveformPreview) {
            source = .init(track)
            self.preview = preview
            display = preview.displayTrack(from: track)
        }

        func matches(_ track: Track) -> Bool { WaveformLoadSource(track) == source }
    }

    struct NativeWaveformRead {
        private let source: WaveformLoadSource?
        let task: Task<Track?, Never>

        init(track: Track, task: Task<Track?, Never>) {
            source = track.analysis.waveformDecodedFrames == nil ? .init(track) : nil
            self.task = task
        }

        func matches(_ track: Track) -> Bool {
            track.analysis.waveformDecodedFrames == nil && source == WaveformLoadSource(track)
        }
    }

    @ObservationIgnored private var loadedWaveforms: [WaveformLoadSource: AudioAnalysis] = [:]
    private let deckTrackIDs = DeckLoadValues<String>(same: ==)
    private let waveformRevisions = DeckLoadValues<UInt64>()

    private func waveformSource(for deck: DeckID) -> WaveformLoadSource? {
        guard let id = loaded[deck] else { return nil }
        if let track = loadPreparations[deck]?.track, track.id == id { return .init(track) }
        return storedLibrary.track(id: id).map(WaveformLoadSource.init)
    }

    private var retainedWaveformSources: Set<WaveformLoadSource> {
        Set(DeckID.allCases.compactMap { waveformSource(for: $0) }
            + committedPreparations.values.map { WaveformLoadSource($0.track) })
    }

    private func discardUnusedDeckCaches() {
        let retained = retainedWaveformSources
        loadedWaveforms = loadedWaveforms.filter { retained.contains($0.key) }
        for (source, work) in waveformWork where !retained.contains(source) {
            waveformRequests[source] = nil
            work.cancel()
            waveformWork[source] = nil
            preparingWaveformSources.remove(source)
        }
        if !arrangements.isEmpty {
            var sectionSources = Set(retained.map { ArrangementSource(trackID: $0.trackID, audio: $0.audio) })
            sectionSources.formUnion(loadPreparations.values.compactMap { $0.track.arrangementSource })
            sectionSources.formUnion(pendingNativeWaveforms.values.compactMap(\.arrangementSource))
            sectionSources.formUnion(pendingNativeSavedOpening.values.compactMap { $0.display.arrangementSource })
            sectionSources.formUnion(previousArrangementSources.values)
            discardArrangements { !sectionSources.contains($0) }
        }
    }

    func cachedNativePreview(for track: Track) -> Track? {
        let source = track.analysis
        guard source.waveformReference != nil, let cached = loadedWaveforms[WaveformLoadSource(track)],
            source.waveformDecodedFrames == nil, cached.waveformDecodedFrames == nil,
            !cached.waveform.isEmpty
        else { return nil }
        var preview = track
        preview.analysis = source.replacingWaveform(cached.waveform)
        return preview
    }

    /**
     * Keeps the saved opening visible while the complete overview index prepares.
     */
    func pendingNativeDetailWaveform(_ deck: DeckID) -> Track? {
        if let opening = pendingNativeSavedOpening[deck] { return opening.display }
        guard let preview = pendingNativeWaveforms[deck] else { return nil }
        if preview.analysis.waveform.isEmpty {
            return cachedNativePreview(for: preview) ?? preview
        }
        return preview
    }

    private func cacheWaveform(_ analysis: AudioAnalysis, for source: WaveformLoadSource) {
        let previous = loadedWaveforms.updateValue(analysis, forKey: source)
        let cachedCount = max(previous?.waveform.count ?? 0, analysis.waveform.count)
        for deck in DeckID.allCases where loaded[deck] == source.trackID && waveformSource(for: deck) == source {
            if let prepared = loadPreparations[deck]?.track, prepared.id == source.trackID,
                !prepared.analysis.waveform.isEmpty, prepared.analysis.waveform.count >= cachedCount
            {
                continue
            }
            loadedTrackCache[deck] = nil
            waveformRevisions[deck] = (waveformRevisions[deck] ?? 0) &+ 1
        }
    }
    let waveformPreparation = DeckLoadValues<WaveformPreparation>(same: ==)
    public var preparingWaveforms: Set<String> { Set(preparingWaveformSources.map(\.trackID)) }
    private var preparingWaveformSources: Set<WaveformLoadSource> = [] {
        didSet {
            for deck in DeckID.allCases { updateWaveformPreparation(deck) }
        }
    }
    public private(set) var preparingSourceActions: Set<DeckID> = [] {
        didSet {
            for deck in preparingSourceActions.symmetricDifference(oldValue) { updateWaveformPreparation(deck) }
        }
    }
    private func updateWaveformPreparation(_ deck: DeckID) {
        if preparingSourceActions.contains(deck) {
            waveformPreparation[deck] = .audio
        } else if !preparingWaveformSources.isEmpty, let source = waveformSource(for: deck),
            preparingWaveformSources.contains(source)
        {
            waveformPreparation[deck] = .waveform
        } else {
            waveformPreparation[deck] = nil
        }
    }
    @ObservationIgnored private var waveformWork: [WaveformLoadSource: Task<Void, Never>] = [:]
    @ObservationIgnored var magneticGridPreparation: [DeckID: (load: UUID, request: UUID, task: Task<Void, Never>)] = [:]
    @ObservationIgnored var preparedMagneticGridEvents: [DeckID: (load: UUID, events: PreparedMagneticGridEvents)] = [:]
    @ObservationIgnored var pendingMagneticGridFits:
        [DeckID: (request: UUID, preview: BeatGrid, edit: BeatGridEdit, followUps: [MagneticGridFollowUp], task: Task<Void, Never>)] = [:]
    @ObservationIgnored private var waveformRequests: [WaveformLoadSource: UUID] = [:]
    @ObservationIgnored private var waveformShutdown = false
    @ObservationIgnored private var loadedTrackCache: [DeckID: (String, Track?)] = [:]
    var pendingDeckRecall: [DeckID: DeckRecall] = [:]
    @ObservationIgnored var savedDeckRecall: [DeckID: DeckRecall] = [:]
    @ObservationIgnored var deckRecallTargets: [DeckID] = []
    @ObservationIgnored var deckRecallAttempted: Set<DeckID> = []
    @ObservationIgnored var deckRecallAudio: (deck: DeckID, task: Task<Void, Never>)?
    @ObservationIgnored var deckRecallWriteTask: Task<Void, Never>?
    let deckRecallWriter = CoalescingFileWriter<[DeckID: DeckRecall]>()
    var deckRecallURL: URL { store.root.appendingPathComponent(".deck-recall-v1.json") }
    @ObservationIgnored private let gridSyncDeckGeneration = OSAllocatedUnfairLock(initialState: UInt64(0))
    let loadedTrackDecks = LoadedTrackDecks()
    public var loaded: [DeckID: String] = [:] {
        didSet {
            if loaded != oldValue {
                gridSyncDeckGeneration.withLock { $0 &+= 1 }
                loadedTrackDecks.update(loaded)
            }
            for deck in DeckID.allCases where loaded[deck] != oldValue[deck] {
                let trackID = loaded[deck]
                loadedTrackCache[deck] = nil
                deckTrackIDs[deck] = trackID
                let cues = trackID.flatMap { performance.cues[$0] } ?? [:]
                controlDisplay[deck].updateCues(cues, trackID: trackID)
                updateWaveformPreparation(deck)
                if trackID != nil { lastLoadedDeck = deck }
            }
        }
    }
    /// Most recent deck to receive a track. Seeds recommendations when no deck is playing.
    public internal(set) var lastLoadedDeck: DeckID?
    /// Prep list (Queue): browser entry IDs in play order, saved in the workspace.
    public internal(set) var queuedIDs: [String] = []
    /// Decks that show hotcues, and decks whose pads are in delete mode.
    public var hotcuePadsVisible: Set<DeckID> = []
    public var hotcueDeleting: Set<DeckID> = []
    /// Grid edit lock and tap mode, per deck.
    public var gridLocked: Set<DeckID> = []
    @ObservationIgnored var gridWaveformContacts: [DeckID: ObjectIdentifier] = [:]
    @ObservationIgnored var gridViewportBeforeInspection: [DeckID: Double] = [:]
    @ObservationIgnored weak var gridInspectionFrames: PerformanceDisplayFrames?
    #if os(iOS)
        @ObservationIgnored let performanceDisplayFrames =
            UIDevice.current.userInterfaceIdiom == .pad ? PerformanceDisplayFrames(isActive: false) : nil
    #else
        @ObservationIgnored var performanceDisplayFrames: PerformanceDisplayFrames?
    #endif
    @ObservationIgnored var gridInspectionSettlements: [DeckID: GridInspectionSettlement] = [:]
    var gridInspectionZoom: [DeckID: Double] = [:]
    public var gridTapMode: Set<DeckID> = []
    public private(set) var detectingGrids: Set<DeckID> = []
    @ObservationIgnored var gridDetectionTasks: [DeckID: Task<Void, Never>] = [:]
    /// CUE button points, per deck, in source frames.
    public internal(set) var cuePoints: [DeckID: Double] = [:]
    // A preview can move the waveform while the playhead stays in the current section.
    private let deckViewports = DeckLoadValues<Double>(same: ==)
    private let sectionPlayheads = DeckLoadValues<Double>(same: ==)
    func waveformViewport(_ deck: DeckID) -> Double { deckViewports[deck] ?? 0 }
    func sectionHeaderPosition(_ deck: DeckID) -> (playhead: Double, viewport: Double) {
        (sectionPlayheads[deck] ?? 0, waveformViewport(deck))
    }

    public var viewport: [DeckID: Double] = [:] {
        didSet {
            for deck in DeckID.allCases where oldValue[deck] != viewport[deck] {
                deckViewports[deck] = viewport[deck]
            }
        }
    }
    var waveformDragOwners: [DeckID: ObjectIdentifier] = [:]
    @ObservationIgnored var waveformThrowCancellations: [DeckID: (owner: ObjectIdentifier, cancel: () -> Void)] = [:]

    @discardableResult func interruptWaveformThrow(deck: DeckID) -> Bool {
        guard let cancellation = waveformThrowCancellations.removeValue(forKey: deck),
            waveformDragOwners[deck] == cancellation.owner else { return false }
        cancellation.cancel()
        return true
    }
    public private(set) var applyingGrids: Set<DeckID> = []
    var adaptiveUndo: [String: [Preparation]] = [:]
    @ObservationIgnored private var gridInspectionMaps: [DeckID: (
        draft: BeatGrid, basis: BeatGrid, active: BeatGridMap, frames: Int64, shifted: BeatGridMap?
    )] = [:]
    public var gridDraft: [DeckID: BeatGrid] = [:]
    var gridGestureDraft: [DeckID: BeatGrid] = [:]
    public var editing: Set<DeckID> = []
    @ObservationIgnored var playlistScrollHistory = PlaylistScrollHistory()
    public var browserVisible = false {
        didSet {
            if oldValue != browserVisible {
                browserVisibilityID = UUID()
                browserArtworkVisibility.setVisible(browserVisible)
                if browserVisible {
                    dismissedLibrarySelectionID = nil
                    libraryTrackSelection.restoreDisplay()
                }
                else { pauseBrowserArtwork() }
            }
        }
    }
    @ObservationIgnored let browserArtworkWarmup = BrowserArtworkWarmup()
    @ObservationIgnored let browserArtworkVisibility = BrowserArtworkVisibility()
    @ObservationIgnored let browserArtworkGate = PerformanceWorkGate()
    func pauseBrowserArtwork() {
        browserArtworkGate.setProtected(true)
        browserArtworkWarmup.cancel()
    }
    @ObservationIgnored private var browserVisibilityID = UUID()
    @ObservationIgnored weak var activeLibraryWorkspace: WorkspaceLibrary?
    @ObservationIgnored private(set) var dismissedLibrarySelectionID: String?
    struct LibraryLoadPresentation: Equatable {
        let visibilityID: UUID
        let presentationID: UUID
        let selectionRevision: UInt64
        let layoutRevision: UUID?
        let explicit: Bool
    }
    func currentLibraryLoadPresentation(explicit: Bool = false) -> LibraryLoadPresentation? {
        let workspace = activeLibraryWorkspace
        guard browserVisible, explicit || workspace?.panel.isDragging != true else { return nil }
        return .init(visibilityID: browserVisibilityID, presentationID: browserPresentationID,
                     selectionRevision: libraryTrackSelection.revision,
                     layoutRevision: workspace?.layoutRevision, explicit: explicit)
    }
    func revealDeck(for presentation: LibraryLoadPresentation?, deck: DeckID, nativeLoadOwner: UUID? = nil) {
        guard let presentation, presentation == currentLibraryLoadPresentation(explicit: presentation.explicit) else { return }
        let traceOwner = nativeMusic.loadOwners[deck] == nativeLoadOwner ? nativeLoadOwner : nil
        func markDismissal(_ stage: String) {
            if let traceOwner { performanceHealth.markLoad(traceOwner, stage) }
        }
        markDismissal("browserDismissalStarted")
        let workspace = activeLibraryWorkspace
        let selection = selectedTrackID
        let keepsDrawnSelection = workspace?.retainsClippedSelection == true
            && controlDisplay.hasActiveDeck
            && (workspace?.panel.selectedShortcut == .expand || selection.map(LibraryPlaylistOccurrences.isRowID) == true)
        dismissedLibrarySelectionID = selection
        browserLoadDestination = deck
        browserVisible = false
        // Close the retained tablet panel before releasing the search focus.
        // A keyboard resize must not restore the previous open extent.
        if let workspace, !workspace.isAtClosedStop {
            workspace.panel.setPresented(false)
        }
        if workspace?.isAtClosedStop == true { markDismissal("browserPanelClosed") }
        if keepsDrawnSelection {
            libraryTrackSelection.dismissKeepingDisplay()
        } else {
            selectedTrackID = nil
        }
        markDismissal("browserSearchReleaseStarted")
        browserLoadDismissals.send()
        dismissLibraryKeyboard()
        markDismissal("browserDismissalReturned")
    }

    func dismissLibraryKeyboard() {
        #if os(iOS)
            // FocusState belongs to the browser view. End editing in its active
            // key window as well, so a retained view cannot keep the UIKit keyboard.
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let keyWindow = scenes.first { $0.activationState == .foregroundActive }?.windows.first(where: \.isKeyWindow)
            keyWindow?.endEditing(true)
        #endif
    }
    @ObservationIgnored let browserLoadDismissals = PassthroughSubject<Void, Never>()
    @ObservationIgnored private(set) var browserLoadDestination: DeckID?
    @ObservationIgnored public private(set) var browserPresentationID = UUID()
    @ObservationIgnored let browserPresentationRequests = PassthroughSubject<UUID, Never>()
    @ObservationIgnored let deckPanelShortcuts = PassthroughSubject<(deck: DeckID, panel: DeckPanelShortcut), Never>()
    public private(set) var browserPresentationExpands = false
    public var helpVisible = false
    public var suggestionDestination: DeckID?
    private(set) var coverSuggestionReference: DeckID?
    let libraryTrackSelection = LibraryTrackSelection()
    @ObservationIgnored public var selectedTrackID: String? {
        get { libraryTrackSelection.id }
        set { libraryTrackSelection.id = newValue }
    }
    public var suggestions: [Suggestion] = []
    public var suggestionMessage: String?
    private var suggestionWork: Task<Void, Never>?
    private var suggestionRequest = UUID()
    public func flushSuggestions() async { await suggestionWork?.value }
    public var status = ""
    public var importing = false {
        didSet {
            if importing { cancelCloudSyncForPlayback() }
            else { schedulePendingMusicLibraryRefresh() }
        }
    }
    public internal(set) var cloudBusy = false
    @ObservationIgnored var cloudSyncIsAutomatic = false
    public var cloudStatus = "Accepted analysis is shared through iCloud while the decks are idle."
    var cloudVersions: [CloudRecoveryChoice] = []
    @ObservationIgnored var automaticCloudLoop: Task<Void, Never>?
    @ObservationIgnored var automaticCloudRetryAt = Date.distantPast
    var sharedAnalysisTotal: Int?
    var sharedAnalysisTotalIsCurrent = false
    @ObservationIgnored var sharedAnalysisTotalTask: Task<Void, Never>?
    @ObservationIgnored var sharedAnalysisSubmitted = Set<String>()
    @ObservationIgnored var sharedAnalysisNextSubmission = Date.distantPast
    @ObservationIgnored var sharedAnalysisPageTask: Task<Void, Never>?
    @ObservationIgnored var sharedAnalysisRetryAt = Date.distantPast
    @ObservationIgnored var automaticCloudAccount: URL?
    @ObservationIgnored var automaticCloudRead = Set<String>()
    @ObservationIgnored var cloudTask: Task<Void, Never>?
    @ObservationIgnored let cloudSync = CloudPreparationSync()
    @ObservationIgnored let cloudFiles = BackgroundFileWork(label: "org.generikdj.cloud-recovery")
    @ObservationIgnored var macSourceTransferLoop: Task<Void, Never>?
    @ObservationIgnored var macSourceTransferWork: Task<Void, Never>?
    @ObservationIgnored var macSourceTransferActive = false
    public var traktorPreparationRecords = 0
    /// Automatic preparation import shown as a quiet header pill. Nil when idle.
    public private(set) var preparationImport: PreparationImportProgress?
    @ObservationIgnored private var preparationImportGeneration = 0
    @ObservationIgnored private var preparationImportRunning = false
    /// Background analysis status, shown beside the import pill. Nil when idle.
    public internal(set) var analysisProgress: PreparationImportProgress?
    var libraryAnalysisOwner: UUID?
    public var analysisIsRunning: Bool { libraryAnalysisOwner != nil || deckAnalysisIsRunning }
    enum BackgroundAnalysisStatus {
        case idle, queued, running
    }
    var backgroundAnalysisStatus: BackgroundAnalysisStatus = .idle
    public internal(set) var browserHintsVersion: UInt64 = 0
    @ObservationIgnored var collectionHints: [String: BrowserPreparationHint] = [:]
    @ObservationIgnored var analysisHints = NativeAnalysisHints()
    @ObservationIgnored var staleSourcesCleaned = false
    var analysisLogURL: URL { store.root.appendingPathComponent("analysis.log") }
    public var isRecording = false
    public var recordingFinishing = false
    public var recordings: [URL] = []
    public private(set) var recordingTracklists: [URL: URL] = [:]
    private(set) var interruptedRecordings: [URL] = []
    private(set) var recoveringRecordings = false
    @ObservationIgnored private let recordingListReader = BackgroundFileWork(label: "org.generikdj.recording-list")
    @ObservationIgnored private var recordingLimitTask: Task<Void, Never>?
    public private(set) var recordingsRefreshing = false
    @ObservationIgnored private var recordingListWork: Task<Void, Never>?
    @ObservationIgnored private var recordingListPending = false
    public let recordingsDirectory: URL
    public private(set) var recordingStarting = false
    private(set) var recordingStartError: String?
    public private(set) var recordingLocation = ""
    private(set) var recordingLocationOwner: UUID?
    func setRecordingLocation(_ location: String, owner: UUID) {
        guard owner == recordingLocationOwner, playback.setRecordingLocation(location) else { return }
        recordingLocation = location
    }
    public func loadRecording(_ url: URL, deck: DeckID) async {
        guard !importing, recordings.contains(url), playbackSnapshot?[deck].phase.active != true else { return }
        guard !storeAccess.hasActivePerformance, !playback.core.performanceWorkGate.isProtected,
            !playback.isRecording, !playback.recordingFinishing,
            playback.core.playingPads == 0, !playback.core.loopRecorderState.isActive,
            let snapshot = playback.core.snapshot(),
            DeckID.allCases.allSatisfy({ !snapshot[$0].phase.active && !snapshot[$0].touchActive })
        else {
            status = "End the performance before preparing a recording. Prepared tracks remain available in the library."
            return
        }
        let presentation = currentLibraryLoadPresentation()
        pauseBrowserArtwork()
        importing = true
        defer { importing = false }
        do {
            adoptLibrary(try await service.importAudio(url: url, configuration: analysisConfiguration))
            let identity = try await Task.detached(priority: .utility) { try AudioAnalyzer.sha256(url: url) }.value
            loadPreparedTrack(trackID: identity, deck: deck, sourceURL: nil, nativeMetadata: nil,
                              nativeLoadOwner: nil, libraryPresentation: presentation, revealImmediately: true)
            await flushWrites()
            refreshSuggestions()
        } catch { status = error.localizedDescription }
    }
    public func refreshRecordings() {
        recordingListPending = true
        guard recordingListWork == nil else { return }
        recordingsRefreshing = true
        let directory = recordingsDirectory
        recordingListWork = Task {
            while recordingListPending {
                recordingListPending = false
                let saved = await recordingListReader.run { SetRecorder.savedRecordingSnapshot(in: directory) }
                recordings = saved.recordings
                recordingTracklists = saved.tracklists
                interruptedRecordings = saved.interrupted
            }
            recordingsRefreshing = false
            recordingListWork = nil
        }
    }
    public func flushRecordingList() async { await recordingListWork?.value }
    public func recordingTracklist(for recording: URL) -> URL? { recordingTracklists[recording] }

    var canRecoverInterruptedRecordings: Bool {
        !interruptedRecordings.isEmpty && !recoveringRecordings && !recordingStarting
            && !playback.isRecording && !playback.recordingFinishing && !storeAccess.hasActivePerformance
            && playWhenReady.isEmpty && !playback.core.performanceWorkGate.isProtected
            && !WaveformWork.isPaused(playback.core, scope: .stoppedDecks)
    }

    func recoverInterruptedRecordings() async {
        guard canRecoverInterruptedRecordings else { return }
        recoveringRecordings = true
        defer {
            recoveringRecordings = false
            refreshRecordings()
        }
        let sources = interruptedRecordings
        let core = playback.core
        let result = await recordingListReader.run {
            Result {
                try sources.compactMap { source in
                    try SetRecorder.recoverInterruptedRecording(source) {
                        guard !core.performanceWorkGate.isProtected else { throw WaveformWorkPaused() }
                        try WaveformWork.check(core, scope: .stoppedDecks)
                    }
                }
            }
        }
        switch result {
        case .success(let recovered):
            status = recovered.isEmpty ? "No playable audio could be recovered."
                : "Recovered recordings are available in Recordings."
        case .failure(let error) where error is WaveformWorkPaused:
            status = "End the performance to continue recovering recordings."
        case .failure(let error):
            status = error.localizedDescription
        }
    }

    public func toggleRecording() async {
        guard !recordingStarting, !playback.recordingFinishing else { return }
        cancelCloudSyncForPlayback()
        if playback.isRecording {
            recordingLimitTask?.cancel()
            recordingLimitTask = nil
            refreshPlayback()
            await playback.finishRecording()
        } else {
            recordingStartError = nil
            guard !storeAccess.recordingLimitReached(at: Date()) else {
                status = "Free recording time is up. End the performance to reset it, or unlock Recording."
                return
            }
            recordingStarting = true
            recordingLocation = ""
            beginProtectedPerformance()
            do { try await playback.startRecording(directory: recordingsDirectory) } catch
            {
                recordingStartError = error.localizedDescription
                status = error.localizedDescription
            }
            recordingStarting = false
            if playback.isRecording {
                recordingLocationOwner = UUID()
                storeAccess.beginRecording()
                recordingLimitTask?.cancel()
                if let deadline = storeAccess.freeRecordingDeadline {
                    recordingLimitTask = Task { [weak self] in
                        try? await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow)))
                        guard let self, !Task.isCancelled, playback.isRecording,
                            storeAccess.recordingLimitReached(at: Date())
                        else { return }
                        recordingLimitTask = nil
                        status = "Free recording time is up. Playback continues."
                        await toggleRecording()
                    }
                }
            }
        }
        refreshPlayback()
        refreshRecordings()
        await flushRecordingList()
    }
    @ObservationIgnored private var storedMusicLibraryCatalog: MusicLibraryCatalog?
    public private(set) var musicLibraryCatalogVersion: UInt64 = 0
    private(set) var musicLibraryAvailabilityCurrent = false
    public var musicLibraryCatalog: MusicLibraryCatalog? {
        get {
            _ = musicLibraryCatalogVersion
            return storedMusicLibraryCatalog
        }
        set {
            let retiring = storedMusicLibraryCatalog.map { BackgroundOwnedValue($0) }
            withExtendedLifetime(retiring) {
                storedMusicLibraryCatalog = newValue
                musicLibraryCatalogVersion &+= 1
            }
        }
    }
    public var musicLibraryRefreshing = false
    @ObservationIgnored private(set) var musicLibraryRefreshTask: Task<Void, Never>?
    public private(set) var musicLibraryPreparing = false
    @ObservationIgnored private var musicLibraryImportTask: Task<Void, Never>?
    public func startMusicLibraryImport(_ ids: Set<String>) {
        guard !importing, !musicLibraryRefreshing, musicLibraryImportTask == nil, !ids.isEmpty else { return }
        musicLibraryPreparing = true
        musicLibraryImportTask = Task {
            await importMusicLibraryItems(ids)
            musicLibraryPreparing = false
            musicLibraryImportTask = nil
        }
    }
    public func cancelMusicLibraryImport() { musicLibraryImportTask?.cancel() }
    public func flushMusicLibraryImport() async { await musicLibraryImportTask?.value }
    var musicLibraryNotices = MusicLibraryNotices()
    var libraryAnalysisWarnings: [String: LibraryAnalysisWarning] = [:]
    var musicLibraryAccessNotice = MusicLibraryAccessNotice()
    var unreadMusicLibraryNoticeCount: Int {
        musicLibraryNotices.unreadCount + musicLibraryAccessNotice.unreadCount
    }
    public var musicLibraryError: String? {
        get { musicLibraryAccessNotice.message }
        set { musicLibraryAccessNotice.message = newValue }
    }
    /// Songs the browser can list: on-device Music items and app-managed tracks.
    public var browsableSongCount: Int {
        guard let catalog = musicLibraryCatalog else { return library.tracks.count }
        let known = Set(catalog.items.lazy.filter(\.isOnDevice).map(\.source))
        let appManaged = library.tracks.lazy.filter {
            $0.nativeLibraryOnly != true && !($0.musicLibrarySources ?? []).contains(where: known.contains)
        }
        return catalog.onDeviceItemCount + appManaged.count
    }
    public var libraryFooterText: String {
        if !status.isEmpty { return status }
        if let musicLibraryError { return "Music library unavailable: \(musicLibraryError)" }
        let count = browsableSongCount
        return count == 1 ? "1 song" : "\(count) songs"
    }
    public var musicLibraryFailures: [String: String] { musicLibraryNotices.failures }
    public var musicLibraryProgress = ""
    let musicLibraryProvider: any LocalMusicLibraryProviding
    @ObservationIgnored let nativeMusic = NativeMusicSessionState()
    let importAccess = SecurityScopedFileAccess()
    private let musicImportFileWork = BackgroundFileWork(label: "org.generikdj.music-import-cleanup")
    @ObservationIgnored private let keyImportFileWork = BackgroundFileWork(label: "org.generikdj.key-import")
    public var preparingPlayback: Set<DeckID> = [] {
        didSet { updatePreparingDecks(preparingPlayback.symmetricDifference(oldValue)) }
    }
    public let pendingNativeWaveforms = DeckLoadValues<Track>()
    let pendingNativeSavedOpening = DeckLoadValues<SavedWaveformOpening>()
    @ObservationIgnored var nativePreviewReads: [DeckID: NativeWaveformRead] = [:]
    public let pendingNativeSelection = DeckLoadValues<MusicLibraryItem>(same: ==)
    public let trackLoadFailures = DeckLoadValues<String>(same: ==)
    var preparingNativeMusic: Set<DeckID> = [] {
        didSet { updatePreparingDecks(preparingNativeMusic.symmetricDifference(oldValue)) }
    }
    private let preparingDecks = DeckLoadValues<Bool>(same: ==)
    private func updatePreparingDecks(_ changed: Set<DeckID>) {
        for deck in changed {
            preparingDecks[deck] = preparingPlayback.contains(deck) || preparingNativeMusic.contains(deck)
        }
    }
    func isPreparingTrack(_ deck: DeckID) -> Bool { preparingDecks[deck] == true }
    public var preparingTrack: Set<DeckID> { preparingPlayback.union(preparingNativeMusic) }
    public var previewing: Set<DeckID> = [] {
        didSet {
            if !releasedStripePreviews.isSubset(of: previewing) { releasedStripePreviews.formIntersection(previewing) }
        }
    }
    var releasedStripePreviews: Set<DeckID> = [] {
        didSet {
            for deck in oldValue where !releasedStripePreviews.contains(deck) {
                pendingStripeJumps[deck] = nil
                s4StripePreviews[deck] = nil
            }
        }
    }
    @ObservationIgnored var pendingStripeJumps: [DeckID: UInt64] = [:]
    @ObservationIgnored var s4StripePreviews: [DeckID: UInt64] = [:]
    struct StoppedStripePlayhead: Equatable {
        let owner: UUID
        let generation: UInt64
        let frame: Double
    }
    var stoppedStripePlayheads: [DeckID: StoppedStripePlayhead] = [:]

    func stoppedStripeGeneration(_ deck: DeckID, acceptingReleasedThrow: Bool = false) -> UInt64? {
        guard !editing.contains(deck), !frozen.contains(deck), !isPreparingTrack(deck),
              pendingNativeSelection[deck] == nil, let generation = waveformPlayback(deck)?.generation,
              let state = playback.core.snapshot()?[deck], state.generation == generation,
              state.phase == .ready || state.phase == .paused,
              !state.touchActive || acceptingReleasedThrow else { return nil }
        return generation
    }

    func displayedStripePlayhead(_ deck: DeckID) -> Double? {
        let provisional = frozen.contains(deck) ? nil : stoppedStripePlayheads[deck]
        let marker = provisional.map { (frame: $0.frame, generation: $0.generation) }
        guard !editing.contains(deck),
            let (frame, generation) = marker ?? playback.pendingFreezeCue(deck),
            let state = waveformTransport(deck), state.generation == generation,
            state.phase == .ready || state.phase == .paused
        else { return nil }
        return frame
    }

    func clearStoppedStripePlayhead(_ deck: DeckID, owner: UUID) {
        if stoppedStripePlayheads[deck]?.owner == owner { stoppedStripePlayheads[deck] = nil }
    }

    @discardableResult func commitStoppedStripePlayhead(
        _ deck: DeckID, owner: UUID, generation: UInt64, frame: Double, beforeFreeze: Bool = false,
        interruptedThrow: Bool = false
    ) -> Bool {
        guard stoppedStripeGeneration(deck, acceptingReleasedThrow: interruptedThrow) == generation else {
            clearStoppedStripePlayhead(deck, owner: owner)
            returnToPlayhead(deck: deck)
            return false
        }
        let accepted: Bool
        do {
            if interruptedThrow, playback.core.snapshot()?[deck].touchActive == true || playback.hasPendingTouchRelease(deck) {
                // A streamed throw release can still be pending. The new exact drop
                // supersedes that release rather than letting it seek back afterward.
                try playback.dropWaveform(at: frame, snap: false, deck: deck)
                clearStoppedStripePlayhead(deck, owner: owner)
                viewport[deck] = frame
            } else {
                try playback.seekStoppedPreview(
                    to: frame, deck: deck, generation: generation, beforeFreeze: beforeFreeze
                ) { [weak self] in
                    self?.clearStoppedStripePlayhead(deck, owner: owner)
                }
                if beforeFreeze { clearStoppedStripePlayhead(deck, owner: owner) }
            }
            accepted = true
        } catch {
            clearStoppedStripePlayhead(deck, owner: owner)
            status = error.localizedDescription
            accepted = false
        }
        previewing.remove(deck)
        refreshPlayback()
        return accepted
    }
    func canReturnFromStripePreview(_ deck: DeckID) -> Bool {
        #if os(iOS)
            if s4StripePreviews[deck] != nil && s4Controls.gridEditing.contains(deck) { return false }
        #endif
        return releasedStripePreviews.contains(deck) && previewing.contains(deck) && !editing.contains(deck)
            && !frozen.contains(deck) && !isPreparingTrack(deck) && pendingNativeSelection[deck] == nil
    }
    let controlDisplay = PlaybackControlDisplay()
    private let stripePlaybackMarkers = DeckLoadValues<StripePlaybackMarkers>(same: ==)
    @ObservationIgnored let mixerFaderInputs = MixerFaderInputValues()
    public var playbackSnapshot: PlaybackSnapshot? {
        didSet {
            controlDisplay.update(playbackSnapshot, pendingPlay: playback.deferredPlayDecks) { deck in
                playback.hasPendingTouch(deck) || playback.hasPendingTouchRelease(deck)
            }
            updateDeckReadouts(playbackSnapshot)
            for deck in DeckID.allCases {
                let state = playbackSnapshot?[deck]
                if oldValue?[deck].sourceFrame != state?.sourceFrame { sectionPlayheads[deck] = state?.sourceFrame }
                stripePlaybackMarkers[deck] = state.map(StripePlaybackMarkers.init)
            }
            let wasPlaying = DeckID.allCases.contains {
                oldValue?[$0].phase.active == true || oldValue?[$0].touchActive == true
            }
            updateArrangementScheduling(wasPlaying: wasPlaying)
            updateDeckAnalysisScheduling(wasPlaying: wasPlaying)
        }
    }
    private var mixerPreferences = MixerPreferences()
    public private(set) var bassAssistanceMeter = BassAssistanceMeter()
    public var bassAssistanceMode: BassAssistanceMode {
        get { mixerPreferences.bassAssistance ?? .off }
        set {
            guard newValue != bassAssistanceMode else { return }
            mixerPreferences.bassAssistance = newValue
            playback.core.setBassAssistance(newValue)
            persistMixerPreferences()
        }
    }
    private let mixerPersistence = CoalescingFileWriter<MixerPreferences>()
    let collectionPlaylists: LibraryCollectionPlaylists
    @ObservationIgnored let performanceHealth = PerformanceHealthRecorder()
    @ObservationIgnored let performanceHealthWriter = CoalescingFileWriter<PerformanceHealthReport>()
    public internal(set) var performanceReportAvailable = false
    public internal(set) var performanceReportError = ""
    private var mixerPreferencesURL: URL { store.root.appendingPathComponent("mixer-preferences.json") }
    public func persistMixerPreferences() {
        let url = mixerPreferencesURL
        mixerPersistence.enqueue(
            mixerPreferences, write: { try $0.save(to: url) }, reportError: { [weak self] in self?.status = $0 })
    }
    public func flushPreferenceWrites() async {
        await flushDeckRecallWrites()
        await mixerPersistence.flush()
        await collectionPlaylists.flush()
        await recommendationHistoryWriter.flush()
        await iPadHistoryOpening?.value
        await iPadHistoryWriter.flush()
        await queuePersistence.flush()
        await flushPerformanceWrites()
        #if os(iOS)
            await s4EffectGroupWriter.flush()
        #endif
        for writer in Array(arrangementWriters.values) { await writer.flush() }
    }
    public func finishForShutdown() async {
        browserArtworkVisibility.finish()
        pauseBrowserArtwork()
        await liveStems.finish(playback: playback)
        waveformShutdown = true
        beginNativeMusicShutdown()
        let sectionTasks = Array(arrangementTasks.values)
        for task in sectionTasks { task.cancel() }
        stopAutomaticPreparationSharing()
        savePerformanceHealth(force: true)
        await performanceHealthWriter.flush()
        for task in sectionTasks { _ = await task.value }
        await sharedAnalysisPageTask?.value
        await macSourceTransferWork?.value
        await cloudTask?.value
        pauseDeckRecall()
        let magneticTasks = magneticGridPreparation.values.map(\.task)
        for task in magneticTasks { task.cancel() }
        for task in magneticTasks { await task.value }
        for task in nativeWaveformTasks.values { task.cancel() }
        for task in Array(nativeWaveformTasks.values) { await task.value }
        for task in deckAnalysisTasks.values { task.cancel() }
        for task in Array(deckAnalysisTasks.values) { await task.value }
        musicLibraryRefreshTask?.cancel()
        waveformRequests.removeAll()
        for task in waveformWork.values { task.cancel() }
        waveformWork.removeAll()
        preparingWaveformSources.removeAll()
        stopAudio()
        cancelMusicLibraryImport()
        await flushNativeMusicLoads()
        await flushNativeMusicAnalysis()
        await flushMusicLibraryImport()
        await playback.finishRecording()
        await flushPreferenceWrites()
        await flushHistoryWrites()
        await flushWrites()
        await flushRecordingList()
        await drainQueuedBackgroundRetirements()
    }
    public func pauseVisualUpdates() {
        pauseDeckRecall()
        savePerformanceHealth(force: true)
        performanceHealth.resetMonitorClock()
        playbackMonitor?.cancel()
        playbackMonitor = nil
    }
    public func prepareForBackground() async {
        if let snapshot = playback.core.snapshot() { captureDeckRecall(snapshot, includingPlaying: true) }
        await performanceHealthWriter.flush()
        persistMixerPreferences()
        await flushPreferenceWrites()
        await flushHistoryWrites()
    }
    public var outputRoute: AudioOutputRoute = .stereoMaster
    public private(set) var automaticOutputDevice: String?
    private static let controllerLightingKey = "controllers.lighting"
    private var controllerLightOptions = UserDefaults.standard.data(forKey: controllerLightingKey)
        .flatMap { try? JSONDecoder().decode([String: ControllerPlaybackLights.Options].self, from: $0) } ?? [:]

    func lightOptions(for name: String) -> ControllerPlaybackLights.Options {
        controllerLightOptions[name] ?? .init()
    }

    func setLightOptions(_ options: ControllerPlaybackLights.Options, for name: String) {
        controllerLightOptions[name] = options
        if let encoded = try? JSONEncoder().encode(controllerLightOptions) {
            UserDefaults.standard.set(encoded, forKey: Self.controllerLightingKey)
        }
    }

    public var z1Enabled = false
    public var z1Status = "Z1 disabled"
    private var z1Mapper = Z1ControlMapper()
    private var z1Mode = false
    #if os(macOS)
        private var z1Connection: Z1HIDConnection?
    #elseif os(iOS)
        private var z1Connection: Z1AccessoryWorkerConnection?
        @ObservationIgnored var s2MK1Bridge: TraktorHIDBridgeConnection?
        var s2MK1Receiving = false
        @ObservationIgnored var s2MK1Controls = S2MK1Controls()
        @ObservationIgnored var s2MK1LoopTrims: [DeckID: S2MK1LoopTrim] = [:]
        @ObservationIgnored var s2MK1Performance = S4MK2Performance(sliceCount: 4)
        var s2MK2Connection: NIControllerAccessoryConnection?
        var s2MK2Status = "Waiting for S2 Mk2."
        @ObservationIgnored var s2MK2Controls = S2MK2Controls()
        @ObservationIgnored var s2MK2Performance = S4MK2Performance(sliceCount: 4)
        @ObservationIgnored var s2MK2MicPending = false
        @ObservationIgnored var s2MK2MicRequest: Task<Void, Never>?
        var s2Connection: NIControllerAccessoryConnection?
        var s3Connection: NIControllerAccessoryConnection?
        var s4Connection: NIControllerAccessoryConnection?
        @ObservationIgnored var beatpadConnection: BeatpadMIDIConnection?
        @ObservationIgnored var beatpadControls = BeatpadControls()
        @ObservationIgnored var beatpadPerformance = S4MK2Performance(sliceCount: 4)
        @ObservationIgnored var beatpadInstantFX: [DeckID: (slot: Int, effect: EffectControl)] = [:]
        var beatpadStatus = "Waiting for the original Beatpad."
        @ObservationIgnored var traktorStemMixes: [DeckID: TraktorStemMix] = [:]
        @ObservationIgnored var factorySessions: [TraktorFactoryModel: TraktorFactorySession] = [:]
        @ObservationIgnored var factoryPerformance: [TraktorFactoryModel: S4MK2Performance] = [:]
        @ObservationIgnored var nextFactoryDiscovery: ContinuousClock.Instant?
        var receivingFactoryControllers: [TraktorFactoryModel] = []
        @ObservationIgnored var s4MK1Bridge: TraktorHIDBridgeConnection?
        @ObservationIgnored var s4MK1Controls = S4MK1Controls()
        @ObservationIgnored var s4MK1Performance = S4MK2Performance()
        @ObservationIgnored var s4MK1LoopTrims: [DeckID: S2MK1LoopTrim] = [:]
        @ObservationIgnored var s4MK1CopySource: S4MK1CopyTarget?
        @ObservationIgnored var s4MK1ReferenceBPM = 0.0
        @ObservationIgnored var s4MK1ClockDeck: (deck: DeckID, generation: UInt64)?
        @ObservationIgnored var s4MK1ExportTask: Task<Void, Never>?
        @ObservationIgnored var s4MK1RecorderTask: Task<Void, Never>?
        @ObservationIgnored var s4MK1RecorderReady = false
        @ObservationIgnored var s4MK1PendingRecorder: [PerformanceLoopRecorderAction] = []
        var s4MK1Receiving = false
        var s4MK1InputStatus: String?
        var s4MK3Bridge: (any S4MK3ReportConnection)?
        @ObservationIgnored var z1MK2Bridge: TraktorHIDBridgeConnection?
        @ObservationIgnored var x1MK3Bridge: TraktorHIDBridgeConnection?
        var z1MK2Receiving = false
        var x1MK3Receiving = false
        @ObservationIgnored var z1MK2Controls = Z1MK2Controls()
        @ObservationIgnored var z1MK2StemPickup: [DeckID: (generation: UInt64, knobs: [Int: ControllerMIDITakeoverState])] = [:]
        @ObservationIgnored var z1MK2Takeover: [DeckID: [ControllerAction: ControllerMIDITakeoverState]] = [:]
        @ObservationIgnored var z1MK2FXEnabled: Set<DeckID> = []
        @ObservationIgnored var x1MK3Controls = X1MK3Controls()
        @ObservationIgnored var nextX1PatternScreen: ContinuousClock.Instant?
        @ObservationIgnored var patternKits: [PatternKitArchive.Info] = []
        @ObservationIgnored var patternKitLoad: Task<Void, Never>?
        @ObservationIgnored var patternKitImporting = false
        @ObservationIgnored var x1Patterns = [TraktorPatternUnit(), TraktorPatternUnit()]
        @ObservationIgnored var x1MK3Performance = S4MK2Performance()
        @ObservationIgnored var s4MK3DirectTransport: (any S4MK3ReportConnection)?
        var s4MK3AudioDevice: String { s4MK3DirectTransport == nil ? "S4 Mk3 Bridge" : "S4 Mk3" }
        var s4MK3ConnectedStatus: String { "\(s4MK3AudioDevice) controls connected." }
        var s4MK3WaitingStatus: String { "Waiting for \(s4MK3AudioDevice)." }
        var s4MK3BridgeStatus = "Waiting for S4 Mk3 bridge."
        @ObservationIgnored var s4MK3NextScreenUpdate: ContinuousClock.Instant?
        @ObservationIgnored var s4MK3Controls = S4MK3Controls()
        @ObservationIgnored var s4MK3Performance = S4MK2Performance()
        var s4Status = "Waiting for S4 Mk2."
        @ObservationIgnored var s4Controls = S4MK2Controls()
        @ObservationIgnored var s4Performance = S4MK2Performance()
        @ObservationIgnored var storedS4EffectGroup: [EffectControl]?
        @ObservationIgnored let s4EffectGroupWriter = CoalescingFileWriter<[EffectControl]>()
        @ObservationIgnored var s3Controls = S3Controls()
        var s3Status = "Waiting for S3."
        @ObservationIgnored var s3EXTLine = false
        @ObservationIgnored var s3EXTCue = false
        @ObservationIgnored var s3EXTTrim = 1.0
        @ObservationIgnored var s3EXTLevel = 0.0
        @ObservationIgnored var s3EXTRequest: Task<Void, Never>?
        @ObservationIgnored var s3PreviewHeld = false
        @ObservationIgnored var s3PreviewEntry: LibraryBrowserEntry?
        @ObservationIgnored var s3PreviewTask: Task<Void, Never>?
        @ObservationIgnored var s3PreviewGeneration: UInt64 = 0
        @ObservationIgnored var s3PreviewPosition = 0.0
        @ObservationIgnored var s3PreviewFrames: Int64 = 0
        @ObservationIgnored var s3Takeover: [DeckID: [ControllerAction: ControllerMIDITakeoverState]] = [:]
        @ObservationIgnored var s3ExtraPots: [DeckID: [ControllerAction: Double]] = [:]
        @ObservationIgnored var nativePrimedMixer: Set<DeckID> = []
        @ObservationIgnored var s3PendingFX: [DeckID: S2MixerFX] = [:]
        @ObservationIgnored var s3FXEnabled = Set(DeckID.allCases)
        @ObservationIgnored var s3JumpBeats: [DeckID: Double] = [:]
        var s2Controls = S2MK3Controls()
        var s2Takeover: [ControllerAction: ControllerMIDITakeoverState] = [:]
        var s2LastScratch: [DeckID: TimeInterval] = [:]
        var s2Status = "Waiting for S2 Mk3."
        @ObservationIgnored var s2Quantize = true
        @ObservationIgnored var s2BrowserCommands: [S2BrowserCommand] = []
        @ObservationIgnored var factoryBrowserRows: [String] = []
        @ObservationIgnored var factoryBrowserSelection = 0
        var s2BrowserRevision: UInt64 = 0
        @ObservationIgnored var s2SampleSlots: [Int: UInt64] = [:]
        @ObservationIgnored var s2SampleLoad: Task<Void, Never>?
        @ObservationIgnored var s2MicRequest: Task<Void, Never>?
        @ObservationIgnored var s2FX: [DeckID: S2MixerFX] = [:]
        @ObservationIgnored var s2FXSlots: [DeckID: Int] = [:]
        @ObservationIgnored var s2FXAmount: [DeckID: Double] = [:]
        @ObservationIgnored var s2RollGenerations: [DeckID: UInt64] = [:]
    #endif
    @ObservationIgnored var s2MetronomeGenerations: [DeckID: UInt64] = [:]
    @ObservationIgnored var s2Grids: [DeckID: S2GridContact] = [:]
    @ObservationIgnored var s4ClosedGrids: [DeckID: [S2GridContact]] = [:]
    public func toggleZ1() {
        #if os(iOS)
            UserDefaults.standard.set(!z1Enabled, forKey: "controllers.nativeZ1.enabled")
        #endif
        #if os(macOS) || os(iOS)
            if z1Enabled {
                z1Connection?.stop()
                z1Connection = nil
                z1Enabled = false
                z1Mapper.reset()
                return
            }
            #if os(macOS)
                configureHardwareIngressAccess()
                let connection = Z1HIDConnection(cueIngress: hardwareControlIngress)
                connection.onState = { [weak self] text, calibration in
                    self?.applyZ1ConnectionState(text, mapper: Z1ControlMapper(calibration: calibration))
                }
                connection.onReports = { [weak self] reports in self?.receiveHardwareZ1Reports(reports) }
            #else
                if controllerInput.originalZ1Bridge { controllerInput.setBridgeMode(false) }
                configureHardwareIngressAccess()
                let connection = Z1AccessoryWorkerConnection(cueIngress: hardwareControlIngress)
                connection.onState = { [weak self] text, mapper in
                    self?.applyZ1ConnectionState(text, mapper: mapper ?? Z1ControlMapper())
                }
                connection.onReports = { [weak self] reports in
                    guard let self else { return }
                    receiveHardwareZ1Reports(reports)
                }
            #endif
            do {
                try connection.start()
                z1Connection = connection
                z1Enabled = true
            } catch { status = error.localizedDescription }
        #endif
    }
    func applyZ1ConnectionState(_ text: String, mapper: Z1ControlMapper) {
        z1Status = text
        z1Mapper = mapper
    }
    public func receiveZ1(_ report: Z1InputReport) {
        receiveZ1Reports(CollectionOfOne(report), refresh: refreshPlayback)
    }
    func receiveZ1Reports(_ reports: some Sequence<Z1InputReport>, refresh: () -> Void) {
        var mixerChanged = false
        for report in reports { receiveZ1Report(report, mixerChanged: &mixerChanged, refresh: refresh) }
        if mixerChanged { refresh() }
    }
    func receiveHardwareZ1Reports(_ reports: [HardwareZ1Report]) {
        var mixerChanged = false
        for delivery in reports {
            receiveZ1Report(delivery.report, mixerChanged: &mixerChanged,
                            hardwareOwnsCue: true, refresh: refreshPlayback)
        }
        if mixerChanged { refreshPlayback() }
    }
    private func receiveZ1Report(_ report: Z1InputReport, mixerChanged: inout Bool,
                                 hardwareOwnsCue: Bool = false, refresh: () -> Void) {
        guard acceptControllerInput() else {
            // Keep the mapper in sync with worker-consumed edges after an
            // async receipt, even if the controller allowance expired meanwhile.
            if hardwareOwnsCue { _ = z1Mapper.consume(report) }
            return
        }
        if z1Mode != report.mode {
            z1Mode = report.mode
            mixerChanged = true
        }
        func publishPendingMixerState() {
            if mixerChanged {
                refresh()
                mixerChanged = false
            }
        }
        for action in z1Mapper.consume(report) {
            switch action {
            case .mixer(let parameter, let value, let deck):
                if !(hardwareOwnsCue && parameter == .cueBlend),
                   submitMixer(parameter, value: value, deck: deck) { mixerChanged = true }
            case .nativeEQ(let deck, let low, let mid, let high):
                if submitEQ(.init(low: low, mid: mid, high: high), deck: deck) { mixerChanged = true }
            case .play(let deck):
                publishPendingMixerState()
                pressPlay(deck: deck, source: .controller)
            case .cue(let deck):
                if !hardwareOwnsCue, submitHeadphoneCueToggle(deck: deck) { mixerChanged = true }
            case .filter(let deck):
                publishPendingMixerState()
                let value = playbackSnapshot?[deck].mixer.filterEnabled == true ? 0.0 : 1.0
                if submitMixer(.filterEnabled, value: value, deck: deck) { mixerChanged = true }
            case .fxMode(let deck):
                status =
                    "Deck \(deck.rawValue.uppercased()): \(z1Mapper.fxDecks.contains(deck) ? "FX" : "Filter") controls"
            case .nativeFilterFX(let deck, let position, let changesMode):
                let effectMode = z1Mapper.fxDecks.contains(deck)
                if !changesMode && !effectMode { publishPendingMixerState() }
                if applyNativeZ1FilterFX(deck: deck, position: position, effectMode: effectMode, changesMode: changesMode) {
                    mixerChanged = true
                }
                if changesMode {
                    status = "Deck \(deck.rawValue.uppercased()): \(effectMode ? "FX" : "Filter") controls"
                }
            case .effectParameter(let x, let deck): setHardwareEffectX(x, deck: deck)
            case .effectToggle(let deck): toggleHardwareEffect(deck: deck)
            }
        }
    }
    func configureZ1Bridge(_ calibration: Z1CrossfaderCalibration?) {
        z1Mapper = Z1ControlMapper(calibration: calibration)
        z1Mode = false
    }
    public func setOutputRoute(_ route: AudioOutputRoute) {
        do {
            try playback.setOutputRoute(route)
            outputRoute = playback.outputRoute
            refreshPlayback()
        } catch { status = error.localizedDescription }
    }
    public let playback: PlaybackController
    let liveStems = LiveStemSessions()
    public private(set) var calibration: SuggestionCalibration?
    public let store: WorkspaceStore
    let headerArtwork: HeaderArtwork
    public let storeAccess: StoreAccess
    private typealias OpenedWorkspace = (snapshot: LibrarySnapshot, service: LibraryService, hints: NativeAnalysisHints)
    @ObservationIgnored private var workspaceOpening: Task<OpenedWorkspace, Error>?
    @ObservationIgnored private var workspaceService: LibraryService?
    private(set) var workspaceReady = false

    var service: LibraryService {
        get async throws {
            if let workspaceService { return workspaceService }
            guard let workspaceOpening else { throw CancellationError() }
            let opened = try await workspaceOpening.value
            if let workspaceService { return workspaceService }
            calibration = opened.snapshot.calibration
            analysisHints = opened.hints
            adoptLibrary(opened.snapshot)
            browserHintsVersion &+= 1
            workspaceService = opened.service
            self.workspaceOpening = nil
            workspaceReady = true
            return opened.service
        }
    }

    func prepareWorkspaceForUse() async -> Bool {
        do {
            _ = try await service
            return !Task.isCancelled
        } catch is CancellationError {
            return false
        } catch {
            status = "Cannot open the workspace. Saved preparation is retained. \(error.localizedDescription)"
            return false
        }
    }
    private let sessionID = UUID()
    private var adaptiveTapTempos: [DeckID: TapTempo] = [:]
    private var beatFixTaps = BeatFixTapSequence()
    // Audio readiness has its own ordered tail; full-library persistence never gates a load.
    var playbackLoads: Task<Void, Never>?
    var preparationWrites: Task<Void, Never>?
    @ObservationIgnored private var pendingPreparations: [String: (token: UUID, value: Preparation)] = [:]
    var historyWrites: Task<Void, Never>?
    private var recordedGenerationPairs = Set<String>()
    @ObservationIgnored private var recommendationHistory = PerformanceRecommendationHistory()
    @ObservationIgnored private var recommendationGenerations: [DeckID: UInt64] = [:]
    @ObservationIgnored private var recommendationOutputBoundary: UInt64 = 0
    @ObservationIgnored private let recommendationHistoryWriter = CoalescingFileWriter<PerformanceRecommendationHistory>()
    private(set) var recommendationPlaybackRevision: UInt64 = 0
    let usesIPadRecommendationHistory: Bool
    @ObservationIgnored private var iPadHistory = IPadRecommendationHistory()
    @ObservationIgnored private var iPadHistoryOpening: Task<Void, Never>?
    @ObservationIgnored private let iPadHistoryWriter = CoalescingFileWriter<[IPadRecommendationHistory.Mix]>()
    private(set) var iPadRecommendationRevision: UInt64 = 0
    var iPadRecentRecommendationLoads: [String: Date] { iPadHistory.recentLoads }

    func iPadRecommendationPartner(for seed: LibraryBrowserEntry) -> Set<String> {
        iPadHistory.partner(for: Set(BrowserRecommendations.identities(of: seed)))
    }

    private func openIPadRecommendationHistory() {
        let url = store.root.appendingPathComponent(IPadRecommendationHistory.filename)
        let read = Task.detached(priority: .utility) {
            (try? JSONDecoder().decode([IPadRecommendationHistory.Mix].self, from: Data(contentsOf: url))) ?? []
        }
        iPadHistoryOpening = Task { [weak self] in
            let saved = await read.value
            guard let self else { return }
            let hasNewMixes = !iPadHistory.mixes.isEmpty
            iPadHistory.restore(saved)
            iPadHistoryOpening = nil
            if !saved.isEmpty { iPadRecommendationRevision &+= 1 }
            if hasNewMixes { persistIPadRecommendationHistory() }
        }
    }

    private func persistIPadRecommendationHistory() {
        guard iPadHistoryOpening == nil else { return }
        let url = store.root.appendingPathComponent(IPadRecommendationHistory.filename)
        iPadHistoryWriter.enqueue(
            iPadHistory.mixes,
            write: { try JSONEncoder().encode($0).write(to: url, options: .atomic) },
            reportError: { [weak self] in self?.status = $0 })
    }

    private func retainIPadRecommendations(_ snapshot: PlaybackSnapshot) {
        var changed = false
        for deck in snapshot.deckIDs {
            let state = snapshot[deck]
            let committed = committedPreparations[deck]
            guard committed == nil || committed?.generation == state.generation else { continue }
            if iPadHistory.observeLoad(
                deck, generation: committed?.generation,
                identities: Set(committed.map { BrowserRecommendations.identities(of: LibraryBrowserEntry(track: $0.track)) } ?? []),
                now: Date()
            ) { changed = true }
            if iPadHistory.needsMasterCheck(deck, generation: state.generation), controllerCueContacts[deck] == nil,
                PerformanceRecommendationHistory.isOnMaster(state, after: recommendationOutputBoundary)
            {
                iPadHistory.markHeard(deck, generation: state.generation)
            }
        }
        let a = snapshot.a
        let b = snapshot.b
        let playing = a.phase == .playing && b.phase == .playing
            && a.generation == committedPreparations[.a]?.generation
            && b.generation == committedPreparations[.b]?.generation
        if iPadHistory.observeMix(
            starts: playing ? (a.lastStartOutputFrame, b.lastStartOutputFrame) : nil,
            centredPairedFrames: snapshot.centredPairedFrames ?? 0, sampleRate: snapshot.sampleRate
        ) {
            changed = true
            persistIPadRecommendationHistory()
        }
        if changed { iPadRecommendationRevision &+= 1 }
    }
    var performedRecommendationIDs: Set<String> {
        _ = recommendationPlaybackRevision
        return recommendationHistory.identities
    }

    private func persistRecommendationHistory() {
        let url = store.root.appendingPathComponent(PerformanceRecommendationHistory.filename)
        recommendationHistoryWriter.enqueue(
            recommendationHistory,
            write: { try JSONEncoder().encode($0).write(to: url, options: .atomic) },
            reportError: { _ in })
    }

    private func resetRecommendationHistory(startedAt: Date?) {
        recommendationGenerations.removeAll()
        let hadTracks = !recommendationHistory.identities.isEmpty
        recommendationHistory = .init(startedAt: startedAt)
        if hadTracks {
            recommendationPlaybackRevision &+= 1
            refreshSuggestions()
            persistRecommendationHistory()
        }
    }

    private func retainPerformanceRecommendations(_ snapshot: PlaybackSnapshot) {
        guard snapshot.anyDeckActive, let startedAt = storeAccess.performanceSessionStart else { return }
        if recommendationHistory.startedAt != startedAt { resetRecommendationHistory(startedAt: startedAt) }
        var changed = false
        for deck in DeckID.allCases {
            let state = snapshot[deck]
            guard state.phase == .playing, controllerCueContacts[deck] == nil,
                recommendationGenerations[deck] != state.generation,
                let committed = committedPreparations[deck], committed.generation == state.generation,
                PerformanceRecommendationHistory.isOnMaster(state, after: recommendationOutputBoundary)
            else { continue }
            recommendationGenerations[deck] = state.generation
            if recommendationHistory.identities.insert(committed.track.id).inserted { changed = true }
            for source in committed.track.musicLibrarySources ?? [] {
                if recommendationHistory.identities.insert(source.id).inserted { changed = true }
            }
        }
        guard changed else { return }
        recommendationPlaybackRevision &+= 1
        persistRecommendationHistory()
        refreshSuggestions()
    }
    @ObservationIgnored private var pendingTransitionLibrary: LibrarySnapshot?

    public func flushHistoryWrites() async {
        await historyWrites?.value
        publishTransitionLibrary()
    }

    private func publishTransitionLibrary() {
        guard let saved = pendingTransitionLibrary else { return }
        pendingTransitionLibrary = nil
        guard saved.revision > storedLibrary.revision else { return }
        adoptLibrary(saved)
        refreshSuggestions()
    }

    private func retainPerformedPair(_ snapshot: PlaybackSnapshot) {
        guard snapshot.pairedFrames > 0, let a = committedTrackIDs[.a], let b = committedTrackIDs[.b], a != b,
            playback.generations[.a] == snapshot.a.generation, playback.generations[.b] == snapshot.b.generation
        else { return }
        let pair = "\(snapshot.a.generation):\(snapshot.b.generation)"
        guard recordedGenerationPairs.insert(pair).inserted else { return }
        let event = PerformanceEvent(
            sessionID: sessionID, kind: .transition, timestamp: Date(), fromTrackID: a, toTrackID: b,
            durationSeconds: Double(snapshot.pairedFrames) / snapshot.sampleRate)
        enqueueHistory(event, failedPair: pair)
    }
    private func enqueueHistory(_ event: PerformanceEvent, failedPair: String? = nil) {
        let previous = historyWrites
        historyWrites = Task {
            await previous?.value
            do {
                let saved = try await service.record(event)
                // Save the transition now. Refresh the library view when playback stops.
                if event.kind == .transition, playbackSnapshot?.anyDeckActive == true {
                    pendingTransitionLibrary = saved
                    return
                }
                adoptLibrary(saved)
                refreshSuggestions()
            } catch {
                if let failedPair { recordedGenerationPairs.remove(failedPair) }
                status = error.localizedDescription
            }
        }
    }
    func adoptLibrary(_ snapshot: LibrarySnapshot) {
        guard snapshot.revision >= storedLibrary.revision else { return }
        pendingLoadKeys = pendingLoadKeys.filter { $0.value.value != nil }
        let pendingKeys = pendingLoadKeys.values.compactMap { $0.value }
        let retained = Set(
            loadPreparations.values.map { $0.track.id } + committedPreparations.values.map { $0.track.id }
                + pendingKeys.map { $0.trackID })
        for id in retained {
            guard let latest = snapshot.track(id: id) else { continue }
            let key = latest.preparation.correctedKey
            for intent in pendingKeys where intent.trackID == id && intent.stored != key {
                intent.stored = key
                intent.effective = key
            }
            if storedPreparationKeys[id]?.value != key {
                for deck in DeckID.allCases {
                    if loadPreparations[deck]?.track.id == id {
                        loadPreparations[deck]?.track.preparation.copyKey(from: latest.preparation)
                    }
                    if committedPreparations[deck]?.track.id == id {
                        committedPreparations[deck]?.track.preparation.copyKey(from: latest.preparation)
                    }
                }
            }
            storedPreparationKeys[id] = .init(value: key)
        }
        storedPreparationKeys = storedPreparationKeys.filter { retained.contains($0.key) }
        library = snapshot
    }
    private final class PendingLoadKey {
        let trackID: String
        var stored: MusicalKey?
        var effective: MusicalKey?
        var grid: BeatGrid?
        init(trackID: String, stored: MusicalKey?, effective: MusicalKey?) {
            self.trackID = trackID
            self.stored = stored
            self.effective = effective
        }
    }
    private struct WeakPendingLoadKey { weak var value: PendingLoadKey? }
    @ObservationIgnored private var pendingLoadKeys: [UUID: WeakPendingLoadKey] = [:]
    private struct StoredPreparationKey { let value: MusicalKey? }
    @ObservationIgnored private var storedPreparationKeys: [String: StoredPreparationKey] = [:]
    // The transport accepts a load after the deck can already display its track.
    @Observable fileprivate final class PlaybackGeneration {
        var value: UInt64?
        init(_ value: UInt64?) { self.value = value }
    }
    private struct LoadPreparation {
        let token: UUID
        var track: Track
        let sourceFrame: Double
        let openingPreview: OpeningWaveformPreview?
        var savedOpeningPreview: OpeningWaveformPreview?
        let artworkFile: ArtworkSource.OpenedFile?
        private let playbackGeneration: PlaybackGeneration
        var generation: UInt64? { playbackGeneration.value }

        init(token: UUID, track: Track, sourceFrame: Double, generation: UInt64? = nil,
             openingPreview: OpeningWaveformPreview? = nil,
             savedOpeningPreview: OpeningWaveformPreview? = nil,
             artworkFile: ArtworkSource.OpenedFile? = nil) {
            self.token = token
            self.track = track
            self.sourceFrame = sourceFrame
            self.openingPreview = openingPreview
            self.savedOpeningPreview = savedOpeningPreview
            self.artworkFile = artworkFile
            playbackGeneration = PlaybackGeneration(generation)
        }

        func acceptPlayback(_ generation: UInt64?) { playbackGeneration.value = generation }
    }
    @ObservationIgnored private lazy var loadPreparations = DeckLoadValues<LoadPreparation>(
        changed: { [weak self] deck in
            guard let self else { return }
            self.loadedTrackCache[deck] = nil
            if !self.preparingWaveformSources.isEmpty { self.updateWaveformPreparation(deck) }
        })
    @ObservationIgnored private var committedPreparations: [DeckID: LoadPreparation] = [:]
    private struct FrozenLoadView {
        let token: UUID
        let center: Double
        let seconds: Double?
        let automatic: Bool
    }
    @ObservationIgnored private var committedFrozenViews: [DeckID: FrozenLoadView] = [:]
    private var waveformZoom: [DeckID: (loadID: UUID, seconds: Double)] = [:]
    private var playbackMonitor: Task<Void, Never>?
    var hasPlaybackMonitor: Bool { playbackMonitor != nil }
    private let pendingLoadPlay = DeckLoadValues<UUID>(same: ==)
    private var pendingControllerPlay: Set<DeckID> = []
    public var playWhenReady: Set<DeckID> {
        Set(DeckID.allCases.filter { pendingLoadPlay[$0] != nil }).union(playback.deferredPlayDecks)
    }

    func hasPendingPlay(_ deck: DeckID) -> Bool {
        pendingLoadPlay[deck] != nil || controlDisplay[deck].pendingPlay
    }
    private var nativeWaveformTasks: [DeckID: Task<Void, Never>] = [:]
    private var nativeWaveformTokens: [DeckID: UUID] = [:]
    let nativeWaveformCacheReady = DeckLoadValues<UUID>(same: ==)
    private var deckAnalysisTasks: [DeckID: Task<Void, Never>] = [:]
    private var deckAnalysisAttempts: [DeckID: UUID] = [:]
    private var loadTokens: [DeckID: UUID] = [:]
    private var committedTrackIDs: [DeckID: String] = [:] {
        didSet {
            if committedTrackIDs != oldValue { gridSyncDeckGeneration.withLock { $0 &+= 1 } }
        }
    }

    func gridSyncDeckProtection() -> (trackIDs: Set<String>, check: ExternalLibrarySyncCheck) {
        let generation = gridSyncDeckGeneration
        let expected = generation.withLock { $0 }
        let trackIDs = Set(loaded.values).union(committedTrackIDs.values).union(pendingPreparations.keys)
        return (trackIDs, {
            guard generation.withLock({ $0 == expected }) else { throw WaveformWorkPaused() }
        })
    }

    public convenience init(
        root: URL, playback: PlaybackController? = nil, recordingsDirectory: URL? = nil,
        musicLibraryProvider: (any LocalMusicLibraryProviding)? = nil, discoverSyncedTraktor: Bool = false,
        automaticTraktorSources: [URL] = [], deferWorkspaceLoad: Bool = false
    ) throws {
        #if os(iOS)
            let tabletHistory = UIDevice.current.userInterfaceIdiom == .pad
        #else
            let tabletHistory = false
        #endif
        try self.init(
            root: root, playback: playback, recordingsDirectory: recordingsDirectory,
            musicLibraryProvider: musicLibraryProvider, discoverSyncedTraktor: discoverSyncedTraktor,
            automaticTraktorSources: automaticTraktorSources, deferWorkspaceLoad: deferWorkspaceLoad,
            usesIPadRecommendationHistory: tabletHistory)
    }

    init(
        root: URL, playback: PlaybackController?, recordingsDirectory: URL? = nil,
        musicLibraryProvider: (any LocalMusicLibraryProviding)?, discoverSyncedTraktor: Bool = false,
        automaticTraktorSources: [URL] = [], deferWorkspaceLoad: Bool = false, usesIPadRecommendationHistory: Bool
    ) throws {
        self.usesIPadRecommendationHistory = usesIPadRecommendationHistory
        self.recordingsDirectory = recordingsDirectory ?? root.appendingPathComponent("Recordings", isDirectory: true)
        self.musicLibraryProvider =
            musicLibraryProvider
            ?? LocalMusicLibrary(diagnosticsURL: root.appendingPathComponent("music-library-access.log"))
        store = try WorkspaceStore(root: root)
        headerArtwork = HeaderArtwork(root: root)
        storeAccess = StoreAccess(root: root)
        collectionPlaylists = LibraryCollectionPlaylists(root: root)
        let hintsURL = root.appendingPathComponent("native-analysis.json")
        if deferWorkspaceLoad {
            storedLibrary = .init()
        } else {
            let openedLibrary = try LibraryService.open(
                store: store, discoverSyncedTraktor: discoverSyncedTraktor,
                automaticTraktorSources: automaticTraktorSources)
            storedLibrary = openedLibrary.snapshot
            calibration = openedLibrary.snapshot.calibration
            workspaceService = openedLibrary.service
            workspaceReady = true
            analysisHints = (try? NativeAnalysisHints.load(from: hintsURL)) ?? .init()
        }
        self.playback = try playback ?? PlaybackController()
        self.playback.headphoneCueReadback = { [weak self] mask in
            self?.controlDisplay.updateHeadphoneCues(mask)
        }
        if let startedAt = storeAccess.performanceSessionStart {
            let url = root.appendingPathComponent(PerformanceRecommendationHistory.filename)
            recommendationHistory = PerformanceRecommendationHistory.restore(try? Data(contentsOf: url), for: startedAt)
        }
        self.playback.core.performanceWorkGate.setProtected(storeAccess.hasActivePerformance)
        mixerPreferences = try MixerPreferences.load(from: root.appendingPathComponent("mixer-preferences.json"))
        self.playback.core.setBassAssistance(mixerPreferences.bassAssistance ?? .off)
        self.playback.setBeatLockEnabled(mixerPreferences.beatLock ?? true)
        self.playback.core.setSharpCrossfaderEnabled(mixerPreferences.sharpCrossfader ?? false)
        self.playback.setMainCompressorEnabled(mixerPreferences.mainCompressor ?? true)
        self.playback.setPrimaryKeylockDefault(mixerPreferences.primaryKeylock ?? true)
        try self.playback.setMixer(.filterY, value: mixerPreferences.filterResonanceA, deck: .a)
        try self.playback.setMixer(.filterY, value: mixerPreferences.filterResonanceB, deck: .b)
        playbackSnapshot = self.playback.core.snapshot()
        controlDisplay.update(playbackSnapshot)
        updateDeckReadouts(playbackSnapshot)
        try loadEffects()
        #if os(iOS)
            loadS4EffectGroup()
        #endif
        performance = try PerformancePreparation.load(from: root.appendingPathComponent("performance.json"))
        queuedIDs =
            (try? JSONDecoder().decode([String].self, from: Data(contentsOf: root.appendingPathComponent("queue.json"))))
            ?? []
        if deferWorkspaceLoad {
            let store = store
            workspaceOpening = Task.detached(priority: .utility) {
                let opened = try LibraryService.open(
                    store: store, discoverSyncedTraktor: discoverSyncedTraktor,
                    automaticTraktorSources: automaticTraktorSources)
                let hints = (try? NativeAnalysisHints.load(from: hintsURL)) ?? .init()
                return (opened.snapshot, opened.service, hints)
            }
        } else {
            recordings = SetRecorder.savedRecordings(in: self.recordingsDirectory)
        }
        savedDeckRecall = DeckRecall.read(from: deckRecallURL)
        pendingDeckRecall = savedDeckRecall
        storeAccess.start()
        if usesIPadRecommendationHistory { openIPadRecommendationHistory() }
    }
    public func track(_ deck: DeckID) -> Track? {
        guard let id = deckTrackIDs[deck] else { return nil }
        _ = waveformRevisions[deck]
        let pin = loadPreparations[deck]
        // A history write does not change the prepared track.
        if pin?.track.id != id { libraryObservation.access(self, keyPath: \.library) }
        if let cached = loadedTrackCache[deck], cached.0 == id { return cached.1 }
        var track = pin?.track.id == id ? pin?.track : storedLibrary.track(id: id)
        if let selected = track, let waveform = loadedWaveforms[WaveformLoadSource(selected)],
            selected.analysis.waveform.isEmpty || waveform.waveform.count > selected.analysis.waveform.count
        {
            track?.analysis = selected.analysis.replacingWaveform(waveform.waveform)
            track?.analysis.waveformDecodedFrames = waveform.waveformDecodedFrames
        }
        loadedTrackCache[deck] = (id, track)
        return track
    }
    func waveformTrack(_ deck: DeckID, forDetail: Bool = false) -> Track? {
        guard let display = track(deck) else { return nil }
        guard display.analysis.waveform.isEmpty, let pin = loadPreparations[deck],
            pin.track.id == display.id,
            let preview = (forDetail ? pin.savedOpeningPreview : nil) ?? pin.openingPreview
        else { return display }
        // The full read needs the original empty waveform and its saved reference.
        return preview.displayTrack(from: display)
    }

    func deckArtworkSource(_ deck: DeckID, track: Track?, selection: MusicLibraryItem?) -> ArtworkSource? {
        let openedFile: ArtworkSource.OpenedFile? = if let track, selection == nil,
            let preparation = loadPreparations[deck], preparation.track.id == track.id,
            let file = preparation.artworkFile, preparation.generation != nil
        {
            file
        } else { nil }
        return ArtworkSource.track(track, item: selection, openedFile: openedFile, media: store.mediaDirectory)
    }

    private func openingPreview(
        for track: Track, opening: NativePlaybackOpening?, source: MusicLibrarySource?
    ) -> OpeningWaveformPreview? {
        guard let opening, track.analysis.waveform.isEmpty, track.analysis.waveformReference != nil,
            track.analysis.waveformDecodedFrames == nil,
            let waveform = opening.waveformOnSameClock(as: track.analysis),
            cachedNativePreview(for: track) == nil, openingMatches(opening, track: track, source: source)
        else { return nil }
        return waveform
    }

    private func openingMatches(_ opening: NativePlaybackOpening, track: Track, source: MusicLibrarySource?) -> Bool {
        if opening.matchesRegisteredSource(of: track) { return true }
        let catalog = musicLibraryCatalog
        guard let source, let item = catalog?.firstDownload(matching: [source]) else { return false }
        return opening.matchesLinkedMusic(of: track, item: item, catalog: catalog)
    }

    private func canRepairNativeWaveform(
        _ track: Track, opening: NativePlaybackOpening?, source: MusicLibrarySource?
    ) -> Bool {
        let analysis = track.analysis
        guard let opening, track.hasRegisteredNativePlayback, analysis.waveformReference != nil,
              analysis.waveformDecodedFrames == nil, analysis.waveform.isEmpty,
              analysis.configurationID.hasPrefix("native-"), opening.matchesFullWaveformClock(analysis)
        else { return false }
        return openingMatches(opening, track: track, source: source)
    }

    func prepareLoadedWaveforms() async throws {
        for deck in DeckID.allCases {
            guard let track = track(deck) else { continue }
            let source = WaveformLoadSource(track)
            let hydrated = try await store.hydrateAsync(track)
            if waveformSource(for: deck) == source { cacheWaveform(hydrated.analysis, for: source) }
        }
        discardUnusedDeckCaches()
    }
    public func grid(_ deck: DeckID) -> BeatGrid? { gridDraft[deck] ?? track(deck)?.grid }
    func loadIdentity(_ deck: DeckID) -> UUID? { loadPreparations[deck]?.token }

    /// Keeps the requested source position visible until playback accepts the load.
    func unacceptedLoadFrame(_ deck: DeckID) -> Double? {
        guard let request = loadPreparations[deck], request.generation == nil else { return nil }
        return request.sourceFrame
    }

    /**
     * Keeps waveform contacts off the outgoing audio while the incoming waveform is visible.
     */
    func waveformInputAwaitsLoad(_ deck: DeckID) -> Bool {
        pendingNativeSelection[deck] != nil || pendingNativeWaveforms[deck] != nil || unacceptedLoadFrame(deck) != nil
    }

    func waveformPlayback(_ deck: DeckID) -> DeckPlaybackSnapshot? {
        guard !isPreparingTrack(deck),
            let generation = loadPreparations[deck]?.generation,
            let state = playbackSnapshot?[deck], state.generation == generation
        else { return nil }
        return state
    }

    func stripePlayback(_ deck: DeckID) -> StripePlaybackMarkers? {
        guard !isPreparingTrack(deck),
            let generation = loadPreparations[deck]?.generation,
            let markers = stripePlaybackMarkers[deck], markers.generation == generation
        else { return nil }
        return markers
    }

    func waveformTransport(_ deck: DeckID) -> WaveformTransportDisplay? {
        guard !isPreparingTrack(deck),
            let generation = loadPreparations[deck]?.generation,
            let state = controlDisplay[deck].waveformTransport, state.generation == generation
        else { return nil }
        return state
    }

    func waveformZoomSeconds(deck: DeckID) -> Double {
        if pendingNativeSelection[deck] == nil, let seconds = gridInspectionZoom[deck] { return seconds }
        let zoom = waveformZoom[deck]
        guard pendingNativeSelection[deck] == nil, let zoom, zoom.loadID == loadIdentity(deck) else {
            return WaveformLayers.defaultSeconds(bpm: nil)
        }
        return zoom.seconds
    }

    func setWaveformZoomSeconds(_ seconds: Double, deck: DeckID, loadID: UUID?) {
        guard let loadID, loadID == loadIdentity(deck), pendingNativeSelection[deck] == nil else { return }
        if gridInspectionZoom[deck] != nil {
            gridInspectionZoom[deck] = seconds
            return
        }
        waveformZoom[deck] = (loadID, seconds)
    }

    private func automaticFreezeView(
        deck: DeckID, token: UUID, track: Track, grid: BeatGrid?, sourceFrame: Double
    ) -> FrozenLoadView {
        let seconds = waveformZoom[deck].flatMap { $0.loadID == token ? $0.seconds : nil }
        let parked = FrozenLoadView(token: token, center: sourceFrame, seconds: seconds, automatic: true)
        guard let grid, track.adaptiveMap == nil else { return parked }
        let span = (seconds ?? WaveformLayers.defaultSeconds(bpm: nil)) * track.analysis.sampleRate
        guard let scale = FrozenWaveformScale(grid: grid, span: span) else { return parked }
        let center = scale.snappedFrame(near: sourceFrame) + scale.span / 2
        let fittedSeconds = scale.span / track.analysis.sampleRate
        return .init(token: token, center: center, seconds: fittedSeconds, automatic: true)
    }

    private func presentFrozenLoad(_ view: FrozenLoadView, deck: DeckID) {
        viewport[deck] = view.center
        waveformZoom[deck] = view.seconds.map { (view.token, $0) }
        frozen.insert(deck)
        previewing.insert(deck)
        if view.automatic { frozenOnLoad.insert(deck) }
    }

    /// Refreshes the collection while performance work is idle.
    public func refreshTraktorPreparation(force: Bool = false) async {
        do {
            while preparationImportRunning { try await Task.sleep(for: .milliseconds(100)) }
            try Task.checkCancellation()
        } catch { return }
        preparationImportRunning = true
        preparationImportGeneration += 1
        let generation = preparationImportGeneration
        defer { preparationImportRunning = false }
        let core = playback.core
        let check: @Sendable () throws -> Void = { try WaveformWork.check(core) }
        let report: @Sendable (Int, Int) -> Void = { [weak self] done, total in
            Task { @MainActor in self?.showPreparationImport(done: done, total: total, generation: generation) }
        }
        var needsDiscovery = true
        while !Task.isCancelled {
            do {
                try await WaveformWork.waitUntilIdle(core)
                if needsDiscovery {
                    let usedLink = try await refreshLinkedCollection(checkWorkAllowed: check)
                    let summary = try await service.refreshTraktorReferences(
                        force: force && !usedLink, checkWorkAllowed: check)
                    traktorPreparationRecords = summary?.document.entryCount ?? 0
                    needsDiscovery = false
                }
                adoptLibrary(
                    try await service.reuseTraktorPreparationForExistingTracks(
                        preservePreparationFor: Set(loaded.values), progress: report, checkWorkAllowed: check))
                await refreshCollectionHints()
                refreshSuggestions()
                finishPreparationImport(message: nil, generation: generation)
                return
            } catch is WaveformWorkPaused {
                continue
            } catch is CancellationError {
                preparationImport = nil
                return
            } catch {
                finishPreparationImport(message: error.localizedDescription, generation: generation)
                return
            }
        }
        preparationImport = nil
    }
    private func showPreparationImport(done: Int, total: Int, generation: Int) {
        guard generation == preparationImportGeneration, preparationImportRunning, total > 0 else { return }
        let value = PreparationImportProgress(done: done, total: total)
        if preparationImport != value { preparationImport = value }
    }
    private func finishPreparationImport(message: String?, generation: Int) {
        guard generation == preparationImportGeneration else { return }
        if let message {
            preparationImport = .init(done: 0, total: 0, message: message)
        } else if let current = preparationImport {
            preparationImport = .init(done: current.total, total: current.total)
        }
        guard preparationImport != nil else { return }
        let delay: Duration = message == nil ? .seconds(1.5) : .seconds(6)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, generation == self.preparationImportGeneration, !self.preparationImportRunning else {
                return
            }
            self.preparationImport = nil
        }
    }

    public func importTraktorPreparation(_ url: URL) async {
        guard !importing, !musicLibraryPreparing else { return }
        importing = true
        defer { importing = false }
        do {
            let summary = try await importAccess.withAccess(to: url) {
                try await self.service.importTraktorCollection(url: url)
            }
            traktorPreparationRecords = summary.document.entryCount
            saveCollectionLink(url)
            adoptLibrary(
                try await service.reuseTraktorPreparationForExistingTracks(preservePreparationFor: Set(loaded.values)))
            await refreshCollectionHints()
            refreshSuggestions()
            status =
                "Imported \(summary.document.entryCount) preparation records. Matching songs will reuse their preparation."
        } catch { status = error.localizedDescription }
    }

    public func importFiles(_ urls: [URL]) async {
        guard !importing, !musicLibraryPreparing else { return }
        importing = true
        cancelNativeMusicAnalysis()
        defer {
            importing = false
            startNativeMusicAnalysis()
        }
        for (index, url) in urls.enumerated() {
            status = "Analysing \(index + 1) of \(urls.count): \(url.lastPathComponent)"
            do {
                let imported = try await importAccess.withAccess(to: url) {
                    try await self.service.importAudio(url: url, configuration: self.analysisConfiguration)
                }
                adoptLibrary(imported)
            } catch {
                status = error.localizedDescription
                return
            }
        }
        status = "\(library.tracks.count) tracks analysed"
        refreshSuggestions()
    }

    public func previewKeyImport(from url: URL) async throws -> (KeyImportManifest, KeyImportPlan) {
        let data = try await importAccess.withAccess(to: url) {
            let result: Result<Data, CoreError> = await self.keyImportFileWork.run {
                do {
                    let handle = try FileHandle(forReadingFrom: url)
                    defer { try? handle.close() }
                    let limit = 2 * 1024 * 1024
                    var data = Data()
                    while data.count <= limit {
                        let remaining = limit + 1 - data.count
                        let chunk = try handle.read(upToCount: min(64 * 1024, remaining)) ?? Data()
                        if chunk.isEmpty { break }
                        data.append(chunk)
                    }
                    guard data.count <= limit else {
                        return .failure(.invalidAudio("The key import exceeds the 2 MB limit."))
                    }
                    return .success(data)
                } catch { return .failure(.invalidAudio(error.localizedDescription)) }
            }
            switch result {
            case .success(let data): return data
            case .failure(let error): throw error
            }
        }
        let manifest = try JSONDecoder().decode(KeyImportManifest.self, from: data)
        let plan = try await service.previewKeyImport(data: data)
        return (manifest, plan)
    }

    public func previewEmbeddedKeyImport(from url: URL) async throws -> (KeyImportManifest, KeyImportPlan) {
        try await previewEmbeddedKeyImport(from: [url])
    }

    public func previewEmbeddedKeyImport(from urls: [URL]) async throws -> (KeyImportManifest, KeyImportPlan) {
        guard !urls.isEmpty, urls.count <= 10_000 else {
            throw CoreError.invalidAudio("Select between 1 and 10,000 tagged audio files.")
        }
        var entriesByContent: [String: KeyImportManifest.Entry] = [:]
        for url in urls {
            try Task.checkCancellation()
            let (contentSHA256, metadata) = try await importAccess.withAccess(to: url) {
                let before = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                let hashResult: Result<String, CoreError> = await self.keyImportFileWork.run {
                    do { return .success(try AudioAnalyzer.sha256(url: url)) } catch {
                        return .failure(.invalidAudio(error.localizedDescription))
                    }
                }
                let metadata = try await EmbeddedMetadata.read(url: url, includeArtwork: false)
                let after = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                guard before.fileSize == after.fileSize, before.contentModificationDate == after.contentModificationDate
                else { throw CoreError.staleContext }
                switch hashResult {
                case .success(let digest): return (digest, metadata)
                case .failure(let error): throw error
                }
            }
            guard metadata.initialKeys.count == 1, let rawKey = metadata.initialKeys.first else {
                throw CoreError.invalidAudio(
                    metadata.initialKeys.isEmpty
                        ? "An audio file has no ID3 Initial Key tag."
                        : "An audio file has conflicting ID3 Initial Key tags.")
            }
            guard
                let notation = [KeyNotation.camelot, .openKey, .musical].first(where: { (try? $0.parse(rawKey)) != nil }
                )
            else { throw CoreError.invalidAudio("An ID3 Initial Key value uses an unsupported notation.") }
            let entry = KeyImportManifest.Entry(contentSHA256: contentSHA256, rawKey: rawKey, notation: notation)
            if let previous = entriesByContent[contentSHA256] {
                guard previous == entry else {
                    throw CoreError.invalidAudio("Identical audio files have conflicting key tags.")
                }
            } else {
                entriesByContent[contentSHA256] = entry
            }
        }
        let manifest = KeyImportManifest(
            source: .mixedInKey, attribution: .userConfirmed,
            sourceDescription: "User-confirmed ID3 Initial Key tags from selected audio files.",
            entries: entriesByContent.values.sorted { $0.contentSHA256 < $1.contentSHA256 })
        let plan = try await service.previewKeyImport(data: JSONEncoder().encode(manifest))
        return (manifest, plan)
    }

    public func applyKeyImport(_ plan: KeyImportPlan) async throws {
        let protected = gridSyncDeckProtection()
        let changed: LibrarySnapshot
        do {
            changed = try await service.applyKeyImport(
                plan, preservePreparationFor: protected.trackIDs, checkWorkAllowed: protected.check)
        } catch CoreError.staleContext, is WaveformWorkPaused {
            throw CoreError.invalidAudio("The library or deck assignments changed. Review the key import again.")
        }
        adoptLibrary(changed)
        refreshSuggestions()
        let count = plan.changes.filter(\.addsEvidence).count
        status = count == 0 ? "No new key results were added." : "Applied \(count) key results."
    }

    @ObservationIgnored private var musicLibraryChangePending = false
    @ObservationIgnored private var musicLibraryReconciliationDeferred = false

    private var musicLibraryNeedsRefresh: Bool {
        musicLibraryChangePending
            || (musicLibraryReconciliationDeferred && !playback.core.performanceWorkGate.isProtected)
    }

    func musicLibraryDidChange() {
        musicLibraryChangePending = true
        musicLibraryAvailabilityCurrent = false
        schedulePendingMusicLibraryRefresh()
    }

    private func schedulePendingMusicLibraryRefresh() {
        guard musicLibraryNeedsRefresh, !importing, musicLibraryRefreshTask == nil, !waveformShutdown else { return }
        Task { [weak self] in
            guard let self, musicLibraryNeedsRefresh, !importing, musicLibraryRefreshTask == nil else { return }
            await openNativeMusicLibrary()
        }
    }

    public func refreshMusicLibrary() async {
        if let pending = musicLibraryRefreshTask {
            await pending.value
            return
        }
        guard !importing, !waveformShutdown else { return }
        musicLibraryChangePending = false
        if !playback.core.performanceWorkGate.isProtected { musicLibraryReconciliationDeferred = false }
        musicLibraryAvailabilityCurrent = false
        musicLibraryRefreshing = true
        musicLibraryError = nil
        let provider = musicLibraryProvider
        let cacheURL = store.root.appendingPathComponent(".music-library-catalog-v1.json")
        let files = nativeMusic.files
        if libraryAnalysisOwner == nil {
            nativeMusic.analysisWorkFraction = 0
            nativeMusic.backgroundRun?.systemProgress?(0)
        }
        let catalogProgress: @Sendable (Double) -> Void = { [weak self] fraction in
            Task { @MainActor in
                guard let self, self.musicLibraryRefreshing else { return }
                self.reportLibraryWork(0.02 * fraction)
            }
        }
        let work = Task { [weak self] in
            defer {
                self?.musicLibraryRefreshing = false
                self?.musicLibraryRefreshTask = nil
                self?.schedulePendingMusicLibraryRefresh()
                self?.scheduleDeckRecall()
            }
            do {
                if self?.musicLibraryCatalog == nil, provider.allowsCachedCatalog {
                    let cached = await files.run {
                        try? JSONDecoder().decode(MusicLibraryCatalog.self, from: Data(contentsOf: cacheURL))
                    }
                    try Task.checkCancellation()
                    if let cached, provider.allowsCachedCatalog {
                        self?.musicLibraryCatalog = cached
                        self?.scheduleDeckRecall()
                    }
                }
                let refreshed = try await AnalysisWorkProgress.$observer.withValue(catalogProgress) {
                    try await provider.catalog()
                }
                let catalog: MusicLibraryCatalog
                if self?.usesIPadRecommendationHistory == true, let previous = self?.storedMusicLibraryCatalog {
                    let baseline = BackgroundOwnedValue(previous)
                    catalog = await files.run {
                        refreshed.trackingDeviceAdditions(previous: baseline.withValue { $0 }, now: Date())
                    }
                } else {
                    catalog = refreshed
                }
                try Task.checkCancellation()
                if let self {
                    reportLibraryWork(0.021)
                    try await reconcileMusicLibraryAudio(catalog)
                    musicLibraryCatalog = catalog
                    musicLibraryAvailabilityCurrent = !musicLibraryChangePending
                    musicLibraryNotices.clearFailures()
                    reportLibraryWork(0.025)
                }
                if provider.allowsCachedCatalog {
                    await files.run { try? JSONEncoder().encode(catalog).write(to: cacheURL, options: .atomic) }
                }
                await self?.refreshCollectionHints()
                self?.reportLibraryWork(0.03)
            } catch is CancellationError {} catch {
                let accessError = error as? MusicLibraryError
                if !provider.allowsCachedCatalog || accessError == .permissionDenied || accessError == .restricted {
                    self?.musicLibraryCatalog = nil
                }
                self?.musicLibraryError = error.localizedDescription
            }
        }
        musicLibraryRefreshTask = work
        await work.value
    }

    private func reconcileMusicLibraryAudio(_ catalog: MusicLibraryCatalog) async throws {
        let gate = playback.core.performanceWorkGate
        guard !gate.isProtected else {
            musicLibraryReconciliationDeferred = true
            return
        }
        do {
            let protected = Set(loaded.values).union(pendingDeckRecall.values.map(\.trackID))
            let reconciled = try await service.reconcileAvailableAudio(
                catalog: catalog, protectedTracks: protected, workGate: gate)
            try Task.checkCancellation()
            adoptLibrary(reconciled)
            musicLibraryReconciliationDeferred = false
        } catch is CancellationError {
            try Task.checkCancellation()
            musicLibraryReconciliationDeferred = true
        }
    }
    public func preparedTrack(for item: MusicLibraryItem) -> Track? {
        library.track(for: item.source)
    }
    public func importMusicLibraryItems(_ ids: Set<String>) async {
        guard !importing, !musicLibraryRefreshing, let catalog = musicLibraryCatalog else { return }
        let items = catalog.items.filter { ids.contains($0.id) }
        guard !items.isEmpty else { return }
        importing = true
        cancelNativeMusicAnalysis()
        musicLibraryNotices.clearFailures()
        let temporaryRoot = MusicTemporaryDirectory.musicImport.url(in: store.root)
        var added = 0
        var existing = 0
        var stopped = false
        defer {
            importing = false
            refreshSuggestions()
            startNativeMusicAnalysis()
        }
        for (index, item) in items.enumerated() {
            if Task.isCancelled {
                musicLibraryProgress = "Stopped. Prepared songs were retained."
                stopped = true
                break
            }
            if preparedTrack(for: item) != nil {
                existing += 1
                continue
            }
            guard item.isOnDevice else {
                musicLibraryNotices.setFailure(item.availability.message, for: item.id)
                continue
            }
            musicLibraryProgress = "Preparing \(index + 1) of \(items.count): \(item.title)"
            status = musicLibraryProgress
            do {
                let prepared = try await musicLibraryProvider.prepare(item, in: temporaryRoot)
                adoptLibrary(try await importPreparedMusic(prepared, temporaryRoot: temporaryRoot))
                added += 1
                refreshSuggestions()
            } catch is CancellationError {
                musicLibraryProgress = "Stopped. Prepared songs were retained."
                stopped = true
                break
            } catch { musicLibraryNotices.setFailure(error.localizedDescription, for: item.id) }
        }
        // Cleanup is awaited even after cancellation, so import/shutdown retains ownership.
        await removeMusicImportItem(at: temporaryRoot)
        guard !stopped else { return }
        musicLibraryProgress =
            "\(added) added · \(existing) already prepared · \(musicLibraryFailures.count) unavailable"
        status = musicLibraryProgress
    }

    private func importPreparedMusic(_ prepared: PreparedMusicLibraryAudio, temporaryRoot: URL) async throws
        -> LibrarySnapshot
    {
        let outcome: Result<LibrarySnapshot, any Error>
        do {
            outcome = .success(
                try await importAccess.withAccess(to: prepared.url) {
                    try await self.service.importAudio(
                        url: prepared.url, musicLibrary: prepared.metadata,
                        preservePreparationFor: Set(self.loaded.values), configuration: self.analysisConfiguration)
                })
        } catch { outcome = .failure(error) }
        if prepared.temporary,
            prepared.url.deletingLastPathComponent().standardizedFileURL == temporaryRoot.standardizedFileURL
        {
            await removeMusicImportItem(at: prepared.url)
        }
        return try outcome.get()
    }

    private func removeMusicImportItem(at url: URL) async {
        await musicImportFileWork.run { () -> Void in try? FileManager.default.removeItem(at: url) }
    }

    public func load(
        trackID: String, deck: DeckID, sourceURL: URL? = nil, nativeMetadata: MusicLibraryImportMetadata? = nil,
        revealImmediately: Bool = false
    ) {
        // Use the Music loader's live deck check before the first layout.
        if sourceURL == nil, let track = storedLibrary.track(id: trackID), track.nativeLibraryOnly == true,
            let item = musicLibraryCatalog?.firstDownload(matching: track.musicLibrarySources ?? [])
        {
            loadNativeMusic(item, deck: deck, revealImmediately: revealImmediately)
            return
        }
        _ = loadPreparedTrack(
            trackID: trackID, deck: deck, sourceURL: sourceURL, nativeMetadata: nativeMetadata, nativeLoadOwner: nil,
            libraryPresentation: currentLibraryLoadPresentation(explicit: revealImmediately), revealImmediately: revealImmediately)
    }

    func cloneTrackDeck(to deck: DeckID) {
        cloneTrackDeck(from: deck.opposite, to: deck)
    }

    func cloneTrackDeck(from source: DeckID, to deck: DeckID) {
        guard source != deck, let snapshot = playback.core.snapshot(),
            let trackID = loaded[source], committedTrackIDs[source] == trackID,
            let generation = playback.generations[source], generation == snapshot[source].generation,
            let asset = playback.core.asset(generation: generation), snapshot[source].sourceFrame.isFinite,
            !preparingTrack.contains(source)
        else { return }
        let position = max(0, min(Double(asset.frames) - 1, snapshot[source].sourceFrame))
        loadPreparedTrack(
            trackID: trackID, deck: deck, sourceURL: nil, nativeMetadata: nil, nativeLoadOwner: nil,
            cloneSource: asset, sourceFrame: position)
    }

    func needsNativePlaybackSource(_ track: Track) -> Bool {
        track.nativeLibraryOnly == true
            || (!(track.musicLibrarySources ?? []).isEmpty
                && !FileManager.default.isReadableFile(
                    atPath: store.mediaDirectory.appendingPathComponent(track.mediaFilename).path))
    }

    private struct TraktorLoadCueState: Equatable {
        let trackID: String
        let reference: NormalizedTraktorPreparation
        let audio: AnalysisAudioIdentity
        let nativeIdentity: String?
        let preparation: Preparation
        let cues: [Int: PerformanceCue]?
        let history: TraktorPreparationImportHistory?
        let gridCuePrepared: Bool

        init(track: Track, reference: NormalizedTraktorPreparation, performance: PerformancePreparation) {
            trackID = track.id
            self.reference = reference
            audio = AnalysisAudioIdentity(track.analysis)
            nativeIdentity = track.nativePlaybackIdentity
            preparation = track.preparation
            cues = performance.cues[track.id]
            history = performance.traktorCueHistory?[track.id]
            gridCuePrepared = performance.gridCueTracks?.contains(track.id) == true
        }
    }

    private func restoreTraktorCues(for track: Track, deck: DeckID, nativeLoadOwner: UUID?) throws {
        guard let reference = track.traktorPreparation?.normalized else {
            validatedTraktorCueStates[deck] = nil
            return
        }
        let state = TraktorLoadCueState(track: track, reference: reference, performance: performance)
        if validatedTraktorCueStates[deck] == state {
            if let nativeLoadOwner { performanceHealth.markLoad(nativeLoadOwner, "traktorCueStateReused") }
            return
        }
        if let plan = try performance.planTraktorCueChanges(for: track) {
            performance.applyTraktorCueChanges(plan, trackID: track.id)
            savePerformance(warmingCuePositionsFor: track.id)
            validatedTraktorCueStates[deck] = .init(track: track, reference: reference, performance: performance)
        } else {
            validatedTraktorCueStates[deck] = state
        }
    }

    @discardableResult func loadPreparedTrack(
        trackID: String, deck: DeckID, sourceURL: URL?, nativeMetadata: MusicLibraryImportMetadata?,
        nativeLoadOwner: UUID?, preparedAsset: PCMAsset? = nil, opening: NativePlaybackOpening? = nil,
        verifiedExport: VerifiedMusicExport? = nil, temporaryExportDirectory: URL? = nil,
        cloneSource: PCMAsset? = nil, sourceFrame: Double = 0,
        libraryPresentation: LibraryLoadPresentation? = nil, recalling: Bool = false,
        revealImmediately: Bool = false, onFailure: (@MainActor (Error) -> Void)? = nil
    ) -> Task<Void, Never>? {
        pauseBrowserArtwork()
        if let nativeLoadOwner { performanceHealth.markLoad(nativeLoadOwner, "loadPreflightStarted") }
        cancelCloudSyncForPlayback()
        refreshPlayback()
        if let nativeLoadOwner { performanceHealth.markLoad(nativeLoadOwner, "loadPreflightSnapshot") }
        guard var track = storedLibrary.track(id: trackID) else {
            onFailure?(TransportError.stale)
            return nil
        }
        if sourceURL == nil, nativeLoadOwner == nil, cloneSource == nil, needsNativePlaybackSource(track) {
            return loadNativeTrack(track, deck: deck, libraryPresentation: libraryPresentation, recalling: recalling,
                                   revealImmediately: revealImmediately)
        }
        if let nativeMetadata {
            if !nativeMetadata.title.isEmpty { track.title = nativeMetadata.title }
            if !nativeMetadata.artist.isEmpty { track.artist = nativeMetadata.artist }
            if !nativeMetadata.album.isEmpty { track.album = nativeMetadata.album }
        }
        if let opening, track.analysis.configurationID == opening.analysis.configurationID,
            track.analysis.waveformDecodedFrames != nil
        {
            track.analysis = track.analysis.replacingWaveform(opening.analysis.waveform)
        }
        let storedKey = track.preparation.correctedKey
        if let pending = pendingPreparations[trackID] { track.preparation = pending.value }
        track = track.resolvingTraktorPreparation()
        if playbackSnapshot?[deck].phase.active == true {
            status = TransportError.protectedDeck.localizedDescription
            onFailure?(TransportError.protectedDeck)
            return nil
        }
        if let nativeLoadOwner {
            guard nativeMusic.loadOwners[deck] == nativeLoadOwner else {
                onFailure?(CancellationError())
                return nil
            }
        } else {
            cancelNativeMusicLoad(deck: deck)
            if deck == .b { performanceHealth.cancelMusicCueLoad() }
        }
        do {
            try restoreTraktorCues(for: track, deck: deck, nativeLoadOwner: nativeLoadOwner)
        } catch {
            status = error.localizedDescription
            onFailure?(error)
            return nil
        }
        if let nativeLoadOwner { performanceHealth.markLoad(nativeLoadOwner, "loadPreflightCues") }
        if nativeLoadOwner == nil {
            if !recalling { interruptDeckRecall(replacing: deck) }
            pendingLoadPlay[deck] = nil
            pendingControllerPlay.remove(deck)
        }
        cancelNativeMusicAnalysis()
        deckAnalysisTasks[deck]?.cancel()
        nativeWaveformTasks[deck]?.cancel()
        cancelMagneticGridPreparation(deck: deck)
        cancelPendingMagneticGridFit(deck: deck)
        let token = UUID()
        let keyIntent = PendingLoadKey(trackID: trackID, stored: storedKey, effective: track.preparation.correctedKey)
        pendingLoadKeys = pendingLoadKeys.filter { $0.value.value != nil }
        pendingLoadKeys[token] = .init(value: keyIntent)
        loadTokens[deck] = token
        storedPreparationKeys[trackID] = .init(value: storedKey)
        let recallState = recalling ? pendingDeckRecall[deck]?.state(for: track) : nil
        let sourceFrame = recallState.map {
            $0.sourceFrame.isFinite ? max(0, min($0.sourceFrame, Double(track.analysis.frameCount).nextDown)) : 0
        } ?? sourceFrame
        if let committed = committedPreparations[deck], loadPreparations[deck]?.token == committed.token {
            let zoom = waveformZoom[deck].flatMap { $0.loadID == committed.token ? $0.seconds : nil }
            committedFrozenViews[deck] = frozen.contains(deck)
                ? .init(token: committed.token, center: viewport[deck] ?? 0, seconds: zoom,
                        automatic: frozenOnLoad.contains(deck))
                : nil
        }
        if let nativeLoadOwner { performanceHealth.bindWaveform(token, deck: deck, owner: nativeLoadOwner) }
        let artworkFile: ArtworkSource.OpenedFile? = if let opening, opening.matchesRegisteredSource(of: track),
            let sourceURL, sourceURL.isFileURL, let nativeMetadata
        {
            .init(url: sourceURL, source: nativeMetadata.source, recording: PCMCache.Identity(track))
        } else { nil }
        loadPreparations[deck] = .init(
            token: token, track: track, sourceFrame: sourceFrame,
            openingPreview: openingPreview(for: track, opening: opening, source: nativeMetadata?.source),
            artworkFile: artworkFile)
        let repairSavedWaveform = canRepairNativeWaveform(track, opening: opening, source: nativeMetadata?.source)
        // The pending native selection already owns the preview. Do not mount the
        // incoming loaded deck (and invalidate the browser and waveform graph)
        // before its transport task has had a chance to start.
        func publishLoadPresentation() {
            if loaded[deck] != trackID { loaded[deck] = trackID }
            if stoppedStripePlayheads[deck] != nil { stoppedStripePlayheads[deck] = nil }
            if viewport[deck] != sourceFrame { viewport[deck] = sourceFrame }
            let draft = pendingPreparations[trackID]?.value.grid
            if gridDraft[deck] != draft { gridDraft[deck] = draft }
            if gridGestureDraft[deck] != nil { gridGestureDraft[deck] = nil }
            gridViewportBeforeInspection[deck] = nil
            stopGridInspectionMotion(deck: deck)
            if gridInspectionZoom[deck] != nil { gridInspectionZoom[deck] = nil }
            if editing.contains(deck) { editing.remove(deck) }
            if frozen.contains(deck) { frozen.remove(deck) }
            if frozenOnLoad.contains(deck) { frozenOnLoad.remove(deck) }
            if superSlicerRows[deck] != nil { superSlicerRows[deck] = nil }
            if previewing.contains(deck) { previewing.remove(deck) }
            if nativeLoadOwner != nil, let preview = pendingNativeWaveforms[deck],
                Self.matchesSavedWaveform(preview, track), cachedNativePreview(for: track) == nil
            {
                cacheWaveform(preview.analysis, for: WaveformLoadSource(track))
            }
            prepareWaveform(track, takingPreviewFrom: nativeLoadOwner == nil ? nil : deck,
                            waitsForNativeRepair: repairSavedWaveform)
        }
        preparingPlayback.insert(deck)
        let event = PerformanceEvent(
            sessionID: sessionID, kind: .load, timestamp: Date(), fromTrackID: loaded[deck.opposite],
            toTrackID: trackID)
        if nativeLoadOwner == nil {
            publishLoadPresentation()
            if revealImmediately && !recalling { revealDeck(for: libraryPresentation, deck: deck) }
        }
        if let nativeLoadOwner { performanceHealth.markLoad(nativeLoadOwner, "loadIntentInstalled") }
        let previous = playbackLoads
        let loadTask = Task(priority: recalling ? .utility : nil) {
            if let nativeLoadOwner { performanceHealth.markLoad(nativeLoadOwner, "loadTaskEntered") }
            await previous?.value
            if let nativeLoadOwner { performanceHealth.markLoad(nativeLoadOwner, "previousLoadSettled") }
            guard loadTokens[deck] == token else { return }
            do {
                try Task.checkCancellation()
                guard var preparation = loadPreparations[deck], preparation.token == token else { return }
                let sourceTrack = preparation.track
                let preparedSourceTrack = sourceTrack
                let reportStages: (([NativeLoadStage]) -> Void)? = nativeLoadOwner.map { owner in
                    { [performanceHealth] stages in performanceHealth.recordLoadStages(stages, owner: owner) }
                }
                if let nativeLoadOwner {
                    guard nativeMusic.loadOwners[deck] == nativeLoadOwner else { throw CancellationError() }
                    if preparation.sourceFrame == 0, let savedOpening = pendingNativeSavedOpening[deck],
                        savedOpening.matches(sourceTrack), let opening,
                        openingMatches(opening, track: sourceTrack, source: nativeMetadata?.source)
                    {
                        preparation.savedOpeningPreview = savedOpening.preview
                        loadPreparations[deck] = preparation
                    }
                    publishLoadPresentation()
                    pendingNativeSelection[deck] = nil
                    pendingNativeWaveforms[deck] = nil
                    pendingNativeSavedOpening[deck] = nil
                    nativePreviewReads.removeValue(forKey: deck)?.task.cancel()
                    preparingNativeMusic.remove(deck)
                    performanceHealth.markLoad(nativeLoadOwner, "deckPresentationPublished")
                    performanceHealth.markLoad(nativeLoadOwner, "transportRequested")
                }
                let requested = preparation
                try await playback.load(
                    track: preparedSourceTrack, store: store, deck: deck, sourceURL: sourceURL,
                    preparedAsset: preparedAsset, opening: opening, verifiedExport: verifiedExport,
                    temporaryExportDirectory: temporaryExportDirectory,
                    synced: recallState?.synced ?? syncPreference(deck), cloneSource: cloneSource,
                    sourceFrame: sourceFrame, loop: recallState?.loop?.bounds(frameCount: track.analysis.frameCount),
                    armLoop: !recalling, recalledKeylock: recallState?.keylock,
                    fluxEnabled: recallState?.fluxEnabled ?? false, reportStages: reportStages,
                    committed: { [weak self = self] generation in
                        guard let self else { return }
                        if let nativeLoadOwner { self.performanceHealth.markLoad(nativeLoadOwner, "transportCommitted") }
                        if deck == .b, let nativeLoadOwner {
                            self.performanceHealth.acceptMusicCueLoad(owner: nativeLoadOwner, generation: generation)
                        }
                        var acceptedTrack = preparedSourceTrack
                        if acceptedTrack.preparation.correctedKey != keyIntent.effective {
                            if let current = self.storedLibrary.track(id: trackID),
                                current.preparation.correctedKey == keyIntent.effective
                            {
                                acceptedTrack.preparation.copyKey(from: current.preparation)
                            } else {
                                acceptedTrack.preparation.correctedKey = keyIntent.effective
                            }
                        }
                        let actual = LoadPreparation(
                            token: token, track: acceptedTrack, sourceFrame: requested.sourceFrame,
                            generation: generation,
                            openingPreview: requested.openingPreview, savedOpeningPreview: requested.savedOpeningPreview,
                            artworkFile: requested.artworkFile)
                        if let outgoing = self.committedPreparations[deck]?.track.arrangementSource,
                            outgoing != acceptedTrack.arrangementSource
                        {
                            self.previousArrangementSources[deck] = outgoing
                        }
                        self.committedPreparations[deck] = actual
                        let frozenView = !recalling && self.performance.freezeOnLoad
                            ? self.automaticFreezeView(
                                deck: deck, token: token, track: acceptedTrack,
                                grid: keyIntent.grid ?? acceptedTrack.grid, sourceFrame: sourceFrame)
                            : nil
                        self.committedFrozenViews[deck] = frozenView
                        self.committedTrackIDs[deck] = trackID
                        self.recordDeckRecall(deck: deck, track: acceptedTrack, state: recallState)
                        if self.trackLoadFailures[deck] != nil { self.trackLoadFailures[deck] = nil }
                        #if os(iOS)
                            if deck.transportIndex < 2, self.s2MK1Bridge?.isReceiving == true {
                                self.primeS4Mixer(deck, stateKey: \.s2MK1Performance)
                            }
                            if deck.transportIndex < 2, self.s4MK1Bridge?.isReceiving == true {
                                self.primeS4Mixer(deck, stateKey: \.s4MK1Performance)
                            }
                            if deck.transportIndex >= 2 {
                                if self.s4MK1Bridge?.isReceiving == true {
                                    self.primeS4Mixer(deck, stateKey: \.s4MK1Performance)
                                } else if self.s4MK3Bridge?.isReceiving == true {
                                    self.primeS4Mixer(deck, stateKey: \.s4MK3Performance)
                                } else if self.s4Connection?.isReceiving == true {
                                    self.primeS4Mixer(deck)
                                } else if !self.primeTraktorFactoryMixer(deck) {
                                    self.primeS3Mixer(deck)
                                }
                                if self.x1MK3Bridge?.isReceiving == true {
                                    self.primeS4Mixer(deck, stateKey: \.x1MK3Performance)
                                }
                            }
                        #endif
                        let nativeSource = preparedSourceTrack.musicLibrarySources?.first { $0.platform == .iosMusic }
                        let nativeID = nativeSource.flatMap { UInt64($0.persistentID) }
                        self.playback.registerRecordingTrack(
                            deck: deck, generation: generation, artist: preparedSourceTrack.artist,
                            title: preparedSourceTrack.title,
                            guid: nativeID ?? UInt64(preparedSourceTrack.id.prefix(16), radix: 16))
                        let needsLateReconciliation =
                            !self.preparingPlayback.contains(deck) || self.loadTokens[deck] != token
                        if !self.preparingPlayback.contains(deck) {
                            self.loaded[deck] = trackID
                            self.loadTokens[deck] = token
                            self.loadPreparations[deck] = actual
                            self.viewport[deck] = sourceFrame
                            self.frozen.remove(deck)
                            self.frozenOnLoad.remove(deck)
                            self.previewing.remove(deck)
                            self.superSlicerRows[deck] = nil
                            self.gridDraft[deck] =
                                keyIntent.grid == nil ? self.pendingPreparations[trackID]?.value.grid : nil
                            self.prepareWaveform(preparedSourceTrack, waitsForNativeRepair: repairSavedWaveform)
                            self.warmCuePositions(deck: deck)
                        }
                        if self.loadTokens[deck] == token, let frozenView {
                            self.presentFrozenLoad(frozenView, deck: deck)
                        }
                        if needsLateReconciliation {
                            self.reconcileAcceptedGrid(keyIntent, token: token, deck: deck, generation: generation)
                        }
                    })
                guard loadTokens[deck] == token, let current = loadPreparations[deck] else { return }
                if let nativeLoadOwner { performanceHealth.markLoad(nativeLoadOwner, "loadReturned") }
                let currentGrid = current.track.grid
                if let grid = currentGrid, grid != sourceTrack.grid { try playback.updateGrid(grid, deck: deck) }
                current.acceptPlayback(playback.generations[deck])
                committedPreparations[deck] = current
                discardUnusedDeckCaches()
                committedTrackIDs[deck] = trackID
                revealDeck(for: libraryPresentation, deck: deck, nativeLoadOwner: nativeLoadOwner)
                if track.traktorPreparation == nil, let grid = currentGrid ?? track.grid {
                    synchronizeGridCue(trackID: trackID, grid: grid)
                }
                preparingPlayback.remove(deck)
                if pendingLoadPlay[deck] == (nativeLoadOwner ?? token) {
                    pendingLoadPlay[deck] = nil
                    let source: PlaybackInputSource = pendingControllerPlay.remove(deck) == nil ? .touch : .controller
                    pressPlay(deck: deck, vinylStop: false, source: source, replayingLoadPlay: true)
                }
                warmCuePositions(deck: deck)
                prepareWaveform(preparedSourceTrack, waitsForNativeRepair: repairSavedWaveform)
                if !recalling { enqueueHistory(event) }
                let warning = nativeMetadata.flatMap { libraryAnalysisWarnings[$0.source.id] }
                    ?? libraryAnalysisWarnings[trackID]
                    ?? preparedSourceTrack.musicLibrarySources?.lazy.compactMap { self.libraryAnalysisWarnings[$0.id] }
                        .first
                if let warning { musicLibraryNotices.addLoadedAnalysisNotice(warning) }
                if let opening {
                    prepareNativeWaveform(opening, track: preparedSourceTrack, deck: deck, token: token,
                                          repairSavedWaveform: repairSavedWaveform)
                }
                if !recalling { scheduleDeckAnalysis(deck: deck) }
            } catch {
                onFailure?(error)
                if loadTokens[deck] == token {
                    let sourceChanged = (error as? TransportError) == .nativeSourceChanged
                        || error is VerifiedMusicExport.RecordingMismatch
                    let willRetrySource = nativeLoadOwner != nil && sourceChanged
                    if !willRetrySource, pendingLoadPlay[deck] == (nativeLoadOwner ?? token) {
                        pendingLoadPlay[deck] = nil
                        pendingControllerPlay.remove(deck)
                    }
                    let obsoleteNativeLoad = nativeLoadOwner.map { nativeMusic.loadOwners[deck] != $0 } ?? false
                    let handledNativeFailure =
                        nativeLoadOwner != nil
                        && (error is CancellationError || sourceChanged)
                    if !obsoleteNativeLoad && !handledNativeFailure && !(recalling && error is CancellationError) {
                        reportTrackLoadFailure(deck: deck, title: track.title, error: error)
                    }
                    loaded[deck] = committedTrackIDs[deck]
                    loadPreparations[deck] = committedPreparations[deck]
                    discardUnusedDeckCaches()
                    gridDraft[deck] = committedTrackIDs[deck].flatMap { pendingPreparations[$0]?.value.grid }
                    if let view = committedFrozenViews[deck], view.token == committedPreparations[deck]?.token {
                        presentFrozenLoad(view, deck: deck)
                    }
                }
                if let actual = committedPreparations[deck], actual.token == token, let generation = actual.generation {
                    if loadPreparations[deck]?.token == token, keyIntent.grid != nil { gridDraft[deck] = nil }
                    reconcileAcceptedGrid(keyIntent, token: token, deck: deck, generation: generation)
                }
            }
            if loadTokens[deck] == token, preparingPlayback.contains(deck) { preparingPlayback.remove(deck) }
            refreshPlayback()
            if !waveformShutdown { scheduleMagneticGridPreparation(deck: deck) }
            if nativeMusic.loadOwners.isEmpty { startNativeMusicAnalysis() }
            scheduleDeckRecall()
        }
        playbackLoads = loadTask
        return loadTask
    }
    private func prepareNativeWaveform(
        _ opening: NativePlaybackOpening, track: Track, deck: DeckID, token: UUID, repairSavedWaveform: Bool
    ) {
        let includeWaveform = track.analysis.waveformDecodedFrames != nil
        guard track.nativePlaybackIdentity != nil, includeWaveform || track.hasRegisteredNativePlayback else { return }
        let source = WaveformLoadSource(track)
        nativeWaveformTasks[deck]?.cancel()
        nativeWaveformTokens[deck] = token
        let cache = track.hasRegisteredNativePlayback ? BandWaveforms.cacheURL(track: track, store: store) : nil
        let core = playback.core
        // A missing waveform may finish between tracks without ending the set.
        // Still yield whenever any deck, preview or other audio is active.
        let scope: WaveformWork.Scope = .stoppedDecks
        nativeWaveformTasks[deck] = Task { [weak self] in
            guard let self else { return }
            defer { if self.nativeWaveformTokens[deck] == token { self.nativeWaveformTasks[deck] = nil } }
            var repairsCache = false
            do {
                var colourCache = cache
                if !includeWaveform, let cache {
                    try await WaveformWork.waitUntilIdle(core, scope: scope)
                    if repairSavedWaveform {
                        await self.waveformWork[source]?.value
                        try await WaveformWork.waitUntilIdle(core, scope: scope)
                        repairsCache = self.loadedWaveforms[source] == nil
                    }
                    let complete = await self.nativeMusic.files.run {
                        BandWaveforms.hasCompleteCache(at: cache, frameCount: track.analysis.frameCount)
                    }
                    if complete {
                        guard repairsCache else { return }
                        colourCache = nil
                    }
                }
                try Task.checkCancellation()
                guard self.loadTokens[deck] == token else { return }
                let full: AudioAnalysis
                do {
                    let previews: NativeWaveformPreviewDelivery? = if includeWaveform {
                        NativeWaveformPreviewDelivery { [weak self] value in
                            guard let self, self.loadTokens[deck] == token, !WaveformWork.isPaused(core, scope: scope),
                                let pin = self.loadPreparations[deck], WaveformLoadSource(pin.track) == source
                            else { return }
                            var value = value
                            value.waveformReference = track.analysis.waveformReference
                            self.cacheWaveform(value, for: source)
                        }
                    } else {
                        nil
                    }
                    let updates = previews?.continuation
                    defer { previews?.finish() }
                    full = try await opening.waveform(
                        cache: colourCache, matching: track.analysis, includeWaveform: includeWaveform || repairsCache,
                        waitUntilIdle: { try await WaveformWork.waitUntilIdle(core, scope: scope) }
                    ) { value in
                        _ = updates?.yield(value)
                    }
                }
                try await WaveformWork.waitUntilIdle(core, scope: scope)
                guard self.loadTokens[deck] == token else { return }
                defer {
                    if self.loadTokens[deck] == token { self.nativeWaveformCacheReady[deck] = token }
                }
                if repairsCache {
                    try await self.repairNativeWaveform(full, matching: track, deck: deck, token: token)
                    return
                }
                guard includeWaveform, let snapshot = try await self.service.updateNativeWaveform(full, matching: track)
                else { return }
                self.adoptLibrary(snapshot)
                guard let current = self.storedLibrary.track(id: track.id),
                    current.hasSameNativePlayback(as: track),
                    current.analysis.configurationID == full.configurationID,
                    current.analysis.waveformReference == snapshot.track(id: track.id)?.analysis.waveformReference
                else { return }
                for target in DeckID.allCases {
                    guard var pin = self.loadPreparations[target], pin.track.id == track.id,
                        self.loadTokens[target] == pin.token,
                        pin.track.hasSameNativePlayback(as: track),
                        pin.track.analysis.configurationID == track.analysis.configurationID
                    else { continue }
                    pin.track.analysis = pin.track.analysis.replacingWaveform(
                        full.waveform, configurationID: full.configurationID, frameCount: full.frameCount,
                        decodedFrames: nil)
                    pin.track.analysis.waveformReference = current.analysis.waveformReference
                    self.loadPreparations[target] = pin
                    // Publish the full coverage even when the last preview has the same bin count.
                    self.waveformRevisions[target] = (self.waveformRevisions[target] ?? 0) &+ 1
                    if self.committedPreparations[target]?.token == pin.token {
                        self.committedPreparations[target] = pin
                    }
                }
                self.cacheWaveform(current.analysis.replacingWaveform(full.waveform), for: WaveformLoadSource(current))
                self.discardUnusedDeckCaches()
            } catch is CancellationError {} catch {
                self.logAnalysis("Waveform unavailable for \(track.title): \(error.localizedDescription)")
                if repairsCache && self.loadTokens[deck] == token {
                    self.status = "Waveform unavailable: \(error.localizedDescription)"
                }
            }
        }
    }

    private func repairNativeWaveform(_ full: AudioAnalysis, matching track: Track, deck: DeckID, token: UUID) async throws {
        guard full.frameCount == track.analysis.frameCount else { throw TransportError.nativeSourceChanged }
        let source = WaveformLoadSource(track)
        let recovered = track.analysis.replacingWaveform(full.waveform)
        let core = playback.core
        func isCurrent() -> Bool {
            guard loadTokens[deck] == token, waveformSource(for: deck) == source,
                  let current = storedLibrary.track(id: track.id), current.hasSameNativePlayback(as: track)
            else { return false }
            return WaveformLoadSource(current) == source
        }
        while true {
            try await WaveformWork.waitUntilIdle(core, scope: .stoppedDecks)
            guard isCurrent() else { throw CancellationError() }
            do {
                try await store.repairSavedWaveformCache(recovered) {
                    try WaveformWork.check(core, scope: .stoppedDecks)
                }
                break
            } catch is WaveformWorkPaused {
                continue
            }
        }
        try await WaveformWork.waitUntilIdle(core, scope: .stoppedDecks)
        guard isCurrent() else { throw CancellationError() }
        cacheWaveform(recovered, for: source)
    }

    func flushNativeWaveforms() async { for task in Array(nativeWaveformTasks.values) { await task.value } }

    var deckAnalysisIsRunning: Bool { !deckAnalysisTasks.isEmpty }

    func reportTrackLoadFailure(deck: DeckID, title: String, error: Error) {
        let label = title.components(separatedBy: .controlCharacters).joined(separator: " ")
        let message = "Could not load “\(label)”. \(error.localizedDescription) Load a track to continue."
        trackLoadFailures[deck] = message
        status = message
        logAnalysis("Deck \(deck.rawValue.uppercased()) load failed: \(message)")
    }

    func cancelDeckLoadIntent(deck: DeckID) {
        if deck == .b { performanceHealth.cancelMusicCueLoad() }
        pendingLoadPlay[deck] = nil
        pendingControllerPlay.remove(deck)
        deckAnalysisTasks[deck]?.cancel()
        nativeWaveformTasks[deck]?.cancel()
    }

    func scheduleDeckAnalysis(deck: DeckID) {
        guard !waveformShutdown, !playback.core.performanceWorkGate.isProtected, !arrangementPlaybackActive, !isPreparingTrack(deck),
            deckAnalysisTasks[deck] == nil, let pin = loadPreparations[deck], let generation = pin.generation,
            deckAnalysisAttempts[deck] != pin.token,
            pin.track.needsFullPreparationAnalysis
        else { return }
        let token = pin.token
        let id = pin.track.id
        cancelNativeMusicAnalysis()
        deckAnalysisAttempts[deck] = token
        deckAnalysisTasks[deck] = Task(priority: .background) { [weak self] in
            guard let self else { return }
            defer {
                self.deckAnalysisTasks[deck] = nil
                if Task.isCancelled { self.scheduleDeckAnalysis(deck: deck) }
                if self.deckAnalysisTasks.isEmpty { self.startNativeMusicAnalysis() }
            }
            let barProgress =
                pin.track.needsAutomaticBarAnalysis ? "Finding the beat grid for \(pin.track.title)…" : nil
            if let barProgress { self.status = barProgress }
            do {
                self.logAnalysis("Analysing \(pin.track.title) after audio readiness")
                let snapshot: LibrarySnapshot
                if pin.track.nativeLibraryOnly == true {
                    guard let sources = pin.track.musicLibrarySources,
                        let item = self.musicLibraryCatalog?.firstDownload(matching: sources)
                    else { throw MusicLibraryError.missingAudio }
                    snapshot = try await self.withNativeAudio(item) { prepared in
                        try await self.service.analyzeNativeMusic(
                            url: prepared.url, musicLibrary: prepared.metadata,
                            preservePreparationFor: Set(self.loaded.values).subtracting([id]),
                            configuration: self.analysisConfiguration)
                    }
                } else {
                    snapshot = try await self.service.importAudio(
                        url: self.store.mediaDirectory.appendingPathComponent(pin.track.mediaFilename),
                        preservePreparationFor: Set(self.loaded.values).subtracting([id]), copyMedia: false,
                        forceFullAnalysis: true, configuration: self.analysisConfiguration)
                }
                try Task.checkCancellation()
                self.adoptLibrary(snapshot)
                guard self.loadTokens[deck] == token, self.loadPreparations[deck]?.generation == generation,
                    !self.arrangementPlaybackActive, let analysed = snapshot.track(id: id)
                else { return }
                var updated = try await self.store.hydrateAsync(analysed).resolvingTraktorPreparation()
                try Task.checkCancellation()
                guard self.loadTokens[deck] == token, self.loadPreparations[deck]?.generation == generation,
                    !self.arrangementPlaybackActive
                else { return }
                if let pending = self.pendingPreparations[id] { updated.preparation = pending.value }
                if let grid = updated.grid, grid != self.grid(deck) {
                    try self.playback.updateGrid(grid, deck: deck)
                    if updated.automaticBarGrid != nil {
                        self.synchronizeGridCue(trackID: id, grid: grid)
                    }
                }
                let accepted = LoadPreparation(
                    token: token, track: updated, sourceFrame: pin.sourceFrame,
                    generation: generation, artworkFile: pin.artworkFile)
                self.loadPreparations[deck] = accepted
                self.committedPreparations[deck] = accepted
                if pin.track.analysis.contentSHA256 != updated.analysis.contentSHA256 {
                    self.cancelMagneticGridPreparation(deck: deck)
                }
                if !self.waveformShutdown { self.scheduleMagneticGridPreparation(deck: deck) }
                self.prepareWaveform(updated)
                self.refreshPlayback()
                if let barProgress, self.status == barProgress {
                    self.status =
                        updated.automaticBarGrid.map { String(format: "Beat grid ready: %.2f BPM.", $0.bpm) }
                        ?? "Beat-grid analysis finished. Saved preparation is retained."
                }
                var missing = [String]()
                if updated.bpm == nil { missing.append("BPM") }
                if updated.key == nil { missing.append("key") }
                self.logAnalysis(
                    missing.isEmpty
                        ? "Analysis finished for \(updated.title)."
                        : "Analysis finished for \(updated.title). No reliable \(missing.joined(separator: " or ")) was detected."
                )
            } catch is CancellationError {
                if let barProgress, self.status == barProgress { self.status = "" }
                if self.deckAnalysisAttempts[deck] == token { self.deckAnalysisAttempts[deck] = nil }
            } catch {
                if let barProgress, self.status == barProgress {
                    self.status = "Beat-grid analysis failed. Saved preparation is retained."
                }
                self.logAnalysis("Analysis unavailable for \(pin.track.title): \(error.localizedDescription)")
            }
        }
    }

    func updateDeckAnalysisScheduling(wasPlaying: Bool) {
        if playback.core.performanceWorkGate.isProtected || arrangementPlaybackActive {
            cancelNativeMusicAnalysis()
            for task in deckAnalysisTasks.values { task.cancel() }
        } else if wasPlaying {
            for deck in DeckID.allCases { scheduleDeckAnalysis(deck: deck) }
            startNativeMusicAnalysis()
        }
    }

    func flushDeckAnalysis() async { for task in Array(deckAnalysisTasks.values) { await task.value } }

    private func reconcileAcceptedGrid(_ intent: PendingLoadKey, token: UUID, deck: DeckID, generation: UInt64) {
        guard let grid = intent.grid, let actual = committedPreparations[deck], actual.token == token,
            actual.generation == generation, actual.track.grid != grid
        else { return }
        do {
            try playback.reconcileGrid(grid, deck: deck, generation: generation) { [weak self] in
                guard let self, intent.grid == grid, var accepted = self.committedPreparations[deck],
                    accepted.token == token, accepted.generation == generation
                else { return }
                accepted.track.preparation.grid = grid
                accepted.track.preparation.gridIsManual = true
                accepted.track.preparation.gridWasEditedByUser = true
                self.committedPreparations[deck] = accepted
                if self.loadPreparations[deck]?.token == token, self.loadPreparations[deck]?.generation == generation {
                    self.loadPreparations[deck]?.track.preparation.grid = grid
                    self.loadPreparations[deck]?.track.preparation.gridIsManual = true
                    self.loadPreparations[deck]?.track.preparation.gridWasEditedByUser = true
                }
            }
        } catch { status = error.localizedDescription }
    }
    public func flushWrites() async {
        await flushNativeMusicLoads()
        await playbackLoads?.value
        for fit in Array(pendingMagneticGridFits.values) { await fit.task.value }
        await flushDeckRecallWrites()
        await preparationWrites?.value
        await flushHistoryWrites()
    }
    func flushNativeWaveformPreviews() async {
        for read in Array(nativePreviewReads.values) { _ = await read.task.value }
    }
    public func flushWaveforms() async { for work in Array(waveformWork.values) { await work.value } }
    private static func matchesSavedWaveform(_ preview: Track, _ track: Track) -> Bool {
        !preview.analysis.waveform.isEmpty && track.analysis.waveformReference != nil
            && preview.analysis.waveformDecodedFrames == track.analysis.waveformDecodedFrames
            && WaveformLoadSource(preview) == WaveformLoadSource(track)
    }

    private func prepareWaveform(
        _ track: Track, takingPreviewFrom deck: DeckID? = nil, waitsForNativeRepair: Bool = false
    ) {
        guard !waveformShutdown, track.analysis.waveformReference != nil else { return }
        let source = WaveformLoadSource(track)
        guard waveformWork[source] == nil, loadedWaveforms[source] == nil else { return }
        if !track.analysis.waveform.isEmpty {
            cacheWaveform(track.analysis, for: source)
            return
        }
        let request = UUID()
        let storage = store
        // Transfer a read only when it can still supply the loaded waveform.
        let pending = deck.flatMap { deck -> Task<Track?, Never>? in
            guard let read = nativePreviewReads[deck], read.matches(track) else { return nil }
            nativePreviewReads[deck] = nil
            return read.task
        }
        waveformRequests[source] = request
        preparingWaveformSources.insert(source)
        waveformWork[source] = Task { [weak self] in
            defer {
                if let self, self.waveformRequests[source] == request {
                    self.waveformRequests[source] = nil
                    self.waveformWork[source] = nil
                    self.preparingWaveformSources.remove(source)
                }
            }
            do {
                let preview = await withTaskCancellationHandler {
                    await pending?.value
                } onCancel: {
                    pending?.cancel()
                }
                try Task.checkCancellation()
                let hydrated: Track
                if let preview, Self.matchesSavedWaveform(preview, track) {
                    hydrated = preview
                } else if waitsForNativeRepair {
                    hydrated = try await storage.readSavedWaveform(track)
                } else {
                    hydrated = try await storage.hydrateAsync(track)
                }
                guard !Task.isCancelled, let self, self.waveformRequests[source] == request,
                    self.retainedWaveformSources.contains(source)
                else { return }
                self.cacheWaveform(hydrated.analysis, for: source)
            } catch is CancellationError {} catch {
                if !waitsForNativeRepair, let self, self.waveformRequests[source] == request,
                    DeckID.allCases.contains(where: { self.waveformSource(for: $0) == source })
                {
                    self.status = "Waveform unavailable: \(error.localizedDescription)"
                }
            }
        }
    }
    /// Play requests now submit synchronously. Retained for existing callers.
    public func flushTransportRequests() async {}
    public func showLibrary(fullyExpanded: Bool = false) {
        browserPresentationExpands = fullyExpanded
        suggestionWork?.cancel()
        suggestionRequest = UUID()
        suggestionDestination = nil
        coverSuggestionReference = nil
        suggestions = []
        suggestionMessage = nil
        browserVisible = true
        publishBrowserPresentation()
    }
    func showSuggestions(fromCover deck: DeckID) {
        let peer = deck.opposite
        let destination = suggestionDeckIsActive(peer) ? deck : peer
        guard loaded[deck] != nil, !suggestionDeckIsActive(destination) else {
            showLibrary(fullyExpanded: true)
            return
        }
        showSuggestions(destination: destination, fromCover: deck)
    }

    func libraryDeckCanLoad(_ deck: DeckID) -> Bool {
        // Read the transport at release, rather than the previous display frame.
        // An ended track is no longer protected; playing and queued remain protected.
        let displayed = controlDisplay[deck].phase
        return !(playback.core.deckPhase(deck) ?? displayed).active
    }

    private func suggestionDeckIsActive(_ deck: DeckID) -> Bool { !libraryDeckCanLoad(deck) }

    /// Clear the cover-specific recommendation context when browsing ordinary songs.
    func clearCoverSuggestionLoadScope() {
        guard coverSuggestionReference != nil else { return }
        suggestionWork?.cancel()
        suggestionRequest = UUID()
        coverSuggestionReference = nil
        suggestionDestination = nil
        suggestions = []
        suggestionMessage = nil
    }

    public func showSuggestions(destination: DeckID) {
        showSuggestions(destination: destination, fromCover: nil)
    }

    private func showSuggestions(destination: DeckID, fromCover deck: DeckID?) {
        let referenceDeck = deck ?? destination.opposite
        guard loaded[referenceDeck] != nil else {
            showLibrary(fullyExpanded: true)
            return
        }
        browserPresentationExpands = true
        coverSuggestionReference = deck
        suggestionDestination = destination
        browserVisible = true
        selectedTrackID = nil
        publishBrowserPresentation()
        refreshSuggestions()
    }
    private func publishBrowserPresentation() {
        // Deliver requests without cancelling shared-model observation registrations.
        browserPresentationID = UUID()
        browserPresentationRequests.send(browserPresentationID)
    }
    public func refreshSuggestions() {
        suggestionWork?.cancel()
        let request = UUID()
        suggestionRequest = request
        guard let destination = suggestionDestination else { return }
        let other = coverSuggestionReference ?? destination.opposite
        guard let reference = loaded[other] else {
            suggestions = []
            suggestionMessage = "Load a reference track on deck \(other.rawValue.uppercased())."
            return
        }
        let context = SuggestionContext(
            referenceTrackID: reference, destination: destination, performanceBPM: playbackSnapshot?.masterBPM,
            usePerformanceBPM: playbackSnapshot?[other].phase.active == true && playbackSnapshot?[other].synced == true,
            loadedTrackIDs: Set(loaded.values).union(performedRecommendationIDs), libraryRevision: storedLibrary.revision,
            historyRevision: storedLibrary.adaptiveMemory.revision)
        let librarySource = libraryReadSource()
        let referenceTrack = track(other)
        let referenceToken = loadPreparations[other]?.token
        suggestions = []
        suggestionMessage = nil
        suggestionWork = Task {
            do {
                let ranked = try await PerformerSuggestions.rankAsync(
                    librarySource: librarySource, context: context, referenceOverride: referenceTrack)
                guard !Task.isCancelled, suggestionRequest == request, loaded[other] == reference,
                    Set(loaded.values).union(performedRecommendationIDs) == context.loadedTrackIDs,
                    loadPreparations[other]?.token == referenceToken,
                    track(other)?.preparation == referenceTrack?.preparation
                else { return }
                if storedLibrary.revision != context.libraryRevision {
                    refreshSuggestions()
                    return
                }
                suggestions = ranked
            } catch is CancellationError {} catch {
                if suggestionRequest == request {
                    suggestions = []
                    suggestionMessage = error.localizedDescription
                }
            }
        }
    }
    public func detectGrid(deck: DeckID) {
        guard let track = track(deck), let preparation = gridPreparation(deck), !arrangementPlaybackActive,
            !preparingPlayback.contains(deck), !applyingGrids.contains(deck), !preparation.gridLocked,
            !gridLocked.contains(deck), !detectingGrids.contains(deck),
            preparation.gridMode == .fixed || preparation.adaptiveMap == nil, let state = playbackSnapshot?[deck],
            !state.loopEnabled, !state.jumpPending
        else {
            status = "Pause both decks and unlock the fixed grid before detection."
            return
        }
        let pcm = BandWaveforms.cacheURL(track: track, store: store)
        let generation = state.generation
        let configuration = analysisConfiguration
        detectingGrids.insert(deck)
        status = "Detecting the beat grid from audio."
        gridDetectionTasks[deck] = Task {
            defer {
                detectingGrids.remove(deck)
                gridDetectionTasks[deck] = nil
            }
            do {
                let result = try await AnalysisWorker.shared.detectBeatGrid(
                    pcm: pcm, matching: track.analysis, configuration: configuration)
                try Task.checkCancellation()
                guard loaded[deck] == track.id, playbackSnapshot?[deck].generation == generation,
                    !arrangementPlaybackActive, !preparingPlayback.contains(deck), !applyingGrids.contains(deck),
                    !gridLocked.contains(deck), gridPreparation(deck) == preparation,
                    playbackSnapshot?[deck].loopEnabled == false, playbackSnapshot?[deck].jumpPending == false
                else { return }
                guard let result else {
                    status = "No reliable beat grid was detected. The saved grid is retained."
                    return
                }
                saveGrid(result.grid, deck: deck)
                status = String(format: "Detected %.2f BPM.", result.grid.bpm)
                if track.traktorPreparation?.normalized.grid != nil { status += " RESET restores the imported grid." }
                if result.downbeatConfidence == nil { status += " Check the bar start." }
            } catch is CancellationError { status = "Grid detection stopped. The saved grid is retained." } catch {
                status = error.localizedDescription
            }
        }
    }

    public func saveGrid(_ grid: BeatGrid, deck: DeckID, edit: BeatGridEdit? = nil) {
        saveGrid(grid, deck: deck, edit: edit, fixedGridCommitted: nil)
    }

    func saveGrid(
        _ grid: BeatGrid, deck: DeckID, edit: BeatGridEdit?, finishingS4PlatterEdit: Bool = false,
        fixedGridCommitted: (() -> Void)?
    ) {
        guard let track = track(deck) else { return }
        guard playbackSnapshot?[deck].phase != .queued else {
            gridDraft[deck] = nil
            status = TransportError.unresolved.localizedDescription
            return
        }
        guard !applyingGrids.contains(deck) else { return }
        var preparation =
            pendingPreparations[track.id]?.value ?? storedLibrary.track(id: track.id)?.preparation ?? track.preparation
        let adaptive = preparation.adaptiveMap != nil && preparation.gridMode != .fixed
        guard !preparation.gridLocked || (finishingS4PlatterEdit && edit == .phase && !adaptive) else {
            status = "Unlock preparation before editing the grid."
            return
        }
        for destination in DeckID.allCases where loaded[destination] == track.id {
            cancelPendingMagneticGridFit(deck: destination)
        }
        if let map = preparation.adaptiveMap, preparation.gridMode != .fixed, let fixed = preparation.grid {
            do {
                preparation.adaptiveMap = try map.transforming(
                    tempoFactor: grid.bpm / fixed.bpm, frameOffset: grid.anchorFrame - fixed.anchorFrame,
                    frameCount: track.analysis.frameCount)
                preparation.gridIsManual = true
                preparation.gridWasEditedByUser = true
                gridDraft[deck] = nil
                saveAdaptivePreparation(preparation, deck: deck)
            } catch {
                gridDraft[deck] = nil
                status = error.localizedDescription
            }
            return
        }
        do {
            if !preparingPlayback.contains(deck) {
                if let edit, let generation = playback.generations[deck] {
                    var peers: [DeckID: UInt64] = [:]
                    for destination in DeckID.allCases
                    where destination != deck && loaded[destination] == track.id && !preparingPlayback.contains(destination) {
                        if let peer = playback.generations[destination], committedPreparations[destination]?.generation == peer {
                            peers[destination] = peer
                        }
                    }
                    if !peers.isEmpty || fixedGridCommitted != nil || edit == .beatFixTempo {
                        let destinations = Set(peers.keys).union([deck])
                        try playback.reconcileGrid(grid, deck: deck, generation: generation, edit: edit, peers: peers) {
                            [weak self] in
                            self?.commitFixedGrid(grid, track: track, destinations: destinations)
                            fixedGridCommitted?()
                        }
                        return
                    }
                }
                try playback.updateGrid(grid, deck: deck, edit: edit)
            }
        } catch {
            status = error.localizedDescription
            return
        }
        commitFixedGrid(grid, track: track, destinations: [deck])
        fixedGridCommitted?()
    }

    private func commitFixedGrid(_ grid: BeatGrid, track: Track, destinations: Set<DeckID>) {
        var preparation =
            pendingPreparations[track.id]?.value ?? storedLibrary.track(id: track.id)?.preparation ?? track.preparation
        let gridChanged = preparation.grid != grid
        preparation.adaptiveMap = nil
        preparation.gridMode = .fixed
        preparation.grid = grid
        preparation.gridIsManual = true
        preparation.gridWasEditedByUser = true
        adaptiveUndo[track.id] = nil
        for destination in DeckID.allCases
        where loaded[destination] == track.id && (destinations.contains(destination) || preparingPlayback.contains(destination)) {
            if let identity = loadPreparations[destination]?.token { pendingLoadKeys[identity]?.value?.grid = grid }
            loadPreparations[destination]?.track.preparation.grid = grid
            loadPreparations[destination]?.track.preparation.gridIsManual = true
            loadPreparations[destination]?.track.preparation.gridWasEditedByUser = true
            if !preparingPlayback.contains(destination), let pin = loadPreparations[destination] {
                committedPreparations[destination] = pin
            }
        }
        for deck in destinations where loaded[deck] == track.id {
            gridDraft[deck] = grid
            if gridChanged { refitGridInspection(grid, deck: deck) }
        }
        refreshSuggestions()
        synchronizeGridCue(trackID: track.id, grid: grid)
        persistGridPreparation(preparation, trackID: track.id) {
            for deck in destinations where self.loaded[deck] == track.id && self.gridDraft[deck] == grid {
                self.gridDraft[deck] = nil
            }
        }
    }

    private func persistGridPreparation(_ preparation: Preparation, trackID: String, didSave: (() -> Void)? = nil) {
        let token = UUID()
        pendingPreparations[trackID] = (token, preparation)
        let previous = preparationWrites
        preparationWrites = Task {
            await previous?.value
            do {
                adoptLibrary(try await service.updatePreparation(trackID: trackID, preparation: preparation))
                if pendingPreparations[trackID]?.token == token {
                    pendingPreparations[trackID] = nil
                    didSave?()
                }
                refreshSuggestions()
                refreshPlayback()
            } catch { status = error.localizedDescription }
        }
    }
    #if os(iOS)
        func ejectNativeTraktorDeck(_ deck: DeckID) {
            guard !arrangementPlaybackActive, !isPreparingTrack(deck),
                let state = playbackSnapshot?[deck], state.phase != .empty
            else { return }
            guard !state.phase.active else {
                status = "Pause the deck before ejecting its track."
                return
            }
            let token = loadTokens[deck]
            do {
                try playback.eject(deck: deck) { [weak self] in
                    guard let self, loadTokens[deck] == token else { return }
                    endS2Grid(deck: deck, save: false)
                    resetControllerWheelJog(deck, restoreRate: false)
                    deckAnalysisTasks.removeValue(forKey: deck)?.cancel()
                    nativeWaveformTasks.removeValue(forKey: deck)?.cancel()
                    cancelMagneticGridPreparation(deck: deck)
                    cancelPendingMagneticGridFit(deck: deck)
                    loadTokens[deck] = nil
                    loadPreparations[deck] = nil
                    committedPreparations[deck] = nil
                    previousArrangementSources[deck] = nil
                    committedFrozenViews[deck] = nil
                    committedTrackIDs[deck] = nil
                    recordDeckRecall(deck: deck, track: nil)
                    pendingLoadPlay[deck] = nil
                    pendingControllerPlay.remove(deck)
                    trackLoadFailures[deck] = nil
                    loaded[deck] = nil
                    discardUnusedDeckCaches()
                    if lastLoadedDeck == deck { lastLoadedDeck = DeckID.allCases.first { loaded[$0] != nil } }
                    loadedTrackCache[deck] = nil
                    stoppedStripePlayheads[deck] = nil
                    viewport[deck] = 0
                    gridDraft[deck] = nil
                    gridGestureDraft[deck] = nil
                    gridViewportBeforeInspection[deck] = nil
                    stopGridInspectionMotion(deck: deck)
                    gridInspectionZoom[deck] = nil
                    editing.remove(deck)
                    frozen.remove(deck)
                    frozenOnLoad.remove(deck)
                    superSlicerRows[deck] = nil
                    previewing.remove(deck)
                    refreshSuggestions()
                }
                refreshPlayback()
            } catch { status = error.localizedDescription }
        }
    #endif

    public func startPlaybackMonitor() {
        guard workspaceReady, playbackMonitor == nil else { return }
        performanceHealth.resetMonitorClock()
        #if os(iOS)
            if !z1Enabled, UserDefaults.standard.object(forKey: "controllers.nativeZ1.enabled") as? Bool != false {
                toggleZ1()
            }
            if !playback.offline {
                configureControllerMIDI()
                if controllerInput.shouldStartAutomatically { controllerInput.start() }
                startBeatpad()
                startS2MK1Bridge()
                startS2MK2()
                startS2MK3()
                startS3()
                startS4MK2()
                startS4MK1Bridge()
                startS4MK3Bridge()
                startTraktorModularBridges()
            }
        #endif
        playbackMonitor = Task { [weak self] in
            while !Task.isCancelled {
                #if os(iOS)
                    self?.settleS2Scratch()
                #endif
                self?.refreshPlayback()
                #if os(iOS)
                    self?.maintainBeatpad()
                    self?.maintainS2MK1Bridge()
                    self?.maintainS2Extras()
                    self?.maintainS2MK2Mic()
                    self?.refreshS2MK2Lights()
                    self?.refreshS2Lights()
                    self?.refreshS3Lights()
                    self?.maintainS4Input()
                    self?.refreshS4Lights()
                    self?.maintainS4MK1Bridge()
                    self?.maintainS4MK3Bridge()
                    self?.maintainTraktorModularBridges()
                    self?.maintainTraktorFactoryBridges()
                #endif
                do { try await Task.sleep(for: .milliseconds(33)) } catch { return }
            }
        }
    }
    func connectedControllerLights() -> [String] {
        var names: [String] = []
        #if os(macOS) || os(iOS)
            if z1Connection?.isReceiving == true || controllerInput.isZ1BridgeConnected { names.append("Z1") }
        #endif
        #if os(iOS)
            if beatpadConnection?.isConnected == true { names.append("Beatpad") }
            if s2MK1Bridge?.isReceiving == true { names.append("S2 Mk1") }
            if s2MK2Connection?.isReceiving == true { names.append("S2 Mk2") }
            if s2Connection?.isReceiving == true { names.append("S2 Mk3") }
            if s3Connection?.isReceiving == true { names.append("S3") }
            if s4MK1Bridge?.isReceiving == true { names.append("S4 Mk1") }
            if s4Connection?.isReceiving == true { names.append("S4 Mk2") }
            if s4MK3Bridge?.isReceiving == true { names.append("S4 Mk3") }
            if z1MK2Bridge?.isReceiving == true { names.append("Z1 Mk2") }
            if x1MK3Bridge?.isReceiving == true { names.append("X1 Mk3") }
            names.append(contentsOf: receivingFactoryControllers.map(\.rawValue))
        #endif
        return names
    }

    public func stopPlaybackMonitor() {
        controllerInput.stop()
        recoveryState.cancel()
        suggestionWork?.cancel()
        persistMixerPreferences()
        playbackMonitor?.cancel()
        playbackMonitor = nil
        #if os(macOS) || os(iOS)
            z1Connection?.stop()
            z1Connection = nil
            z1Enabled = false
        #endif
        #if os(iOS)
            beatpadConnection?.stop()
            beatpadConnection = nil
            s2MK1Bridge?.stop()
            s2MK1Bridge = nil
            s2MK1Receiving = false
            s2MK2Connection?.stop()
            s2MK2Connection = nil
            s2Connection?.stop()
            s2Connection = nil
            s3Connection?.stop()
            s3Connection = nil
            s4Connection?.stop()
            s4Connection = nil
            s4MK1Bridge?.stop()
            s4MK1Bridge = nil
            s4MK1Receiving = false
            s4MK3Bridge?.stop()
            s4MK3Bridge = nil
            z1MK2Bridge?.stop()
            z1MK2Bridge = nil
            x1MK3Bridge?.stop()
            x1MK3Bridge = nil
            z1MK2Receiving = false
            x1MK3Receiving = false
            stopTraktorFactoryBridges()
        #endif
        playback.stopAudio()
        refreshPlayback()
    }
    public func refreshPlayback() {
        if bassAssistanceMode != .off {
            bassAssistanceMeter = playback.core.bassAssistanceMeter
        } else if bassAssistanceMeter != BassAssistanceMeter() {
            bassAssistanceMeter = BassAssistanceMeter()
        }
        if outputRoute != playback.outputRoute { outputRoute = playback.outputRoute }
        if automaticOutputDevice != playback.automaticOutputDevice { automaticOutputDevice = playback.automaticOutputDevice }
        let wasRecording = isRecording || recordingFinishing
        if isRecording != playback.isRecording { isRecording = playback.isRecording }
        if recordingFinishing != playback.recordingFinishing { recordingFinishing = playback.recordingFinishing }
        if !isRecording, recordingLocationOwner != nil {
            recordingLocationOwner = nil
            recordingLocation = ""
        }
        if wasRecording && !isRecording && !recordingFinishing {
            recordingLimitTask?.cancel()
            recordingLimitTask = nil
            refreshRecordings()
            if let error = playback.recordingError { status = error }
        }
        let (snapshot, messages) = playback.snapshotAndMessages()
        liveStems.reconcile(snapshot, playback: playback)
        if let snapshot {
            performanceDisplayFrames?.observePlayback(snapshot)
            performanceHealth.observeZ1Cue(snapshot.b)
        }
        if !storeAccess.hasActivePerformance, snapshot?.anyDeckActive == true || isRecording {
            storeAccess.beginPerformance()
        }
        protectPerformanceWork()
        savePerformanceHealth()
        if cloudTask != nil || macSourceTransferWork != nil,
            isRecording || recordingFinishing
                || snapshot.map({ value in DeckID.allCases.contains { value[$0].phase.active || value[$0].touchActive }
                }) == true
        {
            cancelCloudSyncForPlayback()
        }
        let sourceActions = playback.preparingSourceDecks
        if preparingSourceActions != sourceActions { preparingSourceActions = sourceActions }
        if let snapshot {
            captureDeckRecall(snapshot)
            playbackSnapshot = snapshot
            prepareFreezeAudio(snapshot)
            retainPerformanceRecommendations(snapshot)
            retainPerformedPair(snapshot)
            if pendingTransitionLibrary != nil && !snapshot.anyDeckActive { publishTransitionLibrary() }
            if usesIPadRecommendationHistory { retainIPadRecommendations(snapshot) }
            maintainRecovery(snapshot)
            #if os(macOS) || os(iOS)
                if let z1Connection, z1Connection.isReceiving { z1Connection.send(z1Feedback(snapshot)) }
            #endif
            if controllerInput.originalZ1Bridge {
                controllerInput.queueZ1Feedback(z1Feedback(snapshot))
            }
            var nextViewport = viewport
            for deck in snapshot.deckIDs {
                guard let state = waveformPlayback(deck), state.phase != .empty, !playback.hasPendingTouchRelease(deck) else { continue }
                if let generation = pendingStripeJumps[deck] {
                    if generation != state.generation {
                        pendingStripeJumps[deck] = nil
                    } else if !state.jumpPending, !playback.hasPendingJump(deck) {
                        previewing.remove(deck)
                    }
                }
                guard !editing.contains(deck), !previewing.contains(deck), !frozen.contains(deck),
                    displayedStripePlayhead(deck) == nil else { continue }
                if nextViewport[deck] != state.waveformFrame { nextViewport[deck] = state.waveformFrame }
            }
            if nextViewport != viewport { viewport = nextViewport }
        }
        if let error = messages.compactMap(\.error).last { status = error.localizedDescription }
    }

    func setFreezeWaveformPreparationSpan(_ span: Double?, deck: DeckID, owner: ObjectIdentifier) {
        if let span {
            freezeWaveformWindows[deck] = (owner, span)
        } else if freezeWaveformWindows[deck]?.owner == owner {
            freezeWaveformWindows[deck] = nil
        } else { return }
        if let snapshot = playback.core.snapshot() { prepareFreezeAudio(snapshot) }
    }

    private func prepareFreezeAudio(_ snapshot: PlaybackSnapshot) {
        guard !snapshot.anyDeckActive, !snapshot.clockRunning, !isRecording, !recordingFinishing,
            !playback.core.performanceWorkGate.isProtected
        else { return }
        for deck in snapshot.deckIDs where !isPreparingTrack(deck) && !preparingPlayback.contains(deck) {
            let cues = loaded[deck].flatMap { performance.cues[$0] } ?? [:]
            let frames = cues.compactMapValues { cue in
                cue.loopEnd != nil && cue.frame.isFinite ? boundedFrame(cue.frame, deck: deck) : nil
            }
            let span = frozen.contains(deck) && !editing.contains(deck) ? freezeWaveformWindows[deck]?.span : nil
            playback.prepareFreezeCaches(deck: deck, cues: frames, center: viewport[deck] ?? 0, span: span,
                                         snapshot: snapshot)
        }
    }

    private func captureDeckRecall(_ snapshot: PlaybackSnapshot, includingPlaying: Bool = false) {
        var changed = false
        for deck in snapshot.deckIDs {
            let state = snapshot[deck]
            guard state.phase != .empty, state.phase != .queued,
                includingPlaying || (!state.phase.active && !state.touchActive),
                !state.touchActive || state.touchWasPlaying,
                let committed = committedPreparations[deck], committed.generation == state.generation,
                var entry = savedDeckRecall[deck], entry.trackID == committed.track.id
            else { continue }
            let saved = DeckRecall.State(track: committed.track, playback: state)
            guard saved.sourceFrame.isFinite, entry.state != saved else { continue }
            entry.state = saved
            savedDeckRecall[deck] = entry
            changed = true
        }
        if changed { scheduleDeckRecallWrite() }
    }

    func z1Feedback(_ snapshot: PlaybackSnapshot) -> [UInt8] {
        Z1OutputReport.bytes(
            snapshot: snapshot, mode: z1Mode, fxDecks: z1Mapper.fxDecks,
            enabledEffects: Set(
                DeckID.allCases.filter { effects[$0]?[selectedEffectSlots[$0, default: 0]]?.enabled == true }),
            sourceFrames: (
                playback.core.asset(generation: snapshot.a.generation)?.frames,
                playback.core.asset(generation: snapshot.b.generation)?.frames
            ), lighting: lightOptions(for: "Z1"))
    }
    public func pressPlay(deck: DeckID, vinylStop: Bool? = nil) {
        pressPlay(deck: deck, vinylStop: vinylStop, source: .touch)
    }

    func pressPlay(
        deck: DeckID, vinylStop: Bool? = nil, source: PlaybackInputSource, replayingLoadPlay: Bool = false
    ) {
        if deck == .b, !replayingLoadPlay {
            performanceHealth.recordMusicPlayPress(output: playback.automaticOutputDevice ?? playback.outputRoute.rawValue)
        }
        controllerPausedJogs[deck] = nil
        cancelCloudSyncForPlayback()
        if source == .controller, storeAccess.controllerLimitReached {
            status = "Free controller time is up. Use the on-screen controls or unlock Controller Support."
            return
        }
        if s2MK2Coasting.contains(deck) { finishControllerJogTouch(deck) }
        if preparingTrack.contains(deck) {
            guard let owner = nativeMusic.loadOwners[deck] ?? loadTokens[deck] else { return }
            if pendingLoadPlay[deck] == owner {
                if deck == .b { performanceHealth.cancelQueuedMusicPlay() }
                pendingLoadPlay[deck] = nil
                pendingControllerPlay.remove(deck)
            } else {
                pendingLoadPlay[deck] = owner
                beginProtectedPerformance(controllerInput: source == .controller)
                if source == .controller { pendingControllerPlay.insert(deck) }
                else { pendingControllerPlay.remove(deck) }
            }
            return
        }
        if let failure = trackLoadFailures[deck], playback.core.snapshot()?[deck].phase.active != true {
            status = failure
            return
        }
        if pendingDeckRecall[deck] != nil, loaded[deck] == nil { return }
        if finishHotcuePad(deck: deck, continuePlaying: true) {
            beginProtectedPerformance(controllerInput: source == .controller)
            return
        }
        do {
            if try playback.resumeOutputIfNeeded(deck: deck) {
                refreshPlayback()
                return
            }
            let vinylStop = vinylStop ?? UserDefaults.standard.bool(forKey: DeckToolSettings.vinylStop)
            let state = playback.core.snapshot()?[deck]
            let playIntent = state?.phase.active == true || state?.slicePlayPromoted == true || state?.slicePlayPreparing == true
            let wasActive = playIntent && state?.isWaveformAudition != true && !playback.isParkingStoppedTouch(deck, state: state)
            if wasActive && source == .controller {
                storeAccess.beginControllerUse()
            }
            if vinylStop && state?.braking == true {
                try playback.brake(.resume, deck: deck)
            } else if vinylStop && wasActive && state?.phase == .playing {
                try playback.brake(.begin, value: VinylBrakeSettings.duration(), deck: deck)
            } else {
                try playback.play(deck)
            }
            if !wasActive { beginProtectedPerformance(controllerInput: source == .controller) }
            if !wasActive { recoveryState.attempted[deck] = nil }
            previewing.remove(deck)
            refreshPlayback()
        } catch { status = error.localizedDescription }
    }
    public func endPerformance() {
        guard let snapshot = playback.core.snapshot(), DeckID.allCases.allSatisfy({
            !snapshot[$0].phase.active && !snapshot[$0].touchActive && !snapshot[$0].slicePlayPreparing
        }),
            playWhenReady.isEmpty, playback.core.playingPads == 0, !playback.core.loopRecorderState.isActive,
            !playback.isRecording,
            !playback.recordingFinishing
        else {
            status = "Stop all decks, sample pads and the loop recorder. Finish recording before ending the performance."
            return
        }
        savePerformanceHealth(force: true)
        storeAccess.endPerformance()
        recommendationOutputBoundary = snapshot.outputFrame
        resetRecommendationHistory(startedAt: nil)
        if usesIPadRecommendationHistory {
            iPadHistory.endPerformance()
            iPadRecommendationRevision &+= 1
        }
        playback.core.performanceWorkGate.setProtected(false)
        schedulePendingMusicLibraryRefresh()
        updateDeckAnalysisScheduling(wasPlaying: true)
        scheduleDeckRecall()
        updateArrangementScheduling(wasPlaying: true)
        startNativeMusicAnalysis()
        status = "Performance ended. Preparation can resume, and the time limits have reset."
        refreshPlayback()
    }
    public var canEndPerformance: Bool {
        storeAccess.hasPerformanceTiming
            && playWhenReady.isEmpty && playback.core.playingPads == 0 && !playback.core.loopRecorderState.isActive
            && playback.core.snapshot().map { snapshot in DeckID.allCases.allSatisfy({ !snapshot[$0].phase.active && !snapshot[$0].touchActive }) } == true
            && !playback.isRecording && !playback.recordingFinishing
    }

    private func beginProtectedPerformance(controllerInput: Bool = false) {
        storeAccess.beginPerformance(controllerInput: controllerInput)
        protectPerformanceWork()
    }

    private func protectPerformanceWork() {
        guard storeAccess.hasActivePerformance, !playback.core.performanceWorkGate.isProtected else { return }
        playback.core.performanceWorkGate.setProtected(true)
        if let recall = deckRecallAudio, pendingLoadPlay[recall.deck] == nil { recall.task.cancel() }
        cancelNativeMusicAnalysis()
        for task in deckAnalysisTasks.values { task.cancel() }
        for task in arrangementTasks.values { task.cancel() }
        if analysisProgress != nil {
            analysisProgress?.message = "Paused during performance. End the performance to resume preparation."
        }
        cancelCloudSyncForPlayback()
    }
    public func setMixer(_ parameter: MixerParameter, value: Double, deck: DeckID = .a) {
        if submitMixer(parameter, value: value, deck: deck) { refreshPlayback() }
    }
    func toggleHeadphoneCue(deck: DeckID) {
        if submitHeadphoneCueToggle(deck: deck) { refreshPlayback() }
    }
    private func submitHeadphoneCueToggle(deck: DeckID) -> Bool {
        do {
            try playback.toggleHeadphoneCue(deck: deck)
            return true
        } catch {
            status = error.localizedDescription
            return false
        }
    }
    @discardableResult func submitMixer(_ parameter: MixerParameter, value: Double, deck: DeckID) -> Bool {
        do {
            try playback.setMixer(parameter, value: value, deck: deck)
            mixerFaderInputs.accept(parameter, value: value, deck: deck)
            if parameter == .filterY { rememberFilterResonance(value, deck: deck) }
            return true
        } catch {
            status = error.localizedDescription
            return false
        }
    }
    @discardableResult func submitEQ(_ eq: MixerEQUpdate, deck: DeckID) -> Bool {
        guard !eq.isEmpty else { return false }
        do {
            try playback.setEQ(eq, deck: deck)
            if let low = eq.low { mixerFaderInputs.accept(.low, value: low, deck: deck) }
            if let mid = eq.mid { mixerFaderInputs.accept(.mid, value: mid, deck: deck) }
            if let high = eq.high { mixerFaderInputs.accept(.high, value: high, deck: deck) }
            return true
        } catch {
            status = error.localizedDescription
            return false
        }
    }
    func rememberFilterResonance(_ value: Double, deck: DeckID) {
        if deck == .a {
            mixerPreferences.filterResonanceA = value
        } else if deck == .b {
            mixerPreferences.filterResonanceB = value
        }
    }
    public func resetEQ(deck: DeckID) {
        if submitEQ(.init(low: 1, mid: 1, high: 1), deck: deck) { refreshPlayback() }
    }
    public func setMasterBPM(_ value: Double) {
        do {
            try playback.setMasterBPM(value)
            refreshPlayback()
            refreshSuggestions()
        } catch { status = error.localizedDescription }
    }
    private func syncPreference(_ deck: DeckID) -> Bool {
        switch deck {
        case .a: mixerPreferences.syncA ?? true
        case .b: mixerPreferences.syncB ?? true
        case .c: mixerPreferences.syncC ?? true
        case .d: mixerPreferences.syncD ?? true
        }
    }
    public func toggleSync(deck: DeckID) {
        guard let snapshot = playbackSnapshot else { return }
        let state = snapshot[deck]
        if state.phase == .playing, state.timing != nil, !state.synced || snapshot.syncButtonNeedsAlignment(deck) {
            if !state.synced, !state.touchActive, !state.braking, state.performanceRate == 1,
                snapshot.deckIDs.contains(where: { peer in
                    peer != deck && snapshot[peer].phase == .playing && snapshot[peer].synced && snapshot[peer].timing != nil
                })
            {
                setSync(true, deck: deck)
                return
            }
            do {
                try playback.restoreSync(deck: deck, bar: true)
                rememberSync(true, deck: deck)
                refreshPlayback()
            } catch { status = error.localizedDescription }
        } else {
            setSync(!state.synced, deck: deck)
        }
    }
    public func setSync(_ enabled: Bool, deck: DeckID) {
        guard playbackSnapshot != nil else { return }
        do {
            try playback.setSync(enabled, deck: deck)
            rememberSync(enabled, deck: deck)
            refreshPlayback()
        } catch { status = error.localizedDescription }
    }
    private func rememberSync(_ enabled: Bool, deck: DeckID) {
        controllerPausedJogs[deck] = nil
        switch deck {
        case .a: mixerPreferences.syncA = enabled
        case .b: mixerPreferences.syncB = enabled
        case .c: mixerPreferences.syncC = enabled
        case .d: mixerPreferences.syncD = enabled
        }
        persistMixerPreferences()
    }
    var mainCompressorEnabled: Bool {
        get { mixerPreferences.mainCompressor ?? true }
        set {
            guard newValue != mainCompressorEnabled else { return }
            mixerPreferences.mainCompressor = newValue
            playback.setMainCompressorEnabled(newValue)
            persistMixerPreferences()
        }
    }
    var beatLockEnabled: Bool {
        get { mixerPreferences.beatLock ?? true }
        set {
            guard newValue != beatLockEnabled else { return }
            mixerPreferences.beatLock = newValue
            playback.setBeatLockEnabled(newValue)
            persistMixerPreferences()
        }
    }
    var primaryKeylockEnabled: Bool {
        get { mixerPreferences.primaryKeylock ?? true }
        set {
            guard newValue != primaryKeylockEnabled else { return }
            mixerPreferences.primaryKeylock = newValue
            playback.setPrimaryKeylockDefault(newValue)
            persistMixerPreferences()
        }
    }
    var sharpCrossfaderEnabled: Bool {
        get { mixerPreferences.sharpCrossfader ?? false }
        set {
            guard newValue != sharpCrossfaderEnabled else { return }
            mixerPreferences.sharpCrossfader = newValue
            playback.core.setSharpCrossfaderEnabled(newValue)
            persistMixerPreferences()
        }
    }
    public func toggleKeylock(deck: DeckID) {
        guard playbackSnapshot?[deck].phase != .empty else { return }
        do {
            try playback.toggleKeylock(deck: deck)
            refreshPlayback()
        } catch { status = error.localizedDescription }
    }
    public func stopAudio() {
        superSlicerRows.removeAll()
        pendingLoadPlay.removeAll()
        pendingControllerPlay.removeAll()
        cancelPendingNativeMusicLoads()
        persistMixerPreferences()
        refreshPlayback()
        let wasDeviceOutput = playback.outputActive && !playback.offline
        playback.stopAudio()
        refreshPlayback()
        if wasDeviceOutput, let snapshot = playbackSnapshot {
            let url = store.root.appendingPathComponent("last-playback-stop.json")
            Task.detached(priority: .utility) {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                try? encoder.encode(snapshot).write(to: url, options: .atomic)
            }
        }
    }
    public func correctTempo(deck: DeckID, factor: Double) {
        guard var grid = grid(deck) else { return }
        let preparation = gridPreparation(deck)
        let adaptive = preparation?.adaptiveMap != nil && preparation?.gridMode != .fixed
        if !adaptive, factor == 0.5 || factor == 2 {
            if let scaled = grid.scaledBeatFixTempo(by: Float(factor)) {
                saveGrid(scaled, deck: deck, edit: .beatFixTempo)
            }
            return
        }
        do {
            try grid.setBPM(grid.bpm * factor)
            saveGrid(grid, deck: deck, edit: .tempoFit)
        } catch { status = error.localizedDescription }
    }
    func canApplyBeatFixTaps(deck: DeckID) -> Bool {
        canEditGrid(deck) && timing(deck)?.adaptive == nil && beatFixTaps.canApply
    }

    func clearBeatFixTaps(deck: DeckID) {
        guard canEditGrid(deck) else { return }
        beatFixTaps.clear()
    }

    func applyBeatFixTaps(deck: DeckID) {
        guard canApplyBeatFixTaps(deck: deck), let saved = grid(deck),
            let state = playback.core.snapshot()?[deck], state.phase != .queued,
            state.generation == loadPreparations[deck]?.generation, !preparingPlayback.contains(deck)
        else { return }
        let guide = MagneticGridGuide.taps(beatFixTaps.marks)
        let fallback = PreparedMagneticGridEvents.fitWithoutEvents(guide: guide, preview: saved, saved: saved) ?? saved
        if startPreparedMagneticGridFit(
            deck: deck, guide: guide, preview: fallback, saved: saved, edit: .beatFixTempo, lookupCachedEvents: true
        ) { return }
        if fallback != saved { saveGrid(fallback, deck: deck, edit: .beatFixTempo) }
    }

    public func tapTempo(deck: DeckID) {
        guard canEditGrid(deck), let saved = grid(deck) else { return }
        guard let map = timing(deck)?.adaptive else {
            guard let state = playback.core.snapshot()?[deck], state.generation == loadPreparations[deck]?.generation,
                state.phase != .empty, !preparingPlayback.contains(deck)
            else { return }
            beatFixTaps.tap(sourceSeconds: state.sourceFrame / saved.sampleRate)
            return
        }
        do {
            var tap = adaptiveTapTempos[deck] ?? TapTempo()
            let bpm = try tap.tap(atMonotonicSeconds: ProcessInfo.processInfo.systemUptime)
            adaptiveTapTempos[deck] = tap
            guard let bpm else { return }
            var changed = saved
            try changed.setBPM(saved.bpm * bpm / map.bpm(atFrame: viewport[deck] ?? 0))
            saveGrid(changed, deck: deck, edit: .tempoFit)
        } catch { status = error.localizedDescription }
    }
    public func selectDownbeat(deck: DeckID, beat: Int) {
        guard var changed = grid(deck) else { return }
        if var preparation = gridPreparation(deck), let map = preparation.adaptiveMap, preparation.gridMode != .fixed {
            guard !preparation.gridLocked, (0..<4).contains(beat) else { return }
            preparation.adaptiveMap = BeatGridMap(
                anchors: map.anchors, sampleRate: map.sampleRate, downbeatOffset: beat)
            preparation.gridIsManual = true
            preparation.gridWasEditedByUser = true
            saveAdaptivePreparation(preparation, deck: deck)
            return
        }
        do {
            try changed.selectDownbeat(beat)
            saveGrid(changed, deck: deck, edit: .phase)
        } catch { status = error.localizedDescription }
    }
}

extension ReplicaModel {
    public func timing(_ deck: DeckID) -> BeatTiming? {
        grid(deck).map { BeatTiming(fixed: $0, adaptive: playbackSnapshot?[deck].adaptiveMap) }
    }
    func gridInspectionTiming(_ deck: DeckID) -> BeatTiming? {
        guard let fixed = gridGestureDraft[deck] ?? grid(deck) else { return nil }
        let active = waveformPlayback(deck)?.adaptiveMap
        guard editing.contains(deck), let draft = gridGestureDraft[deck], let active,
            let track = track(deck), let basis = gridPreparation(deck)?.grid
        else {
            gridInspectionMaps[deck] = nil
            return BeatTiming(fixed: fixed, adaptive: active)
        }
        let frames = track.analysis.frameCount
        if let cached = gridInspectionMaps[deck], cached.draft == draft,
            cached.basis == basis, cached.active == active, cached.frames == frames
        {
            return BeatTiming(fixed: fixed, adaptive: cached.shifted ?? active)
        }
        let shifted = try? active.transforming(
            tempoFactor: draft.bpm / basis.bpm, frameOffset: draft.anchorFrame - basis.anchorFrame,
            frameCount: frames)
        gridInspectionMaps[deck] = (draft, basis, active, frames, shifted)
        return BeatTiming(fixed: fixed, adaptive: shifted ?? active)
    }
    func gridInspectionBPM(_ deck: DeckID) -> Double? {
        guard let timing = gridInspectionTiming(deck) else { return nil }
        return timing.adaptive?.bpm(atFrame: viewport[deck] ?? 0) ?? timing.fixed.bpm
    }
    public func candidateConfidence(_ deck: DeckID) -> Double? {
        guard let id = loaded[deck] else { return nil }
        return storedLibrary.track(id: id)?.analysis.adaptiveConfidence
    }
    func hasPendingPreparation(trackID: String) -> Bool { pendingPreparations[trackID] != nil }

    public func gridPreparation(_ deck: DeckID) -> Preparation? {
        guard let track = track(deck) else { return nil }
        return pendingPreparations[track.id]?.value ?? track.preparation
    }
    enum QuickFlexGridState: Equatable {
        case unavailable, review, fixedReady, active, protected
    }

    func quickFlexGridState(_ deck: DeckID) -> QuickFlexGridState {
        guard let track = track(deck), let preparation = gridPreparation(deck),
              preparation.adaptiveMap != nil || track.analysis.adaptiveCandidate != nil
                || storedLibrary.track(id: track.id)?.analysis.adaptiveCandidate != nil
        else { return .unavailable }
        guard !preparation.gridLocked, !gridLocked.contains(deck), !applyingGrids.contains(deck),
              !preparingPlayback.contains(deck), let state = playbackSnapshot?[deck],
              state.phase != .queued, !state.loopEnabled, !state.touchActive, !state.jumpPending
        else { return .protected }
        if preparation.adaptiveMap == nil { return .review }
        return preparation.gridMode == .fixed ? .fixedReady : .active
    }

    func toggleQuickFlexGrid(_ deck: DeckID, acceptReview: Bool = false) {
        switch quickFlexGridState(deck) {
        case .fixedReady: selectGridMode(.adaptive, deck: deck, liveBarTransition: true)
        case .active: selectGridMode(.fixed, deck: deck, liveBarTransition: true)
        case .review where acceptReview: selectGridMode(.adaptive, deck: deck, liveBarTransition: true)
        case .review: status = "Review this Flex Grid before using it."
        case .protected: status = "Finish the loop or gesture and unlock the grid before switching."
        case .unavailable: status = "No Flex Grid is available for this track."
        }
    }

    public func selectGridMode(_ mode: GridMode, deck: DeckID, liveBarTransition: Bool = false) {
        guard let track = track(deck), var preparation = gridPreparation(deck), !preparation.gridLocked else { return }
        if mode == .automatic || (mode == .adaptive && preparation.adaptiveMap == nil) {
            guard
                let candidate = storedLibrary.track(id: track.id)?.analysis.adaptiveCandidate
                    ?? track.analysis.adaptiveCandidate
            else {
                status = "No adaptive candidate is available."
                return
            }
            do { try preparation.acceptAdaptive(candidate, frameCount: track.analysis.frameCount) } catch {
                status = error.localizedDescription
                return
            }
        }
        preparation.gridMode = mode
        saveAdaptivePreparation(preparation, deck: deck, liveBarTransition: liveBarTransition)
    }
    public func correctLocalAnchor(deck: DeckID) {
        guard let track = track(deck), var preparation = gridPreparation(deck), let map = preparation.adaptiveMap else {
            return
        }
        let frame = boundedFrame(viewport[deck] ?? 0, deck: deck)
        let beat = map.beat(atFrame: frame).rounded()
        do {
            try preparation.correctAnchor(beat: beat, frame: frame, frameCount: track.analysis.frameCount)
            saveAdaptivePreparation(preparation, deck: deck)
        } catch { status = error.localizedDescription }
    }
    public func setGridLocked(_ locked: Bool, deck: DeckID) {
        guard var preparation = gridPreparation(deck) else { return }
        preparation.gridLocked = locked
        saveAdaptivePreparation(preparation, deck: deck, publish: false)
    }
    func toggleS4GridLock(deck: DeckID) {
        guard !applyingGrids.contains(deck), !preparingPlayback.contains(deck),
            let track = track(deck), var preparation = gridPreparation(deck),
            let state = playback.core.snapshot()?[deck], state.grid != nil,
            playback.generations[deck] == state.generation
        else { return }
        preparation.gridLocked.toggle()
        for destination in DeckID.allCases where loaded[destination] == track.id {
            if preparation.gridLocked { gridLocked.insert(destination) } else { gridLocked.remove(destination) }
            loadPreparations[destination]?.track.preparation.gridLocked = preparation.gridLocked
            committedPreparations[destination]?.track.preparation.gridLocked = preparation.gridLocked
        }
        persistGridPreparation(preparation, trackID: track.id)
    }
    public func undoGridCorrection(deck: DeckID) {
        guard let track = track(deck), gridPreparation(deck)?.gridLocked != true,
            let previous = adaptiveUndo[track.id]?.last, var restored = gridPreparation(deck)
        else { return }
        restored.grid = previous.grid
        restored.gridIsManual = previous.gridIsManual
        restored.adaptiveMap = previous.adaptiveMap
        restored.gridMode = previous.gridMode
        saveAdaptivePreparation(restored, deck: deck, remember: false)
    }
    private func saveAdaptivePreparation(
        _ preparation: Preparation, deck: DeckID, publish: Bool = true, remember: Bool = true, liveBarTransition: Bool = false
    ) {
        guard !applyingGrids.contains(deck), let track = track(deck), let previousPreparation = gridPreparation(deck),
            let generation = playbackSnapshot?[deck].generation
        else { return }
        if publish {
            guard !preparingPlayback.contains(deck), let state = playbackSnapshot?[deck],
                !state.phase.active || (liveBarTransition && state.phase == .playing),
                !state.loopEnabled, !state.touchActive, !state.jumpPending
            else {
                status = "Pause the deck and finish loops or gestures before applying a grid."
                return
            }
        }
        for destination in DeckID.allCases where loaded[destination] == track.id {
            cancelPendingMagneticGridFit(deck: destination)
        }
        applyingGrids.insert(deck)
        let previous = preparationWrites
        preparationWrites = Task {
            await previous?.value
            defer { applyingGrids.remove(deck) }
            do {
                guard loaded[deck] == track.id, playbackSnapshot?[deck].generation == generation else {
                    throw TransportError.stale
                }
                if publish {
                    try await playback.updateAdaptiveMap(
                        preparation.gridMode == .fixed ? nil : preparation.adaptiveMap, deck: deck, liveBarTransition: liveBarTransition)
                }
                guard loaded[deck] == track.id, playback.generations[deck] == generation else {
                    throw TransportError.stale
                }
                if loadPreparations[deck]?.track.id == track.id {
                    loadPreparations[deck]?.track.preparation = preparation
                }
                if committedPreparations[deck]?.track.id == track.id {
                    committedPreparations[deck]?.track.preparation = preparation
                }
                if preparation.gridLocked { gridLocked.insert(deck) } else { gridLocked.remove(deck) }
                if publish {
                    if remember {
                        adaptiveUndo[track.id, default: []].append(previousPreparation)
                    } else {
                        adaptiveUndo[track.id]?.removeLast()
                    }
                    if adaptiveUndo[track.id, default: []].count > 16 { adaptiveUndo[track.id]?.removeFirst() }
                }
                let token = UUID()
                pendingPreparations[track.id] = (token, preparation)
                adoptLibrary(try await service.updatePreparation(trackID: track.id, preparation: preparation))
                if pendingPreparations[track.id]?.token == token { pendingPreparations[track.id] = nil }
                refreshPlayback()
            } catch {
                status = error.localizedDescription
                refreshPlayback()
            }
        }
    }
}
