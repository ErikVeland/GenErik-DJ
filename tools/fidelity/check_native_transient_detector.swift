import Foundation

private struct Measurement: Encodable {
    let events: [MagneticGridFit.Event]
    let grid: MagneticGridFit.Result?
    let detectorNanoseconds: UInt64
}

@main struct NativeTransientCheck {
    static func main() async throws {
        if CommandLine.arguments.dropFirst().first == "--lifecycle" {
            try await checkLifecycle()
            return
        }
        let input = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]), options: .mappedIfSafe)
        let block = Int(CommandLine.arguments[2])!
        precondition(input.count.isMultiple(of: 4) && block > 0)
        let start = DispatchTime.now().uptimeNanoseconds
        let detector = try MagneticTransientDetector()
        try input.withUnsafeBytes { bytes in
            let samples = bytes.bindMemory(to: Int16.self)
            for start in stride(from: 0, to: samples.count, by: block * 2) {
                let end = min(samples.count, start + block * 2)
                try detector.consume(UnsafeBufferPointer(rebasing: samples[start..<end]))
            }
        }
        let events = try detector.finish()
        let duration = DispatchTime.now().uptimeNanoseconds - start
        let guide: [Float] = [0.75, 1.25, 1.75, 2.25]
        let grid = try MagneticGridFit.fit(events, guide: guide, saved: .init(bpm: 124, anchorTicks: 2048))
        let measurement = Measurement(events: events, grid: grid, detectorNanoseconds: duration)
        FileHandle.standardOutput.write(try JSONEncoder().encode(measurement))
    }

    private static func checkLifecycle() async throws {
        let detector = try MagneticTransientDetector()
        do {
            try [Int16](repeating: 0, count: 3).withUnsafeBufferPointer { try detector.consume($0) }
            fatalError("An incomplete stereo frame was accepted.")
        } catch MagneticTransientDetector.InputError.incompleteStereoFrame {
        }

        let silence = [Int16](repeating: 0, count: 16_386)
        try silence.withUnsafeBufferPointer { try detector.consume($0) }
        let first = try detector.finish()
        let second = try detector.finish()
        precondition(first.isEmpty && second.isEmpty)
        do {
            try silence.withUnsafeBufferPointer { try detector.consume($0) }
            fatalError("A finished detector accepted another block.")
        } catch MagneticTransientDetector.InputError.alreadyFinished {
        }

        let cancelled = Task {
            let uncheckedDetector = try MagneticTransientDetector()
            withUnsafeCurrentTask { $0?.cancel() }
            try silence.withUnsafeBufferPointer { try uncheckedDetector.consume($0) }
        }
        do {
            try await cancelled.value
            fatalError("A cancelled detector accepted a block.")
        } catch is CancellationError {
        }
        print("Verified malformed input, incomplete tail, repeated finish and cancellation.")
    }
}
