import Foundation
import TDJCore

@MainActor final class StripeGestureSession {
    static let systemCancellation = TouchSurfaceSystemCancellation.releaseContacts

    private enum Drag {
        case stripe(contact: Int, offset: Double)
        case detail(origin: SurfacePoint, center: Double, span: Double)
    }
    private struct Pinch {
        var first: SurfacePoint
        var second: SurfacePoint
        let distance: Double
        let initialSeconds: Double
        var currentSeconds: Double
    }
    private static let detailPanTravel = 200.0
    private var drag: Drag?
    private var pinch: Pinch?
    private var zoomBeforePinch: Double?
    private var didPinch = false
    private var active = false
    private var ignoring = false
    private var load: UUID?
    private var selection: UUID?
    private var center = 0.0
    private var wasPreviewing = false
    private var wasReleased = false
    private var wasEditing = false
    private var wasFrozen = false
    private var frozenGrid: BeatGrid?
    private var stopped: (owner: UUID, generation: UInt64)?
    private var movedPlayhead = false
    private var interruptedThrow = false

    func handle(
        _ event: SurfaceEvent, model: ReplicaModel, deck: DeckID, visibleSeconds: Double,
        width: Double, height: Double, superSlicerEnabled: Bool = true, onZoom: (Double) -> Void
    ) {
        if ignoring {
            if event.remaining.isEmpty || event.phase == .cancelled { ignoring = false }
            return
        }
        let ordinaryFreeze = model.frozen.contains(deck) && !model.editing.contains(deck)
            && !model.usesSuperSlicer(deck: deck, enabled: superSlicerEnabled)
            && model.playbackSnapshot?[deck].loopEnabled != true
        let fixedFreezeGrid = ordinaryFreeze && model.track(deck)?.adaptiveMap == nil ? model.grid(deck) : nil
        let lostStoppedCue = !didPinch && movedPlayhead && stopped.map {
            model.stoppedStripePlayheads[deck]?.owner != $0.owner
        } == true
        if active, load != model.loadIdentity(deck) || wasEditing != model.editing.contains(deck)
            || wasFrozen != model.frozen.contains(deck) || lostStoppedCue
            || frozenGrid != fixedFreezeGrid
        {
            if let stopped { model.clearStoppedStripePlayhead(deck, owner: stopped.owner) }
            if load == model.loadIdentity(deck), let zoomBeforePinch { onZoom(zoomBeforePinch) }
            reset()
            ignoring = !event.remaining.isEmpty && event.phase != .cancelled
            return
        }
        if event.phase == .cancelled || model.waveformInputAwaitsLoad(deck)
            || (active && selection != model.nativeMusic.lastSelection[deck])
        {
            if active { cancel(model: model, deck: deck, onZoom: onZoom) }
            ignoring = !event.remaining.isEmpty && event.phase != .cancelled
            return
        }
        guard let track = model.track(deck), track.analysis.frameCount > 0,
            event.points.allSatisfy({ $0.x.isFinite }), let first = event.points.first else {
            if active, event.phase == .ended && event.remaining.isEmpty {
                cancel(model: model, deck: deck, onZoom: onZoom)
            }
            return
        }
        let frames = Double(track.analysis.frameCount)
        if !active {
            guard event.phase == .began else { return }
            // An overview contact takes precedence over the previous inertial release.
            // Cancel before sampling its position or assigning the stripe preview.
            interruptedThrow = model.interruptWaveformThrow(deck: deck)
            model.stopGridInspectionMotion(deck: deck)
            active = true
            load = model.loadIdentity(deck)
            selection = model.nativeMusic.lastSelection[deck]
            center = model.viewport[deck] ?? 0
            wasPreviewing = model.previewing.contains(deck)
            wasReleased = model.releasedStripePreviews.remove(deck) != nil
            wasEditing = model.editing.contains(deck)
            wasFrozen = model.frozen.contains(deck)
            frozenGrid = fixedFreezeGrid
            if let generation = model.stoppedStripeGeneration(deck, acceptingReleasedThrow: interruptedThrow) {
                stopped = (UUID(), generation)
            }
            let layout = StripeMarkerLayout(
                width: width, frameCount: frames, visibleFraction: visibleSeconds / track.analysis.duration)
            let halfWindow = layout.windowWidth / max(1, layout.width) / 2
            let offset = first.x - center / frames
            drag = .stripe(contact: first.id, offset: abs(offset) <= halfWindow ? offset : 0)
            model.previewing.insert(deck)
        }
        if event.points.count > 2 {
            cancel(model: model, deck: deck, onZoom: onZoom)
            ignoring = !event.remaining.isEmpty
            return
        }
        if let pinch, event.phase == .ended {
            self.pinch = nil
            let rate = track.analysis.sampleRate
            var span = pinch.currentSeconds * rate
            if let frozenGrid, let scale = FrozenWaveformScale(grid: frozenGrid, span: span) {
                let anchor = model.viewport[deck] ?? center
                moveViewport(scale.snappedFrame(near: anchor), model: model, deck: deck)
                span = scale.span
                if span / rate != visibleSeconds { onZoom(span / rate) }
            }
            if let remaining = event.remaining.first {
                let origin = remaining.id == pinch.first.id ? pinch.first : pinch.second
                drag = .detail(origin: origin, center: model.viewport[deck] ?? center, span: span)
                return
            }
        } else if event.points.count == 2 {
            if var pinch {
                guard let p = event.points.first(where: { $0.id == pinch.first.id }),
                      let q = event.points.first(where: { $0.id == pinch.second.id }) else { return }
                let seconds = pinch.initialSeconds * pinch.distance / max(0.01, abs(q.x - p.x))
                let next = min(track.analysis.duration, max(1, seconds))
                let changed = next != pinch.currentSeconds
                pinch.first = p
                pinch.second = q
                pinch.currentSeconds = next
                self.pinch = pinch
                if changed { onZoom(next) }
            } else {
                let next = min(track.analysis.duration, max(1, visibleSeconds))
                pinch = Pinch(
                    first: first, second: event.points[1], distance: max(0.01, abs(event.points[1].x - first.x)),
                    initialSeconds: visibleSeconds, currentSeconds: next)
                if zoomBeforePinch == nil { zoomBeforePinch = visibleSeconds }
                didPinch = true
                drag = nil
                if let stopped { model.clearStoppedStripePlayhead(deck, owner: stopped.owner) }
                if next != visibleSeconds { onZoom(next) }
            }
            return
        } else if case let .stripe(contact, offset) = drag, first.id == contact {
            let frame = model.boundedFrame((first.x - offset) * frames, deck: deck)
            moveViewport(frame, model: model, deck: deck)
            if let stopped {
                movedPlayhead = movedPlayhead || abs(frame - center) >= 1
                if movedPlayhead {
                    let position = ReplicaModel.StoppedStripePlayhead(
                        owner: stopped.owner, generation: stopped.generation, frame: frame)
                    if model.stoppedStripePlayheads[deck] != position {
                        model.stoppedStripePlayheads[deck] = position
                    }
                }
            }
        } else if case let .detail(origin, center, span) = drag, first.id == origin.id, event.phase == .moved {
            let dx = (first.x - origin.x) * width
            let dy = (first.y - origin.y) * height
            if dx != 0, abs(dx) >= abs(dy) {
                let frame = model.boundedFrame(center + span * dx / Self.detailPanTravel, deck: deck)
                let scale = frozenGrid.flatMap { FrozenWaveformScale(grid: $0, span: span) }
                moveViewport(scale?.snappedFrame(near: frame) ?? frame, model: model, deck: deck)
            }
        }
        if event.phase == .ended && event.remaining.isEmpty {
            if didPinch, wasEditing || (wasFrozen && frozenGrid == nil) {
                restorePreview(model: model, deck: deck)
            } else if let stopped, !didPinch {
                if movedPlayhead, let target = model.stoppedStripePlayheads[deck], target.owner == stopped.owner {
                    model.commitStoppedStripePlayhead(
                        deck, owner: stopped.owner, generation: stopped.generation, frame: target.frame,
                        interruptedThrow: interruptedThrow)
                } else {
                    restorePreview(model: model, deck: deck)
                }
            } else if !wasEditing, !wasFrozen,
                StripePreviewRelease.detached(previouslyReleased: wasReleased,
                                              start: center, end: model.viewport[deck] ?? center)
            {
                model.releasedStripePreviews.insert(deck)
            } else if !wasEditing, !wasFrozen {
                restorePreview(model: model, deck: deck)
            }
            reset()
        }
    }

