import SwiftUI
import TDJCore
import UniformTypeIdentifiers

struct RekordboxLinkSettingsView: View {
    private enum ImportTarget {
        case export
        case media(RekordboxExportSelection.Record)

        var contentType: UTType {
            switch self {
            case .export: .xml
            case .media: .audio
            }
        }
    }

    private struct SelectedMedia: Identifiable {
        let record: RekordboxExportSelection.Record
        let url: URL
        var id: String { record.id }
    }

    private let settings: RekordboxLinkSettings
    @State private var saved: [ExternalLibrarySavedLink] = []
    @State private var selection: RekordboxExportSelection?
    @State private var selectedRecord: RekordboxExportSelection.Record?
    @State private var media: [String: SelectedMedia] = [:]
    @State private var preview: RekordboxLinkReview?
    @State private var cueCoverage = RekordboxCueCoverage()
    @State private var reviewingLink: ExternalLibrarySavedLink?
    @State private var pickingRecord = false
    @State private var presentingImporter = false
    @State private var importTarget = ImportTarget.export
    @State private var operation: Task<Void, Never>?
    @State private var progress: String?
    @State private var errorMessage: String?

    init(model: ReplicaModel) { settings = .init(model: model) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsGroup("Saved rekordbox exports") {
                if saved.isEmpty {
                    Text("No saved links.").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(saved) { link in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(link.title).font(.subheadline)
                        LabeledContent("Linked tracks", value: String(link.trackCount))
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Review changes", systemImage: "checklist") { reviewingLink = link }
                            .disabled(operation != nil)
                    }
                }
            }
            SettingsGroup("Link tracks") {
                Button("Choose rekordbox export", systemImage: "doc") { choose(.export) }
                if let selection {
                    Text(selection.url.lastPathComponent).font(.caption).foregroundStyle(.secondary)
                    Button("Choose a record to link", systemImage: "music.note.list") { pickingRecord = true }
                        .disabled(selection.records.isEmpty)
                    if let selectedRecord {
                        Text(selectedRecord.title).font(.subheadline)
                        Button("Choose audio for this record", systemImage: "folder") { choose(.media(selectedRecord)) }
                    }
                }
                ForEach(media.values.sorted { $0.id < $1.id }) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.record.title).font(.subheadline)
                            Text(item.url.lastPathComponent).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Remove", systemImage: "xmark.circle") {
                            media[item.id] = nil
                            preview = nil
                        }.labelStyle(.iconOnly).accessibilityLabel("Remove audio for \(item.record.title)")
                    }
                }
                if let selection, !media.isEmpty {
                    RekordboxCueCoverageControls(coverage: $cueCoverage)
                    Button("Review matches", systemImage: "checklist") {
                        let files = media.mapValues(\.url)
                        let coverage = cueCoverage
                        run("Checking audio matches…") {
                            preview = try await settings.prepare(selection, mediaByNativeID: files, coverage: coverage)
                        }
                    }
                }
                if let preview {
                    ForEach(preview.matches, id: \.nativeID) { match in
                        LabeledContent(
                            match.vendorTitle ?? media[match.nativeID]?.record.title ?? match.nativeID,
                            value: match.localTitle)
                    }
                    Button("Save links", systemImage: "link") {
                        run("Saving links…") {
                            try await settings.save(preview)
                            selection = nil
                            selectedRecord = nil
                            media = [:]
                            self.preview = nil
                            saved = try await settings.savedLinks()
                        }
                    }
                }
            }.disabled(operation != nil)
            if let progress { ProgressView(progress) }
            if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(.red) }
        }
        .task {
            do { saved = try await settings.savedLinks() } catch is CancellationError {} catch { show(error) }
        }
        .onDisappear { operation?.cancel() }
        .onChange(of: cueCoverage) { _, _ in preview = nil }
        .sheet(item: $reviewingLink) { link in
            RekordboxSettingsReviewView(title: link.title, libraryID: link.id, settings: settings)
        }
        .fileImporter(isPresented: $presentingImporter, allowedContentTypes: [importTarget.contentType]) { result in
            switch result {
            case .success(let url): imported(url)
            case .failure(let error): show(error)
            }
        }
        .sheet(isPresented: $pickingRecord) {
            if let selection {
                RekordboxTrackPicker(records: selection.records) { selectedRecord = $0 }
            }
        }
    }

    private func choose(_ target: ImportTarget) {
        importTarget = target
        presentingImporter = true
    }

    private func imported(_ url: URL) {
        switch importTarget {
        case .export:
            run("Reading rekordbox export…") {
                let inspected = try await settings.inspect(url)
                try Task.checkCancellation()
                selection = inspected
                selectedRecord = nil
                media = [:]
                preview = nil
                cueCoverage = .init()
            }
        case .media(let record):
            media[record.id] = .init(record: record, url: url)
            preview = nil
            errorMessage = nil
        }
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

private struct RekordboxTrackPicker: View {
    private static let searchWork = BackgroundFileWork(label: "org.generikdj.rekordbox-record-search")
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var matches: [RekordboxExportSelection.Record] = []
    let records: [RekordboxExportSelection.Record]
    let select: (RekordboxExportSelection.Record) -> Void

    var body: some View {
        NavigationStack {
            List(matches) { record in
                Button {
                    select(record)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(record.title)
                        if record.fileName != record.title {
                            Text(record.fileName).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.buttonStyle(.plain)
            }
            .navigationTitle("Choose a rekordbox record")
            .searchable(text: $search, prompt: "Track name or file name")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .task(id: search) {
            let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
            let records = records
            let filtered = await Self.searchWork.run {
                guard !query.isEmpty else { return records }
                return records.filter {
                    $0.title.localizedStandardContains(query) || $0.fileName.localizedStandardContains(query)
                }
            }
            if !Task.isCancelled { matches = filtered }
        }
    }
}
