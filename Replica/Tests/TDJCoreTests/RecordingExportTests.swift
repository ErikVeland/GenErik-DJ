import AVFoundation
import Foundation
import Testing

#if canImport(FoundationXML)
    import FoundationXML
#endif

@testable import TDJCore

@Suite struct RecordingExportTests {
    let tracklist = "00:00:00 - Björk - Jóga\n00:00:01 - Underworld - Born Slippy\n"
    func fixture(_ folder: URL, rate: Double = 48000, amplitude: Float = 0.4) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Test set.aiff")
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        var description = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsBigEndian | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 6, mFramesPerPacket: 1, mBytesPerFrame: 6, mChannelsPerFrame: 2, mBitsPerChannel: 24,
            mReserved: 0)
        var output: ExtAudioFileRef?
        #expect(ExtAudioFileCreateWithURL(url as CFURL, kAudioFileAIFFType, &description, nil, 0, &output) == 0)
        let file = try #require(output)
        defer { ExtAudioFileDispose(file) }
        var client = format.streamDescription.pointee
        #expect(
            ExtAudioFileSetProperty(
                file, kExtAudioFileProperty_ClientDataFormat, UInt32(MemoryLayout.size(ofValue: client)), &client) == 0)
        let frames = AVAudioFrameCount(rate * 2)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            let value = Float(sin(Double(i) * 2 * .pi * 440 / rate)) * amplitude
            buffer.floatChannelData![0][i] = value
            buffer.floatChannelData![1][i] = -value
        }
        #expect(ExtAudioFileWrite(file, buffer.frameLength, buffer.audioBufferList) == 0)
        return url
    }
    func metadata() -> RecordingExportMetadata {
        let root = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let logo = root.appendingPathComponent("Sources/TDJInterface/Resources/HeaderArtwork/GenErikHeaderMark.png")
        return .init(
            fields: [
                "title": "Live at café", "artist": "GenErik", "album": "Test sets", "genre": "Electronic",
                "comment": "Brisbane", "date": "2026-11-20", "custom venue": "Café",
            ], tracklist: tracklist, artwork: try! Data(contentsOf: logo))
    }

    @Test(arguments: [RecordingExportFormat.aiff, .alac, .m4a])
    func savedLoopReferenceSeeksMatchSequentialPCM(format: RecordingExportFormat) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let aiff = try fixture(root)
        let source = format == .aiff ? aiff : try RecordingExport.run(
            source: aiff, format: format, metadata: metadata(), directory: root).audio
        try checkSavedLoopReferenceSeeks(source, rate: 48000, tolerance: format == .m4a ? 1 / 32768 : 0)
    }

    @discardableResult private func checkSavedLoopReferenceSeeks(
        _ source: URL, rate: Double, tolerance: Float,
        windows: [Range<Int>] = [44000..<44256, 0..<256, 59..<315, 2201..<2457, 42420..<42676, 87944..<88200],
        checkBufferedRetry: Bool = false
    ) throws -> [Int16] {
        let digest = try AudioAnalyzer.sha256(url: source)
        var checksBeforeCancellation: Int?
        let reference = try ReferenceSavedLoopPCMReader(url: source, sourceRate: rate, sourceFrames: UInt64(rate * 2)) {
            if let remaining = checksBeforeCancellation {
                checksBeforeCancellation = remaining - 1
                if remaining == 1 { throw CancellationError() }
            }
        }
        #expect(reference.frames == 88200)

        var file: ExtAudioFileRef?
        try #require(ExtAudioFileOpenURL(source as CFURL, &file) == noErr)
        let sequential = try #require(file)
        defer { ExtAudioFileDispose(sequential) }
        let referenceFormat = try #require(AVAudioFormat(
            commonFormat: .pcmFormatInt16, sampleRate: 44100, channels: 2, interleaved: false))
        try #require(ExtAudioFileSetProperty(
            sequential, kExtAudioFileProperty_ClientDataFormat, UInt32(MemoryLayout<AudioStreamBasicDescription>.size),
            referenceFormat.streamDescription) == noErr)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: referenceFormat, frameCapacity: 2048))
        let planes = try #require(buffer.int16ChannelData)
        var signedPCM = [Int16]()
        signedPCM.reserveCapacity(88200 * 2)
        for first in stride(from: 0, to: 88200, by: 2048) {
            let count = AVAudioFrameCount(min(2048, 88200 - first))
            buffer.frameLength = count
            var frames = count
            try #require(ExtAudioFileRead(sequential, &frames, buffer.mutableAudioBufferList) == noErr)
            try #require(frames == count)
            for frame in 0..<Int(frames) {
                signedPCM.append(planes[0][frame])
                signedPCM.append(planes[1][frame])
            }
        }

        func checkWindow(_ window: Range<Int>) throws {
            var actual = [Float](repeating: 0, count: window.count * 2)
            try actual.withUnsafeMutableBufferPointer {
                try reference.read(first: UInt64(window.lowerBound), count: window.count, into: $0.baseAddress!)
            }
            let expected = signedPCM[(window.lowerBound * 2)..<(window.upperBound * 2)]
            let maximumError = zip(actual, expected).reduce(Float(0)) { max($0, abs($1.0 - Float($1.1) / 32768)) }
            #expect(maximumError <= tolerance, "PCM differs in frames \(window)")
        }
        try windows.forEach(checkWindow)
        if checkBufferedRetry {
            try checkWindow(44000..<45024)
            checksBeforeCancellation = 2
            #expect(throws: CancellationError.self) { try checkWindow(45024..<46048) }
            checksBeforeCancellation = nil
            try checkWindow(45024..<46048)
        }
        #expect(try AudioAnalyzer.sha256(url: source) == digest)
        return signedPCM
    }

    private func writePlaybackPCM(_ source: URL, to destination: URL) throws -> UInt64 {
        let input = try AVAudioFile(forReading: source, commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: AVAudioFrameCount(input.length)))
        try input.read(into: buffer)
        let planes = try #require(buffer.floatChannelData)
        var stereo = [Float](repeating: 0, count: Int(buffer.frameLength) * 2)
        for frame in 0..<Int(buffer.frameLength) {
            stereo[frame * 2] = planes[0][frame]
            stereo[frame * 2 + 1] = planes[1][frame]
        }
        try stereo.withUnsafeBytes { try Data($0).write(to: destination) }
        return UInt64(buffer.frameLength)
    }

    @Test(arguments: [44100.0, 48000.0])
    func flacSavedLoopUsesTheSignedReference(rate: Double) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let aiff = try AVAudioFile(forReading: fixture(root, rate: rate))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: aiff.processingFormat, frameCapacity: AVAudioFrameCount(aiff.length)))
        try aiff.read(into: buffer)
        let source = root.appendingPathComponent("Test set.flac")
        do {
            let output = try AVAudioFile(forWriting: source, settings: [
                AVFormatIDKey: kAudioFormatFLAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2, AVEncoderBitDepthHintKey: 24,
            ], commonFormat: .pcmFormatFloat32, interleaved: false)
            try output.write(from: buffer)
        }
        let pcmFile = root.appendingPathComponent("playback.pcm")
        let frames = try writePlaybackPCM(source, to: pcmFile)
        let asset = try PCMAsset(mappedFile: pcmFile, frames: frames, sampleRate: rate, savedLoopPCMInput: .audioFile(source))
        let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.reserveLoad(asset, deck: .a, grid: grid, synced: false, keylock: true)
        try core.submitPreparedLoad(generation: generation)
        try core.setFreeRate(1.25, deck: .a, generation: generation)
        core.processControlsWhileIdle()
        let state = try #require(core.snapshot()?.a)
        let plan = try #require(SavedLoopKeylockPlan(state: state, asset: asset, padCue: rate))
        #expect(plan.request(ticket: 1).normalised_input)
        try checkSavedLoopReferenceSeeks(source, rate: rate, tolerance: 0)
        let prepared = try #require(plan.generate(asset: asset) {})
        #expect(prepared.frames > 0)
    }

    @Test(arguments: [44100.0, 48000.0, 96000.0])
    func cafSavedLoopUsesTheSignedReference(rate: Double) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let aiff = try AVAudioFile(forReading: fixture(root, rate: rate, amplitude: 0.999))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: aiff.processingFormat, frameCapacity: AVAudioFrameCount(aiff.length)))
        try aiff.read(into: buffer)
        let source = root.appendingPathComponent(rate == 96000 ? "Test set.caff" : "Test set.caf")
        do {
            var settings = aiff.processingFormat.settings
            settings[AVLinearPCMIsNonInterleaved] = false
            let output = try AVAudioFile(forWriting: source, settings: settings,
                                         commonFormat: .pcmFormatFloat32, interleaved: false)
            try output.write(from: buffer)
        }
        let playbackPCM = root.appendingPathComponent("playback.pcm")
        let frames = try writePlaybackPCM(source, to: playbackPCM)
        let asset = try PCMAsset(mappedFile: playbackPCM, frames: frames, sampleRate: rate, savedLoopPCMInput: .audioFile(source))
        let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.reserveLoad(asset, deck: .a, grid: grid, synced: false, keylock: true)
        try core.submitPreparedLoad(generation: generation)
        try core.setFreeRate(1.25, deck: .a, generation: generation)
        core.processControlsWhileIdle()
        let state = try #require(core.snapshot()?.a)
        let plan = try #require(SavedLoopKeylockPlan(state: state, asset: asset, padCue: rate))
        #expect(plan.request(ticket: 1).normalised_input)
        let signedPCM = try checkSavedLoopReferenceSeeks(source, rate: rate, tolerance: 0)
        let referencePCM = signedPCM.map { Float($0) / 32768 }
        let referenceFile = root.appendingPathComponent("reference.pcm")
        try referencePCM.withUnsafeBytes { try Data($0).write(to: referenceFile) }
        let reference = try PCMAsset(mappedFile: referenceFile, frames: UInt64(signedPCM.count / 2), sampleRate: 44100)
        let expectedPlan = try #require(SavedLoopKeylockPlan(state: state, asset: reference, padCue: 44100))
        let actual = try #require(plan.generate(asset: asset) {})
        let expected = try #require(expectedPlan.generate(asset: reference) {})
        #expect(actual.frames == expected.frames)
        let cacheMatches = actual.pcm.elementsEqual(expected.pcm)
        #expect(cacheMatches, "The CAF preparation cache differs from the reference PCM.")
    }

    @Test(arguments: [44100.0, 48000.0, 96000.0],
          [(bits: 16, floatingPoint: false), (bits: 24, floatingPoint: false),
           (bits: 32, floatingPoint: false), (bits: 32, floatingPoint: true)])
    func wavSavedLoopUsesExpectedNativeFrames(rate: Double, encoding: (bits: Int, floatingPoint: Bool)) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let aiff = try AVAudioFile(forReading: fixture(root, rate: rate, amplitude: 0.999))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: aiff.processingFormat, frameCapacity: AVAudioFrameCount(aiff.length)))
        try aiff.read(into: buffer)
        let source = root.appendingPathComponent("Native samples.wav")
        do {
            var settings = aiff.processingFormat.settings
            settings[AVLinearPCMBitDepthKey] = encoding.bits
            settings[AVLinearPCMIsFloatKey] = encoding.floatingPoint
            settings[AVLinearPCMIsBigEndianKey] = false
            settings[AVLinearPCMIsNonInterleaved] = false
            let output = try AVAudioFile(forWriting: source, settings: settings,
                                         commonFormat: .pcmFormatFloat32, interleaved: false)
            try output.write(from: buffer)
        }

        let playbackPCM = root.appendingPathComponent("playback.pcm")
        let frameCount = try writePlaybackPCM(source, to: playbackPCM)
        let asset = try PCMAsset(mappedFile: playbackPCM, frames: frameCount, sampleRate: rate, savedLoopPCMInput: .audioFile(source))
        let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.reserveLoad(asset, deck: .a, grid: grid, synced: false, keylock: true)
        try core.submitPreparedLoad(generation: generation)
        try core.setFreeRate(1.25, deck: .a, generation: generation)
        core.processControlsWhileIdle()
        let state = try #require(core.snapshot()?.a)
        let plan = try #require(SavedLoopKeylockPlan(state: state, asset: asset, padCue: rate))
        #expect(!plan.request(ticket: 1).normalised_input)

        let wave = try AVAudioFile(forReading: source, commonFormat: .pcmFormatInt32, interleaved: false)
        let format = wave.fileFormat.streamDescription.pointee
        #expect(format.mBitsPerChannel == UInt32(encoding.bits))
        #expect((format.mFormatFlags & kAudioFormatFlagIsFloat != 0) == encoding.floatingPoint)
        let referenceFile: URL
        if encoding.bits == 32 {
            referenceFile = playbackPCM
        } else {
            let signed = try #require(AVAudioPCMBuffer(pcmFormat: wave.processingFormat, frameCapacity: AVAudioFrameCount(wave.length)))
            try wave.read(into: signed)
            let channels = try #require(signed.int32ChannelData)
            let referencePCM = (0..<Int(signed.frameLength)).flatMap { frame in
                [Float(channels[0][frame] >> 16) / 32768, Float(channels[1][frame] >> 16) / 32768]
            }
            referenceFile = root.appendingPathComponent("reference.pcm")
            try referencePCM.withUnsafeBytes { try Data($0).write(to: referenceFile) }
        }
        let reference = try PCMAsset(mappedFile: referenceFile, frames: frameCount, sampleRate: rate)
        let expectedPlan = try #require(SavedLoopKeylockPlan(state: state, asset: reference, padCue: rate))
        let actual = try #require(plan.generate(asset: asset) {})
        let expected = try #require(expectedPlan.generate(asset: reference) {})
        #expect(actual.frames == expected.frames)
        let cacheMatches = actual.pcm.elementsEqual(expected.pcm)
        #expect(cacheMatches, "The WAV preparation cache differs from the expected native PCM.")
    }

    @Test(arguments: [RecordingExportFormat.m4a, .alac, .mp3, .aiff])
    func referenceRateSavedLoopPreparationUsesTheExpectedPCM(format: RecordingExportFormat) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let rate = 44100.0
        let aiff = try fixture(root, rate: rate, amplitude: 0.999)
        let source = format == .aiff ? aiff : try RecordingExport.run(
            source: aiff, format: format, metadata: metadata(), directory: root).audio
        let pcmFile = root.appendingPathComponent("playback.pcm")
        let frames = try writePlaybackPCM(source, to: pcmFile)
        let asset = try PCMAsset(mappedFile: pcmFile, frames: frames, sampleRate: rate, savedLoopPCMInput: .audioFile(source))
        let grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
        let core = try SampleTransport(sampleRate: rate)
        let generation = try core.reserveLoad(asset, deck: .a, grid: grid, synced: false, keylock: true)
        try core.submitPreparedLoad(generation: generation)
        try core.setFreeRate(1.25, deck: .a, generation: generation)
        core.processControlsWhileIdle()
        let state = try #require(core.snapshot()?.a)
        let plan = try #require(SavedLoopKeylockPlan(state: state, asset: asset, padCue: rate))
        let actual = try #require(plan.generate(asset: asset) {})
        let referenceFile: URL
        if format == .alac {
            referenceFile = pcmFile
        } else {
            if format == .m4a { #expect(plan.request(ticket: 1).normalised_input) }
            #expect(actual.pcm.contains { abs($0) > 0.1 })
            let workerReads = [44000..<46048] + stride(from: 46048, to: 88200, by: 1024).map { $0..<min(88200, $0 + 1024) }
            let seeks = [0..<1, 1..<2049, 65531..<67579, 59..<1444, 88000..<88200, 88199..<88200]
            let signedPCM = try checkSavedLoopReferenceSeeks(
                source, rate: rate, tolerance: format == .m4a ? 1 / 32768 : 0,
                windows: workerReads + seeks, checkBufferedRetry: format == .m4a)
            if format == .m4a { return }
            referenceFile = root.appendingPathComponent("reference.pcm")
            let referencePCM = signedPCM.map { Float($0) / 32768 }
            try referencePCM.withUnsafeBytes { try Data($0).write(to: referenceFile) }
        }
        let reference = try PCMAsset(mappedFile: referenceFile, frames: frames, sampleRate: rate)
        let expectedPlan = try #require(SavedLoopKeylockPlan(state: state, asset: reference, padCue: rate))
        let expected = try #require(expectedPlan.generate(asset: reference) {})
        #expect(actual.frames == expected.frames)
        let cacheMatches = actual.pcm.elementsEqual(expected.pcm)
        #expect(cacheMatches, "The \(format) preparation cache differs from the reference PCM.")
    }

    @Test func wavSharesTheSavedOriginalTracklistCompanion() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try fixture(root)
        let savedText = source.deletingPathExtension().appendingPathExtension("txt")
        let savedXML = source.deletingPathExtension().appendingPathExtension("xml")
        let xml = """
            <document vendor="Native Instruments" type="tracklist"><tracklist>
              <track name="Jóga" artist="Björk" guid="0000000000001234" starttime="1" restype="local"/>
            </tracklist></document>
            """
        try tracklist.write(to: savedText, atomically: true, encoding: .utf8)
        try xml.write(to: savedXML, atomically: true, encoding: .utf8)
        let tags = try await RecordingExportMetadata.read(recording: source, tracklist: savedText, artwork: metadata().artwork)
        let result = try RecordingExport.run(source: source, format: .wav, metadata: tags, directory: root)
        #expect(result.tracklist.pathExtension == "xml")
        #expect(try String(contentsOf: result.tracklist, encoding: .utf8) == xml)
        #expect(tags.tracklist == tracklist)

        let aiff = try RecordingExport.run(source: source, format: .aiff, metadata: tags, directory: root)
        #expect(aiff.tracklist.pathExtension == "txt")
        #expect(try String(contentsOf: aiff.tracklist, encoding: .utf8) == tracklist)
    }

    @Test(arguments: [false, true])
    func wavTracklistKeepsOnlyTheQualifyingPlayInterval(passesThreshold: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let rate = 8192.0
        let core = try SampleTransport(sampleRate: rate)
        let asset = try PCMAsset(interleavedStereo: [Float](repeating: 0.1, count: Int(rate) * 12 * 2), sampleRate: rate)
        let a = try core.load(asset, deck: .a, grid: nil, synced: false)
        let b = try core.load(asset, deck: .b, grid: nil, synced: false)
        let recorder = try SetRecorder(directory: root, sampleRate: rate, buffer: core.recording)
        recorder.registerTrack(deck: 0, generation: a, artist: "Björk & Co.", title: "Track \"A\" <Live>", guid: 0x1234ABCD)
        recorder.registerTrack(deck: 1, generation: b, artist: "Short", title: "Track B", guid: 0x5678)
        func render(_ blocks: Int) {
            for _ in 0..<blocks { _ = core.renderOffline(frames: 1024) }
        }
        try core.play(deck: .a, generation: a)
        render(8)
        try core.setMixer(.crossfader, value: 1)
        render(8)
        try core.setMixer(.crossfader, value: 0)
        render(passesThreshold ? 42 : 41)
        try core.setMixer(.crossfader, value: 1)
        try core.play(deck: .b, generation: b)
        render(12)

        let recording = try await recorder.finish()
        let text = recording.deletingPathExtension().appendingPathExtension("txt")
        let timed = try String(contentsOf: text, encoding: .utf8)
        #expect(timed == "00:00:00 - Björk & Co. - Track \"A\" <Live>\n00:00:07 - Short - Track B\n")
        let tags = try await RecordingExportMetadata.read(recording: recording, tracklist: text, artwork: metadata().artwork)
        let result = try RecordingExport.run(source: recording, format: .wav, metadata: tags, directory: root)
        #expect(result.tracklist.pathExtension == "xml")
        let xml = try Data(contentsOf: result.tracklist)
        #expect(XMLParser(data: xml).parse())
        let document = try #require(String(data: xml, encoding: .utf8))
        #expect(document.contains("<document vendor=\"Native Instruments\" type=\"tracklist\">"))
        let qualifiedRow = "<track name=\"Track &quot;A&quot; &lt;Live&gt;\" artist=\"Björk &amp; Co.\" guid=\"000000001234ABCD\" starttime=\"2\" restype=\"local\"/>"
        #expect(document.contains(qualifiedRow) == passesThreshold)
        #expect(!document.contains("Track B"))
        if passesThreshold { try retainEvidence(result, format: .wav) }
    }

    @Test func wavTracklistKeepsFirstObservationOrderAcrossAMuteAndReload() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let rate = 8192.0
        let core = try SampleTransport(sampleRate: rate)
        let asset = try PCMAsset(
            interleavedStereo: Array(repeating: 0.1, count: Int(rate) * 20 * 2), sampleRate: rate)
        let a = try core.load(asset, deck: .a, grid: nil, synced: false)
        let b = try core.load(asset, deck: .b, grid: nil, synced: false)
        let recorder = try SetRecorder(directory: root, sampleRate: rate, buffer: core.recording)
        recorder.registerTrack(deck: 0, generation: a, artist: "First artist", title: "First track", guid: 0x1234)
        recorder.registerTrack(deck: 1, generation: b, artist: "Second artist", title: "Second track", guid: 0x5678)
        func render(seconds: Int) {
            for _ in 0..<(seconds * 8) { _ = core.renderOffline(frames: 1024) }
        }
        try core.play(deck: .a, generation: a)
        render(seconds: 1)
        try core.setMixer(.volume, value: 0, deck: .a)
        try core.play(deck: .b, generation: b)
        render(seconds: 2)
        try core.setMixer(.volume, value: 1, deck: .a)
        render(seconds: 6)
        try core.play(deck: .a, generation: a)
        core.processControlsWhileIdle()
        let reloaded = try core.load(asset, deck: .a, grid: nil, synced: false)
        recorder.registerTrack(deck: 0, generation: reloaded, artist: "First artist", title: "First track", guid: 0x1234)
        try core.play(deck: .a, generation: reloaded)
        render(seconds: 6)

        let recording = try await recorder.finish()
        let text = recording.deletingPathExtension().appendingPathExtension("txt")
        let tags = try await RecordingExportMetadata.read(recording: recording, tracklist: text, artwork: metadata().artwork)
        let result = try RecordingExport.run(source: recording, format: .wav, metadata: tags, directory: root)
        let xml = try Data(contentsOf: result.tracklist)
        #expect(xml == RecordingTracklist.xml([
            .init(seconds: 3, artist: "First artist", title: "First track", guid: 0x1234),
            .init(seconds: 1, artist: "Second artist", title: "Second track", guid: 0x5678),
            .init(seconds: 9, artist: "First artist", title: "First track", guid: 0x1234),
        ]))
        #expect(try String(contentsOf: text, encoding: .utf8) ==
            "00:00:00 - First artist - First track\n00:00:01 - Second artist - Second track\n00:00:09 - First artist - First track\n")
    }

    @Test(arguments: RecordingExportFormat.allCases)
    func audioTagsAndSidecar(_ format: RecordingExportFormat) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("r510-\(format.rawValue)-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try fixture(root)
        let original = try Data(contentsOf: source)
        let tags = metadata()
        let result = try RecordingExport.run(source: source, format: format, metadata: tags, directory: root)
        #expect(try Data(contentsOf: source) == original)
        #expect(try String(contentsOf: result.tracklist, encoding: .utf8) == tracklist)
        let output = try AVAudioFile(forReading: result.audio)
        #expect(abs(Double(output.length) / output.processingFormat.sampleRate - 2) < 0.05)
        if format == .wav {
            #expect(output.fileFormat.sampleRate == 44100)
            #expect(output.fileFormat.channelCount == 2)
            #expect(output.fileFormat.streamDescription.pointee.mBitsPerChannel == 16)
            let bytes = try Data(contentsOf: result.audio)
            let payload = RecordingExportTags.id3(tags)
            let tag = Data("id3 ".utf8) + RecordingExportTags.number(UInt32(payload.count), littleEndian: true)
                + payload + Data(repeating: 0, count: payload.count % 2)
            #expect(bytes.suffix(tag.count) == tag)
        } else {
            try await verifyCommonTags(result.audio, tags: tags)
        }
        if format == .aiff || format == .alac {
            let input = try AVAudioFile(forReading: source)
            #expect(output.length == input.length)
            let a = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: UInt32(input.length))!
            let b = AVAudioPCMBuffer(pcmFormat: output.processingFormat, frameCapacity: UInt32(output.length))!
            try input.read(into: a)
            try output.read(into: b)
            for channel in 0..<2 {
                #expect(
                    Array(UnsafeBufferPointer(start: a.floatChannelData![channel], count: Int(a.frameLength)))
                        == Array(UnsafeBufferPointer(start: b.floatChannelData![channel], count: Int(b.frameLength))))
            }
        }
        if format != .wav { try retainEvidence(result, format: format) }
    }

    private func retainEvidence(_ result: RecordingExportResult, format: RecordingExportFormat) throws {
        guard let evidenceRoot = ProcessInfo.processInfo.environment["GENERIK_EXPORT_EVIDENCE"] else { return }
        let evidence = URL(fileURLWithPath: evidenceRoot).appendingPathComponent(format.rawValue)
        try FileManager.default.createDirectory(at: evidence, withIntermediateDirectories: true)
        for url in result.files {
            let dest = evidence.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: url, to: dest)
        }
    }

    private func verifyCommonTags(_ audio: URL, tags: RecordingExportMetadata) async throws {
        let asset = AVURLAsset(url: audio)
        let common = try await asset.load(.commonMetadata)
        var title: String?
        var artwork: Data?
        for item in common {
            if item.commonKey == .commonKeyTitle { title = try await item.load(.stringValue) }
            if item.commonKey == .commonKeyArtwork { artwork = try await item.load(.dataValue) }
        }
        #expect(title == "Live at café")
        #expect(artwork == tags.artwork)
        var lyrics: String?
        for metadataFormat in try await asset.load(.availableMetadataFormats) {
            for item in try await asset.loadMetadata(for: metadataFormat) {
                if item.identifier == .id3MetadataUnsynchronizedLyric || item.identifier == .iTunesMetadataLyrics {
                    lyrics = try await item.load(.stringValue)
                }
            }
        }
        #expect(lyrics == tracklist)
    }
    @Test func performanceProtectionRetainsSource() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try fixture(root)
        let original = try Data(contentsOf: source)
        #expect(throws: RecordingExportError.self) {
            try RecordingExport.run(
                source: source, format: .mp3, metadata: metadata(), directory: root, shouldYield: { true })
        }
        #expect(try Data(contentsOf: source) == original)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).count == 1)
    }
    @Test(arguments: RecordingExportFormat.allCases)
    func interruptionRemovesPartialExport(_ format: RecordingExportFormat) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try fixture(root)
        let original = try Data(contentsOf: source)
        let admission = ExportAdmission()
        #expect(throws: RecordingExportError.self) {
            try RecordingExport.run(
                source: source, format: format, metadata: metadata(), directory: root,
                shouldYield: { admission.mustStop() })
        }
        #expect(try Data(contentsOf: source) == original)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == [source.lastPathComponent])
    }
    @Test func cancelledExportDoesNotPublishFiles() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try fixture(root)
        let tags = metadata()
        let task = Task {
            while !Task.isCancelled { await Task.yield() }
            return try RecordingExport.run(source: source, format: .alac, metadata: tags, directory: root)
        }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Cancelled export succeeded")
        } catch is CancellationError {}
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == [source.lastPathComponent])
    }
    @Test func oversizedAIFFRejectsTagsWithoutChangingAudio() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".aiff")
        defer { try? FileManager.default.removeItem(at: url) }
        FileManager.default.createFile(atPath: url.path, contents: Data("FORM".utf8))
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        let size = UInt64(UInt32.max) - 4096
        try file.truncate(atOffset: size)
        #expect(throws: RecordingExportError.self) { try RecordingExportTags.attachAIFF(url, metadata: metadata()) }
        #expect(try file.seekToEnd() == size)
    }

    @Test func taggedRecordingMetadataSurvivesAnotherExport() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try fixture(root)
        let tags = metadata()
        let first = try RecordingExport.run(source: source, format: .aiff, metadata: tags, directory: root)
        let loaded = try await RecordingExportMetadata.read(
            recording: first.audio, tracklist: first.tracklist, artwork: tags.artwork)
        #expect(loaded.fields["title"] == tags.fields["title"])
        #expect(loaded.fields["artist"] == tags.fields["artist"])
        #expect(loaded.fields["album"] == tags.fields["album"])
        #expect(loaded.tracklist == tags.tracklist)
        let result = try RecordingExport.run(source: first.audio, format: .alac, metadata: loaded, directory: root)
        #expect(try String(contentsOf: result.tracklist, encoding: .utf8) == tracklist)
    }

}

private final class ExportAdmission: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func mustStop() -> Bool {
        lock.withLock {
            count += 1
            return count >= 3
        }
    }
}
