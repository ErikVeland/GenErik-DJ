import Foundation

public enum ArrangementRole: String, Codable, CaseIterable, Sendable {
    case intro, verse, preChorus, chorus, hook, bridge, instrumental, outro, unknown
    public var label: String {
        switch self {
        case .preChorus: "PRE-CHORUS"
        case .unknown: "SECTION"
        default: rawValue.uppercased()
        }
    }
}
public enum ArrangementBehaviour: String, Codable, CaseIterable, Sendable {
    case sustaining, building, dropping, breakingDown, thinning
    public var label: String {
        switch self {
        case .breakingDown: "BREAKDOWN"
        case .dropping: "DROP"
        case .building: "BUILD"
        case .thinning: "THINNING OUT"
        case .sustaining: ""
        }
    }
}
public struct ArrangementSection: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var start: Double
    public var end: Double
    public var role: ArrangementRole
    public var behaviour: ArrangementBehaviour
    public var name: String
    public var boundaryConfidence: Double
    public var labelConfidence: Double
    public var locked: Bool
    fileprivate var alternateColour: Bool?
    public init(
        start: Double, end: Double, role: ArrangementRole = .unknown, behaviour: ArrangementBehaviour = .sustaining,
        name: String = "", boundaryConfidence: Double = 1, labelConfidence: Double = 0, locked: Bool = false
    ) {
        self.start = start
        self.end = end
        self.role = role
        self.behaviour = behaviour
        self.name = name
        self.boundaryConfidence = boundaryConfidence
        self.labelConfidence = labelConfidence
        self.locked = locked
    }
    public var label: String {
        let primary = name.isEmpty ? role.label : name
        return primary + (behaviour == .sustaining || primary == behaviour.label ? "" : " · " + behaviour.label)
    }
    package static let buildColour: UInt32 = 0x889BFF
    package static let dropColour: UInt32 = 0xFF78B5
    package static let breakdownColour: UInt32 = 0xCE8AFF
    public var colourHex: UInt32 { alternateColour == true ? 0xA28AFF : roleColourHex }

    package static func displayColour(for saved: UInt32) -> UInt32 {
        switch saved {
        case 0x64CFB6: 0x45F5BE
        case 0x71ADFF: 0x63A9FF
        case 0xE9CC70: buildColour
        case 0xF6AF69: dropColour
        case 0xB69BE8: breakdownColour
        case 0x8DB3AA: 0x7EEA55
        case 0x8592A5: 0x45D8F3
        case 0x44BAC9: 0xA28AFF
        default: saved
        }
    }

    private var roleColourHex: UInt32 {
        switch role {
        case .intro: return 0x45F5BE
        case .verse: return 0x63A9FF
        case .preChorus: return Self.buildColour
        case .chorus, .hook: return Self.dropColour
        case .bridge: return Self.breakdownColour
        case .outro: return 0x7EEA55
        case .instrumental, .unknown: break
        }
        switch behaviour {
        case .building: return Self.buildColour
        case .dropping: return Self.dropColour
        case .breakingDown: return Self.breakdownColour
        case .sustaining, .thinning: return 0x45D8F3
        }
    }
}
public enum ArrangementLandmarkKind: String, Codable, CaseIterable, Sendable {
    case downbeat, mixIn, vocal, arrival, breakdown, mainReturn, mixOut, rhythmicEnd, musicalEnd, custom
    public var label: String {
        switch self {
        case .downbeat: "First reliable downbeat"
        case .mixIn: "Suggested mix-in"
        case .vocal: "Vocal entry"
        case .arrival: "Chorus or drop start"
        case .breakdown: "Breakdown start"
        case .mainReturn: "Main return"
        case .mixOut: "Suggested mix-out"
        case .rhythmicEnd: "Rhythmic ending"
        case .musicalEnd: "Musical ending"
        case .custom: "Custom landmark"
        }
    }
}
public enum ArrangementLandmarkState: String, Codable, Sendable { case suggested, accepted, dismissed }
public struct ArrangementLandmark: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var frame: Double
    public var end: Double?
    public var name: String
    public var kind: ArrangementLandmarkKind
    public var reason: String
    public var confidence: Double
    public var state: ArrangementLandmarkState
    public var locked: Bool
    public init(
        frame: Double, end: Double? = nil, name: String, kind: ArrangementLandmarkKind = .custom, reason: String = "",
        confidence: Double = 0.5, state: ArrangementLandmarkState = .suggested, locked: Bool = false
    ) {
        self.frame = frame
        self.end = end
        self.name = name
        self.kind = kind
        self.reason = reason
        self.confidence = confidence
        self.state = state
        self.locked = locked
    }
}
public struct TrackArrangement: Codable, Equatable, Sendable {
    public var sections: [ArrangementSection]
    public var landmarks: [ArrangementLandmark]
    public var musicalEnd: Double
    public var rhythmicEnd: Double?
    public var endIsEstimated = true
    public init(
        sections: [ArrangementSection], landmarks: [ArrangementLandmark], musicalEnd: Double, rhythmicEnd: Double?
    ) {
        self.sections = sections
        self.landmarks = landmarks
        self.musicalEnd = musicalEnd
        self.rhythmicEnd = rhythmicEnd
    }
    public func isValid(fileEnd: Double) -> Bool {
        guard fileEnd.isFinite, fileEnd > 0, musicalEnd.isFinite, musicalEnd >= 0, musicalEnd <= fileEnd,
            rhythmicEnd.map({ $0.isFinite && $0 >= 0 && $0 <= musicalEnd }) ?? true, sections.count <= 2048,
            landmarks.count <= 4096,
            sections.allSatisfy({
                $0.start.isFinite && $0.end.isFinite && $0.start >= 0 && $0.end > $0.start && $0.end <= fileEnd
            }),
            landmarks.allSatisfy({ mark in
                mark.frame.isFinite && mark.frame >= 0 && mark.frame <= fileEnd
                    && (mark.end.map { $0.isFinite && $0 > mark.frame && $0 <= fileEnd } ?? true)
            })
        else { return false }
        let sorted = sections.sorted { $0.start < $1.start }
        return zip(sorted, sorted.dropFirst()).allSatisfy { $0.end <= $1.start }
    }
    public func section(at frame: Double) -> ArrangementSection? {
        sections.first { frame >= $0.start && frame < $0.end }
    }
    /// Manual preparation remains authoritative when automatic evidence changes.
    public mutating func retainCorrections(from previous: Self) {
        if previous.sections.contains(where: \.locked) { sections = previous.sections }
        distinguishAdjacentSectionColours()
        for landmark in previous.landmarks where landmark.locked || landmark.state != .suggested {
            landmarks.removeAll {
                $0.id == landmark.id
                    || ($0.kind == landmark.kind
                        && (landmark.kind == .musicalEnd || landmark.kind == .rhythmicEnd || landmark.kind == .downbeat
                            || abs($0.frame - landmark.frame) < 1))
            }
            landmarks.append(landmark)
        }
        if let ending = landmarks.first(where: { $0.kind == .musicalEnd && $0.locked && $0.state != .dismissed }) {
            musicalEnd = ending.frame
            endIsEstimated = false
        }
        if let ending = landmarks.first(where: { $0.kind == .rhythmicEnd && $0.locked && $0.state != .dismissed }) {
            rhythmicEnd = ending.frame
        }
        landmarks.sort { $0.frame < $1.frame }
    }
    /// Use local musical evidence when available. Cached loudness alone retains neutral labels.
    public static func prepare(
        analysis a: AudioAnalysis, features: [MusicalStructureFrame] = [], context: MusicalStructureContext = .init(),
        vocalPhrases: [VocalPhrase] = []
    ) -> Self {
        if !features.isEmpty {
            var result = musicalPreparation(analysis: a, features: features, context: context)
            result.prepareVocalForm(phrases: vocalPhrases, features: features, analysis: a, context: context)
            result.alignGeneratedSectionsAndMarkers(analysis: a, context: context)
            return result
        }
        return waveformArrangement(analysis: a, context: context) {}
    }

