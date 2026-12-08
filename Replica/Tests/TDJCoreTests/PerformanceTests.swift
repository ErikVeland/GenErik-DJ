import Foundation
import Testing

@testable import TDJCore

private func performanceRig() throws -> (SampleTransport, UInt64) {
    let core = try SampleTransport(sampleRate: 8000)
    let samples = (0..<32000).flatMap { index -> [Float] in [Float(index % 100) / 500, -Float(index % 100) / 500] }
    let asset = try PCMAsset(interleavedStereo: samples, sampleRate: 8000)
    let generation = try core.load(asset, deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000))
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    return (core, generation)
}

@Test func s2MK2ScratchResumeDeadlineMatchesTheArchivedBeatClock() throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
    let generation = try core.load(
        asset, deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44_100), synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 88_400)
    try core.perform(.touch, deck: .a, generation: generation, value: 50_000, touchRate: 0.5)
    core.processControlsWhileIdle()
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: generation, outgoingRate: -0.5, snapshot: core.snapshot())
    guard case .controllerScratchResume(_, _, let entry?, _, let deadline, false, _) = release else {
        Issue.record("Expected the scheduled scratch release")
        return
    }
    #expect(entry == 50_257)
    #expect(deadline == 88_655)
}

@Test func s2MK2PressUsesTheStoredGridOriginForPreparationAndPlayback() throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 96, anchorFrame: 6147, sampleRate: 44_100)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 1024)
    try core.perform(.jump, deck: .a, generation: generation, value: 254)
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    #expect(before.a.sourceFrame == 254)
    let press = SourceControl.controllerScratchMotion(.a, generation, frame: 254, rate: 0, encoderPosition: 0)
    let targets = press.preparationTargets(snapshot: before, deck: .a, frames: 150_000)
    #expect(targets.first?.position == 4)
    #expect(targets.last?.position == 254)
    try core.submit(press)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.sourceFrame == 4)
    #expect(core.snapshot()?.a.scratchReportFrame == 254)
}

@Test(arguments: [false, true])
func s2MK2ScratchWrapsAnActiveLoopAtMixerSegmentBoundaries(synced: Bool) throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44_100)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: false)
    try core.play(deck: .a, generation: generation)
    try core.perform(.loop, deck: .a, generation: generation, value: 44_100, end: 66_150)
    _ = core.renderOffline(frames: 1024)
    try core.perform(.jump, deck: .a, generation: generation, value: 66_086)
    try core.setSync(synced, deck: .a, generation: generation)
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    let press = SourceControl.controllerScratchMotion(.a, generation, frame: 66_086, rate: 0.5, encoderPosition: 0)
    #expect(press.preparationTargets(snapshot: before, deck: .a, frames: 150_000).first?.position == 65_830)
    try core.submit(press)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.sourceFrame == 65_830)
    for _ in 0..<6 { _ = core.renderOffline(frames: 128) }
    #expect(core.snapshot()?.a.sourceFrame == 66_214)
    _ = core.renderOffline(frames: 128)
    let wrapped = try #require(core.snapshot())
    #expect(wrapped.a.sourceFrame == 44_228)
    #expect(wrapped.a.touchActive && wrapped.a.loopEnabled)
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: generation, outgoingRate: 0.5, snapshot: wrapped, encoderPosition: 0)
    guard case .controllerScratchResume(_, _, let entry?, _, let deadline, let syncedResume, _) = release else {
        Issue.record("Expected a scheduled resume into the held loop")
        return
    }
    #expect(entry == (synced ? 43_845 : 44_486))
    #expect(syncedResume == synced)
    #expect(release.preparationTargets(snapshot: wrapped, deck: .a, frames: 150_000).first?.position == entry)
    try core.submit(release)
    core.processControlsWhileIdle()
    let waiting = deadline > wrapped.outputFrame
    if waiting {
        _ = core.renderOffline(frames: Int(deadline - wrapped.outputFrame))
        #expect(core.snapshot()?.a.touchActive == true)
        _ = core.renderOffline(frames: 1)
    }
    let resumed = try #require(core.snapshot()).a
    #expect(!resumed.touchActive && resumed.loopEnabled && resumed.synced == synced)
    #expect(resumed.sourceFrame == entry + (waiting ? 1 : 0))
    #expect(resumed.loopStart == 44_100 && resumed.loopEnd == 66_150)
}

@Test func s2MK2ReverseScratchWholeLoopOverrunWrapsToLoopOut() throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44_100)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: false)
    let loopIn = 44_100.0, loopOut = 44_612.0, cue = 44_500.0
    try core.play(deck: .a, generation: generation)
    try core.perform(.loop, deck: .a, generation: generation, value: loopIn, end: loopOut)
    _ = core.renderOffline(frames: 1024)
    try core.perform(.jump, deck: .a, generation: generation, value: cue)
    try core.submit(.controllerScratchMotion(.a, generation, frame: cue, rate: 0, encoderPosition: 0))
    core.processControlsWhileIdle()
    let pressed = try #require(core.snapshot()).a
    let overrun = loopIn - (loopOut - loopIn)
    let rate = (overrun - pressed.sourceFrame) / 128
    try core.submit(.controllerScratchMotion(.a, generation, frame: cue, rate: rate, encoderPosition: 0,
                                             absoluteRate: true))
    _ = core.renderOffline(frames: 128)
    #expect(core.snapshot()?.a.sourceFrame == overrun)

    _ = core.renderOffline(frames: 1)
    let wrapped = try #require(core.snapshot()).a
    #expect(wrapped.touchActive && wrapped.loopEnabled)
    #expect(wrapped.sourceFrame == loopOut + rate)
}

@Test(arguments: [false, true], [-0.5, 0.0, 0.5])
func s2MK2FluxResumesAnActiveLoopFromTheContactClock(synced: Bool, rate: Double) throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44_100)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: false)
    try core.play(deck: .a, generation: generation)
    try core.perform(.loop, deck: .a, generation: generation, value: 44_100, end: 66_150)
    _ = core.renderOffline(frames: 1024)
    try core.perform(.jump, deck: .a, generation: generation, value: 66_086)
    try core.setSync(synced, deck: .a, generation: generation)
    try core.perform(.flux, deck: .a, generation: generation)
    try core.submit(.controllerScratchMotion(.a, generation, frame: 66_086, rate: rate, encoderPosition: 0))
    _ = core.renderOffline(frames: 64)

    let held = try #require(core.snapshot())
    #expect(held.a.fluxEnabled && held.a.touchActive)
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: generation, outgoingRate: rate, snapshot: held, encoderPosition: 0)
    guard case .controllerScratchResume(_, _, let entry?, _, let deadline, let syncedResume, _) = release else {
        Issue.record("Expected a Flux resume into the active loop.")
        return
    }
    #expect(entry == 65_895)
    #expect(deadline == held.outputFrame - 256)
    #expect(syncedResume == synced)
    let target = try #require(release.preparationTargets(snapshot: held, deck: .a, frames: 150_000).first)
    #expect(target.position == entry)
    #expect(target.reserveContinuing && target.continuingPosition == held.a.continuingFrame)
    try core.submit(release)
    core.processControlsWhileIdle()
    let resumed = try #require(core.snapshot()).a
    #expect(!resumed.touchActive && resumed.loopEnabled && resumed.fluxEnabled && resumed.synced == synced)
    #expect(resumed.sourceFrame == entry)
    #expect(resumed.loopStart == 44_100 && resumed.loopEnd == 66_150)
}

