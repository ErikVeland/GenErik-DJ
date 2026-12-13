import SwiftUI
import TDJCore

struct TraktorProTrackReviewView: View {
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
                Section("Track preparation") {
                    Button("Compare fixed beat grids") {
                        run("Comparing beat grids…") {
                            review = try await settings.reviewGrids(libraryID: link.id)
                        }
                    }
                    Button("Compare musical keys") {
                        run("Comparing musical keys…") {
                            review = try await settings.reviewKeys(libraryID: link.id)
                        }
                    }
                }.disabled(operation != nil)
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
                if let review {
                    TraktorProReviewResults(
                        review: review,
                        apply: {
                            run("Applying review…") {
                                try await settings.applyTrackReview(review)
                                self.review = nil
                                message = "Saved the reviewed changes in GenErik DJ."
                            }
                        }, chooseConflict: { chosenConflict = $0 }
                    ).disabled(operation != nil)
                }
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
            if case .cues? = review?.source { review = nil }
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
