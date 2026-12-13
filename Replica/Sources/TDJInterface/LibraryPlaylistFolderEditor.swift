import SwiftUI
import TDJCore

struct LibraryPlaylistFolderEditor: View {
    enum Action: Hashable, Identifiable {
        case create
        case move(UUID)

        var id: Self { self }
        var playlistID: UUID? {
            if case .move(let id) = self { return id }
            return nil
        }
    }

    let action: Action
    let playlists: LibraryCollectionPlaylists

    @Environment(\.dismiss) private var dismiss
    @State private var choices: LibraryCollectionPlaylists.FolderChoices?
    @State private var name = ""
    @State private var folderID: UUID?
    @State private var saveTask: Task<Void, Never>?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let choices {
                    if let playlist = choices.playlist {
                        LabeledContent("Playlist", value: playlist.name)
                    } else {
                        TextField("Folder name", text: $name)
                    }
                    Picker(choices.playlist == nil ? "Parent folder" : "Destination folder", selection: $folderID) {
                        Text("Root").tag(nil as UUID?)
                        ForEach(choices.folders) { folder in Text(folder.title).tag(Optional(folder.id)) }
                    }
                } else if errorMessage == nil {
                    ProgressView("Reading playlist folders…")
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .disabled(saveTask != nil)
            .navigationTitle(action.playlistID == nil ? "New folder" : "Move playlist")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action.playlistID == nil ? "Create" : "Move", action: save).disabled(!canSave)
                }
            }
        }
        .task {
            do {
                let available = try await playlists.folderChoices(for: action.playlistID)
                try Task.checkCancellation()
                folderID = available.playlist?.parentFolderID
                choices = available
            } catch is CancellationError {} catch { show(error) }
        }
        .onDisappear { saveTask?.cancel() }
    }

    private var canSave: Bool {
        guard saveTask == nil, let choices else { return false }
        if let playlist = choices.playlist { return folderID != playlist.parentFolderID }
        return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        guard canSave, let choices else { return }
        let name = name
        let target = folderID
        errorMessage = nil
        saveTask = Task {
            defer { saveTask = nil }
            do {
                if let playlist = choices.playlist {
                    try await playlists.movePlaylist(playlist, to: target)
                } else {
                    try await playlists.addFolder(named: name, parentFolderID: target)
                }
                if !Task.isCancelled { dismiss() }
            } catch is CancellationError {} catch { show(error) }
        }
    }

    private func show(_ error: any Error) {
        switch error as? CoreError {
        case .staleContext: errorMessage = "The playlist changed. Open the folder editor again."
        case .invalidWorkspace(let message): errorMessage = message
        default: errorMessage = error.localizedDescription
        }
    }
}