@Test(arguments: [false, true])
func s2MK2FluxKeepsLoopOutAfterWholeCyclesWithASeparateMasterClock(keylock: Bool) throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 96, anchorFrame: -1373, sampleRate: 44_100)
    let generation = try core.load(
        asset, deck: .a, grid: grid, sourceFrame: 108_877, synced: false, keylock: keylock)
    try core.setFreeRate(1.25, deck: .a, generation: generation)
    try core.play(deck: .a, generation: generation)
    try core.setMasterBPM(120)
    try core.perform(.loop, deck: .a, generation: generation, value: 53_752, end: 60_643)
    _ = core.renderOffline(frames: 1029)
    try core.perform(.jump, deck: .a, generation: generation, value: 53_752)
    try core.perform(.flux, deck: .a, generation: generation)
    try core.submit(.controllerScratchMotion(.a, generation, frame: 53_752, rate: 0, encoderPosition: 0))
    _ = core.renderOffline(frames: 44_100)

    let held = try #require(core.snapshot())
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: generation, outgoingRate: 0, snapshot: held, encoderPosition: 0)
    guard case .controllerScratchResume(_, _, let entry?, _, let deadline, false, _) = release else {
        Issue.record("Expected a Flux resume into the active loop.")
        return
    }
    #expect(entry == (keylock ? 60_387.5 : 60_439))
    #expect(deadline == held.outputFrame - 256)
    try core.submit(release)
    core.processControlsWhileIdle()
    let resumed = try #require(core.snapshot()).a
    #expect(resumed.loopEnabled && resumed.keylock == keylock && !resumed.touchActive)
    #expect(resumed.sourceFrame == entry)
}

@Test(arguments: [false, true], [false, true])
func s2MK2FluxUsesTheRebasedMasterClockAfterTempoChanges(synced: Bool, keylock: Bool) throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44_100)
    let generation = try core.load(
        asset, deck: .a, grid: grid, sourceFrame: 88_200, synced: false, keylock: keylock)
    try core.play(deck: .a, generation: generation)
    try core.perform(.loop, deck: .a, generation: generation, value: 44_100, end: 66_150)
    _ = core.renderOffline(frames: 1029)
    try core.perform(.jump, deck: .a, generation: generation, value: 66_086)
    try core.setSync(synced, deck: .a, generation: generation)
    try core.perform(.flux, deck: .a, generation: generation)
    try core.submit(.controllerScratchMotion(.a, generation, frame: 66_086, rate: 0, encoderPosition: 0))
    _ = core.renderOffline(frames: 294)
    try core.setMasterBPM(144)
    _ = core.renderOffline(frames: 294)
    if synced {
        try core.setMasterBPM(100)
    } else {
        try core.setFreeRate(1.25, deck: .a, generation: generation)
    }
    _ = core.renderOffline(frames: 1176)

    let held = try #require(core.snapshot())
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: generation, outgoingRate: 0, snapshot: held, encoderPosition: 0)
    guard case .controllerScratchResume(_, _, let entry?, _, let deadline, let resumeSync, _) = release else {
        Issue.record("Expected a Flux resume after the tempo changes.")
        return
    }
    let expected = synced ? (keylock ? 54_649 * Double(Float(100.0 / 120)) : 45_490)
                          : (keylock ? 45_545 : 45_597)
    #expect(abs(entry - expected) < 1e-6)
    #expect(deadline == held.outputFrame - (synced ? 255 : 254))
    #expect(resumeSync == synced)

    try core.submit(release)
    core.processControlsWhileIdle()
    let resumed = try #require(core.snapshot()).a
    #expect(resumed.sourceFrame == entry)
    #expect(resumed.loopEnabled && resumed.fluxEnabled && resumed.synced == synced && !resumed.touchActive)
}

@Test(arguments: [false, true], [-8.0, -0.5, 0.5, 8.0])
func s2MK2AbsolutePlatterRateSurvivesTempoAndJogCommandsInOneCallback(synced: Bool, rate: Double) throws {
    func render(tempoEdit: Bool, repeatPacket: Bool) throws -> DeckPlaybackSnapshot {
        let core = try SampleTransport(sampleRate: 44_100)
        let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
        let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44_100)
        let generation = try core.load(asset, deck: .a, grid: grid, synced: synced)
        try core.play(deck: .a, generation: generation)
        _ = core.renderOffline(frames: 1024)
        try core.perform(.jump, deck: .a, generation: generation, value: 44_370)
        let packet = SourceControl.controllerScratchMotion(
            .a, generation, frame: 44_370, rate: rate, encoderPosition: 0, absoluteRate: true)
        try core.submit(packet)
        for _ in 0..<4 { _ = core.renderOffline(frames: 128) }
        if tempoEdit {
            if synced {
                try core.setMasterBPM(150)
            } else {
                try core.setFreeRate(1.25, deck: .a, generation: generation)
            }
        }
        if repeatPacket { try core.submit(packet) }
        for _ in 0..<4 { _ = core.renderOffline(frames: 128) }
        return try #require(core.snapshot()).a
    }
    let steady = try render(tempoEdit: false, repeatPacket: false)
    let held = try render(tempoEdit: true, repeatPacket: false)
    let refreshed = try render(tempoEdit: true, repeatPacket: true)
    #expect(steady.touchActive && held.touchActive && refreshed.touchActive)
    #expect(held.speed == 1.25 && refreshed.speed == 1.25)
    #expect(held.sourceFrame == steady.sourceFrame)
    #expect(refreshed.sourceFrame == steady.sourceFrame)
    #expect(held.scratchReserveRate == 2 * abs(rate))
    if abs(rate) == 8 {
        #expect(abs(steady.sourceFrame - 44_370) > 7_500)
    }
}

