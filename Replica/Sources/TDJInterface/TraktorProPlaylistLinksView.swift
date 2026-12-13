import SwiftUI
import TDJCore

struct TraktorProPlaylistLinksView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selection: TraktorProPlaylistLinkSelection?
    @State private var vendorID: String?
    @State private var localID: UUID?
    @State private var review: ExternalLibrarySettingsReview?
    @State private var conflict: ExternalLibrarySettingsReview.Conflict?
    @State private var operation: Task<Void, Never>?
    @State private var progress: String?
    @State private var message: String?
    @State private var errorMessage: String?
    let link: ExternalLibrarySavedLink
    let settings: TraktorProLinkSettings

    var body: some View {
        NavigationStack {
            List {
                Section("Link existing playlists") {
                    Button("Refresh playlist choices", systemImage: "arrow.clockwise") {
                        run("Reading playlists…") { try await refreshChoices() }
                    }
                    if let selection {
                        if selection.vendorPlaylists.isEmpty || selection.localPlaylists.isEmpty {
                            Text("One or both libraries have no unlinked playlists.").foregroundStyle(.secondary)
                        } else {
                            pairing(selection)
                        }
                    }
                }.disabled(operation != nil)
                Section("Review order") {
                    Button("Compare playlist order") {
                        run("Comparing playlist order…") {
                            review = nil
                            review = try await settings.reviewPlaylists(libraryID: link.id)
                        }
                    }
                }.disabled(operation != nil)
                if let review {
                    TraktorProReviewResults(
                        review: review, apply: { apply(review) }, chooseConflict: { conflict = $0 }
                    ).disabled(operation != nil)
                }
                if let progress { ProgressView(progress) }
                if let message { Text(message).foregroundStyle(.secondary) }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("Traktor Pro playlists")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .task { run("Reading playlists…") { try await refreshChoices() } }
        .onDisappear { operation?.cancel() }
        .alert(
            "Use Traktor Pro playlist order?",
            isPresented: Binding(get: { conflict != nil }, set: { if !$0 { conflict = nil } }),
            presenting: conflict
        ) { choice in
            Button("Use Traktor Pro value") {
                if let review { apply(review, acceptingConflict: choice.id) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { choice in
            Text("Replace the order of \(choice.track.title) in GenErik DJ.")
        }
    }

    @ViewBuilder private func pairing(_ selection: TraktorProPlaylistLinkSelection) -> some View {
        Picker("Traktor Pro", selection: $vendorID) {
            Text("Select playlist").tag(nil as String?)
            ForEach(selection.vendorPlaylists) { playlist in Text(playlist.title).tag(Optional(playlist.id)) }
        }
        Picker("GenErik DJ", selection: $localID) {
            Text("Select playlist").tag(nil as UUID?)
            ForEach(selection.localPlaylists) { playlist in Text(playlist.title).tag(Optional(playlist.id)) }
        }
        Button("Save playlist link", systemImage: "link") {
            guard let vendorID, let localID else { return }
            run("Saving playlist link…") {
                try await settings.savePlaylistLink(selection, nativeID: vendorID, localID: localID)
                message = "Playlist link saved."
                try await refreshChoices()
            }
        }.disabled(vendorID == nil || localID == nil)
    }

    private func refreshChoices() async throws {
        selection = nil
        vendorID = nil
        localID = nil
        review = nil
        selection = try await settings.inspectPlaylistLinks(libraryID: link.id)
    }

    private func apply(_ review: ExternalLibrarySettingsReview, acceptingConflict index: Int? = nil) {
        run("Saving reviewed order…") {
            try await settings.applyPlaylistReview(review, acceptingConflict: index)
            self.review = nil
            message = review.canConfirmMatches ? "Recorded the matching order." : "Saved the order in GenErik DJ."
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
