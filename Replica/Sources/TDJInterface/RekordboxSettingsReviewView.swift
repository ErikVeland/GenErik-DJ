import SwiftUI
import TDJCore
import UniformTypeIdentifiers

struct RekordboxCueCoverageControls: View {
    @Binding var coverage: ExternalLibraryCueCoverage

    var body: some View {
        Toggle("Export includes all Hot Cues", isOn: $coverage.hotCues)
        Toggle("Export includes all memory cues and loops", isOn: $coverage.memoryMarks)
    }
}

struct RekordboxSettingsReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var coverage = ExternalLibraryCueCoverage()
    @State private var keyNotation: KeyNotation?
    @State private var review: ExternalLibrarySettingsReview?
    @State private var choosingPlaylistReport = false
    @State private var selectedConflict: ExternalLibrarySettingsReview.Conflict?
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
                Section("Musical keys") {
                    Picker("Export key notation", selection: $keyNotation) {
                        Text("Select notation").tag(nil as KeyNotation?)
                        Text("Musical key").tag(KeyNotation.musical as KeyNotation?)
                        Text("Camelot").tag(KeyNotation.camelot as KeyNotation?)
                        Text("Open Key").tag(KeyNotation.openKey as KeyNotation?)
                    }
                    Button("Review keys") {
                        guard let keyNotation else { return }
                        run("Comparing keys…") {
                            review = try await settings.reviewKeys(libraryID: libraryID, notation: keyNotation)
                        }
                    }.disabled(keyNotation == nil)
                }.disabled(operation != nil)
                Section("Cue coverage") {
                    RekordboxCueCoverageControls(coverage: $coverage)
                    Button("Review cues and loops") {
                        run("Comparing cues and loops…") {
                            review = try await settings.reviewCues(libraryID: libraryID, coverage: coverage)
                        }
                    }.disabled(!coverage.includesCues)
                }.disabled(operation != nil)
                Section("Playlists") {
                    NavigationLink("Link playlists and folders") {
                        RekordboxPlaylistLinksView(libraryID: libraryID, settings: settings)
                    }
                    Button("Review playlist changes", systemImage: "checklist") { choosingPlaylistReport = true }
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
        .fileImporter(isPresented: $choosingPlaylistReport, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let reportURL):
                run("Comparing playlists…") {
                    review = try await settings.reviewPlaylists(libraryID: libraryID, reportURL: reportURL)
                }
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
        .onChange(of: coverage) { _, _ in
            if case .cues? = review?.source { review = nil }
        }
        .onChange(of: keyNotation) { _, _ in
            if case .preparation(let preparation)? = review?.source, preparation.keyNotation != nil { review = nil }
        }
        .alert(
            "Use rekordbox value?",
            isPresented: Binding(
                get: { selectedConflict != nil }, set: { if !$0 { selectedConflict = nil } }),
            presenting: selectedConflict
        ) { conflict in
            Button("Use rekordbox value") {
                guard let review else { return }
                run("Applying choice…") {
                    try await settings.useRekordboxValue(for: conflict.id, in: review)
                    self.review = nil
                    message = "Saved the selected change in GenErik. Compare again to review other changes."
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { conflict in
            Text(
                "Apply the rekordbox value for \(ExternalLibrarySettingsReview.title(for: conflict.field)) on \(conflict.track.title)."
            )
        }
        .onDisappear { operation?.cancel() }
    }

    @ViewBuilder private func results(_ review: ExternalLibrarySettingsReview) -> some View {
        if review.hasVerifiedKeys == false {
            Text("No linked tracks have a readable key in this notation.").foregroundStyle(.secondary)
        } else if review.localChanges.isEmpty && review.externalChanges.isEmpty && review.conflicts.isEmpty {
            Text("No changes in the fields reviewed.").foregroundStyle(.secondary)
        }
        if review.canConfirmMatches {
            Button("Record matching \(review.matchingFields)") { apply(review) }.disabled(operation != nil)
        }
        if !review.localChanges.isEmpty {
            Section("Proposed changes in GenErik") {
                ForEach(review.localChanges) { changeRow($0) }
                if review.hasUnlinkedDestination {
                    Text("Link the destination folder before applying these changes.").foregroundStyle(.secondary)
                }
                Button("Apply to GenErik") { apply(review) }.disabled(operation != nil || !review.canApply)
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
                        Text(ExternalLibrarySettingsReview.title(for: conflict.field)).foregroundStyle(.secondary)
                        LabeledContent("Last agreed", value: conflict.common)
                        LabeledContent("GenErik", value: conflict.local)
                        LabeledContent("rekordbox", value: conflict.external)
                        if conflict.canUseExternal {
                            Button("Use rekordbox value") { selectedConflict = conflict }.disabled(operation != nil)
                        }
                    }
                }
            }
        }
    }

    private func apply(_ review: ExternalLibrarySettingsReview) {
        run("Applying review…") {
            try await settings.apply(review)
            self.review = nil
            message =
                review.canConfirmMatches
                ? "Recorded the matching \(review.matchingFields)."
                : "Saved changes in GenErik. Compare again to see any remaining changes."
        }
    }

    private func changeRow(_ change: ExternalLibrarySettingsReview.Change) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(change.track.title).font(.headline)
            Text(ExternalLibrarySettingsReview.title(for: change.field)).foregroundStyle(.secondary)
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
