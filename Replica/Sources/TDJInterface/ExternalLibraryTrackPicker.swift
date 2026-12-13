import SwiftUI

protocol ExternalLibraryTrackRecord: Identifiable, Sendable {
    var title: String { get }
    var fileName: String { get }
}

private let externalLibraryRecordSearch = BackgroundFileWork(label: "org.generikdj.external-library-record-search")

struct ExternalLibraryTrackPicker<Record: ExternalLibraryTrackRecord>: View {
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var matches: [Record] = []
    let libraryName: String
    let records: [Record]
    let select: (Record) -> Void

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
            .navigationTitle("Choose a \(libraryName) record")
            .searchable(text: $search, prompt: "Track name or file name")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .task(id: search) {
            let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
            let records = records
            let filtered = await externalLibraryRecordSearch.run {
                guard !query.isEmpty else { return records }
                return records.filter {
                    $0.title.localizedStandardContains(query) || $0.fileName.localizedStandardContains(query)
                }
            }
            if !Task.isCancelled { matches = filtered }
        }
    }
}
