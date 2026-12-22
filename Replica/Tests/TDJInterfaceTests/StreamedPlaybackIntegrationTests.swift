import AudioToolbox
import AVFAudio
import CTDJAudioSource
import Foundation
import CTDJTransport
import Testing

@testable import TDJCore
@testable import TDJInterface

private final class LiveSyncReadGate: @unchecked Sendable {
    private let decoder: DecodedAudioSource
    private let pauseFrom: UInt64
    private let condition = NSCondition()
    private var paused = false
    private var waiting = false

    init(decoder: DecodedAudioSource, pauseFrom: UInt64 = 3 * 44_100) {
        self.decoder = decoder
        self.pauseFrom = pauseFrom
    }

    func makeAsset(frames: UInt64, rate: Double, outputRate: Double) throws -> PCMAsset {
        var config = tdj_stream_config(output_rate: outputRate, forward_seconds: 2, backward_seconds: 1,
                                       max_output_frames: 4096, reserved: 0)
        var error: Int32 = 0
        let owner = Unmanaged.passRetained(self)
        guard let pointer = tdj_asset_open_decoder(
            frames, rate, &config,
            { context, first, count, stereo in
                guard let context, let stereo else { return TDJ_STREAM_INVALID.rawValue }
                return Unmanaged<LiveSyncReadGate>.fromOpaque(context).takeUnretainedValue().read(first, count: count, into: stereo)
            }, { context in
                if let context { Unmanaged<LiveSyncReadGate>.fromOpaque(context).release() }
            }, owner.toOpaque(), &error)
        else {
            owner.release()
            throw TransportError.allocation
        }
        return PCMAsset(streamPointer: pointer, frames: frames, sampleRate: rate, savedLoopPCMInput: .referenceRateOnly) {
            _, _, _ in throw TransportError.invalid
        }
    }

    var hasWaitingRead: Bool {
        condition.lock()
        defer { condition.unlock() }
        return waiting
    }

    func setPaused(_ paused: Bool) {
        condition.lock()
        self.paused = paused
        condition.broadcast()
        condition.unlock()
    }

    func read(_ first: UInt64, count: UInt32, into stereo: UnsafeMutablePointer<Float>) -> Int32 {
        condition.lock()
        if paused && first >= pauseFrom {
            waiting = true
            let deadline = Date().addingTimeInterval(5)
            while paused && condition.wait(until: deadline) {}
            waiting = false
        }
        let expired = paused && first >= pauseFrom
        condition.unlock()
        guard !expired else { return TDJ_STREAM_IO_ERROR.rawValue }
        do {
            try decoder.read(first: Int64(first), count: Int(count), into: stereo, validateSamples: false)
            return TDJ_STREAM_READY.rawValue
        } catch { return TDJ_STREAM_IO_ERROR.rawValue }
    }
}

@Suite(.serialized) struct StreamedPlaybackIntegrationTests {
    @Test(.timeLimit(.minutes(1)), arguments: [0, 16]) @MainActor
    func openingReadAheadCancelsWhileAReadIsHeld(completedBlocks: Int) async throws {
        let (streamed, reference, root, track, store) = try await fixture()
        let url = store.mediaDirectory.appendingPathComponent(track.mediaFilename)
        let blockFrames = Int64(TDJ_STREAM_BLOCK_FRAMES)
        let pauseFrom = UInt64(Int64(completedBlocks) * blockFrames)
        let openingFrames = Int64(completedBlocks + 2) * blockFrames
        let gate = try LiveSyncReadGate(decoder: .file(url: url), pauseFrom: pauseFrom)
        defer {
            gate.setPaused(false)
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let rate = track.analysis.sampleRate
        let asset = try gate.makeAsset(frames: UInt64(track.analysis.frameCount), rate: rate, outputRate: rate)
        gate.setPaused(true)
        var firstBecameReady = false
        let first = Task {
            let ready = try await asset.prepareLoadSource(.init(position: 0), generation: 1, decodedFrames: openingFrames)
            defer { asset.releaseSourcePreparation(ready.ticket) }
            firstBecameReady = true
        }
        defer { first.cancel() }
        let deadline = ContinuousClock.now + .seconds(2)
        while !gate.hasWaitingRead && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        try #require(gate.hasWaitingRead)
        #expect(!firstBecameReady)
        first.cancel()
        await #expect(throws: CancellationError.self) { try await first.value }
        #expect(gate.hasWaitingRead)

        let released = NativeLoadStage("testReadReleased")
        gate.setPaused(false)
        let ready = try await asset.prepareLoadSource(
            .init(position: 0), generation: 2, decodedFrames: openingFrames, traceReady: true)
        defer { asset.releaseSourcePreparation(ready.ticket) }
        let workerReady = try #require(ready.workerReady)
        #expect(!workerReady.mainThread && workerReady.thread != released.thread)
        #expect(workerReady.uptimeSeconds >= released.uptimeSeconds)
        #expect(tdj_asset_prepare_status(asset.pointer, ready.ticket) == TDJ_STREAM_READY.rawValue)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func traktorProSettingsReviewSavesAMemoryLoopForExactRecall() async throws {
        let (streamed, reference, root, track, store) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        var library = LibrarySnapshot()
        library.tracks = [track]
        try store.save(library)
        let model = try ReplicaModel(root: root, playback: streamed)
        model.loaded[.a] = track.id
        let preservedCue = PerformanceCue(frame: 1_000, kind: .cue)
        model.performance.cues[track.id] = [1: preservedCue]
        let collection = root.appendingPathComponent("collection.nml")
        let nml = """
            <NML VERSION="20"><HEAD PROGRAM="Traktor Pro 4"/>
              <COLLECTION ENTRIES="1"><ENTRY TITLE="Library track" AUDIO_ID="existing">
                <LOCATION VOLUME="Fixture" DIR="/:Music/:" FILE="\(track.mediaFilename)"/>
                <CUE_V2 TYPE="5" HOTCUE="-1" DISPL_ORDER="0" START="12502.5" LEN="1500" NAME="Initial"/>
              </ENTRY></COLLECTION>
            </NML>
            """
        try Data(nml.utf8).write(to: collection)
        let access = CoordinatedExternalLibraryFileAccess(securityScope: .init(start: { _ in true }, stop: { _ in }))
        let settings = TraktorProLinkSettings(model: model, access: access)
        let selection = try await settings.inspect(collection)
        let record = try #require(selection.records.first)
        let media = store.mediaDirectory.appendingPathComponent(track.mediaFilename)
        let linkReview = try await settings.prepare(selection, mediaByNativeID: [record.id: media])
        try await settings.save(linkReview)
        let links = try await settings.savedLinks()
        let link = try #require(links.first)

        let initial = try await settings.reviewCues(libraryID: link.id, coverage: .init(memoryMarks: true))
        let initialConflict = try #require(initial.conflicts.first)
        #expect(initialConflict.field == .memoryMarks)
        #expect(model.memoryMarksForRecall(deck: .a) == nil)

        let revised = Data(nml.replacingOccurrences(of: "Initial", with: "Saved loop").utf8)
        try revised.write(to: collection)
        await #expect(throws: ExternalLibraryCueReviewError.staleReview) {
            try await settings.useTraktorValue(for: initialConflict.id, in: initial)
        }
        #expect(model.memoryMarksForRecall(deck: .a) == nil)
        let current = try await settings.reviewCues(libraryID: link.id, coverage: .init(memoryMarks: true))
        let choice = try #require(current.conflicts.first)
        try await settings.useTraktorValue(for: choice.id, in: current)
        let saved = try PerformancePreparation.load(from: root.appendingPathComponent("performance.json"))
        let expected = PerformanceCue(frame: 551_360.25, loopEnd: 617_510.25, kind: .loop, sectionName: "Saved loop")
        #expect(saved.memoryMarksByTrack?[track.id] == [expected])
        #expect(saved.cues[track.id] == [1: preservedCue])
        let replay = try await settings.reviewCues(libraryID: link.id, coverage: .init(memoryMarks: true))
        #expect(replay.conflicts.isEmpty && replay.localChanges.isEmpty && replay.externalChanges.isEmpty)
        #expect(try Data(contentsOf: collection) == revised)

        model.refreshPlayback()
        let marks = try #require(model.memoryMarksForRecall(deck: .a))
        let sync = try #require(streamed.core.snapshot()).a.synced
        #expect(marks.marks == [expected])
        #expect(model.recallMemoryMark(marks, index: 0, deck: .a))
        let parked = try #require(streamed.core.snapshot()).a
        #expect(parked.phase == .paused && parked.synced == sync && parked.loopEnabled)
        #expect(parked.sourceFrame == expected.frame && parked.loopStart == expected.frame)
        #expect(parked.loopEnd == expected.loopEnd)

        try streamed.play(.a)
        await streamed.flushSourcePreparations()
        let audio = streamed.core.renderOffline(frames: 512)
        let playing = try #require(streamed.core.snapshot()).a
        #expect(playing.phase == .playing && playing.loopEnabled && playing.synced == sync)
        #expect(playing.loopStart == expected.frame && playing.loopEnd == expected.loopEnd)
        #expect(audio.left.contains { $0 != 0 })
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    @MainActor func memoryLoopParksAtItsExactBoundsAndPlaysOnDemand(wasPlaying: Bool) async throws {
        let (streamed, reference, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let model = try ReplicaModel(root: root, playback: streamed)
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        let start = 12.0 * 44100 + 123.25
        let end = start + 12031.5
        let hotCue = PerformanceCue(frame: 1_000, kind: .cue)
        let memoryLoop = PerformanceCue(frame: start, loopEnd: end, kind: .loop)
        model.performance.cues[track.id] = [0: hotCue]
        model.performance.memoryMarksByTrack = [track.id: [memoryLoop, memoryLoop]]
        if wasPlaying {
            try streamed.play(.a)
            _ = streamed.core.renderOffline(frames: 512)
            #expect(streamed.core.snapshot()?.a.phase == .playing)
        }
        model.refreshPlayback()
        let sync = try #require(streamed.core.snapshot()).a.synced
        let selection = try #require(model.memoryMarksForRecall(deck: .a))
        if wasPlaying {
            model.hotcuePreviewContacts[.a] = .init(
                slot: 0, generation: selection.generation, frame: hotCue.frame, quantum: 0,
                loop: nil, slicingLoopEnd: nil, promoted: true)
            #expect(!model.recallMemoryMark(selection, index: 1, deck: .a))
            #expect(streamed.core.snapshot()?.a.phase == .playing)
            model.hotcuePreviewContacts[.a] = nil
        }
        #expect(model.recallMemoryMark(selection, index: 1, deck: .a))
        let parked = try #require(streamed.core.snapshot()?.a)
        #expect(parked.phase == .paused && parked.loopEnabled)
        #expect(parked.sourceFrame == start && parked.loopStart == start && parked.loopEnd == end)
        #expect(parked.synced == sync)
        #expect(model.performance.cues[track.id] == [0: hotCue])
        #expect(model.performance.memoryMarksByTrack?[track.id] == [memoryLoop, memoryLoop])
        _ = streamed.core.renderOffline(frames: 512)
        #expect(streamed.core.renderOffline(frames: 512).left.allSatisfy { $0 == 0 })

        try streamed.play(.a)
        await streamed.flushSourcePreparations()
        let played = streamed.core.renderOffline(frames: 512)
        let playing = try #require(streamed.core.snapshot()?.a)
        #expect(playing.phase == .playing && playing.loopEnabled)
        #expect(playing.loopStart == start && playing.loopEnd == end)
        #expect(played.left.contains { $0 != 0 })
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [44100.0, 48000.0]) @MainActor
    func playUsesPreparedAudioForParkedMemoryLoop(outputRate: Double) async throws {
        let (streamed, resident, root, _, _) = try await fixture(outputRate: outputRate)
        defer {
            streamed.stopAudio()
            resident.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let loop = PerformanceCue(frame: 44100, loopEnd: 66150, kind: .loop)
        for controller in [streamed, resident] {
            try controller.setKeylock(true, deck: .a)
            try controller.setSync(false, deck: .a)
            try controller.setFreeRate(0.8, deck: .a)
            let generation = try #require(controller.generations[.a])
            try controller.parkMemoryMark(loop, deck: .a, generation: generation)
            await controller.flushSourcePreparations()
        }
        _ = streamed.snapshotAndMessages()
        let preparation = try #require(streamed.core.savedLoopCachePreparation(deck: .a))
        try #require(await preparation.value)
        streamed.core.performanceWorkGate.setProtected(true)

        for controller in [streamed, resident] {
            try controller.play(.a)
            await controller.flushSourcePreparations()
            let start = try #require(controller.core.snapshot()?.a)
            #expect(start.phase == .playing && start.sourceFrame == loop.frame && start.loopEnd == loop.loopEnd)
        }
        let prepared = streamed.core.renderOffline(frames: 2048)
        let cold = resident.core.renderOffline(frames: 2048)
        let usesPreparedAudio = prepared.left != cold.left
        #expect(usesPreparedAudio)
        #expect(prepared.left.contains { $0 != 0 })
        #expect(streamed.core.snapshot()?.a.sourceFrame == resident.core.snapshot()?.a.sourceFrame)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func memoryCueDropsThePriorLoopAndRefusesAStaleSelection() async throws {
        let (streamed, reference, root, track, store) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let model = try ReplicaModel(root: root, playback: streamed)
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        let loop = PerformanceCue(frame: 44_111.25, loopEnd: 66_103.75)
        let cue = PerformanceCue(frame: 170_000.5)
        model.performance.memoryMarksByTrack = [track.id: [loop, cue]]
        model.refreshPlayback()
        let initial = try #require(model.memoryMarksForRecall(deck: .a))
        #expect(model.recallMemoryMark(initial, index: 0, deck: .a))
        #expect(streamed.core.snapshot()?.a.loopEnabled == true)
        model.performance.memoryMarksByTrack?[track.id]?.swapAt(0, 1)
        #expect(!model.recallMemoryMark(initial, index: 1, deck: .a))
        let reordered = try #require(model.memoryMarksForRecall(deck: .a))
        #expect(model.recallMemoryMark(reordered, index: 0, deck: .a))
        let parked = try #require(streamed.core.snapshot()?.a)
        #expect(parked.phase == .paused && parked.sourceFrame == cue.frame && !parked.loopEnabled)

        try await streamed.load(track: track, store: store, deck: .a)
        model.refreshPlayback()
        #expect(!model.recallMemoryMark(reordered, index: 0, deck: .a))
        #expect(streamed.core.snapshot()?.a.sourceFrame == 0)
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func streamedCrossfaderSweepsSurviveQueuePressureWithoutRestart() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        for controller in [streamed, reference] { try controller.play(.a) }
        for value in [1.0, 0, 1, 0.5, 1, 0] {
            for _ in 0..<127 { try streamed.core.setMixer(.master, value: 0.5) }
            try streamed.setMixer(.crossfader, value: value)
            streamed.maintainControlState()
            try reference.setMixer(.crossfader, value: value)
            for _ in 0..<8 {
                let actual = streamed.core.renderOffline(frames: 512)
                let expected = reference.core.renderOffline(frames: 512)
                #expect(actual.left == expected.left && actual.right == expected.right)
                try await Task.sleep(for: .milliseconds(1))
            }
            #expect(streamed.core.snapshot()?.crossfader == value)
            #expect(streamed.core.snapshot()?.a.phase == .playing)
        }
        #expect(streamed.sourcePreparationFailures == 0)
        #expect(streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func z1TwoDeckMixKeepsAudioContinuousFromColdLoadThroughSync() async throws {
        let (streamed, reference, root, playing, store) = try await fixture(streamReference: true, tailFrames: 0)
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let sourceRate = 44_100.0
        let seconds = 1200
        let incomingURL = store.mediaDirectory.appendingPathComponent("cold-peer.wav")
        do {
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sourceRate, channels: 2))
            let frames = AVAudioFrameCount(sourceRate)
            let pcm = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
            pcm.frameLength = frames
            let channels = try #require(pcm.floatChannelData)
            channels[0].initialize(repeating: 0, count: Int(frames))
            channels[1].initialize(repeating: 0.25, count: Int(frames))
            var settings = format.settings
            settings[AVLinearPCMBitDepthKey] = 16
            settings[AVLinearPCMIsFloatKey] = false
            settings[AVLinearPCMIsNonInterleaved] = false
            let file = try AVAudioFile(forWriting: incomingURL, settings: settings,
                                       commonFormat: .pcmFormatFloat32, interleaved: false)
            for _ in 0..<seconds { try file.write(from: pcm) }
        }
        let analysis = AudioAnalysis(
            implementation: "opening", configurationID: "two-deck-mix", contentSHA256: try AudioAnalyzer.sha256(url: incomingURL),
            sampleRate: sourceRate, frameCount: Int64(seconds) * Int64(sourceRate), channelCount: 2,
            waveformFramesPerBin: 441, waveform: [], bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0,
            key: nil, keyConfidence: 0, chroma: [], timbre: [])
        let incoming = try Track(title: "Unprepared peer", mediaFilename: incomingURL.lastPathComponent, analysis: analysis)
        var library = LibrarySnapshot()
        library.tracks = [playing, incoming]
        try store.save(library)
        let model = try ReplicaModel(root: root, playback: streamed, automaticTraktorSources: [])
        try #require(await model.prepareWorkspaceForUse())
        model.loaded[.a] = playing.id
        let calibration = try Z1CrossfaderCalibration(minimum: 0, maximum: 4095)
        model.configureZ1Bridge(calibration)
        var controlMapper = Z1ControlMapper(calibration: calibration)
        let z1 = AudioOutputDevice(name: "Traktor Kontrol Z1", wired: true, uid: "z1")
        for controller in [streamed, reference] {
            controller.updateOutputDevice([z1])
            controller.setBeatLockEnabled(true)
            try controller.setMasterBPM(120)
            try controller.setSync(true, deck: .a)
            try controller.setMixer(.master, value: 1)
            try controller.setMixer(.monitor, value: 1)
            try controller.setMixer(.cueBlend, value: 0)
            try controller.setMixer(.cue, value: 0, deck: .a)
            try controller.play(.a)
            await controller.flushSourcePreparations()
        }
        model.refreshPlayback()

        func fader(_ position: UInt16, compare: Bool = true) throws {
            var controls = [UInt16](repeating: 2048, count: 14)
            controls[10] = 0
            controls[11] = 4095
            controls[12] = 4095
            controls[13] = position
            let bytes = controls.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] }
            let report = try Z1InputReport(bytes: [1] + bytes + [0])
            model.receiveZ1(report)
            if compare {
                for case let .mixer(parameter, value, deck) in controlMapper.consume(report) {
                    try reference.setMixer(parameter, value: value, deck: deck)
                }
            }
        }

        func compareMaster(_ stage: String, frames: Int = 512, cue: Bool = false) throws -> Bool {
            let actual = streamed.core.renderBusesOffline(frames: frames)
            let control = reference.core.renderBusesOffline(frames: frames)
            try #require(actual.left == control.left && actual.right == control.right, "Master differs during \(stage)")
            try #require(streamed.core.snapshot()?.a.sourceFrame == reference.core.snapshot()?.a.sourceFrame)
            return (cue ? actual.cueRight : actual.left).contains { $0 != 0 }
        }

        try fader(0)
        _ = try compareMaster("start")
        try fader(4095)
        _ = try compareMaster("close fader", frames: 1024)
        #expect(try !compareMaster("closed fader"))
        try fader(0)
        #expect(try compareMaster("reopen fader"))

        var sweptDuringLoad = false
        streamed.loadCheckpoint = { checkpoint in
            if case .decoded = checkpoint {
                try fader(4095)
                _ = try compareMaster("close fader during load", frames: 1024)
                #expect(try !compareMaster("closed fader during load"))
                try fader(0)
                #expect(try compareMaster("reopen fader during load"))
                sweptDuringLoad = true
            }
        }
        defer { streamed.loadCheckpoint = nil }
        model.showLibrary()
        model.load(trackID: incoming.id, deck: .b)
        _ = try compareMaster("open peer")
        await model.flushWrites()
        try #require(sweptDuringLoad, "Cold load did not reach its decode checkpoint")
        let loaded = try #require(streamed.core.snapshot()?.b)
        try #require(loaded.phase == .ready && loaded.sourceFrame == 0 && loaded.timing == nil)
        try #require(streamed.core.streamingSummary().activeAssets == 2)

