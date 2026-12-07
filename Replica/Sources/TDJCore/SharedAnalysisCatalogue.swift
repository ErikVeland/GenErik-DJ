import Foundation

public enum SharedAnalysisCatalogue {
    public static let batchSize = 16
    public static let maximumBytes = 64 * 1024

    public static func recordName(for analysis: AudioAnalysis) -> String {
        "deep-v1-" + AnalysisAudioIdentity(analysis).key
    }

    public static func targets(
        tracks: [Track], catalog: MusicLibraryCatalog, excluding: Set<String>, checked: Set<String>,
        limit: Int = batchSize, recordName: (Track) -> String? = { track in
            track.analysis.deepBeatAnalysis == nil ? Self.recordName(for: track.analysis) : nil
        }
    ) -> [String: [Track]] {
        var playlistSources = Set<String>()
        for playlist in catalog.playlists {
            playlistSources.formUnion(playlist.itemIDs)
        }
        guard !playlistSources.isEmpty else { return [:] }

        var targets: [String: [Track]] = [:]
        for track in tracks {
            guard !excluding.contains(track.id),
                CloudPreparationArchive.hasAudioIdentity(track),
                track.musicLibrarySources?.contains(where: { playlistSources.contains($0.id) }) == true
            else { continue }

            guard let name = recordName(track), !checked.contains(name),
                targets[name] != nil || targets.count < limit
            else { continue }
            targets[name, default: []].append(track)
        }
        return targets
    }

    public static func contribution(for track: Track) -> Data? {
        guard var result = track.analysis.deepBeatAnalysis else { return nil }
        result.completedAt = nil
        guard let data = try? JSONEncoder().encode(result), decode(data, matching: track) == result else { return nil }
        return data
    }

    public static func validatedContribution(_ data: Data) throws -> (name: String, payload: Data) {
        guard data.count <= maximumBytes else { throw CoreError.invalidAudio("The contribution is too large.") }
        let result = try JSONDecoder().decode(DeepBeatAnalysis.self, from: data)
        let audio = result.audio
        guard audio.sha256.utf8.count == 64, audio.sha256.allSatisfy(\.isHexDigit),
            audio.sampleRate.isFinite, (8000...384000).contains(audio.sampleRate),
            (1...32).contains(audio.channels), audio.frameCount > 0,
            audio.frameCount <= Int64(audio.sampleRate * 86400), result.profile == .current,
            result.completedAt == nil
        else { throw CoreError.invalidAudio("The contribution identity or profile is invalid.") }
        let analysis = AudioAnalysis(
            implementation: "", configurationID: "", contentSHA256: audio.sha256,
            sampleRate: audio.sampleRate, frameCount: audio.frameCount, channelCount: audio.channels,
            waveformFramesPerBin: 1, waveform: [], bpm: 120, beatAnchorFrame: 0,
            tempoConfidence: 0, key: .init(tonic: 0, mode: .major), keyConfidence: 0, chroma: [], timbre: [])
        try result.validate(matching: analysis)
        return (recordName(for: analysis), try JSONEncoder().encode(result))
    }

    public static func decode(_ data: Data, matching track: Track) -> DeepBeatAnalysis? {
        guard data.count <= maximumBytes, CloudPreparationArchive.hasAudioIdentity(track),
            let result = try? JSONDecoder().decode(DeepBeatAnalysis.self, from: data),
            result.profile == .current, (try? result.validate(matching: track.analysis)) != nil
        else { return nil }
        return result
    }
}