@Test(arguments: [false, true], [false, true])
func s2MK2SyncedScratchUsesTheArchivedHalfBeatEntry(keylock: Bool, early: Bool) throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 96, anchorFrame: 0, sampleRate: 44_100)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: true)
    try core.setMasterBPM(120)
    try core.setKeylock(keylock, deck: .a, generation: generation)
    try core.play(deck: .a, generation: generation)
    let reportFrame = early ? 93_713 : 88_400
    _ = core.renderOffline(frames: reportFrame)
    try core.perform(.flux, deck: .a, generation: generation)
    try core.perform(.touch, deck: .a, generation: generation, value: 50_000, touchRate: 0.5)
    core.processControlsWhileIdle()
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: generation, outgoingRate: -0.5, snapshot: core.snapshot())
    guard case .controllerScratchResume(_, _, let entry?, _, let deadline, true, _) = release else {
        Issue.record("Expected the synced scratch release")
        return
    }
    #expect(entry == (keylock ? 54_870 : 54_921))
    #expect(deadline == (early ? 98_970 : 87_945))
    let before = try #require(core.snapshot())
    let targets = release.preparationTargets(snapshot: before, deck: .a, frames: 150_000)
    #expect(targets.first?.position == entry)
    #expect(targets.last?.position == before.a.sourceFrame)
    try core.submit(release)
    core.processControlsWhileIdle()
    if early {
        _ = core.renderOffline(frames: Int(deadline) - reportFrame)
        #expect(core.snapshot()?.a.touchActive == true)
        _ = core.renderOffline(frames: 1)
    }
    let after = try #require(core.snapshot()).a
    #expect(after.synced && after.fluxEnabled && !after.touchActive && after.phase == .playing)
    #expect(after.sourceFrame == entry + (early ? 1.25 : 0))
}

@Test func s2MK2SyncedScratchKeepsTheLeadInBeforeTheFile() throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 96, anchorFrame: 0, sampleRate: 44_100)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: true)
    try core.setMasterBPM(120)
    try core.setKeylock(true, deck: .a, generation: generation)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 88_400)
    try core.perform(.touch, deck: .a, generation: generation, value: 0, touchRate: 0.5)
    core.processControlsWhileIdle()
    let snapshot = try #require(core.snapshot())
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: generation, outgoingRate: -0.5, snapshot: snapshot)
    guard case .controllerScratchResume(_, _, let entry?, _, let deadline, true, _) = release else {
        Issue.record("Expected a synced lead-in")
        return
    }
    #expect(entry == -255)
    #expect(deadline == 87_945)
    #expect(release.preparationTargets(snapshot: snapshot, deck: .a, frames: 150_000).first?.position == 0)
    try core.submit(release)
    core.processControlsWhileIdle()
    for _ in 0..<2 {
        _ = core.renderOffline(frames: 128)
        #expect(core.snapshot()?.a.touchActive == true)
    }
    _ = core.renderOffline(frames: 1)
    let after = try #require(core.snapshot()).a
    #expect(!after.touchActive && after.synced && after.sourceFrame == 66.25)
}

@Test(arguments: [13.0, 300.0], [false, true])
func s2MK2UnsyncedScratchStartsTheFadeBeforeTheFirstRead(preroll: Double, keylock: Bool) throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 300_000), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44_100)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: false)
    try core.setKeylock(keylock, deck: .a, generation: generation)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 1024)
    let position = try #require(core.snapshot()?.a.sourceFrame)
    try core.submit(.controllerScratchMotion(.a, generation, frame: position, rate: 0.5, encoderPosition: 0))
    _ = core.renderOffline(frames: 512)
    let before = try #require(core.snapshot())
    let release = SourceControl.controllerScratchResume(
        .a, generation, entry: -preroll, outgoingRate: 0.5, outputFrame: before.outputFrame + 56,
        synced: false, encoderPosition: 0)
    #expect(release.preparationTargets(snapshot: before, deck: .a, frames: 150_000).first?.position == 0)
    try core.submit(release)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.touchActive == true)
    let boundary = core.renderOffline(frames: 128).left
    let waiting = try #require(core.snapshot()).a
    #expect(waiting.phase == .playing && !waiting.touchActive && waiting.sourceFrame == 0)
    #expect(boundary[52] > 0 && boundary[120] < boundary[52])
    let skipped = max(0, Int(ceil((preroll - 72) / 128)))
    for _ in 0..<skipped {
        _ = core.renderOffline(frames: 128)
        #expect(core.snapshot()?.a.sourceFrame == 0)
    }
    let resumed = core.renderOffline(frames: 128).left
    #expect(resumed[16] > 0)
    if skipped > 0 {
        #expect(resumed[0] == 0)
    }
    #expect(core.snapshot()?.a.sourceFrame == 200 + Double(skipped * 128) - preroll)
}

@Test func s2MK2SyncedScratchParksAtTheFileEndWhileTheOtherDeckPlays() throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let frames = 305_000
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 2 * frames), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44_100)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: true)
    let otherGeneration = try core.load(asset, deck: .b, grid: grid, synced: false)
    try core.play(deck: .b, generation: otherGeneration)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 88_400)
    try core.perform(.flux, deck: .a, generation: generation)
    try core.perform(.touch, deck: .a, generation: generation, value: 304_900, touchRate: 0.5)
    core.processControlsWhileIdle()
    let before = try #require(core.snapshot())
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: generation, outgoingRate: -0.5, snapshot: before)
    guard case .controllerScratchResume(_, _, let entry?, _, let deadline, true, _) = release else {
        Issue.record("Expected a synced scratch release")
        return
    }
    #expect(entry == 308_445)
    #expect(deadline == 87_945)
    let targets = release.preparationTargets(snapshot: before, deck: .a, frames: UInt64(frames))
    #expect(targets.map(\.position) == [304_900])
    try core.submit(release)
    core.processControlsWhileIdle()
    let handoff = try #require(core.snapshot())
    #expect(handoff.a.phase == .ended && handoff.a.synced && handoff.a.fluxEnabled && !handoff.a.touchActive)
    #expect(handoff.a.sourceFrame == Double(frames) && handoff.a.continuingFrame == Double(frames))
    _ = core.renderOffline(frames: 256)
    let after = try #require(core.snapshot())
    #expect(after.a.phase == .ended && after.b.phase == .playing && after.clockRunning)
    #expect(after.b.sourceFrame - before.b.sourceFrame == 256)
}

