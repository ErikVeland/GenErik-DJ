import XCTest

@testable import TDJCore

final class TrackArrangementTests: XCTestCase {
    let rate = 1000.0
    func testWaveformPreviewStopsBetweenWindowsAndPreservesPartialTail() throws {
        let analysis = AudioAnalysis(
            implementation: "fixture", configurationID: "fixture", contentSHA256: "fixture", sampleRate: rate,
            frameCount: 41_234, channelCount: 1, waveformFramesPerBin: 1,
            waveform: (0..<41_234).map {
                .init(minimum: -0.8, maximum: 0.8, rms: $0 < 12_000 ? 0.1 : ($0 < 40_731 ? 0.8 : 0))
            },
            bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        var checks = 0
        XCTAssertThrowsError(try TrackArrangement.waveformArrangement(analysis: analysis, context: .init()) {
            checks += 1
            if checks == 2 { throw CancellationError() }
        }) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(checks, 2)
        let value = TrackArrangement.prepare(analysis: analysis)
        XCTAssertEqual(value.musicalEnd, 40_731)
        XCTAssertEqual(value.sections.map(\.start), [0, 12_000])
        XCTAssertEqual(value.sections.last?.end, 41_234)
    }

    func testWarningThresholdsAndLoopRelease() throws {
        let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
        let timing = BeatTiming(fixed: grid)
        let arrangement = TrackArrangement(sections: [], landmarks: [], musicalEnd: 100_000, rhythmicEnd: nil)
        func display(_ frame: Double, loop: Bool = false, slip: Bool = false, underlying: Double? = nil)
            -> ArrangementStatus
        {
            arrangement.status(
                frame: frame, continuingFrame: underlying, fileEnd: 105_000, sampleRate: rate, timing: timing,
                reliableGrid: true, playing: true, rate: 1, loop: loop, slip: slip)
        }
        XCTAssertEqual(display(36_000).warning, .prepare)
        XCTAssertEqual(display(68_000).warning, .amber)
        XCTAssertEqual(display(84_000).warning, .red)
        XCTAssertEqual(display(92_000).warning, .urgent)
        XCTAssertEqual(display(100_000).endingText, "TAIL")
        XCTAssertEqual(display(90_000, loop: true).endingText, "LOOP ACTIVE · AFTER RELEASE 5 BARS")
        XCTAssertEqual(display(20_000, loop: true, slip: true, underlying: 92_000).warning, .urgent)
        XCTAssertEqual(display(20_000, loop: true, slip: true, underlying: 92_000).barsRemaining, 4)
    }
    func testPulseUsesTransportAndStopsForMotionOrReverse() throws {
        let timing = BeatTiming(fixed: try BeatGrid(bpm: 240, anchorFrame: 0, sampleRate: rate))
        let arrangement = TrackArrangement(sections: [], landmarks: [], musicalEnd: 20_000, rhythmicEnd: nil)
        let status = arrangement.status(
            frame: 15_125, fileEnd: 22_000, sampleRate: rate, timing: timing, reliableGrid: true, playing: true, rate: 1
        )
        XCTAssertGreaterThan(status.pulse, 0)
        XCTAssertEqual(status.pulseValue(reduceMotion: true, audible: true), 0)
        XCTAssertEqual(status.pulseValue(reduceMotion: false, audible: false), 0)
        let reverse = arrangement.status(
            frame: 15_125, fileEnd: 22_000, sampleRate: rate, timing: timing, reliableGrid: true, playing: true,
            rate: -1)
        XCTAssertEqual(reverse.pulse, 0)
        XCTAssertEqual(reverse.endingText, "REVERSE")
        let unreliable = arrangement.status(
            frame: 18_000, fileEnd: 22_000, sampleRate: rate, timing: timing, reliableGrid: false, playing: true,
            rate: 1)
        XCTAssertNil(unreliable.barsRemaining)
        XCTAssertEqual(unreliable.pulse, 0)
        XCTAssertTrue(unreliable.endingText.contains("2 SEC"))
    }
    func testEditsSurviveReanalysisAndCodableRoundTrip() throws {
        let section = ArrangementSection(start: 0, end: 10_000, role: .verse, name: "VERSE 2", locked: true)
        let cue = ArrangementLandmark(frame: 321, name: "Vocal pickup", kind: .vocal, state: .accepted, locked: true)
        let corrected = TrackArrangement(sections: [section], landmarks: [cue], musicalEnd: 9_000, rhythmicEnd: nil)
        var fresh = TrackArrangement(sections: [], landmarks: [], musicalEnd: 10_000, rhythmicEnd: nil)
        fresh.retainCorrections(from: corrected)
        XCTAssertEqual(fresh.sections.first?.name, "VERSE 2")
        XCTAssertEqual(fresh.landmarks.first?.frame, 321)
        XCTAssertEqual(try JSONDecoder().decode(TrackArrangement.self, from: JSONEncoder().encode(fresh)), fresh)
    }
    func testRoleColourWinsAndBehaviourIsFallback() {
        XCTAssertEqual(ArrangementSection(start: 0, end: 100, role: .verse, behaviour: .dropping).colourHex, 0x63A9FF)
        XCTAssertEqual(ArrangementSection(start: 0, end: 100, role: .unknown, behaviour: .dropping).colourHex, 0xFF78B5)
        XCTAssertEqual(ArrangementSection.displayColour(for: 0xF6AF69), 0xFF78B5)
        XCTAssertEqual(ArrangementSection.displayColour(for: 0xE9CC70), 0x889BFF)
    }
    func testSectionColourAndAutomaticCueChangeOnFirstBeatOfNewBar() throws {
        let analysis = AudioAnalysis(
            implementation: "fixture", configurationID: "fixture", contentSHA256: "fixture", sampleRate: rate,
            frameCount: 44_000, channelCount: 1, waveformFramesPerBin: 1000,
            waveform: (0..<44).map { .init(minimum: -0.5, maximum: 0.5, rms: $0 < 10 ? 0.18 : 0.55) },
            bpm: 120, beatAnchorFrame: 500, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        let arrangement = TrackArrangement.prepare(analysis: analysis)
        XCTAssertEqual(arrangement.sections.map(\.start), [0, 10_500])
        XCTAssertEqual(arrangement.section(at: 10_499)?.end, 10_500)
        XCTAssertNotEqual(arrangement.section(at: 10_499)?.colourHex, arrangement.section(at: 10_500)?.colourHex)
        let cues = SectionCueAllocator.allocate(sections: arrangement.sections, existing: [:], alreadyPrepared: false)
        XCTAssertEqual(cues[1]?.frame, 10_500)
        XCTAssertEqual(cues[1]?.sectionColour, arrangement.section(at: 10_500)?.colourHex)
    }
    func testOlderSectionColoursUseTheCurrentGridIncludingLockedSections() throws {
        let grid = try BeatGrid(bpm: 119.999, anchorFrame: 7905.0132, sampleRate: 44_100)
        let timing = BeatTiming(fixed: grid)
        let oldStart = 364_878.5902710315
        let fileEnd = 18_494_364.0
        let saved = TrackArrangement(sections: [
            .init(start: 0, end: oldStart, role: .intro),
            .init(start: oldStart, end: fileEnd, role: .instrumental, behaviour: .dropping, locked: true),
        ], landmarks: [], musicalEnd: fileEnd, rhythmicEnd: nil)

        let colours = try XCTUnwrap(saved.barAlignedPresentation(on: timing, fileEnd: fileEnd)).sections
        XCTAssertEqual(colours.map(\.start), [grid.anchorFrame, grid.frame(atBeat: 16)])
        XCTAssertEqual(colours.first?.end, colours.last?.start)
        XCTAssertEqual(colours.last?.end, fileEnd)
        XCTAssertEqual(saved.sections.last?.start, oldStart)
    }

    func testSectionColoursUseAdaptiveDownbeatsAndRemoveCollapsedRegions() throws {
        let fixed = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
        let map = BeatGridMap(anchors: [.init(beat: 0, frame: 100), .init(beat: 8, frame: 4_100),
                                        .init(beat: 16, frame: 9_700)], sampleRate: rate, downbeatOffset: 1)
        let timing = BeatTiming(fixed: fixed, adaptive: map)
        let downbeat = ArrangementLandmark(frame: 0, name: "First grid downbeat", kind: .downbeat)
        let saved = TrackArrangement(sections: [
            .init(start: 0, end: 4_950, role: .instrumental),
            .init(start: 4_950, end: 5_240, role: .bridge),
            .init(start: 5_240, end: 12_000, role: .instrumental),
        ], landmarks: [downbeat], musicalEnd: 12_000, rhythmicEnd: nil)

        let presented = try XCTUnwrap(saved.barAlignedPresentation(on: timing, fileEnd: 12_000))
        let colours = presented.sections
        XCTAssertEqual(colours.map(\.start), [600, 4_800])
        XCTAssertEqual(presented.landmarks.map(\.frame), [600])
        XCTAssertEqual(colours.first?.end, colours.last?.start)
        XCTAssertNotEqual(colours.first?.colourHex, colours.last?.colourHex)
    }
    func testSectionColoursRetainGapsAndReuseCollapsedBoundaries() throws {
        let timing = BeatTiming(fixed: try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate))
        let saved = TrackArrangement(sections: [
            .init(start: 0, end: 3_900, role: .intro),
            .init(start: 6_200, end: 7_850, role: .verse, locked: true),
            .init(start: 7_850, end: 8_100, role: .bridge),
            .init(start: 8_100, end: 10_012, role: .chorus),
        ], landmarks: [], musicalEnd: 12_000, rhythmicEnd: nil)

        let colours = try XCTUnwrap(saved.barAlignedPresentation(on: timing, fileEnd: 12_000)).sections
        XCTAssertEqual(colours.map(\.start), [0, 6_000, 8_000])
        XCTAssertEqual(colours.map(\.end), [4_000, 8_000, 10_000])
        XCTAssertEqual(colours.map(\.id), [saved.sections[0].id, saved.sections[1].id, saved.sections[3].id])
        XCTAssertTrue(colours[1].locked)
    }
    func testNoSilentBreakdownIsMistakenForTrackEnding() {
        let bins = (0..<100).map { i in WaveformBin(minimum: -0.5, maximum: 0.5, rms: i > 30 && i < 60 ? 0 : 0.3) }
        let analysis = AudioAnalysis(
            implementation: "test", configurationID: "test", contentSHA256: "test", sampleRate: rate,
            frameCount: 100_000, channelCount: 1, waveformFramesPerBin: 1000, waveform: bins, bpm: 120,
            beatAnchorFrame: 0, tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        let arrangement = TrackArrangement.prepare(analysis: analysis)
        XCTAssertEqual(arrangement.musicalEnd, 100_000)
        XCTAssertFalse(arrangement.sections.contains { $0.role == .chorus || $0.role == .verse })
        XCTAssertFalse(arrangement.landmarks.contains { $0.kind == .vocal })
    }
}
