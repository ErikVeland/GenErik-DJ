import Foundation
import Testing

@testable import TDJCore

@Suite struct GrooveSyncTests {
    private func rig() throws -> (SampleTransport, UInt64, UInt64) {
        let core = try SampleTransport(sampleRate: 8000)
        let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 320_000), sampleRate: 8000)
        let map = BeatGridMap(
            anchors: (0...32).map { beat in
                let offset = [0.0, 0.28, 0.5, 0.78][beat % 4]
                return .init(beat: Double(beat), frame: (Double(beat / 4) + offset) * 16_160)
            }, sampleRate: 8000)
        try core.setMasterBPM(120)
        let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
        let a = try core.load(asset, deck: .a, grid: grid, adaptiveMap: map)
        let b = try core.load(asset, deck: .b, grid: grid)
        core.processControlsWhileIdle()
        return (core, a, b)
    }

    @Test func quickFlexEasesToNextBarWithoutSeekingAndReturnsToFixed() throws {
        let core = try SampleTransport(sampleRate: 8000)
        let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 320_000), sampleRate: 8000)
        let fixed = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
        let map = BeatGridMap(anchors: [.init(beat: 0, frame: 0), .init(beat: 8, frame: 32_320)],
                              sampleRate: 8000)
        try core.setMasterBPM(120)
        let a = try core.load(asset, deck: .a, grid: fixed)
        let b = try core.load(asset, deck: .b, grid: fixed)
        try core.submit(.play(.a, a))
        _ = core.renderOffline(frames: 4000)
        try core.submit(.play(.b, b))
        core.processControlsWhileIdle()
        let queued = try #require(core.snapshot())
        try #require(queued.b.phase == .queued)
        let framesUntilStart = Int(ceil((try #require(queued.b.targetBeat) - queued.masterBeat) * 4000))
        _ = core.renderOffline(frames: framesUntilStart + 4000)
        let before = try #require(core.snapshot())
        try #require(before.a.phase == .playing && before.b.phase == .playing)
        _ = core.acknowledgements()
        try core.submit(.adaptiveMap(map, .b, b, liveBarTransition: true))
        core.processControlsWhileIdle()
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
        let activated = try #require(core.snapshot())
        try #require(activated.b.adaptiveMap == map)
        #expect(activated.b.sourceFrame == before.b.sourceFrame)
        #expect(abs(activated.b.speed - before.b.speed) < 0.000001)
        #expect(activated.b.grid == fixed)
        var last = activated
        for _ in 0..<120 {
            _ = core.renderOffline(frames: 100)
            let snapshot = try #require(core.snapshot())
            #expect(snapshot.b.sourceFrame > last.b.sourceFrame)
            #expect(abs(snapshot.b.speed - last.b.speed) <= 0.001)
            last = snapshot
        }
        #expect(abs(last.a.sourceFrame - (before.a.sourceFrame + 12_000)) <= 2)
        #expect(abs(last.b.sourceFrame - 16_160) <= 165)
        let prior = last.b
        _ = core.acknowledgements()
        try core.submit(.adaptiveMap(nil, .b, b, liveBarTransition: true))
        core.processControlsWhileIdle()
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
        let released = try #require(core.snapshot())
        #expect(released.b.adaptiveMap == nil)
        #expect(released.b.sourceFrame == prior.sourceFrame)
        #expect(abs(released.b.speed - prior.speed) < 0.000001)
        for _ in 0..<200 {
            _ = core.renderOffline(frames: 100)
        }
        let fixedAgain = try #require(core.snapshot())
        #expect(abs(fixedAgain.b.speed - 1) < 0.000001)
        #expect(fixedAgain.b.grid == fixed)
    }

    @Test func displayDistinguishesSoloGrooveFromAcquisitionAndBarAlignment() throws {
        let (core, a, b) = try rig()
        try core.submit(.play(.a, a))
        _ = core.renderOffline(frames: 8000)
        let solo = try #require(core.snapshot())
        #expect(solo.a.grooveSync == .solo && solo.a.synced)
        #expect(!solo.syncNeedsAlignment(.a))
        try core.submit(.play(.b, b))
        core.processControlsWhileIdle()
        let acquiring = try #require(core.snapshot())
        #expect(acquiring.a.sourceFrame == solo.a.sourceFrame)
        #expect(acquiring.a.grooveSync == .acquiring)
        #expect(acquiring.syncNeedsAlignment(.a))
        let remaining = Int(ceil((try #require(acquiring.b.targetBeat) - acquiring.masterBeat) * 4000))
        _ = core.renderOffline(frames: remaining + 1)
        let aligned = try #require(core.snapshot())
        #expect(aligned.a.grooveSync == .aligned)
        #expect(!aligned.syncNeedsAlignment(.a))
        _ = core.renderOffline(frames: 4000)
        let human = try #require(core.snapshot())
        #expect(abs(try #require(human.syncPhaseError(.a))) > 0.05)
        #expect(!human.syncNeedsAlignment(.a))
    }

    @Test func streamPreparationReservesAutomaticCorrectionAboveTheNominalRate() throws {
        let core = try SampleTransport(sampleRate: 8000)
        let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 320_000), sampleRate: 8000)
        _ = try core.load(
            asset, deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000),
            adaptiveMap: BeatGridMap(
                anchors: [.init(beat: 0, frame: 0), .init(beat: 8, frame: 32_000)], sampleRate: 8000))
        core.processControlsWhileIdle()
        let state = try #require(core.snapshot())
        let targets = SourceControl.tempo(120).preparationTargets(snapshot: state, deck: .a, frames: 160_000)
        #expect(!targets.isEmpty && targets.allSatisfy { $0.speed >= 1.06 })
    }

    @Test func incomingBarPreparationMatchesTheNativeStartWithAPickup() throws {
        let core = try SampleTransport(sampleRate: 8000)
        let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 320_000), sampleRate: 8000)
        let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
        let a = try core.load(asset, deck: .a, grid: grid)
        let map = BeatGridMap(
            anchors: [.init(beat: 0, frame: 0), .init(beat: 8, frame: 32_000)], sampleRate: 8000, downbeatOffset: 2)
        let b = try core.load(asset, deck: .b, grid: grid, adaptiveMap: map)
        try core.submit(.play(.a, a))
        _ = core.renderOffline(frames: 1000)
        let state = try #require(core.snapshot())
        #expect(state.b.sourceFrame == 0)
        let targets = SourceControl.play(.b, b).preparationTargets(snapshot: state, deck: .b, frames: asset.frames)
        #expect(targets.first?.position == 0)
        try core.submit(.play(.b, b))
        core.processControlsWhileIdle()
        #expect(core.snapshot()?.b.sourceFrame == targets.first?.position)
        #expect(core.snapshot()?.b.phase == .queued)
        #expect(core.snapshot()?.b.targetBeat == 2)
        _ = core.renderOffline(frames: 15_001)
        #expect(abs((core.snapshot()?.b.sourceFrame ?? 0) - 8001) < 2)
        #expect(core.snapshot()?.b.grooveSync == .aligned)
    }

    @Test func snapshotsWithoutGrooveStateRemainReadable() throws {
        let (core, _, _) = try rig()
        let old = try #require(core.snapshot()?.a)
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        object.removeValue(forKey: "grooveSync")
        let reopened = try JSONDecoder().decode(
            DeckPlaybackSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(reopened.grooveSync == nil && reopened.grid == old.grid && reopened.generation == old.generation)
    }
}
