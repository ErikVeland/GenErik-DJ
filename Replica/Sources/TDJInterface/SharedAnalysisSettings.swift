import SwiftUI

@MainActor struct SharedAnalysisSettings: View {
    let model: ReplicaModel
    @AppStorage("globalAnalysisLastTotal") private var lastTotal = -1
    @AppStorage(ReplicaModel.useGlobalAnalysisKey) private var useSharedAnalysis = false
    @AppStorage(ReplicaModel.contributeGlobalAnalysisKey) private var contributeAnalysis = false

    var body: some View {
        SettingsDetailPage("Global analysis pool") {
            SettingsGroup("Analysed tracks") {
                if let total = model.sharedAnalysisTotal ?? (lastTotal >= 0 ? lastTotal : nil) {
                    Text(total, format: .number)
                        .font(.title2.monospacedDigit())
                        .accessibilityLabel("\(total.formatted()) analysed tracks")
                    if !model.sharedAnalysisTotalIsCurrent {
                        Text("Last successful count").font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Pool total unavailable").font(.callout)
                }
            }
            SettingsGroup("Sharing") {
                Toggle("Use shared analysis", isOn: $useSharedAnalysis)
                Text("Look up exact audio matches for downloaded Music playlists.")
                    .font(.caption).foregroundStyle(.secondary)

                Toggle("Contribute analysis", isOn: $contributeAnalysis)
                Text("While the decks are idle, send automatic analysis and an audio fingerprint for review. The submission is linked to your iCloud account. Audio files, playlist names, cue points and manual beatgrid edits stay out of the pool.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .task {
            while !Task.isCancelled {
                model.refreshSharedAnalysisTotal()
                do { try await Task.sleep(for: .seconds(30)) }
                catch { return }
            }
        }
        .onChange(of: model.sharedAnalysisTotal) { _, total in
            if let total { lastTotal = total }
        }
        .onDisappear {
            model.sharedAnalysisTotalTask?.cancel()
            model.sharedAnalysisTotalIsCurrent = false
        }
        .onChange(of: useSharedAnalysis) { _, enabled in
            if enabled { model.sharedAnalysisRetryAt = .distantPast }
            else if model.cloudSyncIsAutomatic { model.cancelCloudSyncForPlayback() }
        }
        .onChange(of: contributeAnalysis) { _, enabled in
            if enabled { model.sharedAnalysisNextSubmission = .distantPast }
            else if model.cloudSyncIsAutomatic { model.cancelCloudSyncForPlayback() }
        }
    }
}