    package static func waveformArrangement(
        analysis a: AudioAnalysis, context: MusicalStructureContext, checkWorkAllowed: () throws -> Void
    ) rethrows -> Self {
        let end = Double(a.frameCount)
        guard a.sampleRate > 0, end > 0, !a.waveform.isEmpty else {
            return .init(
                sections: [.init(start: 0, end: end, name: "SECTION A")], landmarks: [], musicalEnd: end,
                rhythmicEnd: nil)
        }
        let binFrames = Double(max(1, a.waveformFramesPerBin))
        let window = max(1, Int(2 * a.sampleRate / binFrames))
        var peak = 0.0
        var total = 0.0
        var prefix = [0.0]
        prefix.reserveCapacity(1 + a.waveform.count / window)
        var nextWindow = window
        for (i, bin) in a.waveform.enumerated() {
            if i.isMultiple(of: 4096) { try checkWorkAllowed() }
            let level = Double(bin.rms)
            peak = max(peak, level)
            total += level
            if i + 1 == nextWindow {
                prefix.append(total)
                nextWindow += window
            }
        }
        let threshold = max(0.0001, peak * 0.015)
        var last = a.waveform.count - 1
        for i in a.waveform.indices.reversed() {
            if i.isMultiple(of: 4096) { try checkWorkAllowed() }
            if Double(a.waveform[i].rms) > threshold {
                last = i
                break
            }
        }
        let musicalEnd = min(end, Double(last + 1) * binFrames)
        var boundaries = [0.0]
        if a.waveform.count > window * 2 {
            for i in stride(from: window, to: a.waveform.count - window, by: window) {
                let index = i / window
                if index.isMultiple(of: 4096) { try checkWorkAllowed() }
                let before = (prefix[index] - prefix[index - 1]) / Double(window)
                let after = (prefix[index + 1] - prefix[index]) / Double(window)
                let frame = Double(i) * binFrames
                if abs(after - before) > max(0.02, peak * 0.22), frame - boundaries.last! >= 8 * a.sampleRate,
                    musicalEnd - frame >= 8 * a.sampleRate
                {
                    boundaries.append(frame)
                }
            }
        }
        try checkWorkAllowed()
        var sections = [ArrangementSection]()
        for (i, start) in boundaries.enumerated() {
            sections.append(
                .init(
                    start: start, end: i + 1 < boundaries.count ? boundaries[i + 1] : end, name: "SECTION \(i+1)",
                    boundaryConfidence: i == 0 ? 1 : 0.55))
        }
        var landmarks = [
            ArrangementLandmark(
                frame: musicalEnd, name: "Estimated musical end", kind: .musicalEnd,
                reason: "Last sustained audible content in the cached waveform", confidence: 0.4)
        ]
        if a.tempoConfidence >= 0.6, let anchor = a.beatAnchorFrame, anchor >= 0, anchor < musicalEnd {
            let offset = Double(a.detectedDownbeatOffset ?? 0) * a.sampleRate * 60 / max(1, a.bpm ?? 120)
            let frame = anchor + offset
            if frame < musicalEnd {
                landmarks.append(
                    .init(
                        frame: frame, name: "First grid downbeat", kind: .downbeat,
                        reason: "Beat-grid suggestion. Check against the audio.", confidence: a.tempoConfidence))
            }
        }
        var result = Self(
            sections: sections, landmarks: landmarks.sorted { $0.frame < $1.frame }, musicalEnd: musicalEnd,
            rhythmicEnd: nil)
        result.alignGeneratedSectionsAndMarkers(analysis: a, context: context)
        return result
    }

