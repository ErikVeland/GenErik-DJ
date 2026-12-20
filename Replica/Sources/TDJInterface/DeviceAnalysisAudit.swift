import Foundation
import TDJCore

private struct AuditRow: Codable {
    let source: String
    let artist: String
    let title: String
    let crates: [String]
    let issues: [String]
}

private func analysisIssues(_ track: Track, store: WorkspaceStore, performance: inout PerformancePreparation) -> [String] {
    let a = track.analysis
    var issues: [String] = []
    if a.configurationID == "native-opening-1" || a.musicalAnalysisDeferred == true { issues.append("deferred") }
    if NativeAnalysisPlan.isMix(duration: a.duration) && a.deepBeatAnalysis == nil { issues.append("mixWithoutDeep") }
    if track.needsFullPreparationAnalysis { issues.append("preparation") }
    if track.grid == nil { issues.append("grid") }
    if track.key == nil { issues.append("key") }
    if DeepAnalysisProfile.current.needsAnalysis(after: a.deepBeatAnalysis) {
        issues.append(a.deepBeatAnalysis == nil ? "missingDeep" : "oldDeep")
    }
    if (try? store.hydrate(track).analysis.waveform.isEmpty) != false
        || (a.waveformDecodedFrames ?? a.frameCount) < a.frameCount {
        issues.append("waveform")
    }
    let path = CloudPreparationVault.arrangementURL(root: store.root, trackID: track.id)
    let limit = Double(a.frameCount)
    // Follow the deck's load order in memory. Each track enters the audit once.
    do {
        if track.traktorPreparation != nil {
            try performance.installTraktorCues(for: track)
        } else if let grid = track.grid, grid.anchorFrame < limit {
            performance.synchronizeGridCue(trackID: track.id, frame: grid.anchorFrame)
        }
    } catch {
        issues.append("cueImportFailed")
    }
    var slots = performance.cues[track.id] ?? [:]
    if let data = try? Data(contentsOf: path),
       let cache = try? JSONDecoder().decode(ArrangementCache.self, from: data),
       cache.arrangement.isValid(fileEnd: Double(a.frameCount)),
       cache.isUsable(for: a, context: .init(track: track)), cache.automaticCues != nil {
        if let version = cache.migratedFromVersion { issues.append("migratedStructureV\(version)") }
        slots = performance.sectionCueUpdate(cache.arrangement, track: track, cachedCues: cache.automaticCues) ?? slots
    } else {
        issues.append("structureOrCues")
    }
    if issues.contains("cueImportFailed") || !slots.contains(where: { slot, cue in
        (0..<8).contains(slot) && cue.category != .grid && cue.fits(before: limit)
    }) { issues.append("noActionableCue") }
    return issues
}

public enum DeviceAnalysisAudit {
    static func crateMembers(_ catalog: MusicLibraryCatalog) -> [String: [String]] {
        var members: [String: [String]] = [:]
        for playlist in catalog.playlists where ["00 floor run", "priority requests"].contains(where: {
            playlist.name.lowercased().contains($0)
        }) {
            for id in playlist.itemIDs { members[id, default: []].append(playlist.name) }
        }
        return members
    }

    public static func run(root: URL, catalog: MusicLibraryCatalog, output: URL) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: output, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        try encoder.encode(catalog.playlists).write(to: output.appendingPathComponent("playlists.json"), options: .atomic)
        let store = try WorkspaceStore(root: root)
        let library = try store.load(includeWaveforms: false)
        let performanceURL = root.appendingPathComponent("performance.json")
        var performance = try PerformancePreparation.load(from: performanceURL)
        let members = crateMembers(catalog)
        var rows: [AuditRow] = []
        var byTrack: [String: [String]] = [:]
        let groups = Dictionary(grouping: catalog.items) { members[$0.id] != nil }
        for priority in [true, false] {
            for item in groups[priority] ?? [] {
                try Task.checkCancellation()
                let track = library.track(for: item.source)
                var issues: [String] = []
                if let track {
                    if byTrack[track.id] == nil {
                        byTrack[track.id] = analysisIssues(track, store: store, performance: &performance)
                    }
                    issues = byTrack[track.id] ?? []
                    if item.duration > 0, abs(track.analysis.duration - item.duration) >= 2 {
                        issues.append("durationMismatch")
                    }
                } else {
                    issues.append("unregistered")
                }
                if !item.isOnDevice {
                    issues.append("offlineUnavailable")
                } else if priority, let url = item.assetURL {
                    do {
                        let opening = try await NativePlaybackOpening.open(url: url, sourceIdentity: item.id)
                        if let track, track.nativeLibraryOnly == true {
                            if !track.hasRegisteredNativePlayback {
                                issues.append("missingPlaybackIdentity")
                            } else if !opening.matchesRegisteredSource(of: track),
                                !opening.matchesLinkedMusic(of: track, item: item, catalog: catalog) {
                                issues.append("unmatchedPlaybackIdentity")
                            }
                        }
                    } catch {
                        try Task.checkCancellation()
                        issues.append("decodeFailed")
                    }
                }
                rows.append(AuditRow(source: item.id, artist: item.artist, title: item.title,
                                     crates: members[item.id] ?? [], issues: issues))
            }
            let name = priority ? "crates.json" : "catalog.json"
            try encoder.encode(rows).write(to: output.appendingPathComponent(name), options: .atomic)
        }
        for track in library.tracks where byTrack[track.id] == nil {
            try Task.checkCancellation()
            byTrack[track.id] = analysisIssues(track, store: store, performance: &performance)
        }
        try encoder.encode(byTrack).write(to: output.appendingPathComponent("stored.json"), options: .atomic)
    }
}
