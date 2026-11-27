import Foundation

public enum SharedGridError: Error, LocalizedError {
    case noCorrection, invalidData, differentAudio, protectedGrid, unavailable, busy, submissionLimit

    public var errorDescription: String? {
        switch self {
        case .noCorrection: "Save a grid correction before sharing."
        case .invalidData: "The shared grid is not valid."
        case .differentAudio: "The shared grid does not match this audio file."
        case .protectedGrid: "Your existing grid is protected. No changes were made."
        case .unavailable: "No shared grid is available for this audio file."
        case .submissionLimit: "Wait 30 seconds before sending another grid."
        case .busy: "Stop playback and finish preparation before using shared grids."
        }
    }
}

public struct SharedGrid: Codable, Equatable, Sendable {
    public static let maximumBytes = 64 * 1024
    public let version: Int
    public let audio: AnalysisAudioIdentity
    public let grid: BeatGrid
    public let adaptiveMap: BeatGridMap?

    public init(_ track: Track) throws {
        guard track.preparation.gridWasEditedByUser == true, let grid = track.preparation.grid else {
            throw SharedGridError.noCorrection
        }
        guard CloudPreparationArchive.hasAudioIdentity(track) else { throw SharedGridError.differentAudio }
        version = 1
        audio = AnalysisAudioIdentity(track.analysis)
        self.grid = grid
        adaptiveMap = track.preparation.gridMode == .fixed ? nil : track.preparation.adaptiveMap
        try validate()
    }

    public static func recordName(for analysis: AudioAnalysis) -> String {
        recordName(AnalysisAudioIdentity(analysis))
    }

    public var recordName: String { Self.recordName(audio) }

    private static func recordName(_ identity: AnalysisAudioIdentity) -> String {
        "grid-v1-" + identity.key
    }

    public func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(self)
        guard data.count <= Self.maximumBytes else { throw SharedGridError.invalidData }
        return data
    }

    public static func decode(_ data: Data) throws -> Self {
        guard data.count <= maximumBytes, let value = try? JSONDecoder().decode(Self.self, from: data) else {
            throw SharedGridError.invalidData
        }
        try value.validate()
        return value
    }

    public static func decode(_ data: Data, matching track: Track) throws -> Self {
        let value = try decode(data)
        try value.requireMatch(track)
        return value
    }

    public func applying(to track: Track) throws -> Preparation {
        try validate()
        try requireMatch(track)
        var result = track.preparation
        guard !result.gridLocked, !result.gridIsManual, result.gridWasEditedByUser != true,
            result.adaptiveMap == nil, result.gridMode == .automatic,
            track.traktorPreparation?.normalized.grid == nil
        else { throw SharedGridError.protectedGrid }
        result.grid = grid
        result.adaptiveMap = adaptiveMap
        result.gridMode = adaptiveMap == nil ? .fixed : .adaptive
        result.gridIsManual = true
        return result
    }

    private func requireMatch(_ track: Track) throws {
        guard CloudPreparationArchive.hasAudioIdentity(track), audio == AnalysisAudioIdentity(track.analysis) else {
            throw SharedGridError.differentAudio
        }
    }

    private func validate() throws {
        let hex = Set("0123456789abcdef".utf8)
        guard audio.sha256.utf8.count == 64, audio.sha256.utf8.allSatisfy(hex.contains), version == 1,
            audio.frameCount > 0, audio.sampleRate.isFinite, (8_000...384_000).contains(audio.sampleRate),
            (1...32).contains(audio.channels), grid.sampleRate == audio.sampleRate,
            (20...400).contains(grid.bpm), grid.anchorFrame >= -4 * grid.framesPerBeat,
            grid.anchorFrame < Double(audio.frameCount)
        else { throw SharedGridError.invalidData }
        if let adaptiveMap {
            let maximumBeat = Double(audio.frameCount) / audio.sampleRate * (400 / 60.0) + 8
            guard adaptiveMap.sampleRate == audio.sampleRate,
                (try? adaptiveMap.validate(frameCount: audio.frameCount)) != nil,
                adaptiveMap.anchors.allSatisfy({ abs($0.beat) <= maximumBeat })
            else { throw SharedGridError.invalidData }
        }
    }
}
