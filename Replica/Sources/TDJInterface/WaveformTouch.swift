import SwiftUI
import TDJCore

private struct WaveformContactChangedKey: EnvironmentKey {
    static let defaultValue: (@MainActor (DeckID, Bool) -> Void)? = nil
}

extension EnvironmentValues {
    var waveformContactChanged: (@MainActor (DeckID, Bool) -> Void)? {
        get { self[WaveformContactChangedKey.self] }
        set { self[WaveformContactChangedKey.self] = newValue }
    }
}

/// Contact arbitration for the waveform, grid editor and slicer.
struct WaveformTouch: View {
    static let systemCancellation = TouchSurfaceSystemCancellation.releaseContacts
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let span: Double
    var onZoom: (Double) -> Void = { _ in }
    @State private var session = WaveformGestureSession()
    @AppStorage(BrowserSettings.superSlicerKey) private var superSlicerEnabled = true
    @Environment(\.waveformContactChanged) private var contactChanged
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.touchSurfaceInputGate) private var inputGate
    @Environment(\.performanceDisplayFrames) private var displayFrames
    var body: some View {
        let _ = session.inputGate = inputGate
        let _ = session.displayFrames = displayFrames
        let preparationSpan = model.frozen.contains(deck) && !model.usesSuperSlicer(deck: deck, enabled: superSlicerEnabled)
            && scenePhase == .active ? span : nil
        TouchSurface(geometryPolicy: .retainContactSpace, systemCancellation: Self.systemCancellation) {
            session.handle(
                $0, model: model, deck: deck, span: span, superSlicerEnabled: superSlicerEnabled,
                onZoom: onZoom)
            guard let contactChanged else { return }
            switch $0.phase {
            case .began: contactChanged(deck, true)
            case .ended: if $0.remaining.isEmpty { contactChanged(deck, false) }
            case .cancelled: contactChanged(deck, false)
            case .moved: break
            }
        }.accessibilityLabel("Deck \(deck.rawValue) waveform").onDisappear {
            session.cancel(model: model, deck: deck, onZoom: onZoom)
            contactChanged?(deck, false)
            model.setFreezeWaveformPreparationSpan(nil, deck: deck, owner: ObjectIdentifier(session))
        }.onChange(of: preparationSpan, initial: true) { _, span in
            model.setFreezeWaveformPreparationSpan(span, deck: deck, owner: ObjectIdentifier(session))
        }.onChange(of: scenePhase) { _, phase in
            if phase != .active {
                session.cancel(model: model, deck: deck, onZoom: onZoom)
                contactChanged?(deck, false)
            }
        }
    }
}

enum WaveformZoom {
    static func frames(_ proposed: Double, sampleRate: Double, frameCount: Double) -> Double {
        max(min(sampleRate, frameCount), min(frameCount, proposed))
    }
}

enum GridPhaseRelease {
    static func interval(from start: Double, to end: Double, width: Double, span: Double, sampleRate: Double) -> Double {
        let step = GridWaveformCoordinates.ticksPerColumn(width: width, span: span, sampleRate: sampleRate)
        return interval(from: start, to: end, width: width, step: step)
    }

    static func interval(from start: Double, to end: Double, width: Double, step: Double) -> Double {
        let clockRate = FixedGridOriginEdit.clockRate
        let points = (Float(start * width) - Float(end * width)).rounded(.towardZero)
        let seconds = Float(Double(points) * step / clockRate)
        return (Double(seconds) * clockRate).rounded(.towardZero)
    }

    static func guideTimestamps(center: Double, width: Double, span: Double, grid: BeatGrid) -> (left: Double, right: Double) {
        let centerTicks = (center / grid.sampleRate * FixedGridOriginEdit.clockRate).rounded(.towardZero)
        let step = GridWaveformCoordinates.ticksPerColumn(width: width, span: span, sampleRate: grid.sampleRate)
        return guideTimestamps(centerTicks: centerTicks, width: width, step: step, bpm: grid.bpm)
    }

    static func guideTimestamps(centerTicks: Double, width: Double, step: Double, bpm: Double) -> (left: Double, right: Double) {
        let left = centerTicks + GridWaveformCoordinates.guideColumn(at: GridInspectionViewport.guideStart, width: width) * step
        return (left, left + FixedGridOriginEdit.waveformTicks(for: 4, bpm: bpm))
    }

    static func usesMagneticFit(interval: Double, guides: (left: Double, right: Double)) -> Bool {
        let clockRate = FixedGridOriginEdit.clockRate
        // TDJ1 converts each timestamp before it subtracts the guide positions.
        let period = (guides.right / clockRate - guides.left / clockRate) * 0.25
        return period > 0 && abs(interval / clockRate) > period * 0.15
    }
}

enum GridWaveformCoordinates {
    static func column(at point: Float, width: Double) -> Double {
        Double((point - Float(width) / 2).rounded(.towardZero))
    }

    static func guideColumn(at fraction: Double, width: Double) -> Double {
        column(at: Float(fraction) * Float(width), width: width)
    }

    static func ticksPerColumn(width: Double, span: Double, sampleRate: Double) -> Double {
        (span / sampleRate * FixedGridOriginEdit.clockRate / width).rounded(.towardZero)
    }

    static func timestamp(atPoint point: Float, center: Double, width: Double, span: Double, sampleRate: Double) -> Double {
        let centerTicks = (center / sampleRate * FixedGridOriginEdit.clockRate).rounded(.towardZero)
        return centerTicks + column(at: point, width: width) * ticksPerColumn(width: width, span: span, sampleRate: sampleRate)
    }

    static func pinchGuide(center: Double, width: Double, span: Double, sampleRate: Double) -> MagneticGridGuide {
        let centerTicks = (center / sampleRate * FixedGridOriginEdit.clockRate).rounded(.towardZero)
        return pinchGuide(centerTicks: centerTicks, width: width, step: ticksPerColumn(width: width, span: span, sampleRate: sampleRate))
    }

    static func pinchGuide(centerTicks: Double, width: Double, step: Double) -> MagneticGridGuide {
        let left = centerTicks + guideColumn(at: GridInspectionViewport.guideStart, width: width) * step
        let right = centerTicks + guideColumn(at: GridInspectionViewport.guideEnd, width: width) * step
        return MagneticGridGuide(leftTicks: left, rightTicks: right, edit: .tempoFit)
    }
}

struct FixedGridPinchGeometry {
    struct Placement {
        let centerTicks: Double
        let ticksPerColumn: Double
        let bpm: Double
    }

    private static let columnsPerSecond = 44_100.0 / 256
    private static let clockRate = FixedGridOriginEdit.clockRate
    let width: Double
    private let firstTicks: Double
    private let secondTicks: Double
    private let guideWidth: Float
    private let minimumScale: Float
    private let maximumScale: Float

