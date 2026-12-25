import Foundation
import os
import Testing
@testable import TDJCore
@testable import TDJInterface

struct HardwareControlIngressTests {
    @Test @MainActor func hardwareCueReachesNativeAudioWhileUIIsBlocked() throws {
        let actual = try SampleTransport()
        let expected = try SampleTransport()
        let samples = (0..<48_000).flatMap { frame -> [Float] in
            let left = Float(0.2 * sin(2 * .pi * 220 * Double(frame) / 48_000))
            let right = Float(0.2 * sin(2 * .pi * 330 * Double(frame) / 48_000))
            return [left, right]
        }
        for core in [actual, expected] {
            let asset = try PCMAsset(interleavedStereo: samples, sampleRate: 48_000)
            let generation = try core.load(asset, deck: .b, grid: nil, synced: false)
            try core.play(deck: .b, generation: generation)
            try core.setMixer(.cueBlend, value: 0)
            _ = core.renderBusesOffline(frames: 512)
            _ = core.acknowledgements()
        }
        let ingress = HardwareControlIngress(core: actual)
        ingress.updateAccess(.init(entitled: true, previewEndsAt: .distantPast,
                                   performanceStart: nil, controllerStart: nil, freeLimit: 0))
        let result = OSAllocatedUnfairLock(initialState: false)
        let completed = DispatchSemaphore(value: 0)
        DispatchQueue(label: "hardware-control-proof").async {
            defer { completed.signal() }
            var prior = UInt64(1) << 63
            do {
                for index in 0..<8 {
                    let id = try ingress.submitCue(deck: .b)
                    guard id == prior + 1 else { return }
                    prior = id
                    try expected.toggleHeadphoneCue(deck: .b)
                    for block in 0..<2 {
                        let a = actual.renderBusesOffline(frames: 512)
                        let b = expected.renderBusesOffline(frames: 512)
                        guard a.left == b.left, a.right == b.right, a.cueLeft == b.cueLeft,
                              a.cueRight == b.cueRight else { return }
                        if block == 1 {
                            let peak = a.cueLeft.map(abs).max() ?? 0
                            guard index % 2 == 0 ? peak > 0.01 : peak < 0.000_001 else { return }
                        }
                    }
                    let completion = actual.hardwareControlCompletion
                    guard completion.completed == id, completion.failed == 0,
                          actual.acknowledgements().isEmpty else { return }
                    _ = expected.acknowledgements()
                }
                result.withLock { $0 = true }
            } catch { return }
        }
        // This blocks MainActor by design. Worker must complete all eight
        // command submissions, native acknowledgements and render checks first.
        #expect(completed.wait(timeout: .now() + 5) == .success)
        #expect(result.withLock { $0 })
    }

    @Test func z1RouteUsesConnectionBaselineModeAndOrderedCalibratedBlend() throws {
        func report(_ buttons: UInt8, blend: UInt16 = 0) throws -> Z1InputReport {
            var bytes = [UInt8](repeating: 0, count: 30)
            bytes[0] = 1
            bytes[21] = UInt8(blend & 255)
            bytes[22] = UInt8(blend >> 8)
            bytes[29] = buttons
            return try Z1InputReport(bytes: bytes)
        }
        var route = HardwareZ1ControlRoute()
        var events: [HardwareHeadphoneControl] = []
        _ = route.consume(try report(0x10)) { events.append($0) }
        #expect(events == [.blend(0)])
        _ = route.consume(try report(0x10)) { events.append($0) }
        _ = route.consume(try report(0)) { events.append($0) }
        _ = route.consume(try report(0x12)) { events.append($0) } // MODE + A is Play.
        _ = route.consume(try report(0)) { events.append($0) }
        _ = route.consume(try report(0x11, blend: 4095)) { events.append($0) }
        #expect(events == [.blend(0), .blend(1), .cue(.a, selected: nil), .cue(.b, selected: nil)])
        route = .init() // Reconnection while held must not fire either cue.
        events.removeAll()
        _ = route.consume(try report(0x11, blend: 4095)) { events.append($0) }
        #expect(events == [.blend(1)])
        _ = route.consume(try report(0)) { events.append($0) }
        _ = route.consume(try report(1)) { events.append($0) }
        #expect(events == [.blend(1), .blend(0), .cue(.b, selected: nil)])
    }

