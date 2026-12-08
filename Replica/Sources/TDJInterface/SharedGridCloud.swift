import CloudKit
import Foundation
import SwiftUI
import TDJCore

enum SharedGridCloud {
    static let intakeType = "SharedGridSubmissionV1"
    static let publishedType = "SharedCorrectedGridV1"
    static let field = "timing"

    static func find(for track: Track) async throws -> SharedGrid {
        let name = SharedGrid.recordName(for: track.analysis)
        let data = try await SharedAnalysisCloud.fetch([name], recordType: publishedType, field: field)
        guard let payload = data[name] else { throw SharedGridError.unavailable }
        return try SharedGrid.decode(payload, matching: track)
    }

    @MainActor private static var submitting = false
    @MainActor private static var nextSubmission = Date.distantPast

    @MainActor static func submit(_ grid: SharedGrid) async throws {
        try Task.checkCancellation()
        guard !submitting, Date() >= nextSubmission else { throw SharedGridError.submissionLimit }
        submitting = true
        nextSubmission = Date().addingTimeInterval(30)
        defer { submitting = false }
        let record = CKRecord(recordType: intakeType)
        record[field] = try grid.encoded()
        let operation = CKModifyRecordsOperation(recordsToSave: [record], recordIDsToDelete: nil)
        operation.savePolicy = .ifServerRecordUnchanged
        operation.configuration.qualityOfService = .background
        operation.configuration.timeoutIntervalForRequest = 3
        operation.configuration.timeoutIntervalForResource = 5
        let database = CKContainer(identifier: CloudPreparationSync.containerID).publicCloudDatabase
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                operation.modifyRecordsResultBlock = { continuation.resume(with: $0) }
                database.add(operation)
            }
        } onCancel: {
            operation.cancel()
        }
    }
}

extension ReplicaModel {
    var sharedGridPilotEnabled: Bool {
        #if targetEnvironment(simulator)
            false
        #else
            storeAccess.developerAccess
        #endif
    }

    func sharedGridTrack(_ deck: DeckID) throws -> Track {
        guard sharedGridPilotEnabled, cloudPlaybackIsIdle, !cloudBusy, !arrangementPlaybackActive,
            let id = loaded[deck], let track = library.track(id: id), !hasPendingPreparation(trackID: id),
            preparationMatchesCurrentDeck(track, deck: deck)
        else { throw SharedGridError.busy }
        return track
    }

    private func preparationMatchesCurrentDeck(_ track: Track, deck: DeckID) -> Bool {
        guard let prepared = self.track(deck), prepared.id == track.id else { return false }
        return AnalysisAudioIdentity(prepared.analysis) == AnalysisAudioIdentity(track.analysis)
            && (gridDraft[deck] == nil || gridDraft[deck] == track.preparation.grid)
            && gridGestureDraft[deck] == nil
            && pendingMagneticGridFits[deck] == nil
    }

    func applySharedGrid(_ grid: SharedGrid, deck: DeckID, expected: Track) async throws {
        let current = try sharedGridTrack(deck)
        guard current.id == expected.id, current.preparation == expected.preparation else {
            throw SharedGridError.protectedGrid
        }
        adoptLibrary(
            try await service.applySharedGrid(
                grid, trackID: current.id, expected: expected.preparation, workGate: playback.core.performanceWorkGate))
    }
}

@MainActor struct SharedGridSheet: View {
    let model: ReplicaModel
    let deck: DeckID
    @Environment(\.dismiss) private var dismiss
    @State private var candidate: SharedGrid?
    @State private var checkedTrack: Track?
    @State private var message: String?
    @State private var work: Task<Void, Never>?
    @State private var canContribute = true

    var body: some View {
        ScrollView {
            contents.padding(20)
        }
        .frame(minWidth: 280, minHeight: 280)
        .presentationDetents([.medium, .large])
        .onDisappear { work?.cancel() }
    }

    private var contents: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Community beatgrids").font(.headline)
                Spacer()
                Button("Done") { dismiss() }
            }
            Text(
                "Shared grids match the exact audio. The community catalogue receives your edits only if you choose to contribute."
            )
            .fixedSize(horizontal: false, vertical: true)
            Button("Check for a shared grid") { run(check) }.disabled(work != nil)
            if let candidate, let checkedTrack {
                Text(candidate.adaptiveMap == nil ? "Fixed grid" : "Adaptive grid")
                Text("Tempo: \(candidate.grid.bpm.formatted(.number.precision(.fractionLength(0...2)))) BPM")
                Button("Save for next load") {
                    run {
                        try await model.applySharedGrid(candidate, deck: deck, expected: checkedTrack)
                        self.candidate = nil
                        self.checkedTrack = nil
                        message = "Grid saved. Reload the track to use it."
                    }
                }.disabled(work != nil)
            }
            Divider()
            Text(
                "Contribute sends timing and an audio checksum to the review queue. Reviewers can see the submission’s iCloud account identifier. The app does not send audio, track names or your library."
            )
            .fixedSize(horizontal: false, vertical: true)
            Button("Contribute this correction") { run(contribute) }.disabled(work != nil || !canContribute)
            if let message { Text(message) }
        }
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        guard work == nil else { return }
        message = nil
        work = Task {
            defer { work = nil }
            do {
                try await action()
            } catch is CancellationError {
                return
            } catch let error as SharedGridError {
                message = error.localizedDescription
            } catch {
                message = "The shared grid service did not respond. No local grid was changed."
            }
        }
    }

    private func check() async throws {
        candidate = nil
        checkedTrack = nil
        let track = try model.sharedGridTrack(deck)
        let grid = try await SharedGridCloud.find(for: track)
        try Task.checkCancellation()
        guard try model.sharedGridTrack(deck).id == track.id else { throw SharedGridError.differentAudio }
        _ = try grid.applying(to: track)
        candidate = grid
        checkedTrack = track
    }

    private func contribute() async throws {
        let track = try model.sharedGridTrack(deck)
        try await SharedGridCloud.submit(SharedGrid(track))
        canContribute = false
        message = "Correction sent for review."
    }
}