    private func moveViewport(_ frame: Double, model: ReplicaModel, deck: DeckID) {
        if model.viewport[deck] != frame { model.viewport[deck] = frame }
    }

    private func restorePreview(model: ReplicaModel, deck: DeckID) {
        if let stopped {
            model.clearStoppedStripePlayhead(deck, owner: stopped.owner)
            model.viewport[deck] = center
            if !wasPreviewing { model.previewing.remove(deck) }
            if wasReleased { model.releasedStripePreviews.insert(deck) }
        } else if wasPreviewing || wasEditing || wasFrozen {
            model.viewport[deck] = center
            if !wasPreviewing { model.previewing.remove(deck) }
            if wasReleased { model.releasedStripePreviews.insert(deck) }
        } else {
            model.returnToPlayhead(deck: deck)
        }
    }

    private func cancel(model: ReplicaModel, deck: DeckID, onZoom: (Double) -> Void) {
        if let zoomBeforePinch { onZoom(zoomBeforePinch) }
        restorePreview(model: model, deck: deck)
        reset()
    }

    private func reset() {
        active = false
        drag = nil
        pinch = nil
        zoomBeforePinch = nil
        didPinch = false
        stopped = nil
        frozenGrid = nil
        movedPlayhead = false
        interruptedThrow = false
    }
}

