import SwiftUI
import TDJCore

struct TraktorProCueReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var coverage = ExternalLibraryCueCoverage()
    @State private var review: ExternalLibrarySettingsReview?
    @State private var chosenConflict: ExternalLibrarySettingsReview.Conflict?
    @State private var operation: Task<Void, Never>?
    @State private var progress: String?
    @State private var message: String?
    @State private var errorMessage: String?
    let link: ExternalLibrarySavedLink
    let settings: TraktorProLinkSettings

    var body: some View {
        NavigationStack {
            List {
                Section("Collection contents") {
                    Toggle("Includes all Hot Cues", isOn: $coverage.hotCues)
                    Toggle("Includes all memory cues and loops", isOn: $coverage.memoryMarks)
                    Button("Compare cues and loops") {
                        let coverage = coverage
                        run("Comparing cues and loops…") {
                            review = nil
                            review = try await settings.reviewCues(libraryID: link.id, coverage: coverage)
                        }
                    }.disabled(!coverage.includesCues)
                }.disabled(operation != nil)
                if let review { results(review).disabled(operation != nil) }
                if let progress { ProgressView(progress) }
                if let message { Text(message).foregroundStyle(.secondary) }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle(link.title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .onDisappear { operation?.cancel() }
        .onChange(of: coverage) { _, _ in
            review = nil
            message = nil
        }
        .alert(
            "Use Traktor Pro value?",
            isPresented: Binding(get: { chosenConflict != nil }, set: { if !$0 { chosenConflict = nil } }),
            presenting: chosenConflict
        ) { conflict in
            Button("Use Traktor Pro value") {
                guard let review else { return }
                run("Applying choice…") {
                    try await settings.useTraktorValue(for: conflict.id, in: review)
                    self.review = nil
                    message = "Saved the selected change in GenErik DJ."
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { conflict in
            Text("Replace \(ExternalLibrarySettingsReview.title(for: conflict.field)) on \(conflict.track.title).")
        }
    }

    @ViewBuilder private func results(_ review: ExternalLibrarySettingsReview) -> some View {
        if review.localChanges.isEmpty && review.externalChanges.isEmpty && review.conflicts.isEmpty {
            Text("No changes in the fields reviewed.").foregroundStyle(.secondary)
        }
        if !review.localChanges.isEmpty {
            Section("Proposed changes in GenErik DJ") {
                ForEach(review.localChanges) { changeRow($0) }
                Button("Apply to GenErik DJ") {
                    run("Applying review…") {
                        try await settings.applyCues(review)
                        self.review = nil
                        message = "Saved the reviewed changes in GenErik DJ."
                    }
                }.disabled(!review.canApply)
            }
        }
        if !review.externalChanges.isEmpty {
            Section("Pending changes in Traktor Pro") { ForEach(review.externalChanges) { changeRow($0) } }
        }
        if !review.conflicts.isEmpty {
            Section("Conflicts") {
                ForEach(review.conflicts) { conflict in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(conflict.track.title).font(.headline)
                        Text(ExternalLibrarySettingsReview.title(for: conflict.field)).foregroundStyle(.secondary)
                        LabeledContent("Last agreed", value: conflict.common)
                        LabeledContent("GenErik DJ", value: conflict.local)
                        LabeledContent("Traktor Pro", value: conflict.external)
                        if conflict.canUseExternal {
                            Button("Use Traktor Pro value") { chosenConflict = conflict }
                        }
                    }
                }
            }
        }
    }

    private func changeRow(_ change: ExternalLibrarySettingsReview.Change) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(change.track.title).font(.headline)
            Text(ExternalLibrarySettingsReview.title(for: change.field)).foregroundStyle(.secondary)
            Text(change.value).font(.subheadline.monospacedDigit())
        }
    }

    private func run(_ label: String, action: @escaping @MainActor () async throws -> Void) {
        guard operation == nil else { return }
        message = nil
        errorMessage = nil
        progress = label
        operation = Task {
            defer {
                operation = nil
                progress = nil
            }
            do { try await action() } catch is CancellationError {} catch {
                errorMessage =
                    error is WaveformWorkPaused
                    ? "Finish playback, loading or recording, then try again."
                    : error.localizedDescription
            }
        }
    }
}
