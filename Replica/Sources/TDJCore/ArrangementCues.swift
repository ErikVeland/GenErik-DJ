import Foundation

/**
 * Describes musical context without prescribing a performance action.
 */
public enum ArrangementCueKind: Equatable, Sendable {
    case section, build, drop, breakdown, vocal, mixIn, mixOut, drumsEnd, musicEnd

    fileprivate var priority: Int {
        switch self {
        case .musicEnd, .drumsEnd: 5
        case .vocal: 4
        case .drop: 3
        case .breakdown: 2
        case .mixIn, .mixOut: 1
        case .section, .build: 0
        }
    }
}

/**
 * Keeps a cue on its saved source position, including pickups and estimated boundaries.
 */
public struct ArrangementCue: Sendable {
    public var kind: ArrangementCueKind
    public var label: String
    public var frame: Double
    public var end: Double?
    public var estimated: Bool
    public var beatsAway: Double?
    public var beatAligned: Bool
    public var secondsAway: Double
    public var heldByLoop: Bool

    public var distance: String {
        if heldByLoop { return "After loop" }
        let prefix = estimated ? "≈" : ""
        if let beatsAway {
            if beatsAway <= 4 {
                let beats = Int(ceil(max(0, beatsAway)))
                return "\(prefix)\(beats) \(beats == 1 ? "beat" : "beats")"
            }
            return "\(prefix)\(Int(ceil(beatsAway / 4))) bars"
        }
        return "\(prefix)\(Int(ceil(max(0, secondsAway)))) s"
    }

    public var emphasis: Double {
        if heldByLoop { return 0.3 }
        let distance = beatsAway.map { $0 / 4 } ?? secondsAway / 2
        return distance <= 4 ? 0.9 : distance <= 8 ? 0.65 : 0.35
    }

    public var remainingBeatMarks: Int? {
        guard !heldByLoop, beatAligned, let beatsAway, beatsAway > 0, beatsAway <= 4 else { return nil }
        return Int(ceil(beatsAway))
    }
}

/**
 * Selects one upcoming cue and one active region from prepared structure.
 */
public struct ArrangementCueTimeline: Sendable {
    public var currentLabel: String
    public var currentKind: ArrangementCueKind
    public var next: ArrangementCue?
    public var region: ArrangementCue?
    public var ending: ArrangementCue
    public var reverse: Bool
    public var tail: Bool
    public var ended: Bool
    public var slip: Bool
}

/**
 * Reuses the order of a prepared arrangement for live section lookups.
 */
package struct ArrangementReadout: Sendable {
    package let arrangement: TrackArrangement
    private let ordered: Bool

    package init(_ arrangement: TrackArrangement) {
        self.arrangement = arrangement
        var previousEnd = -Double.infinity
        ordered = arrangement.sections.allSatisfy { section in
            guard section.start.isFinite, section.end.isFinite, section.start >= previousEnd,
                section.end > section.start
            else { return false }
            previousEnd = section.end
            return true
        }
    }

    package init(unindexed arrangement: TrackArrangement) {
        self.arrangement = arrangement
        ordered = false
    }

    private func firstSectionIndex(where predicate: (ArrangementSection) -> Bool) -> Int {
        let sections = arrangement.sections
        var lower = 0
        var upper = sections.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if predicate(sections[middle]) {
                upper = middle
            } else {
                lower = middle + 1
            }
        }
        return lower
    }

    package func section(at frame: Double) -> ArrangementSection? {
        guard ordered, frame.isFinite else { return arrangement.section(at: frame) }
        let index = firstSectionIndex { $0.end > frame }
        let sections = arrangement.sections
        guard index < sections.endIndex, sections[index].start <= frame else { return nil }
        return sections[index]
    }

    package func sections(overlapping viewportStart: Double, span: Double) -> ArraySlice<ArrangementSection> {
        guard ordered, viewportStart.isFinite, span.isFinite, span > 0 else { return arrangement.sections[...] }
        let first = firstSectionIndex { $0.end > viewportStart }
        let end = firstSectionIndex { $0.start - viewportStart >= span }
        return arrangement.sections[first..<end]
    }

    private func upcomingSections(after frame: Double) -> ArraySlice<ArrangementSection> {
        guard ordered, frame.isFinite else { return arrangement.sections[...] }
        let index = firstSectionIndex { $0.start > frame }
        return arrangement.sections[index...]
    }
}

extension TrackArrangement {
    /**
     * Reads transport position only. This policy does not schedule analysis or change playback.
     */
    public func cueTimeline(
        frame: Double, continuingFrame: Double? = nil, fileEnd: Double, sampleRate: Double,
        timing: BeatTiming?, reliableGrid: Bool, rate: Double, loopEnd: Double? = nil, slip: Bool = false
    ) -> ArrangementCueTimeline {
        ArrangementReadout(unindexed: self).cueTimeline(
            frame: frame, continuingFrame: continuingFrame, fileEnd: fileEnd, sampleRate: sampleRate,
            timing: timing, reliableGrid: reliableGrid, rate: rate, loopEnd: loopEnd, slip: slip)
    }
}