@Test func s2MK2ScratchFinishesItsFadeAfterTheIncomingAudioEnds() throws {
    let core = try SampleTransport(sampleRate: 44_100)
    let frames = 150_000
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: 2 * frames), sampleRate: 44_100)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44_100)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: false)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 88_400)
    try core.perform(.touch, deck: .a, generation: generation, value: Double(frames - 300), touchRate: 0.5)
    core.processControlsWhileIdle()
    let report = try #require(core.snapshot())
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: generation, outgoingRate: -0.5, snapshot: report)
    guard case .controllerScratchResume(_, _, let entry?, _, let deadline, false, _) = release else {
        Issue.record("Expected a scratch release")
        return
    }
    #expect(entry == Double(frames - 43))
    try core.submit(release)
    core.processControlsWhileIdle()
    _ = core.renderOffline(frames: Int(deadline - report.outputFrame))
    #expect(core.snapshot()?.a.touchActive == true)
    let inside = core.renderOffline(frames: 43).left
    #expect(inside.allSatisfy { $0 > 0 })
    let ended = try #require(core.snapshot()).a
    #expect(ended.phase == .ended && ended.sourceFrame == Double(frames) && ended.continuingFrame == Double(frames))
    let tail = core.renderOffline(frames: 256).left
    #expect(tail.prefix(212).allSatisfy { $0 > 0 })
    #expect(tail.dropFirst(212).allSatisfy { $0 == 0 })
}

@Test(arguments: [false, true], [false, true])
func s2MK2ProjectedReleaseKeepsItsPreparedPosition(keylock: Bool, nearEnd: Bool) throws {
    let (core, generation) = try performanceRig()
    try core.setSync(false, deck: .a, generation: generation)
    try core.setFreeRate(1.25, deck: .a, generation: generation)
    try core.setKeylock(keylock, deck: .a, generation: generation)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 1200)
    try core.perform(.flux, deck: .a, generation: generation)
    let reported = nearEnd ? 31_980.0 : 2000.0
    try core.perform(.touch, deck: .a, generation: generation, value: reported, touchRate: 0.5)
    core.processControlsWhileIdle()
    let release = SourceControl.releaseControllerScratch(
        deck: .a, generation: generation, outgoingRate: -0.5, snapshot: core.snapshot())
    _ = core.renderOffline(frames: 16)
    let moved = try #require(core.snapshot())
    #expect(moved.a.sourceFrame != reported)
    let entry = reported + (keylock ? 257 : 308) * 8000 / 44100
    let expected = nearEnd ? 32_000 : entry
    let targets = release.preparationTargets(snapshot: moved, deck: .a, frames: 32_000)
    #expect(targets.first?.position == (nearEnd ? moved.a.sourceFrame : expected))
    #expect(targets.last?.position == moved.a.sourceFrame)
    try core.submit(release)
    core.processControlsWhileIdle()
    guard case .controllerScratchResume(_, _, _, _, let deadline, false, _) = release else {
        Issue.record("Expected the scheduled scratch release")
        return
    }
    #expect(deadline == 1247)
    #expect(deadline > moved.outputFrame)
    _ = core.renderOffline(frames: Int(deadline - moved.outputFrame))
    #expect(core.snapshot()?.a.touchActive == true)
    _ = core.renderOffline(frames: 1)
    let after = try #require(core.snapshot()).a
    #expect(after.phase == (nearEnd ? .ended : .playing))
    #expect(!after.touchActive && after.fluxEnabled)
    #expect(after.sourceFrame == expected + (nearEnd ? 0 : 1.25))
    #expect(after.continuingFrame == expected)
}

@Test func performanceLoopWrapsAndFluxReturnsToContinuingTime() throws {
    let (core, g) = try performanceRig()
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 1000)
    try core.perform(.flux, deck: .a, generation: g)
    try core.perform(.loop, deck: .a, generation: g, value: 1000, end: 2000)
    let audio = core.renderOffline(frames: 2500)
    #expect(core.snapshot()?.a.sourceFrame == 1500)
    #expect(core.snapshot()?.a.continuingFrame == 3500)
    #expect(audio.left.allSatisfy { $0.isFinite })
    #expect(zip(audio.left, audio.right).allSatisfy { abs($0 + $1) < 0.000001 })
    try core.perform(.loop, deck: .a, generation: g, enabled: false)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.sourceFrame == 3500)
    #expect(core.snapshot()?.a.loopEnabled == false)
}
@Test func fluxLoopExitAtTheEndDoesNotReplayTheTail() throws {
    let (core, g) = try performanceRig()
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 31000)
    try core.perform(.flux, deck: .a, generation: g)
    try core.perform(.loop, deck: .a, generation: g, value: 30500, end: 31500)
    _ = core.renderOffline(frames: 4000)
    let looped = try #require(core.snapshot())
    #expect(looped.a.loopEnabled && looped.a.continuingFrame == 35000)
    let release = SourceControl.performance(.loop, .a, g, value: 0, end: 0, enabled: false, quantum: 0)
    #expect(release.preparationTargets(snapshot: looped, deck: .a, frames: 32000).isEmpty)
    try core.submit(release)
    core.processControlsWhileIdle()
    let ended = try #require(core.snapshot()?.a)
    #expect(ended.phase == .ended && !ended.loopEnabled)
    #expect(ended.sourceFrame == 32000 && ended.continuingFrame == 32000)
    let output = core.renderOffline(frames: 128)
    // The two-millisecond transport fade may still decay from the last loop sample.
    #expect(output.left.dropFirst(16).allSatisfy { abs($0) < 1e-9 })
    #expect(output.right.dropFirst(16).allSatisfy { abs($0) < 1e-9 })
    #expect(core.snapshot()?.a.sourceFrame == 32000)
    #expect(core.snapshot()?.clockRunning == false)
}

@Test func freezeFluxReleaseEndsAtTheFileBoundary() throws {
    let (core, g) = try performanceRig()
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 31000)
    try core.perform(.flux, deck: .a, generation: g)
    try core.perform(.touch, deck: .a, generation: g, value: 2000, end: 3000)
    _ = core.renderOffline(frames: 4000)
    let held = try #require(core.snapshot())
    #expect(held.a.touchActive && held.a.continuingFrame == 35000)
    let release = SourceControl.performance(.touch, .a, g, value: 0, end: 0, enabled: false, quantum: 0)
    #expect(release.preparationTargets(snapshot: held, deck: .a, frames: 32000).isEmpty)
    try core.submit(release)
    core.processControlsWhileIdle()
    let after = try #require(core.snapshot()?.a)
    #expect(after.phase == .ended && !after.touchActive)
    #expect(after.sourceFrame == 32000 && after.continuingFrame == 32000)
    let tail = core.renderOffline(frames: 128)
    #expect(tail.left.dropFirst(16).allSatisfy { abs($0) < 1e-9 })
    #expect(tail.right.dropFirst(16).allSatisfy { abs($0) < 1e-9 })
    #expect(core.snapshot()?.clockRunning == false)
}

