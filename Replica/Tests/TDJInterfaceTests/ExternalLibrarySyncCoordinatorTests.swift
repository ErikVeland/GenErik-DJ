import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

private final class CoordinatorGate: @unchecked Sendable {
    private let lock = NSLock()
    private var idle = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func waitUntilIdle() async {
        await withCheckedContinuation { continuation in
            let resumeNow = lock.withLock {
                if idle { return true }
                waiters.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
    }

    func check() throws {
        if !lock.withLock({ idle }) { throw WaveformWorkPaused() }
    }

    func resume() {
        let continuations = lock.withLock {
            idle = true
            let values = waiters
            waiters.removeAll()
            return values
        }
        for continuation in continuations { continuation.resume() }
    }

    func pause() { lock.withLock { idle = false } }
}

private actor CoordinatorProbe {
    private(set) var prepared = 0
    private(set) var applied = 0
    var source = Data("unchanged".utf8)
    var recoveryURL: URL?
    private var pauseNextPreparation = true

    func setRecoveryURL(_ url: URL?) { recoveryURL = url }

    func shouldPauseDuringNextPreparation() -> Bool {
        defer { pauseNextPreparation = false }
        return pauseNextPreparation
    }

    func prepare(_ proposal: ExternalLibrarySyncProposal) -> ExternalLibrarySyncProposal {
        prepared += 1
        return proposal
    }

    func apply(_ proposal: ExternalLibrarySyncProposal) -> URL? {
        applied += 1
        source = Data("updated".utf8)
        return recoveryURL
    }
}

private struct CoordinatorAdapter: ExternalLibraryAdapter {
    func read(_ data: Data) throws -> ExternalLibrarySnapshot {
        ExternalLibrarySnapshot(kind: .rekordbox, libraryID: "library", sourceRevision: "r1", tracks: [], playlists: [])
    }
    func write(_ proposal: ExternalLibrarySyncProposal, to data: Data) throws -> Data { data }
}

@Test @MainActor func externalLibrarySyncWaitsForPlaybackToBecomeIdle() async throws {
    let gate = CoordinatorGate()
    let probe = CoordinatorProbe()
    let coordinator = makeCoordinator(gate: gate, probe: probe, proposal: proposal())
    let task = Task {
        await coordinator.sync(adapter: CoordinatorAdapter(), documentURL: URL(fileURLWithPath: "/library"))
    }
    for _ in 0..<20 where coordinator.state != .waiting { try await Task.sleep(for: .milliseconds(5)) }

    #expect(coordinator.state == .waiting)
    #expect(await probe.prepared == 0)
    #expect(await probe.applied == 0)

    gate.resume()
    await task.value

    #expect(coordinator.state == .completed)
    #expect(await probe.prepared == 1)
    #expect(await probe.applied == 1)
}

@Test @MainActor func externalLibrarySyncCancellationBeforeApplyLeavesSourceUnchanged() async throws {
    let gate = CoordinatorGate()
    gate.resume()
    let probe = CoordinatorProbe()
    let prepared = AsyncStream<Void>.makeStream()
    let resumePrepare = AsyncStream<Void>.makeStream()
    let coordinator = makeCoordinator(
        gate: gate, probe: probe, proposal: proposal(),
        onPrepare: {
            prepared.continuation.yield(())
            for await _ in resumePrepare.stream { break }
        })
    let task = Task {
        await coordinator.sync(adapter: CoordinatorAdapter(), documentURL: URL(fileURLWithPath: "/library"))
    }
    for await _ in prepared.stream { break }
    task.cancel()
    resumePrepare.continuation.yield(())
    await task.value

    #expect(coordinator.state == .cancelled)
    #expect(await probe.applied == 0)
    #expect(await probe.source == Data("unchanged".utf8))
}

@Test @MainActor func externalLibrarySyncExposesConflictsWithoutApplyingWrites() async {
    let gate = CoordinatorGate()
    gate.resume()
    let probe = CoordinatorProbe()
    let conflict = ExternalLibrarySyncConflict(
        itemIdentity: .track(.init(libraryID: "library", nativeID: "track")), field: .key,
        base: .key(.unknown), local: .key(.value(.init(tonic: 1, mode: .major))),
        external: .key(.value(.init(tonic: 2, mode: .major))))
    let coordinator = makeCoordinator(gate: gate, probe: probe, proposal: proposal(conflicts: [conflict]))

    await coordinator.sync(adapter: CoordinatorAdapter(), documentURL: URL(fileURLWithPath: "/library"))

    #expect(coordinator.state == .conflicted([conflict]))
    #expect(await probe.applied == 0)
    #expect(await probe.source == Data("unchanged".utf8))
}

@Test @MainActor func externalLibrarySyncExposesRecoveryLocationAfterApply() async {
    let gate = CoordinatorGate()
    gate.resume()
    let probe = CoordinatorProbe()
    let recoveryURL = URL(fileURLWithPath: "/workspace/recovery/library.backup")
    await probe.setRecoveryURL(recoveryURL)
    let coordinator = makeCoordinator(gate: gate, probe: probe, proposal: proposal())

    await coordinator.sync(adapter: CoordinatorAdapter(), documentURL: URL(fileURLWithPath: "/library"))

    #expect(coordinator.state == .completed)
    #expect(coordinator.recoveryURL == recoveryURL)
}

@Test @MainActor func externalLibrarySyncExposesRecoveryLocationWhenRollbackFails() async {
    let gate = CoordinatorGate()
    gate.resume()
    let probe = CoordinatorProbe()
    let recoveryURL = URL(fileURLWithPath: "/workspace/recovery/library.backup")
    let coordinator = makeCoordinator(
        gate: gate, probe: probe, proposal: proposal(),
        applyFailure: .rollbackFailed(recoveryURL: recoveryURL))

    await coordinator.sync(adapter: CoordinatorAdapter(), documentURL: URL(fileURLWithPath: "/library"))

    #expect(
        coordinator.state == .failed("The library could not be restored. The recovery copy is at \(recoveryURL.path)."))
    #expect(coordinator.recoveryURL == recoveryURL)
}

@Test @MainActor func externalLibrarySyncKeepsBatchRecoveryVisible() async {
    let journal = URL(fileURLWithPath: "/workspace/recovery/journal.json")
    let target = URL(fileURLWithPath: "/library/track.mp3")
    let backup = journal.deletingLastPathComponent().appendingPathComponent("0.backup")
    let receipt = ExternalLibraryMultiFileReceipt(
        journalURL: journal,
        files: [.init(targetURL: target, recoveryURL: backup)],
        unresolved: [.init(journalURL: journal, targetURL: target, recoveryURL: backup, reason: .targetChanged)])
    let coordinator = ExternalLibrarySyncCoordinator(
        waitUntilIdle: {}, checkWorkAllowed: {}, prepare: { _, _, _ in proposal() },
        apply: { _, _, _ in throw ExternalLibraryMultiFileTransactionError.recoveryRequired(receipt) })

    await coordinator.sync(adapter: CoordinatorAdapter(), documentURL: target)

    #expect(coordinator.state == .recoveryRequired(receipt))
    #expect(coordinator.recoveryURL == journal)
}

@Test @MainActor func externalLibrarySyncRebuildsProposalAfterPerformanceResumes() async throws {
    let gate = CoordinatorGate()
    gate.resume()
    let probe = CoordinatorProbe()
    let coordinator = makeCoordinator(
        gate: gate, probe: probe, proposal: proposal(),
        onPrepare: {
            if await probe.shouldPauseDuringNextPreparation() { gate.pause() }
        })
    let task = Task {
        await coordinator.sync(adapter: CoordinatorAdapter(), documentURL: URL(fileURLWithPath: "/library"))
    }

    for _ in 0..<100 {
        if await probe.prepared > 0 { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(await probe.prepared == 1)
    #expect(coordinator.state == .waiting)
    #expect(await probe.applied == 0)

    gate.resume()
    await task.value

    #expect(coordinator.state == .completed)
    #expect(await probe.prepared == 2)
    #expect(await probe.applied == 1)
}

@MainActor private func makeCoordinator(
    gate: CoordinatorGate,
    probe: CoordinatorProbe,
    proposal: ExternalLibrarySyncProposal,
    onPrepare: @escaping @Sendable () async -> Void = {},
    applyFailure: ExternalLibraryFileTransactionError? = nil
) -> ExternalLibrarySyncCoordinator {
    ExternalLibrarySyncCoordinator(
        waitUntilIdle: { await gate.waitUntilIdle() },
        checkWorkAllowed: { try gate.check() },
        prepare: { _, _, _ in
            await onPrepare()
            return await probe.prepare(proposal)
        },
        apply: { proposal, _, _ in
            if let applyFailure { throw applyFailure }
            return await probe.apply(proposal)
        })
}

private func proposal(conflicts: [ExternalLibrarySyncConflict] = []) -> ExternalLibrarySyncProposal {
    ExternalLibrarySyncProposal(
        localRevision: "local-r1", externalRevision: "external-r1", writes: [], conflicts: conflicts)
}
