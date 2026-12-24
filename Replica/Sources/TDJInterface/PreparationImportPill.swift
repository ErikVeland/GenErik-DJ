import SwiftUI
import TDJCore

/// Unobtrusive background-import status. Never takes input and fades when finished.
struct PreparationImportPill: View {
    let progress: PreparationImportProgress
    var body: some View {
        HStack(spacing: 6) {
            Text(progress.text).font(.system(size: 10).monospacedDigit()).lineLimit(1).foregroundStyle(
                progress.message == nil ? Color(white: 0.75) : Color.orange.opacity(0.85))
            if progress.message == nil || progress.isLibraryAnalysis {
                ProgressView(value: progress.fraction).progressViewStyle(.linear).frame(width: 60).tint(
                    PerformancePalette.cyan)
            }
        }.padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(Color.white.opacity(0.07)))
            .allowsHitTesting(false).accessibilityElement(children: .ignore).accessibilityLabel(progress.text)
    }
}

@MainActor struct LibraryAnalysisResumeControl: View {
    let model: ReplicaModel
    @State private var confirmsEnd = false
    @State private var showsStopMessage = false
    private func resume(confirmEnd: Bool = false) {
        switch model.requestLibraryAnalysisResume(confirmEndPerformance: confirmEnd) {
        case .needsEndConfirmation: confirmsEnd = true
        case .waitingForStoppedDecks: showsStopMessage = true
        case .requested: break
        }
    }

    var body: some View {
        Button {
            resume()
        } label: {
            Label("Resume", systemImage: "play.circle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(PerformancePalette.cyan)
                .padding(.horizontal, 5).frame(minHeight: 44)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("Resume library analysis")
            .confirmationDialog("End the current performance?", isPresented: $confirmsEnd, titleVisibility: .visible) {
                Button("End Performance and Resume") { resume(confirmEnd: true) }
                    .disabled(!model.canEndPerformance)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(model.canEndPerformance
                     ? "This ends the current session and allows background analysis to resume."
                     : "Stop all decks, sample pads and recording before ending the performance.")
            }
            .alert("Analysis is waiting for playback", isPresented: $showsStopMessage) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Stop the decks, sample pads and recording, then resume library analysis.")
            }
    }
}

struct LibraryAnalysisFooter: View {
    let model: ReplicaModel
    let progress: PreparationImportProgress
    var showsProgress = true
    @State private var backgroundRequestFailed = false

    private var backgroundButtonTitle: LocalizedStringKey {
        switch model.backgroundAnalysisStatus {
        case .idle: "Analyse in Background"
        case .queued: "Background Analysis Queued"
        case .running: "Background Analysis Running"
        }
    }

    private var showsBackgroundButton: Bool {
        #if os(iOS)
            if #available(iOS 26, *) {
                return progress.isLibraryAnalysis
                    && (model.libraryAnalysisNeedsWork || model.backgroundAnalysisStatus != .idle)
            }
        #endif
        return false
    }

    var body: some View {
        let showsResume = progress.isLibraryAnalysis && model.libraryAnalysisCanResume
        if showsProgress || showsBackgroundButton || showsResume {
            HStack(spacing: 8) {
                if showsProgress { PreparationImportPill(progress: progress) }
                Spacer(minLength: 0)
                if showsResume { LibraryAnalysisResumeControl(model: model) }
                #if os(iOS)
                    if #available(iOS 26, *), showsBackgroundButton {
                        Button {
                            guard model.backgroundAnalysisStatus == .idle else { return }
                            backgroundRequestFailed = !ReplicaLifecycle.continueLibraryAnalysis(model)
                        } label: {
                            Text(backgroundButtonTitle)
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(PerformancePalette.cyan)
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .disabled(
                                model.backgroundAnalysisStatus != .idle || model.arrangementPlaybackActive
                                    || model.isRecording || model.recordingFinishing
                            )
                            .alert("Background analysis could not start", isPresented: $backgroundRequestFailed) {
                                Button("OK", role: .cancel) {}
                            } message: {
                                Text("Keep GenErik DJ open to continue analysis, or try again later.").lineLimit(nil)
                            }
                    }
                #endif
            }.padding(.horizontal, 22).frame(height: showsBackgroundButton || showsResume ? 44 : 36).background(
                PerformancePalette.panel)
        }
    }
}

/// Counts downloaded Music entries, including those not yet registered in the workspace.
struct LibraryAnalysisCoverage: Equatable, Sendable {
    var analysed = 0
    var missing = 0
    var deep = 0
    var catalogueKnown: Bool