@Test func quantizedSuperSlicerReverseStartsAtTheSliceEndOnTheBeat() throws {
    let (core, g) = try performanceRig()
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 1000)
    let reverse = SourceControl.performance(.touch, .a, g, value: 4000, end: 4400,
        enabled: true, quantum: 1, touchRate: -1)
    let before = try #require(core.snapshot())
    let targets = reverse.preparationTargets(snapshot: before, deck: .a, frames: 32000)
    #expect(targets.first?.position == 4399)
    try core.submit(reverse)
    _ = core.renderOffline(frames: 3000)
    let waiting = try #require(core.snapshot()?.a)
    #expect(waiting.jumpPending && waiting.sourceFrame == 4000)
    _ = core.renderOffline(frames: 1)
    let active = try #require(core.snapshot()?.a)
    #expect(!active.jumpPending && active.touchStart == 4000 && active.touchEnd == 4400)
    #expect(active.performanceRate == -1 && active.sourceFrame == 4398)
}

@Test func performanceJumpExecutesAtSampleBoundaryAndRejectsStaleActions() throws {
    let (core, g) = try performanceRig()
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 1000)
    try core.perform(.jump, deck: .a, generation: g, value: 12000, end: 1)
    _ = core.renderOffline(frames: 3000)
    #expect(core.snapshot()?.a.sourceFrame == 4000)
    _ = core.renderOffline(frames: 1)
    #expect(core.snapshot()?.a.sourceFrame == 12001)
    try core.perform(.loop, deck: .a, generation: g + 1, value: 0, end: 4000)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().last?.error == .stale)
    #expect(core.snapshot()?.a.loopEnabled == false)
}
@Test func performanceTouchAuditionsStoppedDeckAndPanicClearsTemporaryRate() throws {
    let (core, g) = try performanceRig()
    try core.perform(.touch, deck: .a, generation: g, value: 4000)
    _ = core.renderOffline(frames: 100)
    #expect(core.snapshot()?.a.phase == .playing)
    try core.perform(.rate, deck: .a, generation: g, value: -1)
    _ = core.renderOffline(frames: 50)
    #expect(core.snapshot()?.a.sourceFrame == 4050)
    try core.perform(.touch, deck: .a, generation: g, enabled: false)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.phase == .paused)
    #expect(core.snapshot()?.a.performanceRate == 1)
    try core.perform(.touch, deck: .a, generation: g, value: 5000)
    try core.perform(.rate, deck: .a, generation: g, value: 0)
    try core.stopAll()
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.touchActive == false)
    #expect(core.snapshot()?.a.performanceRate == 1)
}
@Test func performanceRejectsInvalidLoopsWithoutChangingExistingLoop() throws {
    let (core, g) = try performanceRig()
    try core.perform(.loop, deck: .a, generation: g, value: 1000, end: 2000)
    try core.perform(.loop, deck: .a, generation: g, value: 2000, end: 1000)
    core.processControlsWhileIdle()
    #expect(core.acknowledgements().last?.error == .invalid)
    #expect(core.snapshot()?.a.loopStart == 1000)
    #expect(core.snapshot()?.a.loopEnd == 2000)
}
@Test func performanceCuesAndPreferencesSurviveRestart() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    var data = PerformancePreparation()
    data.cues["track"] = [0: .init(frame: 20), 7: .init(frame: 100, loopEnd: 200)]
    data.quantize = 0.25
    data.freezeOnLoad = true
    try data.save(to: url)
    let restored = try PerformancePreparation.load(from: url)
    #expect(restored.cues == data.cues)
    #expect(restored.quantize == 0.25)
    #expect(restored.freezeOnLoad)
}

@Test func performanceKeylockNeverReadsBeyondLoopOrSlice() throws {
    for slice in [false, true] {
        let core = try SampleTransport(sampleRate: 8000)
        var samples = [Float](repeating: 0.3, count: 32000 * 2)
        for frame in 8000..<12000 {
            samples[frame * 2] = 0
            samples[frame * 2 + 1] = 0
        }
        let g = try core.load(
            PCMAsset(interleavedStereo: samples, sampleRate: 8000), deck: .a,
            grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000), keylock: true)
        try core.setMasterBPM(150)
        try core.perform(slice ? .touch : .loop, deck: .a, generation: g, value: 8000, end: 12000)
        if !slice { try core.play(deck: .a, generation: g) }
        let audio = core.renderOffline(frames: 24000)
        #expect(audio.left.allSatisfy { abs($0) < 0.000001 })
        #expect(audio.right.allSatisfy { abs($0) < 0.000001 })
    }
}
@Test func performanceDelayTailContinuesAfterPauseAndEffectsRemainFinite() throws {
    let (core, g) = try performanceRig()
    try core.setEffect(0, slot: 0, x: 0, y: 0.7, enabled: true, deck: .a)
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 7000)
    try core.play(deck: .a, generation: g)
    let tail = core.renderOffline(frames: 1500)
    #expect(tail.left.contains { abs($0) > 0.0001 })
    #expect(tail.left.allSatisfy { $0.isFinite })
    for kind in 0..<5 {
        for slot in 0..<3 { try core.setEffect(kind, slot: slot, x: 1, y: 1, enabled: true, deck: .a) }
        let output = core.renderOffline(frames: 1000)
        #expect(output.left.allSatisfy { $0.isFinite && abs($0) < 10 })
    }
}

@Test(arguments: [(false, false), (true, false), (false, true)],
      [(false, false), (false, true), (true, false), (true, true)])
func performanceDelayReleaseKeepsOnlyThePreviousFeed(
    timing: (free: Bool, dotted: Bool), actions: (stop: Bool, restart: Bool)
) throws {
    let rate = 8000
    let first = 256
    let lift = 320
    let later = 400
    let x = timing.dotted ? 0.5 : 0
    let distance = timing.dotted ? 3000 : timing.free ? 200 : 1000
    let end = later + distance * 2 + 1
    var samples = [Float](repeating: 0, count: end * 2)
    samples[first * 2] = 0.25
    samples[later * 2 + 1] = 0.25

    let core = try SampleTransport(sampleRate: Double(rate))
    let generation = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: Double(rate)), deck: .a,
        grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: Double(rate)))
    try core.setEffect(0, slot: 0, x: x, y: 1, enabled: true, deck: .a, synced: !timing.free, dottedDelay: timing.dotted)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: lift)
    try core.setEffect(0, slot: 0, x: x, y: 1, enabled: false, deck: .a, synced: !timing.free, dottedDelay: timing.dotted)
    let reengage = 432
    let bypassed = core.renderOffline(frames: reengage - lift)
    #expect(abs(bypassed.right[later - lift]) > 0.1)

    if actions.stop { try core.play(deck: .a, generation: generation) }
    try core.setEffect(
        0, slot: 0, x: x, y: 1, enabled: actions.restart, deck: .a, synced: !timing.free, dottedDelay: timing.dotted)
    let output = core.renderOffline(frames: end - reengage)
    #expect(output.right.allSatisfy { abs($0) < 0.000001 })
    if actions.restart {
        #expect(output.left.allSatisfy { abs($0) < 0.000001 })
    } else {
        #expect(abs(output.left[first + distance - reengage]) > 0.05)
        #expect(abs(output.left[first + 2 * distance - reengage]) > 0.025)
    }
}

