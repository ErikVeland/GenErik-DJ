import Foundation
import Testing

@testable import TDJCore
@testable import TDJInterface

private func crossfaderReport(_ position: UInt16) throws -> Z1InputReport {
    var controls = [UInt16](repeating: 2048, count: 14)
    controls[11] = 4095
    controls[12] = 4095
    controls[13] = position
    return try Z1InputReport(bytes: [1] + controls.flatMap { [UInt8($0 & 255), UInt8($0 >> 8)] } + [0])
}

@Test @MainActor func crossfaderPendingPositionYieldsToNewInputAndRejectsInvalidValues() throws {
    let controller = try PlaybackController(offline: true)
    defer { controller.stopAudio() }
    for _ in 0..<127 { try controller.core.setMixer(.master, value: 0.5) }
    try controller.setMixer(.crossfader, value: 0.1)
    try controller.setMixer(.crossfader, value: 0.75)
    controller.maintainControlState()
    #expect(controller.core.snapshot()?.crossfader == 0.75)
    for _ in 0..<127 { try controller.core.setMixer(.master, value: 0.5) }
    try controller.setMixer(.crossfader, value: 0.25)
    #expect(throws: TransportError.invalid) { try controller.setMixer(.crossfader, value: .nan) }
    controller.maintainControlState()
    #expect(controller.core.snapshot()?.crossfader == 0.25)
}

@Test @MainActor func crossfaderPendingPositionArrivesWithoutVisualPolling() async throws {
    let controller = try PlaybackController(offline: true)
    defer { controller.stopAudio() }
    for _ in 0..<127 { try controller.core.setMixer(.master, value: 0.5) }
    try controller.setMixer(.crossfader, value: 0.2)
    let deadline = ContinuousClock.now + .milliseconds(250)
    while controller.core.snapshot()?.crossfader != 0.2, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(controller.core.snapshot()?.crossfader == 0.2)
}

@Test @MainActor func z1CrossfaderReturnsFromSilenceAfterQueuePressureWithoutRestart() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    model.configureZ1Bridge(try Z1CrossfaderCalibration(minimum: 0, maximum: 4095))
    let core = model.playback.core
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.4, count: 48000 * 8), sampleRate: 48000)
    let generation = try core.load(asset, deck: .a, grid: nil, synced: false)
    try core.play(deck: .a, generation: generation)
    model.receiveZ1(try crossfaderReport(4095))
    let closing = core.renderOffline(frames: 512)
    #expect(abs(closing.left[511] - 0.00012798) < 1e-6)
    #expect(core.renderOffline(frames: 1).left[0] == 0)
    var full = false
    for _ in 0..<128 {
        do { try core.setMixer(.master, value: 0.5) } catch TransportError.queueFull {
            full = true
            break
        }
    }
    try #require(full)
    let before = try #require(core.snapshot()?.a.sourceFrame)
    model.receiveZ1(try crossfaderReport(0))
    for _ in 0..<3 {
        _ = core.renderOffline(frames: 512)
        model.playback.maintainControlState()
    }
    let audible = core.renderOffline(frames: 512)
    #expect(core.snapshot()?.crossfader == 0)
    #expect(core.snapshot()?.a.phase == .playing)
    #expect(try #require(core.snapshot()?.a.sourceFrame) > before)
    #expect(audible.left.suffix(256).allSatisfy { $0 > 0.15 })
    await model.finishForShutdown()
}

@Test @MainActor func z1NativeCalibratedFaderMutesMasterWithoutMutingHeadphoneCue() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let core = model.playback.core
    var startup = Z1AccessoryProtocol.Startup()
    for id in UInt8(0xd0)...0xd2 {
        _ = try startup.consume(.init(reportID: id, payload: Array(repeating: 0xff, count: 32)))
    }
    model.applyZ1ConnectionState("Z1 native controls connected.", mapper: startup.controlMapper)

    for deck in DeckID.primary {
        let signal: [Float] = deck == .a ? [0.25, 0] : [0, -0.125]
        let asset = try PCMAsset(
            interleavedStereo: Array(repeating: signal, count: 12_000).flatMap { $0 }, sampleRate: 48_000)
        let generation = try core.load(asset, deck: deck, grid: nil, synced: false)
        try core.play(deck: deck, generation: generation)
    }
    var controls = [UInt16](repeating: 2048, count: 14)
    controls[10] = 30
    controls[11] = 30
    controls[12] = 4095
    func send(buttons: UInt8 = 0) throws {
        let bytes = controls.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] }
        let report = try startup.input(.init(reportID: 1, payload: bytes + [buttons]))
        model.receiveZ1(try #require(report))
    }
    try send()
    try send(buttons: 0x10)
    _ = core.renderBusesOffline(frames: 512)
    let split = core.renderBusesOffline(frames: 128)
    #expect(split.left.allSatisfy { $0 == 0 } && split.right.allSatisfy { $0 < 0 })
    #expect(split.cueLeft.allSatisfy { $0 > 0 } && split.cueRight.allSatisfy { $0 == 0 })

    controls[13] = 20
    try send()
    _ = core.renderBusesOffline(frames: 512)
    let muted = core.renderBusesOffline(frames: 128)
    #expect(muted.left.allSatisfy { $0 == 0 } && muted.right.allSatisfy { $0 == 0 })
    #expect(muted.cueLeft == split.cueLeft && muted.cueRight == split.cueRight)
    #expect(core.snapshot()?.a.phase == .playing && core.snapshot()?.b.phase == .playing)
    await model.finishForShutdown()
}
