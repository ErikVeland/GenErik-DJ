import Foundation
import Observation
import TDJCore
@testable import TDJInterface
import Testing

@Test @MainActor func audiblePairIsRetainedOnceAndSurvivesModelRestart() async throws {
    let (model, root) = try await browserFreezeFixture()
    defer { try? FileManager.default.removeItem(at: root) }
    model.load(trackID: model.library.tracks[1].id, deck: .b)
    await model.flushWrites()
    await model.flushWaveforms()
    let changes = AsyncStream<Void>.makeStream()
    withObservationTracking {
        _ = model.track(.a)
        _ = model.track(.b)
    } onChange: {
        changes.continuation.yield(())
    }
    model.pressPlay(deck: .a)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 12000)
    model.pressPlay(deck: .b)
    await model.flushTransportRequests()
    _ = model.playback.core.renderOffline(frames: 96000)
    model.refreshPlayback()
    await model.historyWrites?.value
    #expect(!model.library.events.contains { $0.kind == .transition })
    let saved = try WorkspaceStore(root: root).load()
    #expect(saved.events.filter { $0.kind == .transition }.count == 1)
    await model.flushHistoryWrites()
    #expect(model.library.events.filter { $0.kind == .transition }.count == 1)
    model.refreshPlayback()
    await model.flushHistoryWrites()
    #expect(model.library.events.filter { $0.kind == .transition }.count == 1)
    changes.continuation.finish()
    for await _ in changes.stream {
        Issue.record("Saving a transition invalidated the prepared deck tracks.")
    }
    let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    #expect(restarted.library.events.filter { $0.kind == .transition }.count == 1)
}
