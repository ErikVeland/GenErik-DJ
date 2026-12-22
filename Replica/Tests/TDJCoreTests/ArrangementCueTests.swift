import XCTest

import TDJCore

final class ArrangementCueTests: XCTestCase {
    private func timeline(
        _ arrangement: TrackArrangement, frame: Double = 0, reliable: Bool = true,
        timing: BeatTiming? = nil, rate: Double = 1, loopEnd: Double? = nil,
        continuingFrame: Double? = nil, slip: Bool = false
    ) throws -> ArrangementCueTimeline {
        arrangement.cueTimeline(
            frame: frame, continuingFrame: continuingFrame, fileEnd: 40_000, sampleRate: 1000,
            timing: try timing ?? BeatTiming(fixed: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 1000)),
            reliableGrid: reliable, rate: rate, loopEnd: loopEnd, slip: slip)
    }
    private func arrangement(_ marks: [ArrangementLandmark] = []) -> TrackArrangement {
        .init(sections: [], landmarks: marks, musicalEnd: 38_000, rhythmicEnd: nil)
    }
    func testPickupKeepsItsExactPositionAndBeatDistance() throws {
        let value = try timeline(
            arrangement([
                .init(frame: 1200, name: "Pickup", kind: .vocal, state: .accepted)
            ]))
        XCTAssertEqual(value.next?.frame, 1200)
        XCTAssertEqual(value.next?.beatsAway, 2.4)
        XCTAssertNil(value.next?.remainingBeatMarks)
        XCTAssertEqual(value.next?.distance, "3 beats")
        XCTAssertFalse(try XCTUnwrap(value.next).estimated)
    }
    func testMissingGridUsesSecondsAndNeverShowsBeatMarks() throws {
        let value = try timeline(arrangement([.init(frame: 1200, name: "Voice", kind: .vocal)]), reliable: false)
        XCTAssertNil(value.next?.beatsAway)
        XCTAssertNil(value.next?.remainingBeatMarks)
        XCTAssertEqual(value.next?.distance, "≈2 s")
    }
    func testAdaptiveTimingCountsActualBeatsAndRateOnlyChangesSeconds() throws {
        let fixed = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 1000)
        let map = BeatGridMap(
            anchors: [.init(beat: 0, frame: 0), .init(beat: 16, frame: 8000), .init(beat: 32, frame: 24000)],
            sampleRate: 1000)
        let value = try timeline(
            arrangement([.init(frame: 24000, name: "Return", kind: .mainReturn)]), frame: 8000,
            timing: BeatTiming(fixed: fixed, adaptive: map), rate: 2)
        XCTAssertEqual(value.next?.beatsAway, 16)
        XCTAssertEqual(value.next?.secondsAway, 8)
        XCTAssertEqual(value.next?.distance, "≈4 bars")
    }
    func testLoopHoldsFutureCueWithoutHidingItsSavedPosition() throws {
        let value = try timeline(
            arrangement([.init(frame: 6000, name: "Return", kind: .mainReturn)]), frame: 1500, loopEnd: 4000)
        XCTAssertEqual(value.next?.frame, 6000)
        XCTAssertEqual(value.next?.distance, "After loop")
        XCTAssertNil(value.next?.remainingBeatMarks)
        XCTAssertTrue(value.ending.heldByLoop)
    }
    func testSlipUsesAudiblePositionForCuesAndContinuingPositionForEnding() throws {
        let value = try timeline(
            arrangement([.init(frame: 6000, name: "Return", kind: .mainReturn)]), frame: 1500, loopEnd: 4000,
            continuingFrame: 34000, slip: true)
        XCTAssertEqual(value.next?.frame, 6000)
        XCTAssertTrue(try XCTUnwrap(value.next).heldByLoop)
        XCTAssertFalse(value.ending.heldByLoop)
        XCTAssertEqual(value.ending.beatsAway, 8)
        XCTAssertTrue(value.slip)
    }
    func testActiveRibbonSurvivesWhenItsStartIsBehindThePlayhead() throws {
        let value = try timeline(
            arrangement([
                .init(frame: 1000, end: 7000, name: "Verse vocal", kind: .vocal, state: .accepted),
                .init(frame: 9000, name: "Return", kind: .mainReturn),
            ]), frame: 4000)
        XCTAssertEqual(value.region?.kind, .vocal)
        XCTAssertEqual(value.region?.frame, 1000)
        XCTAssertEqual(value.region?.end, 7000)
        XCTAssertEqual(value.next?.frame, 9000)
        XCTAssertNil(
            try timeline(arrangement([.init(frame: 1000, end: 7000, name: "Vocal", kind: .vocal)]), frame: 7000).region)
    }
    func testDismissedCuesAndDownbeatSuggestionsDoNotCompeteForAttention() throws {
        let value = try timeline(
            arrangement([
                .init(frame: 100, name: "Beat", kind: .downbeat),
                .init(frame: 200, name: "Wrong vocal", kind: .vocal, state: .dismissed),
                .init(frame: 3000, name: "Break", kind: .breakdown),
            ]))
        XCTAssertEqual(value.next?.kind, .breakdown)
        XCTAssertTrue(try XCTUnwrap(value.next).estimated)
    }
    func testReverseHidesApproachingCueAndPauseKeepsFiniteDistance() throws {
        let value = arrangement([.init(frame: 2000, name: "Vocal", kind: .vocal)])
        XCTAssertNil(try timeline(value, rate: -1).next)
        XCTAssertTrue(try timeline(value, rate: -1).reverse)
        XCTAssertEqual(try timeline(value, rate: 0).next?.secondsAway, 2)
    }
    func testDrumEndingTakesPriorityAtTheSameBoundaryAndTailStaysExplicit() throws {
        var value = TrackArrangement(
            sections: [.init(start: 10000, end: 20000, role: .outro)], landmarks: [],
            musicalEnd: 20000, rhythmicEnd: 10000)
        XCTAssertEqual(try timeline(value).next?.kind, .drumsEnd)
        XCTAssertTrue(try timeline(value).ending.estimated)
        value.endIsEstimated = false
        XCTAssertFalse(try timeline(value, frame: 12000).ending.estimated)
        XCTAssertTrue(try timeline(value, frame: 20000).tail)
        XCTAssertTrue(try timeline(value, frame: 40000).ended)
    }
    func testSectionRolesDoNotInventVocalOrMixWindows() throws {
        let value = TrackArrangement(
            sections: [.init(start: 0, end: 8000, role: .verse), .init(start: 8000, end: 16000, role: .instrumental)],
            landmarks: [], musicalEnd: 16000, rhythmicEnd: nil)
        let result = try timeline(value)
        XCTAssertNil(result.region)
        XCTAssertEqual(result.next?.kind, .section)
        XCTAssertNil(result.next?.end)
    }
    func testAcceptedSectionWinsOverAnEstimatedLandmarkAtTheSamePosition() throws {
        let value = TrackArrangement(
            sections: [.init(start: 8000, end: 16000, role: .chorus, name: "My chorus", locked: true)],
            landmarks: [.init(frame: 8000, name: "Possible drop", kind: .arrival)],
            musicalEnd: 16000, rhythmicEnd: nil)
        let result = try timeline(value)
        XCTAssertEqual(result.next?.label, "My chorus")
        XCTAssertEqual(result.next?.estimated, false)
    }
    func testAcceptedCueWithinOneFrameWinsAndTheVocalRegionSurvivesReverse() throws {
        let value = TrackArrangement(
            sections: [.init(start: 8000, end: 16000, role: .chorus)],
            landmarks: [
                .init(frame: 1000, end: 7000, name: "Mix", kind: .mixIn, state: .accepted),
                .init(frame: 2000, end: 6000, name: "Vocal", kind: .vocal, state: .accepted),
                .init(frame: 8001, name: "Breakdown", kind: .breakdown, state: .accepted),
                .init(frame: 8001, name: "Estimated return", kind: .mainReturn),
            ], musicalEnd: 16000, rhythmicEnd: nil)
        let forward = try timeline(value, frame: 4000)
        XCTAssertEqual(forward.next?.kind, .breakdown)
        XCTAssertEqual(forward.next?.frame, 8001)
        XCTAssertEqual(forward.region?.kind, .vocal)
        XCTAssertEqual(forward.region?.frame, 2000)
        XCTAssertFalse(try XCTUnwrap(forward.region).estimated)
        let reverse = try timeline(value, frame: 4000, rate: -1)
        XCTAssertNil(reverse.next)
        XCTAssertEqual(reverse.region?.frame, forward.region?.frame)
        XCTAssertEqual(reverse.region?.end, forward.region?.end)
    }
    func testBeatMarksCountDownOnlyToAnAlignedEntry() throws {
        let value = arrangement([.init(frame: 6000, name: "Vocal", kind: .vocal, state: .accepted)])
        XCTAssertEqual(try timeline(value, frame: 4000).next?.remainingBeatMarks, 4)
        XCTAssertEqual(try timeline(value, frame: 4500).next?.remainingBeatMarks, 3)
        XCTAssertEqual(try timeline(value, frame: 5500).next?.remainingBeatMarks, 1)
        XCTAssertNil(try timeline(value, frame: 6000).next?.remainingBeatMarks)
    }
    func testBeatAlignmentUsesTheAdaptiveMap() throws {
        let fixed = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 1000)
        let map = BeatGridMap(
            anchors: [.init(beat: 0, frame: 0), .init(beat: 16, frame: 8000), .init(beat: 32, frame: 24000)],
            sampleRate: 1000)
        let timing = BeatTiming(fixed: fixed, adaptive: map)
        let aligned = try timeline(
            arrangement([.init(frame: 22000, name: "Entry", kind: .vocal)]), frame: 20000, timing: timing)
        let pickup = try timeline(
            arrangement([.init(frame: 22500, name: "Pickup", kind: .vocal)]), frame: 20000, timing: timing)
        XCTAssertEqual(aligned.next?.remainingBeatMarks, 2)
        XCTAssertNil(pickup.next?.remainingBeatMarks)
        XCTAssertEqual(pickup.next?.frame, 22500)
    }
    func testBeatAlignmentAllowsOnlySampleRounding() throws {
        let rounded = try timeline(arrangement([.init(frame: 6000.75, name: "Entry", kind: .vocal)]), frame: 4500)
        let between = try timeline(arrangement([.init(frame: 6001.25, name: "Pickup", kind: .vocal)]), frame: 4500)
        XCTAssertNotNil(rounded.next?.remainingBeatMarks)
        XCTAssertNil(between.next?.remainingBeatMarks)
    }

    func testIndexedViewportKeepsSectionGapsAndExclusiveEnds() {
        let sections: [ArrangementSection] = [
            .init(start: 0, end: 4, role: .intro),
            .init(start: 7, end: 10, role: .verse),
            .init(start: 10, end: 12, role: .chorus),
        ]
        let readout = ArrangementReadout(.init(sections: sections, landmarks: [], musicalEnd: 12, rhythmicEnd: nil))
        XCTAssertEqual(readout.section(at: 3.999), sections[0])
        XCTAssertNil(readout.section(at: 4))
        XCTAssertEqual(readout.section(at: 10), sections[2])
        XCTAssertNil(readout.section(at: 12))
        XCTAssertTrue(readout.sections(overlapping: 4, span: 3).isEmpty)
        XCTAssertEqual(Array(readout.sections(overlapping: 3, span: 7)), Array(sections.prefix(2)))
        XCTAssertEqual(Array(readout.sections(overlapping: 10, span: 5)), [sections[2]])

        let overlapping = [sections[0], .init(start: 3, end: 7, role: .bridge), sections[1]]
        let fallback = ArrangementReadout(.init(sections: overlapping, landmarks: [], musicalEnd: 12, rhythmicEnd: nil))
        XCTAssertEqual(fallback.section(at: 3.5), sections[0])
        XCTAssertEqual(Array(fallback.sections(overlapping: 3, span: 1)), overlapping)
    }

    func testIndexedReadoutKeepsCuePriorityAndFallsBackForUnorderedSections() throws {
        let sections: [ArrangementSection] = [
            .init(start: 0, end: 4_000, role: .intro),
            .init(start: 4_000, end: 4_000.5, role: .verse),
            .init(start: 4_000.5, end: 4_001, role: .chorus, locked: true),
            .init(start: 4_001, end: 5_000, behaviour: .dropping, locked: true),
            .init(start: 6_000, end: 12_000, role: .outro),
        ]
        let timing = BeatTiming(fixed: try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 1000))
        for order in [sections, [sections[3], sections[0], sections[2], sections[1], sections[4]]] {
            let arrangement = TrackArrangement(
                sections: order, landmarks: [.init(frame: 4_001.5, end: 8_000, name: "Vocal", kind: .vocal, state: .accepted)],
                musicalEnd: 12_000, rhythmicEnd: 9_000)
            let indexed = ArrangementReadout(arrangement)
            for frame in [0, 3_998, 3_999, 4_000, 4_000.5, 4_001, 4_001.5, 5_000, 8_000, 12_000] {
                for rate in [-1.0, 1.0] {
                    let baseline = try timeline(arrangement, frame: frame, timing: timing, rate: rate)
                    let result = indexed.cueTimeline(
                        frame: frame, fileEnd: 40_000, sampleRate: 1000,
                        timing: timing, reliableGrid: true, rate: rate)
                    XCTAssertEqual(result.currentLabel, baseline.currentLabel)
                    XCTAssertEqual(result.next?.kind, baseline.next?.kind)
                    XCTAssertEqual(result.next?.frame, baseline.next?.frame)
                    XCTAssertEqual(result.next?.estimated, baseline.next?.estimated)
                    XCTAssertEqual(result.region?.frame, baseline.region?.frame)
                }
            }
        }
    }
}
