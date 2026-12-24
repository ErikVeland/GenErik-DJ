import SwiftUI

@MainActor struct SharedAnalysisSettings: View {
    let model: ReplicaModel
    @AppStorage(ReplicaModel.useGlobalAnalysisKey) private var useSharedAnalysis = false
    @AppStorage(ReplicaModel.includeOtherDownloadsKey) private var includeOtherDownloads = false
    @AppStorage(ReplicaModel.contributeGlobalAnalysisKey) private var contributeAnalysis = false

    var body: some View {
        SettingsDetailPage("Global analysis pool") {
            SettingsGroup("Shared tracks") { SharedAnalysisCount(model: model) }
            SettingsGroup("Sharing") {
                SharedAnalysisChoices(useSharedAnalysis: $useSharedAnalysis, contributeAnalysis: $contributeAnalysis,
                                      includeOtherDownloads: $includeOtherDownloads)
            }
        }
        .onChange(of: useSharedAnalysis) { _, enabled in
            model.nativeMusic.checkedPoolIdentities.removeAll()
            model.nativeMusic.priorityPoolRetryAt = .distantPast
            if enabled { model.sharedAnalysisRetryAt = .distantPast }
            else {
                includeOtherDownloads = false
                model.sharedAnalysisPageTask?.cancel()
                if model.cloudSyncIsAutomatic { model.cancelCloudSyncForPlayback() }
            }
        }
        .onChange(of: includeOtherDownloads) { _, _ in
            model.nativeMusic.checkedPoolIdentities.removeAll()
            model.nativeMusic.priorityPoolRetryAt = .distantPast
            model.sharedAnalysisPageTask?.cancel()
            if model.cloudSyncIsAutomatic { model.cancelCloudSyncForPlayback() }
            model.sharedAnalysisRetryAt = .distantPast
        }
        .onChange(of: contributeAnalysis) { _, enabled in
            if enabled { model.sharedAnalysisNextSubmission = .distantPast }
            else if model.cloudSyncIsAutomatic { model.cancelCloudSyncForPlayback() }
        }
    }
}

@MainActor private struct SharedAnalysisCount: View {
    let model: ReplicaModel
    @AppStorage("globalAnalysisLastTotal") private var lastTotal = -1

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let total = model.sharedAnalysisTotal ?? (lastTotal >= 0 ? lastTotal : nil) {
                Text(total.formatted() + " shared tracks")
                    .font(.title2.monospacedDigit())
                if !model.sharedAnalysisTotalIsCurrent {
                    Text("Last successful count").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Shared track count unavailable").font(.callout)
            }
        }
        .task {
            while !Task.isCancelled {
                model.refreshSharedAnalysisTotal()
                do { try await Task.sleep(for: .seconds(30)) }
                catch { return }
            }
        }
        .onChange(of: model.sharedAnalysisTotal, initial: true) { _, total in
            if let total { lastTotal = total }
        }
        .onDisappear {
            model.sharedAnalysisTotalTask?.cancel()
            model.sharedAnalysisTotalIsCurrent = false
        }
    }
}

@MainActor private struct SharedAnalysisChoices: View {
    @Binding var useSharedAnalysis: Bool
    @Binding var contributeAnalysis: Bool
    var includeOtherDownloads: Binding<Bool>? = nil

    var body: some View {
        Toggle("Use shared analysis", isOn: $useSharedAnalysis)
        Text("Reuse beat and key analysis when a track in a downloaded Music playlist matches the exact audio in the pool.")
            .font(.caption).foregroundStyle(.secondary)
        if useSharedAnalysis, let includeOtherDownloads {
            Toggle("Include downloads outside playlists", isOn: includeOtherDownloads)
            Text("Check audio identifiers for other downloaded Music tracks. This does not turn on contributions.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Toggle("Contribute analysis", isOn: $contributeAnalysis)
        Text("Send completed automatic beat and key analysis and an audio fingerprint for review when both decks are idle. Each submission is linked to your iCloud account.")
            .font(.caption).foregroundStyle(.secondary)
        Text("Audio files, track and playlist details, cue points and manual beatgrid edits stay on your device or in your private iCloud storage.")
            .font(.caption).foregroundStyle(.secondary)
    }
}

#if os(iOS)
@MainActor struct SharedAnalysisOptIn: View {
    static let preferenceKey = "didAnswerSharedAnalysisOptInV1"

    let model: ReplicaModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SharedAnalysisOptIn.preferenceKey) private var didAnswerSharedAnalysisOptIn = false
    @AppStorage(ReplicaModel.useGlobalAnalysisKey) private var useSharedAnalysis = false
    @AppStorage(ReplicaModel.contributeGlobalAnalysisKey) private var contributeAnalysis = false
    @State private var useChoice = false
    @State private var contributeChoice = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SharedAnalysisCount(model: model)
                    Text("Shared analysis can save preparation time. Choose whether to use it or help grow the pool.")
                }
                Section {
                    SharedAnalysisChoices(useSharedAnalysis: $useChoice, contributeAnalysis: $contributeChoice)
                } footer: {
                    Text("You can change either choice in Settings under Library & Preparation.")
                }
            }
            .navigationTitle("Shared analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Continue") {
                        useSharedAnalysis = useChoice
                        contributeAnalysis = contributeChoice
                        if useChoice { model.sharedAnalysisRetryAt = .distantPast }
                        if contributeChoice { model.sharedAnalysisNextSubmission = .distantPast }
                        didAnswerSharedAnalysisOptIn = true
                        dismiss()
                    }
                }
            }
            .onAppear {
                useChoice = useSharedAnalysis
                contributeChoice = contributeAnalysis
            }
        }
        .interactiveDismissDisabled()
    }
}
#endif
