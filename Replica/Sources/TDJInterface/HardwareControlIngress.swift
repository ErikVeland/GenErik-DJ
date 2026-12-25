import Foundation
import TDJCore

/// Immutable permission snapshot supplied by the main-actor StoreAccess owner.
struct HardwareAccessPolicy: Equatable, Sendable {
    let entitled: Bool
    let previewEndsAt: Date
    let performanceStart: Date?
    let controllerStart: Date?
    let freeLimit: TimeInterval

    static let denied = Self(entitled: false, previewEndsAt: .distantPast,
                             performanceStart: .distantPast, controllerStart: .distantPast, freeLimit: 0)
}

struct HardwareZ1Report: Sendable {
    let report: Z1InputReport
    let submittedCues: Set<DeckID>
}

/// Serial admission of time-critical hardware controls, independent of SwiftUI.
/// Every accepted command enters the shared native FIFO once. The render thread
/// never takes this lock, and UI acknowledgement runs only after submission.
final class HardwareControlIngress: @unchecked Sendable {
    private let core: SampleTransport
    private let lock = NSLock()
    private var policy = HardwareAccessPolicy.denied
    private var admittedControllerStart: Date?
    private let onAccepted: @Sendable (Date, Date?) -> Void
    private let onFailure: @Sendable (String) -> Void

    init(core: SampleTransport, onAccepted: @escaping @Sendable (Date, Date?) -> Void = { _, _ in },
         onFailure: @escaping @Sendable (String) -> Void = { _ in }) {
        self.core = core
        self.onAccepted = onAccepted
        self.onFailure = onFailure
    }

    func updateAccess(_ value: HardwareAccessPolicy) {
        lock.lock()
        defer { lock.unlock() }
        if policy.performanceStart != value.performanceStart {
            admittedControllerStart = nil
        }
        if let start = value.controllerStart {
            admittedControllerStart = min(admittedControllerStart ?? start, start)
        }
        policy = value
    }

    /// Zero retries: queue-full or denied is explicit. The caller must not replay
    /// an accepted toggle. Accounting and display receive a separate receipt.
    @discardableResult func submitCue(deck: DeckID, selected: Bool? = nil) throws -> UInt64 {
        let receipt: (UInt64, Date, Date?)
        lock.lock()
        do {
            let now = Date()
            let start = admittedControllerStart ?? policy.controllerStart
            if !policy.entitled, now >= policy.previewEndsAt, let start,
               now >= max(start, policy.previewEndsAt).addingTimeInterval(policy.freeLimit) {
                throw TransportError.protectedDeck
            }
            // No active performance: controller use is not charged until Play starts it.
            let id = try core.submitHardwareCue(deck: deck, selected: selected)
            if policy.performanceStart != nil, admittedControllerStart == nil {
                admittedControllerStart = now
            }
            receipt = (id, now, policy.performanceStart)
        } catch {
            lock.unlock()
            let text = error as? TransportError == .protectedDeck
                ? "Free controller time is up. Use the on-screen controls or unlock Controller Support."
                : "Hardware Cue was not accepted. " + error.localizedDescription
            onFailure(text)
            throw error
        }
        lock.unlock()
        onAccepted(receipt.1, receipt.2)
        return receipt.0
    }
}
