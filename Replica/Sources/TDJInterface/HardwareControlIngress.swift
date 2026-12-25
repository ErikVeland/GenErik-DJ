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

enum HardwareHeadphoneControl: Equatable, Sendable {
    case cue(DeckID, selected: Bool?)
    case blend(Double)
}

/// Shared by the native HID and EA workers, including calibration and connection baseline.
struct HardwareZ1ControlRoute: Sendable {
    private var mapper: Z1ControlMapper
    init(mapper: Z1ControlMapper = .init()) { self.mapper = mapper }

    mutating func consume(_ report: Z1InputReport, submit: (HardwareHeadphoneControl) -> Void) -> HardwareZ1Report {
        var cues: Set<DeckID> = []
        // The existing protocol mapper governs order, calibration, MODE and rising edges.
        for action in mapper.consume(report) {
            switch action {
            case .cue(let deck):
                cues.insert(deck)
                submit(.cue(deck, selected: nil))
            case .mixer(.cueBlend, let value, _):
                submit(.blend(value))
            default: break
            }
        }
        return .init(report: report, submittedCues: cues)
    }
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
    private var presentationReceiptPending = false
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
        try submit(.cue(deck, selected: selected))
    }

    func finishPresentationReceipt() {
        lock.lock()
        presentationReceiptPending = false
        lock.unlock()
    }

    @discardableResult func submit(_ control: HardwareHeadphoneControl) throws -> UInt64 {
        let receipt: (UInt64, Date, Date?)
        let notify: Bool
        lock.lock()
        do {
            let now = Date()
            let start = admittedControllerStart ?? policy.controllerStart
            if !policy.entitled, now >= policy.previewEndsAt, let start,
               now >= max(start, policy.previewEndsAt).addingTimeInterval(policy.freeLimit) {
                throw TransportError.protectedDeck
            }
            // No active performance: controller use is not charged until Play starts it.
            let id: UInt64
            switch control {
            case .cue(let deck, let selected): id = try core.submitHardwareCue(deck: deck, selected: selected)
            case .blend(let value): id = try core.submitHardwareCueBlend(value)
            }
            if policy.performanceStart != nil, admittedControllerStart == nil {
                admittedControllerStart = now
            }
            receipt = (id, now, policy.performanceStart)
            notify = !presentationReceiptPending
            presentationReceiptPending = true
        } catch {
            lock.unlock()
            let text = error as? TransportError == .protectedDeck
                ? "Free controller time is up. Use the on-screen controls or unlock Controller Support."
                : "Hardware headphone control was not accepted. " + error.localizedDescription
            onFailure(text)
            throw error
        }
        lock.unlock()
        if notify { onAccepted(receipt.1, receipt.2) }
        return receipt.0
    }
}
