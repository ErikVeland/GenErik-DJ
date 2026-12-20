import Foundation

public enum SharedAnalysisCatalogue {
    public static let batchSize = 16
    public static let maximumBytes = 64 * 1024

    public static func recordName(for analysis: AudioAnalysis) -> String {
        "deep-v1-" + AnalysisAudioIdentity(analysis).key
    }

    package enum StructureStatus {
        case missing, migrated, current
    }

    package struct Page: Sendable {
        package var rhythm: [String: [Track]] = [:]
        package var structures: [Track] = []
        package var names: Set<String> = []
        package var nextIndex = 0
    }

    /// Keep both kinds of lookup in the same bounded request. Resume at the first track that did not fit.
    package static func page(
        tracks: [Track], catalog: MusicLibraryCatalog, excluding: Set<String>, start: Int,
        includeOtherDownloads: Bool = false,
        structureStatus: (Track) -> StructureStatus
    ) -> Page {
        var page = Page()
        var sources = Set<String>()
        if includeOtherDownloads {
            guard catalog.onDeviceItemCount > 0 else { return page }
        } else {
            for playlist in catalog.playlists { sources.formUnion(playlist.itemIDs) }
            guard !sources.isEmpty else { return page }
        }
        func eligible(_ source: MusicLibrarySource) -> Bool {
            includeOtherDownloads ? catalog.containsDownload(source) : sources.contains(source.id)
        }
        let first = tracks.indices.contains(start) ? start : 0
        var inspected = 0
        for index in first..<tracks.count {
            let track = tracks[index]
            guard !excluding.contains(track.id), CloudPreparationArchive.hasAudioIdentity(track),
                track.musicLibrarySources?.contains(where: eligible) == true
            else { continue }
            if inspected == batchSize || page.names.count == batchSize {
                page.nextIndex = index
                break
            }
            inspected += 1
            let rhythm = track.analysis.deepBeatAnalysis == nil ? recordName(for: track.analysis) : nil
            let structure: [String]
            switch structureStatus(track) {
            case .missing: structure = SharedTrackArrangement.lookupNames(for: track.analysis)
            case .migrated: structure = [SharedTrackArrangement.recordName(for: track.analysis)]
            case .current: structure = []
            }
            var names = page.names
            names.formUnion(structure)
            if let rhythm { names.insert(rhythm) }
            guard names.count <= batchSize else {
                page.nextIndex = index
                break
            }
            page.names = names
            if let rhythm { page.rhythm[rhythm, default: []].append(track) }
            if !structure.isEmpty { page.structures.append(track) }
        }
        return page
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
