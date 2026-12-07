#if os(macOS)
import Darwin
import TDJCore

@MainActor final class RuntimeHostControlPolicy {
    private let thread = pthread_mach_thread_np(pthread_self())
    private var active = false

    init() throws {
        var timebase = mach_timebase_info_data_t()
        guard mach_timebase_info(&timebase) == KERN_SUCCESS, timebase.numer != 0 else {
            throw TransportError.cache("Cannot read the host control clock.")
        }
        let ticksPerMillisecond = 1_000_000.0 * Double(timebase.denom) / Double(timebase.numer)
        let period = UInt32((20 * ticksPerMillisecond).rounded())
        let computation = UInt32((2 * ticksPerMillisecond).rounded())
        var policy = thread_time_constraint_policy_data_t(
            period: period, computation: computation, constraint: period, preemptible: 1)
        let status = apply(thread_policy_flavor_t(THREAD_TIME_CONSTRAINT_POLICY), to: &policy)
        guard status == KERN_SUCCESS else {
            throw TransportError.cache("Cannot reserve host control time. Mach error \(status).")
        }
        active = true
    }

    func restore() throws {
        guard active else { return }
        var policy = thread_standard_policy_data_t()
        let status = apply(thread_policy_flavor_t(THREAD_STANDARD_POLICY), to: &policy)
        guard status == KERN_SUCCESS else {
            throw TransportError.cache("Cannot restore host control scheduling. Mach error \(status).")
        }
        active = false
    }

    private func apply<Policy>(_ flavor: thread_policy_flavor_t, to policy: inout Policy) -> kern_return_t {
        withUnsafeMutableBytes(of: &policy) { bytes in
            let words = bytes.bindMemory(to: integer_t.self)
            return thread_policy_set(thread, flavor, words.baseAddress!, mach_msg_type_number_t(words.count))
        }
    }
}
#endif
