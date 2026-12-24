import SwiftUI
import TDJCore

struct LibraryGridEvidenceBadge: View {
    let classification: TrackGridClassification
    private var icon: String {
        switch classification.kind {
        case .fixed: "metronome"
        case .flexAccepted: "waveform.path"
        case .flexRecommended: "exclamationmark.circle"
        case .needsEvidence: "questionmark"
        }
    }
    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 12))
            .foregroundStyle(PerformancePalette.secondaryText)
            .accessibilityLabel(classification.kind.rawValue)
            .help(classification.kind.rawValue)
    }
}

struct LibraryGridEvidenceDetail: View {
    let classification: TrackGridClassification
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                LibraryGridEvidenceBadge(classification: classification).accessibilityHidden(true)
                Text(classification.kind.rawValue).font(.subheadline.weight(.semibold))
            }
            Text(classification.detail).font(.caption)
                .foregroundStyle(PerformancePalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(PerformancePalette.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14).padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}
