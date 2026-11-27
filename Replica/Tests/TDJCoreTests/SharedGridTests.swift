import Foundation
import Testing

@testable import TDJCore

private func gridTrack(_ sha: Character = "a", frames: Int64 = 441000) throws -> Track {
    try Track(
        title: "Private title", mediaFilename: "private.caf",
        analysis: .init(
            implementation: "fixture", configurationID: "fixture",
            contentSHA256: String(repeating: sha, count: 64), sampleRate: 44100,
            frameCount: frames, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
            bpm: 120, beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0,
            chroma: [], timbre: []))
}

@Test func sharedGridRoundTripUsesOnlyExactAudioAndTiming() throws {
    var contributor = try gridTrack()
    #expect(throws: SharedGridError.self) { try SharedGrid(contributor) }
    contributor.preparation.gridWasEditedByUser = true
    contributor.preparation.gridIsManual = true
    contributor.preparation.gridMode = .adaptive
    contributor.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: -30, sampleRate: 44100)
    contributor.preparation.adaptiveMap = .init(
        anchors: [.init(beat: 0, frame: 100), .init(beat: 4, frame: 88100)], sampleRate: 44100)
    let payload = try SharedGrid(contributor).encoded()
    let recipient = try gridTrack()
    let got = try SharedGrid.decode(payload, matching: recipient)
    #expect(got.grid == contributor.preparation.grid)
    #expect(got.adaptiveMap == contributor.preparation.adaptiveMap)
    #expect(!String(decoding: payload, as: UTF8.self).contains("Private title"))
    #expect(!String(decoding: payload, as: UTF8.self).contains("private.caf"))
    #expect(throws: SharedGridError.self) { try SharedGrid.decode(payload, matching: gridTrack("b")) }
    #expect(throws: SharedGridError.self) { try SharedGrid.decode(payload, matching: gridTrack(frames: 440999)) }
    #expect(throws: SharedGridError.self) { try SharedGrid.decode(Data(count: 65537), matching: recipient) }
}

@Test func sharedGridApplyRetainsAllProtectedPreparation() throws {
    var contributor = try gridTrack()
    contributor.preparation.gridWasEditedByUser = true
    contributor.preparation.grid = try BeatGrid(bpm: 121, anchorFrame: 500, sampleRate: 44100)
    let grid = try SharedGrid(contributor)
    var recipient = try gridTrack()
    recipient.preparation.correctedKey = .init(tonic: 5, mode: .minor)
    let next = try grid.applying(to: recipient)
    #expect(next.grid == grid.grid)
    #expect(next.correctedKey == recipient.preparation.correctedKey)
    #expect(next.gridIsManual)
    for protection in ["locked", "manual", "edited", "adaptive"] {
        var protected = recipient
        switch protection {
        case "locked": protected.preparation.gridLocked = true
        case "manual": protected.preparation.gridIsManual = true
        case "edited": protected.preparation.gridWasEditedByUser = true
        default: protected.preparation.gridMode = .adaptive
        }
        #expect(throws: SharedGridError.self) { try grid.applying(to: protected) }
    }
}

@Test func sharedGridApplyChecksStoredPreparationAtWriteTime() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorkspaceStore(root: root)
    var contributor = try gridTrack()
    contributor.preparation.gridWasEditedByUser = true
    contributor.preparation.grid = try BeatGrid(bpm: 121, anchorFrame: 500, sampleRate: 44100)
    let proposed = try SharedGrid(contributor)
    let approved = try SharedGrid.decode(proposed.encoded())
    let recipient = try gridTrack()
    let otherRecording = try gridTrack("b")
    var initial = LibrarySnapshot()
    initial.tracks = [recipient, otherRecording]
    try store.save(initial)
    let service = try LibraryService(store: store)
    let gate = PerformanceWorkGate()

    #expect(approved.recordName == SharedGrid.recordName(for: recipient.analysis))
    #expect(approved.recordName != SharedGrid.recordName(for: otherRecording.analysis))
    await #expect(throws: SharedGridError.self) {
        try await service.applySharedGrid(
            approved, trackID: otherRecording.id,
            expected: otherRecording.preparation, workGate: gate)
    }
    gate.setProtected(true)
    await #expect(throws: SharedGridError.self) {
        try await service.applySharedGrid(
            approved, trackID: recipient.id,
            expected: recipient.preparation, workGate: gate)
    }
    gate.setProtected(false)
    var later = recipient.preparation
    later.correctedKey = .init(tonic: 5, mode: .minor)
    _ = try await service.updatePreparation(trackID: recipient.id, preparation: later)
    await #expect(throws: SharedGridError.self) {
        try await service.applySharedGrid(
            approved, trackID: recipient.id,
            expected: recipient.preparation, workGate: gate)
    }
    let saved = try await service.applySharedGrid(approved, trackID: recipient.id, expected: later, workGate: gate)
    #expect(saved.track(id: recipient.id)?.preparation.grid == approved.grid)
    #expect(saved.track(id: recipient.id)?.preparation.correctedKey == later.correctedKey)
    #expect(saved.track(id: otherRecording.id) == otherRecording)
    #expect(try store.load().track(id: recipient.id)?.preparation == saved.track(id: recipient.id)?.preparation)
}

@Test func sharedGridRejectsOutOfRangeAdaptiveBeatNumbers() throws {
    var track = try gridTrack()
    track.preparation.gridWasEditedByUser = true
    track.preparation.gridMode = .adaptive
    track.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44100)
    track.preparation.adaptiveMap = .init(
        anchors: [.init(beat: 1e16, frame: 0), .init(beat: 1e16 + 4, frame: 88200)], sampleRate: 44100)
    #expect(throws: SharedGridError.self) { try SharedGrid(track) }
}
