import Foundation
import TDJCore
import Testing

@testable import TDJInterface

@Test @MainActor func z1ControlsSelectedEffectXWithoutReplacingTouchYOrOtherSlots() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    var effect = EffectControl()
    effect.kind = 4
    effect.x = 0.2
    effect.y = 0.85
    model.setEffect(effect, slot: 2, deck: .a)
    model.selectedEffectSlots[.a] = 2
    func report(_ buttons: UInt8, _ x: UInt16 = 2047) throws -> Z1InputReport {
        var bytes = [UInt8](repeating: 0, count: 30)
        bytes[0] = 1
        for offset in stride(from: 1, to: 29, by: 2) {
            bytes[offset] = 0xff
            bytes[offset + 1] = 7
        }
        bytes[9] = UInt8(x & 255)
        bytes[10] = UInt8(x >> 8)
        bytes[29] = buttons
        return try Z1InputReport(bytes: bytes)
    }
    model.receiveZ1(try report(0))
    model.receiveZ1(try report(6))
    model.receiveZ1(try report(0, 4095))
    #expect(model.effects[.a]?[2]?.x == 1)
    #expect(model.effects[.a]?[2]?.y == 0.85)
    #expect(model.effects[.a]?[2]?.enabled == false)
    model.receiveZ1(try report(4, 4095))
    #expect(model.effects[.a]?[2]?.enabled == true)
    #expect(model.effects[.a]?[0] == nil && model.effects[.b] == nil)
    await model.flushPerformanceWrites()
    let restarted = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    #expect(restarted.effects[.a]?[2]?.x == 1)
    #expect(restarted.effects[.a]?[2]?.y == 0.85)
}

@Test @MainActor func verticalTouchPreservesHardwareXForFilterAndFX() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    var axes = TouchAxisSession()
    let began = SurfaceEvent(phase: .began, points: [.init(id: 1, x: 0.2, y: 0.3)], ending: [])
    let moved = SurfaceEvent(phase: .moved, points: [.init(id: 1, x: 0.2, y: 0.6)], ending: [])
    let beganChangesX = axes.updatesX(began)
    model.effectTouch(began, slot: 1, deck: .a, updateX: beganChangesX)
    model.setHardwareEffectX(0.9, deck: .a)
    let movedChangesX = axes.updatesX(moved)
    #expect(!movedChangesX)
    model.effectTouch(moved, slot: 1, deck: .a, updateX: movedChangesX)
    #expect(model.effects[.a]?[1]?.x == 0.9)
    #expect(model.effects[.a]?[1]?.y == 0.4)
    model.filterTouch(x: 0.2, y: 0.3, deck: .b)
    model.setMixer(.filterX, value: 0.8, deck: .b)
    model.filterTouch(x: 0.2, y: 0.6, deck: .b, updateX: movedChangesX)
    #expect(model.playbackSnapshot?.b.mixer.filterX == 0.8)
    #expect(model.playbackSnapshot?.b.mixer.filterY == 0.4)
}

@MainActor private func nativeZ1Fixture() throws -> (ReplicaModel, URL, Z1AccessoryProtocol.Startup) {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    var startup = Z1AccessoryProtocol.Startup()
    for id in UInt8(0xd0)...0xd2 {
        _ = try startup.consume(.init(reportID: id, payload: Array(repeating: 0xff, count: 32)))
    }
    model.applyZ1ConnectionState("Z1 native controls connected.", mapper: startup.controlMapper)
    return (model, root, startup)
}

