import Darwin
import Foundation

public struct WorkspaceStore: Sendable {
    public let root: URL
    public init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
    }
    public var mediaDirectory: URL { root.appendingPathComponent("Media", isDirectory: true) }
    public var libraryURL: URL { root.appendingPathComponent("library.json") }

    fileprivate func libraryFileNumber() throws -> UInt64? {
        let path = libraryURL.path
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else { return nil }
        return attributes[.systemFileNumber] as? UInt64
    }

    private struct PendingHistory: Codable {
        let baseRevision: Int
        var events: [PerformanceEvent]
        // Keep each compact track encoded so appending an event does not decode all previous registrations.
        var registrations: [Int: Data]?
        var count: Int { events.count + (registrations?.count ?? 0) }

        func restore(into snapshot: inout LibrarySnapshot) throws {
            guard baseRevision >= 0, baseRevision <= snapshot.revision else { return }
            let saved = snapshot.revision - baseRevision
            guard saved < count else { return }
            let updates = registrations ?? [:]
            let savedTracks = updates.keys.filter { $0 <= snapshot.revision }.count
            guard savedTracks <= saved, saved - savedTracks <= events.count,
                count <= Int.max - baseRevision,
                updates.keys.allSatisfy({ $0 > baseRevision && $0 <= baseRevision + count })
            else { throw CoreError.invalidWorkspace("The pending load revisions are invalid.") }
            var remaining = events.dropFirst(saved - savedTracks)
            var positions = [String: Int]()
            if updates.count > savedTracks {
                for (index, track) in snapshot.tracks.enumerated() { positions[track.id] = index }
            }
            for _ in saved..<count {
                snapshot.revision += 1
                if let data = updates[snapshot.revision] {
                    let track = try JSONDecoder().decode(Track.self, from: data)
                    if let index = positions[track.id] {
                        snapshot.tracks[index] = track
                    } else {
                        positions[track.id] = snapshot.tracks.count
                        snapshot.tracks.append(track)
                    }
                } else if let event = remaining.popFirst() {
                    snapshot.events.append(event)
                    if let calibration = snapshot.calibration {
                        try snapshot.adaptiveMemory.consume(event, calibration: calibration)
                    }
                }
            }
        }
    }

    private var historyURL: URL { root.appendingPathComponent(".pending-history-v1.json") }

    fileprivate func playbackHistoryData() throws -> Data? {
        guard FileManager.default.fileExists(atPath: historyURL.path) else { return nil }
        return try Data(contentsOf: historyURL)
    }

    fileprivate func preparePlaybackChanges(
        _ history: Data?, after base: Int, registrations: [Track], event: PerformanceEvent?
    ) throws -> Data {
        var pending = try history.map { try JSONDecoder().decode(PendingHistory.self, from: $0) }
            ?? PendingHistory(baseRevision: base, events: [])
        if pending.baseRevision != base - pending.count {
            pending = PendingHistory(baseRevision: base, events: [])
        }
        if !registrations.isEmpty {
            if pending.registrations == nil { pending.registrations = [:] }
            for (offset, track) in registrations.enumerated() {
                pending.registrations?[base + offset + 1] = try JSONEncoder().encode(track)
            }
        }
        if let event { pending.events.append(event) }
        return try JSONEncoder().encode(pending)
    }

    fileprivate func commitPlaybackChanges(_ data: Data) throws {
        try data.write(to: historyURL, options: .atomic)
    }

    public func load(includeWaveforms: Bool = true) throws -> LibrarySnapshot {
        guard FileManager.default.fileExists(atPath: libraryURL.path) else { return .init() }
        var snapshot: LibrarySnapshot
        do { snapshot = try JSONDecoder().decode(LibrarySnapshot.self, from: Data(contentsOf: libraryURL)) } catch {
            throw CoreError.invalidWorkspace(error.localizedDescription)
        }
        if let data = try playbackHistoryData() {
            try JSONDecoder().decode(PendingHistory.self, from: data).restore(into: &snapshot)
        }
        for index in snapshot.tracks.indices {
            let track = snapshot.tracks[index]
            if let map = track.preparation.adaptiveMap,
                map.sampleRate != track.analysis.sampleRate
                    || (try? map.validate(frameCount: track.analysis.frameCount)) == nil
            {
                snapshot.tracks[index].preparation.adaptiveMap = nil
            }
        }
        if !includeWaveforms { return try metadataSnapshot(snapshot) }
        try Self.validate(snapshot)
        var hydrated = snapshot
        for index in hydrated.tracks.indices { hydrated.tracks[index] = try hydrate(hydrated.tracks[index]) }
        return hydrated.preparingTrackLookup()
    }
    @discardableResult public func save(_ snapshot: LibrarySnapshot) throws -> LibrarySnapshot {
        try save(snapshot, checkWorkAllowed: {})
    }

    fileprivate func save(_ snapshot: LibrarySnapshot, checkWorkAllowed: () throws -> Void) throws -> LibrarySnapshot {
        let span = AnalysisMeasurement.begin("persistence")
        defer { span?.finish() }
        let prepared = try prepareSave(snapshot, checkWorkAllowed: checkWorkAllowed)
        return try commit(prepared, checkWorkAllowed: checkWorkAllowed)
    }

    struct PreparedSave: Sendable {
        enum Payload: Sendable {
            case encoded(Data)
            case staged(StagedFile)
        }

        let originalSchema: Int
        let compact: LibrarySnapshot
        let payload: Payload
    }

    /**
     * Owns the staged file until the library commits it or discards the save.
     */
    final class StagedFile: Sendable {
        let url: URL
        let byteCount: Int

        init(url: URL, byteCount: Int) {
            self.url = url
            self.byteCount = byteCount
        }

        func install(at destination: URL) throws {
            let failure = url.withUnsafeFileSystemRepresentation { source in
                destination.withUnsafeFileSystemRepresentation { target in
                    guard let source, let target else { return EINVAL }
                    return rename(source, target) == 0 ? 0 : errno
                }
            }
            if failure != 0 {
                throw CocoaError(.fileWriteUnknown, userInfo: [
                    NSFilePathErrorKey: destination.path,
                    NSUnderlyingErrorKey: POSIXError(POSIXErrorCode(rawValue: failure) ?? .EIO),
                ])
            }
        }

        deinit { try? FileManager.default.removeItem(at: url) }
    }

    fileprivate func prepareSave(
        _ snapshot: LibrarySnapshot, sharedAnalysis: Bool = false, stageWrite: Bool = false,
        checkWorkAllowed: () throws -> Void
    ) throws -> PreparedSave {
        var compact = try metadataSnapshot(snapshot, checkWorkAllowed: checkWorkAllowed)
        try checkWorkAllowed()
        compact.schemaVersion = 2
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try sharedAnalysis
            ? compact.encodeForSharedAnalysis(using: encoder, check: checkWorkAllowed)
            : encoder.encode(compact)
        let payload: PreparedSave.Payload = if stageWrite {
            .staged(try stageFile(data, replacing: libraryURL, checkWorkAllowed: checkWorkAllowed))
        } else { .encoded(data) }
        return PreparedSave(originalSchema: snapshot.schemaVersion, compact: compact, payload: payload)
    }

    fileprivate func stageFile(
        _ data: Data, replacing destination: URL, checkWorkAllowed: () throws -> Void
    ) throws -> StagedFile {
        try checkWorkAllowed()
        let staged = StagedFile(
            url: root.appendingPathComponent(".library-save-" + UUID().uuidString + ".partial"),
            byteCount: data.count)
        let files = FileManager.default
        let original = try? files.attributesOfItem(atPath: destination.path)
        #if os(iOS)
            let preserved: [FileAttributeKey] = [.posixPermissions, .protectionKey]
        #else
            let preserved: [FileAttributeKey] = [.posixPermissions]
        #endif
        var attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o600]
        for key in preserved {
            if let value = original?[key] { attributes[key] = value }
        }
        guard files.createFile(atPath: staged.url.path, contents: nil, attributes: attributes) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let file = try FileHandle(forWritingTo: staged.url)
        defer { try? file.close() }
        let blockSize = 1_048_576
        for start in stride(from: data.startIndex, to: data.endIndex, by: blockSize) {
            try checkWorkAllowed()
            let end = start + min(blockSize, data.endIndex - start)
            try file.write(contentsOf: data[start..<end])
        }
        try checkWorkAllowed()
        try file.synchronize()
        return staged
    }

    fileprivate func commit(_ prepared: PreparedSave, checkWorkAllowed: () throws -> Void) throws -> LibrarySnapshot {
        try checkWorkAllowed()
        let backup = root.appendingPathComponent("library.before-waveform-storage.json")
        if prepared.originalSchema == 1, FileManager.default.fileExists(atPath: libraryURL.path),
            !FileManager.default.fileExists(atPath: backup.path)
        {
            try FileManager.default.copyItem(at: libraryURL, to: backup)
        }
        try checkWorkAllowed()
        let byteCount: Int
        switch prepared.payload {
        case .encoded(let data):
            try data.write(to: libraryURL, options: .atomic)
            byteCount = data.count
        case .staged(let file):
            try file.install(at: libraryURL)
            byteCount = file.byteCount
        }
        try? FileManager.default.removeItem(at: historyURL)
        AnalysisMeasurement.current?.count("libraryBytesWritten", Int64(byteCount))
        return prepared.compact
    }
    func metadataSnapshot(
        _ snapshot: LibrarySnapshot, checkWorkAllowed: () throws -> Void = {}
    ) throws -> LibrarySnapshot {
        try Self.validate(snapshot, checkWorkAllowed: checkWorkAllowed)
        return try WaveformStorage.metadata(snapshot, directory: waveformDirectory).preparingTrackLookup()
    }
    static func validate(_ snapshot: LibrarySnapshot, checkWorkAllowed: () throws -> Void = {}) throws {
        if let calibration = snapshot.calibration { try calibration.validate() }
        guard
            snapshot.adaptiveMemory.calibrationID == nil
                || snapshot.adaptiveMemory.calibrationID == snapshot.calibration?.id
        else { throw CoreError.invalidWorkspace("Adaptive state and calibration must be retained together.") }
        guard (1...2).contains(snapshot.schemaVersion), snapshot.revision >= 0,
            Set(snapshot.tracks.map(\.id)).count == snapshot.tracks.count,
            Set(snapshot.events.map(\.id)).count == snapshot.events.count
        else {
            throw CoreError.invalidWorkspace("Unsupported schema or duplicate identities. Original file was retained.")
        }
        var librarySourceIDs: Set<String> = []
        for track in snapshot.tracks {
            try checkWorkAllowed()
            try track.keyGovernance?.validate(trackID: track.id)
            for source in track.musicLibrarySources ?? [] {
                guard !source.persistentID.isEmpty, librarySourceIDs.insert(source.id).inserted else {
                    throw CoreError.invalidWorkspace("Invalid or duplicate music-library identity.")
                }
            }
            let a = track.analysis
            try a.deepBeatAnalysis?.validate(matching: a)
            try a.acceptedDeepBeatAnalysis?.validate(matching: a)
            try a.acceptedLearnedKey?.validate()
            if let reference = track.traktorPreparation {
                guard reference.normalized.collectionSHA256 == reference.collection.sourceSHA256,
                    reference.normalized.entryIndex == reference.record.entryIndex,
                    UInt64(reference.matchedSource.persistentID) == reference.record.persistentID
                else { throw CoreError.invalidWorkspace("Invalid original preparation provenance.") }
                _ = try TraktorPreparationMergePlan(
                    reference: reference.normalized, track: track, existingCues: [:],
                    history: .init(protectedEmptySlots: []))
            }
            if a.musicalAnalysisDeferred == true {
                guard a.bpm == nil, a.key == nil, a.detectedDownbeatOffset == nil, a.musicalEnergy == nil,
                    a.cachedEnergyLevel == nil
                else {
                    throw CoreError.invalidWorkspace(
                        "Imported preparation cannot be labelled as detected musical analysis.")
                }
            }
            if let energy = a.musicalEnergy {
                guard (0...10).contains(energy.level), energy.onsetsPerSecond.isFinite, energy.onsetsPerSecond >= 0,
                    energy.rhythmicity.isFinite, (0...1).contains(energy.rhythmicity), energy.spectralActivity.isFinite,
                    (0...1).contains(energy.spectralActivity), energy.brightness.isFinite,
                    (0...1).contains(energy.brightness), energy.crestFactorDB.isFinite, energy.crestFactorDB >= 0,
                    a.cachedEnergyLevel == nil || a.cachedEnergyLevel == energy.level
                else { throw CoreError.invalidWorkspace("Invalid musical energy analysis.") }
            }
            if let artwork = track.artworkFilename {
                guard artwork == (artwork as NSString).lastPathComponent, !artwork.isEmpty, artwork != ".",
                    artwork != ".."
                else { throw CoreError.invalidWorkspace("Invalid artwork path.") }
            }
            guard a.waveformDecodedFrames.map({ $0 > 0 && $0 <= a.frameCount }) ?? true else {
                throw CoreError.invalidWorkspace("Invalid decoded waveform coverage.")
            }
            guard a.contentSHA256.count == 64, a.contentSHA256.allSatisfy({ $0.isHexDigit }),
                track.nativePlaybackIdentity.map({ $0.count == 64 && $0.allSatisfy({ $0.isHexDigit }) }) ?? true,
                track.id == a.contentSHA256 || track.nativePlaybackIdentity != nil, track.id.count == 64,
                track.id.allSatisfy({ $0.isHexDigit }), a.sampleRate.isFinite, a.sampleRate > 0, a.frameCount > 0,
                a.waveformFramesPerBin > 0, track.mediaFilename == (track.mediaFilename as NSString).lastPathComponent,
                track.mediaFilename != ".", track.mediaFilename != "..", !track.mediaFilename.isEmpty,
                !track.mediaFilename.contains("/"), a.bpm.map({ $0.isFinite && $0 > 0 }) ?? true,
                a.beatAnchorFrame.map(\.isFinite) ?? true, a.timbre.allSatisfy(\.isFinite),
                a.chroma.allSatisfy(\.isFinite), WaveformStorage.validReference(a),
                a.cachedEnergyLevel.map({ (0...10).contains($0) }) ?? true,
                a.detectedDownbeatOffset.map({ (0..<4).contains($0) && a.bpm != nil && a.beatAnchorFrame != nil })
                    ?? true,
                a.downbeatConfidence.map({ $0.isFinite && (0...1).contains($0) && a.detectedDownbeatOffset != nil })
                    ?? true, a.tuningCents.map({ $0.isFinite && (-50...50).contains($0) }) ?? true,
                a.keyStability.map({ $0.isFinite && (0...1).contains($0) }) ?? true,
                a.gridResidualMilliseconds.map({ $0.isFinite && $0 >= 0 }) ?? true,
                a.waveform.allSatisfy({ $0.minimum.isFinite && $0.maximum.isFinite && $0.rms.isFinite })
            else { throw CoreError.invalidWorkspace("Invalid track or media path. Original file was retained.") }
            if let grid = track.grid {
                _ = try BeatGrid(
                    bpm: grid.bpm, anchorFrame: grid.anchorFrame, sampleRate: grid.sampleRate,
                    downbeatOffset: grid.downbeatOffset)
                guard grid.sampleRate == a.sampleRate else { throw CoreError.invalidGrid }
            }
        }
    }
}