extension ArrangementReadout {
    package func cueTimeline(
        frame: Double, continuingFrame: Double? = nil, fileEnd: Double, sampleRate: Double,
        timing: BeatTiming?, reliableGrid: Bool, rate: Double, loopEnd: Double? = nil, slip: Bool = false
    ) -> ArrangementCueTimeline {
        let current = section(at: frame)
        let landmarks = arrangement.landmarks
        let musicalEnd = arrangement.musicalEnd
        let rhythmicEnd = arrangement.rhythmicEnd
        let endIsEstimated = arrangement.endIsEstimated
        let grid = reliableGrid ? timing : nil
        let speed = abs(rate) > 0.0001 ? abs(rate) : 1
        func cue(
            kind: ArrangementCueKind, label: String, at target: Double, end: Double? = nil,
            estimated: Bool, position: Double? = nil
        ) -> ArrangementCue {
            let position = position ?? frame
            return ArrangementCue(
                kind: kind, label: label, frame: target, end: end, estimated: estimated,
                beatsAway: grid.map { max(0, $0.beat(atFrame: target) - $0.beat(atFrame: position)) },
                beatAligned: grid.map {
                    abs($0.frame(atBeat: $0.beat(atFrame: target).rounded()) - target) <= 1
                } ?? false,
                secondsAway: max(0, target - position) / max(1, sampleRate) / speed,
                heldByLoop: loopEnd.map { target >= $0 } ?? false)
        }
        let endPosition = slip ? continuingFrame ?? frame : frame
        let drumsFirst = rhythmicEnd.map { $0 > endPosition && $0 < musicalEnd } ?? false
        let endFrame = drumsFirst ? rhythmicEnd! : musicalEnd
        let endKind: ArrangementCueKind = drumsFirst ? .drumsEnd : .musicEnd
        let acceptedEnd = landmarks.contains {
            $0.kind == (drumsFirst ? .rhythmicEnd : .musicalEnd) && $0.state != .dismissed
                && ($0.locked || $0.state == .accepted) && abs($0.frame - endFrame) < 1
        }
        var ending = cue(
            kind: endKind, label: drumsFirst ? "Drums end" : "Music end", at: endFrame,
            estimated: drumsFirst ? !acceptedEnd : endIsEstimated, position: endPosition)
        if slip { ending.heldByLoop = false }

        var next: ArrangementCue?
        var region: ArrangementLandmark?
        func consider(
            kind: ArrangementCueKind, label: @autoclosure () -> String, at target: Double,
            end: Double? = nil, estimated: Bool
        ) {
            guard target > frame + 1, rate >= 0 else { return }
            if let previous = next, target >= previous.frame - 1 {
                guard abs(target - previous.frame) <= 1,
                    previous.estimated && !estimated
                        || previous.estimated == estimated && kind.priority > previous.kind.priority
                else { return }
            }
            next = cue(kind: kind, label: label(), at: target, end: end, estimated: estimated)
        }
        for section in upcomingSections(after: frame + 1) where section.start > frame + 1 {
            if ordered, let next, section.start - next.frame > 1 { break }
            guard section.role != .unknown || section.behaviour != .sustaining || !section.name.isEmpty else {
                continue
            }
            consider(kind: section.cueKind, label: section.cueLabel, at: section.start, estimated: !section.locked)
        }
        for landmark in landmarks where landmark.state != .dismissed && landmark.kind != .downbeat {
            consider(kind: landmark.kind.cueKind, label: landmark.cueLabel, at: landmark.frame, end: landmark.end,
                     estimated: !landmark.locked && landmark.state != .accepted)
            if let end = landmark.end, landmark.frame <= frame, end > frame,
                region == nil || landmark.kind == .vocal
            {
                region = landmark
            }
        }
        if let rhythmicEnd, rhythmicEnd > frame, rhythmicEnd < musicalEnd {
            consider(kind: .drumsEnd, label: "Drums end", at: rhythmicEnd, estimated: !landmarks.contains {
                $0.kind == .rhythmicEnd && $0.state != .dismissed && ($0.locked || $0.state == .accepted)
            })
        }
        consider(kind: .musicEnd, label: "Music end", at: musicalEnd, estimated: endIsEstimated)
        let activeRegion = region.map {
            cue(kind: $0.kind.cueKind, label: $0.cueLabel, at: $0.frame, end: $0.end,
                estimated: !$0.locked && $0.state != .accepted)
        }
        return ArrangementCueTimeline(
            currentLabel: current?.cueLabel ?? "", currentKind: current?.cueKind ?? .section,
            next: next, region: activeRegion, ending: ending, reverse: rate < 0,
            tail: endPosition >= musicalEnd && endPosition < fileEnd, ended: endPosition >= fileEnd, slip: slip)
    }
}

extension ArrangementSection {
    var cueKind: ArrangementCueKind {
        switch behaviour {
        case .building: .build
        case .dropping: .drop
        case .breakingDown: .breakdown
        default: .section
        }
    }
    var cueLabel: String {
        if !name.isEmpty { return name }
        switch behaviour {
        case .building: return "Build"
        case .dropping: return "Drop"
        case .breakingDown: return "Breakdown"
        default:
            return role == .unknown ? "Section" : role == .preChorus ? "Pre-chorus" : role.rawValue.capitalized
        }
    }
}

extension ArrangementLandmarkKind {
    var cueKind: ArrangementCueKind {
        switch self {
        case .vocal: .vocal
        case .arrival, .mainReturn: .drop
        case .breakdown: .breakdown
        case .mixIn: .mixIn
        case .mixOut: .mixOut
        case .rhythmicEnd: .drumsEnd
        case .musicalEnd: .musicEnd
        default: .section
        }
    }
}

extension ArrangementLandmark {
    var cueLabel: String {
        switch kind {
        case .vocal: "Vocal"
        case .arrival: "Drop / chorus"
        case .mainReturn: "Main return"
        case .breakdown: "Breakdown"
        case .mixIn: "Mix in"
        case .mixOut: "Mix out"
        case .rhythmicEnd: "Drums end"
        case .musicalEnd: "Music end"
        default: name
        }
    }
}