@Test(arguments: [false, true], [false, true]) @MainActor
func iPadCrossfaderReleasesToTheSurvivorAndLeavesTheZ1SettingOnFinalLift(cancelled: Bool, newestFirst: Bool) async throws {
    let (model, root, startup) = try nativeZ1Fixture()
    let (control, controlRoot, _) = try nativeZ1Fixture()
    defer {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: controlRoot)
    }
    func hardware(_ raw: UInt16, buttons: UInt8 = 0) throws -> Z1InputReport {
        var controls = [UInt16](repeating: 2048, count: 14)
        controls[10] = 0
        controls[11] = 4095
        controls[12] = 4095
        controls[13] = raw
        let report = try startup.input(.init(reportID: 1, payload: controls.flatMap {
            [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)]
        } + [buttons]))
        return try #require(report)
    }
    for fixture in [model, control] {
        for deck in DeckID.primary {
            let stereo: [Float] = deck == .a ? [0.25, 0] : [0, -0.125]
            let pcm = try PCMAsset(interleavedStereo: Array(repeating: stereo, count: 8192).flatMap { $0 }, sampleRate: 48000)
            let generation = try fixture.playback.core.load(pcm, deck: deck, grid: nil)
            try fixture.playback.core.play(deck: deck, generation: generation)
        }
        fixture.receiveZ1(try hardware(2048))
        fixture.receiveZ1(try hardware(2048, buttons: 1))
        fixture.setMixer(.monitor, value: 1)
        _ = fixture.playback.core.renderBusesOffline(frames: 512)
    }
    let session = CrossfaderGestureSession()
    var older = SurfacePoint(id: 1, x: 0.5, y: 0.5)
    var newer = SurfacePoint(id: 2, x: 0.5, y: 0.75)
    func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = [], changed: Set<Int>? = nil) {
        session.handle(.init(phase: phase, points: points, ending: ending, changed: changed), height: 100, inset: 0) {
            model.setMixer(.crossfader, value: $0)
        }
    }
    func position(_ expected: Double) throws {
        #expect(abs(try #require(model.playback.core.snapshot()).crossfader - expected) < 0.000001)
        #expect(abs(model.controlDisplay.crossfader - expected) < 0.000001)
    }
    func lift(_ contact: SurfacePoint, points: [SurfacePoint]) {
        if cancelled {
            CrossfaderGestureSession.systemCancellation.deliver(ownsContact: true, cancel: {
                send(.cancelled, points, ending: Set(points.map(\.id)))
            }, release: { send(.ended, points, ending: [contact.id]) })
        } else {
            send(.ended, points, ending: [contact.id])
        }
    }
    send(.began, [older])
    send(.began, [older, newer])
    try position(0.7625)
    older.y = 0.4
    send(.moved, [older, newer], changed: [older.id])
    try position(0.7625)
    newer.y = 0.82
    send(.moved, [older, newer], changed: [newer.id])
    try position(0.8325)
    let ending = newestFirst ? newer : older
    var survivor = newestFirst ? older : newer
    var finalPoint = ending
    finalPoint.y = 0.96
    lift(ending, points: [finalPoint, survivor])
    try position(newestFirst ? 0.5 : 0.885)
    survivor.y = 0.62
    send(.moved, [survivor], changed: [survivor.id])
    try position(newestFirst ? 0.72 : 0.685)
    let finalHardware = try hardware(1100)
    for fixture in [model, control] { fixture.receiveZ1(finalHardware) }
    let expectedPosition = try #require(control.playback.core.snapshot()).crossfader
    survivor.y = 0.92
    lift(survivor, points: [survivor])
    try position(expectedPosition)
    let actual = model.playback.core.renderBusesOffline(frames: 128)
    let expected = control.playback.core.renderBusesOffline(frames: 128)
    #expect(actual.left == expected.left && actual.right == expected.right)
    #expect(actual.cueLeft == expected.cueLeft && actual.cueRight == expected.cueRight)
    #expect(expected.cueLeft.allSatisfy { $0 == 0 } && expected.cueRight.contains { $0 < 0 })
    await model.finishForShutdown()
    await control.finishForShutdown()
}

