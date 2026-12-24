import AppKit
import Foundation
import SwiftUI
import Testing

@testable import TDJCore
@testable import TDJInterface

@MainActor private func arrangementFixture(prepareSections: Bool = true) async throws -> (ReplicaModel, URL, Track) {
    var project = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { project.deleteLastPathComponent() }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    await model.importFiles([project.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")])
    let track = try #require(model.library.tracks.first)
    model.load(trackID: track.id, deck: .a)
    await model.flushWrites()
    await model.flushWaveforms()
    if prepareSections { await model.prepareArrangement(deck: .a) }
    return (model, root, track)
}

@Test @MainActor func loadedTrackPreparesSectionsWhenDecksStopWithPerformanceOpen() async throws {
    let (model, root, track) = try await arrangementFixture(prepareSections: false)
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let bands = await BandWaveforms().load(track: track, store: model.store, core: core)
    try #require(bands != nil)
    model.nativeMusic.wanted = true
    let generation = try #require(model.playback.generations[.a])
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 512)
    model.refreshPlayback()
    try #require(core.snapshot()?.a.phase == .playing)
    await model.prepareArrangement(deck: .a)
    let url = model.arrangementURL(track.id)
    #expect(model.arrangements[track] == nil)
    #expect(!FileManager.default.fileExists(atPath: url.path))

    try core.stopAll()
    _ = core.renderOffline(frames: 512)
    model.refreshPlayback()
    #expect(core.performanceWorkGate.isProtected)
    let deadline = ContinuousClock.now + .seconds(8)
    while !FileManager.default.fileExists(atPath: url.path), ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(100))
    }
    let exists = FileManager.default.fileExists(atPath: url.path)
    #expect(exists)
    if exists {
        let saved = try JSONDecoder().decode(ArrangementCache.self, from: Data(contentsOf: url))
        #expect(saved.version == MusicalStructureAnalyzer.version)
        #expect(!saved.arrangement.sections.isEmpty)
    }
    #expect(core.performanceWorkGate.isProtected)
    await model.finishForShutdown()
}

