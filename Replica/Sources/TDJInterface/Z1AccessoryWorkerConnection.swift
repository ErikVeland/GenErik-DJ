#if os(iOS)
    import Combine
    import CoreFoundation
    import ExternalAccessory
    import Foundation
    import TDJCore

    /// The original Z1's EASession, byte framing and writes live on one
    /// dedicated run loop. Only Sendable reports and lifecycle events leave it.
    @MainActor final class Z1AccessoryWorkerConnection {
        var onState: ((String, Z1ControlMapper?) -> Void)?
        var onReports: (([HardwareZ1Report]) -> Void)?
        private(set) var isReceiving = false
        private let cueIngress: HardwareControlIngress
        private var enabled = false
        private var worker: Worker?
        private var activeGeneration: UUID?
        private var accessoryID: UInt64?
        private var subscriptions: Set<AnyCancellable> = []
        private var reconnectTask: Task<Void, Never>?
        private var reconnectAttempts = 0

        init(cueIngress: HardwareControlIngress) {
            self.cueIngress = cueIngress
        }

        func start() throws {
            guard !enabled else { return }
            enabled = true
            NIControllerAccessoryConnection.retainAccessoryNotifications()
            NotificationCenter.default.publisher(for: .EAAccessoryDidConnect)
                .receive(on: RunLoop.main).sink { [weak self] notice in
                    guard let self else { return }
                    if let accessory = notice.userInfo?[EAAccessoryKey] as? EAAccessory,
                        accessory.protocolStrings.contains(Z1AccessoryProtocol.identifier) {
                        reconnectAttempts = 0
                    }
                    connect()
                }.store(in: &subscriptions)
            NotificationCenter.default.publisher(for: .EAAccessoryDidDisconnect)
                .receive(on: RunLoop.main).sink { [weak self] _ in
                    guard let self, let accessoryID,
                        !EAAccessoryManager.shared().connectedAccessories.contains(where: {
                            UInt64($0.connectionID) == accessoryID && $0.isConnected
                        })
                    else { return }
                    worker?.stop()
                }.store(in: &subscriptions)
            onState?("Waiting for Z1.", nil)
            connect()
        }

        func stop() {
            guard enabled else { return }
            enabled = false
            subscriptions.removeAll()
            NIControllerAccessoryConnection.releaseAccessoryNotifications()
            reconnectTask?.cancel()
            reconnectTask = nil
            isReceiving = false
            worker?.stop()
            onState?("Z1 disabled", nil)
        }

        func send(_ report: [UInt8]) {
            guard enabled, isReceiving else { return }
            worker?.send(report)
        }

        private func connect() {
            guard enabled, worker == nil else { return }
            guard let accessory = EAAccessoryManager.shared().connectedAccessories.first(where: {
                $0.isConnected && $0.protocolStrings.contains(Z1AccessoryProtocol.identifier)
            }) else { return }
            guard let opened = EASession(accessory: accessory, forProtocol: Z1AccessoryProtocol.identifier),
                opened.inputStream != nil, opened.outputStream != nil else {
                scheduleReconnect("Cannot open Z1. Close Traktor DJ. Then reconnect the controller.")
                return
            }
            reconnectTask?.cancel()
            reconnectTask = nil
            let generation = UUID()
            activeGeneration = generation
            accessoryID = UInt64(accessory.connectionID)
            isReceiving = false
            onState?("Opening the Z1 native connection.", nil)
            // The session has not been scheduled or opened. Its ownership is
            // transferred once, and the UI never reads or writes it again.
            let connection = Worker(session: opened, framing: .init(firmwareRevision: accessory.firmwareRevision),
                cueIngress: cueIngress) { [weak self] event in
                    DispatchQueue.main.async { [weak self] in
                        self?.receive(event, generation: generation)
                    }
                }
            worker = connection
            connection.start()
        }

        private func receive(_ event: Worker.Event, generation: UUID) {
            guard activeGeneration == generation else { return }
            switch event {
            case .state(let message, let mapper, let receiving):
                guard enabled else { return }
                isReceiving = receiving
                onState?(message, mapper)
            case .reports(let reports):
                guard enabled else { return }
                onReports?(reports)
            case .closed(let message):
                activeGeneration = nil
                accessoryID = nil
                worker = nil
                isReceiving = false
                guard enabled else { return }
                scheduleReconnect(message ?? "Z1 disconnected.")
            }
        }

        private func scheduleReconnect(_ message: String) {
            onState?(message, nil)
            guard enabled, reconnectAttempts < 3,
                EAAccessoryManager.shared().connectedAccessories.contains(where: {
                    $0.isConnected && $0.protocolStrings.contains(Z1AccessoryProtocol.identifier)
                }) else { return }
            reconnectTask?.cancel()
            let delay = 250 << reconnectAttempts
            reconnectAttempts += 1
            reconnectTask = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                self?.reconnectTask = nil
                self?.connect()
            }
        }

        deinit {
            worker?.stop()
        }

        /// All mutable protocol state is confined to the run loop. Only the
        /// mailbox (runLoop and stopped) is shared, protected by the lock.
        private final class Worker: NSObject, StreamDelegate, @unchecked Sendable {
            enum Event: Sendable {
                case state(String, Z1ControlMapper?, Bool)
                case reports([HardwareZ1Report])
                case closed(String?)
            }
            private let session: EASession
            private let cueIngress: HardwareControlIngress
            private let publish: @Sendable (Event) -> Void
            private let lock = NSLock()
            private var runLoop: CFRunLoop?
            private var stopped = false
            private var pendingUIFeedback: [UInt8]?
            private var feedbackScheduled = false
            private var decoder: Z1AccessoryProtocol.Decoder
            private var startup = Z1AccessoryProtocol.Startup()
            private var startupSent = false
            private var timeout: Timer?
            private var commands: [[UInt8]] = []
            private var writing: [UInt8] = []
            private var writeOffset = 0
            private var pendingFeedback: [UInt8]?
            private var lastFeedback: [UInt8] = []
            private var receivedInput = false
            private var previousButtons: UInt8?
            private var expeditedCueEnabled = true
            private var failure: String?
            private var opened = false

            init(session: EASession, framing: Z1AccessoryProtocol.Framing, cueIngress: HardwareControlIngress,
                 publish: @escaping @Sendable (Event) -> Void) {
                self.session = session
                self.cueIngress = cueIngress
                self.publish = publish
                self.decoder = .init(framing: framing)
            }

            func start() {
                let thread = Thread { [self] in run() }
                thread.name = "GenErik Original Z1"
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
                if shouldRun, let input = session.inputStream, let output = session.outputStream {
                    // Only this thread ever schedules, reads, writes, or closes
                    // the two streams (including during a disconnect).
                    opened = true
                    for stream in [input as Stream, output as Stream] {
                        stream.delegate = self
                        stream.schedule(in: .current, forMode: .default)
                        stream.open()
                    }
                    armTimeout()
                    if !lock.withLock({ stopped }) { CFRunLoopRun() }
                }
                timeout?.invalidate()
                timeout = nil
                if opened {
                    for stream in [session.inputStream as Stream?, session.outputStream as Stream?].compactMap({ $0 }) {
                        stream.delegate = nil
                        stream.close()
                        stream.remove(from: .current, forMode: .default)
                    }
                }
                lock.withLock {
                    stopped = true
                    runLoop = nil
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
                CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue) { CFRunLoopStop(CFRunLoopGetCurrent()) }
                CFRunLoopWakeUp(loop)
            }

            func send(_ report: [UInt8]) {
                let loop = lock.withLock { () -> CFRunLoop? in
                    guard !stopped, let runLoop else { return nil }
                    pendingUIFeedback = report
                    guard !feedbackScheduled else { return nil }
                    feedbackScheduled = true
                    return runLoop
                }
                guard let loop else { return }
                CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue) { [weak self] in
                    guard let self else { return }
                    let report = lock.withLock {
                        let value = pendingUIFeedback
                        pendingUIFeedback = nil
                        feedbackScheduled = false
                        return value
                    }
                    if let report { queueFeedback(report) }
                }
                CFRunLoopWakeUp(loop)
            }

            private func fail(_ message: String) {
                failure = message
                // Called on the worker: mark the ingress closed before
                // removing streams, so no late callback can submit another Cue.
                lock.withLock { stopped = true }
                CFRunLoopStop(CFRunLoopGetCurrent())
            }

            private func armTimeout() {
                timeout?.invalidate()
                timeout = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
                    self?.fail("Z1 startup failed. Reconnect the controller.")
                }
            }

            func stream(_ aStream: Stream, handle eventCode: Stream.Event) {
                guard !lock.withLock({ stopped }),
                    aStream === session.inputStream || aStream === session.outputStream else { return }
                if eventCode.contains(.errorOccurred) || eventCode.contains(.endEncountered) {
                    fail("The Z1 connection closed. Reconnect the controller.")
                    return
                }
                if !startupSent, session.inputStream?.streamStatus == .open,
                    session.outputStream?.streamStatus == .open {
                    startupSent = true
                    publish(.state("Reading Z1 calibration.", nil, false))
                    enqueueRequest(0xd0)
                }
                if eventCode.contains(.hasBytesAvailable) { readInput() }
                if eventCode.contains(.hasSpaceAvailable) { flushOutput() }
            }

            private func enqueueRequest(_ id: UInt8) {
                guard commands.count < 4 else {
                    fail("Z1 output overload. Reconnect the controller.")
                    return
                }
                commands.append(Z1AccessoryProtocol.request(id, framing: decoder.framing))
                flushOutput()
            }

            private func readInput() {
                guard let input = session.inputStream, !lock.withLock({ stopped }) else { return }
                var bytes = [UInt8](repeating: 0, count: 1024)
                let count = input.read(&bytes, maxLength: bytes.count)
                guard count >= 0 else {
                    fail("Cannot read Z1. Reconnect the controller.")
                    return
                }
                guard count > 0 else { return }
                var reports: [HardwareZ1Report] = []
                do {
                    let frames = try decoder.append(Array(bytes.prefix(count)))
                    for frame in frames {
                        guard !lock.withLock({ stopped }) else { break }
                        if let next = try startup.consume(frame) {
                            if startup.ready {
                                publish(.state("Z1 calibrated. Waiting for control input.", startup.controlMapper, false))
                            }
                            armTimeout()
                            enqueueRequest(next)
                        }
                        if let report = try startup.input(frame) {
                            if !receivedInput {
                                receivedInput = true
                                timeout?.invalidate()
                                timeout = nil
                                publish(.state("Z1 native controls connected.", startup.controlMapper, true))
                            }
                            reports.append(routeCue(report))
                        }
                    }
                } catch {
                    if !reports.isEmpty { publish(.reports(reports)) }
                    fail("Z1 sent an invalid report. Reconnect the controller.")
                    return
                }
                if !reports.isEmpty { publish(.reports(reports)) }
            }

            /// Match Z1ControlMapper's exact rising edges. The first report
            /// establishes baseline; MODE repurposes these buttons for Play.
            /// Keep the original report for all unmigrated controls. Accepted
            /// Cue edges are explicitly marked so UI never toggles them twice.
            private func routeCue(_ report: Z1InputReport) -> HardwareZ1Report {
                let rising = previousButtons.map { report.buttons & ~$0 } ?? 0
                previousButtons = report.buttons
                var submitted: Set<DeckID> = []
                if !report.mode, expeditedCueEnabled {
                    for (mask, deck) in [(UInt8(0x10), DeckID.a), (UInt8(1), DeckID.b)] where rising & mask != 0 {
                        lock.withLock {
                            guard !stopped, expeditedCueEnabled else { return }
                            do {
                                _ = try cueIngress.submitCue(deck: deck)
                                submitted.insert(deck)
                            } catch {
                                // Preserve order relative to the ordinary
                                // fallback. No later expedited edge can pass
                                // this unsubmitted edge before reconnection.
                                expeditedCueEnabled = false
                            }
                        }
                    }
                }
                return .init(report: report, submittedCues: submitted)
            }

            private func queueFeedback(_ report: [UInt8]) {
                guard !lock.withLock({ stopped }), receivedInput, report != lastFeedback,
                    let bytes = try? Z1AccessoryProtocol.feedback(report, framing: decoder.framing) else { return }
                lastFeedback = report
                pendingFeedback = bytes
                flushOutput()
            }

            private func flushOutput() {
                guard !lock.withLock({ stopped }), let output = session.outputStream else { return }
                for _ in 0..<8 {
                    guard output.hasSpaceAvailable else { return }
                    if writing.isEmpty {
                        if !commands.isEmpty {
                            writing = commands.removeFirst()
                        } else if let pending = pendingFeedback {
                            writing = pending
                            pendingFeedback = nil
                        } else {
                            return
                        }
                        writeOffset = 0
                    }
                    let count = writing.withUnsafeBufferPointer {
                        output.write($0.baseAddress!.advanced(by: writeOffset), maxLength: writing.count - writeOffset)
                    }
                    if count < 0 {
                        fail("Cannot write to Z1. Reconnect the controller.")
                        return
                    }
                    if count == 0 { return }
                    writeOffset += count
                    if writeOffset == writing.count {
                        writing.removeAll(keepingCapacity: true)
                        writeOffset = 0
                    }
                }
            }
        }
    }
#endif