@Test(arguments: [false, true]) @MainActor
func iPadCrossfaderDragUsesTheLatestZ1TargetAndKeepsTheCentreDetent(queueFull: Bool) async throws {
    let (model, root, startup) = try nativeZ1Fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let session = CrossfaderGestureSession()
    func send(_ phase: SurfaceEvent.Phase, y: Double) {
        session.handle(
            .init(phase: phase, points: [.init(id: 1, x: 0.5, y: y / 100)], ending: phase == .ended ? [1] : []),
            height: 100, inset: 1, current: model.mixerFaderValue(.crossfader, deck: .a) ?? model.controlDisplay.crossfader
        ) { _ = model.submitMixer(.crossfader, value: $0, deck: .a) }
    }
    send(.began, y: 50)
    for y in [51.0, 52, 53] {
        send(.moved, y: y)
        #expect(core.snapshot()?.crossfader == 0.5)
    }
    send(.moved, y: 54)
    #expect(abs(try #require(core.snapshot()).crossfader - (0.5 + 4.0 / 98)) < 0.000001)

    var values = [UInt16](repeating: 2048, count: 14)
    values[13] = 3072
    let payload: [UInt8] = values.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] } + [0]
    let report = try startup.input(.init(reportID: 1, payload: payload))
    let calibrated = Double(Float(3072 - 32) / Float(4064 - 32))
    let beforeHardware = try #require(core.snapshot()).crossfader
    if queueFull {
        for _ in 0..<127 { try core.setMixer(.master, value: 1) }
        #expect(throws: TransportError.queueFull) { try core.setMixer(.master, value: 1) }
    }
    model.receiveZ1Reports([try #require(report)], refresh: {})
    if queueFull { #expect(core.snapshot()?.crossfader == beforeHardware) }
    send(.moved, y: 56)
    model.refreshPlayback()
    let expected = calibrated + 2.0 / 98
    #expect(abs(try #require(core.snapshot()).crossfader - expected) < 0.000001)
    #expect(abs(model.controlDisplay.crossfader - expected) < 0.000001)
    send(.ended, y: 75)
    #expect(abs(try #require(core.snapshot()).crossfader - expected) < 0.000001)
    await model.finishForShutdown()
}

private func nativeZ1FilterReport(_ startup: Z1AccessoryProtocol.Startup, deck: DeckID, x: UInt16, buttons: UInt8)
    throws -> Z1InputReport
{
    var controls = [UInt16](repeating: 2048, count: 14)
    controls[deck == .a ? 4 : 9] = x
    let bytes = controls.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] }
    let report = try startup.input(.init(reportID: 1, payload: bytes + [buttons]))
    return try #require(report)
}

@Test(arguments: [DeckID.a, .b]) @MainActor
func z1NativeFilterAndFXHandoffUsesCurrentKnobAndReleasesOldMode(deck: DeckID) async throws {
    let (model, root, startup) = try nativeZ1Fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let peer: DeckID = deck == .a ? .b : .a
    let on: UInt8 = deck == .a ? 4 : 8
    model.selectedEffectSlots[deck] = 2
    var effect = EffectControl.fresh
    effect.kind = 4
    effect.y = 0.625
    model.setEffect(effect, slot: 2, deck: deck)

    func send(_ mask: UInt8, x: UInt16 = 2048) throws {
        model.receiveZ1(try nativeZ1FilterReport(startup, deck: deck, x: x, buttons: mask))
    }
    try send(0)
    model.filterTouch(x: 0.875, y: 0.25, deck: peer)
    let other = try #require(model.playbackSnapshot?[peer].mixer)
    try send(on, x: 0)
    #expect(model.playbackSnapshot?[deck].mixer.filterEnabled == true)
    model.filterTouch(x: 0.75, y: 0.375, deck: deck)
    try send(0, x: 0)
    try send(on | 2, x: 0)
    #expect(model.playbackSnapshot?[deck].mixer.filterEnabled == false)
    #expect(model.playbackSnapshot?[deck].mixer.filterX == -1)
    #expect(model.playbackSnapshot?[deck].mixer.filterY == 0.625)
    #expect(model.effects[deck]?[2]?.x == 0)
    #expect(model.effects[deck]?[2]?.y == 0.625)

    try send(0, x: 4095)
    try send(on, x: 4095)
    #expect(model.effects[deck]?[2]?.enabled == true)
    #expect(model.effects[deck]?[2]?.x == 1)
    #expect(model.playbackSnapshot?[deck].mixer.filterEnabled == false)
    try send(0, x: 4095)
    try send(on | 2, x: 4095)
    #expect(model.effects[deck]?[2]?.enabled == false)
    #expect(model.playbackSnapshot?[deck].mixer.filterX == 1)
    #expect(model.playbackSnapshot?[deck].mixer.filterEnabled == false)

    try send(0, x: 4095)
    effect.enabled = true
    model.setEffect(effect, slot: 2, deck: deck)
    try send(on, x: 4095)
    #expect(model.effects[deck]?[2]?.enabled == false)
    #expect(model.playbackSnapshot?[deck].mixer.filterEnabled == true)
    #expect(model.playbackSnapshot?[peer].mixer == other)
    await model.finishForShutdown()
}

