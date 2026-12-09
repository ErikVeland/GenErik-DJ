import TDJCore
import Testing

@testable import TDJInterface

private let originalZ1 = AudioOutputDevice(name: "Traktor Kontrol Z1", wired: true)
private let speaker = AudioOutputDevice(name: "iPad Speaker", wired: false)

@Test(arguments: [false, true], ["same", "replacement", "speaker", "missing", "denied", "disconnected"])
@MainActor func originalZ1InterruptionCanResolveAnEmptyRouteSnapshot(routeNotification: Bool, ending: String) throws {
    let z1 = AudioOutputDevice(name: originalZ1.name, wired: true, uid: "z1-first")
    let controller = try PlaybackController(offline: true)
    defer { controller.stopAudio() }
    controller.updateOutputDevice([z1])
    let reference = try SampleTransport(sampleRate: controller.core.sampleRate)
    let a = try PCMAsset(interleavedStereo: (0..<(2048 * 2)).map {
        $0.isMultiple(of: 2) ? Float($0 / 2) / 4096 : 0
    }, sampleRate: controller.core.sampleRate)
    let b = try PCMAsset(interleavedStereo: (0..<(2048 * 2)).map {
        $0.isMultiple(of: 2) ? 0 : -Float($0 / 2) / 4096
    }, sampleRate: controller.core.sampleRate)
    for core in [controller.core, reference] {
        let aID = try core.load(a, deck: .a, grid: nil)
        let bID = try core.load(b, deck: .b, grid: nil)
        try core.setMixer(.crossfader, value: 0)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .b)
        try core.play(deck: .a, generation: aID)
        try core.play(deck: .b, generation: bID)
        _ = core.renderBusesOffline(frames: 512)
    }
    let before = try #require(controller.core.snapshot())
    var routes: [AudioOutputRoute] = []
    controller.handleOutputEvent(.interruptionBegan, outputs: [z1]) { routes.append(controller.outputRoute) }
    let event: PlaybackController.OutputEvent = routeNotification ? .routeChanged(disconnected: false) : .configurationChanged
    controller.handleOutputEvent(event, outputs: []) { routes.append(controller.outputRoute) }
    if ending == "disconnected" {
        controller.handleOutputEvent(.routeChanged(disconnected: true), outputs: []) { routes.append(controller.outputRoute) }
    }
    #expect(routes.isEmpty)
    let restoredOutputs: [AudioOutputDevice]
    switch ending {
    case "replacement": restoredOutputs = [AudioOutputDevice(name: z1.name, wired: true, uid: "z1-other")]
    case "speaker": restoredOutputs = [speaker]
    case "missing": restoredOutputs = []
    default: restoredOutputs = [z1]
    }
    controller.handleOutputEvent(.interruptionEnded(shouldResume: ending != "denied"), outputs: restoredOutputs) {
        routes.append(controller.outputRoute)
    }
    let after = try #require(controller.core.snapshot())
    #expect(after.a.sourceFrame == before.a.sourceFrame && after.b.sourceFrame == before.b.sourceFrame)
    #expect(after.a.phase == .playing && after.b.phase == .playing && after.masterBeat == before.masterBeat)
    #expect(routes == (ending == "same" ? [.masterAndHeadphones] : []))
    if ending == "same" {
        let actual = controller.core.renderBusesOffline(frames: 128)
        let expected = reference.renderBusesOffline(frames: 128)
        #expect(actual.left == expected.left && actual.right == expected.right)
        #expect(actual.cueLeft == expected.cueLeft && actual.cueRight == expected.cueRight)
        #expect(actual.right.allSatisfy { $0 == 0 } && actual.cueLeft.allSatisfy { $0 == 0 })
        #expect(actual.left.contains { $0 > 0 } && actual.cueRight.contains { $0 < 0 })
    }
}

