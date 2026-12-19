import Foundation

public struct SharedTrackArrangement: Codable, Sendable {
    public let version: Int
    public let audio: AnalysisAudioIdentity
    public let arrangement: TrackArrangement

    public init(analysis: AudioAnalysis, arrangement: TrackArrangement) {
        version = MusicalStructureAnalyzer.version
        audio = AnalysisAudioIdentity(analysis)
        self.arrangement = arrangement
    }

    public static func recordName(for analysis: AudioAnalysis) -> String {
        recordName(for: AnalysisAudioIdentity(analysis))
    }

    public var recordName: String { "structure-v\(version)-" + audio.key }

    package static func lookupNames(for analysis: AudioAnalysis) -> [String] {
        let current = recordName(for: analysis)
        guard MusicalStructureAnalyzer.version == 8 else { return [current] }
        return [current, "structure-v6-" + AnalysisAudioIdentity(analysis).key]
    }

    package static func resolve(
        _ replies: [String: Data], for track: Track
    ) -> (version: Int, arrangement: TrackArrangement)? {
        guard CloudPreparationArchive.hasAudioIdentity(track) else { return nil }
        for name in lookupNames(for: track.analysis) {
            guard let data = replies[name], data.count <= SharedAnalysisCatalogue.maximumBytes,
                let value = try? JSONDecoder().decode(Self.self, from: data),
                value.recordName == name, value.matches(track),
                (try? value.validate(allowPublishedV6: true)) != nil else { continue }
            var result = value.arrangement
            result.alignGeneratedSectionsAndMarkers(analysis: track.analysis, context: .init(track: track))
            guard !result.sections.isEmpty, result.isValid(fileEnd: Double(track.analysis.frameCount)) else { continue }
            return (value.version, result)
        }
        return nil
    }

    private static func recordName(for audio: AnalysisAudioIdentity) -> String {
        "structure-v\(MusicalStructureAnalyzer.version)-" + audio.key
    }

    public func matches(_ track: Track) -> Bool {
        CloudPreparationArchive.hasAudioIdentity(track) && audio == AnalysisAudioIdentity(track.analysis)
    }

    public func encoded() throws -> Data {
        try validate()
        let data = try JSONEncoder.sorted.encode(self)
        guard data.count <= SharedAnalysisCatalogue.maximumBytes else { throw Self.invalid }
        return data
    }

    public static func decode(_ data: Data) throws -> Self {
        guard data.count <= SharedAnalysisCatalogue.maximumBytes else { throw invalid }
        let payload = try JSONDecoder().decode(Self.self, from: data)
        try payload.validate()
        return payload
    }

    private func validate(allowPublishedV6: Bool = false) throws {
        guard version == MusicalStructureAnalyzer.version
                || (allowPublishedV6 && MusicalStructureAnalyzer.version == 8 && version == 6),
            audio.sha256.utf8.count == 64, audio.sha256.allSatisfy(\.isHexDigit),
            audio.sampleRate.isFinite, (8000...384000).contains(audio.sampleRate),
            (1...2).contains(audio.channels), audio.frameCount > 0,
            audio.frameCount <= Int64(audio.sampleRate * 86400),
            arrangement.endIsEstimated, !arrangement.sections.isEmpty, hasStructuralEvidence,
            arrangement.isValid(fileEnd: Double(audio.frameCount)),
            Set(arrangement.sections.map(\.id)).count == arrangement.sections.count,
            Set(arrangement.landmarks.map(\.id)).count == arrangement.landmarks.count,
            arrangement.sections.allSatisfy({
                !$0.locked && (0...1).contains($0.boundaryConfidence) && (0...1).contains($0.labelConfidence)
                    && Self.automaticSectionName($0.name)
            }),
            arrangement.landmarks.allSatisfy({
                !$0.locked && $0.state == .suggested && $0.kind != .custom && (0...1).contains($0.confidence)
                    && Self.landmarkNames.contains($0.name) && Self.landmarkReasons.contains($0.reason)
            })
        else { throw Self.invalid }
    }

    private var hasStructuralEvidence: Bool {
        arrangement.sections.count > 1
            || arrangement.sections.contains { $0.role != .unknown || $0.behaviour != .sustaining }
            || arrangement.landmarks.contains {
                $0.kind != .musicalEnd && $0.kind != .rhythmicEnd && $0.kind != .downbeat
            }
    }

    private static func automaticSectionName(_ name: String) -> Bool {
        if ["", "Vocal section", "Opening hook", "Rhythmic intro", "Rhythmic outro", "SECTION A"].contains(name)
            || ArrangementBehaviour.allCases.contains(where: { $0.label == name })
        {
            return true
        }
        guard name.hasPrefix("SECTION "), let index = Int(name.dropFirst(8)), (1...2048).contains(index) else {
            return false
        }
        return name == "SECTION \(index)"
    }

    private static let landmarkNames = Set(ArrangementLandmarkKind.allCases.map(\.label) + [
        "First grid downbeat", "Estimated musical end", "Estimated rhythmic ending",
        "Chorus start", "Hook start", "Chorus return", "Hook return",
    ])

    private static let landmarkReasons: Set<String> = [
        "",
        "On-device sound classifier detects sustained voice. Check the pickup against the audio.",
        "Ordered passage repetition with contrasting vocal passages, or a rhythmic bass arrival. Song form is estimated.",
        "Sustained reduction in bass, rhythm and level.",
        "Last sustained bass attacks before the remaining audible tail.",
        "Steady bass rhythm with low detected vocal activity. Finish before the next section.",
        "Steady bass rhythm. Vocal content is unverified.",
        "Steady bass rhythm with low detected vocal activity. Finish before the rhythmic ending.",
        "Steady bass rhythm before the ending. Vocal content is unverified.",
        "Last sustained audible content in local audio.",
        "Last sustained audible content in the cached waveform",
        "Beat-grid suggestion. Check against the audio.",
        "Repeated vocal words with local voice evidence. Boundaries follow the recognised phrases.",
    ]

    private static var invalid: CoreError { .invalidAudio("The shared song arrangement is invalid.") }
}
