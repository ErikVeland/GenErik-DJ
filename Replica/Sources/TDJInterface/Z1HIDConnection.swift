#if os(macOS)
    import CoreFoundation
    import Foundation
    import IOKit.hid
    import TDJCore

    /// Opt-in original Z1 transport. The dedicated input run loop owns every
    /// IOHID reference and buffer. UI receives only ordered value-type events.
    @MainActor final class Z1HIDConnection {
        private(set) var isReceiving = false
        var onReports: (([HardwareZ1Report]) -> Void)?
        var onState: ((String, Z1CrossfaderCalibration?) -> Void)?
        private let cueIngress: HardwareControlIngress
        private var worker: Worker?
        private var generation: UUID?

        init(cueIngress: HardwareControlIngress) {
            self.cueIngress = cueIngress
        }

        func start() throws {
            guard worker == nil else { return }
            let id = UUID()
            generation = id
            isReceiving = false
            onState?("Waiting for original Z1", nil)
            let connection = Worker(cueIngress: cueIngress) { [weak self] event in
                DispatchQueue.main.async { [weak self] in
                    self?.receive(event, generation: id)
                }
            }
            worker = connection
            connection.start()
        }

        func stop() {
            generation = nil
            isReceiving = false
            worker?.stop()
            worker = nil
            onState?("Z1 disabled", nil)
        }

        func send(_ report: [UInt8]) {
            guard isReceiving else { return }
            worker?.send(report)
        }

        private func receive(_ event: Worker.Event, generation id: UUID) {
            guard generation == id else { return }
            switch event {
            case .state(let message, let calibration, let connected):
                isReceiving = connected
                onState?(message, calibration)
            case .report(let delivery):
                onReports?([delivery])
            case .closed(let failure):
                generation = nil
                worker = nil
                isReceiving = false
                if let failure { onState?(failure, nil) }
            }
        }

        deinit { worker?.stop() }

        /// The lock covers only lifetime/feedback mailbox and admission versus
        /// close. HID APIs and protocol state are confined to the run loop.
        private final class Worker: @unchecked Sendable {
            enum Event: Sendable {
                case state(String, Z1CrossfaderCalibration?, Bool)
                case report(HardwareZ1Report)
                case closed(String?)
            }
            private let cueIngress: HardwareControlIngress
            private let publish: @Sendable (Event) -> Void
            private let lock = NSLock()
            private var runLoop: CFRunLoop?
            private var stopped = false
            private var feedbackScheduled = false
            private var pendingFeedback: [UInt8]?
            private var manager: IOHIDManager?
            private var device: IOHIDDevice?
            private var input: UnsafeMutablePointer<UInt8>?
            private var lastOutput: [UInt8] = []
            private var previousButtons: UInt8?
            private var expeditedCueEnabled = true

            init(cueIngress: HardwareControlIngress, publish: @escaping @Sendable (Event) -> Void) {
                self.cueIngress = cueIngress
                self.publish = publish
            }

            func start() {
                let thread = Thread { [self] in run() }
                thread.name = "GenErik Original Z1 HID"
                thread.qualityOfService = .userInteractive
                thread.start()
            }

            private func run() {
                let loop = CFRunLoopGetCurrent()!
                var context = CFRunLoopSourceContext()
                context.perform = { _ in }
                guard let source = CFRunLoopSourceCreate(nil, 0, &context) else {
                    publish(.closed("Cannot start the Z1 controller input worker."))
                    return
                }
                CFRunLoopAddSource(loop, source, .defaultMode)
                let shouldRun = lock.withLock {
                    runLoop = loop
                    return !stopped
                }
                var failure: String?
                if shouldRun {
                    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 128)
                    input = buffer
                    let hid = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
                    manager = hid
                    IOHIDManagerSetDeviceMatching(
                        hid, [kIOHIDVendorIDKey: 0x17cc, kIOHIDProductIDKey: 0x1210] as CFDictionary)
                    let opaque = Unmanaged.passUnretained(self).toOpaque()
                    IOHIDManagerRegisterDeviceMatchingCallback(
                        hid,
                        { context, result, _, device in
                            guard result == kIOReturnSuccess, let context else { return }
                            Unmanaged<Worker>.fromOpaque(context).takeUnretainedValue().attach(device)
                        }, opaque)
                    IOHIDManagerRegisterDeviceRemovalCallback(
                        hid,
                        { context, _, _, device in
                            guard let context else { return }
                            Unmanaged<Worker>.fromOpaque(context).takeUnretainedValue().detach(device)
                        }, opaque)
                    IOHIDManagerScheduleWithRunLoop(hid, loop, CFRunLoopMode.defaultMode.rawValue)
                    let result = IOHIDManagerOpen(hid, IOOptionBits(kIOHIDOptionsTypeNone))
                    if result == kIOReturnSuccess {
                        if !lock.withLock({ stopped }) { CFRunLoopRun() }
                    } else {
                        failure = "Cannot open original Z1 HID (\(result))."
                    }

                    // Cancellation and unscheduling happen on the callback
                    // thread, before its context and input buffer are freed.
                    if let device {
                        IOHIDDeviceRegisterInputReportCallback(device, buffer, 128, nil, nil)
                    }
                    IOHIDManagerRegisterDeviceMatchingCallback(hid, nil, nil)
                    IOHIDManagerRegisterDeviceRemovalCallback(hid, nil, nil)
                    IOHIDManagerUnscheduleFromRunLoop(hid, loop, CFRunLoopMode.defaultMode.rawValue)
                    IOHIDManagerClose(hid, IOOptionBits(kIOHIDOptionsTypeNone))
                    device = nil
                    manager = nil
                    input = nil
                    buffer.deallocate()
                }
                lock.withLock {
                    stopped = true
                    runLoop = nil
                    pendingFeedback = nil
                    feedbackScheduled = false
                }
                CFRunLoopRemoveSource(loop, source, .defaultMode)
                publish(.closed(failure))
            }

            func stop() {
                let loop = lock.withLock {
                    stopped = true
                    return runLoop
                }
                guard let loop else { return }
                CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue) {
                    CFRunLoopStop(CFRunLoopGetCurrent())
                }
                CFRunLoopWakeUp(loop)
            }

            func send(_ report: [UInt8]) {
                let loop = lock.withLock { () -> CFRunLoop? in
                    guard !stopped, let runLoop else { return nil }
                    pendingFeedback = report
                    guard !feedbackScheduled else { return nil }
                    feedbackScheduled = true
                    return runLoop
                }
                guard let loop else { return }
                CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue) { [weak self] in
                    guard let self else { return }
                    let report = lock.withLock {
                        let value = pendingFeedback
                        pendingFeedback = nil
                        feedbackScheduled = false
                        return value
                    }
                    if let report { sendFeedback(report) }
                }
                CFRunLoopWakeUp(loop)
            }

            private func detach(_ removed: IOHIDDevice) {
                guard device == removed else { return }
                if let input { IOHIDDeviceRegisterInputReportCallback(removed, input, 128, nil, nil) }
                device = nil
                previousButtons = nil
                expeditedCueEnabled = true
                lastOutput = []
                publish(.state("Z1 disconnected", nil, false))
            }

            private func attach(_ candidate: IOHIDDevice) {
                guard device == nil, let input, !lock.withLock({ stopped }) else { return }
                device = candidate
                previousButtons = nil
                expeditedCueEnabled = true
                lastOutput = []
                var feature = [UInt8](repeating: 0, count: 33)
                feature[0] = 0xd2
                var length = feature.count
                let result = feature.withUnsafeMutableBufferPointer {
                    IOHIDDeviceGetReport(candidate, kIOHIDReportTypeFeature, 0xd2, $0.baseAddress!, &length)
                }
                let payload: [UInt8]
                if length == 33 && feature[0] == 0xd2 {
                    payload = Array(feature[1..<33])
                } else if length == 32 {
                    payload = Array(feature.prefix(32))
                } else {
                    payload = []
                }
                let calibration = result == kIOReturnSuccess ? try? Z1CrossfaderCalibration(featureD2: payload) : nil
                guard !lock.withLock({ stopped }) else { return }
                publish(.state(
                    calibration == nil
                        ? "Z1 connected; crossfader calibration unavailable" : "Z1 connected · hardware validation pending",
                    calibration, true))
                IOHIDDeviceRegisterInputReportCallback(
                    candidate, input, 128,
                    { context, result, sender, _, reportID, bytes, length in
                        guard result == kIOReturnSuccess, reportID == 1, (0...128).contains(length),
                            let context else { return }
                        let worker = Unmanaged<Worker>.fromOpaque(context).takeUnretainedValue()
                        guard let device = worker.device,
                            sender == nil || sender == Unmanaged.passUnretained(device).toOpaque() else { return }
                        let data = Array(UnsafeBufferPointer(start: bytes, count: length))
                        let complete = data.count == 29 ? [UInt8(1)] + data : data
                        guard let report = try? Z1InputReport(bytes: complete) else { return }
                        worker.route(report)
                    }, Unmanaged.passUnretained(self).toOpaque())
            }

            private func route(_ report: Z1InputReport) {
                // The first packet sets the baseline. Only non-MODE rising
                // edges on 0x10/0x01 are Cue; MODE maps them to Play.
                let delivery = lock.withLock { () -> HardwareZ1Report? in
                    guard !stopped else { return nil }
                    let rising = previousButtons.map { report.buttons & ~$0 } ?? 0
                    previousButtons = report.buttons
                    var submitted: Set<DeckID> = []
                    if !report.mode, expeditedCueEnabled {
                        for (mask, deck) in [(UInt8(0x10), DeckID.a), (UInt8(1), DeckID.b)] where rising & mask != 0 {
                            guard expeditedCueEnabled else { break }
                            do {
                                _ = try cueIngress.submitCue(deck: deck)
                                submitted.insert(deck)
                            } catch {
                                // An unsubmitted edge falls back to ordered
                                // UI handling; no later edge may pass it.
                                expeditedCueEnabled = false
                            }
                        }
                    }
                    return .init(report: report, submittedCues: submitted)
                }
                if let delivery { publish(.report(delivery)) }
            }

            private func sendFeedback(_ bytes: [UInt8]) {
                guard !lock.withLock({ stopped }), let device, bytes.count == 22, bytes != lastOutput else { return }
                let result = bytes.withUnsafeBufferPointer {
                    IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0x80, $0.baseAddress!, bytes.count)
                }
                if result == kIOReturnSuccess { lastOutput = bytes }
            }
        }
    }
#endif
