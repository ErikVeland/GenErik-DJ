import SwiftUI
import TDJCore
import UniformTypeIdentifiers

extension TraktorProLinkSetup.Selection.Record: ExternalLibraryTrackRecord {}

struct TraktorProLinkSettingsView: View {
    private typealias Record = TraktorProLinkSetup.Selection.Record

    private enum ImportTarget {
        case collection
        case media(Record)

        var contentTypes: [UTType] {
            switch self {
            case .collection:
                [UTType(filenameExtension: "nml", conformingTo: .data) ?? .data, .xml]
            case .media:
                [.audio]
            }
        }
    }

    private struct ChosenAudio: Identifiable {
        let record: Record
        let url: URL
        var id: String { record.id }
    }

    private let settings: TraktorProLinkSettings
    @State private var saved: [ExternalLibrarySavedLink] = []
    @State private var checked: [String: TraktorProLinkSettings.LinkedAccess] = [:]
    @State private var selection: TraktorProLinkSetup.Selection?
    @State private var selectedRecord: Record?
    @State private var audio: [String: ChosenAudio] = [:]
    @State private var review: TraktorProLinkSetup.Review?
    @State private var choosingRecord = false
    @State private var reviewingCues: ExternalLibrarySavedLink?
    @State private var reviewingPlaylists: ExternalLibrarySavedLink?
    @State private var showingImporter = false
    @State private var importTarget: ImportTarget = .collection
    @State private var operation: Task<Void, Never>?
    @State private var progress: String?
    @State private var errorMessage: String?

    init(model: ReplicaModel) { settings = .init(model: model) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            savedCollections
            linkTracks
            if let progress { ProgressView(progress) }
            if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(.red) }
        }
        .task {
            do { saved = try await settings.savedLinks() } catch is CancellationError {} catch { show(error) }
        }
        .onDisappear { operation?.cancel() }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: importTarget.contentTypes) { result in
            switch result {
            case .success(let url): imported(url)
            case .failure(let error): show(error)
            }
        }
        .sheet(isPresented: $choosingRecord) {
            if let selection {
                ExternalLibraryTrackPicker(libraryName: "Traktor Pro", records: selection.records) {
                    selectedRecord = $0
                }
            }
        }
        .sheet(item: $reviewingCues) { link in
            TraktorProCueReviewView(link: link, settings: settings)
        }
        .sheet(item: $reviewingPlaylists) { link in
            TraktorProPlaylistLinksView(link: link, settings: settings)
        }
    }

    private var savedCollections: some View {
        SettingsGroup("Saved Traktor Pro collections") {
            if saved.isEmpty { Text("No saved links.").font(.caption).foregroundStyle(.secondary) }
            ForEach(saved) { link in
                VStack(alignment: .leading, spacing: 4) {
                    Text(link.title).font(.subheadline)
                    LabeledContent("Linked tracks", value: String(link.trackCount))
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Check saved access", systemImage: "checklist") {
                        run("Checking saved access…") {
                            checked[link.id] = nil
                            checked[link.id] = try await settings.checkSavedLink(link.id)
                        }
                    }
                    if let access = checked[link.id] {
                        Text("\(access.available) of \(access.total) linked audio files available.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Review cues and loops", systemImage: "waveform.path") { reviewingCues = link }
                    Button("Link and review playlists", systemImage: "music.note.list") { reviewingPlaylists = link }
                }
            }
        }.disabled(operation != nil)
    }

    private var linkTracks: some View {
        SettingsGroup("Link tracks") {
            Text("Use a disposable Traktor Pro 4 NML collection for this check.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Choose Traktor Pro collection", systemImage: "doc") { choose(.collection) }
            if let selection {
                Text(selection.collection.lastPathComponent).font(.caption).foregroundStyle(.secondary)
                if selection.records.isEmpty {
                    Text("This collection has no identifiable track records.").font(.caption).foregroundStyle(
                        .secondary)
                } else {
                    Button("Choose a record to link", systemImage: "music.note.list") { choosingRecord = true }
                }
                if let selectedRecord {
                    Text(selectedRecord.title).font(.subheadline)
                    Button("Choose audio for this record", systemImage: "folder") { choose(.media(selectedRecord)) }
                }
            }
            ForEach(audio.values.sorted { $0.id < $1.id }) { item in
                HStack {
                    LabeledContent(item.record.title, value: item.url.lastPathComponent)
                    Button("Remove", systemImage: "xmark.circle") {
                        audio[item.id] = nil
                        review = nil
                    }.labelStyle(.iconOnly).accessibilityLabel("Remove audio for \(item.record.title)")
                }
            }
            if let selection, !audio.isEmpty {
                Button("Review matches", systemImage: "checklist") {
                    let files = audio.mapValues(\.url)
                    run("Checking audio matches…") {
                        review = nil
                        review = try await settings.prepare(selection, mediaByNativeID: files)
                    }
                }
            }
            if let review {
                ForEach(review.matches, id: \.nativeID) { match in
                    LabeledContent(match.vendorTitle, value: match.localTitle)
                }
                Button("Save links", systemImage: "link") {
                    run("Saving links…") {
                        try await settings.save(review)
                        resetSelection()
                        saved = try await settings.savedLinks()
                    }
                }
            }
        }.disabled(operation != nil)
    }

    private func choose(_ target: ImportTarget) {
        importTarget = target
        showingImporter = true
    }

    private func imported(_ url: URL) {
        switch importTarget {
        case .collection:
            run("Reading Traktor Pro collection…") {
                resetSelection()
                selection = try await settings.inspect(url)
            }
        case .media(let record):
            audio[record.id] = .init(record: record, url: url)
            review = nil
            errorMessage = nil
        }
    }

    private func resetSelection() {
        selection = nil
        selectedRecord = nil
        audio = [:]
        review = nil
    }

    private func run(_ label: String, action: @escaping @MainActor () async throws -> Void) {
        guard operation == nil else { return }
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