@Test(
    arguments: ["replacement-other-model", "replacement-same-model", "speaker-fallback", "disconnect-stale-port"],
    ["route", "interruption", "late-end"]
)
@MainActor func originalZ1ReplacementWaitsForPlayAndPreservesBothBuses(
    change: String, notification: String
) throws {
    let first = AudioOutputDevice(name: "Traktor Kontrol Z1", wired: true, uid: "z1-first")
    let disconnected = change == "disconnect-stale-port"
    let usesSpeaker = change == "speaker-fallback"
    let sameModel = change != "replacement-other-model"
    let next: AudioOutputDevice
    if disconnected {
        next = first
    } else if usesSpeaker {
        next = speaker
    } else {
        next = AudioOutputDevice(name: sameModel ? first.name : "Traktor Audio 2 MK2", wired: true, uid: "other-port")
    }
    let controller = try PlaybackController(offline: true)
    defer { controller.stopAudio() }
    let reference = try SampleTransport()
    let a = try PCMAsset(interleavedStereo: Array(repeating: [Float(0.25), 0], count: 12000).flatMap { $0 },
                         sampleRate: 48000)
    let b = try PCMAsset(interleavedStereo: Array(repeating: [Float(0), -0.125], count: 12000).flatMap { $0 },
                         sampleRate: 48000)
    for core in [controller.core, reference] {
        let aID = try core.load(a, deck: .a, grid: nil)
        let bID = try core.load(b, deck: .b, grid: nil)
        try core.setMixer(.crossfader, value: 0)
        try core.setMixer(.cueBlend, value: 0)
        try core.setMixer(.cue, value: 1, deck: .b)
        try core.play(deck: .a, generation: aID)
        try core.play(deck: .b, generation: bID)
        _ = core.renderBusesOffline(frames: 512)
    }
    controller.updateOutputDevice([first])
    let before = try #require(controller.core.snapshot())
    var restarts = 0
    if notification == "interruption" {
        controller.handleOutputEvent(.interruptionBegan, outputs: []) { restarts += 1 }
    } else if notification == "late-end" {
        controller.handleOutputEvent(.interruptionEnded(shouldResume: true), outputs: [first]) { restarts += 1 }
        #expect(!controller.outputRecoveryPending && restarts == 0)
    }
    if notification == "route" || disconnected {
        controller.handleOutputEvent(.routeChanged(disconnected: disconnected), outputs: [next]) { restarts += 1 }
    }
    if notification != "route" {
        controller.handleOutputEvent(.interruptionEnded(shouldResume: true), outputs: [next]) { restarts += 1 }
    }
    #expect(controller.outputRecoveryPending && restarts == 0)
    if disconnected || notification == "late-end" {
        controller.handleOutputEvent(.configurationChanged, outputs: [next]) { restarts += 1 }
    }
    #expect(restarts == 0)
    #expect(controller.automaticOutputDevice == (usesSpeaker ? nil : (sameModel ? "Z1" : "Audio 2 Mk2")))
    #expect(controller.outputRoute == (usesSpeaker ? .stereoMaster : .masterAndHeadphones))
    #expect(controller.core.snapshot()?.a.sourceFrame == before.a.sourceFrame)
    #expect(controller.core.snapshot()?.b.sourceFrame == before.b.sourceFrame)
    #expect(controller.core.snapshot()?.masterBeat == before.masterBeat)
    #expect(controller.core.snapshot()?.a.phase == .playing && controller.core.snapshot()?.b.phase == .playing)

    // Exercise the transport that Play will reopen after the route changes.
    let actual = controller.core.renderBusesOffline(frames: 128)
    let expected = reference.renderBusesOffline(frames: 128)
    #expect(actual.left == expected.left && actual.right == expected.right)
    #expect(actual.cueLeft == expected.cueLeft && actual.cueRight == expected.cueRight)
    #expect(actual.right.allSatisfy { $0 == 0 } && actual.cueLeft.allSatisfy { $0 == 0 })
    #expect(actual.left.contains { $0 > 0 } && actual.cueRight.contains { $0 < 0 })
}

@Test @MainActor func originalZ1PreparedOutputRejectsAChangedPort() throws {
    let controller = try PlaybackController(offline: true)
    let first = AudioOutputDevice(name: "Traktor Kontrol Z1", wired: true, uid: "z1-first")
    let replacement = AudioOutputDevice(name: first.name, wired: true, uid: "z1-other")
    controller.updateOutputDevice([first])
    try controller.validatePreparedOriginalZ1Output(expected: first.uid, outputs: [first])
    #expect(throws: TransportError.cache("Press Play to restore audio output.")) {
        try controller.validatePreparedOriginalZ1Output(expected: first.uid, outputs: [replacement])
    }
    #expect(controller.outputRecoveryPending && controller.automaticOutputDevice == "Z1")
    #expect(throws: TransportError.self) {
        try controller.validatePreparedOriginalZ1Output(expected: nil, outputs: [replacement])
    }
}

