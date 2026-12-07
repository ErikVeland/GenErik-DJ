import Foundation
import Testing

@testable import TDJInterface

private struct LoaderReferenceCase: Codable {
    let start: Double
    let end: Double
    let travel: Double
    let edge: Double?
    var deck: String?
}

@Test func offlineFidelityLoader() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let input = environment["GENERIK_FIDELITY_LOADER_INPUT"],
        let output = environment["GENERIK_FIDELITY_LOADER_OUTPUT"] else { return }
    let inputs = try JSONDecoder().decode([LoaderReferenceCase].self, from: Data(contentsOf: URL(fileURLWithPath: input)))
    let actual = inputs.map { input in
        let height = 128.0
        let start = SurfacePoint(id: 1, x: 0.5, y: 0.5 + input.start / height)
        let end = SurfacePoint(id: 1, x: 0.5, y: 0.5 + input.end / height)
        var loader = LoadSliderGestureSession()
        _ = loader.handle(.init(phase: .began, points: [start], ending: []),
                          height: height, maximumTravel: input.travel, edgeTapThreshold: input.edge,
                          requiresKnobContact: true)
        let deck = loader.handle(.init(phase: .ended, points: [end], ending: [end.id]),
                                 height: height, maximumTravel: input.travel, edgeTapThreshold: input.edge,
                                 requiresKnobContact: true)
        var result = input
        result.deck = deck.map { $0 == .a ? "a" : "b" }
        return result
    }
    try JSONEncoder().encode(actual).write(to: URL(fileURLWithPath: output), options: .atomic)
}
