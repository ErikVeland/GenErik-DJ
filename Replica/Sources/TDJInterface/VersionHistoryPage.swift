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
        ("1.5.1", [
            "Smoother mixing under load. Keep the playing deck going while you load the next track or record your set.",
            "More dependable Play, Stop and Sync during rapid mixer moves. Tap Play again to cancel a queued start.",
            "Smoother Key Lock changes when both decks change tempo, engage Sync or repeat Loop Stutter slices.",
            "More precise loops, Hotcues and SuperSlicer. Slice releases and loop exits follow Flux, and a late overview jump leaves the playhead at the end of the track if playback has already finished.",
            "Edit beat grids with magnetic snapping. Adjust tempo, phase and downbeat while the other deck keeps playing.",
            "Find usable tracks sooner. Recommendations favour music ready to load, and the playhead starts at the beginning of a newly loaded track.",
        ]),
        ("1.5", [
            "Global sharing for track analysis. Get your music ready to mix faster with a shared pool of over 93,000 analysed tracks. GenErik DJ can reuse beat and key analysis when it finds an exact match for a downloaded track in your Music library. Choose whether to use shared analysis, contribute your own automatic results, or both.",
            "Faster launch and more responsive mixing. On iPad, both waveforms scroll with less work while you mix, move panes or record the screen.",
            "Get back to your set sooner. Your cached Music library and last tracks appear while audio prepares in the background. Playheads, loops, Sync and Key Lock return with both decks stopped.",
            "Start synced tracks with Beat Lock. Play matches the position in the bar when it is less than one beat ahead. Otherwise it lines up the nearest beat and queues the start. Tap Play again to cancel.",
            "Scrub and pinch the overview stripe to preview a track position. Tap the detailed waveform to jump there and follow playback again. With Sync off, the jump is immediate. With Sync on, Quantize Size sets the timing.",
            "Move or resize a loop with two fingers while you use EQ or the crossfader. Adjust EQ with two fingers. Flux controls where playback resumes when you leave a loop or release a slice.",
            "Track suggestions learn from tracks you mix together and give recent Music downloads more weight. The library shows more available artwork.",
            "Feel the A/B loader settle on iPad. On compatible iPhones, haptics mark loading, loop steps, pane stops and the crossfader centre.",
            "Find the installed version, build number and release history in Help & About.",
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
