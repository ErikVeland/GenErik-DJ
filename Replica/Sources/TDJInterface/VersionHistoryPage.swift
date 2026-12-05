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
        ("1.5", [
            "Open your saved decks and cached Music library sooner. The app restores playhead positions, active loops, Sync and Key Lock with both decks stopped.",
            "With Sync and Beat Lock on, Play starts at the matching point in the bar if it is less than one beat ahead. Otherwise, Play rounds to the nearest beat and queues the start. Tap Play again to cancel.",
            "Move or resize a loop with two fingers while you use EQ or the crossfader. Flux keeps musical time when you exit a loop or release a slice in Freeze, Loop Slicer or SuperSlicer.",
            "Feel the A/B loader settle into place on iPad. On compatible phones, haptics mark loading, loop steps, pane stops and the crossfader centre.",
            "See more local track artwork. Track suggestions learn from the tracks you mix together and give recent downloads more weight.",
            "Find the installed version, build number and release notes in Help & About.",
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