        let grid = try BeatGrid(bpm: 128, anchorFrame: 0, sampleRate: sourceRate)
        model.saveGrid(grid, deck: .b)
        await streamed.flushSourcePreparations()
        model.setSync(true, deck: .b)
        model.toggleHeadphoneCue(deck: .b)
        try #require(streamed.core.snapshot()?.b.grid == grid)
        let state = try #require(streamed.core.snapshot())
        let bar = floor(state.masterBeat / 4) * 4
        let tap = bar + (state.masterBeat < bar + 1.25 ? 1.25 : 5.25)
        var toTap = Int(((tap - state.masterBeat) * 60 * state.sampleRate / state.masterBPM).rounded(.up))
        while toTap > 0 {
            let count = min(512, toTap)
            _ = try compareMaster("cue before Play", frames: count)
            toTap -= count
        }
        model.refreshPlayback()
        model.pressPlay(deck: .b)
        await streamed.flushSourcePreparations()
        let queued = try #require(streamed.core.snapshot())
        try #require(queued.b.synced && queued.b.phase == .queued)
        let beat = try #require(queued.b.targetBeat)
        let framesToEntry = Int(ceil((beat - queued.masterBeat) * 60 * queued.sampleRate / queued.masterBPM - 1e-6))
        try #require((1...Int(2 * queued.sampleRate)).contains(framesToEntry))
        var remaining = framesToEntry
        while remaining > 0 {
            let count = min(512, remaining)
            #expect(try !compareMaster("queued peer", frames: count, cue: true))
            remaining -= count
        }
        #expect(try compareMaster("synced entry", cue: true))
        let playingBoth = try #require(streamed.core.snapshot())
        #expect(playingBoth.a.phase == .playing && playingBoth.b.phase == .playing)
        #expect(playingBoth.b.lastStartOutputFrame == queued.outputFrame + UInt64(framesToEntry))

