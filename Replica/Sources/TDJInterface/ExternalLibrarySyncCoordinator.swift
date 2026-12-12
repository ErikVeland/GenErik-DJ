import Foundation
import Observation
import TDJCore

typealias ExternalLibrarySyncCheck = @Sendable () throws -> Void
typealias ExternalLibrarySyncPreparation =
    @Sendable (
        any ExternalLibraryAdapter, URL, @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySyncProposal
typealias ExternalLibrarySyncApply =
    @Sendable (
        ExternalLibrarySyncProposal, URL, @escaping ExternalLibrarySyncCheck
    ) async throws -> URL?

enum ExternalLibrarySyncCoordinatorState: Equatable, Sendable {
    case idle
    case waiting
    case preparing
    case applying
    case conflicted([ExternalLibrarySyncConflict])
    case recoveryRequired(ExternalLibraryMultiFileReceipt)
    case completed
    case cancelled
    case failed(String)
}

/// Waits for performance work to stop, then prepares and applies one vendor sync proposal.
@MainActor @Observable final class ExternalLibrarySyncCoordinator {
    private(set) var state: ExternalLibrarySyncCoordinatorState = .idle
    private(set) var recoveryURL: URL?
    @ObservationIgnored private var isRunning = false

    private let waitUntilIdle: @Sendable () async throws -> Void
    private let checkWorkAllowed: ExternalLibrarySyncCheck
    private let prepare: ExternalLibrarySyncPreparation
    private let apply: ExternalLibrarySyncApply

    init(
        waitUntilIdle: @escaping @Sendable () async throws -> Void,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck,
        prepare: @escaping ExternalLibrarySyncPreparation,
        apply: @escaping ExternalLibrarySyncApply
    ) {
        self.waitUntilIdle = waitUntilIdle
        self.checkWorkAllowed = checkWorkAllowed
        self.prepare = prepare
        self.apply = apply
    }

    convenience init(
        core: SampleTransport,
        prepare: @escaping ExternalLibrarySyncPreparation,
        apply: @escaping ExternalLibrarySyncApply
    ) {
        self.init(
            waitUntilIdle: { try await WaveformWork.waitUntilIdle(core) },
            checkWorkAllowed: { try WaveformWork.check(core) }, prepare: prepare, apply: apply)
    }

    func sync(adapter: any ExternalLibraryAdapter, documentURL: URL) async {
        guard !isRunning else { return }
        isRunning = true
        recoveryURL = nil
        defer { isRunning = false }

        do {
            while true {
                do {
                    try Task.checkCancellation()
                    state = .waiting
                    try await waitUntilIdle()
                    try Task.checkCancellation()
                    try checkWorkAllowed()

                    state = .preparing
                    let proposal = try await prepare(adapter, documentURL, checkWorkAllowed)
                    try Task.checkCancellation()
                    try checkWorkAllowed()
                    guard proposal.conflicts.isEmpty else {
                        state = .conflicted(proposal.conflicts)
                        return
                    }

                    state = .applying
                    recoveryURL = try await apply(proposal, documentURL, checkWorkAllowed)
                    state = .completed
                    return
                } catch is WaveformWorkPaused {
                    // Discard the proposal and compare again after performance work stops.
                    state = .waiting
                }
            }
        } catch is CancellationError {
            state = .cancelled
        } catch ExternalLibraryMultiFileTransactionError.recoveryRequired(let receipt) {
            recoveryURL = receipt.journalURL
            state = .recoveryRequired(receipt)
        } catch let error as ExternalLibraryFileTransactionError {
            if case .rollbackFailed(let url) = error { recoveryURL = url }
            state = .failed(error.localizedDescription)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