@Test @MainActor func shutdownCancelsArrangementAndRejectsLatePreparation() async throws {
    let (model, root, track) = try await arrangementFixture(prepareSections: false)
    defer { try? FileManager.default.removeItem(at: root) }
    let work = Task<ArrangementPreparationResult, Never> {
        try? await Task.sleep(for: .seconds(2))
        return .cancelled
    }
    defer { work.cancel() }
    model.arrangementTasks[try #require(track.arrangementSource)] = work
    await model.finishForShutdown()
    #expect(work.isCancelled)
    await model.prepareArrangement(deck: .a)
    #expect(model.arrangements[track] == nil)
}

@Test @MainActor func deckReplacementBoundsSavedSectionsAndKeepsThePreviousTrackWarm() async throws {
    let (model, root, first) = try await arrangementFixture(prepareSections: false)
    defer { try? FileManager.default.removeItem(at: root) }
    var project = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { project.deleteLastPathComponent() }
    let fixtures = project.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures")
    let names = ["clock-b-120.wav", "clock-b-120-pickup.wav", "clock-b-128.wav"]
    await model.importFiles(names.map { fixtures.appendingPathComponent($0) })
    let others = model.library.tracks.filter { $0.id != first.id }
    try #require(others.count == 3)
    let tracks = [first] + others
    var saved: [String: TrackArrangement] = [:]
    for track in tracks {
        let end = Double(track.analysis.frameCount)
        let arrangement = TrackArrangement(
            sections: [.init(start: 0, end: end, role: .intro, name: track.title)],
            landmarks: [], musicalEnd: end, rhythmicEnd: nil)
        let cache = ArrangementCache(version: MusicalStructureAnalyzer.version, content: track.analysis.contentSHA256,
                                     configuration: track.analysis.configurationID, context: .init(track: track),
                                     arrangement: arrangement)
        try cache.write(to: model.arrangementURL(track.id))
        saved[track.id] = arrangement
    }
    model.load(trackID: first.id, deck: .b)
    await model.flushWrites()
    await model.prepareArrangement(deck: .b)
    let core = model.playback.core
    let peer = try #require(core.snapshot()?.b)
    try core.play(deck: .b, generation: peer.generation)
    _ = core.renderOffline(frames: 512)
    model.refreshPlayback()

    for track in others {
        model.load(trackID: track.id, deck: .a)
        await model.flushWrites()
        await model.prepareArrangement(deck: .a)
        #expect(model.arrangements[track] == saved[track.id])
        #expect(model.arrangements[first] == saved[first.id])
    }
    let retired = try #require(others[0].arrangementSource)
    #expect(model.arrangementVersions[retired] == nil)
    #expect(model.arrangementVersions.count == 3)

    let previous = others[1]
    let current = others[2]
    model.load(trackID: others[0].id, deck: .a, sourceURL: root.appendingPathComponent("missing.caf"))
    await model.flushWrites()
    #expect(model.track(.a)?.id == current.id)
    #expect(model.arrangements[current] == saved[current.id])

    let previousURL = model.arrangementURL(previous.id)
    let previousFile = try Data(contentsOf: previousURL)
    try FileManager.default.removeItem(at: previousURL)
    model.load(trackID: previous.id, deck: .a)
    await model.flushWrites()
    await model.prepareArrangement(deck: .a)
    #expect(model.arrangements[previous] == saved[previous.id])
    try previousFile.write(to: previousURL)

    model.load(trackID: others[0].id, deck: .a)
    await model.flushWrites()
    await model.prepareArrangement(deck: .a)
    #expect(model.arrangements[others[0]] == saved[others[0].id])
    #expect(model.arrangements[first] == saved[first.id])
    #expect(model.arrangementVersions.count == 3)
    #expect(core.snapshot()?.b.generation == peer.generation && core.snapshot()?.b.phase == .playing)
    await model.finishForShutdown()
}

@Test @MainActor func arrangementEditsPersistWithoutChangingHotCuesOrGrid() async throws {
    let (model, root, track) = try await arrangementFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.performance.cues[track.id] = [0: .init(frame: 42), 3: .init(frame: 100, loopEnd: 200)]
    let original = model.performance.cues
    let grid = model.grid(.a)
    var value = try #require(model.arrangements[track])
    value.sections[0].name = "VERSE 2"
    value.sections[0].role = .verse
    value.sections[0].locked = true
    let pickup = ArrangementLandmark(frame: 123, name: "Vocal pickup", kind: .vocal, state: .accepted, locked: true)
    value.landmarks.append(pickup)
    let url = model.arrangementURL(track.id)
    #expect(model.updateArrangement(value, deck: .a))
    #expect(model.arrangementWriters[url] != nil)
    await model.flushPreferenceWrites()
    #expect(model.arrangementWriters[url] == nil)
    #expect(model.performance.cues == original)
    #expect(model.grid(.a) == grid)
    let restored = try JSONDecoder().decode(
        ArrangementCache.self, from: Data(contentsOf: url))
    #expect(restored.arrangement.sections[0].name == "VERSE 2")
    model.promoteLandmark(pickup, deck: .a)
    #expect(model.performance.cues[track.id]?[1]?.frame == 123)
    #expect(model.performance.cues[track.id]?[0]?.frame == 42)
    #expect(model.performance.cues[track.id]?[3]?.loopEnd == 200)
    await model.finishForShutdown()
}

@Test @MainActor func arrangementRejectsInvalidRegionsWithoutLosingPreparation() async throws {
    let (model, root, track) = try await arrangementFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let original = try #require(model.arrangements[track])
    var invalid = original
    invalid.landmarks.append(.init(frame: 100, end: 50, name: "Invalid region"))
    #expect(!model.updateArrangement(invalid, deck: .a))
    #expect(model.arrangements[track] == original)
    await model.finishForShutdown()
}

@Test @MainActor func landmarkPromotionRejectsAnInvertedRegion() async throws {
    let (model, root, track) = try await arrangementFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let saved = model.performance.cues[track.id]
    let invalid = ArrangementLandmark(frame: 100, end: 50, name: "Invalid region", kind: .mixIn)
    model.promoteLandmark(invalid, deck: .a)
    #expect(model.performance.cues[track.id] == saved)
    await model.finishForShutdown()
}

@Test @MainActor func promotingSuggestedLandmarksUsesTheEditedBarGrid() async throws {
    let (model, root, track) = try await arrangementFixture(prepareSections: false)
    defer { try? FileManager.default.removeItem(at: root) }
    let rate = track.analysis.sampleRate
    let end = Double(track.analysis.frameCount)
    model.gridDraft[.a] = try BeatGrid(bpm: 120, anchorFrame: 0.25 * rate, sampleRate: rate)
    let downbeat = ArrangementLandmark(frame: 0, name: "First grid downbeat", kind: .downbeat)
    let arrival = ArrangementLandmark(frame: 4 * rate, name: "Chorus", kind: .arrival)
    let mix = ArrangementLandmark(frame: 5 * rate, end: 9 * rate, name: "Mix out", kind: .mixOut)
    let manual = ArrangementLandmark(frame: 5.5 * rate, name: "Vocal pickup", kind: .vocal, state: .accepted,
                                     locked: true)
    let short = ArrangementLandmark(frame: 5 * rate, end: 6 * rate, name: "Short mix", kind: .mixIn)
    let saved = TrackArrangement(sections: [
        .init(start: 0, end: arrival.frame, role: .intro), .init(start: arrival.frame, end: end, role: .chorus),
    ], landmarks: [downbeat, arrival, mix, manual, short], musicalEnd: end, rhythmicEnd: nil)
    model.arrangements[track] = saved
    model.performance.cues[track.id] = [0: .init(frame: 42)]

    let visible = try #require(model.sectionPresentation(deck: .a, track: track))
    #expect(visible.sections[0].start == 0.25 * rate)
    #expect(visible.landmarks.first(where: { $0.id == downbeat.id })?.frame == visible.sections[0].start)
    #expect(visible.sections[1].start == 4.25 * rate)
    #expect(visible.landmarks.first(where: { $0.id == arrival.id })?.frame == visible.sections[1].start)
    model.promoteLandmark(arrival, deck: .a)
    model.promoteLandmark(mix, deck: .a)
    model.promoteLandmark(manual, deck: .a)
    model.promoteLandmark(short, deck: .a)
    model.promoteLandmark(downbeat, deck: .a)
    let cues = try #require(model.performance.cues[track.id])
    #expect(cues[0]?.frame == 42)
    #expect(cues[1]?.frame == 4.25 * rate)
    #expect(cues[2]?.frame == 6.25 * rate && cues[2]?.loopEnd == 8.25 * rate)
    #expect(cues[3]?.frame == manual.frame)
    #expect(cues[4]?.frame == 0.25 * rate)
    #expect(cues[5] == nil)
    #expect(model.arrangements[track] == saved)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [4.125, 4.375]) @MainActor
func cachedSectionCuesFollowTheSavedBarGrid(hasManualCue: Bool, analysedStart: Double) async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let rate = 44_100.0
    let end = 12 * rate
    let analysis = AudioAnalysis(
        implementation: "fixture", configurationID: "fixture", contentSHA256: String(repeating: "a", count: 64),
        sampleRate: rate, frameCount: Int64(end), channelCount: 2, waveformFramesPerBin: 512, waveform: [],
        bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    var track = try Track(title: "Saved sections", mediaFilename: "fixture.wav", analysis: analysis)
    track.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 0.25 * rate, sampleRate: rate)
    track.preparation.gridIsManual = true
    let store = try WorkspaceStore(root: root)
    var library = LibrarySnapshot()
    library.tracks = [track]
    try store.save(library)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.adoptLibrary(library)
    model.loaded[.a] = track.id
    model.loaded[.b] = track.id

    let rawBoundary = analysedStart * rate
    let arrangement = TrackArrangement(sections: [
        .init(start: 0, end: rawBoundary, role: .instrumental, name: "Instrumental A"),
        .init(start: rawBoundary, end: end, role: .instrumental, name: "Instrumental B"),
    ], landmarks: [], musicalEnd: end, rhythmicEnd: nil)
    let cache = ArrangementCache(
        version: MusicalStructureAnalyzer.version, content: analysis.contentSHA256,
        configuration: analysis.configurationID, context: .init(track: track), arrangement: arrangement,
        automaticCues: SectionCueAllocator.allocate(sections: arrangement.sections, existing: [:], alreadyPrepared: false))
    try cache.write(to: model.arrangementURL(track.id))
    let manual = PerformanceCue(frame: 123)
    if hasManualCue { model.performance.cues[track.id] = [0: manual] }

    let generationBeforeInstall = model.localCueInputGeneration
    _ = try await model.prepareLibraryArrangement(track: track, source: nil)
    #expect(model.localCueInputGeneration == generationBeforeInstall + 1)
    #expect(model.performance.sectionCueTracks == [track.id])
    let sections = try #require(model.sectionPresentation(deck: .a, track: track)).sections
    #expect(sections.map(\.start) == [0.25 * rate, 4.25 * rate])
    #expect(sections[0].colourHex != sections[1].colourHex)
    let cues = try #require(model.performance.cues[track.id])
    #expect(model.controlDisplay[.a].cues(for: track.id) == cues)
    #expect(model.controlDisplay[.b].cues(for: track.id) == cues)
    let firstSectionSlot = hasManualCue ? 1 : 0
    #expect(cues[firstSectionSlot]?.frame == sections[0].start)
    #expect(cues[firstSectionSlot + 1]?.frame == sections[1].start)
    #expect(cues[firstSectionSlot + 1]?.sectionName == sections[1].label)
    #expect(cues[firstSectionSlot + 1]?.sectionColour == sections[1].colourHex)
    if hasManualCue { #expect(cues[0] == manual) }
    #expect(model.arrangements[track] == arrangement)

    await model.prepareArrangement(deck: .a)
    #expect(model.localCueInputGeneration == generationBeforeInstall + 1)
    #expect(model.performance.cues[track.id] == cues)

    let savedCue = PerformanceCue(frame: 4.5 * rate)
    model.performance.cues[track.id]?.removeValue(forKey: firstSectionSlot)
    model.performance.cues[track.id]?[firstSectionSlot + 1] = savedCue
    _ = try await model.prepareLibraryArrangement(track: track, source: nil)
    #expect(model.performance.cues[track.id]?[firstSectionSlot] == nil)
    #expect(model.performance.cues[track.id]?[firstSectionSlot + 1] == savedCue)
    await model.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func restoredCuesWarmOnlyDecksWithThatRecording(restoreGridCue: Bool) async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true, prepared: true)
    defer { try? FileManager.default.removeItem(at: root) }
    var project = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { project.deleteLastPathComponent() }
    let peerURL = project.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-b-120.wav")
    let peer = try Track(title: "Peer", mediaFilename: peerURL.lastPathComponent,
                         analysis: await AnalysisWorker.shared.waveformOnly(url: peerURL))
    try await model.playback.load(track: track, store: model.store, deck: .a, synced: false)
    try await model.playback.load(track: peer, store: model.store, deck: .b, sourceURL: peerURL, synced: false)
    try model.playback.play(.b)
    _ = model.playback.core.renderOffline(frames: 512)
    try #require(model.playback.core.snapshot()?.b.phase == .playing)
    model.loaded = [.a: track.id, .b: peer.id]
    model.performance.cues[peer.id] = [0: .init(frame: 1000)]

    let incoming = try #require(model.playback.generations[.a].flatMap(model.playback.core.asset(generation:)))
    let outgoing = try #require(model.playback.generations[.b].flatMap(model.playback.core.asset(generation:)))
    try #require(incoming.isStreamed && outgoing.isStreamed)
    let incomingRequests = incoming.nextSourceRequest
    let beforePeerWarming = outgoing.nextSourceRequest
    model.warmCuePositions(deck: .b)
    let outgoingRequests = outgoing.nextSourceRequest
    #expect(outgoingRequests == beforePeerWarming + 1)
    if restoreGridCue {
        let grid = try #require(track.grid)
        let originalGeneration = model.localCueInputGeneration
        model.synchronizeGridCue(trackID: track.id, grid: grid)
        #expect(model.localCueInputGeneration == originalGeneration + 1)
        #expect(model.performance.cues[track.id]?[0]?.category == .grid)
        #expect(model.performance.cues[track.id]?[0]?.frame == grid.anchorFrame)

        model.synchronizeGridCue(trackID: track.id, grid: grid)
        #expect(model.localCueInputGeneration == originalGeneration + 1)
    } else {
        let end = Double(track.analysis.frameCount)
        let arrangement = TrackArrangement(sections: [
            .init(start: 0, end: end, role: .intro, name: "Intro")
        ], landmarks: [], musicalEnd: end, rhythmicEnd: nil)
        let cache = ArrangementCache(
            version: MusicalStructureAnalyzer.version, content: track.analysis.contentSHA256,
            configuration: track.analysis.configurationID, context: .init(track: track), arrangement: arrangement)
        try cache.write(to: model.arrangementURL(track.id))
        await model.prepareArrangement(deck: .a)
    }
    #expect(model.performance.cues[track.id]?.count == 1)
    #expect(incoming.nextSourceRequest == incomingRequests + 1)
    #expect(outgoing.nextSourceRequest == outgoingRequests)
    #expect(model.playback.core.snapshot()?.b.phase == .playing)
    await model.finishForShutdown()
}

@Test @MainActor func arrangementSnapshotShowsPreparedSections() async throws {
    guard let output = ProcessInfo.processInfo.environment["TDJ_ARRANGEMENT_SNAPSHOT"] else { return }
    let (model, root, track) = try await arrangementFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let end = Double(track.analysis.frameCount)
    let size = end / 6
    let roles: [ArrangementRole] = [.intro, .verse, .preChorus, .chorus, .bridge, .outro]
    let sections = roles.enumerated().map { i, role in
        ArrangementSection(
            start: Double(i) * size, end: Double(i + 1) * size, role: role, name: role.label, locked: true)
    }
    model.arrangements[track] = .init(
        sections: sections, landmarks: [.init(frame: size * 3, name: "Chorus", kind: .arrival)], musicalEnd: end,
        rhythmicEnd: nil)
    model.loaded[.b] = track.id
    model.browserVisible = false
    model.viewport[.a] = size * 2
    model.viewport[.b] = size * 4
    let view = try await ReplicaView(model: model).preparedForSnapshot()
    let renderer = ImageRenderer(content: view.frame(width: 1024, height: 768))
    let image = try #require(renderer.nsImage)
    let tiff = try #require(image.tiffRepresentation)
    let bitmap = try #require(NSBitmapImageRep(data: tiff))
    try #require(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: output))
    await model.finishForShutdown()
}
