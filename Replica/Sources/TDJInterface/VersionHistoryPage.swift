import SwiftUI

struct VersionHistoryPage: View {
    private struct TestBuild: Decodable, Identifiable {
        let build: Int
        let notes: String
        var id: Int { build }
    }

    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    private static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    static let installedVersion = "Version \(version ?? "—") (\(build ?? "—"))"

    private static let testBuilds: [TestBuild] = {
        guard Bundle.main.object(forInfoDictionaryKey: "GenErikDeveloperAccess") as? String == "YES",
            let payload = Bundle.main.object(forInfoDictionaryKey: "GenErikTestBuildNotes") as? String,
            let data = Data(base64Encoded: payload),
            let history = try? JSONDecoder().decode([TestBuild].self, from: data),
            let build, history.first?.build == Int(build)
        else { return [] }
        return history
    }()

    private static let releases: [(version: String, notes: [String])] = [
        ("1.1.1", [
            "Opt in to the shared analysis pool to reuse beat and key analysis when a downloaded track matches.",
            "With Sync and Beat Lock on, Play starts immediately at a matching point in the same bar if it is less than one beat ahead. Otherwise, Play rounds to the nearest beat and queues the start. Tap Play again to cancel a queued start.",
        ]),
        ("1.0.1", [
            "Choose Open Key, Camelot or musical key names in Library & Preparation.",
            "Record a set and export the audio with a timed tracklist.",
        ]),
        ("1.0", [
            "Mix local tracks on two decks with layered waveforms, beat grids, loops, EQ and effects.",
        ]),
    ]

    var body: some View {
        SettingsDetailPage("Version history") {
            SettingsGroup("Installed version") {
                note(Self.installedVersion)
            }
            if !Self.testBuilds.isEmpty {
                Text("iPad test builds").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                ForEach(Self.testBuilds) { entry in
                    SettingsGroup("Build \(entry.build)") { note(entry.notes) }
                }
            }
            Text("Version notes").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            ForEach(Self.releases.filter { release in
                Self.version?.compare(release.version, options: .numeric) != .orderedAscending
            }, id: \.version) { release in
                SettingsGroup(release.version) {
                    ForEach(release.notes, id: \.self) { note($0) }
                }
            }
        }.lineLimit(nil).minimumScaleFactor(1)
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