@Test @MainActor func z1NativeFilterRapidOnPressesUseThePendingState() async throws {
    let (model, root, startup) = try nativeZ1Fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let idle = try nativeZ1FilterReport(startup, deck: .a, x: 4095, buttons: 0)
    let press = try nativeZ1FilterReport(startup, deck: .a, x: 4095, buttons: 4)
    model.receiveZ1(idle)
    for _ in 0..<127 { try core.setMixer(.master, value: 0.5) }
    model.receiveZ1(press)
    model.receiveZ1(idle)
    model.receiveZ1(press)
    core.processControlsWhileIdle()
    model.playback.maintainControlState()
    #expect(core.snapshot()?.a.mixer.filterEnabled == false)
    #expect(core.snapshot()?.a.mixer.filterX == 1)
    await model.finishForShutdown()
}

@Test @MainActor func z1NativeCueMixKeepsBothHeadphoneFeedsAtCentreAndLeavesMasterSteady() async throws {
    let (model, root, startup) = try nativeZ1Fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    model.setMixer(.master, value: 1)
    model.setMixer(.monitor, value: 1)
    for deck in DeckID.primary {
        let signal: [Float] = deck == .a ? [0.25, 0] : [0, 0.125]
        let asset = try PCMAsset(
            interleavedStereo: Array(repeating: signal, count: 12_000).flatMap { $0 }, sampleRate: 48_000)
        let generation = try core.load(asset, deck: deck, grid: nil, synced: false)
        try core.play(deck: deck, generation: generation)
    }
    var controls = [UInt16](repeating: 2048, count: 14)
    controls[11] = 4095
    controls[12] = 4095
    controls[13] = 0
    func send(cueMix: UInt16, buttons: UInt8 = 0) throws {
        controls[10] = cueMix
        let bytes = controls.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] }
        let report = try startup.input(.init(reportID: 1, payload: bytes + [buttons]))
        model.receiveZ1(try #require(report))
    }
    try send(cueMix: 0)
    try send(cueMix: 0, buttons: 1)
    _ = core.renderBusesOffline(frames: 512)
    let isolated = core.renderBusesOffline(frames: 64)
    let masterLeft = try #require(isolated.left.first)
    let cueRight = try #require(isolated.cueRight.first)
    #expect(masterLeft > 0 && cueRight > 0)
    #expect(isolated.right.allSatisfy { $0 == 0 } && isolated.cueLeft.allSatisfy { $0 == 0 })
    for (raw, blend) in [(UInt16(0), 0.0), (1024, 0.25), (2048, 0.5), (3072, 0.75), (4095, 1.0)] {
        try send(cueMix: raw)
        _ = core.renderBusesOffline(frames: 64)
        let settled = core.renderBusesOffline(frames: 64)
        #expect(core.snapshot()?.cueBlend == blend)
        #expect(settled.left == isolated.left && settled.right == isolated.right)
        #expect(settled.cueLeft.allSatisfy { abs($0 - Float(min(1, 2 * blend)) * masterLeft) < 1e-6 })
        #expect(settled.cueRight.allSatisfy { abs($0 - Float(min(1, 2 * (1 - blend))) * cueRight) < 1e-6 })
    }
    await model.finishForShutdown()
}