private final class LibraryExecutor: SerialExecutor {
    static let shared = LibraryExecutor()
    private let queue = DispatchQueue(label: "org.generikdj.library-storage", qos: .background)
    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        let executor = asUnownedSerialExecutor()
        // Give a user selection time to register while keeping storage below interactive UI work.
        let qos: DispatchQoS = job.priority.rawValue >= TaskPriority.userInitiated.rawValue ? .utility : .background
        queue.async(qos: qos, flags: .enforceQoS) { job.runSynchronously(on: executor) }
    }
}

public actor LibraryService {
    public nonisolated var unownedExecutor: UnownedSerialExecutor { LibraryExecutor.shared.asUnownedSerialExecutor() }
    private static let importWorker = AnalysisWorker()
    private static let sharedSaveWorker = AnalysisWorker(label: "org.generikdj.shared-analysis-save", qos: .background)
    private static let nativeQuickWorker = AnalysisWorker(label: "org.generikdj.native-quick-preparation")
    private static let historyEncoding = DispatchQueue(label: "org.generikdj.playback-history", qos: .background)
    private static let trackJournalLimit = 1024 * 1024
    private let store: WorkspaceStore
    private var library: LibrarySnapshot {
        didSet { stagedRegistrations.removeAll() }
    }
    private var stagedRegistrations: [(index: Int, track: Track)] = []
    private var preparationSave: Task<LibrarySnapshot, Error>?
    private var traktorCatalog: TraktorPreparationCatalog?
    private var traktorDiscoveryAttempted = false
    private let discoverSyncedTraktor: Bool
    private let automaticTraktorSources: [URL]
    public private(set) var traktorReferenceWarning: String?

    public func importTraktorCollection(url: URL) async throws -> TraktorCollectionReferenceSummary {
        let catalog = try await TraktorPreparationStorage.importCollection(at: url, store: store)
        traktorCatalog = catalog
        traktorDiscoveryAttempted = true
        traktorReferenceWarning = nil
        return catalog.summary
    }

    public func refreshTraktorReferences(
        force: Bool = false, checkWorkAllowed: @escaping @Sendable () throws -> Void = {}
    ) async throws -> TraktorCollectionReferenceSummary? {
        try checkWorkAllowed()
        if traktorDiscoveryAttempted && !force { return traktorCatalog?.summary }
        do {
            let catalog = try await TraktorPreparationStorage.discover(
                store: store, includeSyncedFolder: discoverSyncedTraktor, automaticSources: automaticTraktorSources,
                checkWorkAllowed: checkWorkAllowed)
            traktorCatalog = catalog
            traktorDiscoveryAttempted = true
            traktorReferenceWarning = nil
            return catalog?.summary
        } catch {
            traktorReferenceWarning = error.localizedDescription
            throw error
        }
    }
    public func activeCollectionDigest() -> String? { traktorCatalog?.summary.sourceSHA256 }

    public func refreshLinkedTraktorCollection(
        url: URL, checkWorkAllowed: @escaping @Sendable () throws -> Void
    ) async throws -> TraktorCollectionReferenceSummary? {
        let previousDigest = activeCollectionDigest()
        guard let catalog = try await TraktorPreparationStorage.refreshLinkedCollection(
            at: url, store: store, previousDigest: previousDigest, checkWorkAllowed: checkWorkAllowed)
        else { return nil }
        traktorCatalog = catalog
        traktorDiscoveryAttempted = true
        traktorReferenceWarning = nil
        return catalog.summary
    }
    /// Collection tempo and key for every Music library item the active collection identifies.
    /// The browser shows these straight away; preparation itself still binds at load.
    public func collectionHints(for catalog: MusicLibraryCatalog) -> [String: BrowserPreparationHint] {
        guard let collection = traktorCatalog else { return [:] }
        var hints: [String: BrowserPreparationHint] = [:]
        for item in catalog.items {
            guard let record = collection.match(item.source), record.bpm != nil || record.key != nil else { continue }
            hints[item.id] = .init(
                bpm: record.bpm, key: record.key,
                isMix: NativeAnalysisPlan.isMix(duration: record.durationSeconds ?? item.duration))
        }
        return hints
    }
    /// Stage validated references. Existing musical preparation changes only at an intentional load.
    /// Progress reports (matched tracks done, matched total). Batches are saved as they finish, so an
    /// interrupted pass resumes from saved state; tracks already holding the same reference are skipped.
    public func reuseTraktorPreparationForExistingTracks(
        preservePreparationFor protectedTracks: Set<String> = [], batchSize: Int = 250,
        progress: (@Sendable (Int, Int) -> Void)? = nil, checkWorkAllowed: @escaping @Sendable () throws -> Void = {}
    ) async throws -> LibrarySnapshot {
        guard let catalog = traktorCatalog else { return library }
        let digest = catalog.summary.sourceSHA256
        func checkCollection() throws {
            guard activeCollectionDigest() == digest else { throw CoreError.staleContext }
        }
        let limit = max(1, batchSize)
        refresh: while true {
            try checkCollection()
            let original = library
            let (updates, warning) = try await Self.importWorker.run { check in
                func checkPreparation() throws {
                    try check()
                    try checkWorkAllowed()
                }
                var pending: [(Int, MusicLibrarySource, TraktorPreparationRecord)] = []
                for (index, track) in original.tracks.enumerated() {
                    try checkPreparation()
                    let matches = (track.musicLibrarySources ?? []).compactMap { source in
                        catalog.match(source).map { (source, $0) }
                    }
                    if let (source, record) = matches.first, Set(matches.map { $0.1.entryIndex }).count == 1 {
                        pending.append((index, source, record))
                    }
                }
                progress?(0, pending.count)
                var updates: [(index: Int, track: Track)] = []
                var warning: String?
                for (done, (index, source, record)) in pending.enumerated() {
                    try checkPreparation()
                    var track = original.tracks[index]
                    do {
                        let reference = try catalog.bind(record, source: source, analysis: track.analysis)
                        if track.traktorPreparation != reference {
                            track.traktorPreparation = reference
                            updates.append((index, track))
                        }
                    } catch { warning = error.localizedDescription }
                    progress?(done + 1, pending.count)
                }
                return (updates, warning)
            }
            try Task.checkCancellation()
            try checkWorkAllowed()
            try checkCollection()
            if let warning { traktorReferenceWarning = warning }
            if updates.isEmpty { return library }
            var revision = original.revision
            for start in stride(from: 0, to: updates.count, by: limit) {
                guard library.revision == revision else { continue refresh }
                let batch = Array(updates[start..<(start + min(limit, updates.count - start))])
                var changed = library
                for (index, track) in batch { changed.replaceTrack(at: index, with: track) }
                changed.revision += 1
                guard let saved = try await commitPreparedChanges(
                    changed, trackUpdates: batch, workGate: nil, checkWorkAllowed: checkWorkAllowed,
                    checkContext: checkCollection)
                else { continue refresh }
                revision = saved.revision
            }
            return library
        }
    }

    public init(
        store: WorkspaceStore, initial: LibrarySnapshot? = nil, discoverSyncedTraktor: Bool = false,
        automaticTraktorSources: [URL] = []
    ) throws {
        let snapshot = try initial.map { try store.metadataSnapshot($0) } ?? store.load(includeWaveforms: false)
        self.init(
            store: store, loadedSnapshot: snapshot, discoverSyncedTraktor: discoverSyncedTraktor,
            automaticTraktorSources: automaticTraktorSources)
    }

    public static func open(
        store: WorkspaceStore, discoverSyncedTraktor: Bool, automaticTraktorSources: [URL]
    ) throws -> (snapshot: LibrarySnapshot, service: LibraryService) {
        let snapshot = try store.load(includeWaveforms: false)
        return (
            snapshot,
            LibraryService(
                store: store, loadedSnapshot: snapshot, discoverSyncedTraktor: discoverSyncedTraktor,
                automaticTraktorSources: automaticTraktorSources)
        )
    }

    private init(
        store: WorkspaceStore, loadedSnapshot: LibrarySnapshot, discoverSyncedTraktor: Bool,
        automaticTraktorSources: [URL]
    ) {
        self.discoverSyncedTraktor = discoverSyncedTraktor
        self.automaticTraktorSources = automaticTraktorSources
        self.store = store
        library = loadedSnapshot
    }

    public func snapshot() -> LibrarySnapshot { library }

    package func registerNativeSelection(
        analysis: AudioAnalysis, metadata: MusicLibraryImportMetadata, audioFingerprint: String
    ) throws -> (snapshot: LibrarySnapshot, stages: [NativeLoadStage]) {
        // A newer selection can cancel this request while it waits for the library.
        try Task.checkCancellation()
        let start = NativeLoadStage("registrationStarted")
        let snapshot = try registerNativePlayback(
            analysis: analysis, metadata: metadata, audioFingerprint: audioFingerprint, saveWithLoadHistory: true)
        return (snapshot, [start, NativeLoadStage("registrationFinished")])
    }

    public func registerNativePlayback(
        analysis: AudioAnalysis, metadata: MusicLibraryImportMetadata, audioFingerprint: String? = nil,
        saveWithLoadHistory: Bool = false
    ) throws
        -> LibrarySnapshot
    {
        if let index = library.trackIndex(for: metadata.source) {
            var current = library.tracks[index]
            // Older imports can retain a managed flag after their audio copy is removed.
            let missingCopy =
                current.nativeLibraryOnly != true
                && !FileManager.default.isReadableFile(
                    atPath: store.mediaDirectory.appendingPathComponent(current.mediaFilename).path)
            if missingCopy { current.nativeLibraryOnly = true }
            guard current.analysis.sampleRate == analysis.sampleRate else {
                throw CoreError.invalidAudio("The Music sample rate changed. Saved preparation is retained.")
            }
            let fingerprint = audioFingerprint ?? current.nativeAudioFingerprint
            let audioChanged = current.nativeAudioFingerprint != nil && current.nativeAudioFingerprint != fingerprint
            let revisionChanged = current.nativePlaybackIdentity != analysis.contentSHA256
            if !missingCopy, !revisionChanged, current.nativeAudioFingerprint == fingerprint { return library }
            let refresh = current.nativePlaybackIdentity != nil && (revisionChanged || audioChanged)
            current.nativePlaybackIdentity = analysis.contentSHA256
            current.nativeAudioFingerprint = fingerprint
            let durationChanged =
                abs(Double(current.analysis.frameCount) - Double(analysis.frameCount))
                > analysis.sampleRate / 4
            if audioChanged || durationChanged {
                current.nativeSourceNeedsAnalysis = true
            }
            if refresh {
                let revision = fingerprint.map { analysis.contentSHA256 + "-" + $0 } ?? analysis.contentSHA256
                current.analysis = current.analysis.replacingWaveform(
                    analysis.waveform, configurationID: "native-refresh-1-" + revision,
                    frameCount: current.analysis.frameCount,
                    decodedFrames: min(
                        current.analysis.frameCount, analysis.waveformDecodedFrames ?? analysis.frameCount))
            }
            var changed = library
            changed.replaceTrack(at: index, with: current)
            changed.revision += 1
            return try acceptRegistration(changed, index: index, saveWithLoadHistory: saveWithLoadHistory)
        }
        var track = try Track(
            title: metadata.title, artist: metadata.artist, genre: metadata.genre,
            mediaFilename: analysis.contentSHA256 + ".native", analysis: analysis)
        track.dateAdded = metadata.dateAdded
        track.album = metadata.album
        track.nativeLibraryOnly = true
        track.nativePlaybackIdentity = track.id
        track.nativeAudioFingerprint = audioFingerprint
        track.musicLibrarySources = [metadata.source]
        var changed = library
        // The source lookup above already excluded an existing owner.
        let position: Int
        if let index = library.trackIndex(id: track.id) {
            position = index
            track.dateAdded = changed.tracks[index].dateAdded ?? metadata.dateAdded
            track.preparation = changed.tracks[index].preparation
            changed.tracks[index] = track
        } else {
            position = changed.tracks.count
            changed.tracks.append(track)
        }
        changed.revision += 1
        return try acceptRegistration(changed, index: position, saveWithLoadHistory: saveWithLoadHistory)
    }

    private func acceptRegistration(_ changed: LibrarySnapshot, index: Int, saveWithLoadHistory: Bool) throws -> LibrarySnapshot {
        if saveWithLoadHistory {
            let staged = stagedRegistrations + [(index, changed.tracks[index])]
            library = changed.preparingTrackLookup()
            stagedRegistrations = staged
        } else {
            library = try store.save(changed)
        }
        return library
    }

    /// Publishes the completed waveform if its Music source and preview still match.
    package func updateNativeWaveform(_ analysis: AudioAnalysis, matching selected: Track) async throws -> LibrarySnapshot? {
        try await updateNativeWaveform(analysis, matching: selected, prepare: { save in try await save() })
    }

    enum PreparedTrackSave: Sendable {
        case full(WorkspaceStore.PreparedSave)
        case journal(LibrarySnapshot, Data)
    }

    typealias TrackSavePreparation = @Sendable (
        @escaping @Sendable () async throws -> PreparedTrackSave
    ) async throws -> PreparedTrackSave

    func updateNativeWaveform(
        _ analysis: AudioAnalysis, matching selected: Track, prepare: TrackSavePreparation
    ) async throws -> LibrarySnapshot? {
        try await savePreparedTrack(trackID: selected.id, prepare: prepare) { current in
            let preview = current.analysis
            let binFrames = Int64(preview.waveformFramesPerBin)
            guard current.hasSameNativePlayback(as: selected),
                preview.configurationID == selected.analysis.configurationID, preview.waveformDecodedFrames != nil,
                AnalysisAudioIdentity(preview) == AnalysisAudioIdentity(analysis),
                analysis.waveformFramesPerBin == preview.waveformFramesPerBin,
                analysis.configurationID == preview.configurationID + "-waveform", analysis.waveformDecodedFrames == nil,
                preview.frameCount > 0, binFrames > 0, analysis.waveform.count == 1 + (preview.frameCount - 1) / binFrames
            else { return nil }
            var completed = current
            completed.analysis = preview.replacingWaveform(
                analysis.waveform, configurationID: analysis.configurationID, frameCount: preview.frameCount, decodedFrames: nil)
            return completed
        }
    }

    /// Commit a complete, source-verified waveform without replacing musical preparation.
    package func persistRecoveredWaveform(_ rebuilt: AudioAnalysis, matching selected: Track) async throws -> LibrarySnapshot? {
        try await persistRecoveredWaveform(rebuilt, matching: selected, prepare: { save in try await save() })
    }

    func persistRecoveredWaveform(
        _ rebuilt: AudioAnalysis, matching selected: Track, prepare: TrackSavePreparation
    ) async throws -> LibrarySnapshot? {
        try await savePreparedTrack(trackID: selected.id, prepare: prepare) { current in
            let expected = current.analysis
            let bin = Int64(expected.waveformFramesPerBin)
            guard AnalysisAudioIdentity(expected) == AnalysisAudioIdentity(selected.analysis),
                AnalysisAudioIdentity(expected) == AnalysisAudioIdentity(rebuilt),
                current.nativePlaybackIdentity == selected.nativePlaybackIdentity,
                current.nativeAudioFingerprint == selected.nativeAudioFingerprint,
                expected.configurationID == selected.analysis.configurationID,
                expected.configurationID == rebuilt.configurationID,
                expected.implementation == rebuilt.implementation,
                expected.waveformFramesPerBin == rebuilt.waveformFramesPerBin,
                expected.waveformDecodedFrames == nil, rebuilt.waveformDecodedFrames == nil,
                expected.frameCount > 0, bin > 0,
                rebuilt.waveform.count == 1 + (expected.frameCount - 1) / bin
            else { return nil }
            var completed = current
            completed.analysis = expected.replacingWaveform(rebuilt.waveform)
            // Force an atomic overwrite when the old immutable cache is damaged.
            completed.analysis.waveformReference = nil
            return completed
        }
    }

    private func savePreparedTrack(
        trackID: String, workGate: PerformanceWorkGate? = nil, prepare: TrackSavePreparation,
        replacing: (Track) throws -> Track?
    ) async throws -> LibrarySnapshot? {
        while true {
            try Task.checkCancellation()
            if workGate?.isProtected == true { throw CancellationError() }
            guard let index = library.trackIndex(id: trackID), let completed = try replacing(library.tracks[index]) else {
                return nil
            }
            var changed = library
            changed.replaceTrack(at: index, with: completed)
            changed.revision += 1
            if let saved = try await commitPreparedChanges(changed, trackUpdates: [(index, completed)],
                                                           workGate: workGate, prepare: prepare) {
                return saved
            }
        }
    }

    private func commitPreparedChanges(
        _ changed: LibrarySnapshot, trackUpdates: [(index: Int, track: Track)], workGate: PerformanceWorkGate?,
        checkWorkAllowed: @escaping @Sendable () throws -> Void = {},
        checkContext: () throws -> Void = {},
        prepare: TrackSavePreparation = { try await $0() }
    ) async throws -> LibrarySnapshot? {
        let checkPlayback: @Sendable () throws -> Void = {
            if workGate?.isProtected == true { throw CancellationError() }
            try checkWorkAllowed()
        }
        func checkCommit() throws {
            try Task.checkCancellation()
            try checkPlayback()
        }

        try checkCommit()
        try checkContext()
        let revision = changed.revision - 1
        guard library.revision == revision else { return nil }
        let savedLibrary = try store.libraryFileNumber()
        let history = try store.playbackHistoryData()
        let base = revision - stagedRegistrations.count
        let staged = stagedRegistrations
        let useJournal = savedLibrary != nil && changed.schemaVersion == 2
            && (history?.count ?? 0) < Self.trackJournalLimit
        let span = AnalysisMeasurement.begin("persistence")
        defer { span?.finish() }
        let prepared = try await prepare { [store] in
            try await Self.sharedSaveWorker.run { check in
                func checkSave() throws {
                    try check()
                    try checkPlayback()
                }
                var snapshot = changed
                if useJournal, !trackUpdates.isEmpty {
                    let tracks = try self.compactPlaybackRegistrations(
                        in: &snapshot, registrations: staged + trackUpdates, checkWorkAllowed: checkSave)
                    try checkSave()
                    let data = try store.preparePlaybackChanges(history, after: base, registrations: tracks, event: nil)
                    if data.count <= Self.trackJournalLimit {
                        // Journal replay advances one revision for each track update.
                        snapshot.revision += trackUpdates.count - 1
                        return .journal(snapshot.preparingTrackLookup(), data)
                    }
                }
                return .full(try store.prepareSave(
                    snapshot, sharedAnalysis: true, stageWrite: true, checkWorkAllowed: checkSave))
            }
        }
        try checkCommit()
        try checkContext()
        guard library.revision == revision else { return nil }
        guard try store.libraryFileNumber() == savedLibrary, try store.playbackHistoryData() == history else {
            throw CoreError.staleContext
        }
        switch prepared {
        case .full(let save):
            library = try store.commit(save, checkWorkAllowed: checkCommit)
        case .journal(let snapshot, let data):
            try checkCommit()
            try store.commitPlaybackChanges(data)
            AnalysisMeasurement.current?.count("libraryBytesWritten", Int64(data.count))
            library = snapshot
        }
        return library
    }

    public func analyzeNativeMusic(
        url: URL, musicLibrary: MusicLibraryImportMetadata, preservePreparationFor protectedTracks: Set<String> = [],
        quickLoad: Bool = false, configuration: AnalysisConfiguration = .init()
    ) async throws -> LibrarySnapshot {
        try await importAudio(
            url: url, musicLibrary: musicLibrary, preservePreparationFor: protectedTracks, copyMedia: false,
            forceFullAnalysis: !quickLoad, quickLoad: quickLoad, configuration: configuration)
    }

    package func analyzeNativeMusicForPlayback(
        url: URL, musicLibrary: MusicLibraryImportMetadata, temporaryDirectory: URL?,
        preservePreparationFor protectedTracks: Set<String>, checkedExport: VerifiedMusicExport? = nil
    ) async throws -> (snapshot: LibrarySnapshot, verifiedExport: VerifiedMusicExport?) {
        let result = try await importAudioReportingReuse(
            url: url, musicLibrary: musicLibrary, preservePreparationFor: protectedTracks, copyMedia: false,
            forceFullAnalysis: false, quickLoad: true, configuration: .init(), temporaryDirectory: temporaryDirectory,
            checkedExport: checkedExport)
        return (result.snapshot, result.verifiedExport)
    }

    public func importAudio(
        url: URL, musicLibrary: MusicLibraryImportMetadata? = nil,
        preservePreparationFor protectedTracks: Set<String> = [], copyMedia: Bool = true,
        forceFullAnalysis: Bool = false, quickLoad: Bool = false, configuration: AnalysisConfiguration = .init()
    ) async throws -> LibrarySnapshot {
        try await importAudioReportingReuse(
            url: url, musicLibrary: musicLibrary, preservePreparationFor: protectedTracks,
            copyMedia: copyMedia, forceFullAnalysis: forceFullAnalysis, quickLoad: quickLoad,
            configuration: configuration
        ).snapshot
    }

    public func prepareNativeLibraryMatching(
        url: URL, musicLibrary: MusicLibraryImportMetadata, sourceChanged: Bool,
        configuration: AnalysisConfiguration = .init(), workGate: PerformanceWorkGate? = nil
    ) async throws -> (snapshot: LibrarySnapshot, reusedTraktor: Bool) {
        let result = try await importAudioReportingReuse(
            url: url, musicLibrary: musicLibrary, preservePreparationFor: [], copyMedia: false,
            forceFullAnalysis: sourceChanged, quickLoad: false, configuration: configuration, workGate: workGate)
        return (result.snapshot, result.reusedTraktor)
    }

    private func importAudioReportingReuse(
        url: URL, musicLibrary: MusicLibraryImportMetadata?, preservePreparationFor protectedTracks: Set<String>,
        copyMedia: Bool, forceFullAnalysis: Bool, quickLoad: Bool, configuration: AnalysisConfiguration,
        workGate: PerformanceWorkGate? = nil, temporaryDirectory: URL? = nil, checkedExport: VerifiedMusicExport? = nil
    ) async throws -> (snapshot: LibrarySnapshot, reusedTraktor: Bool, verifiedExport: VerifiedMusicExport?) {
        try Task.checkCancellation()
        if workGate?.isProtected == true { throw CancellationError() }
        let lookup = AnalysisMeasurement.begin("traktorReferenceLookup")
        if !quickLoad {
            do { _ = try await refreshTraktorReferences() } catch {
                traktorDiscoveryAttempted = true
                traktorReferenceWarning = error.localizedDescription
            }
        }
        let catalog = traktorCatalog
        let record = musicLibrary.flatMap { catalog?.match($0.source) }
        lookup?.finish()
        if record != nil { AnalysisMeasurement.current?.cacheHit("traktorReference") }
        let waveformWorker = quickLoad ? Self.nativeQuickWorker : AnalysisWorker.shared
        var analysis: AudioAnalysis
        let verifiedExport: VerifiedMusicExport?
        if quickLoad, let temporaryDirectory {
            let snapshot = library
            let waveformDirectory = store.waveformDirectory
            let (decoded, verification, waveformToRestore) = try await waveformWorker.run { check in
                var waveformToRestore: Track?
                let (decoded, verification) = try VerifiedMusicExport.analyse(
                    url: url, temporaryDirectory: temporaryDirectory, checkedExport: checkedExport,
                    savedWaveform: { hash in
                        guard let index = Self.exactExportTrackIndex(
                            in: snapshot, source: musicLibrary?.source, hash: hash)
                        else { return nil }
                        let track = snapshot.tracks[index]
                        guard track.analysis.waveformDecodedFrames == nil else { return nil }
                        do {
                            return try WaveformStorage.hydrate(track, directory: waveformDirectory, checkCancellation: check)
                                .analysis
                        } catch is CancellationError {
                            throw CancellationError()
                        } catch {
                            if track.analysis.waveformReference != nil, WaveformStorage.validReference(track.analysis) {
                                waveformToRestore = track
                            }
                            return nil
                        }
                    }, checkCancellation: check)
                return (decoded, verification, waveformToRestore)
            }
            analysis = decoded
            verifiedExport = verification
            if let verification, let waveformToRestore, let current = library.track(id: waveformToRestore.id),
                current.analysis.waveformReference == waveformToRestore.analysis.waveformReference,
                AnalysisAudioIdentity(current.analysis) == AnalysisAudioIdentity(decoded),
                current.analysis.waveformFramesPerBin == decoded.waveformFramesPerBin,
                current.analysis.waveformDecodedFrames == nil
            {
                // Keep the existing reference and preparation when the load has already rebuilt its bins.
                let restored = current.analysis.replacingWaveform(decoded.waveform)
                let span = AnalysisMeasurement.begin("restoreSavedExportWaveform")
                defer { span?.finish() }
                do {
                    try await store.repairSavedWaveformCache(restored) { try verification.checkUnchanged() }
                } catch is CancellationError {
                    throw CancellationError()
                } catch TransportError.nativeSourceChanged {
                    throw TransportError.nativeSourceChanged
                } catch {
                    AnalysisMeasurement.current?.count("savedExportWaveformRepairErrors", 1)
                }
            }
        } else {
            verifiedExport = nil
            analysis = quickLoad || (!forceFullAnalysis && record?.canReuseMusicalPreparation == true)
                ? try await waveformWorker.waveformOnly(url: url)
                : try await AnalysisWorker.shared.analyze(url: url, configuration: configuration)
        }
        var original: ImportedTraktorPreparation?
        if let catalog, let record, let musicLibrary {
            do {
                original = try AnalysisMeasurement.measure("traktorDurationValidation") {
                    try catalog.bind(record, source: musicLibrary.source, analysis: analysis)
                }
            } catch {
                traktorReferenceWarning = error.localizedDescription
                if analysis.musicalAnalysisDeferred == true && !quickLoad {
                    analysis = try await AnalysisWorker.shared.analyze(url: url, configuration: configuration)
                }
            }
        }
        try Task.checkCancellation()
        let reusedTraktor =
            analysis.musicalAnalysisDeferred == true && original?.normalized.grid != nil
            && original?.normalized.key != nil
        let loadingNativePlayback = quickLoad && !copyMedia && musicLibrary != nil
        while true {
            try Task.checkCancellation()
            try verifiedExport?.checkUnchanged()
            if let snapshot = try await commitImportedAudio(
                url: url, analysis: analysis, original: original, musicLibrary: musicLibrary,
                protectedTracks: protectedTracks, copyMedia: copyMedia,
                loadingNativePlayback: loadingNativePlayback, hasVerifiedExport: verifiedExport != nil,
                workGate: workGate)
            {
                return (snapshot, reusedTraktor, verifiedExport)
            }
            guard loadingNativePlayback else { throw CancellationError() }
        }
    }

    private func commitImportedAudio(
        url: URL, analysis: AudioAnalysis, original: ImportedTraktorPreparation?,
        musicLibrary: MusicLibraryImportMetadata?, protectedTracks: Set<String>, copyMedia: Bool,
        loadingNativePlayback: Bool, hasVerifiedExport: Bool, workGate: PerformanceWorkGate?
    ) async throws -> LibrarySnapshot? {
        let source = musicLibrary?.source
        let exactExport = hasVerifiedExport
            ? Self.exactExportTrackIndex(in: library, source: source, hash: analysis.contentSHA256,
                                         identity: AnalysisAudioIdentity(analysis)) : nil
        if let index = exactExport ?? Self.importedTrackIndex(in: library, source: source, hash: analysis.contentSHA256) {
            if copyMedia, library.tracks[index].nativeLibraryOnly == true {
                let filename = library.tracks[index].mediaFilename
                let existingID = library.tracks[index].id
                try await Self.copyVerifiedAudio(
                    url: url, destination: store.mediaDirectory.appendingPathComponent(filename),
                    sourceIdentity: analysis.contentSHA256)
                try Task.checkCancellation()
                guard let current = library.tracks.firstIndex(where: { $0.id == existingID }) else {
                    throw CoreError.staleContext
                }
                return try await commitExisting(
                    analysis: analysis, original: original, metadata: musicLibrary, index: current,
                    preservePreparation: protectedTracks.contains(analysis.contentSHA256),
                    managedMediaFilename: filename, loadingNativePlayback: loadingNativePlayback, workGate: workGate)
            }
            return try await commitExisting(
                analysis: analysis, original: original, metadata: musicLibrary, index: index,
                preservePreparation: protectedTracks.contains(analysis.contentSHA256),
                loadingNativePlayback: loadingNativePlayback, workGate: workGate)
        }
        let metadata = (try? await EmbeddedMetadata.read(url: url)) ?? EmbeddedMetadata()
        try Task.checkCancellation()
        let ext = url.pathExtension.lowercased().filter { $0.isLetter || $0.isNumber }
        let suffix = url.lastPathComponent.lowercased().hasSuffix(".stem.mp4") ? ".stem.mp4" : ext.isEmpty ? "" : "." + ext
        let filename = analysis.contentSHA256 + suffix
        let destination = store.mediaDirectory.appendingPathComponent(filename)
        let sourceIdentity = analysis.contentSHA256
        if copyMedia {
            try await Self.copyVerifiedAudio(url: url, destination: destination, sourceIdentity: sourceIdentity)
        }
        try Task.checkCancellation()
        if let index = Self.importedTrackIndex(in: library, source: nil, hash: analysis.contentSHA256) {
            return try await commitExisting(
                analysis: analysis, original: original, metadata: musicLibrary, index: index,
                preservePreparation: protectedTracks.contains(analysis.contentSHA256),
                managedMediaFilename: copyMedia ? filename : nil, loadingNativePlayback: loadingNativePlayback,
                workGate: workGate)
        }
        var changed = library
        var track = try Track(
            title: musicLibrary.flatMap { $0.title.isEmpty ? nil : $0.title } ?? metadata.title
                ?? url.deletingPathExtension().lastPathComponent,
            artist: musicLibrary.flatMap { $0.artist.isEmpty ? nil : $0.artist } ?? metadata.artist ?? "",
            genre: musicLibrary?.genre ?? metadata.genre, mediaFilename: filename, analysis: analysis)
        track.dateAdded = musicLibrary?.dateAdded ?? Date()
        track.nativeLibraryOnly = copyMedia ? nil : true
        track.album = musicLibrary.flatMap { $0.album.isEmpty ? nil : $0.album } ?? metadata.album
        if let artwork = musicLibrary?.artwork ?? metadata.artwork {
            let name = analysis.contentSHA256 + ".artwork"
            try artwork.write(to: store.mediaDirectory.appendingPathComponent(name), options: .atomic)
            track.artworkFilename = name
        }
        if let original { apply(original, to: &track, preservePreparation: false) }
        let previousOwner = musicLibrary.flatMap { library.trackIndex(for: $0.source) }
        var updates: [(index: Int, track: Track)] = []
        if let musicLibrary {
            track.musicLibrarySources = [musicLibrary.source]
            if let previousOwner {
                changed.tracks[previousOwner].musicLibrarySources?.removeAll { $0 == musicLibrary.source }
                updates.append((previousOwner, changed.tracks[previousOwner]))
            }
        }
        let index = changed.tracks.count
        changed.tracks.append(track)
        changed.revision += 1
        updates.append((index, track))
        return try await saveAnalysisChanges(
            changed, trackUpdates: updates, loadingNativePlayback: loadingNativePlayback, workGate: workGate)
    }

    /// Links a verified Music export to its recording before relying on the previous source owner.
    private nonisolated static func exactExportTrackIndex(
        in snapshot: LibrarySnapshot, source: MusicLibrarySource?, hash: String, identity: AnalysisAudioIdentity? = nil
    ) -> Int? {
        func matches(_ track: Track) -> Bool {
            guard track.analysis.contentSHA256 == hash, track.nativeSourceNeedsAnalysis != true else { return false }
            return identity.map { AnalysisAudioIdentity(track.analysis) == $0 } ?? true
        }

        if let source, let owner = snapshot.trackIndex(for: source), matches(snapshot.tracks[owner]) {
            return owner
        }
        return snapshot.tracks.firstIndex(where: matches)
    }

    private nonisolated static func importedTrackIndex(
        in snapshot: LibrarySnapshot, source: MusicLibrarySource?, hash: String
    ) -> Int? {
        source.flatMap { source in
            snapshot.tracks.firstIndex {
                $0.nativePlaybackIdentity != nil && $0.musicLibrarySources?.contains(source) == true
            }
        } ?? snapshot.tracks.firstIndex {
            $0.id == hash || ($0.nativePlaybackIdentity != nil && $0.analysis.contentSHA256 == hash)
        }
    }

    private func apply(_ original: ImportedTraktorPreparation, to track: inout Track, preservePreparation: Bool) {
        track.traktorPreparation = original
        guard !preservePreparation else { return }
        if let grid = track.automaticBarGrid {
            track.preparation.grid = grid
            track.preparation.gridIsManual = false
        } else if !track.preparation.gridIsManual && track.preparation.gridWasEditedByUser != true
            && !track.preparation.gridLocked, let grid = original.normalized.grid
        {
            track.preparation.grid = grid
            track.preparation.gridIsManual = true
        }
        track.preparation.importKey(original.normalized.key, authority: .traktor)
    }

    private static func copyVerifiedAudio(url: URL, destination: URL, sourceIdentity: String) async throws {
        try await importWorker.run { check in
            try check()
            if !FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.copyItem(at: url, to: destination)
            }
            guard try AudioAnalyzer.sha256(url: destination, checkCancellation: check) == sourceIdentity else {
                throw CoreError.invalidAudio(
                    "The imported copy does not match the analysed audio. No library entry was added.")
            }
        }
    }
    private func commitExisting(
        analysis: AudioAnalysis, original: ImportedTraktorPreparation?, metadata: MusicLibraryImportMetadata?,
        index: Int, preservePreparation: Bool, managedMediaFilename: String? = nil,
        loadingNativePlayback: Bool, workGate: PerformanceWorkGate?
    ) async throws -> LibrarySnapshot? {
        var changed = library
        var track = changed.tracks[index]
        if let managedMediaFilename {
            guard track.mediaFilename == managedMediaFilename else { throw CoreError.staleContext }
            track.nativeLibraryOnly = nil
        }
        let wouldDiscardAnalysis =
            analysis.musicalAnalysisDeferred == true && track.analysis.musicalAnalysisDeferred != true
        if !preservePreparation, !wouldDiscardAnalysis,
            track.analysis.configurationID != analysis.configurationID || track.nativeSourceNeedsAnalysis == true
        {
            guard track.analysis.sampleRate == analysis.sampleRate,
                track.analysis.frameCount == analysis.frameCount || track.nativePlaybackIdentity != nil
            else { throw CoreError.invalidAudio("Updated analysis does not match the prepared source.") }
            try applyAnalysis(analysis, to: &track)
            if analysis.musicalAnalysisDeferred != true { track.nativeSourceNeedsAnalysis = nil }
        }
        if let original { track.traktorPreparation = original }
        let sourceOwner = metadata.flatMap { library.trackIndex(for: $0.source) }
        let previousOwner = sourceOwner == index ? nil : sourceOwner
        if let metadata {
            if let previousOwner {
                changed.tracks[previousOwner].musicLibrarySources?.removeAll { $0 == metadata.source }
            }
            var sources = track.musicLibrarySources ?? []
            if !sources.contains(metadata.source) { sources.append(metadata.source) }
            track.musicLibrarySources = sources
            if !metadata.album.isEmpty { track.album = metadata.album }
        }
        if track == library.tracks[index] && previousOwner == nil { return library }
        changed.replaceTrack(at: index, with: track)
        changed.revision += 1
        var updates: [(index: Int, track: Track)] = []
        if let previousOwner { updates.append((previousOwner, changed.tracks[previousOwner])) }
        updates.append((index, track))
        return try await saveAnalysisChanges(
            changed, trackUpdates: updates, loadingNativePlayback: loadingNativePlayback, workGate: workGate)
    }

    public func reanalyze(
        trackID: String, configuration: AnalysisConfiguration = .init(), workGate: PerformanceWorkGate? = nil
    ) async throws -> LibrarySnapshot {
        try Task.checkCancellation()
        if workGate?.isProtected == true { throw CancellationError() }
        guard let source = library.tracks.first(where: { $0.id == trackID }) else { throw CoreError.staleContext }
        let analysis = try await AnalysisWorker.shared.analyze(
            url: store.mediaDirectory.appendingPathComponent(source.mediaFilename), configuration: configuration)
        try Task.checkCancellation()
        guard analysis.contentSHA256 == source.analysis.contentSHA256,
            let index = library.tracks.firstIndex(where: { $0.id == trackID })
        else { throw CoreError.staleContext }
        return try await replaceAnalysis(analysis, at: index, workGate: workGate)
    }

    private func replaceAnalysis(
        _ analysis: AudioAnalysis, at index: Int, workGate: PerformanceWorkGate?
    ) async throws -> LibrarySnapshot {
        let previous = library.tracks[index].analysis
        guard previous.contentSHA256 == analysis.contentSHA256, previous.sampleRate == analysis.sampleRate,
            previous.frameCount == analysis.frameCount
        else {
            throw CoreError.invalidAudio(
                "Updated analysis does not match the prepared source. Existing preparation was retained.")
        }
        var changed = library
        var track = changed.tracks[index]
        try applyAnalysis(analysis, to: &track)
        changed.replaceTrack(at: index, with: track)
        changed.revision += 1
        guard let saved = try await saveAnalysisChanges(changed, trackUpdates: [(index, track)], workGate: workGate)
        else { throw CancellationError() }
        return saved
    }

    private func saveAnalysisChanges(
        _ changed: LibrarySnapshot, trackUpdates: [(index: Int, track: Track)],
        loadingNativePlayback: Bool = false, workGate: PerformanceWorkGate?
    ) async throws -> LibrarySnapshot? {
        if workGate == nil && !loadingNativePlayback {
            library = try store.save(changed)
            return library
        }
        return try await commitPreparedChanges(changed, trackUpdates: trackUpdates, workGate: workGate)
    }

    private func applyAnalysis(_ incoming: AudioAnalysis, to track: inout Track) throws {
        let previous = track.analysis
        let analysis = incoming.retainingDeepEvidence(from: previous)
        track.analysis = analysis
        track.recordKeyAnalysisChange(from: previous)
        if let grid = track.automaticBarGrid {
            track.preparation.grid = grid
            track.preparation.gridIsManual = false
        } else if !track.preparation.gridIsManual && track.preparation.gridWasEditedByUser != true
            && !track.preparation.gridLocked && track.preparation.adaptiveMap == nil
        {
            if let bpm = analysis.bpm {
                track.preparation.grid = try BeatGrid(
                    bpm: bpm, anchorFrame: analysis.beatAnchorFrame ?? 0, sampleRate: analysis.sampleRate,
                    downbeatOffset: analysis.detectedDownbeatOffset ?? 0)
            } else if previous.contentSHA256 != analysis.contentSHA256 || previous.frameCount != analysis.frameCount {
                track.preparation.grid = nil
            }
        }
    }

    public func adoptDeepAnalysis(
        _ result: DeepBeatAnalysis, trackID: String, protectedTracks: Set<String> = []
    ) async throws -> LibrarySnapshot {
        try await adoptDeepAnalyses([trackID: result], protectedTracks: protectedTracks)
    }

    package func adoptDeepAnalysis(
        _ result: DeepBeatAnalysis, trackID: String, protectedTracks: Set<String> = [], workGate: PerformanceWorkGate
    ) async throws -> LibrarySnapshot {
        try await adoptDeepAnalysis(
            result, trackID: trackID, protectedTracks: protectedTracks, workGate: workGate, prepare: { save in try await save() })
    }

    func adoptDeepAnalysis(
        _ result: DeepBeatAnalysis, trackID: String, protectedTracks: Set<String> = [], workGate: PerformanceWorkGate,
        prepare: TrackSavePreparation
    ) async throws -> LibrarySnapshot {
        try await savePreparedTrack(trackID: trackID, workGate: workGate, prepare: prepare) { current in
            guard !protectedTracks.contains(current.id) else { return nil }
            let updated = try current.adoptingDeepAnalysis(result)
            return updated == current ? nil : updated
        } ?? library
    }

    public func adoptDeepAnalyses(
        _ results: [String: DeepBeatAnalysis], protectedTracks: Set<String> = [], onlyMissing: Bool = false,
        workGate: PerformanceWorkGate? = nil
    ) async throws -> LibrarySnapshot {
        try await saveDeepAnalyses(results, protectedTracks: protectedTracks, workGate: workGate,
                                  eligible: onlyMissing ? { $0 == nil } : nil)
    }

    package func adoptSharedDeepAnalyses(
        _ results: [String: DeepBeatAnalysis], protectedTracks: Set<String>, workGate: PerformanceWorkGate
    ) async throws -> LibrarySnapshot {
        try await saveDeepAnalyses(results, protectedTracks: protectedTracks, workGate: workGate) {
            DeepAnalysisProfile.current.needsAnalysis(after: $0)
        }
    }

    private func saveDeepAnalyses(
        _ results: [String: DeepBeatAnalysis], protectedTracks: Set<String>, workGate: PerformanceWorkGate?,
        eligible: ((DeepBeatAnalysis?) -> Bool)?
    ) async throws -> LibrarySnapshot {
        func checkIdle() throws {
            try Task.checkCancellation()
            if workGate?.isProtected == true { throw CancellationError() }
        }
        try checkIdle()
        var changed = library
        var trackUpdates: [(index: Int, track: Track)] = []
        for index in changed.tracks.indices {
            try Task.checkCancellation()
            let original = changed.tracks[index]
            guard !protectedTracks.contains(original.id), let result = results[original.id] else { continue }
            if let eligible {
                guard eligible(original.analysis.deepBeatAnalysis), CloudPreparationArchive.hasAudioIdentity(original),
                    result.audio == AnalysisAudioIdentity(original.analysis)
                else { continue }
            }
            let track = try original.adoptingDeepAnalysis(result)
            if track != original {
                changed.replaceTrack(at: index, with: track)
                trackUpdates.append((index, track))
            }
        }
        guard !trackUpdates.isEmpty else { return library }
        changed.revision += 1
        guard let workGate else {
            library = try store.save(changed, checkWorkAllowed: checkIdle)
            return library
        }
        guard let saved = try await commitPreparedChanges(changed, trackUpdates: trackUpdates, workGate: workGate)
        else {
            throw CancellationError()
        }
        return saved
    }

    public func applySharedGrid(
        _ grid: SharedGrid, trackID: String, expected: Preparation, workGate: PerformanceWorkGate
    ) async throws -> LibrarySnapshot {
        try Task.checkCancellation()
        guard !workGate.isProtected else { throw SharedGridError.busy }
        do {
            return try await savePreparation(
                trackID: trackID, workGate: workGate, missingTrack: SharedGridError.protectedGrid
            ) { track in
                guard track.preparation == expected else { throw SharedGridError.protectedGrid }
                return try grid.applying(to: track)
            }
        } catch is CancellationError where workGate.isProtected && !Task.isCancelled {
            throw SharedGridError.busy
        }
    }

    package func applyReviewedExternalPreparation(
        _ proposal: ExternalLibrarySyncProposal, using adapter: ExternalLibraryLocalPreparationSync,
        protectedTracks: Set<String> = [], checkWorkAllowed: @escaping @Sendable () throws -> Void = {}
    ) async throws -> LibrarySnapshot {
        func checkCommit() throws {
            try Task.checkCancellation()
            try checkWorkAllowed()
        }
        while true {
            try checkCommit()
            let current = library
            let fileNumber = try store.libraryFileNumber()
            let history = try store.playbackHistoryData()
            let changed = try await Self.sharedSaveWorker.run { cancelled in
                try adapter.stage(proposal, library: current, protectedTracks: protectedTracks, checkWorkAllowed: {
                    try cancelled()
                    try checkWorkAllowed()
                })
            }
            try checkCommit()
            guard current.revision == library.revision else { continue }
            guard let changed else { return library }
            guard try store.libraryFileNumber() == fileNumber, try store.playbackHistoryData() == history else {
                throw CoreError.staleContext
            }
            if let saved = try await commitPreparedChanges(
                changed, trackUpdates: [], workGate: nil, checkWorkAllowed: checkWorkAllowed)
            {
                return saved
            }
        }
    }

    public func updatePreparation(trackID: String, preparation: Preparation) async throws -> LibrarySnapshot {
        try await savePreparation(trackID: trackID) { _ in preparation }
    }

    func savePreparation(
        trackID: String, workGate: PerformanceWorkGate? = nil, missingTrack: any Error = CoreError.staleContext,
        prepare: @escaping TrackSavePreparation = { try await $0() },
        applying: @escaping @Sendable (Track) throws -> Preparation
    ) async throws -> LibrarySnapshot {
        let previous = preparationSave
        let task = Task {
            _ = await previous?.result
            guard
                let saved = try await savePreparedTrack(
                    trackID: trackID, workGate: workGate, prepare: prepare, replacing: { current in
                        var track = current
                        track.applyPreparationRecordingKeyChange(try applying(current))
                        return track
                    })
            else { throw missingTrack }
            return saved
        }
        preparationSave = task
        defer { if preparationSave == task { preparationSave = nil } }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    package func applyMixHint(
        _ hint: NativeAnalysisHint, for source: MusicLibrarySource, matching selected: Track
    ) async throws -> LibrarySnapshot? {
        try await applyMixHint(hint, for: source, matching: selected, prepareHistory: Self.encodePlaybackHistory)
    }

    func applyMixHint(
        _ hint: NativeAnalysisHint, for source: MusicLibrarySource, matching selected: Track,
        prepareHistory: @Sendable (@escaping @Sendable () throws -> Data) async throws -> Data
    ) async throws -> LibrarySnapshot? {
        while true {
            try Task.checkCancellation()
            guard let index = library.trackIndex(for: source) else { return nil }
            var track = library.tracks[index]
            guard track.id == selected.id, track.analysis.contentSHA256 == selected.analysis.contentSHA256,
                track.nativePlaybackIdentity == selected.nativePlaybackIdentity,
                track.nativeAudioFingerprint == selected.nativeAudioFingerprint,
                track.nativeSourceNeedsAnalysis != true, track.grid == nil, !track.preparation.gridIsManual,
                !track.preparation.gridLocked, track.preparation.gridWasEditedByUser != true,
                let bpm = hint.bpm, let anchor = hint.beatAnchorSeconds,
                let grid = try? BeatGrid(
                    bpm: bpm, anchorFrame: anchor * track.analysis.sampleRate, sampleRate: track.analysis.sampleRate,
                    downbeatOffset: hint.downbeatOffset ?? 0)
            else { return nil }
            var preparation = track.preparation
            preparation.grid = grid
            preparation.importKey(hint.key, authority: .independent)
            track.applyPreparationRecordingKeyChange(preparation)
            var changed = library
            changed.replaceTrack(at: index, with: track)
            changed.revision += 1
            if let saved = try await persistMixHint(
                changed, registrations: stagedRegistrations + [(index, track)], prepareHistory: prepareHistory)
            {
                return saved
            }
        }
    }

    public func previewKeyImport(data: Data) throws -> KeyImportPlan {
        guard data.count <= 2 * 1024 * 1024 else {
            throw CoreError.invalidAudio("The key import exceeds the 2 MB limit.")
        }
        let manifest = try JSONDecoder().decode(KeyImportManifest.self, from: data)
        return try KeyImportPlan(manifest: manifest, library: library)
    }

    public func applyKeyImport(
        _ plan: KeyImportPlan, preservePreparationFor protectedTracks: Set<String> = [],
        checkWorkAllowed: @escaping @Sendable () throws -> Void = {}
    ) async throws -> LibrarySnapshot {
        try await applyKeyImport(plan, preservePreparationFor: protectedTracks, checkWorkAllowed: checkWorkAllowed,
                                 prepare: { try await $0() })
    }

    func applyKeyImport(
        _ plan: KeyImportPlan, preservePreparationFor protectedTracks: Set<String> = [],
        checkWorkAllowed: @escaping @Sendable () throws -> Void = {}, prepare: TrackSavePreparation
    ) async throws -> LibrarySnapshot {
        guard !plan.changes.contains(where: { $0.addsEvidence && protectedTracks.contains($0.trackID) }) else {
            throw CoreError.invalidAudio("Stop the protected tracks before you apply key imports.")
        }
        guard library.revision == plan.expectedRevision else { throw CoreError.staleContext }
        while true {
            try Task.checkCancellation()
            try checkWorkAllowed()
            let current = library
            let fileNumber = try store.libraryFileNumber()
            let history = try store.playbackHistoryData()
            let staged = try await Self.sharedSaveWorker.run { cancelled in
                try plan.stage(in: current) {
                    try cancelled()
                    try checkWorkAllowed()
                }
            }
            try Task.checkCancellation()
            try checkWorkAllowed()
            guard library.revision == current.revision else { continue }
            guard !staged.updates.isEmpty else { return library }
            guard try store.libraryFileNumber() == fileNumber, try store.playbackHistoryData() == history else {
                throw CoreError.staleContext
            }
            if let saved = try await commitPreparedChanges(
                staged.snapshot, trackUpdates: staged.updates, workGate: nil, checkWorkAllowed: checkWorkAllowed,
                prepare: prepare)
            {
                return saved
            }
        }
    }

    public func reviewKey(
        trackID: String, key: MusicalKey, reason: String, expectedRevision: Int,
        preservePreparationFor protectedTracks: Set<String> = []
    ) throws -> LibrarySnapshot {
        guard expectedRevision == library.revision, !protectedTracks.contains(trackID),
            let index = library.tracks.firstIndex(where: { $0.id == trackID })
        else { throw CoreError.staleContext }
        guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, reason.utf8.count <= 4096 else {
            throw CoreError.invalidAudio("Record a review reason between 1 and 4096 bytes.")
        }
        var changed = library
        changed.tracks[index].preparation.correctedKey = key
        var state = changed.tracks[index].keyGovernance ?? .init()
        state.events.append(
            .init(action: "review", observationID: nil, decision: changed.tracks[index].keyDecision, reason: reason))
        changed.tracks[index].keyGovernance = state
        changed.revision += 1
        library = try store.save(changed)
        return library
    }

    public func record(_ event: PerformanceEvent) async throws -> LibrarySnapshot {
        try await record(event, prepareHistory: Self.encodePlaybackHistory)
    }

    private static func encodePlaybackHistory(_ encode: @escaping @Sendable () throws -> Data) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            historyEncoding.async { continuation.resume(with: Result(catching: encode)) }
        }
    }

    func record(
        _ event: PerformanceEvent,
        prepareHistory: @Sendable (@escaping @Sendable () throws -> Data) async throws -> Data
    ) async throws -> LibrarySnapshot {
        while !library.events.contains(where: { $0.id == event.id }) {
            let revision = library.revision
            var changed = library
            changed.events.append(event)
            changed.revision += 1
            if let calibration = changed.calibration { try changed.adaptiveMemory.consume(event, calibration: calibration) }
            guard FileManager.default.fileExists(atPath: store.libraryURL.path) else {
                library = try store.save(changed)
                return library
            }
            let history = try store.playbackHistoryData()
            let savedLibrary = try FileManager.default.attributesOfItem(atPath: store.libraryURL.path)[.systemFileNumber] as? UInt64
            let base = revision - stagedRegistrations.count
            let compact = try compactPlaybackRegistrations(in: &changed, registrations: stagedRegistrations)
            let data = try await prepareHistory { [store] in
                try store.preparePlaybackChanges(history, after: base, registrations: compact, event: event)
            }
            // A registration or edit can enter the actor while the journal encodes.
            guard library.revision == revision else { continue }
            let currentLibrary = try FileManager.default.attributesOfItem(atPath: store.libraryURL.path)[.systemFileNumber] as? UInt64
            guard currentLibrary == savedLibrary, try store.playbackHistoryData() == history else {
                throw CoreError.staleContext
            }
            try store.commitPlaybackChanges(data)
            library = changed.preparingTrackLookup()
            return library
        }
        return library
    }

    private func persistMixHint(
        _ snapshot: LibrarySnapshot, registrations: [(index: Int, track: Track)],
        prepareHistory: @Sendable (@escaping @Sendable () throws -> Data) async throws -> Data
    ) async throws -> LibrarySnapshot? {
        guard FileManager.default.fileExists(atPath: store.libraryURL.path) else {
            library = try store.save(snapshot)
            return library
        }
        let revision = library.revision
        let history = try store.playbackHistoryData()
        let savedLibrary = try FileManager.default.attributesOfItem(atPath: store.libraryURL.path)[.systemFileNumber] as? UInt64
        let base = revision - stagedRegistrations.count
        var changed = snapshot
        let compact = try compactPlaybackRegistrations(in: &changed, registrations: registrations)
        let data = try await prepareHistory { [store] in
            try store.preparePlaybackChanges(history, after: base, registrations: compact, event: nil)
        }
        try Task.checkCancellation()
        guard library.revision == revision else { return nil }
        let currentLibrary = try FileManager.default.attributesOfItem(atPath: store.libraryURL.path)[.systemFileNumber] as? UInt64
        guard currentLibrary == savedLibrary, try store.playbackHistoryData() == history else {
            throw CoreError.staleContext
        }
        try store.commitPlaybackChanges(data)
        library = changed.preparingTrackLookup()
        return library
    }

    private nonisolated func compactPlaybackRegistrations(
        in changed: inout LibrarySnapshot, registrations: [(index: Int, track: Track)],
        checkWorkAllowed: () throws -> Void = {}
    ) throws -> [Track] {
        try registrations.map { registration in
            try checkWorkAllowed()
            var update = LibrarySnapshot()
            update.tracks = [registration.track]
            let track = try store.metadataSnapshot(update, checkWorkAllowed: checkWorkAllowed).tracks[0]
            changed.replaceTrack(at: registration.index, with: track)
            return track
        }
    }
}

