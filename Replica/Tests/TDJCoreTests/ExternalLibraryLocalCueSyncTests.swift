import Foundation
import Testing

@testable import TDJCore

@Suite struct ExternalLibraryLocalCueSyncTests {
    private let identity = ExternalTrackIdentity(libraryID: "rk:local-test", nativeID: "101")
    private let audioID = String(repeating: "a", count: 64)
    private let oldHotCue = PerformanceCue(frame: 12_000, kind: .cue)
    private let gridCue = PerformanceCue(frame: 0, kind: .grid)
    private let memoryLoop = PerformanceCue(frame: 48_000, loopEnd: 96_000, kind: .loop, sectionName: "Break")

    private func fixture() throws -> (ExternalLibraryLocalCueSync, LibrarySnapshot, PerformancePreparation) {
        let analysis = AudioAnalysis(
            implementation: "fixture", configurationID: "fixture", contentSHA256: audioID,
            sampleRate: 48_000, frameCount: 480_000, channelCount: 2, waveformFramesPerBin: 512,
            waveform: [], bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0,
            chroma: [], timbre: [])
        let track = try Track(title: "Fixture", mediaFilename: "fixture.wav", analysis: analysis)
        var library = LibrarySnapshot()
        library.tracks = [track]
        var performance = PerformancePreparation()
        performance.cues[audioID] = [0: oldHotCue, 3: gridCue]
        performance.traktorCueHistory = [audioID: .init(protectedEmptySlots: [5])]
        let common = ExternalLibrarySnapshot(
            kind: .rekordbox, libraryID: identity.libraryID, sourceRevision: "e1", tracks: [], playlists: [])
        let sync = try ExternalLibraryLocalCueSync(
            state: .init(
                kind: common.kind, libraryID: common.libraryID, commonSnapshot: common, localRevision: "l1",
                externalRevision: common.sourceRevision,
                trackLinks: [
                    .init(
                        identity: identity, trackID: audioID, contentSHA256: audioID,
                        externalLocation: "/Music/fixture.wav",
                        externalMediaRevision: .init(data: Data("external fixture".utf8)))
                ]))
        return (sync, library, performance)
    }

    private func externalEdit(
        from snapshot: ExternalLibrarySnapshot, hotCues: ExternalFieldState<[Int: PerformanceCue]>,
        memory: ExternalFieldState<[PerformanceCue]>
    ) throws -> ExternalLibrarySyncProposal {
        var updated = try #require(snapshot.tracks.first)
        updated.cues = hotCues
        updated.memoryMarks = memory
        let external = ExternalLibrarySnapshot(
            kind: snapshot.kind, libraryID: snapshot.libraryID, sourceRevision: "new-export",
            tracks: [updated], playlists: [])
        return try ExternalLibrarySyncMerger.propose(base: snapshot, local: snapshot, external: external)
    }

    @Test(arguments: [false, true])
    func stagesReviewedLoopsAndPreservesNativePlaybackMetadata(hasImportHistory: Bool) throws {
        let (sync, library, fixturePerformance) = try fixture()
        var initial = fixturePerformance
        if !hasImportHistory { initial.traktorCueHistory = nil }
        let snapshot = try sync.capture(library: library, performance: initial)
        #expect(snapshot.tracks.first?.cues == .value([0: oldHotCue]))
        let proposal = try externalEdit(from: snapshot, hotCues: .cleared, memory: .value([memoryLoop, memoryLoop]))

        var current = initial
        current.freezeOnLoad = true
        let prepared = try sync.stage(proposal, library: library, performance: current)
        #expect(prepared.freezeOnLoad)
        #expect(prepared.cues[audioID] == [3: gridCue])
        #expect(prepared.memoryMarksByTrack?[audioID] == [memoryLoop, memoryLoop])
        #expect(prepared.traktorCueHistory?[audioID]?.protectedEmptySlots == [0, 1, 2, 4, 5, 6, 7])

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try prepared.save(to: url)
        let reopened = try PerformancePreparation.load(from: url)
        let verified = try sync.capture(library: library, performance: reopened)
        #expect(verified.tracks.first?.cues == .cleared)
        #expect(verified.tracks.first?.memoryMarks == .value([memoryLoop, memoryLoop]))
    }

    @Test func refusesAReviewedEditAfterTheLocalCueOrMediaClockChanges() throws {
        let (sync, library, performance) = try fixture()
        let snapshot = try sync.capture(library: library, performance: performance)
        let proposal = try externalEdit(from: snapshot, hotCues: .cleared, memory: .value([memoryLoop]))
        var newer = performance
        newer.cues[audioID]?[0]?.frame = 18_000
        #expect(throws: ExternalLibraryLocalCueSyncError.staleRevision) {
            try sync.stage(proposal, library: library, performance: newer)
        }
        var changedLibrary = library
        let audio = changedLibrary.tracks[0].analysis
        changedLibrary.tracks[0].analysis = audio.replacingWaveform(
            [], configurationID: "fixture", frameCount: 470_000, decodedFrames: nil)
        #expect(throws: ExternalLibraryLocalCueSyncError.staleRevision) {
            try sync.stage(proposal, library: changedLibrary, performance: performance)
        }
    }

    @Test func rejectsAnOccupiedGridSlotAndALoopBeyondEOF() throws {
        let (sync, library, performance) = try fixture()
        let snapshot = try sync.capture(library: library, performance: performance)
        let collision = try externalEdit(from: snapshot, hotCues: .value([3: oldHotCue]), memory: .cleared)
        #expect(throws: ExternalLibraryLocalCueSyncError.invalidCue) {
            try sync.stage(collision, library: library, performance: performance)
        }
        let invalid = PerformanceCue(frame: 240_000, loopEnd: 480_001, kind: .loop)
        let beyondEOF = try externalEdit(from: snapshot, hotCues: .cleared, memory: .value([invalid]))
        #expect(throws: ExternalLibraryLocalCueSyncError.invalidCue) {
            try sync.stage(beyondEOF, library: library, performance: performance)
        }
        #expect(performance.cues[audioID] == [0: oldHotCue, 3: gridCue])
    }
}
