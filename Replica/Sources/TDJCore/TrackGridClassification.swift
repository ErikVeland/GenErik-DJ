import Foundation

/// Evidence about the audio, separate from the grid currently selected for playback.
public struct TrackGridClassification: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case fixed = "Fixed grid"
        case flexRecommended = "Review Flex Grid"
        case flexAccepted = "Flex Grid accepted"
        case needsEvidence = "Grid needs evidence"
    }

    public let kind: Kind
    public let detail: String

    public static let unanalysed = Self(kind: .needsEvidence, detail: "No matching full-track analysis.")

    /// Does not modify grid selection, preparation or analysis. A saved fixed grid alone is not evidence.
    public init(track: Track) {
        let analysis = track.analysis
        let preparation = track.preparation
        let selection = preparation.gridMode == .fixed ? "Fixed grid selected."
            : preparation.gridLocked ? "Saved grid is locked."
            : preparation.gridWasEditedByUser == true || preparation.gridIsManual ? "Saved grid retained." : ""
        func description(_ text: String) -> String {
            selection.isEmpty ? text : text + " " + selection
        }
        guard track.nativeSourceNeedsAnalysis != true else {
            self.init(kind: .needsEvidence, detail: description("Audio identity needs analysis."))
            return
        }
        if track.grid != nil, let map = track.adaptiveMap, let metrics = MapMetrics(map), metrics.isVariable {
            let accepted = preparation.gridMode == .adaptive || preparation.gridWasEditedByUser == true
            self.init(kind: accepted ? .flexAccepted : .needsEvidence,
                      detail: description(metrics.summary + (accepted
                        ? " Saved map; not proof of musical accuracy." : " Saved variable map; acceptance not recorded.")))
            return
        }
        guard let deep = analysis.deepBeatAnalysis ?? analysis.acceptedDeepBeatAnalysis,
              deep.profile == .current, (try? deep.validate(matching: analysis)) != nil else {
            self.init(kind: .needsEvidence, detail: description("No matching current full-track analysis."))
            return
        }
        if let adaptive = deep.adaptiveCandidate, let metrics = MapMetrics(adaptive.map), metrics.isVariable {
            let coverage = metrics.spanFrames / Double(analysis.frameCount)
            let fixedFits = deep.candidate?.hasStrongEvidence == true
            let conflicting = fixedFits && metrics.sustainedDrift
            if fixedFits && !conflicting, let candidate = deep.candidate {
                self.init(kind: .fixed, detail: description(Self.fixedDetail(candidate)))
                return
            }
            let detail = metrics.summary + String(
                format: " %.0f%% time span; %.0f%% bar agreement; %.1f ms map fit.",
                coverage * 100, adaptive.barConsistency * 100, adaptive.compressionErrorMilliseconds)
            self.init(kind: coverage >= 0.8 && !conflicting ? .flexRecommended : .needsEvidence,
                      detail: description(detail + (conflicting ? " Conflicts with a strong fixed fit; review both." : coverage >= 0.8 ? " Review before use." : " Partial timing coverage.")))
            return
        }
        // An older first-pass map can be a fixed review map or a weak variable proposal.
        // Do not label either as an accepted Flex Grid, or ignore a conflicting proposal.
        if let pending = analysis.adaptiveCandidate,
           (try? pending.validate(frameCount: analysis.frameCount)) != nil,
           pending.sampleRate == analysis.sampleRate,
           let metrics = MapMetrics(pending), metrics.isVariable {
            self.init(kind: .needsEvidence, detail: description(metrics.summary + " First-pass proposal needs corroboration."))
            return
        }
        if let candidate = deep.candidate, candidate.hasStrongEvidence {
            self.init(kind: .fixed, detail: description(Self.fixedDetail(candidate)))
        } else if let candidate = deep.candidate {
            self.init(kind: .needsEvidence, detail: description(String(
                format: "Weak fixed fit: %.0f%% beats; %.0f%% bars; %.1f ms residual.",
                candidate.beatAgreement * 100, candidate.barAgreement * 100, candidate.residualMilliseconds)))
        } else {
            self.init(kind: .needsEvidence, detail: description("No reliable fixed or Flex Grid fit. Check meter and tempo changes."))
        }
    }

    private static func fixedDetail(_ candidate: DeepBeatCandidate) -> String {
        String(format: "%.2f BPM; %.0f%% beats; %.0f%% bars; %.1f ms residual. Constant-tempo evidence; saved grid not changed.",
               candidate.bpm, candidate.beatAgreement * 100, candidate.barAgreement * 100,
               candidate.residualMilliseconds)
    }

    private init(kind: Kind, detail: String) {
        self.kind = kind
        self.detail = detail
    }

    private struct MapMetrics {
        let minimumBPM: Double
        let maximumBPM: Double
        let driftMilliseconds: Double
        let spanFrames: Double
        let sustainedDrift: Bool

        init?(_ map: BeatGridMap) {
            guard let first = map.anchors.first, let last = map.anchors.last,
                  last.beat > first.beat, last.frame > first.frame, map.sampleRate > 0 else { return nil }
            spanFrames = last.frame - first.frame
            let framesPerBeat = spanFrames / (last.beat - first.beat)
            let rates = zip(map.anchors, map.anchors.dropFirst()).map { pair in
                60 * map.sampleRate * (pair.1.beat - pair.0.beat) / (pair.1.frame - pair.0.frame)
            }
            guard let minimum = rates.min(), let maximum = rates.max(),
                  minimum.isFinite, maximum.isFinite, minimum > 0 else { return nil }
            minimumBPM = minimum
            maximumBPM = maximum
            let deviations = map.anchors.map {
                ($0.frame - first.frame - ($0.beat - first.beat) * framesPerBeat) / map.sampleRate * 1000
            }
            driftMilliseconds = deviations.map(abs).max() ?? 0
            // Reject a conflict caused only by a few isolated detector or compression errors.
            let driftSpan = (1..<map.anchors.count).reduce(0.0) { total, index in
                let previous = deviations[index - 1], current = deviations[index]
                let sameSide = previous.sign == current.sign
                return total + (sameSide && min(abs(previous), abs(current)) >= 50
                    ? map.anchors[index].frame - map.anchors[index - 1].frame : 0)
            }
            sustainedDrift = driftSpan / (last.frame - first.frame) >= 0.05
        }

        // The map must differ materially from a constant-tempo line. Tiny variation or
        // a two-anchor constant review map cannot establish variable-tempo evidence.
        var isVariable: Bool { maximumBPM / minimumBPM >= 1.01 && driftMilliseconds >= 25 }
        var summary: String {
            String(format: "%.1f–%.1f BPM; %.0f ms drift from constant tempo.",
                   minimumBPM, maximumBPM, driftMilliseconds)
        }
    }
}
