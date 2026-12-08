import Foundation

private struct Case: Decodable {
    let name: String
    let guide: [Float]
    let events: [MagneticGridFit.Event]
    let saved: MagneticGridFit.Result?
}

private struct Measurement: Encodable {
    let name: String
    let result: MagneticGridFit.Result?
    let elapsedNanoseconds: UInt64
}

@main struct NativeMagneticGridCheck {
    static func main() throws {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        let cases = try JSONDecoder().decode([Case].self, from: input)
        let output = try cases.map { fixture in
            let start = DispatchTime.now().uptimeNanoseconds
            let result = try MagneticGridFit.fit(fixture.events, guide: fixture.guide, saved: fixture.saved)
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            return Measurement(name: fixture.name, result: result, elapsedNanoseconds: elapsed)
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(output))
    }
}