    init(first: Double, second: Double, center: Double, width: Double, span: Double, sampleRate: Double,
        firstSourceTicks: Double? = nil, secondSourceTicks: Double? = nil
    ) {
        self.width = width
        let base = (center / sampleRate * Self.clockRate).rounded(.towardZero)
        let step = GridWaveformCoordinates.ticksPerColumn(width: width, span: span, sampleRate: sampleRate)
        firstTicks = firstSourceTicks ?? (base + GridWaveformCoordinates.column(at: Float(first * width), width: width) * step)
        secondTicks = secondSourceTicks ?? (base + GridWaveformCoordinates.column(at: Float(second * width), width: width) * step)
        let left = Float(GridInspectionViewport.guideStart) * Float(width)
        let right = Float(GridInspectionViewport.guideEnd) * Float(width)
        guideWidth = right - left
        minimumScale = Self.defaultBounds(Float(Double(guideWidth) / (6 * Self.columnsPerSecond)))
        maximumScale = Self.defaultBounds(Float(Double(guideWidth) / (0.96 * Self.columnsPerSecond)))
    }

    func placement(first: Double, second: Double) -> Placement {
        let firstPoint = Float(first * width)
        let secondPoint = Float(second * width)
        let sourceDistance = abs(secondTicks - firstTicks) / Self.clockRate
        let scale = sourceDistance == 0 ? 1 : boundedScale(Float(Double(abs(secondPoint - firstPoint))
            / (sourceDistance * Self.columnsPerSecond)))
        let midpoint = ((firstTicks + secondTicks) / 2).rounded(.towardZero)
        let offset = Float(width) / 2 - (firstPoint + secondPoint) / 2
        let centerTicks = midpoint + (Double(offset) * Self.columnStep(scale)).rounded(.towardZero)
        let step = Self.columnStep(boundedScale(scale))
        let columnsPerSecond = Float(Self.clockRate / step)
        let bpm = Float(Double(columnsPerSecond) * 60 / Double(guideWidth / 4))
        return Placement(centerTicks: centerTicks, ticksPerColumn: step, bpm: Double(bpm))
    }

    private func boundedScale(_ scale: Float) -> Float { min(maximumScale, max(minimumScale, scale)) }

    private static func defaultBounds(_ scale: Float) -> Float { min(16, max(0.09215, scale)) }

    private static func columnStep(_ scale: Float) -> Double {
        (1 / Double(scale) / columnsPerSecond * clockRate).rounded(.towardZero)
    }
}

enum GridWaveformTap {
    static func interval(at x: Double, width: Double, span: Double, grid: BeatGrid) -> Int? {
        guard (0...1).contains(x), width.isFinite, width > 0, span.isFinite, span > 0 else { return nil }
        let point = Float(x * width)
        let ticksPerColumn = GridWaveformCoordinates.ticksPerColumn(width: width, span: span, sampleRate: grid.sampleRate)
        let columnsFromGuide = GridWaveformCoordinates.column(at: point, width: width)
            - GridWaveformCoordinates.guideColumn(at: GridInspectionViewport.guideStart, width: width)
        let ticksFromGuide = columnsFromGuide * ticksPerColumn
        let guideTicks = FixedGridOriginEdit.waveformTicks(for: 4, bpm: grid.bpm)
        guard ticksPerColumn > 0, ticksFromGuide >= 0, ticksFromGuide <= guideTicks else {
            return nil
        }
        let section = Float(Double(point) * 6 / Double(Float(width)))
        return Int(exactly: section.rounded(.towardZero)).map { $0 - 1 }
    }
}

@MainActor final class WaveformGestureSession: PerformanceDisplayFrameClient {
    private struct GridPinch {
        let first: Int
        let second: Int
        let distance: Double
        let midpointOffset: Double
        let span: Double
        var lastSpan: Double
        let geometry: FixedGridPinchGeometry?
        var lastPlacement: FixedGridPinchGeometry.Placement?
    }
    private struct GridPinchContinuation {
        let origin: Double
        var current: Double
        let width: Double
        let step: Double
        let pinchCenterTicks: Double
    }
    private struct LoopDrag {
        enum Release { case held, oneLifted, finished }

        let first: SurfacePoint
        let second: SurfacePoint
        let bounds: ClosedRange<Double>
        let frameCount: Double
        var tap: (deadline: Double, width: Double)?
        var release = Release.held
        var dismiss = false
        var lastBounds: ClosedRange<Double>?

        func contains(_ id: Int) -> Bool { id == first.id || id == second.id }

        func selection(
            _ p: SurfacePoint, _ q: SurfacePoint, span: Double, timing: BeatTiming?
        ) -> ClosedRange<Double>? {
            func unit(_ frame: Double) -> Double { timing?.beat(atFrame: frame) ?? frame }
            func frame(_ unit: Double) -> Double { timing?.frame(atBeat: unit) ?? unit }
            let baseline = max(0.01, abs(second.x - first.x))
            let ratio = max(0.0625, min(16, abs(q.x - p.x) / baseline))
            let scale = pow(2, log2(ratio).rounded())
            let midpoint = (p.x + q.x - first.x - second.x) / 2
            let origin = unit(bounds.lowerBound)
            let length = unit(bounds.upperBound) - origin
            let requestedLength = max(timing == nil ? 1 : 0.25, length * scale)
            let requestedShift = (unit(bounds.lowerBound + midpoint * span) - origin).rounded()
            let firstShift = ceil(unit(0) - origin - 1e-9)
            let lastShift = floor(unit(frameCount) - origin - min(length, requestedLength) + 1e-9)
            let shift = min(lastShift, max(firstShift, requestedShift))
            if shift == 0 && scale == 1 { return bounds }

            // Move on the beat grid. Keep the start of a centred resize, even at the file end.
            let start = max(0, frame(origin + shift))
            let end = min(frameCount, frame(origin + shift + requestedLength))
            guard end - start >= 1 else { return nil }
            return start...end
        }
    }
    private var gridPinch: GridPinch?
    private var gridPinchContinuation: GridPinchContinuation?
    private var gridDragSpan: Double?
    private var loopDrag: LoopDrag?
    private var initial: [SurfacePoint] = []
    private var firstTouchTime: Double = 0
    private var center: Double = 0
    private var initialGrid: BeatGrid?
    private var gridEditBaseline: BeatGrid?
    private var rebaseGridDrag = false
    private var carriedGridEdit: BeatGridEdit?
    private var audition = false
    private var moved = false
    private var originalLoop: ClosedRange<Double>?
    private var fittedLoopSliceFrames: Double?
    private var initialTiming: BeatTiming?
    private var ordinaryFreezeRegions: [Int: Int] = [:]
    private var movedFreezeContacts: Set<Int> = []
    private var padPreviewDragStarted = false
    private var ordinaryFreezeRegion: Int?
    private var lastSlice: Range<Double>?
    private var lastAction: SuperSlicerAction?
    private var activeTrack: String?
    private var activeLoad: UUID?
    private var activeSelection: UUID?
    private var editingAtStart = false
    private var frozenAtStart = false
    private var superSlicerEnabledAtStart = true
    private var familyAtStart: SuperSlicerFamily?
    private var ignoringContacts = false
    private var lastScratchX: Double?
    private var lastScratchTime: TimeInterval?
    private var scratchContact: Int?
    private var gestureSpan = TouchGestureValue()
    private var motion: WaveformDragMotion?
    private var scratchResponse = WaveformScratchResponse()
    private var motionTask: Task<Void, Never>?
    private var directActive = false
    private var beganStopped = false
    weak var inputGate: TouchSurfaceInputGate?
    weak var displayFrames: PerformanceDisplayFrames?
    private weak var throwClock: PerformanceDisplayFrames?
    private weak var throwModel: ReplicaModel?
    private var throwDeck: DeckID?
    private var coast: WaveformCoast?
    private var lastThrowFrameTime: TimeInterval = 0