@Test func performanceDelayTailExpiresAfterRelease() throws {
    let core = try SampleTransport(sampleRate: 8000)
    let impulse = 256
    let distance = 32000
    var samples = [Float](repeating: 0, count: (impulse + 6 * distance + 1) * 2)
    samples[impulse * 2] = 0.25
    let generation = try core.load(
        PCMAsset(interleavedStereo: samples, sampleRate: 8000), deck: .a,
        grid: BeatGrid(bpm: 60, anchorFrame: 0, sampleRate: 8000))
    try core.setMasterBPM(60)
    try core.setEffect(0, slot: 0, x: 1, y: 1, enabled: true, deck: .a)
    try core.play(deck: .a, generation: generation)
    let lift = 1920
    _ = core.renderOffline(frames: lift)
    try core.setEffect(0, slot: 0, x: 1, y: 1, enabled: false, deck: .a)
    _ = core.renderOffline(frames: 3 * distance - lift)
    try core.setEffect(0, slot: 0, x: 1, y: 1, enabled: false, deck: .a)

    let end = core.renderOffline(frames: impulse + 3 * distance + 1).left
    #expect(abs(end[impulse + 2 * distance]) > 0.001)
    #expect(abs(end[impulse + 3 * distance]) < 0.000001)
}

@Test func performanceEffectChangesCannotReplayInvalidatedHistory() throws {
    let (core, g) = try performanceRig()
    try core.setEffect(0, slot: 0, x: 0, y: 1, enabled: true, deck: .a)
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 24000)
    try core.play(deck: .a, generation: g)
    // Gater has no tail. Let the mixer settle while the source remains paused.
    try core.setEffect(3, slot: 0, x: 0, y: 1, enabled: true, deck: .a)
    _ = core.renderOffline(frames: 4000)
    for kind in [0, 1, 2, 4, 0] {
        try core.setEffect(kind, slot: 0, x: 0, y: 1, enabled: true, deck: .a)
        let output = core.renderOffline(frames: 20000)
        #expect(output.left.allSatisfy { abs($0) < 0.000001 })
        #expect(output.right.allSatisfy { abs($0) < 0.000001 })
    }
}

@Test func performanceEffectChangesSmoothTheOutputBoundary() throws {
    for changeKind in [false, true] {
        let core = try SampleTransport(sampleRate: 8000)
        let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.25, count: 80000), sampleRate: 8000)
        let g = try core.load(asset, deck: .a, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000))
        try core.setEffect(0, slot: 0, x: 0, y: 1, enabled: true, deck: .a)
        try core.play(deck: .a, generation: g)
        let before = core.renderOffline(frames: 12000).left.last!
        try core.setEffect(changeKind ? 3 : 0, slot: 0, x: changeKind ? 0 : 1, y: 1, enabled: true, deck: .a)
        let changed = core.renderOffline(frames: 100).left
        #expect(abs(changed[0] - before) < 0.01)
        #expect(changed.allSatisfy { $0.isFinite })
        #expect(zip(changed, changed.dropFirst()).allSatisfy { abs($0 - $1) < 0.01 })
    }
}

@Test func performanceSavedLoopRecallCommitsBothBoundsAtQuantizedBoundary() throws {
    let (core, g) = try performanceRig()
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 1000)
    try core.perform(.loop, deck: .a, generation: g, value: 12000, end: 16000, quantum: 1)
    _ = core.renderOffline(frames: 3000)
    #expect(core.snapshot()?.a.loopEnabled == false)
    #expect(core.snapshot()?.a.sourceFrame == 4000)
    _ = core.renderOffline(frames: 1)
    #expect(core.snapshot()?.a.loopEnabled == true)
    #expect(core.snapshot()?.a.loopStart == 12000)
    #expect(core.snapshot()?.a.loopEnd == 16000)
    #expect(core.snapshot()?.a.sourceFrame == 12001)
}

@Test(arguments: [false, true], [false, true])
@MainActor func queuedLoopPreparesTheExactStreamedEntryDuringKeyLockChange(stored: Bool, flux: Bool) async throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm")
    defer { try? FileManager.default.removeItem(at: file) }
    let frames = 288_000
    let samples = (0..<(frames * 2)).map { Float(0.2 * sin(Double($0 / 2) * 0.013)) }
    try samples.withUnsafeBytes { try Data($0).write(to: file) }
    let asset = try PCMAsset(streamedFile: file, frames: UInt64(frames), sampleRate: 48_000)
    let core = try SampleTransport()
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48_000)
    let generation = try core.reserveLoad(asset, deck: .a, grid: grid)
    func prepare(_ targets: [PCMSourceTarget]) async throws -> UInt64 {
        let deadline = Date().addingTimeInterval(5)
        return try await asset.prepareSources(targets, generation: generation) {
            if Date() > deadline { throw TransportError.sourceCold }
        }
    }
    func submit(_ control: SourceControl, targets: [PCMSourceTarget]) async throws {
        let ticket = try await prepare(targets)
        let id = try core.submit(control, preparations: [.init(asset: asset, deck: .a, generation: generation, ticket: ticket)])
        core.processControlsWhileIdle()
        let receipt = try #require(core.acknowledgements().first { $0.commandID == id })
        try #require(receipt.error == nil)
    }

    let loadTicket = try await prepare([.init(position: 0)])
    try core.submitPreparedLoad(generation: generation, preparationTicket: loadTicket)
    core.processControlsWhileIdle()
    try #require(core.acknowledgements().allSatisfy { $0.error == nil })
    try await submit(.play(.a, generation), targets: [.init(position: 0)])
    try core.perform(.flux, deck: .a, generation: generation, enabled: flux)
    for _ in 0..<6 {
        _ = core.renderOffline(frames: 1_000)
    }
    let before = try #require(core.snapshot())
    try #require(before.a.phase == .playing)
    try #require(before.a.sourceFrame == 6_000)

    let start = 144_400.0
    let end = 187_000.0
    let destination = stored ? start : 168_000
    let loop: SourceControl = stored ? .cueRecall(.a, generation, frame: start, loopEnd: end, quantum: 1)
        : .performance(.loop, .a, generation, value: start, end: end, enabled: true, quantum: 1)
    try await submit(loop, targets: loop.preparationTargets(snapshot: before, deck: .a, frames: asset.frames))
    let pending = try #require(core.snapshot())
    try #require(pending.a.jumpPending && pending.a.sourceFrame == before.a.sourceFrame)

    let keylock = SourceControl.keylock(true, .a, generation)
    let targets = keylock.preparationTargets(snapshot: pending, deck: .a, frames: asset.frames)
    #expect(targets.contains {
        $0.position == destination && $0.loopStart == start && $0.loopEnd == end
            && $0.keylock && $0.reserveContinuing == flux
    })
    try await submit(keylock, targets: targets)
    for _ in 0..<18 {
        _ = core.renderOffline(frames: 1_000)
    }
    #expect(core.snapshot()?.a.loopEnabled == false)
    _ = core.renderOffline(frames: 1)
    let committed = try #require(core.snapshot())
    #expect(committed.a.sourceFrame == destination + 1)
    #expect(committed.a.loopStart == start && committed.a.loopEnd == end)
    #expect(committed.a.keylock && committed.a.fluxEnabled == flux)
    #expect(!core.streamingSummary().continuityFailed)
}