extension LibraryService {
    private struct UnavailableAudioArchive: Encodable {
        let tracks: [Track]
        let check: @Sendable () throws -> Void

        func encode(to encoder: any Encoder) throws {
            var records = encoder.unkeyedContainer()
            for track in tracks {
                try check()
                try records.encode(track)
            }
        }
    }

    /// Use a fresh catalog. A failed catalog read cannot prove that Music audio was removed.
    public func reconcileAvailableAudio(
        catalog: MusicLibraryCatalog, protectedTracks: Set<String> = [], workGate: PerformanceWorkGate? = nil
    ) async throws -> LibrarySnapshot {
        try await reconcileAvailableAudio(
            catalog: catalog, protectedTracks: protectedTracks, workGate: workGate, afterScan: nil)
    }

    func reconcileAvailableAudio(
        catalog: MusicLibraryCatalog, protectedTracks: Set<String>, workGate: PerformanceWorkGate?,
        afterScan: (@Sendable () async -> Void)?
    ) async throws -> LibrarySnapshot {
        let checkPlayback: @Sendable () throws -> Void = {
            if workGate?.isProtected == true { throw CancellationError() }
        }
        func checkCommit() throws {
            try Task.checkCancellation()
            try checkPlayback()
        }

        let starting = library
        let archiveDirectory = store.root.appendingPathComponent("UnavailableTracks", isDirectory: true)
        while true {
            try checkCommit()
            let current = library
            let fileNumber = try store.libraryFileNumber()
            let history = try store.playbackHistoryData()
            let changes = try await Self.sharedSaveWorker.run { [store] cancelled -> (LibrarySnapshot, [Track])? in
                let available = Set(catalog.items.lazy.filter(\.isOnDevice).map(\.source))
                var removed = [Track]()
                var repaired = false
                var changed = current
                changed.tracks = try current.tracks.compactMap { track in
                    try cancelled()
                    try checkPlayback()
                    if current.revision != starting.revision {
                        // A later registration may use a Music item beyond this catalog snapshot.
                        guard let previous = starting.track(id: track.id), previous.mediaFilename == track.mediaFilename,
                            previous.musicLibrarySources == track.musicLibrarySources,
                            previous.nativeLibraryOnly == track.nativeLibraryOnly,
                            previous.nativePlaybackIdentity == track.nativePlaybackIdentity,
                            previous.nativeAudioFingerprint == track.nativeAudioFingerprint
                        else { return track }
                    }
                    let hasCopy = track.nativeLibraryOnly != true
                        && FileManager.default.isReadableFile(
                            atPath: store.mediaDirectory.appendingPathComponent(track.mediaFilename).path)
                    if hasCopy { return track }
                    if (track.musicLibrarySources ?? []).contains(where: available.contains)
                        || protectedTracks.contains(track.id)
                    {
                        if track.nativeLibraryOnly == true { return track }
                        var native = track
                        native.nativeLibraryOnly = true
                        repaired = true
                        return native
                    }
                    removed.append(track)
                    return nil
                }
                guard repaired || !removed.isEmpty else { return nil }
                changed.revision += 1
                return (changed, removed)
            }
            if let afterScan { await afterScan() }
            try checkCommit()
            guard let (changed, removed) = changes else { return library }
            guard current.revision == library.revision else { continue }

            let archiveURL = removed.isEmpty ? nil : archiveDirectory.appendingPathComponent(UUID().uuidString + ".json")
            let (prepared, archive) = try await Self.sharedSaveWorker.run { [store] cancelled in
                @Sendable func check() throws {
                    try cancelled()
                    try checkPlayback()
                }
                let save = try store.prepareSave(
                    changed, sharedAnalysis: true, stageWrite: true, checkWorkAllowed: check)
                let staged = try archiveURL.map { url in
                    let data = try withoutActuallyEscaping(cancelled) { verifyCancellation in
                        let records = UnavailableAudioArchive(tracks: removed) {
                            try verifyCancellation()
                            try checkPlayback()
                        }
                        return try JSONEncoder().encode(records)
                    }
                    return try store.stageFile(data, replacing: url, checkWorkAllowed: check)
                }
                return (save, staged)
            }
            try checkCommit()
            guard current.revision == library.revision else { continue }
            guard try store.libraryFileNumber() == fileNumber, try store.playbackHistoryData() == history else {
                throw CoreError.staleContext
            }
            if let archiveURL, let archive {
                try FileManager.default.createDirectory(at: archiveDirectory, withIntermediateDirectories: true)
                try archive.install(at: archiveURL)
            }
            do {
                library = try store.commit(prepared, checkWorkAllowed: checkCommit)
            } catch {
                if let archiveURL { try? FileManager.default.removeItem(at: archiveURL) }
                throw error
            }
            return library
        }
    }
}