    private func releaseAudition(model: ReplicaModel, deck: DeckID) {
        if frozenAtStart {
            guard model.slicerWaveformContacts[deck]?.owner == ObjectIdentifier(self) else { return }
            model.slicerWaveformContacts[deck] = nil
        }
        model.releaseWaveformTouch(deck: deck, frozen: frozenAtStart)
    }

    func cancel(
        model: ReplicaModel, deck: DeckID, onZoom: (Double) -> Void, untilRelease: Bool = false
    ) {
        let ownsGrid = model.gridWaveformContacts[deck] == ObjectIdentifier(self)
        stopMotion(model: model, deck: deck)
        if !initial.isEmpty, activeTrack == model.loaded[deck], activeLoad == model.loadIdentity(deck) {
            if padPreviewDragStarted {
                model.updatePadPreviewDrag(ObjectIdentifier(self), deck: deck, lifted: true, cancelled: true)
            }
            if audition { releaseAudition(model: model, deck: deck) }
            if ownsGrid, model.editing.contains(deck) {
                if let pinch = gridPinch, pinch.lastSpan != pinch.span { onZoom(pinch.span) }
                model.viewport[deck] = center
            }
            if let loopDrag, loopDrag.release != .finished {
                if let originalLoop {
                    model.setLoop(start: originalLoop.lowerBound, end: originalLoop.upperBound, deck: deck)
                } else {
                    model.perform(.loop, deck: deck, enabled: false)
                }
            }
        }
        if model.slicerWaveformContacts[deck]?.owner == ObjectIdentifier(self) { model.slicerWaveformContacts[deck] = nil }
        audition = false
        initial = []
        ordinaryFreezeRegions.removeAll(keepingCapacity: true)
        movedFreezeContacts.removeAll(keepingCapacity: true)
        padPreviewDragStarted = false
        ordinaryFreezeRegion = nil
        gridPinch = nil
        gridPinchContinuation = nil
        gridDragSpan = nil
        loopDrag = nil
        ignoringContacts = untilRelease
        if ownsGrid { model.refitReleasedGridInspection(deck: deck) }
    }

    @discardableResult private func recordFreezeMovement(_ event: SurfaceEvent) -> Bool {
        var changed = false
        for point in event.points where event.changed?.contains(point.id) != false && ordinaryFreezeRegions[point.id] != nil {
            guard point.x.isFinite, point.x != initial.first(where: { $0.id == point.id })?.x else { continue }
            movedFreezeContacts.insert(point.id)
            changed = true
        }
        return changed
    }

    private func handleOrdinaryFreeze(
        _ event: SurfaceEvent, model: ReplicaModel, deck: DeckID, center: Double, span: Double,
        regionAtColumn: (Int) -> Range<Double>?
    ) {
        var entry: (column: Int, frame: Double)?
        var releasesRegion = false
        switch event.phase {
        case .began, .moved:
            if event.phase == .moved { recordFreezeMovement(event) }
            for point in event.points where event.changed?.contains(point.id) != false {
                let column = point.x.isFinite ? Int(min(0.999, max(0, point.x)) * 8) : nil
                if let column, ordinaryFreezeRegions[point.id] == column { continue }
                guard let column, let region = regionAtColumn(column) else {
                    if let previous = ordinaryFreezeRegions.removeValue(forKey: point.id) {
                        movedFreezeContacts.remove(point.id)
                        releasesRegion = releasesRegion || previous == ordinaryFreezeRegion
                    }
                    continue
                }
                // The last region press owns the read, including a new touch in the same region.
                ordinaryFreezeRegions[point.id] = column
                entry = (column, region.lowerBound)
            }
        case .ended:
            for id in event.ending {
                movedFreezeContacts.remove(id)
                if let column = ordinaryFreezeRegions.removeValue(forKey: id) {
                    releasesRegion = releasesRegion || column == ordinaryFreezeRegion
                }
            }
            if event.remaining.isEmpty { initial = [] }
        case .cancelled:
            return
        }

        if let entry {
            if !audition { model.takeSlicerWaveformContact(ObjectIdentifier(self), deck: deck, ordinaryFreeze: true) }
            let subdivision = initialTiming.map {
                max(0, $0.beat(atFrame: center + span / 2) - $0.beat(atFrame: center - span / 2)) / 8
            } ?? 0
            model.perform(.touch, deck: deck, value: entry.frame,
                          quantum: model.performance.quantize, freezeSubdivision: subdivision, retargetFreeze: audition)
            ordinaryFreezeRegion = entry.column
            audition = true
        } else if releasesRegion {
            releaseAudition(model: model, deck: deck)
            ordinaryFreezeRegion = nil
            audition = false
        }
    }