    // Unknown catalogue coverage is not evidence that every download is ready.
    var isComplete: Bool { catalogueKnown && missing == 0 && deep == analysed }
    var deferredDeepCount: Int { max(0, analysed - deep) }
    func isCompleteForDevice(deepCapable: Bool, localWorkRemaining: Bool) -> Bool {
        catalogueKnown && missing == 0 && !localWorkRemaining && (deepCapable ? deep == analysed : true)
    }

    nonisolated init(_ tracks: [Track], catalog: MusicLibraryCatalog?) {
        catalogueKnown = catalog != nil
        let entries: [Track?]
        if let catalog {
            entries = MusicLibraryReconciliation(catalog: catalog, tracks: tracks).entries
                .filter { $0.item.isOnDevice }.map(\.track)
        } else {
            entries = tracks.filter { $0.musicLibrarySources?.contains(where: { $0.platform == .iosMusic }) == true }
                .map(Optional.some)
        }
        for entry in entries {
            if let track = entry, CloudPreparationArchive.hasAudioIdentity(track),
                track.analysis.musicalAnalysisDeferred != true {
                analysed += 1
                if !DeepAnalysisProfile.current.needsAnalysis(after: track.analysis.deepBeatAnalysis) { deep += 1 }
            } else {
                missing += 1
            }
        }
    }
}

#if os(iOS)
@MainActor struct IPadLibraryAnalysisSummary: View {
    let model: ReplicaModel
    let counts: LibraryAnalysisCoverage?

    private var progressText: String? {
        if let progress = model.analysisProgress, progress.isLibraryAnalysis {
            if progress.total > 0, progress.message == nil {
                return "\(progress.title) · \(progress.done)/\(progress.total)"
            }
            return progress.text
        }
        if model.cloudBusy { return model.cloudStatus }
        if model.sharedAnalysisRetryAt > Date() {
            return "Pool lookup waiting to retry"
        }
        return model.nativeMusic.conditions.pauseMessage
    }

    private var coverageText: String {
        guard let counts else { return "Reading saved analysis…" }
        let scope = counts.catalogueKnown ? "downloads" : "registered"
        let deferred = !AnalysisExecution.supportsAcceleration && counts.deferredDeepCount > 0
            ? " · \(counts.deferredDeepCount) deep deferred" : ""
        return "\(counts.analysed)/\(counts.analysed + counts.missing) \(scope) analysed · \(counts.deep) deep" + deferred
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Text(coverageText)
                if let progressText { Text(progressText).foregroundStyle(.secondary) }
                if let progress = model.analysisProgress, progress.isLibraryAnalysis, progress.message == nil, progress.total > 0 {
                    ProgressView(value: progress.fraction).progressViewStyle(.linear).frame(width: 60).tint(PerformancePalette.cyan)
                }
            }.fixedSize(horizontal: true, vertical: false)
            HStack(spacing: 8) {
                Text(coverageText).fixedSize(horizontal: true, vertical: false)
                if let progressText, model.analysisProgress?.message != nil || model.analysisProgress?.total == 0 {
                    Text(progressText).lineLimit(1).foregroundStyle(.secondary).layoutPriority(1)
                } else if let progress = model.analysisProgress, progress.isLibraryAnalysis, progress.total > 0 {
                    Text("\(progress.done)/\(progress.total)").foregroundStyle(.secondary)
                    ProgressView(value: progress.fraction).progressViewStyle(.linear).frame(width: 40)
                } else if let progressText {
                    Text(progressText).lineLimit(1).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 6) {
                if let counts { Text("\(counts.analysed)/\(counts.analysed + counts.missing) · \(counts.deep) deep") }
                if let progressText, model.analysisProgress?.message != nil || model.analysisProgress?.total == 0 {
                    Text(progressText).lineLimit(1).foregroundStyle(.secondary).layoutPriority(1)
                } else if let progress = model.analysisProgress, progress.isLibraryAnalysis, progress.total > 0 {
                    Text("\(progress.done)/\(progress.total)").foregroundStyle(.secondary)
                    ProgressView(value: progress.fraction).progressViewStyle(.linear).frame(width: 26)
                } else if let progressText {
                    Text(progressText).lineLimit(1).foregroundStyle(.secondary)
                }
            }
        }
        .font(.caption.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([coverageText, progressText].compactMap { $0 }.joined(separator: ". "))

    }
}
#endif
