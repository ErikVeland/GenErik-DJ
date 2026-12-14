import AVFoundation
import Foundation
import TDJCore

private struct Viewports: Decodable {
    struct Viewport: Decodable {
        let left: Int
        let fpp: Int
    }
    let cases: [Viewport]
    let frames: Int
}

private struct Case: Encodable {
    let left: Int
    let fpp: Int
    let bands: [[[Double]]]
}

@main struct AudioWaveforms {
    static func main() throws {
        let width = 256
        var inputs = Array(CommandLine.arguments.dropFirst())
        let useMono = inputs.first == "--mono"
        if useMono { inputs.removeFirst() }
        let data = try Data(contentsOf: URL(fileURLWithPath: inputs.removeFirst()))
        let reference = try JSONDecoder().decode([String: Viewports].self, from: data)
        var results = [String: [Case]]()
        for path in inputs {
            let url = URL(fileURLWithPath: path)
            let file = try AVAudioFile(forReading: url)
            let format = file.processingFormat
            precondition(format.sampleRate == 44_100 && format.channelCount == 2)
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length))!
            try file.read(into: buffer)
            let track = url.deletingPathExtension().lastPathComponent
            let input = reference[track]!
            precondition(Int(buffer.frameLength) == input.frames)
            let channels = buffer.floatChannelData!
            let stereo = (0..<input.frames).flatMap { index -> [Float] in
                let left = channels[0][index], right = channels[1][index]
                if useMono {
                    let average = (left + right) / 2
                    return [average, average]
                }
                return [left, right]
            }
            let waveform = stereo.withUnsafeBufferPointer {
                BandWaveform(interleavedStereo: $0, sampleRate: format.sampleRate, checkCancellation: {})
            }
            results[track] = input.cases.map { item in
                let columns = BandWaveformColumns(
                    waveform, left: Double(item.left), span: Double(width * item.fpp), pixelWidth: width, height: 256)
                return Case(left: item.left, fpp: item.fpp, bands: [columns.low, columns.mid, columns.high].map { lane in
                    lane.enumerated().map { [Double(item.left) + (Double($0.offset) + 0.5) * Double(item.fpp), $0.element] }
                })
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        FileHandle.standardOutput.write(try encoder.encode(results))
    }
}