@Test func documentedQuantizeMenuDefaultAndLegacyMigrationPreserveCues() throws {
    #expect(PerformancePreparation.quantizeSizes == [0.25, 0.5, 1, 4])
    #expect(PerformancePreparation().quantize == 0.5)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    for legacy in [0.0, 2, 8] {
        var value = PerformancePreparation()
        value.quantize = legacy
        value.cues["track"] = [3: .init(frame: 4000, loopEnd: 8000)]
        try JSONEncoder().encode(value).write(to: url)
        let migrated = try PerformancePreparation.load(from: url)
        #expect(migrated.quantize == 0.5)
        #expect(migrated.cues == value.cues)
        try migrated.save(to: url)
        #expect(try PerformancePreparation.load(from: url).quantize == 0.5)
    }
}

@Test func savedLoopRecallJumpsToStartWhenPausedInsideExistingLoop() throws {
    let (core, g) = try performanceRig()
    try core.play(deck: .a, generation: g)
    _ = core.renderOffline(frames: 10)
    try core.play(deck: .a, generation: g)
    try core.perform(.jump, deck: .a, generation: g, value: 1500)
    try core.perform(.loop, deck: .a, generation: g, value: 1000, end: 3000)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.sourceFrame == 1500)
    try core.perform(.loop, deck: .a, generation: g, value: 1000, end: 3000, quantum: 0.5)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.sourceFrame == 1000)
    #expect(core.snapshot()?.a.phase == .paused)
    #expect(core.snapshot()?.a.loopEnabled == true)
}

@Test func loopSizesAreIndependentAndMigrateFromLegacyPreference() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let legacy = PerformancePreparation()
    try legacy.save(to: url)
    var settings = try PerformancePreparation.load(from: url)
    #expect(settings.loopBeats(for: .a) == 4)
    #expect(settings.loopBeats(for: .b) == 4)
    settings.setLoopBeats(8, for: .a)
    settings.setLoopBeats(0.5, for: .b)
    try settings.save(to: url)
    let restored = try PerformancePreparation.load(from: url)
    #expect(restored.loopBeats(for: .a) == 8)
    #expect(restored.loopBeats(for: .b) == 0.5)
}

@Test(arguments: [false, true], [false, true])
func playingHotcueUsesTheActiveLoopBounds(synced: Bool, flux: Bool) throws {
    let (core, generation) = try performanceRig()
    try core.setSync(synced, deck: .a, generation: generation)
    if flux { try core.perform(.flux, deck: .a, generation: generation) }
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 8350)
    try core.perform(.loop, deck: .a, generation: generation, value: 8000, end: 12000)
    _ = core.renderOffline(frames: 700)

    let preroll = 254.0 * 8000 / 44100
    let cases: [(Double, Double)] = [
        (4000.5, 8000), (8000, 8000), (9200.5, 9200.5), (12000, 12000), (14000.5, 8000),
    ]
    for (cue, destination) in cases {
        let before = try #require(core.snapshot())
        let control = SourceControl.playingHotcue(cue, .a, generation)
        let targets = control.preparationTargets(snapshot: before, deck: .a, frames: 32000)
        let target = try #require(targets.first)
        #expect(abs(target.position - (destination - preroll)) < 1e-9)
        #expect(targets.contains { $0.position == 12000 && $0.loopEnd == 0 })

        try core.submit(control)
        core.processControlsWhileIdle()
        let after = try #require(core.snapshot())
        #expect(after.a.sourceFrame == destination && !after.a.jumpPending && after.a.phase == .playing)
        #expect(after.a.loopEnabled && after.a.loopStart == 8000 && after.a.loopEnd == 12000)
        #expect(after.a.continuingFrame == before.a.continuingFrame)
        #expect(after.masterBeat == before.masterBeat && after.a.synced == synced && after.a.fluxEnabled == flux)

        _ = core.renderOffline(frames: 32)
        #expect(core.snapshot()?.a.sourceFrame == destination)
        #expect(core.waveformPosition(deck: .a, generation: generation)?.framesPerSecond == 0)
        _ = core.renderOffline(frames: 32)
        let landed = destination == 12000 ? 8000.0 : destination
        #expect(abs((core.snapshot()?.a.sourceFrame ?? 0) - (landed + 64 - preroll)) < 1e-9)
    }
}

@Test func stopDuringPlayingHotcueParksTheAudibleRead() throws {
    let (core, generation) = try performanceRig()
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 256)
    try core.submit(.playingHotcue(8000, .a, generation))
    _ = core.renderOffline(frames: 8)
    #expect(core.snapshot()?.a.sourceFrame == 8000)

    try core.play(deck: .a, generation: generation)
    core.processControlsWhileIdle()
    let stopped = try #require(core.snapshot()?.a)
    #expect(stopped.phase == .paused)
    #expect(abs(stopped.sourceFrame - (8000 + 8 - 254.0 * 8000 / 44100)) < 1e-9)
}