@Test @MainActor func z1AudioRoutingNeedsNoUserSelection() throws {
    let controller = try PlaybackController(offline: true)
    controller.updateOutputDevice([originalZ1])
    #expect(controller.automaticOutputDevice == "Z1")
    #expect(controller.outputRoute == .masterAndHeadphones)
    try controller.setOutputRoute(.stereoMaster)
    #expect(controller.outputRoute == .masterAndHeadphones)
    controller.updateOutputDevice([speaker])
    #expect(controller.automaticOutputDevice == nil)
    #expect(controller.outputRoute == .stereoMaster)
    controller.updateOutputDevice([originalZ1])
    #expect(controller.automaticOutputDevice == "Z1")
    #expect(controller.outputRoute == .masterAndHeadphones)
}

@Test @MainActor func z1AudioRoutingDoesNotClaimOtherOutputs() throws {
    let controller = try PlaybackController(offline: true)
    for outputs in [
        [speaker], [],
        [
            AudioOutputDevice(name: "Traktor Kontrol S2", wired: true),
            AudioOutputDevice(name: "Traktor Kontrol S4 MK3", wired: true),
        ],
        [AudioOutputDevice(name: "Traktor Kontrol Z1", wired: false)],
        [originalZ1, speaker],
    ] {
        controller.updateOutputDevice(outputs)
        #expect(controller.automaticOutputDevice == nil)
        #expect(controller.outputRoute == .stereoMaster)
    }
    controller.updateOutputDevice([AudioOutputDevice(name: "TRAKTOR KONTROL Z1", wired: true)])
    #expect(controller.automaticOutputDevice == "Z1")
    try controller.setOutputRoute(.stereoMaster)
    #expect(controller.outputRoute == .masterAndHeadphones)
}

@Test @MainActor func z1AudioRoutingPreservesManualChoiceForOtherDevices() throws {
    let controller = try PlaybackController(offline: true)
    try controller.setOutputRoute(.masterAndHeadphones)
    controller.updateOutputDevice([originalZ1])
    controller.updateOutputDevice([AudioOutputDevice(name: "Other interface", wired: true)])
    #expect(controller.automaticOutputDevice == nil)
    #expect(controller.outputRoute == .masterAndHeadphones)
}

@Test(arguments: [
    "Traktor Kontrol Z1", "Numark Scratch", "Hercules DJControl Inpulse 200", "Hercules DJ Control Instinct",
    "Behringer BCD3000", "Hercules DJ Control AIR", "Behringer CMD STUDIO 4a", "Stanton DJC.4", "Hercules P32 DJ",
    "Korg KAOSS DJ", "Reloop Digital Jockey 2 Interface Edition", "Numark Mixtrack Quad", "MixVibes U-Mix Control Pro",
    "Reloop Mixtour", "Reloop Beatpad 2", "Behringer CMD STUDIO 2a", "Traktor Audio 2 MK2",
])
@MainActor func documentedControllerAudioRoutingRecoveryPreservesTransportWithoutSpeakerLeak(deviceName: String) throws
{
    let device = AudioOutputDevice(name: deviceName, wired: true)
    let expectedName = ["Traktor Kontrol Z1": "Z1", "Traktor Audio 2 MK2": "Audio 2 Mk2"][deviceName] ?? deviceName
    let controller = try PlaybackController(offline: true)
    let core = controller.core
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.25, count: 192000), sampleRate: 48000)
    let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 48000)
    let generation = try core.load(asset, deck: .a, grid: grid, synced: true)
    try core.play(deck: .a, generation: generation)
    _ = core.renderOffline(frames: 1024)
    let before = try #require(core.snapshot())
    var routes: [AudioOutputRoute] = []
    controller.handleOutputEvent(.routeChanged(disconnected: false), outputs: [device]) {
        routes.append(controller.outputRoute)
    }
    #expect(routes == [.masterAndHeadphones])
    controller.handleOutputEvent(.interruptionBegan, outputs: []) { routes.append(controller.outputRoute) }
    #expect(controller.automaticOutputDevice == expectedName)
    controller.handleOutputEvent(.interruptionEnded(shouldResume: true), outputs: [device]) {
        routes.append(controller.outputRoute)
    }
    #expect(routes == [.masterAndHeadphones, .masterAndHeadphones])
    // A configuration event can arrive before the disconnect notification.
    controller.handleOutputEvent(.configurationChanged, outputs: [speaker]) { routes.append(controller.outputRoute) }
    controller.handleOutputEvent(.routeChanged(disconnected: true), outputs: [speaker]) {
        routes.append(controller.outputRoute)
    }
    #expect(controller.automaticOutputDevice == nil)
    #expect(controller.outputRoute == .stereoMaster)
    #expect(routes.count == 2)
    controller.handleOutputEvent(.routeChanged(disconnected: false), outputs: [device]) {
        routes.append(controller.outputRoute)
    }
    #expect(controller.automaticOutputDevice == expectedName)
    #expect(controller.outputRoute == .masterAndHeadphones)
    #expect(routes.count == 2)
    let after = try #require(core.snapshot())
    #expect(after.a.sourceFrame == before.a.sourceFrame)
    #expect(after.a.phase == .playing)
    #expect(after.a.synced)
    #expect(after.masterBeat == before.masterBeat)
    controller.stopAudio()
}