    func stopMotion(model: ReplicaModel, deck: DeckID) {
        if model.gridWaveformContacts[deck] == ObjectIdentifier(self) {
            model.gridWaveformContacts[deck] = nil
            model.gridGestureDraft[deck] = nil
        }
        if model.waveformThrowCancellations[deck]?.owner == ObjectIdentifier(self) {
            model.waveformThrowCancellations[deck] = nil
        }
        motionTask?.cancel()
        motionTask = nil
        throwClock?.remove(self)
        throwClock = nil
        throwModel = nil
        throwDeck = nil
        coast = nil
        let frame = motion?.frame
        motion = nil
        guard directActive else { return }
        directActive = false
        audition = false
        // Do not let a stale display client release or land a newer gesture.
        guard model.waveformDragOwners[deck] == ObjectIdentifier(self) else { return }
        model.waveformDragOwners[deck] = nil
        if activeTrack == model.loaded[deck], activeLoad == model.loadIdentity(deck) {
            model.previewing.remove(deck)
            if let frame {
                drop(at: frame, model: model, deck: deck)
            } else {
                model.perform(.touch, deck: deck, enabled: false)
            }
        }
    }
    private func drop(at frame: Double, model: ReplicaModel, deck: DeckID) {
        let target = model.boundedFrame(frame, deck: deck)
        do {
            try model.playback.dropWaveform(at: target, snap: !beganStopped && model.performance.snapPlayingWaveform, deck: deck)
            model.previewing.remove(deck)
            model.viewport[deck] = target
            model.refreshPlayback()
        } catch { model.status = error.localizedDescription }
    }
    private func applyMotion(_ motion: WaveformDragMotion, elapsed: TimeInterval, model: ReplicaModel, deck: DeckID) {
        guard let track = model.track(deck) else { return }
        model.waveformDragOwners[deck] = ObjectIdentifier(self)
        model.previewing.insert(deck)
        let speed = model.playbackSnapshot?[deck].speed ?? 1
        let rate = model.performance.waveformScratchAudio ? scratchResponse.move(
            velocity: motion.velocity, elapsed: elapsed,
            sourceFramesPerSecond: track.analysis.sampleRate * max(0.001, speed)) : 0
        // The scratch voice starts at the anchor and changes speed as the finger moves.
        model.perform(.touch, deck: deck, value: motion.anchorFrame, touchRate: rate, followsPosition: !directActive)
        model.viewport[deck] = motion.frame
        directActive = true
        audition = true
    }
    private func validMotion(model: ReplicaModel, deck: DeckID) -> Bool {
        activeTrack == model.loaded[deck] && activeLoad == model.loadIdentity(deck)
            && activeSelection == model.nativeMusic.lastSelection[deck]
            && !model.editing.contains(deck) && !model.frozen.contains(deck) && inputGate?.isEnabled != false
            && model.previewing.contains(deck)
            && model.waveformDragOwners[deck] == ObjectIdentifier(self)
            && (beganStopped || model.playback.hasPendingTouch(deck)
                || model.playback.core.snapshot()?[deck].touchActive == true)
    }
    private func monitorHold(model: ReplicaModel, deck: DeckID) {
        guard motionTask == nil else { return }
        motionTask = Task { @MainActor [weak self, weak model] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
                guard !Task.isCancelled else { return }
                guard let self, let model else { return }
                guard let motion = self.motion else { return }
                guard ProcessInfo.processInfo.systemUptime - motion.lastMovement > 0.05 else { continue }
                guard self.validMotion(model: model, deck: deck) else {
                    self.stopMotion(model: model, deck: deck)
                    return
                }
                self.motionTask = nil
                self.scratchResponse = WaveformScratchResponse()
                model.perform(.touch, deck: deck, value: motion.anchorFrame, touchRate: 0)
                return
            }
        }
    }
    private func releaseMotion(_ event: SurfaceEvent, at touchTime: TimeInterval, model: ReplicaModel, deck: DeckID) {
        let now = ProcessInfo.processInfo.systemUptime
        guard !event.systemRelease, event.timestamp != nil, let motion, let coast = motion.throwCoast(releaseTime: touchTime, startTime: now),
              validMotion(model: model, deck: deck) else {
            stopMotion(model: model, deck: deck)
            return
        }
        motionTask?.cancel()
        motionTask = nil
        self.coast = coast
        model.waveformThrowCancellations[deck] = (ObjectIdentifier(self), { [weak self, weak model] in
            guard let self, let model else { return }
            self.stopMotion(model: model, deck: deck)
        })
        throwModel = model
        throwDeck = deck
        lastThrowFrameTime = now
        #if os(iOS)
            if let displayFrames {
                throwClock = displayFrames
                displayFrames.add(self)
                return
            }
        #endif
        // The Mac and offscreen tests have no device display link.
        motionTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
                guard let self, self.coast != nil, !Task.isCancelled else { return }
                self.displayFrame(at: ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    func displayFrame(at time: Double) {
        guard let coast, var motion, let model = throwModel, let deck = throwDeck else { return }
        guard validMotion(model: model, deck: deck) else {
            stopMotion(model: model, deck: deck)
            return
        }
        guard time.isFinite, time > lastThrowFrameTime else { return }
        let sample = coast.sample(at: time)
        let elapsed = time - lastThrowFrameTime
        lastThrowFrameTime = time
        motion.followCoast(frame: sample.frame, velocity: sample.velocity)
        self.motion = motion
        if sample.finished {
            stopMotion(model: model, deck: deck)
        } else {
            applyMotion(motion, elapsed: elapsed, model: model, deck: deck)
        }
    }

    private func fractionalRepeats(
        _ columns: [Range<Double>], fraction: Double, minimum: Double, frameCount: Double
    ) -> [Range<Double>] {
        guard let first = columns.first, let last = columns.last else { return [] }
        let count = Double(columns.count)
        func expansion(_ length: Double, minimum: Double) -> Double {
            exp2(max(0, ceil(log2(minimum / max(length, 1e-9)))))
        }
        guard let timing = initialTiming else {
            return columns.map { column in
                let length = (column.upperBound - column.lowerBound) * fraction
                let end = min(frameCount, column.lowerBound + max(1, length * expansion(length, minimum: minimum)))
                return column.lowerBound..<end
            }
        }
        let ticksPerBeat = 4096.0
        let beats = timing.beat(atFrame: last.upperBound) - timing.beat(atFrame: first.lowerBound)
        let length = (beats * ticksPerBeat).rounded() * fraction / count
        let framesPerTick = (last.upperBound - first.lowerBound) / (beats * ticksPerBeat)
        guard length > 0, framesPerTick.isFinite, framesPerTick > 0 else { return [] }
        // The native voice rounds the group period and the column deadlines separately.
        let cadence = length * expansion(length * framesPerTick, minimum: minimum)
        let nominalPeriod = max(1, floor(length * count))
        let period = nominalPeriod * expansion(nominalPeriod * framesPerTick, minimum: minimum * count)
        return columns.enumerated().map { index, column in
            let entry = floor(Double(index) * cadence)
            let next = index + 1 == columns.count ? period : floor(Double(index + 1) * cadence)
            let span = timing.span(beats: max(1, next - entry) / ticksPerBeat, from: column.lowerBound)
            let end = min(frameCount, column.lowerBound + max(1, span))
            return column.lowerBound..<end
        }
    }

    func handle(
        _ event: SurfaceEvent, model: ReplicaModel, deck: DeckID, span currentSpan: Double,
        superSlicerEnabled requestedSuperSlicer: Bool = true,
        onZoom: (Double) -> Void = { _ in }
    ) {
        let superSlicerEnabled = model.usesSuperSlicer(deck: deck, enabled: requestedSuperSlicer)
        let span = gestureSpan.value(for: event, current: currentSpan)
        if event.phase == .cancelled {
            cancel(model: model, deck: deck, onZoom: onZoom)
            return
        }
        defer {
            if event.remaining.isEmpty,
                model.gridWaveformContacts[deck] == ObjectIdentifier(self) {
                model.gridWaveformContacts[deck] = nil
                model.refitReleasedGridInspection(deck: deck)
            }
        }
        func frame(_ x: Double) -> Double { model.boundedFrame(center + (x - 0.5) * span, deck: deck) }
        func sliceRegion(_ column: Int, center: Double, span: Double) -> Range<Double>? {
            guard let track = model.track(deck) else { return nil }
            let slice = Double(column)
            var target = center - span / 2 + slice * span / 8
            var sliceEnd = target + span / 8
            if let loop = originalLoop, let step = fittedLoopSliceFrames {
                target = loop.lowerBound + slice * step
                sliceEnd = min(loop.upperBound, loop.lowerBound + (slice + 1) * step)
            } else if let timing = initialTiming, timing.adaptive != nil {
                let first = timing.beat(atFrame: center - span / 2)
                let last = timing.beat(atFrame: center + span / 2)
                target = timing.frame(atBeat: first + slice * (last - first) / 8)
                sliceEnd = timing.frame(atBeat: first + (slice + 1) * (last - first) / 8)
            }
            let start = max(0, target)
            let end = min(Double(track.analysis.frameCount), sliceEnd)
            guard end - start >= 1 else { return nil }
            return start..<end
        }
        if ignoringContacts {
            if event.remaining.isEmpty { ignoringContacts = false }
            return
        }
        // A cancelled Music selection can leave the original track and load ID in place.
        let selection = model.nativeMusic.lastSelection[deck]
        if initial.isEmpty {
            if model.waveformInputAwaitsLoad(deck) {
                ignoringContacts = !event.remaining.isEmpty
                return
            }
        } else if activeSelection != selection {
            cancel(model: model, deck: deck, onZoom: onZoom, untilRelease: !event.remaining.isEmpty)
            return
        }
        if audition && frozenAtStart && model.slicerWaveformContacts[deck]?.owner != ObjectIdentifier(self) {
            let owner = ObjectIdentifier(self)
            if model.hotcuePreviewContacts[deck]?.freezeWaveform == owner,
               activeTrack == model.loaded[deck], activeLoad == model.loadIdentity(deck) {
                if event.phase == .moved {
                    if recordFreezeMovement(event) && !padPreviewDragStarted {
                        padPreviewDragStarted = true
                        model.updatePadPreviewDrag(owner, deck: deck, lifted: false)
                    }
                    return
                }
                if event.phase == .ended && !movedFreezeContacts.isDisjoint(with: event.ending) {
                    model.updatePadPreviewDrag(owner, deck: deck, lifted: true)
                }
            }
            cancel(model: model, deck: deck, onZoom: onZoom, untilRelease: !event.remaining.isEmpty)
            return
        }
        if !initial.isEmpty
            && (activeTrack != model.loaded[deck] || activeLoad != model.loadIdentity(deck)
                || editingAtStart != model.editing.contains(deck) || frozenAtStart != model.frozen.contains(deck)
                || (frozenAtStart && (superSlicerEnabledAtStart != superSlicerEnabled
                    || familyAtStart != model.superSlicerFamily(deck: deck))))
        {
            // A held contact cannot become an unrelated gesture when the deck mode changes.
            cancel(model: model, deck: deck, onZoom: onZoom, untilRelease: !event.remaining.isEmpty)
            return
        }
        let playback = model.playbackSnapshot?[deck]
        let touchTime = event.timestamp ?? ProcessInfo.processInfo.systemUptime
        let queuedFreeze = !superSlicerEnabled && model.frozen.contains(deck)
            && (playback?.ordinaryFreezeActive == true || playback?.ordinaryFreezePlayPending == true)
        guard let first = event.remaining.last ?? event.points.last, model.track(deck) != nil,
            playback?.phase != .queued || queuedFreeze
        else {
            if event.remaining.isEmpty { cancel(model: model, deck: deck, onZoom: onZoom) }
            return
        }
        if initial.isEmpty {
            guard event.phase == .began else { return }
            let catchingThrow = coast != nil
            stopMotion(model: model, deck: deck)
            if event.phase == .began, event.points.count == 1, first.x.isFinite, span.isFinite, span > 0,
                let preview = model.viewport[deck],
                model.commitStripePreviewJump(to: preview + (first.x - 0.5) * span, deck: deck)
            {
                ignoringContacts = true
                return
            }
            activeTrack = model.loaded[deck]
            activeLoad = model.loadIdentity(deck)
            activeSelection = selection
            editingAtStart = model.editing.contains(deck)
            if editingAtStart {
                model.stopGridInspectionMotion(deck: deck)
                model.gridWaveformContacts[deck] = ObjectIdentifier(self)
            }
            frozenAtStart = model.frozen.contains(deck)
            superSlicerEnabledAtStart = superSlicerEnabled
            familyAtStart = model.superSlicerFamily(deck: deck)
            initial = event.points
            firstTouchTime = touchTime
            center = model.viewport[deck] ?? 0
            initialGrid = model.grid(deck)
            gridEditBaseline = initialGrid
            rebaseGridDrag = model.pendingMagneticGridFits[deck] != nil
            carriedGridEdit = nil
            initialTiming = model.timing(deck)
            loopDrag = nil
            gridPinch = nil
            gridPinchContinuation = nil
            gridDragSpan = nil
            audition = false
            moved = catchingThrow
            lastSlice = nil
            lastAction = nil
            lastScratchX = first.x
            lastScratchTime = ProcessInfo.processInfo.systemUptime
            scratchContact = nil
            let state = model.playback.core.snapshot()?[deck]
            beganStopped = state?.phase != .playing || state?.braking == true
                || (state?.touchActive == true && state?.touchWasPlaying == false)
            if let state, state.loopEnabled {
                originalLoop = state.loopStart...state.loopEnd
            } else {
                originalLoop = nil
            }
            fittedLoopSliceFrames = nil
            if frozenAtStart, let loop = originalLoop, let timing = initialTiming, timing.adaptive == nil,
                abs(center - span / 2 - loop.lowerBound) < 0.000001,
                abs(center + span / 2 - loop.upperBound) < 0.000001
            {
                // TDJ1 divides the loop's whole beat ticks into eight audio regions.
                let framesPerTick = timing.fixed.framesPerBeat / 4096
                let ticks = ((loop.upperBound - loop.lowerBound) / framesPerTick).rounded()
                let step = floor(ticks / 8) * framesPerTick
                if step >= 1 { fittedLoopSliceFrames = step }
            }
            if !editingAtStart && !frozenAtStart, let track = model.track(deck) {
                scratchResponse = WaveformScratchResponse()
                motion = WaveformDragMotion(
                    frame: center, x: first.x, time: touchTime, span: span,
                    limit: Double(track.analysis.frameCount) - 1)
            }
        }
        if editingAtStart {
            handleGrid(event, model: model, deck: deck, span: gridDragSpan ?? span, onZoom: onZoom)
            return
        }
        if frozenAtStart && !superSlicerEnabledAtStart && originalLoop == nil {
            let visibleCenter = model.viewport[deck] ?? center
            let visibleSpan = currentSpan.isFinite && currentSpan > 0 ? currentSpan : span
            handleOrdinaryFreeze(event, model: model, deck: deck, center: visibleCenter, span: visibleSpan) {
                sliceRegion($0, center: visibleCenter, span: visibleSpan)
            }
            return
        }
        if loopDrag == nil, event.points.count >= 2, event.phase != .ended,
            !editingAtStart, !frozenAtStart, let track = model.track(deck)
        {
            stopMotion(model: model, deck: deck)
            if audition {
                model.perform(.touch, deck: deck, enabled: false)
                audition = false
            }
            let p = event.points[0]
            let q = event.points[1]
            let frameCount = Double(track.analysis.frameCount)
            let bounds: ClosedRange<Double>
            if let originalLoop {
                bounds = originalLoop
            } else {
                let a = model.snappedFrame(frame(p.x), deck: deck)
                let b = model.snappedFrame(frame(q.x), deck: deck)
                let start = min(a, b)
                let minimum = initialTiming?.span(beats: 1, from: start) ?? 1
                bounds = start...min(frameCount, max(max(a, b), start + minimum))
            }
            loopDrag = LoopDrag(first: p, second: q, bounds: bounds, frameCount: frameCount)
            if originalLoop != nil, event.phase == .began, (0...0.09).contains(touchTime - firstTouchTime),
                let width = event.referenceWidth, width.isFinite, width > 0
            {
                loopDrag?.tap = (touchTime + 0.108, width)
            }
        }
        if var drag = loopDrag {
            let ownedLift = event.ending.contains(drag.first.id) || event.ending.contains(drag.second.id)
            if drag.release == .held, event.phase != .ended || ownedLift,
                let p = event.points.first(where: { $0.id == drag.first.id }),
                let q = event.points.first(where: { $0.id == drag.second.id })
            {
                drag.dismiss = p.y - drag.first.y > 0.35 && q.y - drag.second.y > 0.35
                    && abs(p.x - drag.first.x) < 0.15 && abs(q.x - drag.second.x) < 0.15
                if let width = drag.tap?.width,
                    drag.dismiss || abs(Float(p.x * width) - Float(drag.first.x * width)) > 16
                        || abs(Float(q.x * width) - Float(drag.second.x * width)) > 16
                {
                    drag.tap = nil
                }
                if !drag.dismiss, let bounds = drag.selection(p, q, span: span, timing: initialTiming),
                    bounds != drag.lastBounds
                {
                    model.setLoop(start: bounds.lowerBound, end: bounds.upperBound, deck: deck)
                    drag.lastBounds = bounds
                }
            }
            if ownedLift && drag.release != .finished {
                if let deadline = drag.tap?.deadline, touchTime <= deadline, playback?.loopEnabled == true {
                    drag.release = .finished
                    model.perform(.loop, deck: deck, enabled: false, quantum: 1)
                } else {
                    drag.release = event.remaining.contains(where: { drag.contains($0.id) }) ? .oneLifted : .finished
                    if drag.release == .finished && drag.dismiss {
                        model.perform(.loop, deck: deck, enabled: false, quantum: 1)
                    }
                }
            }
            loopDrag = drag
        } else {
            let dx = first.x - initial[0].x
            let dy = first.y - initial[0].y
            if abs(dx) > 0.006 || abs(dy) > 0.025 { moved = true }
            if model.frozen.contains(deck) {
                if event.phase == .began || event.phase == .moved || (event.phase == .ended && !event.remaining.isEmpty)
                {
                    let family = superSlicerEnabled ? model.superSlicerFamily(deck: deck) : nil
                    func regionAtColumn(_ column: Int) -> Range<Double>? {
                        sliceRegion(column, center: center, span: span)
                    }
                    var owner: SurfacePoint?
                    var firstSlice: Range<Double>?
                    var rangeEnd = 0.0
                    var firstColumn = 7
                    var lastColumn = 0
                    // TouchSurface supplies contacts in the order they arrived.
                    for point in event.remaining {
                        guard point.x.isFinite else { continue }
                        let column = Int(min(0.999, max(0, point.x)) * 8)
                        guard let region = regionAtColumn(column) else { continue }
                        if owner == nil { owner = point }
                        if region.lowerBound < (firstSlice?.lowerBound ?? .infinity) { firstSlice = region }
                        rangeEnd = max(rangeEnd, region.upperBound)
                        firstColumn = min(firstColumn, column)
                        lastColumn = max(lastColumn, column)
                    }
                    guard let contact = owner, let firstSlice else {
                        if audition { releaseAudition(model: model, deck: deck) }
                        audition = false
                        lastSlice = nil
                        lastAction = nil
                        return
                    }
                    let action = family?.action(at: contact.y) ?? .slice
                    let fraction = action.sliceFraction
                    let region = action == .brake ? firstSlice : firstSlice.lowerBound..<rangeEnd
                    if !audition { model.takeSlicerWaveformContact(ObjectIdentifier(self), deck: deck) }
                    if superSlicerEnabled {
                        let row = SuperSlicerFamily.row(at: contact.y)
                        if model.superSlicerRows[deck] != row { model.superSlicerRows[deck] = row }
                    }
                    if action == .scratch {
                        let entering = lastAction != .scratch || scratchContact != contact.id
                        let ownerMoved = event.phase == .moved && (event.changed?.contains(contact.id) ?? true)
                        guard entering || ownerMoved else { return }
                        let now = ProcessInfo.processInfo.systemUptime
                        let elapsed = max(0.001, now - (lastScratchTime ?? now))
                        let movement = entering ? 0 : contact.x - (lastScratchX ?? contact.x)
                        let sampleRate = model.track(deck)?.analysis.sampleRate ?? 44100
                        let rate = min(4, max(-4, movement * span / (sampleRate * elapsed)))
                        // Re-anchor a new Scratch contact without releasing the continuing playhead.
                        model.perform(.touch, deck: deck, value: frame(contact.x), touchRate: rate,
                            followsPosition: entering)
                        lastScratchX = contact.x
                        lastScratchTime = now
                        scratchContact = contact.id
                        lastSlice = nil
                        lastAction = action
                        audition = true
                    } else if action == .brake || lastSlice != region || lastAction != action {
                        // One compound action also restores native rate when entering the Slice region.
                        let start = region.lowerBound
                        let end = region.upperBound
                        let singleEnd = fraction == 1 ? end : firstSlice.upperBound
                        var repeatEnd =
                            fraction == 1
                            ? end
                            : min(singleEnd, start + max(1, (singleEnd - start) * fraction))
                        if fraction != 1, let timing = initialTiming, timing.adaptive != nil {
                            let beats = timing.beat(atFrame: singleEnd) - timing.beat(atFrame: start)
                            repeatEnd = min(singleEnd, start + max(1, timing.span(beats: beats * fraction, from: start)))
                        }
                        var sequence: StutterSequence?
                        if fraction != 1, let analysis = model.track(deck)?.analysis {
                            let speed = model.playback.core.snapshot()?[deck].speed ?? 1
                            // Convert the 650-frame output minimum to source frames at this tempo.
                            let minimum = 650 * analysis.sampleRate / 44100 * speed
                            if firstColumn != lastColumn || repeatEnd - start < minimum {
                                let repeats = fractionalRepeats((firstColumn...lastColumn).compactMap(regionAtColumn),
                                    fraction: fraction, minimum: minimum, frameCount: Double(analysis.frameCount))
                                sequence = StutterSequence(repeats)
                                repeatEnd = sequence?.bounds.upperBound ?? repeats.first?.upperBound ?? repeatEnd
                            }
                        }
                        model.perform(
                            .touch, deck: deck, value: start, end: repeatEnd,
                            quantum: model.performance.slicerQuantize ? 0.25 : 0,
                            touchRate: action.rate(at: contact.y), stutter: sequence,
                            fixedRateSlice: action == .reverse || action == .pitchUp || action == .pitchDown,
                            restoresRetainedLoop: family == .loopStutter)
                        lastSlice = region
                        lastAction = action
                        audition = true
                    }
                }
            } else if event.phase == .moved, first.x != lastScratchX,
                directActive || moved && abs(dx) > abs(dy) * 0.3, var motion
            {
                // The first move latches the source on both playing and stopped decks.
                var anchor: Double?
                if !directActive, let generation = model.playback.generations[deck] {
                    anchor = model.playback.core.waveformPosition(deck: deck, generation: generation)?.frame
                    if anchor == nil, let state = model.playback.core.snapshot()?[deck], state.generation == generation {
                        anchor = state.waveformFrame
                    }
                }
                let elapsed = max(0.001, touchTime - motion.lastMovement)
                motion.move(x: first.x, time: touchTime, liveAnchor: anchor.map { model.boundedFrame($0, deck: deck) })
                self.motion = motion
                applyMotion(motion, elapsed: elapsed, model: model, deck: deck)
                monitorHold(model: model, deck: deck)
                lastScratchX = first.x
            }
        }
        if event.phase == .ended && event.remaining.isEmpty {
            if directActive {
                releaseMotion(event, at: touchTime, model: model, deck: deck)
            } else if audition {
                releaseAudition(model: model, deck: deck)
            } else if !model.frozen.contains(deck) && loopDrag == nil && !moved {
                drop(at: frame(first.x), model: model, deck: deck)
            } else if loopDrag == nil && first.y - initial[0].y < -0.35 {
                model.showLibrary()
            }
            initial = []
            audition = false
            loopDrag = nil
            lastScratchX = nil
            lastScratchTime = nil
        }
    }

    private func handleGrid(
        _ event: SurfaceEvent, model: ReplicaModel, deck: DeckID, span: Double, onZoom: (Double) -> Void
    ) {
        let remaining = event.remaining
        guard event.points.count <= 2, span.isFinite, span > 0,
            let track = model.track(deck)
        else {
            if let pinch = gridPinch, pinch.lastSpan != pinch.span { onZoom(pinch.span) }
            if model.pendingMagneticGridFits[deck] == nil { model.gridGestureDraft[deck] = nil }
            model.viewport[deck] = center
            gridPinch = nil
            gridPinchContinuation = nil
            initial = []
            ignoringContacts = !remaining.isEmpty
            return
        }
        if event.points.count == 2 || gridPinch != nil {
            if gridPinch == nil, remaining.count == 2 {
                let first = remaining[0]
                let second = remaining[1]
                guard first.x.isFinite, second.x.isFinite else { return }
                if model.pendingMagneticGridFits[deck] == nil { model.gridGestureDraft[deck] = nil }
                gridPinchContinuation = nil
                let geometry: FixedGridPinchGeometry?
                if let width = event.referenceWidth, width.isFinite, width > 0,
                    model.gridInspectionZoom[deck] != nil, initialTiming?.adaptive == nil, model.canEditGrid(deck)
                {
                    let originalContact = initial.count == 1 && gridDragSpan == nil ? initial.first : nil
                    let rate = track.analysis.sampleRate
                    let originalTicks = originalContact.map {
                        GridWaveformCoordinates.timestamp(atPoint: Float($0.x * width), center: center,
                            width: width, span: span, sampleRate: rate)
                    }
                    center = model.viewport[deck] ?? center
                    geometry = FixedGridPinchGeometry(first: first.x, second: second.x, center: center,
                        width: width, span: span, sampleRate: rate,
                        firstSourceTicks: originalContact?.id == first.id ? originalTicks : nil,
                        secondSourceTicks: originalContact?.id == second.id ? originalTicks : nil)
                } else {
                    geometry = nil
                }
                model.viewport[deck] = center
                gridPinch = GridPinch(first: first.id, second: second.id, distance: abs(second.x - first.x),
                    midpointOffset: (first.x + second.x) / 2 - 0.5, span: span, lastSpan: span, geometry: geometry)
                return
            }
            guard var pinch = gridPinch,
                let first = event.points.first(where: { $0.id == pinch.first }),
                let second = event.points.first(where: { $0.id == pinch.second }),
                first.x.isFinite, second.x.isFinite
            else { return }
            let distance = abs(second.x - first.x)
            let offset = (first.x + second.x) / 2 - 0.5
            let hasCapturedGeometry = pinch.geometry != nil
            let separation = hasCapturedGeometry ? distance : max(0.01, distance)
            let baselineSeparation = hasCapturedGeometry ? pinch.distance : max(0.01, pinch.distance)
            let changed = separation != baselineSeparation || offset != pinch.midpointOffset
            if changed, !hasCapturedGeometry || event.phase != .ended { rebaseGridGesture(model, deck: deck) }
            let editableGrid = model.canEditGrid(deck) ? initialGrid : nil
            let releasedGuide: MagneticGridGuide?
            if remaining.count < 2, let geometry = pinch.geometry, let placement = pinch.lastPlacement {
                releasedGuide = GridWaveformCoordinates.pinchGuide(centerTicks: placement.centerTicks,
                    width: geometry.width, step: placement.ticksPerColumn)
            } else if remaining.count < 2, let width = event.referenceWidth, width.isFinite, width > 0 {
                releasedGuide = GridWaveformCoordinates.pinchGuide(center: model.viewport[deck] ?? center,
                    width: width, span: pinch.lastSpan, sampleRate: track.analysis.sampleRate)
            } else {
                releasedGuide = nil
            }
            var scaled = pinch.span
            let view: Double
            if let geometry = pinch.geometry {
                if event.phase != .ended, changed || pinch.lastPlacement != nil {
                    pinch.lastPlacement = geometry.placement(first: first.x, second: second.x)
                }
                if let placement = pinch.lastPlacement {
                    let framesPerTick = track.analysis.sampleRate / FixedGridOriginEdit.clockRate
                    scaled = placement.ticksPerColumn * geometry.width * framesPerTick
                    view = placement.centerTicks * framesPerTick
                } else {
                    view = center
                }
            } else {
                if separation != baselineSeparation {
                    let requested = pinch.span * (baselineSeparation / separation)
                    scaled = WaveformZoom.frames(
                        requested, sampleRate: track.analysis.sampleRate, frameCount: Double(track.analysis.frameCount))
                    if let grid = editableGrid {
                        scaled = min(pinch.span * max(1, grid.bpm / 40), max(pinch.span * min(1, grid.bpm / 250), scaled))
                    }
                }
                view = center + (pinch.midpointOffset * pinch.span - offset * scaled)
            }
            if scaled != pinch.lastSpan { onZoom(scaled) }
            pinch.lastSpan = scaled
            gridPinch = pinch
            model.viewport[deck] = pinch.geometry == nil ? model.boundedFrame(view, deck: deck) : view
            if let grid = editableGrid, scaled != pinch.span || view != center {
                let ratio = scaled / pinch.span
                let anchor = view + (grid.anchorFrame - center) * ratio
                let proposed = try? BeatGrid(
                    bpm: pinch.lastPlacement?.bpm ?? grid.bpm / ratio, anchorFrame: anchor, sampleRate: grid.sampleRate,
                    downbeatOffset: grid.downbeatOffset)
                if model.gridGestureDraft[deck] != proposed { model.gridGestureDraft[deck] = proposed }
            } else if model.pendingMagneticGridFits[deck] == nil, model.gridGestureDraft[deck] != nil {
                model.gridGestureDraft[deck] = nil
            }
            if remaining.count < 2 {
                if model.pendingMagneticGridFits[deck] == nil {
                    finishGridGesture(model, deck: deck, span: pinch.span, magnetize: true, edit: .tempoFit,
                        releaseGuide: releasedGuide)
                }
                if let geometry = pinch.geometry, let placement = pinch.lastPlacement,
                    let survivor = remaining.first, let primary = initial.first
                {
                    let origin = survivor.id == primary.id ? primary.x : survivor.x
                    gridPinchContinuation = GridPinchContinuation(origin: origin, current: survivor.x,
                        width: geometry.width, step: placement.ticksPerColumn, pinchCenterTicks: placement.centerTicks)
                }
                gridPinch = nil
                initial = remaining
                initialGrid = model.grid(deck)
                gridEditBaseline = initialGrid
                rebaseGridDrag = model.pendingMagneticGridFits[deck] != nil
                carriedGridEdit = nil
                center = model.viewport[deck] ?? center
                gridDragSpan = scaled
                moved = false
            }
            return
        }
        guard let point = event.points.first, let start = initial.first, point.x.isFinite else { return }
        if let continuation = gridPinchContinuation, event.phase == .ended {
            finishGridPinchContinuation(continuation, width: event.referenceWidth, model: model, deck: deck)
            gridPinchContinuation = nil
            initial = []
            return
        }
        if event.phase == .moved { gridPinchContinuation?.current = point.x }
        let delta = point.x - start.x
        if !moved, abs(delta) > 0.006 {
            if gridPinchContinuation == nil { rebaseGridGesture(model, deck: deck) }
            moved = true
        }
        var translation = max(-1, min(1, delta))
        var displacement = translation * span
        var phaseInterval: Double?
        var crossedMagneticCutoff: Bool?
        var releaseGuide: MagneticGridGuide?
        if moved, event.phase == .ended, let grid = initialGrid, initialTiming?.adaptive == nil, model.canEditGrid(deck),
            let width = event.referenceWidth, width.isFinite, width > 0
        {
            let interval = GridPhaseRelease.interval(from: start.x, to: start.x + translation,
                width: width, span: span, sampleRate: track.analysis.sampleRate)
            phaseInterval = interval
            let guides = GridPhaseRelease.guideTimestamps(center: model.viewport[deck] ?? center,
                width: width, span: span, grid: grid)
            crossedMagneticCutoff = GridPhaseRelease.usesMagneticFit(interval: interval, guides: guides)
            releaseGuide = MagneticGridGuide(leftTicks: guides.left, rightTicks: guides.right, edit: .phase)
            displacement = -interval / FixedGridOriginEdit.clockRate * track.analysis.sampleRate
            translation = displacement / span
        }
        if moved, event.phase == .moved || event.phase == .ended {
            model.viewport[deck] = model.boundedFrame(center - displacement, deck: deck)
            let base = gridPinchContinuation == nil ? initialGrid : model.pendingMagneticGridFits[deck]?.preview ?? model.grid(deck)
            if let grid = base, model.canEditGrid(deck),
                let preview = try? GridDrag(grid: grid, viewportFrame: center, framesPerPoint: span)
                    .preview(translationPoints: translation)
            {
                model.gridGestureDraft[deck] = preview.grid
            }
        }
        if event.phase == .ended {
            if moved {
                let period = initialGrid?.framesPerBeat ?? .infinity
                let magnetic = crossedMagneticCutoff ?? (abs(displacement) > 0.15 * period)
                finishGridGesture(model, deck: deck, span: span, magnetize: carriedGridEdit != nil || magnetic,
                    edit: carriedGridEdit ?? .phase, phaseInterval: phaseInterval, releaseGuide: releaseGuide)
            } else if gridDragSpan == nil, remaining.isEmpty, let width = event.referenceWidth,
                model.gridInspectionZoom[deck] != nil, model.canEditGrid(deck),
                let timing = model.gridInspectionTiming(deck), timing.adaptive == nil,
                let beats = GridWaveformTap.interval(at: point.x, width: width, span: span, grid: timing.fixed), beats != 0
            {
                model.applyFixedGridOriginEdit(.waveform(beats), deck: deck)
            }
            initial = []
        }
    }

    private func finishGridPinchContinuation(
        _ continuation: GridPinchContinuation, width: Double?, model: ReplicaModel, deck: DeckID
    ) {
        let pending = model.pendingMagneticGridFits[deck]
        let preview = model.gridGestureDraft[deck]
        model.gridGestureDraft[deck] = pending?.preview
        guard model.canEditGrid(deck), let saved = model.grid(deck) else { return }
        let contactWidth = width.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? continuation.width
        let interval = GridPhaseRelease.interval(from: continuation.origin, to: continuation.current,
            width: contactWidth, step: continuation.step)
        guard interval != 0 else { return }
        let viewport = model.viewport[deck] ?? center
        let centerTicks = continuation.current == initial.first?.x ? continuation.pinchCenterTicks
            : (viewport / saved.sampleRate * FixedGridOriginEdit.clockRate).rounded(.towardZero)
        let guides = GridPhaseRelease.guideTimestamps(centerTicks: centerTicks, width: continuation.width,
            step: continuation.step, bpm: saved.bpm)
        if pending != nil {
            let draft = preview == pending?.preview ? nil : preview
            model.pendingMagneticGridFits[deck]?.followUps.append(.release(interval: interval, leftTicks: guides.left, preview: draft))
            return
        }
        if GridPhaseRelease.usesMagneticFit(interval: interval, guides: guides) {
            let guide = MagneticGridGuide(leftTicks: guides.left, rightTicks: guides.right, edit: .phase)
            finishMagneticGridFit(model, deck: deck, guide: guide, preview: preview ?? saved, saved: saved, edit: .phase)
        } else {
            model.applyFixedGridOriginEdit(.phaseDrag(ticks: interval), deck: deck)
        }
    }

    private func rebaseGridGesture(_ model: ReplicaModel, deck: DeckID) {
        guard rebaseGridDrag else { return }
        gridEditBaseline = model.grid(deck)
        let pending = model.cancelPendingMagneticGridFit(deck: deck)
        initialGrid = pending?.preview ?? gridEditBaseline
        carriedGridEdit = pending?.edit
        rebaseGridDrag = false
    }

    private func finishGridGesture(
        _ model: ReplicaModel, deck: DeckID, span: Double, magnetize: Bool, edit: BeatGridEdit = .phase,
        phaseInterval: Double? = nil, releaseGuide: MagneticGridGuide? = nil
    ) {
        guard var preview = model.gridGestureDraft.removeValue(forKey: deck), model.canEditGrid(deck),
            let committed = model.grid(deck), let baseline = gridEditBaseline,
            committed.bpm == baseline.bpm, committed.anchorFrame == baseline.anchorFrame
        else { return }
        try? preview.selectDownbeat(committed.downbeatOffset)
        guard preview != committed else { return }
        if !magnetize, let phaseInterval {
            model.applyFixedGridOriginEdit(.phaseDrag(ticks: phaseInterval), deck: deck)
            return
        }
        if magnetize, initialTiming?.adaptive == nil {
            let guide: MagneticGridGuide
            if let releaseGuide {
                guide = releaseGuide
            } else {
                let base = initialGrid ?? baseline
                let beatOne = Double(base.downbeatOffset)
                let guidePosition = model.gridInspectionZoom[deck] == nil ? center :
                    center + (GridInspectionViewport.guideStart - 0.5) * span
                let barBeat = beatOne + 4 * ((base.beat(atFrame: guidePosition) - beatOne) / 4).rounded()
                let guideStart = preview.frame(atBeat: barBeat)
                guide = MagneticGridGuide(start: guideStart, end: guideStart + 4 * preview.framesPerBeat,
                    sampleRate: preview.sampleRate, edit: edit)
            }
            finishMagneticGridFit(model, deck: deck, guide: guide, preview: preview, saved: committed, edit: edit)
            return
        }
        model.saveGrid(preview, deck: deck, edit: edit)
    }

    private func finishMagneticGridFit(
        _ model: ReplicaModel, deck: DeckID, guide: MagneticGridGuide, preview: BeatGrid, saved: BeatGrid, edit: BeatGridEdit
    ) {
        if model.startPreparedMagneticGridFit(deck: deck, guide: guide, preview: preview, saved: saved, edit: edit) { return }
        let fit = PreparedMagneticGridEvents.fitWithoutEvents(guide: guide, preview: preview, saved: saved)
        let grid = fit ?? preview
        if grid != saved { model.saveGrid(grid, deck: deck, edit: fit == nil ? edit : .beatFixTempo) }
    }
}
