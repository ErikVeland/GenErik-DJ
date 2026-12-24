import Foundation
import Testing

@testable import TDJCore

private func gridEvidenceTrack() throws -> Track {
    var track = try syntheticTrack("a", bpm: 120)
    track.analysis = track.analysis.replacingWaveform([], configurationID: "test",
                                                      frameCount: 4_410_000, decodedFrames: nil)
    return track
}

private func gridEvidenceDeep(_ track: Track, candidate: DeepBeatCandidate? = nil,
                              adaptive: DeepAdaptiveBeatCandidate? = nil) -> DeepBeatAnalysis {
    DeepBeatAnalysis(audio: .init(track.analysis), profile: .current, coveredFrames: track.analysis.frameCount,
        windowCount: BeatThisWindows.starts(frameCount: BeatThisWindows.frameCount(track.analysis)).count,
        candidate: candidate, adaptiveCandidate: adaptive)
}

private func gridEvidenceMap() -> BeatGridMap {
    BeatGridMap(anchors: [.init(beat: 0, frame: 0), .init(beat: 80, frame: 1_650_000),
                          .init(beat: 180, frame: 4_200_000)], sampleRate: 44_100)
}

@Test func gridEvidenceDoesNotTreatSavedFixedGridAsAnalysis() throws {
    var track = try gridEvidenceTrack()
    track.preparation.gridIsManual = true
    track.preparation.gridMode = .fixed
    let before = track
    #expect(TrackGridClassification(track: track).kind == .needsEvidence)
    #expect(track == before)
    #expect(TrackGridClassification(track: track).detail.contains("Fixed grid selected"))
}

@Test func gridEvidenceDistinguishesStrongWeakAndStaleEvidence() throws {
    var track = try gridEvidenceTrack()
    let good = DeepBeatCandidate(.init(bpm: 120, firstBar: 0, beatAgreement: 0.99,
                                      barAgreement: 0.95, residualMilliseconds: 8))
    track.analysis.deepBeatAnalysis = gridEvidenceDeep(track, candidate: good)
    #expect(TrackGridClassification(track: track).kind == .fixed)
    let weak = DeepBeatCandidate(.init(bpm: 120, firstBar: 0, beatAgreement: 0.98,
                                      barAgreement: 0.70, residualMilliseconds: 9))
    track.analysis.deepBeatAnalysis = gridEvidenceDeep(track, candidate: weak)
    #expect(TrackGridClassification(track: track).kind == .needsEvidence)
    track.analysis.deepBeatAnalysis = gridEvidenceDeep(track, candidate: good)
    track.nativeSourceNeedsAnalysis = true
    #expect(TrackGridClassification(track: track).kind == .needsEvidence)
    track.nativeSourceNeedsAnalysis = nil
    var another = try syntheticTrack("b", bpm: 120)
    another.analysis.deepBeatAnalysis = track.analysis.deepBeatAnalysis
    #expect(TrackGridClassification(track: another).kind == .needsEvidence)
}

@Test func gridEvidenceRecommendsOnlyReviewableVariableMapAndKeepsManualGrid() throws {
    var track = try gridEvidenceTrack()
    let map = gridEvidenceMap()
    track.preparation.gridIsManual = true
    track.preparation.gridMode = .fixed
    track.analysis.deepBeatAnalysis = gridEvidenceDeep(track, adaptive: .init(
        map: map, observedBeatCount: 181, barConsistency: 0.98, compressionErrorMilliseconds: 7))
    let before = track
    #expect(TrackGridClassification(track: track).kind == .flexRecommended)
    #expect(track == before)
    #expect(TrackGridClassification(track: track).detail.contains("Fixed grid selected"))
    try track.preparation.acceptAdaptive(map, frameCount: track.analysis.frameCount)
    #expect(TrackGridClassification(track: track).kind == .flexAccepted)
    track.preparation.gridMode = .automatic
    #expect(TrackGridClassification(track: track).kind == .needsEvidence)
    track.preparation.gridMode = .fixed
    #expect(TrackGridClassification(track: track).kind == .flexRecommended)
}

@Test func gridEvidenceNeverTreatsConstantReviewMapAsFlex() throws {
    var track = try gridEvidenceTrack()
    let constant = BeatGridMap(anchors: [.init(beat: 0, frame: 0), .init(beat: 1, frame: 22_050)],
                               sampleRate: 44_100)
    try track.preparation.acceptAdaptive(constant, frameCount: track.analysis.frameCount)
    track.analysis.adaptiveCandidate = constant
    #expect(TrackGridClassification(track: track).kind == .needsEvidence)
}

@Test func gridEvidenceDoesNotPromotePartialOrConflictingMap() throws {
    var track = try gridEvidenceTrack()
    let candidate = DeepBeatCandidate(.init(bpm: 120, firstBar: 0, beatAgreement: 0.99,
                                           barAgreement: 0.95, residualMilliseconds: 8))
    let conflict = BeatGridMap(anchors: [
        .init(beat: 0, frame: 0), .init(beat: 55, frame: 1_050_000),
        .init(beat: 110, frame: 2_150_000), .init(beat: 180, frame: 4_200_000)], sampleRate: 44_100)
    track.analysis.deepBeatAnalysis = gridEvidenceDeep(track, candidate: candidate, adaptive: .init(
        map: conflict, observedBeatCount: 181, barConsistency: 0.98, compressionErrorMilliseconds: 7))
    #expect(TrackGridClassification(track: track).kind == .needsEvidence)
    let short = BeatGridMap(anchors: [.init(beat: 0, frame: 0), .init(beat: 40, frame: 800_000),
                                    .init(beat: 80, frame: 1_800_000)], sampleRate: 44_100)
    track.analysis.deepBeatAnalysis = gridEvidenceDeep(track, adaptive: .init(
        map: short, observedBeatCount: 81, barConsistency: 0.98, compressionErrorMilliseconds: 7))
    #expect(TrackGridClassification(track: track).kind == .needsEvidence)
}