        try fader(2048, compare: false)
        _ = streamed.core.renderBusesOffline(frames: 1024)
        _ = reference.core.renderBusesOffline(frames: 1024)
        let blend = streamed.core.renderBusesOffline(frames: 128)
        let outgoing = reference.core.renderBusesOffline(frames: 128)
        let middle = try #require(streamed.core.snapshot()?.crossfader)
        try #require((0.5...0.501).contains(middle))
        let outgoingGain = Float(2 * (1 - middle))
        let cueGain: Float = 0.85
        var mixError: Float = 0
        for index in blend.left.indices {
            mixError = max(mixError, abs(blend.left[index] - outgoing.left[index] * outgoingGain - blend.cueLeft[index] / cueGain))
            mixError = max(mixError, abs(blend.right[index] - outgoing.right[index] * outgoingGain - blend.cueRight[index] / cueGain))
        }
        #expect(mixError < 2e-6)
        #expect(outgoing.left.suffix(128).contains { $0 != 0 } && blend.cueRight.suffix(128).contains { $0 > 0 })
        try fader(4095, compare: false)
        _ = streamed.core.renderBusesOffline(frames: 1024)
        let peer = streamed.core.renderBusesOffline(frames: 128)
        #expect(zip(peer.left, peer.cueLeft).allSatisfy { abs(cueGain * $0 - $1) < 1e-6 })
        #expect(zip(peer.right, peer.cueRight).allSatisfy { abs(cueGain * $0 - $1) < 1e-6 })
        model.toggleHeadphoneCue(deck: .b)
        _ = streamed.core.renderBusesOffline(frames: 1024)
        let cueOff = streamed.core.renderBusesOffline(frames: 128)
        #expect(cueOff.cueLeft.allSatisfy { $0 == 0 } && cueOff.cueRight.allSatisfy { $0 == 0 })
        #expect(cueOff.right.contains { $0 > 0 })
        #expect(streamed.core.snapshot()?.a.phase == .playing && streamed.core.snapshot()?.b.phase == .playing)
        #expect(!streamed.core.streamingSummary().continuityFailed && streamed.sourcePreparationFailures == 0)
        print("Z1 mix: \(seconds)s cold track, \(Int(queued.sampleRate)) Hz output, entry frame \(playingBoth.b.lastStartOutputFrame), max mix error \(mixError)")
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func persistentSyncStreamedJumpsAndReleasesMatchPreparedAudio() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        for controller in [streamed, reference] { try controller.play(.a) }
        _ = streamed.core.renderOffline(frames: 512)
        _ = reference.core.renderOffline(frames: 512)
        try streamed.perform(.jump, deck: .a, value: 12 * 44100 + 1234)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        let ongoing = streamed.core.renderOffline(frames: 512)
        let previous = reference.core.renderOffline(frames: 512)
        #expect(ongoing.left == previous.left && ongoing.right == previous.right)
        await streamed.flushSourcePreparations()
        try reference.perform(.jump, deck: .a, value: 12 * 44100 + 1234)
        for controller in [streamed, reference] {
            #expect(controller.core.snapshot()?.a.synced == true)
            #expect(abs(try #require(controller.core.snapshot()?.syncPhaseError(.a))) < 0.001)
            try controller.perform(.touch, deck: .a, value: 5 * 44100 + 777, touchRate: 0, followsPosition: true)
            await controller.flushSourcePreparations()
            _ = controller.core.renderOffline(frames: 256)
            try controller.perform(.touch, deck: .a, enabled: false)
            await controller.flushSourcePreparations()
            #expect(controller.core.snapshot()?.a.touchActive == false)
            #expect(abs(try #require(controller.core.snapshot()?.syncPhaseError(.a))) < 0.001)
        }
        for controller in [streamed, reference] {
            try controller.perform(.loop, deck: .a, value: 10 * 44100, end: 14 * 44100, quantum: 0.5)
            await controller.flushSourcePreparations()
        }
        for _ in 0..<32 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
            try await Task.sleep(for: .milliseconds(1))
        }
        let loop = try #require(streamed.core.snapshot()?.a)
        #expect(abs(loop.loopStart - 441000.0) < 0.000001)
        #expect(abs(loop.loopEnd - 617400.0) < 0.000001)
        #expect(abs(try #require(streamed.core.snapshot()?.syncPhaseError(.a))) < 0.001)
        #expect(streamed.sourcePreparationRequests > 0)
        #expect(streamed.sourcePreparationFailures == 0)
        #expect(streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @MainActor private func fixture(bpm: Double = 120, streamReference: Bool = false, outputRate: Double = 48000,
                                    sourceRate: Double = 44100, mediaExtension: String = "wav", tailFrames: Int? = nil) async throws -> (
        PlaybackController, PlaybackController, URL, Track, WorkspaceStore
    ) {
        var project = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { project.deleteLastPathComponent() }
        let source = project.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var complete = false
        defer { if !complete { try? FileManager.default.removeItem(at: root) } }
        let store = try WorkspaceStore(root: root)
        let media = store.mediaDirectory.appendingPathComponent("source." + mediaExtension)
        if sourceRate == 44100 && mediaExtension == "wav" && tailFrames == nil {
            try FileManager.default.copyItem(at: source, to: media)
        } else {
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sourceRate, channels: 2))
            let frames = AVAudioFrameCount(sourceRate)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
            let channels = try #require(buffer.floatChannelData)
            buffer.frameLength = frames
            for channel in 0..<2 { channels[channel].initialize(repeating: 0.25, count: Int(frames)) }
            let settings: [String: Any] = mediaExtension == "m4a"
                ? [AVFormatIDKey: kAudioFormatAppleLossless, AVSampleRateKey: sourceRate, AVNumberOfChannelsKey: 2,
                   AVEncoderBitDepthHintKey: 24] : format.settings
            if tailFrames != nil {
                for frame in 0..<Int(frames) {
                    let phase = 2 * Double.pi * Double(frame) / sourceRate
                    channels[0][frame] = Float(0.23 + 0.08 * sin(173 * phase))
                    channels[1][frame] = Float(-0.16 + 0.05 * cos(271 * phase))
                }
            }
            let file = try AVAudioFile(forWriting: media, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            for _ in 0..<16 { try file.write(from: buffer) }
            if let tailFrames, tailFrames > 0 {
                buffer.frameLength = AVAudioFrameCount(tailFrames)
                try file.write(from: buffer)
            }
        }
        let analysis = AudioAnalysis(
            implementation: "stream-loader-fixture", configurationID: "fixture",
            contentSHA256: try AudioAnalyzer.sha256(url: media), sampleRate: sourceRate,
            frameCount: Int64(16 * sourceRate) + Int64(tailFrames ?? 0),
            channelCount: 2, waveformFramesPerBin: 441, waveform: [], bpm: bpm, beatAnchorFrame: 0, tempoConfidence: 1,
            key: nil, keyConfidence: 0, chroma: [], timbre: [])
        let track = try Track(title: "Stream loader fixture", mediaFilename: media.lastPathComponent, analysis: analysis)
        let streamed = try PlaybackController(offline: true, sampleRate: outputRate, streamingPlayback: true)
        let reference = try PlaybackController(offline: true, sampleRate: outputRate, streamingPlayback: streamReference)
        try await streamed.load(track: track, store: store, deck: .a)
        try await reference.load(track: track, store: store, deck: .a)
        complete = true
        return (streamed, reference, root, track, store)
    }
    @Test(.timeLimit(.minutes(1))) @MainActor func streamedLoaderMatchesReferenceAcrossPCMBlocks() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        #expect(streamed.core.snapshot()?.a.phase == .ready)
        try streamed.play(.a)
        try reference.play(.a)
        for _ in 0..<64 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left)
            #expect(actual.right == expected.right)
            try await Task.sleep(for: .milliseconds(1))
        }
        _ = streamed.snapshotAndMessages()
        let summary = streamed.core.streamingSummary()
        #expect(summary.activeAssets == 1)
        #expect(summary.allocatedPCMBytes == PCMStreamingLimits.assetPCMBytes)
        #expect(!summary.continuityFailed)
        #expect(summary.globalReservedPCMBytes <= PCMStreamingLimits.globalPCMBytes)
        #expect(streamed.rejectedCommandCount == 0)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [
        (false, false, false, false), (false, true, false, false), (true, false, false, false),
        (true, true, false, false), (true, true, true, false),
        (false, false, false, true), (true, true, false, true),
    ]) @MainActor
    func coldLoadKeepsAudioAndRecordingSampleExact(
        scenario: (replacing: Bool, keylock: Bool, sustained: Bool, mixerPressure: Bool)
    ) async throws {
        let (replacing, keylock, sustained, mixerPressure) = scenario
        let (streamed, control, root, playing, store) = try await fixture(streamReference: true)
        defer {
            streamed.stopAudio()
            control.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let incomingFile = "clock-b-128.wav"
        let fixtureDirectory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures")
        let incomingURL = store.mediaDirectory.appendingPathComponent(incomingFile)
        try FileManager.default.copyItem(at: fixtureDirectory.appendingPathComponent(incomingFile), to: incomingURL)
        let analysis = AudioAnalysis(
            implementation: "cold-peer-load", configurationID: "fixture",
            contentSHA256: try AudioAnalyzer.sha256(url: incomingURL), sampleRate: 44_100, frameCount: 661_500,
            channelCount: 2, waveformFramesPerBin: 441, waveform: [], bpm: 128, beatAnchorFrame: 0,
            tempoConfidence: 1, key: nil, keyConfidence: 0, chroma: [], timbre: [])
        let incoming = try Track(title: "Cold peer", mediaFilename: incomingFile, analysis: analysis)
        if replacing { try await streamed.load(track: playing, store: store, deck: .b) }
        let actualTake = root.appendingPathComponent("loading")
        let controlTake = root.appendingPathComponent("uninterrupted")
        let z1 = AudioOutputDevice(name: "Traktor Kontrol Z1", wired: true, uid: "z1")
        for (controller, directory) in [(streamed, actualTake), (control, controlTake)] {
            controller.updateOutputDevice([z1])
            try controller.setKeylock(keylock, deck: .a)
            try controller.setMasterBPM(132)
            await controller.flushSourcePreparations()
            try controller.setMixer(.cueBlend, value: 0)
            try controller.setMixer(.cue, value: 1, deck: .a)
            if sustained {
                try controller.perform(.loop, deck: .a, value: 0, end: 12 * 44_100)
                await controller.flushSourcePreparations()
            }
            try controller.play(.a)
            await controller.flushSourcePreparations()
            try await controller.startRecording(directory: directory)
        }
        let startFrame = streamed.core.renderedOutputFrame
        let format = try AudioOutputRoute.masterAndHeadphones.format(sampleRate: streamed.core.sampleRate, device: z1.name)
        let callbackFrames: AVAudioFrameCount = 128
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: callbackFrames))
        buffer.frameLength = callbackFrames
        func makeSource(_ controller: PlaybackController) throws -> TDJNativeAudioSource {
            let owner = controller.core.nativeAudioRenderOwnership(metrics: nil)
            let source = try #require(TDJNativeAudioSource(
                channels: 4, core: owner.engineHandle, recording: owner.recordingHandle, metrics: nil,
                traceThreadCPU: false, validationSilence: false, keepAlive: owner))
            try #require(source.makeNode(format: format) != nil)
            return source
        }
        let loadedSource = try makeSource(streamed)
        let controlSource = try makeSource(control)
        func render(_ source: TDJNativeAudioSource) throws -> (channels: [[Float]], elapsed: UInt64) {
            var time = AudioTimeStamp()
            var silence: ObjCBool = false
            let began = DispatchTime.now().uptimeNanoseconds
            let status = source.renderBlock(&silence, &time, callbackFrames, buffer.mutableAudioBufferList)
            let elapsed = DispatchTime.now().uptimeNanoseconds - began
            try #require(status == noErr)
            let channels = try #require(buffer.floatChannelData)
            return ((0..<4).map { Array(UnsafeBufferPointer(start: channels[$0], count: Int(callbackFrames))) }, elapsed)
        }
        let activeGeneration = streamed.generations[.a]
        var heardMaster = false
        var heardCue = false
        var timings: [(String, UInt64, UInt64)] = []
        func compareCallback(_ stage: String) throws {
            let actual = try render(loadedSource)
            let expected = try render(controlSource)
            timings.append((stage, actual.elapsed, expected.elapsed))
            let outputMatches = actual.channels == expected.channels
            try #require(outputMatches, "PCM differs at \(stage), frame \(streamed.core.renderedOutputFrame)")
            heardMaster = heardMaster || expected.channels[0].contains { $0 != 0 }
            heardCue = heardCue || expected.channels[2].contains { $0 != 0 }
            let state = try #require(streamed.core.snapshot())
            let baseline = try #require(control.core.snapshot())
            #expect(state.a.generation == activeGeneration && state.a.phase == .playing && state.a.keylock == keylock)
            #expect(state.a.sourceFrame == baseline.a.sourceFrame && state.masterBeat == baseline.masterBeat)
            #expect(state.masterBPM == 132 && state.outputFrame == baseline.outputFrame)
            #expect(streamed.core.recording.capturedFrames == state.outputFrame - startFrame)
        }

        for _ in 0..<8 { try compareCallback("before") }
        func replacePeer(with track: Track) async throws {
            let parkedGeneration = streamed.generations[.b]
            var stages: [(String, UInt64)] = []
            var sourceReads = tdj_stream_telemetry()
            var queueFilled = false
            let firstTiming = timings.count
            streamed.loadCheckpoint = { checkpoint in
                let stage: String
                switch checkpoint {
                case .decoded: stage = "decoded"
                case .submitted(let generation):
                    stage = "submitted"
                    let asset = try #require(streamed.core.asset(generation: generation))
                    tdj_asset_stream_telemetry(asset.pointer, &sourceReads)
                case .accepted: stage = "accepted"
                }
                stages.append((stage, DispatchTime.now().uptimeNanoseconds))
                try compareCallback(stage)
                if mixerPressure, case .decoded = checkpoint {
                    for _ in 0..<127 {
                        try streamed.core.setMixer(.master, value: 1)
                        try control.core.setMixer(.master, value: 1)
                    }
                    #expect(throws: TransportError.queueFull) { try streamed.core.setMixer(.master, value: 1) }
                    queueFilled = true
                }
            }
            defer { streamed.loadCheckpoint = nil }
            var loadFinished = false
            let loadStarted = DispatchTime.now().uptimeNanoseconds
            let load = Task {
                defer { loadFinished = true }
                try await streamed.load(track: track, store: store, deck: .b)
            }
            defer { load.cancel() }
            while !loadFinished {
                if !queueFilled { try compareCallback("opening") }
                try await Task.sleep(for: .microseconds(2667))
            }
            try await load.value
            try #require(stages.map(\.0) == ["decoded", "submitted", "accepted"])
            let loaded = try #require(streamed.core.snapshot()?.b)
            #expect(loaded.phase == .ready && loaded.sourceFrame == 0 && loaded.generation != parkedGeneration)
            #expect(streamed.core.streamingSummary().activeAssets == 2)
            for (stage, actual, expected) in timings[firstTiming...] where stage == "submitted" {
                print("Cold load replacing=\(replacing) keylock=\(keylock) sustained=\(sustained) pressure=\(mixerPressure) stage=\(stage) "
                    + "load_ns=\(actual) control_ns=\(expected) "
                    + "decode_ns=\(stages[0].1 - loadStarted) prepare_ns=\(stages[1].1 - stages[0].1) "
                    + "ack_ns=\(stages[2].1 - stages[1].1) "
                    + "prepared_bytes=\(sourceReads.bytes_read) worker_max_ns=\(sourceReads.max_service_nanoseconds)")
            }
        }

        try await replacePeer(with: incoming)
        if sustained {
            let files = try [actualTake, controlTake].map { directory in
                try #require(FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                    .first { $0.lastPathComponent.hasSuffix(".incomplete.aiff") })
            }
            for replacement in 0..<12 {
                if replacement > 0 { try await replacePeer(with: replacement.isMultiple(of: 2) ? incoming : playing) }
                for batch in 0..<32 {
                    for _ in 0..<32 { try compareCallback("recording") }
                    try await Task.sleep(for: .milliseconds(2))
                    if batch.isMultiple(of: 16) {
                        // Pace the accelerated render against the 24-bit stereo writer.
                        let bytes = max(0, Int64(streamed.core.recording.capturedFrames) - 24_000) * 6
                        let deadline = ContinuousClock.now + .seconds(3)
                        for file in files {
                            while (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?
                                .int64Value ?? 0 < bytes {
                                try #require(ContinuousClock.now < deadline)
                                try await Task.sleep(for: .milliseconds(10))
                            }
                        }
                    }
                }
            }
            #expect(streamed.core.recording.capturedFrames > 3 * 480_000)
            #expect(streamed.core.snapshot()?.a.loopEnabled == true)
            let samples = timings.filter { $0.0 == "recording" }.map(\.1).sorted()
            let percentile95 = samples[(samples.count - 1) * 95 / 100]
            print("Sustained capture frames=\(streamed.core.recording.capturedFrames) p95_callback_ns=\(percentile95)")
        }
        for _ in 0..<8 { try compareCallback("after") }

        #expect(heardMaster && heardCue)
        #expect(!streamed.core.streamingSummary().continuityFailed && streamed.rejectedCommandCount == 0)
        let recordedFrames = streamed.core.renderedOutputFrame - startFrame
        for controller in [streamed, control] {
            #expect(controller.core.recording.capturedFrames == recordedFrames)
            #expect(controller.core.recording.droppedFrames == 0)
            await controller.finishRecording()
            #expect(controller.recordingError == nil)
        }
        func savedPCM(in directory: URL) throws -> [[Float]] {
            let url = try #require(SetRecorder.savedRecordings(in: directory).first)
            let file = try AVAudioFile(forReading: url)
            #expect(file.length == Int64(recordedFrames))
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                      frameCapacity: AVAudioFrameCount(file.length)))
            try file.read(into: buffer)
            let channels = try #require(buffer.floatChannelData)
            return (0..<2).map { Array(UnsafeBufferPointer(start: channels[$0], count: Int(buffer.frameLength))) }
        }
        let saved = try savedPCM(in: actualTake)
        let takesMatch = try saved == savedPCM(in: controlTake)
        #expect(takesMatch)
        #expect(saved.contains { $0.contains { $0 != 0 } })
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func coldJumpPreparesWhileCurrentAudioKeepsPlaying() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.play(.a)
        try reference.play(.a)
        let before = try #require(streamed.core.snapshot()?.a.sourceFrame)
        try streamed.perform(.jump, deck: .a, value: 12 * 44100)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        #expect(streamed.core.snapshot()?.a.sourceFrame == before)
        let continuing = streamed.core.renderOffline(frames: 512)
        let expected = reference.core.renderOffline(frames: 512)
        #expect(continuing.left == expected.left)
        #expect(continuing.right == expected.right)
        await streamed.flushSourcePreparations()
        try reference.perform(.jump, deck: .a, value: 12 * 44100)
        #expect(streamed.core.snapshot()?.a.sourceFrame == reference.core.snapshot()?.a.sourceFrame)
        #expect(abs(try #require(streamed.core.snapshot()?.syncPhaseError(.a))) < 0.001)
        let jumped = streamed.core.renderOffline(frames: 512)
        let expectedJump = reference.core.renderOffline(frames: 512)
        #expect(jumped.left == expectedJump.left)
        #expect(jumped.right == expectedJump.right)
        #expect(streamed.sourcePreparationFailures == 0)
        #expect(streamed.rejectedCommandCount == 0)
        #expect(streamed.core.streamingSummary().rejectedColdCommands > 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }
    @Test(.timeLimit(.minutes(1))) @MainActor func coldPlayingHotcueCommitsAtTheExactCueWhenReady() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.play(.a)
        try reference.play(.a)
        let cue = 12.0 * 44100 + 481.25
        let before = try #require(streamed.core.snapshot()?.a.sourceFrame)
        try streamed.jumpToPlayingHotcue(cue, deck: .a)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        #expect(streamed.core.snapshot()?.a.sourceFrame == before)
        let warming = streamed.core.renderOffline(frames: 512)
        let previous = reference.core.renderOffline(frames: 512)
        #expect(warming.left == previous.left && warming.right == previous.right)

        await streamed.flushSourcePreparations()
        try reference.jumpToPlayingHotcue(cue, deck: .a)
        let jumped = try #require(streamed.core.snapshot()?.a)
        #expect(jumped.sourceFrame == cue && jumped.synced && !jumped.jumpPending)
        let actual = streamed.core.renderOffline(frames: 512)
        let expected = reference.core.renderOffline(frames: 512)
        #expect(actual.left == expected.left && actual.right == expected.right)
        #expect(streamed.sourcePreparationFailures == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func cancelledColdReverseCannotChangeLiveKeylockAudio() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.setMasterBPM(180)
        try reference.setMasterBPM(180)
        try streamed.play(.a)
        try reference.play(.a)
        for _ in 0..<32 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left)
            #expect(actual.right == expected.right)
        }
        try streamed.perform(.touch, deck: .a, value: 12 * 44100, end: 13 * 44100, touchRate: -1)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        try streamed.perform(.touch, deck: .a, enabled: false)
        await streamed.flushSourcePreparations()
        for _ in 0..<16 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            let mismatch = actual.left.indices.first {
                actual.left[$0] != expected.left[$0] || actual.right[$0] != expected.right[$0]
            }
            #expect(mismatch == nil)
            if mismatch != nil { break }
        }
        #expect(streamed.core.snapshot()?.a.touchActive == false)
        #expect(streamed.core.snapshot()?.a.performanceRate == 1)
        #expect(streamed.preparingSourceDecks.isEmpty)
        #expect(streamed.sourcePreparationFailures == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }
    @Test(.timeLimit(.minutes(1))) @MainActor func optionalCueWarmingCannotInterruptThePlayingDeck() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.play(.a)
        try reference.play(.a)
        let before = streamed.core.streamingSummary().bytesRead
        streamed.warmCuePositions((1...8).map { PerformanceCue(frame: Double($0) * 1.8 * 44100) }, deck: .a)
        for _ in 0..<64 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            let matches = actual.left == expected.left && actual.right == expected.right
            #expect(matches)
            try await Task.sleep(for: .milliseconds(1))
        }
        let summary = streamed.core.streamingSummary()
        #expect(summary.bytesRead > before)
        #expect(!summary.continuityFailed)
        #expect(summary.capacityFailures == 0)
        #expect(summary.allocatedPCMBytes == PCMStreamingLimits.assetPCMBytes)
    }
    @Test(.timeLimit(.minutes(1))) @MainActor func occupiedReplacementBudgetCannotBlockCurrentPlayback() async throws {
        let (streamed, reference, root, track, store) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let cache = root.appendingPathComponent("PlaybackCache/\(track.id)-stereo-f32-v1.pcm")
        var leases: [PCMAsset] = []
        for _ in 0..<3 {
            leases.append(
                try PCMAsset(
                    streamedFile: cache, frames: UInt64(track.analysis.frameCount),
                    sampleRate: track.analysis.sampleRate))
        }
        try streamed.play(.a)
        try reference.play(.a)
        let incoming = Task { try await streamed.load(track: track, store: store, deck: .b) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(streamed.core.snapshot()?.b.phase == .empty)
        #expect(streamed.core.streamingSummary().globalReservedPCMBytes == PCMStreamingLimits.globalPCMBytes)
        let actual = streamed.core.renderOffline(frames: 512)
        let expected = reference.core.renderOffline(frames: 512)
        let matches = actual.left == expected.left && actual.right == expected.right
        #expect(matches)
        leases.removeLast()
        try await incoming.value
        #expect(streamed.core.snapshot()?.b.phase == .ready)
        #expect(!streamed.core.streamingSummary().continuityFailed)
        #expect(streamed.core.streamingSummary().globalReservedPCMBytes <= PCMStreamingLimits.globalPCMBytes)
    }
    @Test(.timeLimit(.minutes(1)), arguments: [120.0, 150.0, 1000.0]) @MainActor
    func coldRecallStartsAtTheCueWithoutStartingOldAudio(_ bpm: Double) async throws {
        let (streamed, reference, root, _, _) = try await fixture(bpm: bpm)
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.core.configureMaximumOutputFrames(4096)
        try streamed.recallCue(.init(frame: 12 * 44100), deck: .a, quantum: 1)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        #expect(streamed.core.snapshot()?.a.phase == .ready)
        #expect(streamed.core.snapshot()?.a.sourceFrame == 0)
        #expect(streamed.core.snapshot()?.clockRunning == false)
        await streamed.flushSourcePreparations()
        #expect(streamed.core.snapshot()?.a.phase == .playing)
        #expect(streamed.core.snapshot()?.a.sourceFrame == 12.0 * 44100.0)
        try reference.perform(.jump, deck: .a, value: 12 * 44100, end: 1)
        try reference.play(.a)
        let actual = streamed.core.renderOffline(frames: 512)
        let expected = reference.core.renderOffline(frames: 512)
        let matches = actual.left == expected.left && actual.right == expected.right
        #expect(matches)
        #expect(streamed.core.snapshot()?.masterBeat == reference.core.snapshot()?.masterBeat)
        #expect(streamed.sourcePreparationFailures == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }
    @Test(.timeLimit(.minutes(1))) @MainActor func manualPlayCancelsAnUnpreparedCueStart() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.recallCue(.init(frame: 12 * 44100), deck: .a, quantum: 1)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        try streamed.play(.a)
        await streamed.flushSourcePreparations()
        #expect(streamed.core.snapshot()?.a.phase == .ready)
        #expect(streamed.core.snapshot()?.a.sourceFrame == 0)
        #expect(streamed.core.snapshot()?.clockRunning == false)
        #expect(streamed.preparingSourceDecks.isEmpty)
        #expect(streamed.core.renderOffline(frames: 512).left.allSatisfy { $0 == 0 })
        #expect(streamed.sourcePreparationFailures == 0)
    }
    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    @MainActor func coldHotcueReleaseParksWithoutStartingThePreview(slicing: Bool) async throws {
        let (streamed, reference, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let frame = 12.0 * 44100 + 123.25
        let model = try ReplicaModel(root: root, playback: streamed, automaticTraktorSources: [])
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        model.performance.cues[track.id] = [0: .init(frame: frame, loopEnd: slicing ? frame + 11025 : nil)]
        model.refreshPlayback()
        if slicing { model.toggleFreeze(deck: .a) }
        model.pressHotcuePad(slot: 0, deck: .a)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        #expect(model.finishHotcuePad(slot: 0, deck: .a))
        await streamed.flushSourcePreparations()
        let state = try #require(streamed.core.snapshot()?.a)
        #expect(state.phase == .paused && !state.touchActive)
        #expect(state.sourceFrame == frame)
        #expect(state.loopEnabled == slicing)
        if slicing { #expect(state.loopStart == 12 * 44100 && state.loopEnd == 12.25 * 44100) }
        #expect(streamed.preparingSourceDecks.isEmpty)
        #expect(streamed.core.renderOffline(frames: 512).left.allSatisfy { $0 == 0 })
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    @MainActor func coldHotcuePlayUsesThePreviewQuantizeSize(slicing: Bool) async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let cue = 12.0 * 44100 + 6400.25
        let loopEnd = slicing ? cue + 11025 : nil
        let quantum = 0.5
        let silent = try PCMAsset(interleavedStereo: [Float](repeating: 0, count: 128000), sampleRate: 44100)
        let core = streamed.core
        let a = try #require(streamed.generations[.a])
        let b = try core.load(silent, deck: .b, grid: BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: 44100))
        try core.play(deck: .b, generation: b)
        for _ in 0..<55 { _ = core.renderOffline(frames: Int(core.sampleRate * 0.01)) }
        let clock = try #require(core.snapshot()?.masterBeat)
        try #require(clock > 1 && clock < 1.5)

        try streamed.recallCue(.init(frame: cue, loopEnd: loopEnd), deck: .a, quantum: quantum, preview: true)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        try streamed.promoteHotcue(deck: .a, generation: a, cue: cue, quantum: quantum, loopEnd: loopEnd)
        await streamed.flushSourcePreparations()

        let queued = try #require(core.snapshot()?.a)
        #expect(queued.phase == .queued && !queued.touchActive && queued.synced)
        #expect(queued.sourceFrame == 12.25 * 44100 && queued.targetBeat == 1.5)
        #expect(queued.loopEnabled == slicing)
        if slicing {
            #expect(queued.loopStart == 12.25 * 44100 && queued.loopEnd == 12.5 * 44100)
            for _ in 0..<24 { _ = core.renderOffline(frames: Int(core.sampleRate * 0.01)) }
            let playing = try #require(core.snapshot()?.a)
            #expect(playing.phase == .playing && playing.loopEnabled)
            #expect(playing.lastStartOutputFrame == UInt64(core.sampleRate * 0.75))
            #expect(abs(playing.sourceFrame - 541989) < 0.00001)
            #expect(!core.streamingSummary().continuityFailed)
        }
        #expect(streamed.sourcePreparationFailures == 0)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func parkedLoopWarmsThroughPlaybackController(atFileEnd: Bool) async throws {
        let (streamed, resident, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            resident.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let fileEnd = Double(track.analysis.frameCount)
        let loop = atFileEnd ? (fileEnd - 22050)..<fileEnd : 44100.0..<66150
        for controller in [streamed, resident] {
            try controller.setKeylock(true, deck: .a)
            try controller.setSync(false, deck: .a)
            try controller.setFreeRate(0.8, deck: .a)
            try controller.perform(.loop, deck: .a, value: loop.lowerBound, end: loop.upperBound)
            try controller.perform(.flux, deck: .a)
            await controller.flushSourcePreparations()
            let parked = try #require(controller.snapshotAndMessages().0)
            #expect(parked.a.loopEnabled && !parked.anyDeckActive)
            let warming = controller.core.savedLoopCachePreparation(deck: .a)
            let ready = await (try #require(warming)).value
            #expect(ready)
        }
        for controller in [streamed, resident] {
            try controller.recallCue(.init(frame: loop.lowerBound), deck: .a, quantum: 0, preview: true)
            await controller.flushSourcePreparations()
        }
        let previewBlocks = atFileEnd ? 246 : 16
        for _ in 0..<previewBlocks {
            let actual = streamed.core.renderOffline(frames: 128)
            let expected = resident.core.renderOffline(frames: 128)
            #expect(actual.left == expected.left && actual.right == expected.right)
        }
        if atFileEnd {
            let wrapped = try #require(streamed.core.snapshot()?.a)
            #expect(wrapped.phase == .playing && wrapped.loopEnabled)
            #expect(wrapped.sourceFrame < loop.lowerBound + 1100)
        }
        for controller in [streamed, resident] {
            let generation = try #require(controller.generations[.a])
            try controller.promoteHotcue(deck: .a, generation: generation, cue: loop.lowerBound, quantum: 0)
            try controller.releasePromotedHotcue(deck: .a, generation: generation, loop: loop)
            await controller.flushSourcePreparations()
        }
        let releaseBlocks = atFileEnd ? 252 : 24
        for _ in 0..<releaseBlocks {
            let actual = streamed.core.renderOffline(frames: 128)
            let expected = resident.core.renderOffline(frames: 128)
            #expect(actual.left == expected.left && actual.right == expected.right)
        }
        #expect(streamed.core.snapshot()?.a.loopEnabled == false)
        if atFileEnd {
            #expect(streamed.core.snapshot()?.a.phase == .ended)
            #expect(streamed.core.snapshot()?.a.sourceFrame == fileEnd)
        }
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func returningToParkedMemoryLoopReusesPreparedAudio(protected: Bool) async throws {
        let (streamed, resident, root, track, _) = try await fixture(outputRate: 44100)
        defer {
            streamed.stopAudio()
            resident.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let model = try ReplicaModel(root: root, playback: streamed)
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        let loop = 44100.0..<66150.0
        let original = PerformanceCue(frame: loop.lowerBound, loopEnd: loop.upperBound, kind: .loop)
        let other = PerformanceCue(frame: 88200, loopEnd: 110250, kind: .loop)
        model.performance.memoryMarksByTrack = [track.id: [original, other]]
        for controller in [streamed, resident] {
            try controller.setKeylock(true, deck: .a)
            try controller.setSync(false, deck: .a)
            try controller.setFreeRate(0.8, deck: .a)
            try controller.perform(.flux, deck: .a)
            await controller.flushSourcePreparations()
        }
        let selection = try #require(model.memoryMarksForRecall(deck: .a))
        try #require(model.recallMemoryMark(selection, index: 0, deck: .a))
        let first = try #require(streamed.core.savedLoopCachePreparation(deck: .a))
        try #require(await first.value)

        let residentGeneration = try #require(resident.generations[.a])
        try resident.parkMemoryMark(original, deck: .a, generation: residentGeneration)
        _ = resident.snapshotAndMessages()
        let expected = try #require(resident.core.savedLoopCachePreparation(deck: .a))
        try #require(await expected.value)

        try #require(model.recallMemoryMark(selection, index: 1, deck: .a))
        let second = try #require(streamed.core.savedLoopCachePreparation(deck: .a))
        try #require(await second.value)
        streamed.core.performanceWorkGate.setProtected(protected)
        try #require(model.recallMemoryMark(selection, index: 0, deck: .a))
        let current = try #require(streamed.core.savedLoopCachePreparation(deck: .a))
        #expect(current == (protected ? second : first))
        try #require(await current.value)

        for controller in [streamed, resident] {
            try controller.recallCue(.init(frame: loop.lowerBound), deck: .a, quantum: 0, preview: true)
            await controller.flushSourcePreparations()
        }
        for _ in 0..<8 {
            let actual = streamed.core.renderOffline(frames: 128)
            let expected = resident.core.renderOffline(frames: 128)
            let matches = actual.left == expected.left && actual.right == expected.right
            try #require(matches)
        }
        for controller in [streamed, resident] {
            let generation = try #require(controller.generations[.a])
            try controller.promoteHotcue(deck: .a, generation: generation, cue: loop.lowerBound, quantum: 0)
            try controller.releasePromotedHotcue(deck: .a, generation: generation, loop: loop)
            await controller.flushSourcePreparations()
        }
        for _ in 0..<12 {
            let actual = streamed.core.renderOffline(frames: 128)
            let expected = resident.core.renderOffline(frames: 128)
            let matches = actual.left == expected.left && actual.right == expected.right
            try #require(matches)
        }
        #expect(!streamed.core.streamingSummary().continuityFailed)
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [
        (1.0, false, false), (1.25, true, false), (1.25, false, false), (1.0, false, true),
    ]) @MainActor
    func fluxLiftUsesTheEndOfFile(scenario: (speed: Double, prepared: Bool, releaseInsideFile: Bool)) async throws {
        let (streamed, resident, root, track, _) = try await fixture()
        defer {
            streamed.core.performanceWorkGate.setProtected(false)
            resident.core.performanceWorkGate.setProtected(false)
            streamed.stopAudio()
            resident.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let (speed, prepared, releaseInsideFile) = scenario
        let fileEnd = Double(track.analysis.frameCount)
        let loop = (fileEnd - 22050)..<fileEnd
        for controller in [streamed, resident] {
            controller.core.performanceWorkGate.setProtected(!prepared)
            try controller.setSync(false, deck: .a)
            try controller.setKeylock(true, deck: .a)
            try controller.setFreeRate(speed, deck: .a)
            try controller.perform(.loop, deck: .a, value: loop.lowerBound, end: loop.upperBound)
            try controller.perform(.flux, deck: .a)
            await controller.flushSourcePreparations()
            if speed != 1 {
                let parked = try #require(controller.core.snapshot())
                let preparation = controller.core.prepareSavedLoopCache(deck: .a, snapshot: parked)
                if prepared {
                    let work = try #require(preparation)
                    #expect(await work.value)
                } else {
                    #expect(preparation == nil)
                }
            }
            try controller.recallCue(.init(frame: loop.lowerBound), deck: .a, quantum: 0, preview: true)
            await controller.flushSourcePreparations()
        }
        let snapshot = try #require(streamed.core.snapshot())
        let previewSourceFrames = releaseInsideFile ? 21696.0 : 22272.0
        let previewFrames = Int((previewSourceFrames * snapshot.sampleRate / (track.analysis.sampleRate * speed)).rounded())
        for offset in stride(from: 0, to: previewFrames, by: 128) {
            let count = min(128, previewFrames - offset)
            let actual = streamed.core.renderOffline(frames: count)
            let expected = resident.core.renderOffline(frames: count)
            #expect(actual.left == expected.left && actual.right == expected.right)
        }
        for controller in [streamed, resident] {
            let generation = try #require(controller.generations[.a])
            try controller.promoteHotcue(deck: .a, generation: generation, cue: loop.lowerBound, quantum: 0)
            try controller.releasePromotedHotcue(deck: .a, generation: generation, loop: loop)
            await controller.flushSourcePreparations()
            let pending = try #require(controller.core.snapshot()?.a.pendingLoopPosition)
            if releaseInsideFile {
                #expect(pending < fileEnd && fileEnd - pending < 256)
            } else {
                #expect(pending > fileEnd)
            }
        }
        for _ in 0..<8 {
            let actual = streamed.core.renderOffline(frames: 128)
            let expected = resident.core.renderOffline(frames: 128)
            #expect(actual.left == expected.left && actual.right == expected.right)
        }
        let end = try #require(streamed.core.snapshot()?.a)
        #expect(end.phase == .ended && end.sourceFrame == fileEnd && end.continuingFrame == fileEnd)
        #expect(!end.loopEnabled && !end.jumpPending)
        #expect(streamed.sourcePreparationFailures == 0 && !streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [
        (0.8, 1.25, false, true, false), (1.25, 0.8, false, true, false),
        (0.8, 1.25, true, true, false), (1.25, 0.8, true, false, false),
        (0.8, 1.25, true, true, true), (1.25, 0.8, true, false, true),
    ]) @MainActor
    func savedLoopTempoEdit(scenario: (oldSpeed: Double, newSpeed: Double, held: Bool, synced: Bool, nearLoopOut: Bool)) async throws {
        let (streamed, resident, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            resident.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let (oldSpeed, newSpeed, held, synced, nearLoopOut) = scenario
        let loop = 44100.0..<66150.0
        func setRate(_ speed: Double, on controller: PlaybackController) throws {
            if synced {
                try controller.setMasterBPM(120 * speed)
            } else {
                try controller.setFreeRate(speed, deck: .a)
            }
        }
        func lift(on controller: PlaybackController) async throws {
            let generation = try #require(controller.generations[.a])
            try controller.promoteHotcue(deck: .a, generation: generation, cue: loop.lowerBound, quantum: 0)
            try controller.releasePromotedHotcue(deck: .a, generation: generation, loop: loop)
            await controller.flushSourcePreparations()
        }
        for controller in [streamed, resident] {
            try controller.setSync(synced, deck: .a)
            try controller.setKeylock(true, deck: .a)
            try setRate(oldSpeed, on: controller)
            try controller.perform(.loop, deck: .a, value: loop.lowerBound, end: loop.upperBound)
            try controller.perform(.flux, deck: .a)
            await controller.flushSourcePreparations()
            if held && synced {
                let parked = try #require(controller.core.snapshot())
                let work = try #require(controller.core.prepareSavedLoopCache(deck: .a, snapshot: parked))
                #expect(await work.value)
            }
            try controller.recallCue(.init(frame: loop.lowerBound), deck: .a, quantum: 0, preview: true)
            await controller.flushSourcePreparations()
            for _ in 0..<(held ? 12 : 25) { _ = controller.core.renderOffline(frames: 128) }
            if nearLoopOut {
                let preview = try #require(controller.core.snapshot())
                let sourceFrames = loop.upperBound - 64 - preview.a.sourceFrame
                let outputFrames = Int((sourceFrames * preview.sampleRate / (track.analysis.sampleRate * oldSpeed)).rounded())
                for offset in stride(from: 0, to: outputFrames, by: 128) {
                    _ = controller.core.renderOffline(frames: min(128, outputFrames - offset))
                }
            } else if !held {
                try await lift(on: controller)
                _ = controller.core.renderOffline(frames: 128)
                let pending = try #require(controller.core.snapshot()?.a)
                try #require(pending.jumpPending && pending.pendingLoopPosition == loop.upperBound)
            }
        }
        let before = try #require(streamed.core.snapshot())
        for controller in [streamed, resident] {
            try setRate(newSpeed, on: controller)
            await controller.flushSourcePreparations()
        }
        let lead = Int((512 * before.sampleRate / track.analysis.sampleRate).rounded())
        let queued = try #require(streamed.core.snapshot())
        let pendingFrames = (queued.a.pendingJumpBeat - queued.masterBeat) * queued.sampleRate * 60 / queued.masterBPM
        if !held { #expect(abs(pendingFrames - Double(lead)) < 0.001) }
        for offset in stride(from: 0, to: lead, by: 128) {
            let count = min(128, lead - offset)
            let actual = streamed.core.renderOffline(frames: count)
            let expected = resident.core.renderOffline(frames: count)
            #expect(actual.left == expected.left && actual.right == expected.right)
        }
        #expect(streamed.core.snapshot()?.a.jumpPending == !held)
        let actual = streamed.core.renderOffline(frames: 1)
        let expected = resident.core.renderOffline(frames: 1)
        #expect(actual.left == expected.left && actual.right == expected.right)
        let released = try #require(streamed.core.snapshot()?.a)
        #expect(released.phase == .playing && released.loopEnabled == held && !released.jumpPending)
        if nearLoopOut {
            #expect(before.a.sourceFrame > loop.upperBound - 128)
            #expect(released.sourceFrame >= loop.lowerBound && released.sourceFrame < loop.lowerBound + 1024)
        } else {
            #expect(released.sourceFrame > before.a.sourceFrame && released.sourceFrame - before.a.sourceFrame < 1024)
        }
        if held {
            #expect(released.touchActive && released.loopStart == loop.lowerBound && released.loopEnd == loop.upperBound)
            #expect(released.continuingFrame == before.a.continuingFrame)
            for controller in [streamed, resident] { try await lift(on: controller) }
            let planned = try #require(streamed.core.snapshot()?.a)
            #expect(!planned.touchActive && planned.jumpPending)
            #expect(planned.pendingLoopPosition == resident.core.snapshot()?.a.pendingLoopPosition)
        } else {
            #expect(abs(released.sourceFrame - released.continuingFrame) < 2)
        }
        #expect(streamed.sourcePreparationFailures == 0 && !streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [0.8, 1.0, 1.5])
    @MainActor func coldHotcuePreviewsParksAndExitsThePreparedLoop(speed: Double) async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let loopStart = 49152.0
        let loopEnd = loopStart + 44100
        let cue = 12 * 44100.0 + 481.25
        for controller in [streamed, reference] {
            try controller.setKeylock(true, deck: .a)
            if speed != 1 {
                try controller.setSync(false, deck: .a)
                try controller.setFreeRate(speed, deck: .a)
            }
            try controller.perform(.loop, deck: .a, value: loopStart, end: loopEnd)
            try controller.perform(.flux, deck: .a)
            await controller.flushSourcePreparations()
        }
        try streamed.recallCue(.init(frame: cue), deck: .a, quantum: 1, preview: true)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        let waiting = try #require(streamed.core.snapshot()?.a)
        #expect(waiting.phase == .ready && waiting.loopEnabled && !waiting.touchActive)

        await streamed.flushSourcePreparations()
        try reference.recallCue(.init(frame: cue), deck: .a, quantum: 1, preview: true)
        let preview = try #require(streamed.core.snapshot()?.a)
        #expect(preview.touchActive && preview.loopEnabled && preview.sourceFrame == loopStart)
        #expect(preview.keylock && abs(preview.speed - speed) < 0.00001)
        let actual = streamed.core.renderOffline(frames: 512)
        let expected = reference.core.renderOffline(frames: 512)
        #expect(actual.left == expected.left && actual.right == expected.right)

        let generation = try #require(streamed.generations[.a])
        try streamed.finishCueContact(
            deck: .a, generation: generation, cue: cue, continuePlaying: false, previewOnly: true)
        await streamed.flushSourcePreparations()
        let parked = try #require(streamed.core.snapshot()?.a)
        #expect(parked.phase == .paused && !parked.touchActive && parked.sourceFrame == cue)
        #expect(parked.loopEnabled && parked.loopStart == loopStart && parked.loopEnd == loopEnd)
        let referenceGeneration = try #require(reference.generations[.a])
        try reference.finishCueContact(
            deck: .a, generation: referenceGeneration, cue: cue, continuePlaying: false, previewOnly: true)
        for controller in [streamed, reference] {
            let generation = try #require(controller.generations[.a])
            try controller.recallCue(.init(frame: cue), deck: .a, quantum: 1, preview: true)
            await controller.flushSourcePreparations()
            _ = controller.core.renderOffline(frames: 512)
            try controller.promoteHotcue(deck: .a, generation: generation, cue: cue, quantum: 1)
            try controller.releasePromotedHotcue(deck: .a, generation: generation, loop: loopStart..<loopEnd)
            await controller.flushSourcePreparations()
            #expect(controller.core.snapshot()?.a.jumpPending == true)
        }
        for _ in 0..<45 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
            try await Task.sleep(for: .milliseconds(1))
        }
        let released = try #require(streamed.core.snapshot()?.a)
        #expect(released.phase == .playing && !released.loopEnabled && !released.jumpPending)
        #expect(released.sourceFrame > 66150 && released.sourceFrame == reference.core.snapshot()?.a.sourceFrame)
        #expect(streamed.sourcePreparationFailures == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    @MainActor func earlyStreamedFluxLiftUsesThePreviousPlaybackReport(keylock: Bool) async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let loop = 49152.0 ..< 71202
        let previous = 7 * 44100.0
        let cue = 12 * 44100.0
        for controller in [streamed, reference] {
            try controller.setSync(false, deck: .a)
            try controller.setKeylock(keylock, deck: .a)
            try controller.setFreeRate(0.8, deck: .a)
            try controller.perform(.jump, deck: .a, value: previous)
            await controller.flushSourcePreparations()
            try controller.play(.a)
            await controller.flushSourcePreparations()
            _ = controller.core.renderOffline(frames: 3072)
            try controller.play(.a)
            let stopped = try #require(controller.core.snapshot()?.a)
            #expect(stopped.phase == .paused && stopped.sourceFrame > previous)
            try controller.perform(.loop, deck: .a, value: loop.lowerBound, end: loop.upperBound)
            try controller.perform(.flux, deck: .a)
            await controller.flushSourcePreparations()
            _ = controller.core.renderOffline(frames: 1024)

            try controller.recallCue(.init(frame: cue), deck: .a, quantum: 1, preview: true)
            await controller.flushSourcePreparations()
            let generation = try #require(controller.generations[.a])
            try controller.promoteHotcue(deck: .a, generation: generation, cue: cue, quantum: 1)
            let before = try #require(controller.core.snapshot())
            let projected = try #require(before.a.earlyPreviewExitFrame)
            #expect(before.a.preparedPreviewFrame == nil && projected > stopped.sourceFrame + 1000)
            let release = SourceControl.releasePromotedHotcue(
                .a, generation, loopStart: loop.lowerBound, loopEnd: loop.upperBound, keepLoop: false)
            let targets = release.preparationTargets(snapshot: before, deck: .a, frames: 705600)
            #expect(targets.contains { abs($0.position - projected) < 400 })
            try controller.releasePromotedHotcue(deck: .a, generation: generation, loop: loop)
            await controller.flushSourcePreparations()
            let pending = try #require(controller.core.snapshot()?.a)
            #expect(pending.jumpPending && pending.pendingLoopPosition == projected)
        }
        let actual = streamed.core.renderOffline(frames: 1024)
        let expected = reference.core.renderOffline(frames: 1024)
        #expect(actual.left == expected.left && actual.right == expected.right)
        let released = try #require(streamed.core.snapshot()?.a)
        #expect(released.phase == .playing && !released.loopEnabled && released.sourceFrame > previous)
        #expect(streamed.sourcePreparationFailures == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    @MainActor func streamedSlicerHotcueFluxLiftMatchesResidentAudio(promoteBeforeWarm: Bool) async throws {
        let (streamed, reference, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let span = 2049.0 * 22050 / 4096
        let start = 48 * span
        let cue = start + 1024
        let model = try ReplicaModel(root: root, playback: streamed, automaticTraktorSources: [])
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: cue + span)]
        model.refreshPlayback()
        model.toggleFreeze(deck: .a)
        for controller in [streamed, reference] {
            try controller.setSync(true, deck: .a)
            try controller.perform(.flux, deck: .a)
        }
        try reference.recallCue(.init(frame: cue, loopEnd: cue + span), deck: .a, quantum: 1, preview: true)
        model.pressHotcuePad(slot: 0, deck: .a)
        if promoteBeforeWarm {
            _ = streamed.snapshotAndMessages()
            try #require(streamed.preparingSourceDecks.contains(.a))
            #expect(streamed.core.snapshot()?.a.phase == .ready)
        } else {
            await streamed.flushSourcePreparations()
            _ = streamed.core.renderOffline(frames: 256)
            _ = reference.core.renderOffline(frames: 256)
        }
        model.pressPlay(deck: .a, vinylStop: false)
        let generation = try #require(reference.generations[.a])
        try reference.promoteHotcue(deck: .a, generation: generation, cue: cue, quantum: 1, loopEnd: cue + span)
        await streamed.flushSourcePreparations()
        for _ in 0..<26 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
            try await Task.sleep(for: .milliseconds(1))
        }
        let before = try #require(streamed.core.snapshot()?.a)
        #expect(model.finishHotcuePad(slot: 0, deck: .a))
        try reference.releasePromotedHotcue(deck: .a, generation: generation, loop: cue..<(cue + span), keepLoop: true)
        await streamed.flushSourcePreparations()
        for controller in [streamed, reference] {
            let after = try #require(controller.core.snapshot()?.a)
            #expect(after.phase == .playing && after.loopEnabled && !after.jumpPending)
            #expect(abs(after.sourceFrame - (before.sourceFrame - 48 * 22050.0 / 4096)) < 0.00001)
        }
        for _ in 0..<12 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true], [false, true])
    @MainActor func coldSavedLoopPadAndWaveformTransferWithoutStalePlayback(
        waveformFirst: Bool, loopSlicer: Bool
    ) async throws {
        let (streamed, reference, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let model = try ReplicaModel(root: root, playback: streamed, automaticTraktorSources: [])
        let frame = 12.0 * 44100 + 123
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        model.performance.slicerQuantize = false
        model.performance.cues[track.id] = [0: .init(frame: frame, loopEnd: frame + 22050)]
        if loopSlicer {
            try streamed.perform(.loop, deck: .a, value: 0, end: 44100)
            await streamed.flushSourcePreparations()
        }
        model.refreshPlayback()
        model.toggleFreeze(deck: .a)
        model.viewport[.a] = 22050
        let waveformEnd = loopSlicer ? 16537.5 : 0.0
        let session = WaveformGestureSession()
        func waveform(_ phase: SurfaceEvent.Phase, at x: Double) {
            session.handle(
                .init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)], ending: phase == .ended ? [1] : []),
                model: model, deck: .a, span: 44100, superSlicerEnabled: false)
        }

        if waveformFirst {
            waveform(.began, at: 0.3)
            await streamed.flushSourcePreparations()
            let slice = try #require(streamed.core.snapshot()?.a)
            try #require(slice.touchActive && slice.touchStart == 11025 && slice.touchEnd == waveformEnd)
            #expect(slice.ordinaryFreezeActive == !loopSlicer && slice.loopEnabled == loopSlicer)
        }
        model.pressHotcuePad(slot: 0, deck: .a)
        _ = streamed.snapshotAndMessages()
        try #require(streamed.preparingSourceDecks.contains(.a))

        if waveformFirst {
            if loopSlicer { waveform(.moved, at: 0.55) }
            waveform(.ended, at: loopSlicer ? 0.55 : 0.3)
            #expect(streamed.core.snapshot()?.a.touchStart == 11025)
            #expect(streamed.core.snapshot()?.a.touchEnd == waveformEnd)
            await streamed.flushSourcePreparations()
            let preview = try #require(streamed.core.snapshot())
            let pad = preview.a
            #expect(pad.phase == .playing && pad.touchActive && pad.touchEnd == 0)
            #expect(pad.sourceFrame == (loopSlicer ? 12 * 44100 : frame))
            #expect(pad.loopEnabled == loopSlicer)
            #expect(model.frozen.contains(.a) == loopSlicer)
            if !loopSlicer {
                let framesToLoopOut = Int(ceil(22050 * preview.sampleRate / 44100))
                for _ in 0..<(framesToLoopOut / 512) {
                    _ = streamed.core.renderOffline(frames: 512)
                }
                _ = streamed.core.renderOffline(frames: 32 + framesToLoopOut % 512)
                #expect((streamed.core.snapshot()?.a.sourceFrame ?? 0) > frame + 22050)
                let audioPastLoopOut = streamed.core.renderOffline(frames: 512)
                #expect(audioPastLoopOut.left.contains { abs($0) > 0.0001 })
                #expect(audioPastLoopOut.right.contains { abs($0) > 0.0001 })
            }
            #expect(model.finishHotcuePad(slot: 0, deck: .a))
            #expect(streamed.core.snapshot()?.a.sourceFrame == frame)
        } else {
            waveform(.began, at: 0.3)
            #expect(!model.finishHotcuePad(slot: 0, deck: .a))
            await streamed.flushSourcePreparations()
            let slice = try #require(streamed.core.snapshot()?.a)
            #expect(slice.touchActive && slice.touchStart == 11025 && slice.touchEnd == waveformEnd)
            #expect(slice.ordinaryFreezeActive == !loopSlicer && slice.loopEnabled == loopSlicer)
            waveform(.ended, at: 0.3)
        }
        await streamed.flushSourcePreparations()
        #expect(streamed.core.snapshot()?.a.phase == .paused)
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true], [false, true])
    @MainActor func savedLoopPadReplacesSyncedFreezePreviewWithoutWaitingForQuantize(
        waveformAlreadyAudible: Bool, moved: Bool
    ) async throws {
        let (streamed, reference, root, track, store) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let generation = try #require(reference.generations[.a])
        let peer = try #require(reference.core.asset(generation: generation))
        for controller in [streamed, reference] {
            try await controller.load(track: track, store: store, deck: .b, preparedAsset: peer, synced: true)
            try controller.setSync(true, deck: .a)
            try controller.play(.b)
            _ = controller.core.renderOffline(frames: 512)
        }
        let model = try ReplicaModel(root: root, playback: streamed, automaticTraktorSources: [])
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        model.performance.quantize = 1
        let cue = 12 * track.analysis.sampleRate + 123
        model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: cue + 22050)]
        model.refreshPlayback()
        model.toggleFreeze(deck: .a)
        model.viewport[.a] = 6 * track.analysis.sampleRate
        let session = WaveformGestureSession()
        func waveform(_ phase: SurfaceEvent.Phase, x: Double = 0.06) {
            let finger = SurfacePoint(id: 1, x: x, y: 0.5)
            session.handle(.init(phase: phase, points: [finger], ending: phase == .ended ? [finger.id] : []),
                           model: model, deck: .a, span: 12 * track.analysis.sampleRate, superSlicerEnabled: false)
        }

        waveform(.began)
        let queued = try #require(streamed.core.snapshot()?.a)
        try #require(queued.phase == .queued && queued.ordinaryFreezeActive)
        if waveformAlreadyAudible {
            for _ in 0..<50 { _ = streamed.core.renderOffline(frames: 512) }
            try #require(streamed.core.snapshot()?.a.phase == .playing)
        }
        model.pressHotcuePad(slot: 0, deck: .a)
        if moved { waveform(.moved, x: 0.31) }
        waveform(.ended, x: moved ? 0.31 : 0.06)
        _ = streamed.snapshotAndMessages()
        try #require(streamed.preparingSourceDecks.contains(.a))
        if !waveformAlreadyAudible {
            for _ in 0..<50 {
                let actual = streamed.core.renderOffline(frames: 512)
                let control = reference.core.renderOffline(frames: 512)
                #expect(actual.left == control.left && actual.right == control.right)
            }
        }
        await streamed.flushSourcePreparations()
        let held = try #require(streamed.core.snapshot()?.a)
        #expect(held.phase == .playing && held.synced && held.touchActive && !held.loopEnabled)
        #expect(held.sourceFrame == cue)
        #expect(!model.frozen.contains(.a))
        #expect(model.finishHotcuePad(slot: 0, deck: .a))
        #expect(streamed.core.snapshot()?.a.sourceFrame == cue)
        #expect(streamed.rejectedCommandCount == 0 && streamed.sourcePreparationFailures == 0)
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["lift", "ready-pad", "cold-pad"])
    @MainActor func preparedSyncedFreezeHandlesLiftAndPadDuringQueue(action: String) async throws {
        let rate = 44100.0
        let waveCue = 35280.0
        let padCue = action == "ready-pad" ? waveCue + 20 : 132300
        let (streamed, reference, root, track, store) = try await fixture(bpm: 150, outputRate: rate)
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let generation = try #require(reference.generations[.a])
        let peer = try #require(reference.core.asset(generation: generation))
        try await streamed.load(track: track, store: store, deck: .b, preparedAsset: peer, synced: true)
        try streamed.setMasterBPM(120)
        try streamed.setSync(true, deck: .a)
        try streamed.setKeylock(true, deck: .a)
        await streamed.flushSourcePreparations()

        let model = try ReplicaModel(root: root, playback: streamed, automaticTraktorSources: [])
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        model.performance.quantize = 0.25
        model.performance.cues[track.id] = [0: .init(frame: padCue, loopEnd: padCue + rate / 2)]
        model.refreshPlayback()
        model.toggleFreeze(deck: .a)
        model.viewport[.a] = waveCue
        let session = WaveformGestureSession()
        model.setFreezeWaveformPreparationSpan(waveCue * 2, deck: .a, owner: ObjectIdentifier(session))
        let pad = try #require(streamed.core.freezePadCachePreparation(deck: .a, pad: 0))
        let wave = try #require(streamed.core.freezeWaveformCachePreparation(deck: .a, column: 4))
        try #require(await pad.value)
        try #require(await wave.value)

        try streamed.play(.b)
        _ = streamed.core.renderOffline(frames: 512)
        let finger = SurfacePoint(id: 1, x: 0.5, y: 0.5)
        func waveform(_ phase: SurfaceEvent.Phase) {
            session.handle(.init(phase: phase, points: [finger], ending: phase == .ended ? [1] : []),
                           model: model, deck: .a, span: waveCue * 2, superSlicerEnabled: false)
        }
        waveform(.began)
        await streamed.flushSourcePreparations()
        let queued = try #require(streamed.core.snapshot())
        try #require(queued.a.phase == .queued && queued.a.synced && queued.a.speed == 0.8)
        #expect(queued.a.sourceFrame == waveCue)
        let target = try #require(queued.a.targetBeat)
        let framesPerBeat = rate * 60 / queued.masterBPM
        let wait = Int(ceil((target - queued.masterBeat) * framesPerBeat - 1e-6))
        try #require(wait > 255)
        func render(_ frames: Int) {
            for first in stride(from: 0, to: frames, by: 128) {
                _ = streamed.core.renderOffline(frames: min(128, frames - first))
            }
        }
        if action != "lift" {
            render(wait - 255 + 32)
            let leading = try #require(streamed.core.snapshot()?.a)
            #expect(leading.phase == .queued && leading.sourceFrame < waveCue)
            model.pressHotcuePad(slot: 0, deck: .a)
            await streamed.flushSourcePreparations()
            waveform(.ended)
            let held = try #require(streamed.core.snapshot()?.a)
            #expect(held.phase == .playing && held.synced && held.touchActive && !held.loopEnabled)
            let padRead = (Double(Int(Float(padCue) / Float(0.8))) - 318) * Double(Float(0.8))
            #expect(abs(held.sourceFrame - (action == "ready-pad" ? padRead : padCue)) < 1e-6)
            #expect(model.finishHotcuePad(slot: 0, deck: .a))
        } else {
            waveform(.ended)
        }
        render(wait + 256)
        let settled = try #require(streamed.core.snapshot())
        #expect(settled.a.phase == .paused && settled.a.sourceFrame == (action == "lift" ? waveCue : padCue))
        #expect(settled.b.phase == .playing)
        #expect(!streamed.core.streamingSummary().continuityFailed && streamed.rejectedCommandCount == 0)
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["waveform-first", "pad-first", "pad-first-then-play",
                                              "park-before-deadline", "cancel-drag", "pad-first-then-cancel", "cancel-pad"],
          [(44100.0, 44100.0), (44100.0, 48000.0), (48000.0, 44100.0), (48000.0, 48000.0)])
    @MainActor func movedFreezeWaveformLiftRestartsHeldSavedCue(order: String, rates: (source: Double, output: Double)) async throws {
        let outputRate = rates.output
        let (streamed, reference, root, track, _) = try await fixture(outputRate: outputRate, sourceRate: rates.source)
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let model = try ReplicaModel(root: root, playback: streamed, automaticTraktorSources: [])
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        let sourceRate = track.analysis.sampleRate
        let referenceScale = sourceRate / 44100
        let cue = 12 * sourceRate + 123
        model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: cue + sourceRate / 2)]
        model.refreshPlayback()
        model.toggleFreeze(deck: .a)
        model.viewport[.a] = sourceRate / 2
        let session = WaveformGestureSession()
        func waveform(_ phase: SurfaceEvent.Phase, x: Double) {
            session.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)],
                                 ending: phase == .ended ? [1] : [], changed: [1], referenceWidth: 800),
                           model: model, deck: .a, span: sourceRate, superSlicerEnabled: false)
        }

        waveform(.began, x: 0.3)
        await streamed.flushSourcePreparations()
        model.pressHotcuePad(slot: 0, deck: .a)
        await streamed.flushSourcePreparations()
        _ = streamed.core.renderOffline(frames: 512)
        let pad = try #require(streamed.core.snapshot())
        waveform(.moved, x: 0.55)
        await streamed.flushSourcePreparations()
        let scratch = try #require(streamed.core.snapshot()?.a)
        let report = floor(pad.a.sourceFrame / referenceScale) + 1
        let referenceContact = Double(pad.outputFrame) * 44100 / outputRate
        let phase = outputRate > 44100 ? referenceContact - round(referenceContact) : 0
        let firstRead = (round(round(report * 4096 / 22050) * 22050 / 4096) - 255 + phase) * referenceScale
        #expect(abs(scratch.sourceFrame - firstRead) < 0.000001)
        #expect(scratch.touchActive && !scratch.loopEnabled)
        let onset = streamed.core.renderOffline(frames: 256)
        #expect(onset.left.contains { abs($0) > 0.0001 } && onset.right.contains { abs($0) > 0.0001 })
        waveform(.moved, x: 0.67)
        let before = try #require(streamed.core.snapshot())
        try #require(before.a.phase == .playing && before.a.touchActive && !before.a.loopEnabled)
        #expect(abs(before.a.sourceFrame - firstRead - 256 * sourceRate / outputRate) < 0.000001)
        #expect(!before.a.jumpPending)
        let padFirst = order.hasPrefix("pad-first")
        if padFirst {
            #expect(model.finishHotcuePad(slot: 0, deck: .a))
            let stillDragging = try #require(streamed.core.snapshot()?.a)
            try #require(stillDragging.phase == .playing && stillDragging.touchActive)
            #expect(stillDragging.sourceFrame == before.a.sourceFrame)
        }
        if order == "cancel-pad" { #expect(model.finishHotcuePad(slot: 0, deck: .a, cancelled: true)) }
        waveform(order == "cancel-drag" || order == "pad-first-then-cancel" ? .cancelled : .ended, x: 0.67)
        await streamed.flushSourcePreparations()

        if order != "pad-first-then-cancel" && order != "cancel-pad" {
            let queued = try #require(streamed.core.snapshot()?.a)
            try #require(queued.jumpPending && queued.touchActive && !queued.loopEnabled)
            let lookahead = floor(Float(before.masterBPM) * Float(512.0 * 4096 / 44100) / 60)
            let deadline = (floor(before.masterBeat * 4096) + Double(lookahead)) / 4096
            let frames = Int(floor((deadline - before.masterBeat) * 60 * before.sampleRate / before.masterBPM + 0.000001))
            let projected = before.a.sourceFrame / referenceScale + Double(frames) * 44100 / before.sampleRate * before.a.speed
            let entry = round(round(projected * 4096 / 22050) * 22050 / 4096) * referenceScale
            #expect(queued.pendingJumpFrame == entry)
            #expect(!queued.pendingJumpIsLoop && queued.pendingTouchEnd == 0)
            if order != "park-before-deadline" {
                _ = streamed.core.renderOffline(frames: frames)
                #expect(streamed.core.snapshot()?.a.jumpPending == true)
                _ = streamed.core.renderOffline(frames: 1)
                let restarted = try #require(streamed.core.snapshot()?.a)
                #expect(!restarted.jumpPending && restarted.touchActive)
                #expect(restarted.touchStart == entry)
                #expect(abs(restarted.sourceFrame - entry - sourceRate / before.sampleRate) < 0.000001)
            }
            if order == "pad-first-then-play" {
                model.pressPlay(deck: .a)
                await streamed.flushSourcePreparations()
                _ = streamed.core.renderOffline(frames: 1024)
                let playing = try #require(streamed.core.snapshot()?.a)
                #expect(playing.phase == .playing && !playing.touchActive)
                #expect(playing.sourceFrame > entry)
                #expect(!model.finishHotcuePad(slot: 0, deck: .a))
                #expect(streamed.rejectedCommandCount == 0 && !streamed.core.streamingSummary().continuityFailed)
                await model.finishForShutdown()
                return
            }
            if padFirst {
                model.pressHotcuePad(slot: 0, deck: .a)
                await streamed.flushSourcePreparations()
            }
            #expect(model.finishHotcuePad(slot: 0, deck: .a))
        }
        _ = streamed.core.renderOffline(frames: 1024)
        let parked = try #require(streamed.core.snapshot()?.a)
        #expect(parked.phase == .paused && parked.sourceFrame == cue && !parked.jumpPending)
        #expect(streamed.rejectedCommandCount == 0 && !streamed.core.streamingSummary().continuityFailed)
        await model.finishForShutdown()
    }

    @Test(
        .timeLimit(.minutes(1)), arguments: [44100.0, 48000.0, 96000.0, 192000.0],
        [(false, false), (false, true), (true, false), (true, true)])
    @MainActor func savedFreezePadsUseTheirOwnPreparedKeyLockReturns(
        rate: Double, gestures: (padFirst: Bool, waveformAudible: Bool)
    ) async throws {
        let (padFirst, waveformAudible) = gestures
        let (streamed, reference, root, track, _) = try await fixture(outputRate: 44100, sourceRate: rate)
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.setSync(false, deck: .a)
        try streamed.setFreeRate(0.8, deck: .a)
        try streamed.setKeylock(true, deck: .a)
        await streamed.flushSourcePreparations()
        let model = try ReplicaModel(root: root, playback: streamed, automaticTraktorSources: [])
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        let cues = [0: 6 * rate + 123, 7: 12 * rate + 123]
        model.performance.cues[track.id] = cues.mapValues { .init(frame: $0, loopEnd: $0 + rate / 2) }
        model.refreshPlayback()
        for slot in cues.keys {
            let preparation = try #require(streamed.core.freezePadCachePreparation(deck: .a, pad: slot))
            try #require(await preparation.value)
        }

        for slot in [7, 0] {
            let cue = try #require(cues[slot])
            model.toggleFreeze(deck: .a)
            model.viewport[.a] = rate / 2
            let session = WaveformGestureSession()
            func waveform(_ phase: SurfaceEvent.Phase, x: Double) {
                session.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)],
                                     ending: phase == .ended ? [1] : [], changed: [1], referenceWidth: 800),
                               model: model, deck: .a, span: rate, superSlicerEnabled: false)
            }
            waveform(.began, x: 0.3)
            await streamed.flushSourcePreparations()
            if waveformAudible {
                for _ in 0..<8 { _ = streamed.core.renderOffline(frames: 128) }
            }
            model.pressHotcuePad(slot: slot, deck: .a)
            await streamed.flushSourcePreparations()
            let admitted = try #require(streamed.core.snapshot()?.a)
            let clockCue = cue * 44100 / rate
            let archiveRead = (Double(Int(Float(clockCue) / Float(0.8))) - 318) * Double(Float(0.8)) * rate / 44100
            #expect(admitted.touchStart == cue)
            #expect(admitted.sourceFrame == (waveformAudible ? archiveRead : cue))
            for _ in 0..<4 { _ = streamed.core.renderOffline(frames: 128) }
            waveform(.moved, x: 0.55)
            await streamed.flushSourcePreparations()
            for _ in 0..<4 { _ = streamed.core.renderOffline(frames: 128) }
            let scratchFrame = try #require(streamed.core.snapshot()?.a.sourceFrame)
            if padFirst { #expect(model.finishHotcuePad(slot: slot, deck: .a)) }
            waveform(.ended, x: 0.55)
            await streamed.flushSourcePreparations()
            let release = try #require(streamed.core.snapshot())
            let released = release.a
            #expect(released.speed == 0.8)
            #expect(released.keylock)
            try #require(released.jumpPending && released.touchActive)
            #expect(released.pendingGridReset == nil)
            let secondsUntilReturn = (released.pendingJumpBeat - release.masterBeat) * 60 / release.masterBPM
            let cacheLead = Double(Int(255 / Float(released.speed)))
            let fadeLead = (cacheLead - 255) * released.speed * rate / 44100
            let projectedFrame = scratchFrame + secondsUntilReturn * rate * released.speed - fadeLead
            let roundingAllowance = rate * 60 / (2 * 4096 * release.masterBPM) + 3 * rate / 44100
            #expect(abs(released.pendingJumpFrame - projectedFrame) <= roundingAllowance)
            for _ in 0..<8 {
                let audio = streamed.core.renderOffline(frames: 128)
                #expect(audio.left.allSatisfy(\.isFinite) && audio.right.allSatisfy(\.isFinite))
                if rate != 44100 {
                    // The fixtures at the other rates contain continuous audio.
                    #expect(audio.left.contains { abs($0) > 1e-5 })
                }
            }
            #expect(streamed.core.snapshot()?.a.jumpPending == false)
            #expect(model.finishHotcuePad(slot: slot, deck: .a))
            await streamed.flushSourcePreparations()
            #expect(streamed.core.snapshot()?.a.sourceFrame == cues[slot])
        }
        #expect(!streamed.core.streamingSummary().continuityFailed && streamed.rejectedCommandCount == 0)
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [
        (block: 64, clipped: false), (block: 64, clipped: true),
        (block: 128, clipped: false), (block: 128, clipped: true),
    ], [
        (source: 44100.0, output: 44100.0, fileType: "wav"),
        (source: 48000.0, output: 48000.0, fileType: "wav"),
        (source: 192000.0, output: 96000.0, fileType: "wav"),
        (source: 96000.0, output: 24000.0, fileType: "caf"),
        (source: 192000.0, output: 48000.0, fileType: "caf"),
        (source: 48000.0, output: 96000.0, fileType: "m4a"),
        (source: 96000.0, output: 22050.0, fileType: "m4a"),
        (source: 192000.0, output: 48000.0, fileType: "m4a"),
    ])
    @MainActor func preparedFreezeReturnRespectsEndOfFilePoll(
        shape: (block: Int, clipped: Bool), format: (source: Double, output: Double, fileType: String)
    ) async throws {
        let (block, clipped) = shape
        let (streamed, mapped, root, track, store) = try await fixture(
            outputRate: format.output, sourceRate: format.source, mediaExtension: format.fileType,
            tailFrames: format.source == 44100 ? 0 : 13)
        defer {
            streamed.stopAudio()
            mapped.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let actual = try await captureFreezeEnd(streamed, root: root, track: track, store: store, block: block, clipped: clipped)
        let expected = try await captureFreezeEnd(mapped, root: root, track: track, store: store, block: block, clipped: clipped)
        let matches = actual == expected
        #expect(matches, "The two playback paths differ during the return.")
        let media = store.mediaDirectory.appendingPathComponent(track.mediaFilename)
        let digest = try AudioAnalyzer.sha256(url: media)
        #expect(digest == track.analysis.contentSHA256)
    }

    @MainActor private func captureFreezeEnd(
        _ playback: PlaybackController, root: URL, track: Track, store: WorkspaceStore, block: Int, clipped: Bool
    ) async throws -> [Float] {
        let rate = track.analysis.sampleRate
        let sourceScale = rate / 44100
        let outputScale = playback.core.sampleRate / 44100
        let fileEnd = Double(track.analysis.frameCount)
        let cue = fileEnd - (clipped ? 309 : 1059) * sourceScale

        try await playback.load(track: track, store: store, deck: .b)
        try playback.setSync(false, deck: .a)
        try playback.setFreeRate(0.8, deck: .a)
        try playback.setKeylock(true, deck: .a)
        try playback.setMixer(.cueBlend, value: 0)
        try playback.setMixer(.monitor, value: 1)
        try playback.setMixer(.cue, value: 1, deck: .a)
        await playback.flushSourcePreparations()

        let model = try ReplicaModel(root: root, playback: playback, automaticTraktorSources: [])
        model.library.tracks = [track]
        model.loaded = [.a: track.id, .b: track.id]
        model.performance.cues[track.id] = [0: .init(frame: cue, loopEnd: cue + 128 * sourceScale)]
        model.refreshPlayback()
        let cache = try #require(playback.core.freezePadCachePreparation(deck: .a, pad: 0))
        try #require(await cache.value)

        var referenceFrame = 0
        var pcm = [Float]()
        func render(_ frames: Int, record: Bool = false) {
            let end = referenceFrame + frames
            while referenceFrame < end {
                let next = min(referenceFrame + block, end)
                let count = Int((Double(next) * outputScale).rounded()) - Int((Double(referenceFrame) * outputScale).rounded())
                let audio = playback.core.renderBusesOffline(frames: count)
                if record {
                    pcm.append(contentsOf: audio.cueLeft)
                    pcm.append(contentsOf: audio.cueRight)
                }
                referenceFrame = next
            }
        }
        try playback.play(.b)
        render(128)
        model.toggleFreeze(deck: .a)
        model.viewport[.a] = rate / 2
        let session = WaveformGestureSession()
        func waveform(_ phase: SurfaceEvent.Phase, x: Double) {
            session.handle(.init(phase: phase, points: [.init(id: 1, x: x, y: 0.5)],
                                 ending: phase == .ended ? [1] : [], changed: [1], referenceWidth: 800),
                           model: model, deck: .a, span: rate, superSlicerEnabled: false)
        }
        waveform(.began, x: 0.3)
        await playback.flushSourcePreparations()
        model.pressHotcuePad(slot: 0, deck: .a)
        await playback.flushSourcePreparations()
        render(16)
        waveform(.moved, x: 0.55)
        await playback.flushSourcePreparations()
        render(512)
        let held = try #require(playback.core.snapshot()?.a)
        let expectedHeld = cue + 167 * sourceScale
        let heldMatches = abs(held.sourceFrame - expectedHeld) < 4 * sourceScale
        try #require(held.touchActive && heldMatches)
        waveform(.ended, x: 0.55)
        await playback.flushSourcePreparations()
        let pending = try #require(playback.core.snapshot()?.a)
        try #require(pending.jumpPending && pending.pendingGridReset == nil)
        let destinationMatches = clipped ? pending.pendingJumpFrame == fileEnd : pending.pendingJumpFrame < fileEnd
        #expect(destinationMatches)

        render(clipped ? 256 : 1280, record: true)
        let polled = try #require(playback.core.snapshot())
        if sourceScale == 1 && outputScale == 1 {
            #expect(polled.a.phase == (clipped && block == 64 ? .ended : .playing))
        }
        #expect(polled.a.sourceFrame == fileEnd && polled.b.phase == .playing)
        render(512, record: true)
        let ended = try #require(playback.core.snapshot())
        #expect(ended.a.phase == .ended && !ended.a.jumpPending && ended.a.sourceFrame == fileEnd)
        #expect(ended.b.phase == .playing)
        let finite = pcm.allSatisfy { $0.isFinite }
        let audible = pcm.contains { abs($0) > 0.0001 }
        #expect(finite && audible)
        #expect(model.finishHotcuePad(slot: 0, deck: .a))
        await playback.flushSourcePreparations()
        #expect(playback.core.snapshot()?.a.sourceFrame == cue)
        #expect(!playback.core.streamingSummary().continuityFailed && playback.rejectedCommandCount == 0)
        await model.finishForShutdown()
        return pcm
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func streamedSliceMovesItsStartWithTheSameEnd() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let end = 176400.0
        for start in [44100.0, 132300.0] {
            for playback in [streamed, reference] {
                try playback.perform(.touch, deck: .a, value: start, end: end, touchRate: 1)
                await playback.flushSourcePreparations()
                let state = try #require(playback.core.snapshot()?.a)
                #expect(state.touchActive && state.touchStart == start && state.touchEnd == end)
                #expect(state.sourceFrame == start)
            }
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
            #expect(actual.left.contains { abs($0) > 0.0001 })
        }
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func stoppedStreamedSliceIsReadyAtItsQuarterBeat() async throws {
        let (streamed, reference, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let start = 12 * track.analysis.sampleRate
        let end = start + 768
        for playback in [streamed, reference] {
            try playback.setSync(true, deck: .a)
            try playback.play(.a)
            _ = playback.core.renderOffline(frames: 512)
            try playback.play(.a)
            let stopped = try #require(playback.core.snapshot())
            try playback.perform(.touch, deck: .a, value: start, end: end, quantum: 0.25, touchRate: -1)
            await playback.flushSourcePreparations()
            let waiting = try #require(playback.core.snapshot())
            #expect(waiting.a.phase == .paused && waiting.a.sourceFrame == stopped.a.sourceFrame)
            #expect(waiting.clockRunning && waiting.anyDeckActive && waiting.a.jumpPending)
            #expect(waiting.a.pendingJumpBeat == 0.25)
            try playback.core.configureMaximumOutputFrames(8192)
            try await playback.core.prepareActiveSourcesForOutput()
            #expect(try playback.core.outputSourcesAreReady())
        }
        let wait = 6000 - 512
        let early = streamed.core.renderOffline(frames: wait)
        let expectedEarly = reference.core.renderOffline(frames: wait)
        #expect(early.left == expectedEarly.left && early.right == expectedEarly.right)
        #expect(early.left.suffix(512).allSatisfy { $0 == 0 })
        #expect(streamed.core.snapshot()?.a.phase == .paused)
        let onset = streamed.core.renderOffline(frames: 256)
        let expectedOnset = reference.core.renderOffline(frames: 256)
        #expect(onset.left == expectedOnset.left && onset.right == expectedOnset.right)
        #expect(onset.left.contains { abs($0) > 0.0001 })
        let started = try #require(streamed.core.snapshot()?.a)
        #expect(started.phase == .playing && !started.jumpPending && started.performanceRate == -1)
        #expect(abs(started.sourceFrame - (end - 1 - 256 * 44100.0 / 48000.0)) < 0.00001)
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [(false, false), (true, false), (true, true)])
    @MainActor func streamedStutterPreparesEveryColumnAndWraps(settings: (queued: Bool, keylock: Bool)) async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let sequence = try #require(StutterSequence([44100..<48510, 352800..<357210, 617400..<621810]))
        for playback in [streamed, reference] {
            try playback.setKeylock(settings.keylock, deck: .a)
            if settings.queued {
                try playback.setSync(true, deck: .a)
                if settings.keylock { try playback.setMasterBPM(132) }
                await playback.flushSourcePreparations()
                try playback.play(.a)
                _ = playback.core.renderOffline(frames: 512)
            }
            try playback.perform(.touch, deck: .a, value: 44100, end: 621810, quantum: settings.queued ? 0.5 : 0,
                touchRate: 1, stutter: sequence)
            await playback.flushSourcePreparations()
            #expect(playback.core.snapshot()?.a.jumpPending == settings.queued)
            #expect(playback.core.snapshot()?.a.keylock == settings.keylock)
            if settings.keylock {
                let speed = try #require(playback.core.snapshot()?.a.speed)
                #expect(abs(speed - 1.1) < 0.000001)
            }
            if settings.queued {
                let position = try #require(playback.core.snapshot()?.a.sourceFrame)
                try playback.perform(.touch, deck: .a, value: SourceControl.superSlicerReleaseValue, enabled: false)
                await playback.flushSourcePreparations()
                let cancelled = try #require(playback.core.snapshot()?.a)
                #expect(!cancelled.jumpPending && !cancelled.touchActive && cancelled.sourceFrame == position)
                try playback.perform(.touch, deck: .a, value: 44100, end: 621810, quantum: 0.5,
                    touchRate: 1, stutter: sequence)
                await playback.flushSourcePreparations()
            }
        }
        var entered = Set<Int>()
        var signal = false
        var wrapped = false
        for _ in 0..<64 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
            signal = signal || actual.left.contains { abs($0) > 0.0001 }
            let state = try #require(streamed.core.snapshot()?.a)
            guard state.touchActive && !state.jumpPending else { continue }
            let column = try #require(sequence.slices.firstIndex { $0.contains(state.sourceFrame) })
            if column == 0 && entered.count == 3 {
                wrapped = true
                break
            }
            entered.insert(column)
        }
        #expect(wrapped && signal)
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [(false, false), (false, true), (true, false), (true, true)])
    @MainActor func playTakesOverStoppedStreamedSliceOnItsOriginalDeadline(
        options: (liftEarly: Bool, flux: Bool)
    ) async throws {
        let (streamed, reference, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let sampleRate = track.analysis.sampleRate
        let loopStart = 12 * sampleRate
        let start = loopStart + sampleRate / 2
        let wait = 6000 - 512
        for playback in [streamed, reference] {
            try playback.setSync(true, deck: .a)
            try playback.play(.a)
            _ = playback.core.renderOffline(frames: 512)
            try playback.play(.a)
            _ = playback.core.renderOffline(frames: 512)
            try playback.perform(.loop, deck: .a, value: loopStart, end: loopStart + sampleRate)
            if options.flux { try playback.perform(.flux, deck: .a) }
            await playback.flushSourcePreparations()
            try playback.dropWaveform(at: loopStart + 450, snap: false, deck: .a)
            await playback.flushSourcePreparations()
            try playback.perform(.touch, deck: .a, value: start, end: start + 768, quantum: 0.25, touchRate: -1)
            await playback.flushSourcePreparations()
            let pending = try #require(playback.core.snapshot()?.a)
            try #require(pending.jumpPending && pending.pendingJumpBeat == 0.25)
            try playback.play(.a)
            let promoted = try #require(playback.core.snapshot()?.a)
            #expect(promoted.slicePlayPromoted && promoted.jumpPending && promoted.pendingJumpBeat == pending.pendingJumpBeat)
        }
        let elapsed = options.liftEarly ? 256 : wait + 1024
        for offset in stride(from: 0, to: elapsed, by: 256) {
            let frames = min(256, elapsed - offset)
            let actual = streamed.core.renderOffline(frames: frames)
            let expected = reference.core.renderOffline(frames: frames)
            #expect(actual.left == expected.left && actual.right == expected.right)
            let silent = min(frames, max(0, wait - offset))
            #expect(actual.left.prefix(silent).allSatisfy { $0 == 0 })
        }
        for playback in [streamed, reference] {
            try playback.perform(.touch, deck: .a, value: SourceControl.superSlicerReleaseValue, enabled: false)
            await playback.flushSourcePreparations()
            let released = try #require(playback.core.snapshot()?.a)
            #expect(released.phase == .playing && !released.touchActive && !released.jumpPending)
            let corrected = loopStart + Double(512 + elapsed) * sampleRate / 48000.0
            #expect(abs(released.sourceFrame - corrected) < 0.00001)
        }
        for _ in 0..<12 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
        }
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func playingHotcuePreparesPrerollAcrossAColdBlockBoundary() async throws {
        let (streamed, resident, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            resident.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        for playback in [streamed, resident] {
            try playback.play(.a)
            _ = playback.core.renderOffline(frames: 512)
        }
        let cue = 532480.0
        try streamed.jumpToPlayingHotcue(cue, deck: .a)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        let preparing = streamed.core.renderOffline(frames: 128)
        let ongoing = resident.core.renderOffline(frames: 128)
        #expect(preparing.left == ongoing.left && preparing.right == ongoing.right)
        await streamed.flushSourcePreparations()
        try resident.jumpToPlayingHotcue(cue, deck: .a)
        await resident.flushSourcePreparations()

        for block in 0..<4 {
            let actual = streamed.core.renderOffline(frames: 128)
            let expected = resident.core.renderOffline(frames: 128)
            #expect(actual.left == expected.left && actual.right == expected.right)
            if block == 0 { #expect(streamed.core.snapshot()?.a.sourceFrame == cue) }
        }
        #expect((streamed.core.snapshot()?.a.sourceFrame ?? 0) > cue)
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func playingHotcueKeepsTheStreamedLoopTailAcrossABlockEdge() async throws {
        let (streamed, resident, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            resident.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let loopOut = 532479.0
        let loopIn = loopOut - 22050
        for playback in [streamed, resident] {
            try playback.setSync(false, deck: .a)
            await playback.flushSourcePreparations()
            try playback.perform(.loop, deck: .a, value: loopIn, end: loopOut)
            await playback.flushSourcePreparations()
            try playback.play(.a)
            _ = playback.core.renderOffline(frames: 512)
            try playback.jumpToPlayingHotcue(loopOut - 1, deck: .a)
            await playback.flushSourcePreparations()
        }
        for block in 0..<5 {
            let actual = streamed.core.renderOffline(frames: 128)
            let expected = resident.core.renderOffline(frames: 128)
            #expect(actual.left == expected.left && actual.right == expected.right)
            let snapshot = try #require(streamed.core.snapshot()?.a)
            #expect(snapshot.phase == .playing && snapshot.loopEnabled)
            if block == 2 { #expect(snapshot.sourceFrame > loopOut) }
            if block == 3 { #expect((loopIn..<loopOut).contains(snapshot.sourceFrame)) }
        }
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func playingHotcueKeepsTheQueuedStreamedStutterSequence() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let sequence = try #require(StutterSequence([132300..<136710, 441000..<445410]))
        for playback in [streamed, reference] {
            try playback.setSync(true, deck: .a)
            await playback.flushSourcePreparations()
            try playback.play(.a)
            _ = playback.core.renderOffline(frames: 512)
            try playback.perform(.touch, deck: .a, value: 132300, end: 445410, quantum: 0.25,
                touchRate: 1, stutter: sequence)
            await playback.flushSourcePreparations()
            let queued = try #require(playback.core.snapshot()?.a)
            #expect(queued.jumpPending)
            try playback.jumpToPlayingHotcue(700000, deck: .a)
            await playback.flushSourcePreparations()
            let afterPad = try #require(playback.core.snapshot()?.a)
            #expect(afterPad.sourceFrame == 132300 && afterPad.jumpPending)
            #expect(afterPad.pendingJumpBeat == queued.pendingJumpBeat && afterPad.pendingStutter == sequence)
        }
        var reachedSecond = false
        for _ in 0..<32 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
            let state = try #require(streamed.core.snapshot()?.a)
            if sequence.slices[1].contains(state.sourceFrame) {
                reachedSecond = true
                #expect(!state.jumpPending && state.touchActive)
                break
            }
        }
        #expect(reachedSecond)
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["hold", "late", "lift", "busy-lift", "cancel", "busy-cancel", "retarget", "replace"])
    @MainActor func coldWaveformSliceTakesPlayBeforeAdmission(action: String) async throws {
        let (streamed, reference, root, track, store) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let sampleRate = track.analysis.sampleRate
        try streamed.setSync(true, deck: .a)
        try streamed.play(.a)
        _ = streamed.core.renderOffline(frames: 512)
        try streamed.play(.a)
        _ = streamed.core.renderOffline(frames: 512)
        try streamed.perform(.loop, deck: .a, value: 0, end: 14 * sampleRate)
        await streamed.flushSourcePreparations()
        let selection = 12 * sampleRate
        try streamed.perform(.touch, deck: .a, value: selection, end: selection + 768, quantum: 0.25, touchRate: 1)
        _ = streamed.snapshotAndMessages()
        let pending = try #require(streamed.core.snapshot()?.a)
        try #require(streamed.hasPendingTouch(.a) && !pending.touchActive && pending.phase == .paused)
        let queueBusy = action.hasPrefix("busy-")
        if queueBusy {
            for _ in 0..<127 { try streamed.core.setMixer(.master, value: 0.5) }
        }
        try streamed.play(.a)
        #expect(streamed.playAfterStoppedPreview.contains(.a))
        let waiting = try #require(streamed.core.snapshot())
        #expect(!waiting.a.touchActive && waiting.a.sourceFrame == pending.sourceFrame)
        if !queueBusy {
            #expect(waiting.a.slicePlayPreparing && waiting.clockRunning && waiting.a.phase == .paused)
        }

        let elapsed = action == "late" ? 6500 : queueBusy ? 0 : 256
        for offset in stride(from: 0, to: elapsed, by: 256) {
            let silent = streamed.core.renderOffline(frames: min(256, elapsed - offset))
            #expect(silent.left.allSatisfy { $0 == 0 })
        }
        let target = action == "retarget" ? selection - 3 * sampleRate : selection
        switch action {
        case "lift", "busy-lift":
            try streamed.perform(.touch, deck: .a, value: SourceControl.superSlicerReleaseValue, enabled: false)
        case "cancel", "busy-cancel":
            try streamed.play(.a)
            #expect(!streamed.playAfterStoppedPreview.contains(.a))
            #expect(streamed.core.snapshot()?.a.slicePlayPreparing == false)
            #expect(streamed.core.snapshot()?.a.continuingFrame == pending.sourceFrame)
        case "retarget":
            try streamed.perform(.touch, deck: .a, value: target, end: target + 768, quantum: 0.25, touchRate: 1)
        case "replace":
            try await streamed.load(track: track, store: store, deck: .a, synced: true)
        default: break
        }
        await streamed.flushSourcePreparations()
        let settled = try #require(streamed.core.snapshot()?.a)
        #expect(!streamed.playAfterStoppedPreview.contains(.a) && !settled.slicePlayPreparing)
        switch action {
        case "lift", "busy-lift":
            #expect(settled.phase == .playing && !settled.touchActive && !settled.jumpPending)
            let returnFrame = pending.sourceFrame + Double(elapsed) * sampleRate / 48000.0
            #expect(abs(settled.sourceFrame - returnFrame) < 0.00001)
        case "replace":
            #expect(settled.phase == .ready && settled.generation != pending.generation)
            #expect(!settled.touchActive && !settled.jumpPending)
        case "cancel", "busy-cancel":
            #expect(settled.phase == .paused && settled.sourceFrame == pending.sourceFrame)
            #expect(!settled.touchActive && !settled.jumpPending)
            try streamed.perform(.touch, deck: .a, value: SourceControl.superSlicerReleaseValue, enabled: false)
            await streamed.flushSourcePreparations()
            #expect(streamed.core.snapshot()?.a.phase == .paused && streamed.core.snapshot()?.a.jumpPending == false)
        default:
            #expect(settled.slicePlayPromoted)
            #expect(settled.touchActive && settled.jumpPending && settled.sourceFrame == pending.sourceFrame)
            #expect(settled.pendingJumpFrame == target)
            #expect(settled.pendingJumpBeat == (action == "late" ? 0.5 : 0.25))
            let clock = try #require(streamed.core.snapshot())
            let remaining = settled.pendingJumpBeat - clock.masterBeat
            let wait = Int((remaining * 60 * clock.sampleRate / clock.masterBPM).rounded())
            try #require(wait > 0)
            for offset in stride(from: 0, to: wait, by: 256) {
                let silent = streamed.core.renderOffline(frames: min(256, wait - offset))
                #expect(silent.left.allSatisfy { $0 == 0 })
            }
            _ = streamed.core.renderOffline(frames: 1)
            let started = try #require(streamed.core.snapshot()?.a)
            #expect(started.phase == .playing && !started.jumpPending)
            #expect(abs(started.sourceFrame - (target + sampleRate / clock.sampleRate)) < 0.00001)
        }
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["hold", "lift", "busy-lift", "cancel", "busy-cancel", "retarget", "replace"])
    @MainActor func coldOrdinaryFreezeKeepsPlayWithThePreparedSource(action: String) async throws {
        let (streamed, reference, root, track, store) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let sampleRate = track.analysis.sampleRate
        for controller in [streamed, reference] {
            try controller.play(.a)
            _ = controller.core.renderOffline(frames: 512)
            try controller.play(.a)
            _ = controller.core.renderOffline(frames: 512)
        }
        let initial = try #require(streamed.core.snapshot()?.a)
        let selection = 12 * sampleRate
        try streamed.perform(.touch, deck: .a, value: selection + 4, quantum: 1, freezeSubdivision: 0.25)
        _ = streamed.snapshotAndMessages()
        try #require(streamed.hasPendingTouch(.a) && streamed.core.snapshot()?.a.touchActive == false)
        if action.hasPrefix("busy-") {
            for _ in 0..<127 { try streamed.core.setMixer(.master, value: 0.5) }
        }
        try streamed.play(.a)
        #expect(streamed.playAfterStoppedPreview.contains(.a))
        switch action {
        case "lift", "busy-lift":
            try streamed.perform(.touch, deck: .a, value: SourceControl.superSlicerReleaseValue, enabled: false)
        case "cancel", "busy-cancel":
            try streamed.play(.a)
        case "retarget":
            try streamed.perform(.touch, deck: .a, value: 13 * sampleRate + 4, quantum: 1, freezeSubdivision: 0.25)
        case "replace":
            try await streamed.load(track: track, store: store, deck: .a, synced: true)
        default: break
        }
        await streamed.flushSourcePreparations()
        let settled = try #require(streamed.core.snapshot()?.a)
        #expect(!streamed.playAfterStoppedPreview.contains(.a) && !settled.slicePlayPreparing)
        #expect(!settled.touchActive && !settled.loopEnabled && !settled.jumpPending)
        switch action {
        case "replace":
            #expect(settled.phase == .ready && settled.generation != initial.generation)
        case "cancel", "busy-cancel":
            #expect(settled.phase == .paused && settled.sourceFrame == initial.sourceFrame)
        default:
            let start = action == "retarget" ? 13 * sampleRate : selection
            #expect(settled.phase == .playing && settled.sourceFrame == start)
            if action == "busy-lift" { try reference.setMixer(.master, value: 0.5) }
            try reference.perform(.touch, deck: .a, value: start, quantum: 1, freezeSubdivision: 0.25)
            try reference.play(.a)
            for _ in 0..<16 {
                let output = streamed.core.renderOffline(frames: 512)
                let expected = reference.core.renderOffline(frames: 512)
                #expect(output.left == expected.left && output.right == expected.right)
                #expect(streamed.core.snapshot()?.a.sourceFrame == reference.core.snapshot()?.a.sourceFrame)
            }
        }
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["old-lift", "new-lift", "play"])
    @MainActor func coldOrdinaryFreezeRegionReplacesAnEarlierQueue(action: String) async throws {
        let (streamed, reference, root, track, store) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let sampleRate = track.analysis.sampleRate
        let generation = try #require(reference.generations[.a])
        let peer = try #require(reference.core.asset(generation: generation))
        for controller in [streamed, reference] {
            try await controller.load(track: track, store: store, deck: .b, preparedAsset: peer, synced: true)
            try controller.setSync(true, deck: .a)
            try controller.play(.b)
            _ = controller.core.renderOffline(frames: 512)
        }
        let model = try ReplicaModel(root: root, playback: streamed, automaticTraktorSources: [])
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        model.performance.quantize = 1
        model.refreshPlayback()
        model.toggleFreeze(deck: .a)
        model.viewport[.a] = 6 * sampleRate
        let session = WaveformGestureSession()
        let old = SurfacePoint(id: 1, x: 0.06, y: 0.5)
        let new = SurfacePoint(id: 2, x: 0.94, y: 0.5)
        func send(_ phase: SurfaceEvent.Phase, _ points: [SurfacePoint], _ id: Int) {
            let end: Set<Int> = phase == .ended ? [id] : []
            session.handle(.init(phase: phase, points: points, ending: end, changed: [id]),
                           model: model, deck: .a, span: 12 * sampleRate, superSlicerEnabled: false)
        }
        send(.began, [old], 1)
        try #require(streamed.core.snapshot()?.a.targetBeat == 1)
        send(.began, [old, new], 2)
        _ = streamed.snapshotAndMessages()
        try #require(streamed.hasPendingTouch(.a))
        #expect(streamed.core.snapshot()?.a.phase == .paused)
        if action == "play" { model.pressPlay(deck: .a, vinylStop: false) }
        let lifted = action == "old-lift" ? old : new
        let remaining = action == "old-lift" ? new : old
        send(.ended, [old, new], lifted.id)
        for _ in 0..<50 {
            // Cross the old deadline while the main actor still owns this test turn.
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
        }
        await streamed.flushSourcePreparations()
        let result = try #require(streamed.core.snapshot()?.a)
        let start = 10.5 * sampleRate
        if action == "new-lift" {
            #expect(result.phase == .paused && result.sourceFrame == 0 && !result.touchActive)
        } else {
            #expect(result.phase == .playing && result.sourceFrame == start)
            #expect(result.touchActive == (action == "old-lift"))
            try reference.perform(.touch, deck: .a, value: start, freezeSubdivision: 1)
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
        }
        send(.ended, [remaining], remaining.id)
        #expect(streamed.core.snapshot()?.a.phase == (action == "play" ? .playing : .paused))
        #expect(!streamed.core.streamingSummary().continuityFailed)
        await model.finishForShutdown()
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["lift", "late", "retarget", "stop", "busy-stop", "replace"])
    @MainActor func coldOrdinaryFreezeRetargetRetainsQueuedPlay(action: String) async throws {
        let (streamed, reference, root, track, store) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let sampleRate = track.analysis.sampleRate
        let generation = try #require(reference.generations[.a])
        let peer = try #require(reference.core.asset(generation: generation))
        for controller in [streamed, reference] {
            try await controller.load(track: track, store: store, deck: .b, preparedAsset: peer, synced: true)
            try controller.setSync(true, deck: .a)
            try controller.play(.b)
            _ = controller.core.renderOffline(frames: 512)
        }
        let originalGeneration = try #require(streamed.generations[.a])
        try streamed.perform(.touch, deck: .a, value: 0, quantum: 4, freezeSubdivision: 1)
        try #require(streamed.core.snapshot()?.a.targetBeat == 4)
        try streamed.play(.a)
        try #require(streamed.core.snapshot()?.a.ordinaryFreezePlayPending == true)

        var selection = 10.5 * sampleRate
        try streamed.perform(.touch, deck: .a, value: selection, quantum: 4, freezeSubdivision: 1,
                             retargetFreeze: true)
        let waiting = try #require(streamed.core.snapshot()?.a)
        try #require(waiting.phase == .paused && waiting.slicePlayPreparing && waiting.ordinaryFreezePlayPending)
        #expect(waiting.targetBeat == nil && waiting.sourceFrame == 0)
        try streamed.perform(.touch, deck: .a, value: SourceControl.superSlicerReleaseValue, enabled: false)
        #expect(streamed.hasPendingTouch(.a))
        #expect(streamed.core.snapshot()?.a.slicePlayPreparing == true)

        func compareAudio(frames: Int) {
            for offset in stride(from: 0, to: frames, by: 512) {
                let count = min(512, frames - offset)
                let actual = streamed.core.renderOffline(frames: count)
                let expected = reference.core.renderOffline(frames: count)
                #expect(actual.left == expected.left && actual.right == expected.right)
            }
        }
        if action == "stop" || action == "busy-stop" {
            if action == "busy-stop" {
                for _ in 0..<127 { try streamed.core.setMixer(.master, value: 0.5) }
                try reference.setMixer(.master, value: 0.5)
            }
            try streamed.play(.a)
        } else if action == "replace" {
            try await streamed.load(track: track, store: store, deck: .a, synced: true)
        } else if action == "retarget" {
            selection = 12 * sampleRate
            try streamed.perform(.touch, deck: .a, value: selection, quantum: 4, freezeSubdivision: 1)
        } else if action == "late" {
            // Wait past both the discarded start and the replacement's first matching phase.
            compareAudio(frames: 98_304)
        }
        await streamed.flushSourcePreparations()
        let settled = try #require(streamed.core.snapshot())
        #expect(!settled.a.slicePlayPreparing && !settled.a.touchActive && !settled.a.jumpPending)
        #expect(streamed.playAfterStoppedPreview.isEmpty)
        if action == "replace" {
            #expect(settled.a.phase == .ready && settled.a.generation != originalGeneration)
        } else if action == "stop" || action == "busy-stop" {
            #expect(settled.a.phase == .paused && settled.a.sourceFrame == 0)
            compareAudio(frames: 98_304)
        } else {
            let target = action == "late" ? 5.0 : action == "retarget" ? 4.0 : 1.0
            #expect(settled.a.phase == .queued && settled.a.sourceFrame == selection)
            #expect(settled.a.targetBeat == target)
            try reference.perform(.touch, deck: .a, value: selection, quantum: 4, freezeSubdivision: 1)
            try reference.play(.a)
            let wait = Int(((target - settled.masterBeat) * 24_000).rounded())
            try #require(wait > 0)
            compareAudio(frames: wait)
            #expect(streamed.core.snapshot()?.a.phase == .queued)
            compareAudio(frames: 512)
            #expect(streamed.core.snapshot()?.a.phase == .playing)
            #expect(streamed.core.snapshot()?.a.sourceFrame == reference.core.snapshot()?.a.sourceFrame)
        }
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func coldSavedLoopRecallMatchesLegacyAcrossItsWrap() async throws {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.recallCue(.init(frame: 12 * 44100, loopEnd: 14 * 44100), deck: .a, quantum: 1)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.core.snapshot()?.a.phase == .ready)
        await streamed.flushSourcePreparations()
        try reference.perform(.loop, deck: .a, value: 12 * 44100, end: 14 * 44100, quantum: 1)
        try reference.play(.a)
        for _ in 0..<200 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            let matches = actual.left == expected.left && actual.right == expected.right
            #expect(matches)
            if !matches { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(streamed.core.snapshot()?.a.loopEnabled == true)
        #expect(streamed.core.snapshot()?.a.sourceFrame == reference.core.snapshot()?.a.sourceFrame)
        #expect(streamed.sourcePreparationFailures == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }
    @Test(.timeLimit(.minutes(1)), arguments: ["mode", "grid", "freeze"]) @MainActor
    func contextChangesCancelColdAuditionsBeforeTheyStart(_ change: String) async throws {
        let (streamed, reference, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.setMasterBPM(180)
        try reference.setMasterBPM(180)
        try streamed.play(.a)
        try reference.play(.a)
        for _ in 0..<32 {
            _ = streamed.core.renderOffline(frames: 512)
            _ = reference.core.renderOffline(frames: 512)
        }
        let model = try ReplicaModel(root: root, playback: streamed)
        model.library.tracks = [track]
        model.loaded[.a] = track.id
        model.frozen.insert(.a)
        model.superSlicerFamilies[.a] = .turntablism
        model.viewport[.a] = 12 * 44100
        model.performance.slicerQuantize = false
        model.refreshPlayback()
        let session = WaveformGestureSession()
        let point = SurfacePoint(id: 1, x: 0.55, y: 0.8)
        session.handle(.init(phase: .began, points: [point], ending: []), model: model, deck: .a, span: 8 * 44100)
        #expect(streamed.preparingSourceDecks.contains(.a))
        #expect(model.playbackSnapshot?.a.touchActive == false)
        switch change {
        case "mode": model.selectSuperSlicerFamily(.pitch, deck: .a)
        case "grid": model.toggleGridEditing(deck: .a)
        default: model.toggleFreeze(deck: .a)
        }
        await streamed.flushSourcePreparations()
        session.handle(.init(phase: .ended, points: [point], ending: [1]), model: model, deck: .a, span: 8 * 44100)
        for _ in 0..<16 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            let matches = actual.left == expected.left && actual.right == expected.right
            #expect(matches)
            if !matches { break }
        }
        #expect(streamed.core.snapshot()?.a.touchActive == false)
        #expect(streamed.preparingSourceDecks.isEmpty)
        #expect(streamed.sourcePreparationFailures == 0)
    }
    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func coldSavedLoopCanRestartAnEndedTrackWithoutAnOldFluxReturn(_ flux: Bool) async throws {
        let (streamed, reference, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.perform(.flux, deck: .a, enabled: flux)
        try streamed.play(.a)
        await streamed.flushSourcePreparations()
        try #require(streamed.core.snapshot()?.a.phase == .playing)
        try streamed.dropWaveform(at: Double(track.analysis.frameCount - 256), snap: false, deck: .a)
        await streamed.flushSourcePreparations()
        _ = streamed.core.renderOffline(frames: 512)
        _ = streamed.snapshotAndMessages()
        try #require(streamed.core.snapshot()?.a.phase == .ended)
        #expect(streamed.core.snapshot()?.clockRunning == false)
        let start = 6.0 * 44100
        let end = 8.0 * 44100
        let ended = try #require(streamed.core.snapshot())
        for loopEnd in [Optional<Double>.none, Optional(end)] {
            let control = SourceControl.cueRecall(.a, ended.a.generation, frame: start, loopEnd: loopEnd, quantum: 1)
            let targets = control.preparationTargets(
                snapshot: ended, deck: .a, frames: UInt64(track.analysis.frameCount))
            #expect(!targets.isEmpty && targets.allSatisfy { $0.continuingPosition == start })
        }
        try streamed.recallCue(.init(frame: start, loopEnd: end), deck: .a, quantum: 1)
        _ = streamed.snapshotAndMessages()
        #expect(streamed.preparingSourceDecks.contains(.a))
        #expect(streamed.core.snapshot()?.a.phase == .ended)
        #expect(streamed.core.snapshot()?.a.sourceFrame == Double(track.analysis.frameCount))
        await streamed.flushSourcePreparations()
        let recalled = try #require(streamed.core.snapshot())
        #expect(recalled.a.phase == .playing && recalled.clockRunning)
        #expect(recalled.a.sourceFrame == start && recalled.a.continuingFrame == start)
        #expect(recalled.a.loopEnabled && recalled.a.loopStart == start && recalled.a.loopEnd == end)
        let audio = streamed.core.renderOffline(frames: 512)
        #expect(audio.left.contains { abs($0) > 0.00001 })
        let looped = try #require(streamed.core.snapshot()?.a)
        try streamed.perform(.loop, deck: .a, enabled: false)
        await streamed.flushSourcePreparations()
        let resumed = try #require(streamed.core.snapshot()?.a)
        #expect(resumed.phase == .playing && !resumed.loopEnabled)
        if flux {
            #expect(abs(resumed.sourceFrame - looped.continuingFrame) < 0.000001)
        } else {
            #expect(resumed.sourceFrame == looped.sourceFrame)
        }
        #expect(resumed.sourceFrame >= start && resumed.sourceFrame < end)
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func playRestartsEndedStreamAfterPreparingTheBeginning() async throws {
        let (streamed, reference, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.perform(.jump, deck: .a, value: Double(track.analysis.frameCount - 256))
        await streamed.flushSourcePreparations()
        try streamed.play(.a)
        _ = streamed.core.renderOffline(frames: 512)
        _ = streamed.snapshotAndMessages()
        let ended = try #require(streamed.core.snapshot())
        #expect(ended.a.phase == .ended)
        let targets = SourceControl.play(.a, ended.a.generation).preparationTargets(
            snapshot: ended, deck: .a, frames: UInt64(track.analysis.frameCount))
        #expect(!targets.isEmpty && targets.allSatisfy { $0.position == 0 && $0.continuingPosition == 0 })
        try streamed.play(.a)
        await streamed.flushSourcePreparations()
        #expect(streamed.core.snapshot()?.a.phase == .playing)
        let audio = streamed.core.renderOffline(frames: 1024)
        #expect(audio.left.contains { abs($0) > 0.00001 })
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func convertedAndLargeHostBuffersMatchTheReferenceWithoutGrowingThePool()
        async throws
    {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let samples = (0..<32768).flatMap { _ in [Float(0.2), Float(-0.1)] }
        let file = root.appendingPathComponent("large-host-buffer.pcm")
        try samples.withUnsafeBytes { try Data($0).write(to: file) }
        let asset = try PCMAsset(streamedFile: file, frames: 32768, sampleRate: 48000)
        let streamed = try SampleTransport()
        let reference = try SampleTransport()
        try streamed.configureMaximumOutputFrames(16384)
        let generation = try streamed.reserveLoad(asset, deck: .a, grid: nil)
        let ticket = try await asset.prepareSource(.init(position: 0), generation: generation)
        try streamed.submitPreparedLoad(generation: generation, preparationTicket: ticket)
        #expect(streamed.processControlsWhileIdle())
        _ = streamed.acknowledgements()
        let original = try reference.load(PCMAsset(interleavedStereo: samples, sampleRate: 48000), deck: .a, grid: nil)
        try streamed.play(deck: .a, generation: generation)
        try reference.play(deck: .a, generation: original)
        var total = 0
        for count in [8917, 16384] {
            let actual = streamed.renderOffline(frames: count)
            let expected = reference.renderOffline(frames: count)
            #expect(actual.left == expected.left && actual.right == expected.right)
            #expect(actual.left.last == 0.1 && actual.right.last == -0.05)
            total += count
            #expect(streamed.snapshot()?.outputFrame == UInt64(total))
            #expect(streamed.snapshot()?.a.sourceFrame == Double(total))
        }
        #expect(streamed.streamingSummary().allocatedPCMBytes == PCMStreamingLimits.assetPCMBytes)
        #expect(!streamed.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func nativeSplitCallbackRejectsUnpreparedSizeAndResumesBothBusesAtTheSameFrame() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let streamed = try SampleTransport(sampleRate: 48_000, outputGain: 1)
        let control = try SampleTransport(sampleRate: 48_000, outputGain: 1)
        try streamed.configureMaximumOutputFrames(4096)
        let frames = 32_768
        for deck in DeckID.primary {
            let stereo: [Float] = deck == .a ? [0.2, 0] : [0, -0.1]
            let samples = Array(repeating: stereo, count: frames).flatMap { $0 }
            let file = root.appendingPathComponent(deck.rawValue)
            try samples.withUnsafeBytes { try Data($0).write(to: file) }
            let asset = try PCMAsset(streamedFile: file, frames: UInt64(frames), sampleRate: 48_000)
            let generation = try streamed.reserveLoad(asset, deck: deck, grid: nil, synced: false)
            let ticket = try await asset.prepareSource(.init(position: 0), generation: generation)
            try streamed.submitPreparedLoad(generation: generation, preparationTicket: ticket)
            try #require(streamed.processControlsWhileIdle())
            let resident = try control.load(
                PCMAsset(interleavedStereo: samples, sampleRate: 48_000), deck: deck, grid: nil, synced: false)
            try streamed.play(deck: deck, generation: generation)
            try control.play(deck: deck, generation: resident)
        }
        for transport in [streamed, control] {
            try transport.setMixer(.crossfader, value: 0)
            try transport.setMixer(.cueBlend, value: 0)
            try transport.setMixer(.monitor, value: 1)
            try transport.setMixer(.cue, value: 1, deck: .b)
        }
        let warm = streamed.renderBusesOffline(frames: 128)
        let reference = control.renderBusesOffline(frames: 128)
        #expect(warm.left == reference.left && warm.cueRight == reference.cueRight)
        let before = try #require(streamed.snapshot())
        let reserved = streamed.streamingSummary().allocatedPCMBytes

        let ownership = streamed.nativeAudioRenderOwnership(metrics: nil)
        let native = try #require(TDJNativeAudioSource(
            channels: 4, core: ownership.engineHandle, recording: ownership.recordingHandle, metrics: nil,
            traceThreadCPU: false, validationSilence: false, keepAlive: ownership))
        let callbackFrames = 8192
        let buffers = AudioBufferList.allocate(maximumBuffers: 4)
        buffers.unsafeMutablePointer.pointee.mNumberBuffers = 4
        let pcm = (0..<4).map { _ in UnsafeMutablePointer<Float>.allocate(capacity: callbackFrames) }
        defer {
            for channel in pcm { channel.deallocate() }
            buffers.unsafeMutablePointer.deallocate()
        }
        for index in pcm.indices {
            pcm[index].initialize(repeating: 0.5, count: callbackFrames)
            buffers[index] = AudioBuffer(
                mNumberChannels: 1, mDataByteSize: UInt32(callbackFrames * MemoryLayout<Float>.stride),
                mData: UnsafeMutableRawPointer(pcm[index]))
        }
        var timestamp = AudioTimeStamp()
        var silence: ObjCBool = false
        let render = native.renderBlock
        #expect(render(&silence, &timestamp, UInt32(callbackFrames), buffers.unsafeMutablePointer) == noErr)
        #expect(silence.boolValue)
        #expect(pcm.allSatisfy { UnsafeBufferPointer(start: $0, count: callbackFrames).allSatisfy { $0 == 0 } })
        #expect(streamed.snapshot()?.outputFrame == before.outputFrame)
        #expect(streamed.snapshot()?.a.sourceFrame == before.a.sourceFrame)
        #expect(streamed.snapshot()?.b.sourceFrame == before.b.sourceFrame)

        try streamed.configureMaximumOutputFrames(UInt32(callbackFrames))
        try await streamed.prepareActiveSourcesForOutput()
        #expect(try streamed.outputSourcesAreReady())
        #expect(render(&silence, &timestamp, UInt32(callbackFrames), buffers.unsafeMutablePointer) == noErr)
        #expect(!silence.boolValue)
        let expected = control.renderBusesOffline(frames: callbackFrames)
        let actual = pcm.map { Array(UnsafeBufferPointer(start: $0, count: callbackFrames)) }
        #expect(actual == [expected.left, expected.right, expected.cueLeft, expected.cueRight])
        #expect(actual[0].allSatisfy { $0 > 0 } && actual[3].allSatisfy { $0 < 0 })
        #expect(actual[1].allSatisfy { $0 == 0 } && actual[2].allSatisfy { $0 == 0 })
        #expect(streamed.snapshot()?.outputFrame == before.outputFrame + UInt64(callbackFrames))
        #expect(streamed.snapshot()?.a.sourceFrame == before.a.sourceFrame + Double(callbackFrames))
        #expect(streamed.snapshot()?.b.sourceFrame == before.b.sourceFrame + Double(callbackFrames))
        #expect(streamed.streamingSummary().allocatedPCMBytes == reserved)
        #expect(!streamed.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func oversizedPerformanceProfileReportsOnceWithoutStartingPreparation()
        async throws
    {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try WorkspaceStore(root: root)
        let file = store.mediaDirectory.appendingPathComponent("capacity.wav")
        let frames: Int64 = 384000 * 8
        let bytes = UInt32(frames * 4)
        var header = Data("RIFF".utf8)
        func word(_ value: UInt16) {
            var value = value.littleEndian
            withUnsafeBytes(of: &value) { header.append(contentsOf: $0) }
        }
        func long(_ value: UInt32) {
            var value = value.littleEndian
            withUnsafeBytes(of: &value) { header.append(contentsOf: $0) }
        }
        long(bytes + 36)
        header.append(Data("WAVEfmt ".utf8))
        long(16)
        word(1)
        word(2)
        long(384000)
        long(384000 * 4)
        word(4)
        word(16)
        header.append(Data("data".utf8))
        long(bytes)
        try header.write(to: file)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seek(toOffset: 44)
        let samples = (0..<65536).map { Int16($0.isMultiple(of: 2) ? 6554 : -6554).littleEndian }
        let chunk = samples.withUnsafeBytes { Data($0) }
        for _ in 0..<12 { try handle.write(contentsOf: chunk) }
        try handle.truncate(atOffset: UInt64(bytes) + 44)
        try handle.close()
        let analysis = AudioAnalysis(
            implementation: "capacity-fixture", configurationID: "fixture",
            contentSHA256: try AudioAnalyzer.sha256(url: file), sampleRate: 384000, frameCount: frames, channelCount: 2,
            waveformFramesPerBin: 3840, waveform: [], bpm: 15, beatAnchorFrame: 0, tempoConfidence: 1, key: nil,
            keyConfidence: 0, chroma: [], timbre: [])
        let track = try Track(title: "Capacity fixture", mediaFilename: "capacity.wav", analysis: analysis)
        let playback = try PlaybackController(offline: true, streamingPlayback: true)
        defer {
            playback.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try playback.core.configureMaximumOutputFrames(8917)
        try await playback.load(track: track, store: store, deck: .a)
        try playback.setMasterBPM(120)
        await playback.flushSourcePreparations()
        try playback.play(.a)
        _ = playback.core.renderOffline(frames: 512)
        try playback.perform(.flux, deck: .a, enabled: true)
        _ = playback.snapshotAndMessages()
        let before = try #require(playback.core.snapshot())
        let requests = playback.sourcePreparationRequests
        try playback.perform(.touch, deck: .a, value: before.a.sourceFrame, touchRate: 2)
        let (_, messages) = playback.snapshotAndMessages()
        #expect(messages.compactMap(\.error) == [.playbackCapacity])
        #expect(playback.preparingSourceDecks.isEmpty && playback.sourcePreparationRequests == requests)
        #expect(playback.core.snapshot()?.a.sourceFrame == before.a.sourceFrame)
        #expect(playback.core.snapshot()?.a.performanceRate == 1 && playback.core.snapshot()?.a.touchActive == false)
        let audio = playback.core.renderOffline(frames: 512)
        #expect(audio.left.allSatisfy(\.isFinite) && audio.right.allSatisfy(\.isFinite))
        #expect(playback.core.snapshot()?.a.phase == .playing)
        #expect(try #require(playback.core.snapshot()?.a.sourceFrame) > before.a.sourceFrame)
        #expect(playback.sourcePreparationFailures == 0 && !playback.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [UInt32(8917), UInt32(16384)]) @MainActor
    func initialKeylockLoadUsesTheKnownHostBufferBound(_ maximum: UInt32) async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(FileManager.default.createFile(atPath: file.path, contents: nil))
        defer { try? FileManager.default.removeItem(at: file) }
        let handle = try FileHandle(forWritingTo: file)
        let frames: UInt64 = 48000 * 90
        try handle.truncate(atOffset: frames * 8)
        try handle.close()
        let asset = try PCMAsset(streamedFile: file, frames: frames, sampleRate: 48000, maximumOutputFrames: maximum)
        let core = try SampleTransport()
        try core.configureMaximumOutputFrames(maximum)
        try core.setMasterBPM(120)
        core.processControlsWhileIdle()
        let generation = try core.reserveLoad(
            asset, deck: .a, grid: BeatGrid(bpm: 15, anchorFrame: 0, sampleRate: 48000), keylock: true)
        let ticket = try await asset.prepareSource(.init(position: 0, speed: 8, keylock: true), generation: generation)
        try core.submitPreparedLoad(generation: generation, preparationTicket: ticket)
        core.processControlsWhileIdle()
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
        #expect(core.snapshot()?.a.phase == .ready && core.snapshot()?.a.generation == generation)
        #expect(!core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [UInt32(8917), UInt32(16384)]) @MainActor
    func resumedLargeBufferPreparesActiveCoverageBeforeRendering(_ maximum: UInt32) async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(FileManager.default.createFile(atPath: file.path, contents: nil))
        defer { try? FileManager.default.removeItem(at: file) }
        let handle = try FileHandle(forWritingTo: file)
        let frames: UInt64 = 48000 * 90
        try handle.truncate(atOffset: frames * 8)
        try handle.close()
        let asset = try PCMAsset(streamedFile: file, frames: frames, sampleRate: 48000)
        let core = try SampleTransport()
        try core.setMasterBPM(120)
        core.processControlsWhileIdle()
        let generation = try core.reserveLoad(
            asset, deck: .a, grid: BeatGrid(bpm: 15, anchorFrame: 0, sampleRate: 48000), sourceFrame: 480000)
        let ticket = try await asset.prepareSource(
            .init(position: 480000, speed: 8, performanceRate: 4), generation: generation)
        try core.submitPreparedLoad(generation: generation, preparationTicket: ticket)
        core.processControlsWhileIdle()
        try core.submit(.performance(.rate, .a, generation, value: 4, end: 0, enabled: true, quantum: 0))
        try core.play(deck: .a, generation: generation)
        core.processControlsWhileIdle()
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
        #expect(core.snapshot()?.a.speed == 8 && core.snapshot()?.a.performanceRate == 4)
        try core.configureMaximumOutputFrames(maximum)
        #expect(try !core.outputSourcesAreReady())
        let before = core.snapshot()
        try await core.prepareActiveSourcesForOutput()
        #expect(try core.outputSourcesAreReady())
        #expect(core.snapshot() == before)
        _ = core.renderOffline(frames: Int(maximum))
        #expect(!core.streamingSummary().continuityFailed)
        #expect(core.snapshot()?.a.sourceFrame == 480000 + Double(maximum) * 32)
        #expect(core.streamingSummary().allocatedPCMBytes == PCMStreamingLimits.assetPCMBytes)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func resumedSharedAssetPreparesBothDecksAsOneCoverageRequest()
        async throws
    {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(FileManager.default.createFile(atPath: file.path, contents: nil))
        defer { try? FileManager.default.removeItem(at: file) }
        let handle = try FileHandle(forWritingTo: file)
        let frames: UInt64 = 48000 * 90
        try handle.truncate(atOffset: frames * 8)
        try handle.close()
        let asset = try PCMAsset(streamedFile: file, frames: frames, sampleRate: 48000)
        let core = try SampleTransport()
        for (deck, position) in [(DeckID.a, 480000.0), (DeckID.b, 2400000.0)] {
            let generation = try core.reserveLoad(asset, deck: deck, grid: nil, sourceFrame: position, synced: false)
            let ticket = try await asset.prepareSources([.init(position: position)], generation: generation) {
                #expect(core.processControlsWhileIdle())
            }
            try core.submitPreparedLoad(generation: generation, preparationTicket: ticket)
            core.processControlsWhileIdle()
            _ = core.acknowledgements()
            try core.play(deck: deck, generation: generation)
            core.processControlsWhileIdle()
        }
        #expect(core.acknowledgements().allSatisfy { $0.error == nil })
        try core.configureMaximumOutputFrames(16384)
        let before = try #require(core.snapshot())
        try await core.prepareActiveSourcesForOutput()
        #expect(core.snapshot() == before)
        _ = core.renderOffline(frames: 16384)
        #expect(core.snapshot()?.a.sourceFrame == before.a.sourceFrame + 16384)
        #expect(core.snapshot()?.b.sourceFrame == before.b.sourceFrame + 16384)
        #expect(!core.streamingSummary().continuityFailed)
        #expect(core.streamingSummary().allocatedPCMBytes == PCMStreamingLimits.assetPCMBytes)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func resumedActiveDeckWaitsForAdoptionWhenASharedDeckIsInactive()
        async throws
    {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(FileManager.default.createFile(atPath: file.path, contents: nil))
        defer { try? FileManager.default.removeItem(at: file) }
        let handle = try FileHandle(forWritingTo: file)
        let frames: UInt64 = 48000 * 90
        try handle.truncate(atOffset: frames * 8)
        try handle.close()
        let asset = try PCMAsset(streamedFile: file, frames: frames, sampleRate: 48000)
        let core = try SampleTransport()
        try core.setMasterBPM(120)
        core.processControlsWhileIdle()
        for (deck, position) in [(DeckID.a, 480000.0), (DeckID.b, 2400000.0)] {
            let generation = try core.reserveLoad(
                asset, deck: deck, grid: BeatGrid(bpm: 15, anchorFrame: 0, sampleRate: 48000), sourceFrame: position)
            let ticket = try await asset.prepareSources(
                [.init(position: position, speed: 8, performanceRate: 4)], generation: generation
            ) { #expect(core.processControlsWhileIdle()) }
            try core.submitPreparedLoad(generation: generation, preparationTicket: ticket)
            core.processControlsWhileIdle()
            try core.submit(.performance(.rate, deck, generation, value: 4, end: 0, enabled: true, quantum: 0))
            if deck == .a { try core.play(deck: deck, generation: generation) }
            core.processControlsWhileIdle()
            #expect(core.acknowledgements().allSatisfy { $0.error == nil })
        }
        try core.configureMaximumOutputFrames(16384)
        #expect(try !core.outputSourcesAreReady())
        let before = try #require(core.snapshot())
        #expect(before.a.phase == .playing && before.b.phase == .ready)
        try await core.prepareActiveSourcesForOutput()
        #expect(try core.outputSourcesAreReady())
        #expect(core.snapshot() == before)
        _ = core.renderOffline(frames: 16384)
        #expect(core.snapshot()?.a.sourceFrame == before.a.sourceFrame + 16384 * 32)
        #expect(core.snapshot()?.b.sourceFrame == before.b.sourceFrame && core.snapshot()?.b.phase == .ready)
        #expect(!core.streamingSummary().continuityFailed)
        #expect(core.streamingSummary().allocatedPCMBytes == PCMStreamingLimits.assetPCMBytes)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func fourHourSparsePCMCacheUsesOneFixedPool() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("four-hour.pcm")
        #expect(FileManager.default.createFile(atPath: file.path, contents: nil))
        let handle = try FileHandle(forWritingTo: file)
        let frames: UInt64 = 4 * 60 * 60 * 48000
        try handle.truncate(atOffset: frames * 8)
        try handle.seek(toOffset: 0)
        let samples = [Float](repeating: 0.2, count: 8192 * 2)
        try samples.withUnsafeBytes { try handle.write(contentsOf: Data($0)) }
        try handle.close()
        #expect(frames * 8 > 4 * 1024 * 1024 * 1024)
        let asset = try PCMAsset(streamedFile: file, frames: frames, sampleRate: 48000)
        let core = try SampleTransport()
        let generation = try core.reserveLoad(asset, deck: .a, grid: nil)
        let ticket = try await asset.prepareSource(.init(position: 0), generation: generation)
        try core.submitPreparedLoad(generation: generation, preparationTicket: ticket)
        #expect(core.processControlsWhileIdle())
        _ = core.acknowledgements()
        try core.play(deck: .a, generation: generation)
        let output = core.renderOffline(frames: 512)
        #expect(output.left.first == 0)
        #expect(output.left.allSatisfy { $0.isFinite && $0 >= 0 })
        #expect(output.left.dropFirst(96).allSatisfy { $0 > 0.001 })
        let summary = core.streamingSummary()
        #expect(summary.activeAssets == 1)
        #expect(summary.allocatedPCMBytes == PCMStreamingLimits.assetPCMBytes)
        #expect(summary.bytesRead < 16 * 1024 * 1024)
        #expect(!summary.continuityFailed)
    }
    @Test(.timeLimit(.minutes(1))) @MainActor func streamedSyncRestorationAfterAQuantisedJumpKeepsSamplesAndTheClock()
        async throws
    {
        let (streamed, reference, root, _, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        try streamed.play(.a)
        try reference.play(.a)
        let initialStream = streamed.core.renderOffline(frames: 512)
        let initialReference = reference.core.renderOffline(frames: 512)
        #expect(initialStream.left == initialReference.left && initialStream.right == initialReference.right)
        #expect(streamed.core.snapshot()?.outputFrame == reference.core.snapshot()?.outputFrame)
        let running = try #require(streamed.core.snapshot())
        let grid = try #require(running.a.grid)
        let aligned = try #require(
            grid.nearestPhaseAlignedFrame(to: 3 * 44100, masterBeat: running.masterBeat, within: 0..<705600))
        for controller in [streamed, reference] {
            try controller.perform(.jump, deck: .a, value: aligned + grid.framesPerBeat * 0.25)
            await controller.flushSourcePreparations()
            _ = controller.snapshotAndMessages()
        }
        let before = try #require(streamed.core.snapshot())
        #expect(!before.syncNeedsAlignment(.a))
        #expect(abs(before.a.sourceFrame - aligned) < 0.000001)
        let targets = SourceControl.restoreSync(.a, before.a.generation).preparationTargets(
            snapshot: before, deck: .a, frames: 705600)
        #expect(targets.first?.position == aligned)
        for controller in [streamed, reference] {
            try controller.restoreSync(deck: .a)
            await controller.flushSourcePreparations()
            _ = controller.snapshotAndMessages()
        }
        let restored = try #require(streamed.core.snapshot())
        #expect(restored.outputFrame == reference.core.snapshot()?.outputFrame)
        #expect(restored.a.sourceFrame == reference.core.snapshot()?.a.sourceFrame)
        #expect(restored.a.synced && !restored.syncNeedsAlignment(.a))
        #expect(abs(restored.a.sourceFrame - aligned) < 0.000001)
        #expect(restored.outputFrame == before.outputFrame && restored.masterBeat == before.masterBeat)
        var hadSignal = false
        for _ in 0..<16 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left && actual.right == expected.right)
            hadSignal =
                hadSignal || actual.left.contains { abs($0) > 0.0001 } || actual.right.contains { abs($0) > 0.0001 }
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(hadSignal)
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

}

extension StreamedPlaybackIntegrationTests {
    @Test(.timeLimit(.minutes(1)), arguments: [false, true], [false, true])
    @MainActor func streamedClockTakeoverKeepsTheIndependentCue(keylock: Bool, looped: Bool) async throws {
        let (streamed, resident, root, track, store) = try await fixture(bpm: 24)
        defer {
            streamed.stopAudio()
            resident.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let rate = 44_100.0
        let grid = try BeatGrid(bpm: 24, anchorFrame: 0, sampleRate: rate)
        let cue = try PCMAsset(
            interleavedStereo: Array(repeating: [Float(0), -0.2], count: 8 * 44_100).flatMap { $0 },
            sampleRate: rate)
        let frames = UInt64(track.analysis.frameCount)
        let samples: [Float] = (0..<Int(frames) * 2).map { index in
            index.isMultiple(of: 2) ? 0.12 + Float(sin(Double(index / 2) * 0.079)) * 0.02 : 0
        }
        let raw = root.appendingPathComponent("takeover.pcm")
        try samples.withUnsafeBytes { try Data($0).write(to: raw) }
        let streamedAsset = try PCMAsset(streamedFile: raw, frames: frames, sampleRate: rate, outputSampleRate: rate)
        let residentAsset = try PCMAsset(interleavedStereo: samples, sampleRate: rate)
        for (controller, asset) in [(streamed, streamedAsset), (resident, residentAsset)] {
            try await controller.load(track: track, store: store, deck: .a, preparedAsset: asset, synced: false)
            controller.setBeatLockEnabled(false)
            try controller.setSync(false, deck: .a)
            try controller.setKeylock(keylock, deck: .a)
            try controller.setMasterBPM(30)
            try controller.setFreeRate(1.25, deck: .a)
            await controller.flushSourcePreparations()
            try controller.play(.a)
            await controller.flushSourcePreparations()
            let peer = try controller.core.load(cue, deck: .b, grid: grid, synced: false)
            try controller.core.play(deck: .b, generation: peer)
            try controller.setMixer(.crossfader, value: 0)
            try controller.setMixer(.cueBlend, value: 0)
            try controller.setMixer(.cue, value: 1, deck: .b)
            for _ in 0..<4 { _ = controller.core.renderBusesOffline(frames: 512) }
            if looped {
                try controller.perform(.flux, deck: .a)
                try controller.perform(.loop, deck: .a, value: 0, end: 3000)
                await controller.flushSourcePreparations()
            }
            let before = try #require(controller.core.snapshot())
            try #require(before.a.loopEnabled == looped && before.a.fluxEnabled == looped)
            try #require(before.a.phase == .playing && before.a.speed == 1.25)
            try controller.restoreSync(deck: .a, bar: true)
            await controller.flushSourcePreparations()
            let accepted = try #require(controller.core.snapshot())
            #expect(accepted.a.synced && accepted.a.keylock == keylock)
            #expect(accepted.masterBPM == 24 && accepted.a.speed == 1)
            #expect(accepted.a.sourceFrame == before.a.sourceFrame)
            #expect(accepted.a.loopEnabled == looped && accepted.a.fluxEnabled == looped)
            #expect(accepted.b.phase == before.b.phase && accepted.b.sourceFrame == before.b.sourceFrame)
            #expect(accepted.b.speed == before.b.speed && accepted.b.synced == before.b.synced)
        }
        let accepted = try #require(streamed.core.snapshot())
        for _ in 0..<8 {
            let actual = streamed.core.renderBusesOffline(frames: 128)
            let expected = resident.core.renderBusesOffline(frames: 128)
            #expect(actual.left == expected.left && actual.right == expected.right)
            #expect(actual.left.contains { abs($0) > 0.04 })
            #expect(actual.cueLeft == expected.cueLeft && actual.cueRight == expected.cueRight)
            #expect(actual.cueLeft.allSatisfy { $0 == 0 } && actual.cueRight.allSatisfy { $0 < 0 })
        }
        let after = try #require(streamed.core.snapshot())
        let continuousFrame = accepted.a.sourceFrame + 1024 * rate / accepted.sampleRate
        let expectedFrame = looped ? continuousFrame.truncatingRemainder(dividingBy: 3000) : continuousFrame
        #expect(continuousFrame > 3000)
        #expect(abs(after.a.sourceFrame - expectedFrame) < 1e-6)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    @MainActor func coldStutterLoopOffOwnsTheFinalLift(flux: Bool) async throws {
        let (streamed, control, root, track, store) = try await fixture(bpm: 12)
        let rate = 44_100.0
        let gate = try LiveSyncReadGate(decoder: .file(url: store.mediaDirectory.appendingPathComponent(track.mediaFilename)))
        defer {
            gate.setPaused(false)
            streamed.stopAudio()
            control.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let asset = try gate.makeAsset(frames: UInt64(track.analysis.frameCount), rate: rate, outputRate: rate)
        try await streamed.load(track: track, store: store, deck: .a, preparedAsset: asset, synced: true)
        let grid = try BeatGrid(bpm: 12, anchorFrame: 0, sampleRate: rate)
        let cue = try PCMAsset(
            interleavedStereo: Array(repeating: [Float(0), -0.2], count: 8 * 44_100).flatMap { $0 },
            sampleRate: rate)
        for playback in [streamed, control] {
            playback.setBeatLockEnabled(false)
            try playback.setSync(true, deck: .a)
            try playback.setMasterBPM(12)
            if flux { try playback.perform(.flux, deck: .a) }
            try playback.perform(.loop, deck: .a, value: 0, end: 44100)
            await playback.flushSourcePreparations()
            try playback.play(.a)
            let peer = try playback.core.load(cue, deck: .b, grid: grid, synced: false)
            try playback.core.play(deck: .b, generation: peer)
            try playback.setMixer(.crossfader, value: 0)
            try playback.setMixer(.cueBlend, value: 0)
            try playback.setMixer(.cue, value: 1, deck: .b)
            await playback.flushSourcePreparations()
            _ = playback.core.renderBusesOffline(frames: 512)
            try playback.perform(.touch, deck: .a, value: 22050, end: 22450,
                                 touchRate: 1, restoresRetainedLoop: true)
            await playback.flushSourcePreparations()
            _ = playback.core.renderBusesOffline(frames: 128)
            try playback.setMasterBPM(15)
            await playback.flushSourcePreparations()
        }
        let before = try #require(streamed.core.snapshot())
        try #require(before.a.phase == .playing && before.a.touchActive && before.a.loopEnabled && before.a.synced)
        let preparations = streamed.sourcePreparationRequests
        gate.setPaused(true)
        try streamed.perform(.loop, deck: .a, enabled: false, quantum: 1)
        _ = streamed.snapshotAndMessages()
        let deadline = ContinuousClock.now + .seconds(2)
        while !gate.hasWaitingRead && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        try #require(gate.hasWaitingRead)
        #expect(streamed.sourcePreparationRequests == preparations + 1)
        #expect(streamed.hasPendingTouchRelease(.a))

        try streamed.perform(.touch, deck: .a, value: SourceControl.superSlicerReleaseValue, enabled: false)
        for _ in 0..<8 {
            let actual = streamed.core.renderBusesOffline(frames: 128)
            let expected = control.core.renderBusesOffline(frames: 128)
            #expect(actual.left == expected.left && actual.right == expected.right)
            #expect(actual.cueLeft == expected.cueLeft && actual.cueRight == expected.cueRight)
            #expect(actual.left.contains { abs($0) > 0.01 })
            #expect(actual.cueLeft.allSatisfy { $0 == 0 } && actual.cueRight.allSatisfy { $0 < 0 })
        }
        let held = try #require(streamed.core.snapshot())
        #expect(held.a.loopEnabled && held.a.touchActive && !held.a.jumpPending)
        #expect(held.a.sourceFrame == control.core.snapshot()?.a.sourceFrame)

        gate.setPaused(false)
        await streamed.flushSourcePreparations()
        let accepted = try #require(streamed.core.snapshot())
        #expect(!accepted.a.loopEnabled && !accepted.a.touchActive && accepted.a.jumpPending && accepted.a.synced)
        #expect(accepted.a.sourceFrame == held.a.sourceFrame)
        #expect(accepted.a.pendingJumpFrame == grid.framesPerBeat)
        #expect(!streamed.hasPendingTouchRelease(.a))
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true], [false, true])
    @MainActor func coldLiveBarSyncKeepsBothBusesUntilTheReadIsReady(keylock: Bool, mixerPressure: Bool) async throws {
        let (streamed, control, root, track, store) = try await fixture(bpm: 24)
        defer {
            streamed.stopAudio()
            control.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let rate = 44_100.0
        let url = store.mediaDirectory.appendingPathComponent(track.mediaFilename)
        let gate = try LiveSyncReadGate(decoder: .file(url: url))
        defer { gate.setPaused(false) }
        let gatedAsset = try gate.makeAsset(
            frames: UInt64(track.analysis.frameCount), rate: rate, outputRate: streamed.core.sampleRate)
        try await streamed.load(track: track, store: store, deck: .a, preparedAsset: gatedAsset, synced: false)
        let grid = try BeatGrid(bpm: 24, anchorFrame: 0, sampleRate: rate)
        let cue = try PCMAsset(
            interleavedStereo: Array(repeating: [Float(0), -0.2], count: 8 * 44_100).flatMap { $0 },
            sampleRate: rate)
        for playback in [streamed, control] {
            playback.setBeatLockEnabled(false)
            try playback.setSync(false, deck: .a)
            try playback.setKeylock(keylock, deck: .a)
            try playback.setMasterBPM(keylock ? 30 : 24)
            await playback.flushSourcePreparations()
            try playback.play(.a)
            await playback.flushSourcePreparations()
            let peer = try playback.core.load(cue, deck: .b, grid: grid, sourceFrame: 4 * rate, synced: true)
            try playback.core.play(deck: .b, generation: peer)
            try playback.setMixer(.crossfader, value: 0)
            try playback.setMixer(.cueBlend, value: 0)
            try playback.setMixer(.cue, value: 1, deck: .b)
            _ = playback.core.renderBusesOffline(frames: 512)
        }
        let before = try #require(streamed.core.snapshot())
        try #require(before.a.phase == .playing && !before.a.synced && before.a.speed == 1 && before.b.synced)
        let command = SourceControl.restoreSync(.a, before.a.generation, bar: true)
        let planned = try #require(command.preparationTargets(snapshot: before, deck: .a, frames: 705_600).first)
        #expect(planned.position - before.a.sourceFrame > 3 * rate)

        func compareBuses() -> Int {
            let actual = streamed.core.renderBusesOffline(frames: 128)
            let held = control.core.renderBusesOffline(frames: 128)
            #expect(actual.left == held.left && actual.right == held.right)
            #expect(actual.cueLeft == held.cueLeft && actual.cueRight == held.cueRight)
            #expect(actual.cueLeft.allSatisfy { $0 == 0 } && actual.cueRight.allSatisfy { $0 < 0 })
            return actual.left.count
        }
        var framesDuringPreparation = 0
        streamed.sourcePreparedCheckpoint = { [weak streamed] request in
            guard case .restoreSync(.a, _, true) = request, let streamed else { return }
            streamed.sourcePreparedCheckpoint = nil
            framesDuringPreparation += compareBuses()
            if mixerPressure {
                do {
                    for _ in 0..<127 { try streamed.core.setMixer(.high, value: 1) }
                    #expect(throws: TransportError.queueFull) { try streamed.core.setMixer(.high, value: 1) }
                } catch { Issue.record(error) }
            }
        }
        gate.setPaused(true)
        try streamed.restoreSync(deck: .a, bar: true)
        _ = streamed.snapshotAndMessages()
        try #require(streamed.preparingSourceDecks.contains(.a))
        let deadline = ContinuousClock.now + .seconds(2)
        while !gate.hasWaitingRead && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        try #require(gate.hasWaitingRead)
        for _ in 0..<8 { framesDuringPreparation += compareBuses() }
        let pending = try #require(streamed.core.snapshot())
        #expect(!pending.a.synced && pending.a.sourceFrame > before.a.sourceFrame)
        gate.setPaused(false)
        await streamed.flushSourcePreparations()
        try control.restoreSync(deck: .a, bar: true)
        await control.flushSourcePreparations()
        let accepted = try #require(streamed.core.snapshot())
        try #require(accepted.a.synced && accepted.a.keylock == keylock)
        #expect(accepted.a.speed == (keylock ? 1.25 : 1))
        #expect(framesDuringPreparation == 1152)
        #expect(accepted.a.sourceFrame == control.core.snapshot()?.a.sourceFrame)
        #expect(accepted.masterBeat == control.core.snapshot()?.masterBeat)
        #expect(abs(accepted.a.sourceFrame - pending.a.sourceFrame) > 3 * rate)
        for _ in 0..<5 { _ = compareBuses() }
        #expect(streamed.sourcePreparationFailures == 0 && streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor func adaptiveStreamedSyncRestorationWarmsEveryTempoSegment() async throws
    {
        let (streamed, reference, root, track, _) = try await fixture()
        defer {
            streamed.stopAudio()
            reference.stopAudio()
            try? FileManager.default.removeItem(at: root)
        }
        let rate = track.analysis.sampleRate
        let map = BeatGridMap(
            anchors: [.init(beat: 0, frame: 0), .init(beat: 8, frame: 4 * rate), .init(beat: 12, frame: 12 * rate)],
            sampleRate: rate)
        for controller in [streamed, reference] {
            try await controller.updateAdaptiveMap(map, deck: .a)
            let generation = try #require(controller.generations[.a])
            try controller.core.setSync(false, deck: .a, generation: generation)
            controller.core.processControlsWhileIdle()
            try controller.play(.a)
            _ = controller.core.renderOffline(frames: 512)
            try controller.restoreSync(deck: .a)
            await controller.flushSourcePreparations()
            #expect(controller.sourcePreparationFailures == 0)
            #expect(controller.core.snapshot()?.a.synced == true)
        }
        for _ in 0..<32 {
            let actual = streamed.core.renderOffline(frames: 512)
            let expected = reference.core.renderOffline(frames: 512)
            #expect(actual.left == expected.left)
            #expect(actual.right == expected.right)
        }
        #expect(streamed.rejectedCommandCount == 0)
        #expect(!streamed.core.streamingSummary().continuityFailed)
    }
}