@Test(arguments: [
    "Traktor Kontrol Z1", "Numark Scratch", "Hercules DJControl Inpulse 200", "Hercules DJ Control Instinct",
    "Behringer BCD3000", "Hercules DJ Control AIR", "Behringer CMD STUDIO 4a", "Stanton DJC.4", "Hercules P32 DJ",
    "Korg KAOSS DJ", "Reloop Digital Jockey 2 Interface Edition", "Numark Mixtrack Quad", "MixVibes U-Mix Control Pro",
    "Reloop Mixtour", "Reloop Beatpad 2", "Behringer CMD STUDIO 2a", "Traktor Audio 2 MK2",
])
@MainActor func documentedControllerAudioRoutingRepeatedDetectionDoesNotAlterSamples(deviceName: String) throws {
    let device = AudioOutputDevice(name: deviceName, wired: true)
    let controller = try PlaybackController(offline: true)
    controller.updateOutputDevice([device])
    let reference = try SampleTransport(sampleRate: 48000)
    let asset = try PCMAsset(interleavedStereo: Array(repeating: 0.25, count: 192000), sampleRate: 48000)
    for core in [controller.core, reference] {
        let generation = try core.load(asset, deck: .a, grid: nil)
        try core.setMixer(.cue, value: 1, deck: .a)
        try core.play(deck: .a, generation: generation)
        _ = core.renderBusesOffline(frames: 1024)
    }
    for _ in 0..<50 {
        controller.updateOutputDevice([device])
        try controller.setOutputRoute(.stereoMaster)
    }
    let actual = controller.core.renderBusesOffline(frames: 512)
    let expected = reference.renderBusesOffline(frames: 512)
    #expect(actual.left == expected.left)
    #expect(actual.right == expected.right)
    #expect(actual.cueLeft == expected.cueLeft)
    #expect(actual.cueRight == expected.cueRight)
    #expect(actual.cueLeft.contains { $0 != 0 })
    controller.stopAudio()
}

@Test(arguments: ["Z1 Mk2", "S2 Mk2", "S2 Mk3", "S3", "S4 Mk2"])
@MainActor func documentedNIControllerUsesAutomaticSplitOutput(model: String) throws {
    let controller = try PlaybackController(offline: true)
    let port = AudioOutputDevice(name: "Traktor Kontrol \(model)", wired: true)
    controller.handleOutputEvent(.routeChanged(disconnected: false), outputs: [port]) {
        Issue.record("An idle route change must not start playback.")
    }
    #expect(controller.automaticOutputDevice == model)
    #expect(controller.outputRoute == .masterAndHeadphones)
    try controller.setOutputRoute(.stereoMaster)
    #expect(controller.outputRoute == .masterAndHeadphones)
    controller.handleOutputEvent(.routeChanged(disconnected: true), outputs: [speaker]) {
        Issue.record("An idle disconnect must not start playback.")
    }
    #expect(controller.automaticOutputDevice == nil)
    #expect(controller.outputRoute == .stereoMaster)
}
