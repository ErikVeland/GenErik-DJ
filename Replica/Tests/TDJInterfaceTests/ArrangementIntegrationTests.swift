import AppKit
import Foundation
import SwiftUI
import TDJCore
import Testing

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

@Test @MainActor func arrangementEditsPersistWithoutChangingHotCuesOrGrid() async throws {
    let (model, root, track) = try await arrangementFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.performance.cues[track.id] = [0: .init(frame: 42), 3: .init(frame: 100, loopEnd: 200)]
    let original = model.performance.cues
    let grid = model.grid(.a)
    var value = try #require(model.arrangements[track.id])
    value.sections[0].name = "VERSE 2"
    value.sections[0].role = .verse
    value.sections[0].locked = true
    let pickup = ArrangementLandmark(frame: 123, name: "Vocal pickup", kind: .vocal, state: .accepted, locked: true)
    value.landmarks.append(pickup)
    #expect(model.updateArrangement(value, deck: .a))
    await model.flushPreferenceWrites()
    #expect(model.performance.cues == original)
    #expect(model.grid(.a) == grid)
    let restored = try JSONDecoder().decode(
        ArrangementCache.self, from: Data(contentsOf: model.arrangementURL(track.id)))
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
    let original = try #require(model.arrangements[track.id])
    var invalid = original
    invalid.landmarks.append(.init(frame: 100, end: 50, name: "Invalid region"))
    #expect(!model.updateArrangement(invalid, deck: .a))
    #expect(model.arrangements[track.id] == original)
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
    model.arrangements[track.id] = saved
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
    #expect(model.arrangements[track.id] == saved)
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
    model.arrangements[track.id] = .init(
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