struct StripeMarkerFrames: Equatable {
    let viewport: Double
    let playhead: Double?
    let jumpBack: Double?
    let localJumpBack: Double?
}

struct StripePlaybackMarkers: Equatable {
    let generation: UInt64
    let playhead: Double
    let jumpBack: Double?
    let localJumpBack: Double?

    init(_ state: DeckPlaybackSnapshot) {
        generation = state.generation
        playhead = state.waveformPlayheadFrame
        let moving = state.phase == .playing && (!state.touchActive || state.touchWasPlaying)
        let hasReturn = state.loopRolling || (state.fluxEnabled && (state.loopEnabled || state.touchActive))
        jumpBack = moving && hasReturn ? state.continuingFrame : nil
        localJumpBack = moving ? state.heldSliceLoopReturnFrame : nil
    }
}

extension ReplicaModel {
    func commitStripePreviewJump(to frame: Double, deck: DeckID) -> Bool {
        guard canReturnFromStripePreview(deck),
            let state = playback.core.snapshot()?[deck], state.phase == .playing, !state.touchActive, !state.braking
        else { return false }
        if pendingStripeJumps[deck] != nil { return true }
        do {
            try playback.performStripePreviewJump(
                to: boundedFrame(frame, deck: deck), deck: deck, barQuantized: performance.quantize == 4)
            pendingStripeJumps[deck] = state.generation
            controllerPausedJogs[deck] = nil
            refreshPlayback()
        } catch {
            status = error.localizedDescription
        }
        return true
    }

    func stripeMarkerFrames(_ deck: DeckID) -> StripeMarkerFrames {
        let playback = stripePlayback(deck)
        return StripeMarkerFrames(
            viewport: waveformViewport(deck), playhead: displayedStripePlayhead(deck) ?? playback?.playhead,
            jumpBack: playback?.jumpBack, localJumpBack: playback?.localJumpBack)
    }
}

struct StripeMarkerLayout {
    let width: Double
    let windowWidth: Double
    let frameCount: Double

    init(width: Double, frameCount: Double, visibleFraction: Double) {
        self.width = max(0, width.isFinite ? width : 0)
        self.frameCount = max(1, frameCount.isFinite ? frameCount : 1)
        let fraction = visibleFraction.isFinite ? visibleFraction : 0
        windowWidth = min(self.width, max(10, self.width * fraction))
    }

    func viewportOffset(for frame: Double) -> Double {
        x(for: frame) - windowWidth / 2
    }

    func cursorOffset(for frame: Double?, avoiding first: Double? = nil, and second: Double? = nil) -> Double? {
        guard width > 0, let frame, frame.isFinite else { return nil }
        let offset = min(max(0, width - 1), max(0, x(for: frame) - 0.5))
        if let first, abs(offset - first) < 1 { return nil }
        if let second, abs(offset - second) < 1 { return nil }
        return offset
    }

    private func x(for frame: Double) -> Double {
        guard frame.isFinite else { return 0 }
        return width * min(1, max(0, frame / frameCount))
    }
}

enum StripePreviewRelease {
    static func detached(previouslyReleased: Bool, start: Double, end: Double) -> Bool {
        previouslyReleased || abs(end - start) >= 1
    }
}
