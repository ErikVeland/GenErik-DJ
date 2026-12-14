import Foundation
import TDJCore

private struct Cases: Decodable {
    struct TestCase: Decodable {
        let framesPerRasterPixel: Int
        let leftFrame: Int
        let impulseFrame: Int
    }
    let tileWidth: Int
    let cases: [TestCase]
}

@main struct GenErikViewport {
    static func main() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let fixtures = try decoder.decode(Cases.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        var differences: [Double] = []
        for fixture in fixtures.cases {
            let framesPerPixel = fixture.framesPerRasterPixel
            let span = framesPerPixel * fixtures.tileWidth
            var samples = [Float](repeating: 0, count: 2 * (fixture.leftFrame + span + 4096))
            samples[2 * fixture.impulseFrame] = 0.25
            samples[2 * fixture.impulseFrame + 1] = 0.25
            let waveform = samples.withUnsafeBufferPointer {
                BandWaveform(interleavedStereo: $0, sampleRate: 44_100, checkCancellation: {})
            }
            let geometry = BandWaveformColumns(
                waveform, left: Double(fixture.leftFrame), span: Double(span),
                pixelWidth: fixtures.tileWidth, height: 256)
            guard let height = geometry.high.max(), height > 0,
                let first = geometry.high.firstIndex(of: height),
                let last = geometry.high.lastIndex(of: height)
            else { preconditionFailure("The high-band crest is missing.") }
            let peak = (Double(first) + Double(last)) / 2 + 0.5
            differences.append(peak - Double(fixture.impulseFrame - fixture.leftFrame) / Double(framesPerPixel))
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(differences))
    }
}
