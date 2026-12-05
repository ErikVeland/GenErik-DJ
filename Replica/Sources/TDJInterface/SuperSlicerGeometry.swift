import Foundation

/// Family order follows NI's 1.5 footage. Target-build parity remains open.
public enum SuperSlicerFamily: String, CaseIterable, Sendable, Identifiable {
    case loopStutter, turntablism, pitch
    public var id: Self { self }
    var title: String {
        switch self {
        case .loopStutter: "Loop Stutter"
        case .turntablism: "Turntablism"
        case .pitch: "Pitch"
        }
    }
    var symbol: String {
        switch self {
        case .loopStutter: "arrow.clockwise"
        case .turntablism: "opticaldisc"
        case .pitch: "music.note"
        }
    }
    static func row(at y: Double) -> Int {
        y < 1.0 / 3 ? 0 : y < 2.0 / 3 ? 1 : 2
    }
    func action(at y: Double) -> SuperSlicerAction {
        let row = Self.row(at: y)
        switch self {
        case .loopStutter: return [.stutterThird, .stutterHalf, .slice][row]
        case .turntablism: return [.brake, .scratch, .reverse][row]
        case .pitch: return [.pitchUp, .slice, .pitchDown][row]
        }
    }
    func label(row: Int) -> String? {
        guard (0..<3).contains(row) else { return nil }
        switch self {
        case .loopStutter: return ["⅓", "½", "Slice"][row]
        case .turntablism: return ["Brake", "Scratch", "Reverse"][row]
        case .pitch: return ["Pitch Up", "Slice", "Pitch Down"][row]
        }
    }
}

enum SuperSlicerAction: Equatable {
    case slice, stutterHalf, stutterThird, brake, scratch, reverse, pitchUp, pitchDown
    var isSliceRepeat: Bool {
        switch self {
        case .slice, .stutterHalf, .stutterThird: true
        default: false
        }
    }
    var sliceFraction: Double {
        switch self {
        case .stutterHalf: 0.5
        case .stutterThird: 1.0 / 3
        default: 1
        }
    }
    /// Brake reserves the bottom tenth of its region for a reachable stop.
    /// Pitch retains its provisional full-surface response.
    func provisionalRate(at y: Double) -> Double {
        switch self {
        case .slice, .stutterHalf, .stutterThird, .scratch: return 1
        case .reverse: return -1
        case .brake: return min(1, max(0, 1 - y / 0.3))
        case .pitchUp, .pitchDown: return pow(2, (0.5 - y) * 2)
        }
    }
}