@Test @MainActor func z1NativeTrimUsesLinearGainAndCanMuteBothFeeds() async throws {
    let (model, root, startup) = try nativeZ1Fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    model.setMixer(.master, value: 1)
    model.setMixer(.monitor, value: 1)
    for deck in DeckID.primary {
        let signal: [Float] = deck == .a ? [0.125, 0] : [0, 0.125]
        let asset = try PCMAsset(
            interleavedStereo: Array(repeating: signal, count: 12_000).flatMap { $0 }, sampleRate: 48_000)
        let generation = try core.load(asset, deck: deck, grid: nil, synced: false)
        try core.play(deck: deck, generation: generation)
    }
    var controls = [UInt16](repeating: 2048, count: 14)
    controls[10] = 0
    controls[11] = 4095
    controls[12] = 4095
    func send(_ a: UInt16, _ b: UInt16, buttons: UInt8 = 0) throws {
        controls[0] = a
        controls[5] = b
        let bytes = controls.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] }
        let input = try startup.input(.init(reportID: 1, payload: bytes + [buttons]))
        model.receiveZ1(try #require(input))
    }
    try send(2048, 2048)
    try send(2048, 2048, buttons: 0x11)
    _ = core.renderBusesOffline(frames: 512)
    let unity = core.renderBusesOffline(frames: 64)
    #expect(unity.left.allSatisfy { $0 > 0 } && unity.right.allSatisfy { $0 > 0 })
    #expect(unity.cueLeft.allSatisfy { $0 > 0 } && unity.cueRight.allSatisfy { $0 > 0 })
    let positions: [UInt16] = [0, 1040, 2048, 3056, 4095]
    for (index, raw) in positions.enumerated() {
        try send(raw, positions[4 - index])
        _ = core.renderBusesOffline(frames: 64)
        let settled = core.renderBusesOffline(frames: 64)
        let gainA = Float(index) / 2
        let gainB = 2 - gainA
        #expect(core.snapshot()?.a.mixer.gain == Double(gainA) && core.snapshot()?.b.mixer.gain == Double(gainB))
        #expect(settled.left == unity.left.map { $0 * gainA })
        #expect(settled.right == unity.right.map { $0 * gainB })
        let tolerance = Float.ulpOfOne / 2
        #expect(zip(settled.cueLeft, unity.cueLeft).allSatisfy { abs($0 - $1 * gainA) <= tolerance })
        #expect(zip(settled.cueRight, unity.cueRight).allSatisfy { abs($0 - $1 * gainB) <= tolerance })
        if gainA == 0 { #expect(settled.cueLeft.allSatisfy { $0 == 0 }) }
        if gainB == 0 { #expect(settled.cueRight.allSatisfy { $0 == 0 }) }
    }
    await model.finishForShutdown()
}

@Test(arguments: [DeckID.a, .b], [false, true]) @MainActor
func z1NativeCueTogglesWaitingAudioState(deck: DeckID, screenFirst: Bool) async throws {
    let (model, root, startup) = try nativeZ1Fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let peer: DeckID = deck == .a ? .b : .a
    for target in DeckID.primary {
        let signal: [Float] = target == .a ? [0.125, 0] : [0, 0.125]
        let asset = try PCMAsset(
            interleavedStereo: Array(repeating: signal, count: 12_000).flatMap { $0 }, sampleRate: 48_000)
        let generation = try core.load(asset, deck: target, grid: nil, synced: false)
        try core.play(deck: target, generation: generation)
    }
    let buttons: UInt8 = deck == .a ? 0x10 : 1
    let released = try nativeZ1FilterReport(startup, deck: deck, x: 2048, buttons: 0)
    let pressed = try nativeZ1FilterReport(startup, deck: deck, x: 2048, buttons: buttons)
    model.receiveZ1(released)
    model.setMixer(.cueBlend, value: 0)
    model.setMixer(.cue, value: 1, deck: peer)
    _ = core.renderBusesOffline(frames: 512)
    let reference = core.renderBusesOffline(frames: 64)
    _ = core.acknowledgements()
    for _ in 0..<4 {
        for _ in 0..<127 { try core.setMixer(.cueBlend, value: 0) }
        core.processControlsWhileIdle()
    }
    for _ in 0..<2 { try core.setMixer(.cueBlend, value: 0) }
    core.processControlsWhileIdle()

    if screenFirst {
        model.setMixer(.cue, value: 1, deck: deck)
    } else {
        model.receiveZ1(pressed)
        model.receiveZ1(pressed)
        model.receiveZ1(released)
    }
    #expect(model.playbackSnapshot?[deck].mixer.cue == false)
    model.receiveZ1(pressed)
    model.receiveZ1(released)
    model.playback.maintainControlState()
    let rendered = core.renderBusesOffline(frames: 64)
    #expect(core.snapshot()?[deck].mixer.cue == false)
    #expect(core.snapshot()?[peer].mixer.cue == true)
    #expect(rendered.left == reference.left && rendered.right == reference.right)
    #expect(rendered.cueLeft == reference.cueLeft && rendered.cueRight == reference.cueRight)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [
    [nil, nil] as [Bool?], [nil, nil, nil], [true, nil], [false, nil],
    [nil, false], [nil, true, nil, nil],
]) @MainActor
func headphoneCueComposesPendingSelectionsAndToggles(initial: Bool, sequence: [Bool?]) throws {
    let playback = try PlaybackController(offline: true)
    defer { playback.stopAudio() }
    let core = playback.core
    try playback.setMixer(.cue, value: initial ? 1 : 0, deck: .a)
    for _ in 0..<127 { try core.setMixer(.cueBlend, value: 0) }
    var expected = initial
    for selection in sequence {
        if let selection {
            try playback.setMixer(.cue, value: selection ? 1 : 0, deck: .a)
        } else {
            try playback.toggleHeadphoneCue(deck: .a)
        }
        expected = selection ?? !expected
    }
    try playback.toggleHeadphoneCue(deck: .b)
    #expect(core.snapshot()?.a.mixer.cue == initial)
    core.processControlsWhileIdle()
    playback.maintainControlState()
    #expect(core.snapshot()?.a.mixer.cue == expected)
    #expect(core.snapshot()?.b.mixer.cue == true)
}