@Test(arguments: [0.25, 0.5, 1.0, 4.0])
func stoppedHotcueUsesQuantizedPreviewAndReturnsToTheSavedFrame(quantum: Double) throws {
    let (core, a) = try performanceRig()
    let reference = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 64000), sampleRate: 8000)
    let b = try core.load(reference, deck: .b, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000))
    try core.setSync(true, deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    _ = core.renderOffline(frames: 4210)
    let cue = 9011.5
    let control = SourceControl.cueRecall(.a, a, frame: cue, loopEnd: nil, quantum: quantum, preview: true)
    try core.submit(control)
    core.processControlsWhileIdle()
    let roundedCue = [0.25: 9000.0, 0.5: 10000.0][quantum] ?? 8000.0
    let boundary = quantum == 4 ? 2.0 : 1 + quantum
    let before = try #require(core.snapshot()?.a)
    #expect(before.phase == .queued)
    #expect(before.touchActive && !before.touchWasPlaying)
    #expect(before.sourceFrame == roundedCue)
    #expect(before.targetBeat == boundary)
    let wait = Int(boundary * 4000) - 4210
    let audio = core.renderOffline(frames: wait + 33)
    #expect(audio.left.prefix(wait).allSatisfy { abs($0) < 1e-9 })
    #expect(audio.left.dropFirst(wait).contains { abs($0) > 1e-6 })
    let after = try #require(core.snapshot()?.a)
    #expect(after.phase == .playing && after.touchActive)
    #expect(after.lastStartOutputFrame == UInt64(boundary * 4000))
    #expect(after.sourceFrame == roundedCue + 33)
    try core.submit(.finishCueContact(deck: .a, generation: a, cue: cue, continuePlaying: false, previewOnly: true))
    core.processControlsWhileIdle()
    let parked = try #require(core.snapshot()?.a)
    #expect(parked.phase == .paused && !parked.touchActive && parked.synced)
    #expect(parked.sourceFrame == cue)
}

@Test(arguments: [false, true], [false, true])
func stoppedHotcueReleaseCancelsTheQueueOrParksTheImmediatePreview(audibleReference: Bool, synced: Bool) throws {
    let (core, a) = try performanceRig()
    // Mixer gain and transport state establish the reference even during a quiet part of a track.
    let reference = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 64000), sampleRate: 8000)
    let b = try core.load(reference, deck: .b, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000))
    try core.setSync(synced, deck: .a, generation: a)
    try core.perform(.flux, deck: .a, generation: a)
    try core.setMixer(.volume, value: audibleReference ? 1 : 0, deck: .b)
    try core.play(deck: .b, generation: b)
    _ = core.renderOffline(frames: 4210)
    let cue = 9011.5
    try core.submit(.cueRecall(.a, a, frame: cue, loopEnd: nil, quantum: 1, preview: true))
    core.processControlsWhileIdle()
    let preview = try #require(core.snapshot()?.a)
    let quantized = audibleReference && synced
    #expect(preview.phase == (quantized ? .queued : .playing))
    #expect(preview.sourceFrame == (quantized ? 8000 : cue))
    #expect(preview.touchActive && preview.synced == synced && preview.fluxEnabled)
    try core.submit(.finishCueContact(deck: .a, generation: a, cue: cue, continuePlaying: false, previewOnly: true))
    let output = core.renderOffline(frames: 5000)
    let parked = try #require(core.snapshot()?.a)
    #expect(parked.phase == .paused && !parked.touchActive && parked.targetBeat == nil)
    #expect(parked.sourceFrame == cue && parked.fluxEnabled)
    #expect(output.left.allSatisfy { abs($0) < 1e-9 })
}

@Test(arguments: [0.25, 0.5, 1.0, 4.0])
func hotcuePlayRetainsTheQueuedDeadlineAfterPadRelease(quantum: Double) throws {
    let (core, a) = try performanceRig()
    let reference = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 64000), sampleRate: 8000)
    let b = try core.load(reference, deck: .b, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000))
    try core.setSync(true, deck: .a, generation: a)
    try core.perform(.flux, deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    let elapsed = 4210
    _ = core.renderOffline(frames: elapsed)
    let cue = 9011.5
    try core.submit(.cueRecall(.a, a, frame: cue, loopEnd: nil, quantum: quantum, preview: true))
    core.processControlsWhileIdle()
    let preview = try #require(core.snapshot())
    let boundary = try #require(preview.a.targetBeat)
    #expect(preview.a.phase == .queued && preview.a.touchActive)

    try core.submit(.promoteHotcue(.a, a, frame: cue, quantum: quantum))
    try core.submit(.finishCueContact(deck: .a, generation: a, cue: cue, continuePlaying: false, previewOnly: true))
    core.processControlsWhileIdle()
    let promoted = try #require(core.snapshot())
    #expect(promoted.a.phase == .queued && !promoted.a.touchActive)
    #expect(promoted.a.fluxEnabled && promoted.a.synced)
    #expect(promoted.a.targetBeat == boundary && promoted.masterBeat == preview.masterBeat)
    #expect(promoted.a.sourceFrame == preview.a.sourceFrame)

    let deadline = Int(boundary * 4000)
    let wait = deadline - elapsed
    let audio = core.renderOffline(frames: wait + 33)
    #expect(audio.left.prefix(wait).allSatisfy { abs($0) < 1e-9 })
    #expect(audio.left.dropFirst(wait).contains { abs($0) > 1e-6 })
    let playing = try #require(core.snapshot()?.a)
    #expect(playing.phase == .playing && !playing.touchActive)
    #expect(playing.lastStartOutputFrame == UInt64(deadline))
    #expect(playing.sourceFrame == preview.a.sourceFrame + 33)
}

@Test func stoppedHotcueRoundsAnExactPickupTieTowardBeatOne() throws {
    let (core, a) = try performanceRig()
    let reference = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 64000), sampleRate: 8000)
    let b = try core.load(reference, deck: .b, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000))
    try core.updateGrid(BeatGrid(bpm: 120, anchorFrame: 4000, sampleRate: 8000), deck: .a, generation: a)
    try core.setSync(true, deck: .a, generation: a)
    try core.play(deck: .b, generation: b)
    _ = core.renderOffline(frames: 4210)
    let control = SourceControl.cueRecall(.a, a, frame: 2000, loopEnd: nil, quantum: 4, preview: true)
    let snapshot = try #require(core.snapshot())
    #expect(Set(control.preparationTargets(snapshot: snapshot, deck: .a, frames: 32000).map(\.position)) == [2000, 4000])
    try core.submit(control)
    core.processControlsWhileIdle()
    #expect(core.snapshot()?.a.targetBeat == 4)
    #expect(core.snapshot()?.a.sourceFrame == 4000)
}

@Test func stoppedHotcueReleaseCannotParkOrdinaryPlayback() throws {
    let (core, a) = try performanceRig()
    try core.play(deck: .a, generation: a)
    _ = core.renderOffline(frames: 128)
    try core.submit(.finishCueContact(deck: .a, generation: a, cue: 2000, continuePlaying: false, previewOnly: true))
    _ = core.renderOffline(frames: 128)
    let playing = try #require(core.snapshot()?.a)
    #expect(playing.phase == .playing)
    #expect(playing.sourceFrame == 256)
}
