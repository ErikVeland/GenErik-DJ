import SwiftUI

struct RekordboxCueCoverageControls: View {
    @Binding var coverage: RekordboxCueCoverage

    var body: some View {
        Toggle("Export includes all Hot Cues", isOn: $coverage.hotCues)
        Toggle("Export includes all memory cues and loops", isOn: $coverage.memoryMarks)
    }
}

struct RekordboxSettingsReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var coverage = RekordboxCueCoverage()
    @State private var review: RekordboxSettingsReview?
    @State private var operation: Task<Void, Never>?
    @State private var progress: String?
    @State private var message: String?
    @State private var errorMessage: String?
    let title: String
    let libraryID: String
    let settings: RekordboxLinkSettings

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Review beat grids") {
                        run("Comparing beat grids…") { review = try await settings.reviewGrids(libraryID: libraryID) }
                    }
                }.disabled(operation != nil)
                Section("Cue coverage") {
                    RekordboxCueCoverageControls(coverage: $coverage)
                    Button("Review cues and loops") {
                        run("Comparing cues and loops…") {
                            review = try await settings.reviewCues(libraryID: libraryID, coverage: coverage)
                        }
                    }.disabled(!coverage.includesCues)
                }.disabled(operation != nil)
                if let review { results(review) }
                if let progress { ProgressView(progress) }
                if let message { Text(message).foregroundStyle(.secondary) }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .onChange(of: coverage) { _, _ in
            if case .cues? = review?.source { review = nil }
        }
        .onDisappear { operation?.cancel() }
    }

    @ViewBuilder private func results(_ review: RekordboxSettingsReview) -> some View {
        if review.localChanges.isEmpty && review.externalChanges.isEmpty && review.conflicts.isEmpty {
            Text("No changes in the fields reviewed.").foregroundStyle(.secondary)
        }
        if !review.localChanges.isEmpty {
            Section("Proposed changes in GenErik") {
                ForEach(review.localChanges) { changeRow($0) }
                Button("Apply to GenErik") {
                    run("Applying reviewed changes…") {
                        try await settings.apply(review)
                        self.review = nil
                        message = "Saved changes in GenErik. Compare again to see any remaining changes."
                    }
                }.disabled(operation != nil || !review.canApply)
            }
        }
        if !review.externalChanges.isEmpty {
            Section("Pending changes in rekordbox") {
                ForEach(review.externalChanges) { changeRow($0) }
            }
        }
        if !review.conflicts.isEmpty {
            Section("Conflicts") {
                ForEach(review.conflicts) { conflict in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(conflict.track.title).font(.headline)
                        Text(RekordboxSettingsReview.title(for: conflict.field)).foregroundStyle(.secondary)
                        LabeledContent("Last agreed", value: conflict.common)
                        LabeledContent("GenErik", value: conflict.local)
                        LabeledContent("rekordbox", value: conflict.external)
                    }
                }
            }
        }
    }

    private func changeRow(_ change: RekordboxSettingsReview.Change) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(change.track.title).font(.headline)
            Text(RekordboxSettingsReview.title(for: change.field)).foregroundStyle(.secondary)
            Text(change.value).font(.subheadline.monospacedDigit())
        }
    }

    private func run(_ title: String, action: @escaping @MainActor () async throws -> Void) {
        guard operation == nil else { return }
        message = nil
        errorMessage = nil
        progress = title
        operation = Task {
            defer {
                operation = nil
                progress = nil
            }
            do { try await action() } catch is CancellationError {} catch {
                review = nil
                errorMessage =
                    error is WaveformWorkPaused
                    ? "Finish playback, loading or recording, then try again."
                    : error.localizedDescription
            }
        }
    }
}
