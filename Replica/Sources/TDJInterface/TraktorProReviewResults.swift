import SwiftUI

struct TraktorProReviewResults: View {
    let review: ExternalLibrarySettingsReview
    let apply: () -> Void
    let chooseConflict: (ExternalLibrarySettingsReview.Conflict) -> Void

    @ViewBuilder var body: some View {
        if review.hasVerifiedKeys == false {
            Text("No linked tracks have a verified key.").foregroundStyle(.secondary)
        } else if review.hasVerifiedGrids == false {
            Text("No linked tracks have a verified fixed beat grid.").foregroundStyle(.secondary)
        } else if review.localChanges.isEmpty && review.externalChanges.isEmpty && review.conflicts.isEmpty {
            Text("No changes in the fields reviewed.").foregroundStyle(.secondary)
        }
        if review.canConfirmMatches {
            if review.source.playlistReview == nil {
                Button("Record matching keys", action: apply)
            } else {
                Button("Record matching order", action: apply)
            }
        }
        if !review.localChanges.isEmpty {
            Section("Proposed changes in GenErik DJ") {
                ForEach(review.localChanges) { changeRow($0) }
                Button("Apply to GenErik DJ", action: apply).disabled(!review.canApply)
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
                            Button("Use Traktor Pro value") { chooseConflict(conflict) }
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
}
