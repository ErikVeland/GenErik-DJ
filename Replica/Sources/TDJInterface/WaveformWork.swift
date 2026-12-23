import Foundation
import TDJCore

struct WaveformWorkPaused: Error {}

enum WaveformWork {
    enum Scope: Sendable { case performance, stoppedDecks }

    static func isPaused(_ core: SampleTransport, scope: Scope = .performance) -> Bool {
        if scope == .performance, core.performanceWorkGate.isProtected { return true }
        guard let state = core.snapshot() else { return true }
        if scope == .stoppedDecks {
            return state.anyDeckActive || core.recording.isCapturing || core.playingPads != 0
                || core.previewGeneration != 0
                || core.loopRecorderState.isActive
                || state.deckIDs.contains { state[$0].touchActive || state[$0].slicePlayPreparing }
        }
        return DeckID.allCases.contains { state[$0].phase.active || state[$0].touchActive }
    }
    static func check(_ core: SampleTransport, scope: Scope = .performance) throws {
        try Task.checkCancellation()
        if isPaused(core, scope: scope) { throw WaveformWorkPaused() }
    }
    static func waitUntilIdle(_ core: SampleTransport, scope: Scope = .performance) async throws {
        try Task.checkCancellation()
        while isPaused(core, scope: scope) { try await Task.sleep(for: .milliseconds(100)) }
        try Task.checkCancellation()
    }
}