@Test(arguments: [Z1AccessoryProtocol.Framing.legacy, .lengthPrefixed]) @MainActor
func z1AccessoryReadPublishesOnceAndPreservesTheMixerSequence(framing: Z1AccessoryProtocol.Framing) async throws {
    let (batch, batchRoot, startup) = try nativeZ1Fixture()
    let (serial, serialRoot, _) = try nativeZ1Fixture()
    defer {
        try? FileManager.default.removeItem(at: batchRoot)
        try? FileManager.default.removeItem(at: serialRoot)
    }
    for model in [batch, serial] {
        let core = model.playback.core
        for deck in DeckID.primary {
            let signal: [Float] = deck == .a ? [0.2, 0] : [0, 0.1]
            let asset = try PCMAsset(
                interleavedStereo: Array(repeating: signal, count: 8192).flatMap { $0 }, sampleRate: 48_000)
            let generation = try core.load(asset, deck: deck, grid: nil, synced: false)
            try core.play(deck: deck, generation: generation)
        }
    }
    func report(_ step: Int, buttons: UInt8 = 0) throws -> Z1InputReport {
        var controls = [UInt16](repeating: 2048, count: 14)
        controls[3] = UInt16(3600 - step * 95)
        controls[10] = 0
        controls[11] = UInt16(500 + step * 100)
        controls[12] = 4095
        controls[13] = UInt16(200 + step * 138)
        let bytes = controls.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] }
        let decoded = try startup.input(.init(reportID: 1, payload: bytes + [buttons]))
        return try #require(decoded)
    }
    let first = try report(0)
    for model in [batch, serial] {
        model.receiveZ1(first)
        model.setMixer(.mid, value: 1.75, deck: .a)
        _ = model.playback.core.renderBusesOffline(frames: 512)
    }
    let reports = try (1...28).map { step in
        try report(step, buttons: step == 5 || step == 21 ? 0x10 : step == 10 ? 1 : 0)
    }
    let header: [UInt8] = framing == .legacy ? [0x33, 0xc3, 1] : [0x33, 0xc3, 0, 30, 0, 1]
    let read = reports.flatMap { report in
        header + report.controls.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] } + [report.buttons]
    }
    var decoder = Z1AccessoryProtocol.Decoder(framing: framing)
    let decoded = try decoder.append(read).compactMap { try startup.input($0) }
    #expect(decoded == reports)
    var refreshes = 0
    batch.receiveZ1Reports(decoded) {
        refreshes += 1
        batch.refreshPlayback()
    }
    for report in reports { serial.receiveZ1(report) }
    #expect(refreshes == 1)
    #expect(batch.playbackSnapshot?.a.mixer.mid == 1.75)
    #expect(batch.playbackSnapshot?.a.mixer.cue == false && batch.playbackSnapshot?.b.mixer.cue == true)
    let a = batch.playback.core.renderBusesOffline(frames: 128)
    let b = serial.playback.core.renderBusesOffline(frames: 128)
    #expect(a.left == b.left && a.right == b.right && a.cueLeft == b.cueLeft && a.cueRight == b.cueRight)
    #expect(a.cueLeft.allSatisfy { $0 == 0 } && a.cueRight.contains { $0 > 0 })
    await batch.finishForShutdown()
    await serial.finishForShutdown()
}

@Test(arguments: [DeckID.a, .b]) @MainActor
func z1NativeEQSubmitsOneDeckUpdateAndPreservesTheTouchedBand(deck: DeckID) async throws {
    let (model, root, startup) = try nativeZ1Fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0, count: 4096), sampleRate: 48_000)
    let generation = try core.load(asset, deck: deck, grid: nil, synced: false)
    var controls = [UInt16](repeating: 2048, count: 14)
    func send() throws {
        let bytes = controls.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] }
        let input = try startup.input(.init(reportID: 1, payload: bytes + [0]))
        model.receiveZ1(try #require(input))
    }
    try send()
    model.setMixer(.mid, value: 1.75, deck: deck)
    let peer: DeckID = deck == .a ? .b : .a
    let other = try #require(core.snapshot()?[peer].mixer)
    let before = try core.setKeylock(false, deck: deck, generation: generation)
    core.processControlsWhileIdle()
    _ = core.acknowledgements()
    for _ in 0..<126 { try core.setMixer(.master, value: 1) }
    let low = deck == .a ? 3 : 8
    controls[low] = 0
    controls[low - 2] = 4095
    try send()
    let after = try core.setKeylock(false, deck: deck, generation: generation)
    #expect(after - before == 128)
    let mixer = try #require(core.snapshot()?[deck].mixer)
    #expect(mixer.low == 0 && mixer.mid == 1.75 && mixer.high == 2)
    #expect(core.snapshot()?[peer].mixer == other)
    await model.finishForShutdown()
}

