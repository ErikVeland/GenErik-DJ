import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

private final class LocalCueStagingGate: @unchecked Sendable {
    private let entered = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    private let permit = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var used = false

    func pauseWorkerOnce() throws {
        guard !Thread.isMainThread else { return }
        let shouldPause = lock.withLock {
            defer { used = true }
            return !used
        }
        guard shouldPause else { return }
        entered.continuation.yield(())
        entered.continuation.finish()
        guard permit.wait(timeout: .now() + 15) == .success else { throw CancellationError() }
    }

    func waitUntilPaused() async { for await _ in entered.stream { return } }
    func release() { permit.signal() }
}

@Suite @MainActor struct LocalCueSyncApplicationTests {
    private let audioID = String(repeating: "a", count: 64)
    private let identity = ExternalTrackIdentity(libraryID: "rk:local", nativeID: "101")
    private let cue = PerformanceCue(frame: 12_000, kind: .cue)
    private let loop = PerformanceCue(frame: 48_000, loopEnd: 96_000, kind: .loop)

    private func fixture(root: URL) throws -> (ReplicaModel, ExternalLibraryLocalCueSync, ExternalLibrarySyncProposal) {
        let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
        let analysis = AudioAnalysis(
            implementation: "fixture", configurationID: "fixture", contentSHA256: audioID,
            sampleRate: 48_000, frameCount: 480_000, channelCount: 2, waveformFramesPerBin: 512,
            waveform: [], bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0,
            chroma: [], timbre: [])
        model.library.tracks = [try Track(title: "Fixture", mediaFilename: "fixture.wav", analysis: analysis)]
        model.performance.cues[audioID] = [0: cue]
        let common = ExternalLibrarySnapshot(
            kind: .rekordbox, libraryID: identity.libraryID, sourceRevision: "e1", tracks: [], playlists: [])
        let adapter = try ExternalLibraryLocalCueSync(
            state: .init(
                kind: common.kind, libraryID: common.libraryID, commonSnapshot: common, localRevision: "l1",
                externalRevision: common.sourceRevision,
                trackLinks: [
                    .init(
                        identity: identity, trackID: audioID, contentSHA256: audioID,
                        externalLocation: "/Music/fixture.wav",
                        externalMediaRevision: .init(data: Data("external fixture".utf8)))
                ]))
        let before = try adapter.capture(library: model.library, performance: model.performance)
        var incoming = before.tracks[0]
        incoming.cues = .cleared
        incoming.memoryMarks = .value([loop, loop])
        let external = ExternalLibrarySnapshot(
            kind: .rekordbox, libraryID: identity.libraryID, sourceRevision: "reviewed-export",
            tracks: [incoming], playlists: [])
        let proposal = try ExternalLibrarySyncMerger.propose(base: before, local: before, external: external)
        return (model, adapter, proposal)
    }

    @Test func acceptedCuesUseTheOrdinaryPerformanceWriter() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let (model, adapter, proposal) = try fixture(root: root)
        model.savePerformance()
        let gate = LocalCueStagingGate()
        let application = Task {
            try await model.applyReviewedLocalCueEdits(proposal, using: adapter, checkWorkAllowed: gate.pauseWorkerOnce)
        }
        await gate.waitUntilPaused()
        model.performance.freezeOnLoad = true
        gate.release()
        try await application.value
        await model.performancePersistence.flush()

        let saved = try PerformancePreparation.load(from: root.appendingPathComponent("performance.json"))
        #expect(model.performance.cues[audioID] == [:] && saved.cues[audioID] == [:])
        #expect(model.performance.freezeOnLoad && saved.freezeOnLoad)
        #expect(model.performance.memoryMarksByTrack?[audioID] == [loop, loop])
        #expect(saved.memoryMarksByTrack?[audioID] == [loop, loop])
    }

    @Test func aNewerCueEditSurvivesAnInFlightSync() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let (model, adapter, proposal) = try fixture(root: root)
        let gate = LocalCueStagingGate()
        let application = Task {
            try await model.applyReviewedLocalCueEdits(proposal, using: adapter, checkWorkAllowed: gate.pauseWorkerOnce)
        }
        await gate.waitUntilPaused()

        let newer = PerformanceCue(frame: 18_000, kind: .cue)
        model.performance.cues[audioID]?[0] = newer
        model.savePerformance()
        gate.release()
        await #expect(throws: ExternalLibraryLocalCueSyncError.staleRevision) { try await application.value }
        await model.performancePersistence.flush()

        let saved = try PerformancePreparation.load(from: root.appendingPathComponent("performance.json"))
        #expect(model.performance.cues[audioID]?[0] == newer && saved.cues[audioID]?[0] == newer)
        #expect(model.performance.memoryMarksByTrack?[audioID] == nil && saved.memoryMarksByTrack?[audioID] == nil)
    }

    @Test func becomingBusyPreventsTheCueUpdateFromPublishing() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let (model, adapter, proposal) = try fixture(root: root)
        let gate = LocalCueStagingGate()
        let application = Task {
            try await model.applyReviewedLocalCueEdits(proposal, using: adapter, checkWorkAllowed: gate.pauseWorkerOnce)
        }
        await gate.waitUntilPaused()
        model.playback.core.performanceWorkGate.setProtected(true)
        defer { model.playback.core.performanceWorkGate.setProtected(false) }
        gate.release()
        await #expect(throws: WaveformWorkPaused.self) { try await application.value }
        #expect(model.performance.cues[audioID]?[0] == cue && model.performance.memoryMarksByTrack == nil)
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("performance.json").path))
    }
}
