#if os(macOS)
    import Foundation
    import Testing

    @testable import TDJCore
    @testable import TDJInterface

    private func vocalSource(rate: Double, frames: Int64) -> AudioAnalysis {
        AudioAnalysis(
            implementation: "test", configurationID: "test", contentSHA256: String(repeating: "a", count: 64),
            sampleRate: rate, frameCount: frames, channelCount: 2, waveformFramesPerBin: 441, waveform: [],
            bpm: nil, beatAnchorFrame: nil, tempoConfidence: 0, key: nil, keyConfidence: 0, chroma: [], timbre: [])
    }

    @Test func mixRecognitionAppliesOnlyToLongOfflineBatches() {
        let boundary = Int64(44100 * 2700)
        let normal = vocalSource(rate: 44100, frames: boundary)
        let longer = vocalSource(rate: 44100, frames: boundary + 1)
        #expect(!VocalPhraseRecognizer.usesMixWindows(longer))
        AnalysisExecution.$offlineBatch.withValue(true) {
            #expect(!VocalPhraseRecognizer.usesMixWindows(normal))
            #expect(VocalPhraseRecognizer.usesMixWindows(longer))
        }
    }

    @Test(arguments: [Int64(44100 * 3600 + 1), 171_300_286, 730_000_001])
    func mixRecognitionOwnsEveryFrameOnce(frames: Int64) throws {
        let windows = try VocalPhraseRecognizer.mixWindows(rate: 44100, frames: frames)
        var cursor: Int64 = 0
        for window in windows {
            #expect(window.owned.lowerBound == cursor)
            #expect(!window.owned.isEmpty)
            #expect(window.read.lowerBound == max(0, cursor - 15 * 44100))
            #expect(window.read.upperBound == min(frames, window.owned.upperBound + 15 * 44100))
            #expect(window.read.count <= 630 * 44100)
            cursor = window.owned.upperBound
        }
        #expect(cursor == frames)
    }

    @Test func mixRecognitionReadsOnlyTheSelectedStereoFrames() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let pcm = [Float](repeating: -0.5, count: 32_000) + [Float](repeating: 0.25, count: 32_000)
        try pcm.withUnsafeBytes { try Data($0).write(to: file) }
        let cancel = VocalInferenceCancellation()
        func read(_ range: Range<Int64>?, frames: Int64 = 32_000) throws -> [Float] {
            try VocalPhraseRecognizer.monoSamples(
                pcm: file, analysis: vocalSource(rate: 16000, frames: frames), cancellation: cancel,
                progressRange: 0...1, range: range)
        }
        let all = try read(nil)
        #expect(all.count == 32_000)
        #expect(try read(16000..<32000) == Array(all.suffix(16000)))
        #expect(try read(15900..<16100) == Array(all[15900..<16100]))
        #expect(throws: CoreError.self) { try read(-1..<100) }
        #expect(throws: CoreError.self) { try read(32000..<32001) }
        #expect(throws: CoreError.self) { try read(10..<10) }
        #expect(throws: CoreError.self) { try read(0..<100, frames: 31_999) }
        #expect(throws: CoreError.self) { try read(nil, frames: 16000 * 2700 + 1) }
        cancel.cancel()
        #expect(throws: CancellationError.self) { try read(0..<16000) }
    }
#endif