@Test(arguments: [false, true], [false, true]) @MainActor
func eqReleaseReturnsToTheSurvivingFingerAfterZ1MovesTheSameBand(queueFull: Bool, primaryLifts: Bool) async throws {
    let (model, root, startup) = try nativeZ1Fixture()
    defer { try? FileManager.default.removeItem(at: root) }
    let core = model.playback.core
    var controls = [UInt16](repeating: 2048, count: 14)
    func sendZ1() throws {
        let payload: [UInt8] = controls.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] } + [0]
        let report = try startup.input(.init(reportID: 1, payload: payload))
        model.receiveZ1Reports([try #require(report)], refresh: {})
    }
    try sendZ1()
    model.setMixer(.mid, value: 1, deck: .a)
    let peer = try #require(core.snapshot()?.b.mixer)
    let fader = TouchFader(
        value: 1, range: 0...2, reset: 1, axis: .vertical,
        readValue: { model.mixerFaderValue(.mid, deck: .a) ?? 1 }
    ) { _ = model.submitMixer(.mid, value: $0, deck: .a) }
    let session = FaderGestureSession()
    let contacts = [SurfacePoint(id: 1, x: 0.25, y: 0.5), SurfacePoint(id: 2, x: 0.75, y: 0.5)]
    func touch(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], ending: Set<Int> = []) {
        fader.handleTouch(.init(phase: phase, points: points, ending: ending), length: 100, using: session)
    }
    touch(.began, [contacts[0]])
    touch(.began, contacts)
    if queueFull {
        for _ in 0..<127 { try core.setMixer(.master, value: 1) }
        #expect(throws: TransportError.queueFull) { try core.setMixer(.master, value: 1) }
    }
    controls[2] = 4095
    controls[3] = 0
    try sendZ1()
    #expect(model.mixerFaderValue(.mid, deck: .a) == 2)
    touch(.ended, contacts, ending: [primaryLifts ? 1 : 2])
    #expect(model.mixerFaderValue(.mid, deck: .a) == 1)
    model.refreshPlayback()
    let mixer = try #require(core.snapshot())
    #expect(mixer.a.mixer.mid == 1 && mixer.a.mixer.low == 0)
    #expect(mixer.b.mixer == peer)

    controls[2] = 0
    try sendZ1()
    touch(.ended, [contacts[primaryLifts ? 1 : 0]], ending: [primaryLifts ? 2 : 1])
    model.refreshPlayback()
    #expect(core.snapshot()?.a.mixer.mid == 0)
    await model.finishForShutdown()
}

@Test @MainActor func z1FeedbackUsesThePlayingAudioLengthWithoutLibraryMetadata() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true, sampleRate: 8000))
    let core = model.playback.core
    let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 60 * 8000 * 2), sampleRate: 8000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 8000)
    let generation = try core.load(asset, deck: .a, grid: grid, sourceFrame: 50 * 8000, synced: false)
    try core.setMixer(.filterEnabled, value: 1, deck: .a)
    try core.setMixer(.filterX, value: 0.7, deck: .a)
    try core.play(deck: .a, generation: generation)
    core.processControlsWhileIdle()
    let playing = try #require(core.snapshot())
    #expect(model.track(.a) == nil)
    let report = model.z1Feedback(playing)
    #expect(report[17] == 127 && report[18] == 24)
    #expect(core.snapshot() == playing)
    #expect(playing.a.mixer.filterEnabled && playing.a.mixer.filterX == 0.7)
    try core.play(deck: .a, generation: generation)
    core.processControlsWhileIdle()
    let paused = model.z1Feedback(try #require(core.snapshot()))
    #expect(paused[17] == 0 && paused[18] == 127)
    await model.finishForShutdown()
}
