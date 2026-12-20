import AVFoundation
import Darwin
import Foundation
import TDJCore
import TDJInterface

enum MacArrangementBackfill {
    struct Job: Decodable {
        let recordName: String
        let archive: String
        let sources: [String]
        let caches: [Data]
    }
    struct Outcome: Encodable {
        let status: String
        let error: String?
    }

    static func run(plan: URL, output: URL) async throws {
        let jobs = try JSONDecoder().decode([Job].self, from: Data(contentsOf: plan))
        let files = FileManager.default
        try files.createDirectory(at: output, withIntermediateDirectories: true)
        let lock = open(output.appendingPathComponent("run.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard lock >= 0 else { throw CoreError.invalidWorkspace("Cannot open the structure run lock.") }
        defer { close(lock) }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else {
            throw CoreError.invalidWorkspace("This structure run is already active.")
        }
        let scratch = output.appendingPathComponent("scratch")
        if files.fileExists(atPath: scratch.path) { try files.removeItem(at: scratch) }
        for job in jobs {
            try Task.checkCancellation()
            guard job.recordName.range(of: #"^structure-v[0-9]+-[0-9a-f]{64}$"#, options: .regularExpression) != nil
            else { throw CoreError.invalidWorkspace("The structure plan has an invalid record name.") }
            let shared = output.appendingPathComponent(job.recordName + ".payload")
            if let data = try? Data(contentsOf: shared),
                let saved = try? SharedTrackArrangement.decode(data), saved.recordName == job.recordName
            {
                continue
            }
            let outcome: Outcome
            do {
                let (payload, reusedCache) = try await prepare(job, scratch: scratch)
                try payload.write(to: shared, options: .atomic)
                outcome = .init(status: reusedCache ? "cache" : "analysed", error: nil)
            } catch is CancellationError { throw CancellationError() } catch {
                outcome = .init(status: "unresolved", error: error.localizedDescription)
            }
            try JSONEncoder().encode(outcome).write(
                to: output.appendingPathComponent(job.recordName + ".json"), options: .atomic)
            let line = "\(job.recordName) \(outcome.status)\n"
            FileHandle.standardOutput.write(Data(line.utf8))
        }
    }

    private static func prepare(_ job: Job, scratch: URL) async throws -> (Data, Bool) {
        let archiveURL = URL(fileURLWithPath: job.archive)
        let archive = try CloudPreparationVault(root: archiveURL.deletingLastPathComponent())
            .read(archiveURL.deletingPathExtension().lastPathComponent)
        var track = archive.track
        guard archive.automaticAnalysis == true, let deep = track.analysis.deepBeatAnalysis,
            deep.profile == .current, SharedTrackArrangement.recordName(for: track.analysis) == job.recordName
        else { throw CoreError.invalidAudio("The saved deep analysis does not match the shared recording.") }

        for cache in job.caches {
            if let saved = OfflineArrangementPreparation.saved(cache, matching: track),
                let payload = try? SharedTrackArrangement(analysis: track.analysis, arrangement: saved).encoded()
            {
                return (payload, true)
            }
        }
        guard !job.sources.isEmpty else {
            throw CoreError.invalidAudio("No saved local source matches this recording.")
        }
        let files = FileManager.default
        let attributes = try files.attributesOfFileSystem(forPath: scratch.deletingLastPathComponent().path)
        let available = (attributes[.systemFreeSize] as? NSNumber)?.doubleValue ?? 0
        guard available > Double(deep.audio.frameCount) * 16 + 5 * 1024 * 1024 * 1024 else {
            throw CoreError.invalidWorkspace("The analysis volume needs more free space for this recording.")
        }
        try files.createDirectory(at: scratch, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: scratch) }
        let decoded = scratch.appendingPathComponent("source.caf")
        let source = try await matchingSource(job.sources, decoded: decoded, identity: deep.audio)
        track.genre = await genre(at: source.original)
        for cache in job.caches {
            if let saved = OfflineArrangementPreparation.saved(cache, matching: track),
                let payload = try? SharedTrackArrangement(analysis: track.analysis, arrangement: saved).encoded()
            {
                return (payload, true)
            }
        }
        let arrangement = try await OfflineArrangementPreparation.analyze(
            source: source.audio, pcm: scratch.appendingPathComponent("structure.pcm"), analysis: track.analysis,
            context: .init(track: track))
        return (try SharedTrackArrangement(analysis: track.analysis, arrangement: arrangement).encoded(), false)
    }

    private static func matchingSource(_ paths: [String], decoded: URL, identity: AnalysisAudioIdentity) async throws
        -> (original: URL, audio: URL)
    {
        let files = FileManager.default
        for path in paths where files.isReadableFile(atPath: path) {
            let source = URL(fileURLWithPath: path)
            if source.pathExtension.lowercased() == "caf", try MacAnalysisAudit.digest(source) == identity.sha256 {
                return (source, source)
            }
            let attempts = source.pathExtension.lowercased() == "mp3" ? 3 : 1
            for _ in 0..<attempts {
                try Task.checkCancellation()
                if files.fileExists(atPath: decoded.path) { try files.removeItem(at: decoded) }
                do {
                    try await MusicLibraryAudio.decodeAsset(
                        url: source, destination: decoded,
                        maximumSeconds: MusicLibraryAudio.savedAACReadLimit(for: source, matching: identity))
                    if try MacAnalysisAudit.digest(decoded) == identity.sha256 { return (source, decoded) }
                    if source.pathExtension.lowercased() == "m4a",
                        try await MusicLibraryAudio.recoverSavedAACInterval(in: decoded, matching: identity) {
                        return (source, decoded)
                    }
                } catch is CancellationError { throw CancellationError() } catch { break }
            }
            if attempts > 1 {
                do {
                    if files.fileExists(atPath: decoded.path) {
                        if try await MusicLibraryAudio.recoverSavedMP3Interval(in: decoded, matching: identity) {
                            return (source, decoded)
                        }
                        try files.removeItem(at: decoded)
                    }
                    if try await SavedMP3Audio.recover(source: source, destination: decoded, matching: identity) {
                        return (source, decoded)
                    }
                } catch is CancellationError { throw CancellationError() } catch { continue }
            }
        }
        throw CoreError.invalidAudio("The local sources did not reproduce the saved decoded audio.")
    }

    private static func genre(at source: URL) async -> String? {
        let asset = AVURLAsset(url: source)
        guard let metadata = try? await asset.load(.metadata) else { return nil }
        for item in metadata where item.identifier == .id3MetadataContentType || item.identifier == .iTunesMetadataUserGenre {
            if let genre = try? await item.load(.stringValue), !genre.isEmpty { return genre }
        }
        return nil
    }
}
