import AVFoundation
import Foundation
import Testing

@testable import TDJCore

@Test func magneticGuideKeepsTheArchivePinchAndPhaseRounding() {
    let pinch = MagneticGridGuide(start: -11_520, end: 175_680, sampleRate: 48_000, edit: .tempoFit).marks()
    let phase = MagneticGridGuide(start: -11_520, end: 175_680, sampleRate: 48_000, edit: .phase).marks()
    #expect(pinch.map(\.bitPattern) == [0xbe75c28f, 0x3f3c28f6, 0x3fdae148, 0x402bd70b])
    #expect(phase.map(\.bitPattern) == [0xbe75c28f, 0x3f3c28f6, 0x3fdae148, 0x402bd70a])
}

@Test(arguments: [35.0, 260.0])
func magneticFitWithoutEventsKeepsTheSavedGridOutsideTempoLimits(bpm: Double) throws {
    let saved = try BeatGrid(bpm: 120, anchorFrame: 343_000.25, sampleRate: 44_100, downbeatOffset: 2)
    let preview = try BeatGrid(bpm: bpm, anchorFrame: 350_000, sampleRate: 44_100, downbeatOffset: 2)
    let guide = MagneticGridGuide(start: 352_800, end: 352_800 + 4 * preview.framesPerBeat,
        sampleRate: preview.sampleRate, edit: .tempoFit)
    let grid = PreparedMagneticGridEvents.fitWithoutEvents(guide: guide, preview: preview, saved: saved)
    #expect(grid == saved)
}

private struct PausePreparation: Error {}

@Test func magneticEventCacheMatchesDecodedStereoAndReopensWithoutSource() async throws {
    var fixture = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { fixture.deleteLastPathComponent() }
    fixture.appendPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = try WorkspaceStore(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let track = try Track(title: "Reference clock", mediaFilename: "clock.wav", analysis: AudioAnalyzer.waveformOnly(url: fixture))
    let source = store.mediaDirectory.appendingPathComponent(track.mediaFilename)
    try FileManager.default.copyItem(at: fixture, to: source)

    let empty = try await MagneticGridEventCache.cached(track: track, store: store)
    #expect(empty == nil)
    var provisional = track
    provisional.nativeLibraryOnly = true
    provisional.nativePlaybackIdentity = track.analysis.contentSHA256
    let unverified = try await MagneticGridEventCache.prepare(track: provisional, store: store, sourceURL: source)
    #expect(unverified == nil)
    await #expect(throws: PausePreparation.self) {
        try await MagneticGridEventCache.prepare(track: track, store: store) { throw PausePreparation() }
    }
    let stillEmpty = try await MagneticGridEventCache.cached(track: track, store: store)
    #expect(stillEmpty == nil)

    let file = try AVAudioFile(forReading: fixture, commonFormat: .pcmFormatInt16, interleaved: true)
    let capacity = AVAudioFrameCount(MagneticTransientDetector.inputBlockFrames)
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity))
    let detector = try MagneticTransientDetector()
    while file.framePosition < file.length {
        try file.read(into: buffer)
        try #require(buffer.frameLength > 0)
        let samples = try #require(buffer.int16ChannelData?[0])
        try detector.consume(.init(start: samples, count: Int(buffer.frameLength) * 2))
    }
    let expected = try detector.finish()
    #expect(!expected.isEmpty)
    let cached = try #require(try await MagneticGridEventCache.prepare(track: track, store: store))
    #expect(cached.events.map(\.seconds) == expected.map(\.seconds))
    #expect(cached.events.map(\.weight) == expected.map(\.weight))

    var changed = track
    changed.nativeSourceNeedsAnalysis = true
    let obsolete = try await MagneticGridEventCache.cached(track: changed, store: store)
    #expect(obsolete == nil)

    try FileManager.default.removeItem(at: source)
    let reopened = try #require(try await MagneticGridEventCache.prepare(track: track, store: WorkspaceStore(root: root)) {
        throw PausePreparation()
    })
    #expect(reopened.events.map(\.seconds) == expected.map(\.seconds))
    #expect(reopened.events.map(\.weight) == expected.map(\.weight))
}
