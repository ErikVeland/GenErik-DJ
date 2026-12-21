import Foundation
import zlib

public struct SharedTrackArrangement: Codable, Sendable {
    public let version: Int
    public let audio: AnalysisAudioIdentity
    public private(set) var arrangement: TrackArrangement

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

    package struct Resolution: Sendable {
        package let version: Int
        package let arrangement: TrackArrangement
        package let recordName: String
        package let source: Data
    }

    package static func validatedSource(_ data: Data, named name: String, for track: Track) -> Self? {
        guard let value = try? unpack(data, matching: track), value.recordName == name, value.matches(track),
            (try? value.validate(allowPublishedV6: true)) != nil else { return nil }
        return value
    }

    package static func resolve(_ replies: [String: Data], for track: Track) -> Resolution? {
        guard CloudPreparationArchive.hasAudioIdentity(track) else { return nil }
        for name in lookupNames(for: track.analysis) {
            guard let data = replies[name], let value = validatedSource(data, named: name, for: track) else { continue }
            var result = value.arrangement
            result.alignGeneratedSectionsAndMarkers(analysis: track.analysis, context: .init(track: track))
            guard !result.sections.isEmpty, result.isValid(fileEnd: Double(track.analysis.frameCount)) else { continue }
            return Resolution(version: value.version, arrangement: result, recordName: name, source: data)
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
        if data.count <= SharedAnalysisCatalogue.maximumBytes { return data }
        if let result = try packed(data) { return result }

        // Keep the original IDs in section order, then landmark order, inside the same zlib stream.
        var copy = self
        var ids = Data()
        copy.visitIDs { id in
            withUnsafeBytes(of: id.uuid) { ids.append(contentsOf: $0) }
            id = Self.placeholder
        }
        var body = try JSONEncoder.sorted.encode(copy)
        body.append(ids)
        guard let result = try packed(body, uuidBytes: ids.count) else { throw Self.invalid }
        return result
    }

    private func packed(_ data: Data, uuidBytes: Int? = nil) throws -> Data? {
        guard let body = try Packed.Body(data, uuidBytes: uuidBytes) else { return nil }
        let result = try JSONEncoder.sorted.encode(Packed(version: version, audio: audio, arrangement: body))
        return result.count <= SharedAnalysisCatalogue.maximumBytes ? result : nil
    }

    private static let placeholder = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))

    private mutating func visitIDs(_ visit: (inout UUID) throws -> Void) rethrows {
        for i in arrangement.sections.indices { try visit(&arrangement.sections[i].id) }
        for i in arrangement.landmarks.indices { try visit(&arrangement.landmarks[i].id) }
    }

    public static func decode(_ data: Data) throws -> Self {
        let payload = try unpack(data)
        try payload.validate()
        return payload
    }

    // Keep existing records byte for byte. Only oversized automatic results use this representation.
    private struct Packed: Codable {
        let version: Int
        let audio: AnalysisAudioIdentity
        let arrangement: Body

        struct Body: Codable {
            static let maximum = 512 * 1024
            let bytes: Int
            let zlibV1: Data
            let uuidBytes: Int?

            init?(_ data: Data, uuidBytes: Int?) throws {
                guard data.count <= Self.maximum else { throw invalid }
                bytes = data.count
                self.uuidBytes = uuidBytes
                var length = uLong(SharedAnalysisCatalogue.maximumBytes)
                var buffer = Data(count: Int(length))
                let status = buffer.withUnsafeMutableBytes { output in
                    data.withUnsafeBytes { input in
                        compress2(output.bindMemory(to: Bytef.self).baseAddress, &length,
                            input.bindMemory(to: Bytef.self).baseAddress, uLong(data.count), Z_BEST_COMPRESSION)
                    }
                }
                if status == Z_BUF_ERROR { return nil }
                guard status == Z_OK else { throw invalid }
                zlibV1 = buffer.prefix(Int(length))
            }

            func expanded() throws -> Data {
                guard bytes > SharedAnalysisCatalogue.maximumBytes, bytes <= Self.maximum, !zlibV1.isEmpty
                else { throw invalid }
                var buffer = Data(count: bytes)
                var length = uLong(bytes)
                var consumed = uLong(zlibV1.count)
                let status = buffer.withUnsafeMutableBytes { output in
                    zlibV1.withUnsafeBytes { input in
                        uncompress2(output.bindMemory(to: Bytef.self).baseAddress, &length,
                            input.bindMemory(to: Bytef.self).baseAddress, &consumed)
                    }
                }
                guard status == Z_OK, length == bytes, consumed == zlibV1.count else { throw invalid }
                return buffer
            }
        }
    }

    private static func unpack(_ data: Data, matching track: Track? = nil) throws -> Self {
        guard data.count <= SharedAnalysisCatalogue.maximumBytes else { throw invalid }
        let decoder = JSONDecoder()
        if let plain = try? decoder.decode(Self.self, from: data) { return plain }
        let packed = try decoder.decode(Packed.self, from: data)
        guard packed.version == MusicalStructureAnalyzer.version,
            track.map({ packed.audio == AnalysisAudioIdentity($0.analysis) }) ?? true
        else { throw invalid }
        let expanded = try packed.arrangement.expanded()
        let count = packed.arrangement.uuidBytes ?? 0
        if packed.arrangement.uuidBytes != nil {
            guard count > 0, count.isMultiple(of: 16), count < expanded.count - SharedAnalysisCatalogue.maximumBytes
            else { throw invalid }
        }
        let boundary = expanded.count - count
        var result = try decoder.decode(Self.self, from: expanded.prefix(boundary))
        guard result.version == packed.version, result.audio == packed.audio else { throw invalid }
        if count > 0 {
            let records = result.arrangement.sections.count + result.arrangement.landmarks.count
            guard records == count / 16 else { throw invalid }
            try expanded.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                var offset = boundary
                try result.visitIDs { id in
                    guard id == placeholder else { throw invalid }
                    id = UUID(uuid: bytes.loadUnaligned(fromByteOffset: offset, as: uuid_t.self))
                    offset += 16
                }
            }
        }
        return result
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