    @Test func expiredControllerEntitlementRejectsWithoutLateToggle() throws {
        let core = try SampleTransport()
        let failures = OSAllocatedUnfairLock(initialState: [String]())
        let ingress = HardwareControlIngress(core: core, onFailure: { value in failures.withLock { $0.append(value) } })
        ingress.updateAccess(.init(entitled: false, previewEndsAt: .distantPast,
                                   performanceStart: .distantPast, controllerStart: .distantPast, freeLimit: 50 * 60))
        #expect(throws: TransportError.protectedDeck) { try ingress.submitCue(deck: .a) }
        #expect(failures.withLock { $0.count } == 1)
        core.processControlsWhileIdle()
        #expect(core.acknowledgements().isEmpty)
        #expect(core.headphoneCueMask == 0)
    }
}

/// The original Z1 MODE Play/Stop control remains on the transport owner until
/// the generation-aware ingress migrates. This virtual regression exercises its
/// actual worker-delivery envelope, not a claim of off-main Play/Stop.
@Test @MainActor func originalZ1WorkerPlayStopEdgesWhilePeerPlaysAndLoadIsPending() async throws {
    let (model, root, track) = try await loadPlayheadFixture(streaming: true)
    defer { try? FileManager.default.removeItem(at: root) }
    model.configureHardwareIngressAccess()
    model.load(trackID: track.id, deck: .b)
    await model.playbackLoads?.value
    model.toggleSync(deck: .b)
    model.pressPlay(deck: .b, vinylStop: false)
    await model.flushTransportRequests()
    #expect(model.playback.core.snapshot()?.b.phase == .playing)

    var route = HardwareZ1ControlRoute()
    func report(_ buttons: UInt8) throws {
        var bytes = [UInt8](repeating: 0, count: 30)
        bytes[0] = 1
        for index in stride(from: 1, to: 29, by: 2) { bytes[index] = 0xff; bytes[index + 1] = 7 }
        bytes[29] = buttons
        let delivery = route.consume(try Z1InputReport(bytes: bytes)) { control in
            _ = try? model.hardwareControlIngress.submit(control)
        }
        model.receiveHardwareZ1Reports([delivery])
    }

    // Establish baseline and then hold the selected track's decode in flight.
    try report(0)
    let (entered, enteredSignal) = AsyncStream<Void>.makeStream()
    let (released, releaseSignal) = AsyncStream<Void>.makeStream()
    model.playback.loadCheckpoint = { checkpoint in
        if case .decoded = checkpoint {
            enteredSignal.yield(())
            for await _ in released { break }
        }
    }
    model.load(trackID: track.id, deck: .a)
    for await _ in entered { break }
    #expect(model.isPreparingTrack(.a))
    try report(2)
    try report(0x12)            // MODE + A: queue once.
    #expect(model.playWhenReady.contains(.a))
    try report(0x12)            // Still held: no second edge.
    #expect(model.playWhenReady.contains(.a))
    try report(2)
    try report(0x12)            // Intentional second edge cancels the queued start.
    #expect(!model.playWhenReady.contains(.a))
    try report(2)
    try report(0x12)            // A new press queues once again.
    #expect(model.playWhenReady.contains(.a))
    try report(0x12)
    let peerBefore = try #require(model.playback.core.snapshot()?.b.sourceFrame)
    let peerAudio = model.playback.core.renderOffline(frames: 512)
    #expect(model.playback.core.snapshot()?.b.phase == .playing)
    #expect((model.playback.core.snapshot()?.b.sourceFrame ?? 0) > peerBefore)
    let finitePeer = peerAudio.left.allSatisfy { $0.isFinite }
    #expect(finitePeer)
    releaseSignal.yield(())
    releaseSignal.finish()
    await model.playbackLoads?.value
    model.playback.loadCheckpoint = nil
    await model.flushTransportRequests()
    await model.playback.flushSourcePreparations()
    for _ in 0..<256 {
        if model.playback.core.snapshot()?.a.phase == .playing { break }
        _ = model.playback.core.renderOffline(frames: 512)
        model.refreshPlayback()
    }
    #expect(model.playback.core.snapshot()?.a.phase == .playing)
    #expect(model.playback.core.snapshot()?.b.phase == .playing)

    // Ready/playing transport: a released/repressed MODE button stops once.
    try report(2)
    try report(0x12)
    await model.flushTransportRequests()
    for _ in 0..<256 {
        if model.playback.core.snapshot()?.a.phase.active != true { break }
        _ = model.playback.core.renderOffline(frames: 512)
        model.refreshPlayback()
    }
    #expect(model.playback.core.snapshot()?.a.phase.active == false)
    let stopped = model.playback.core.snapshot()?.a.sourceFrame
    try report(0x12)            // Holding Stop must never start it again.
    await model.flushTransportRequests()
    #expect(model.playback.core.snapshot()?.a.phase.active == false)
    #expect(model.playback.core.snapshot()?.a.sourceFrame == stopped)
    await model.finishForShutdown()
}