    /// Keep consecutive sections distinct even when they have the same musical role.
    public mutating func distinguishAdjacentSectionColours() {
        var previous: UInt32?
        for index in sections.indices {
            sections[index].alternateColour = nil
            if sections[index].colourHex == previous { sections[index].alternateColour = true }
            previous = sections[index].colourHex
        }
    }

    /// Draw saved sections on the current grid, including older caches and manual boundaries.
    package func barAlignedPresentation(on timing: BeatTiming, fileEnd: Double) -> TrackArrangement? {
        guard fileEnd.isFinite, fileEnd > 0,
            let firstBar = timing.nearestDownbeatFrame(to: 0, within: 0..<fileEnd)
        else { return nil }
        var result = self
        result.alignSectionRanges(on: timing, fileEnd: fileEnd, firstFrame: firstBar)
        result.alignSuggestedMarkers(on: timing, within: 0..<fileEnd)
        result.distinguishAdjacentSectionColours()
        return result
    }

    private mutating func alignSectionRanges(on timing: BeatTiming, fileEnd: Double, firstFrame: Double = 0) {
        let bounds = 0..<fileEnd
        func boundary(_ frame: Double) -> Double {
            if frame <= 0 { return firstFrame }
            if frame >= fileEnd { return fileEnd }
            return timing.nearestDownbeatFrame(to: frame, within: bounds) ?? frame
        }
        var previousEnd: (frame: Double, aligned: Double)?
        sections = sections.compactMap { section in
            var aligned = section
            if let previousEnd, previousEnd.frame == section.start {
                aligned.start = previousEnd.aligned
            } else {
                aligned.start = boundary(section.start)
            }
            aligned.end = boundary(section.end)
            previousEnd = (section.end, aligned.end)
            return aligned.start < aligned.end ? aligned : nil
        }
    }

