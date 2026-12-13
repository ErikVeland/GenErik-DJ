import SwiftUI
import UniformTypeIdentifiers

struct RekordboxPlaylistLinksView: View {
    let libraryID: String
    let settings: RekordboxLinkSettings

    @State private var selectingReport = false
    @State private var selection: RekordboxPlaylistLinkSelection?
    @State private var kind = RekordboxPlaylistLinkSelection.Kind.playlist
    @State private var vendorID: String?
    @State private var localID: UUID?
    @State private var operation: Task<Void, Never>?
    @State private var progress: String?
    @State private var message: String?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                Button("Choose playlist identity report", systemImage: "doc") { selectingReport = true }
                if let selection {
                    Text(selection.reportURL.lastPathComponent).foregroundStyle(.secondary)
                }
            }.disabled(operation != nil)
            if let selection {
                inputs(selection).disabled(operation != nil)
            }
            if let progress { ProgressView(progress) }
            if let message { Text(message).foregroundStyle(.secondary) }
            if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
        }
        .navigationTitle("Playlist and folder links")
        .onChange(of: kind) { _, _ in clearPair() }
        .onDisappear { operation?.cancel() }
        .fileImporter(isPresented: $selectingReport, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                selection = nil
                clearPair()
                run("Checking playlist identities…") {
                    selection = try await settings.inspectPlaylistLinks(libraryID: libraryID, reportURL: url)
                }
            case .failure(let error): show(error)
            }
        }
    }

    private func inputs(_ selection: RekordboxPlaylistLinkSelection) -> some View {
        let vendor = kind == .playlist ? selection.vendorPlaylists : selection.vendorFolders
        let local = kind == .playlist ? selection.localPlaylists : selection.localFolders
        return Section {
            Picker("Record type", selection: $kind) {
                ForEach(RekordboxPlaylistLinkSelection.Kind.allCases) { kind in
                    Text(kind.rawValue).tag(kind)
                }
            }
            if vendor.isEmpty || local.isEmpty {
                Text("No unlinked records of this type in one or both libraries.").foregroundStyle(.secondary)
            } else {
                Picker("rekordbox", selection: $vendorID) {
                    Text("Select record").tag(nil as String?)
                    ForEach(vendor) { entry in Text(entry.title).tag(Optional(entry.id)) }
                }
                Picker("GenErik", selection: $localID) {
                    Text("Select record").tag(nil as UUID?)
                    ForEach(local) { entry in Text(entry.title).tag(Optional(entry.id)) }
                }
                Button("Save link", systemImage: "link") {
                    guard let vendorID, let localID else { return }
                    let kind = kind
                    run("Saving link…") {
                        try await settings.savePlaylistLink(selection, kind: kind, nativeID: vendorID, localID: localID)
                        self.selection = nil
                        clearPair()
                        message = "Link saved."
                        self.selection = try await settings.inspectPlaylistLinks(
                            libraryID: libraryID, reportURL: selection.reportURL)
                    }
                }.disabled(vendorID == nil || localID == nil)
            }
        }
    }

    private func clearPair() {
        vendorID = nil
        localID = nil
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
            do { try await action() } catch is CancellationError {} catch { show(error) }
        }
    }

    private func show(_ error: any Error) {
        errorMessage =
            error is WaveformWorkPaused
            ? "Finish playback, loading or recording, then try again."
            : error.localizedDescription
    }
}
