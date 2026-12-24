import Foundation
import TDJCore

enum MusicTemporaryDirectory: String, CaseIterable {
    case source = ".native-source-"
    case musicImport = ".music-import-"

    private static let processTag = UUID().uuidString

    private var processPrefix: String { rawValue + Self.processTag + "-" }

    func url(in root: URL) -> URL {
        root.appendingPathComponent(processPrefix + UUID().uuidString, isDirectory: true)
    }

    /**
     * Includes legacy paths and excludes exports that the current process owns.
     */
    static func isInterrupted(_ name: String) -> Bool {
        allCases.contains { name.hasPrefix($0.rawValue) && !name.hasPrefix($0.processPrefix) }
    }
}

extension ReplicaModel {
    /// Collection results first, then first-minute results, merged for the browser.
    public var browserHints: [String: BrowserPreparationHint] {
        _ = browserHintsVersion
        var merged = collectionHints
        for (id, hint) in analysisHints.entries {
            let existing = merged[id]
            merged[id] = .init(
                bpm: existing?.bpm ?? hint.bpm, key: existing?.key ?? hint.key,
                isMix: existing?.isMix == true || hint.isMix,
                energyLevel: existing?.energyLevel ?? hint.energyLevel)
        }
        return merged
    }

    func refreshCollectionHints() async {
        guard let catalog = musicLibraryCatalog, let service = try? await service else { return }
        collectionHints = await service.collectionHints(for: catalog)
        browserHintsVersion &+= 1
    }

    /// Appends one line to analysis.log, keeping the newest 256 KB.
    func logAnalysis(_ text: String) {
        let url = analysisLogURL
        let line = Date().ISO8601Format() + " " + text + "\n"
        Task {
            await nativeMusic.files.run {
                var data = (try? Data(contentsOf: url)) ?? Data()
                data.append(Data(line.utf8))
                if data.count > 256 * 1024 { data = data.suffix(192 * 1024) }
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    /**
     * Schedules cleanup of interrupted exports when there is no active deck load.
     */
    func removeStaleNativeSources() async {
        guard !staleSourcesCleaned, nativeMusic.loadOwners.isEmpty else { return }
        staleSourcesCleaned = true
        let root = store.root
        let removed = await nativeMusic.files.run { () -> Int in
            let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
            var count = 0
            for name in names where MusicTemporaryDirectory.isInterrupted(name) {
                if (try? FileManager.default.removeItem(at: root.appendingPathComponent(name))) != nil { count += 1 }
            }
            return count
        }
        if removed > 0 { logAnalysis("Removed \(removed) interrupted temporary exports") }
    }

    /// A loaded mix has no full analysis. Apply its first-minute grid and key once.
    func applyAnalysisHintIfNeeded(trackID: String) async {
        guard !analysisHints.entries.isEmpty, let track = library.track(id: trackID), track.grid == nil,
            !track.preparation.gridIsManual,
            let source = track.musicLibrarySources?.first(where: { analysisHints.entries[$0.id] != nil }),
            let hint = analysisHints.entries[source.id]
        else { return }
        do {
            if let updated = try await service.applyMixHint(hint, for: source, matching: track) {
                adoptLibrary(updated)
            }
        } catch is CancellationError {
            return
        } catch {
            logAnalysis("Could not apply mix grid: \(error.localizedDescription)")
        }
    }
}