    mutating func replaceGeneratedSection(_ replacement: ArrangementSection) {
        guard replacement.end > replacement.start else { return }
        var retained = [ArrangementSection]()
        for section in sections {
            if section.end <= replacement.start || section.start >= replacement.end {
                retained.append(section)
                continue
            }
            let keepStart = section.start < replacement.start
            if keepStart {
                var before = section
                before.end = replacement.start
                retained.append(before)
            }
            if section.end > replacement.end {
                var after = section
                if keepStart { after.id = UUID() }
                after.start = replacement.end
                retained.append(after)
            }
        }
        retained.append(replacement)
        sections = retained.sorted { $0.start < $1.start }
    }

    mutating func alignGeneratedSectionsAndMarkers(analysis: AudioAnalysis, context: MusicalStructureContext) {
        defer { distinguishAdjacentSectionColours() }
        guard let bars = context.barGrid(for: analysis) else { return }
        alignSectionRanges(on: bars.timing, fileEnd: Double(analysis.frameCount))
        alignSuggestedMarkers(on: bars.timing, within: bars.frames)
    }

    private mutating func alignSuggestedMarkers(on timing: BeatTiming, within frames: Range<Double>) {
        landmarks = landmarks.compactMap { $0.barAligned(on: timing, within: frames) }.sorted { $0.frame < $1.frame }
    }
}

extension ArrangementLandmark {
    package func barAligned(on timing: BeatTiming, within frames: Range<Double>) -> Self? {
        guard state == .suggested, !locked else { return self }
        func boundary(_ frame: Double) -> Double {
            guard frames.contains(frame) else { return frame }
            return timing.nearestDownbeatFrame(to: frame, within: frames) ?? frame
        }
        var aligned = self
        switch kind {
        case .mixIn, .mixOut:
            // Keep each mix region within the detected suitable audio.
            guard let end, end > frame, frames.contains(frame), frames.contains(end) else { return self }
            guard let start = timing.nearestDownbeatFrame(to: frame, within: frame..<end),
                let finish = timing.nearestDownbeatFrame(to: end, within: start..<end.nextUp), finish > start
            else { return nil }
            aligned.frame = start
            aligned.end = finish
        case .downbeat, .arrival, .mainReturn, .breakdown, .vocal:
            aligned.frame = boundary(frame)
            if let end {
                let finish = boundary(end)
                guard finish > aligned.frame else { return nil }
                aligned.end = finish
            }
        case .rhythmicEnd, .musicalEnd, .custom:
            break
        }
        return aligned
    }
}

public enum ArrangementWarning: Int, Sendable { case none, prepare, amber, red, urgent, ended }
public struct ArrangementStatus: Sendable {
    public var currentSection: String
    public var nextEvent: String
    public var endingText: String
    public var warning: ArrangementWarning
    public var barsRemaining: Int?
    public var musicSeconds: Double
    public var fileSeconds: Double
    public var pulse: Double
    public func pulseValue(reduceMotion: Bool, audible: Bool) -> Double { reduceMotion || !audible ? 0 : pulse }
}
extension TrackArrangement {
    public func status(
        frame: Double, continuingFrame: Double? = nil, fileEnd: Double, sampleRate: Double, timing: BeatTiming?,
        reliableGrid: Bool, playing: Bool, rate: Double, loop: Bool = false, slip: Bool = false, prepareBars: Int = 32
    ) -> ArrangementStatus {
        let position = loop && slip ? (continuingFrame ?? frame) : frame
        let speed = abs(rate) > 0.0001 ? abs(rate) : 1
        let sr = max(1, sampleRate)
        let beat = timing?.beat(atFrame: position) ?? 0
        let beats = timing.map { max(0, $0.beat(atFrame: musicalEnd) - beat) }
        let bars = reliableGrid ? beats.map { Int(ceil($0 / 4)) } : nil
        let seconds = max(0, (musicalEnd - position) / sr / speed)
        let distance = bars.map(Double.init) ?? seconds / 2
        var warning: ArrangementWarning =
            distance <= 0
            ? .ended
            : distance <= 4
                ? .urgent
                : distance <= 8 ? .red : distance <= 16 ? .amber : distance <= Double(prepareBars) ? .prepare : .none
        func countdown(_ target: Double) -> String {
            if reliableGrid, let timing {
                let bars = Int(ceil(max(0, timing.beat(atFrame: target) - beat) / 4))
                return "\(bars) \(bars == 1 ? "BAR":"BARS")"
            }
            return "\(Int(ceil(max(0,(target-position)/sr/speed)))) SEC"
        }
        var ending =
            position >= musicalEnd
            ? (position < fileEnd ? "TAIL" : "MUSIC ENDED")
            : "\(endIsEstimated ? "ESTIMATED END" : "MUSIC ENDS") IN \(countdown(musicalEnd))"
        if let rhythmicEnd, position < rhythmicEnd, rhythmicEnd < musicalEnd {
            ending = "DRUMS END IN \(countdown(rhythmicEnd))"
            let drumDistance =
                reliableGrid
                ? timing.map { max(0, $0.beat(atFrame: rhythmicEnd) - beat) / 4 }
                : (rhythmicEnd - position) / sr / speed / 2
            if let d = drumDistance, d <= 8 { warning = d <= 4 ? .urgent : .red }
        }
        var pulse = 0.0
        if reliableGrid, playing, rate > 0, warning == .red || warning == .urgent, let timing {
            let localBPM = 60 * sr / max(1, timing.frame(atBeat: beat + 1) - timing.frame(atBeat: beat)) * speed
            var stride = 1.0
            while localBPM / 60 / stride > 2 { stride *= 2 }
            pulse = (1 - cos(2 * Double.pi * beat / stride)) / 2
        }
        if loop && !slip {
            ending = "LOOP ACTIVE · AFTER RELEASE \(countdown(musicalEnd))"
            warning = .none
            pulse = 0
        }
        if loop && slip { ending = "SLIP · " + ending }
        if rate < 0 {
            ending = "REVERSE"
            warning = .none
            pulse = 0
        }
        let nextLandmark = landmarks.filter {
            $0.state != .dismissed && $0.frame > position + 1 && $0.kind != .musicalEnd
        }.min { $0.frame < $1.frame }
        let nextSection = sections.filter { $0.start > position + 1 }.min { $0.start < $1.start }
        var event = ""
        if let nextLandmark, nextSection == nil || nextLandmark.frame <= nextSection!.start {
            event = "\(nextLandmark.name.uppercased()) IN \(countdown(nextLandmark.frame))"
        } else if let nextSection {
            event = "\(nextSection.label) IN \(countdown(nextSection.start))"
        }
        return .init(
            currentSection: section(at: frame)?.label ?? "", nextEvent: event, endingText: ending, warning: warning,
            barsRemaining: bars, musicSeconds: seconds, fileSeconds: max(0, (fileEnd - position) / sr / speed),
            pulse: pulse)
    }
}
