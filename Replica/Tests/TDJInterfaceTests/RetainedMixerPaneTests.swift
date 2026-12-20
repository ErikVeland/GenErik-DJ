import Foundation
import Observation
import TDJCore
import Testing

@testable import TDJInterface

#if os(macOS)
    import AppKit
    import SwiftUI

    @Test(arguments: [DeckID.a, .b]) @MainActor func deckPanelReplacementRetainsFaderSpaceWhilePending(
        deck: DeckID
    ) async throws {
        let (model, root) = try await browserFreezeFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let defaults = UserDefaults.standard
        let key = DeckToolSettings.tempoFader
        let previous = defaults.object(forKey: key)
        defaults.set(true, forKey: key)
        defer {
            if let previous { defaults.set(previous, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
        let panels = DeckPanelPresentation()
        let frame = CGRect(x: 0, y: 0, width: 1004, height: 344)
        let host = NSHostingView(rootView: DeckView(model: model, deck: deck, panels: panels)
            .frame(width: frame.width, height: frame.height))
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        host.frame = frame
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        host.layoutSubtreeIfNeeded()
        try #require(panels.controlsEnabled == (deck == .a))
        let changes = BrowserFreezeCounter()
        withObservationTracking {
            _ = panels.geometry(width: frame.width, height: frame.height)
        } onChange: { changes.increment() }
        model.pendingNativeSelection[deck] = MusicLibraryItem(
            source: .init(platform: .iosMusic, persistentID: "replacement"), title: "Next", artist: "Fixture",
            assetURL: URL(string: "ipod-library://item/replacement"), availability: .available)
        host.layoutSubtreeIfNeeded()
        #expect(!panels.controlsEnabled)
        #expect(changes.value == 0)
        model.pendingNativeSelection[deck] = nil
        host.layoutSubtreeIfNeeded()
        #expect(panels.controlsEnabled == (deck == .a))
        #expect(changes.value == 0)
        window.contentView = nil
        await model.finishForShutdown()
    }
#endif

@Test @MainActor func deckPanelReplacementKeepsClosedGeometryAndCancelsHandles() {
    let panels = DeckPanelPresentation()
    panels.configure(width: 1004, portrait: false)
    panels.setTrackAvailable(true)
    let changes = BrowserFreezeCounter()
    let before = PerformancePanel.allCases.map { panels.presentationID(for: $0) }
    withObservationTracking {
        _ = panels.geometry(width: 1004, height: 240)
        _ = panels.isDragging
        _ = panels.effectsVisible
        _ = panels.mixerVisible
    } onChange: { changes.increment() }
    panels.setTrackAvailable(false)
    #expect(changes.value == 0)
    #expect(!panels.controlsEnabled && !panels.effectsInput.isEnabled && !panels.mixerInput.isEnabled)
    for (kind, original) in zip(PerformancePanel.allCases, before) {
        #expect(panels.presentationID(for: kind) != original)
        panels.toggle(kind)
        #expect(!panels.isPresented(kind))
    }
    panels.setTrackAvailable(true)
    panels.toggleMixer()
    #expect(changes.value == 1)
    #expect(panels.mixerVisible && panels.mixerInput.isEnabled)
}

@Test @MainActor func deckPanelReplacementClosesRestoredPanelsAndCancelsActiveInput() {
    let panels = DeckPanelPresentation()
    panels.configure(width: 1004, portrait: false)
    panels.setTrackAvailable(true)
    panels.toggleMixer()
    #expect(panels.mixerInput.isEnabled)
    var cancellations = 0
    let handle = panels.mixerInput.register { cancellations += 1 }
    defer { panels.mixerInput.unregister(handle) }
    panels.begin(.mixer)
    panels.update(.mixer, translation: -32)
    #expect(panels.isDragging)
    panels.setTrackAvailable(false)
    #expect(cancellations == 1)
    #expect(!panels.isDragging && !panels.mixerInput.isEnabled)
    #expect(!panels.extraVisible && !panels.effectsVisible && !panels.mixerVisible)
    panels.setTrackAvailable(true)
    panels.update(.mixer, translation: 112)
    panels.end(.mixer, velocity: 800)
    #expect(!panels.isDragging && !panels.mixerVisible)
}

@Test @MainActor func deckPanelShortcutTogglesDrawersAndCancelsFilterBeforeShowingEQ() {
    let panels = DeckPanelPresentation()
    panels.configure(width: 1000, portrait: false)
    let input = MixerPaneInputSession()
    input.bindParent(panels.mixerInput)
    var selection = MixerPanel.filter

    func apply(_ shortcut: DeckPanelShortcut) {
        panels.applyShortcut(shortcut, mixerPane: input, mixerSelection: selection) {
            #expect(!input.filter.isEnabled)
            selection = .equalizer
        }
    }

    let initialMixerVisibility = panels.mixerVisible
    apply(.equalizer)
    #expect(panels.mixerVisible == initialMixerVisibility && selection == .filter)
    panels.setTrackAvailable(true)
    if panels.mixerVisible { panels.toggleMixer() }
    if panels.effectsVisible { panels.toggleEffects() }
    input.synchronize(selection: selection, presented: true)

    apply(.effects)
    #expect(panels.effectsVisible && panels.effectsInput.isEnabled)
    apply(.effects)
    #expect(!panels.effectsVisible && !panels.effectsInput.isEnabled)

    apply(.equalizer)
    #expect(panels.mixerVisible && selection == .equalizer && input.equalizer.isEnabled)
    input.select(.filter) { selection = .filter }
    #expect(input.filter.isEnabled)
    var filterCancellations = 0
    let filter = input.filter.register {
        #expect(selection == .filter)
        filterCancellations += 1
    }
    apply(.equalizer)
    #expect(filterCancellations == 1)
    #expect(panels.mixerVisible && selection == .equalizer && input.equalizer.isEnabled)
    apply(.equalizer)
    #expect(!panels.mixerVisible && !input.equalizer.isEnabled)
    input.filter.unregister(filter)
    input.unbind()
}

private final class MixerPaneChangeCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func changed() {
        lock.lock()
        count += 1
        lock.unlock()
    }
    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

@Test @MainActor func mixerPaneSwitchCancelsBeforeBindingCommitAndPreservesTheParentGate() {
    let outer = TouchSurfaceInputGate()
    let input = MixerPaneInputSession()
    input.bindParent(outer)
    input.synchronize(selection: .equalizer, presented: true)
    var selected = MixerPanel.equalizer
    var eqCalls = 0
    var filterCalls = 0
    let eq = input.equalizer.register {
        #expect(selected == .equalizer)
        #expect(!input.equalizer.isEnabled)
        eqCalls += 1
    }
    input.select(.filter) {
        #expect(eqCalls == 1 && selected == .equalizer)
        selected = .filter
    }
    #expect(!input.equalizer.isEnabled && input.filter.isEnabled)
    let filter = input.filter.register { filterCalls += 1 }
    outer.setEnabled(false)
    #expect(filterCalls == 1 && eqCalls == 1)
    #expect(!input.filter.permits(.moved) && input.filter.permits(.cancelled))
    input.select(.equalizer) { selected = .equalizer }
    #expect(!input.equalizer.isEnabled && !input.filter.isEnabled)
    input.equalizer.unregister(eq)
    input.filter.unregister(filter)
    input.unbind()
}

@Test @MainActor func mixerPaneParentRebindingAndUnbindingCancelAndRemoveTheOldRegistration() {
    let old = TouchSurfaceInputGate()
    let next = TouchSurfaceInputGate()
    let input = MixerPaneInputSession()
    input.bindParent(old)
    input.synchronize(selection: .equalizer, presented: true)
    var calls = 0
    let registration = input.equalizer.register { calls += 1 }
    input.bindParent(next)
    #expect(calls == 1 && input.equalizer.isEnabled)
    old.setEnabled(false)
    #expect(calls == 1 && input.equalizer.isEnabled)
    next.setEnabled(false)
    #expect(calls == 2 && !input.equalizer.isEnabled)
    next.setEnabled(true)
    input.synchronize(selection: .equalizer, presented: true)
    input.unbind()
    #expect(calls == 3 && !input.equalizer.isEnabled && !input.filter.isEnabled)
    next.setEnabled(false)
    #expect(calls == 3)
    input.equalizer.unregister(registration)
}

@Test @MainActor func mixerPaneRepeatedSwitchAndDrawerCyclesDoNotDuplicateCancellation() {
    let outer = TouchSurfaceInputGate()
    let input = MixerPaneInputSession()
    input.bindParent(outer)
    input.synchronize(selection: .equalizer, presented: true)
    var eqCalls = 0
    var filterCalls = 0
    let eq = input.equalizer.register { eqCalls += 1 }
    let filter = input.filter.register { filterCalls += 1 }
    // Registering on an initially inactive gate cancels once, matching ContactView semantics.
    #expect(eqCalls == 0 && filterCalls == 1)
    for cycle in 1...100 {
        input.select(.filter) {}
        #expect(eqCalls == cycle)
        input.select(.filter) {}
        #expect(eqCalls == cycle)
        outer.setEnabled(false)
        #expect(filterCalls == cycle + 1)
        input.synchronize(selection: .filter, presented: true)
        #expect(!input.equalizer.isEnabled && !input.filter.isEnabled)
        input.synchronize(selection: .equalizer, presented: true)
        #expect(!input.equalizer.isEnabled && !input.filter.isEnabled)
        outer.setEnabled(true)
        #expect(input.equalizer.isEnabled && !input.filter.isEnabled)
    }
    input.equalizer.unregister(eq)
    input.filter.unregister(filter)
    input.unbind()
}

@Test @MainActor func mixerPaneSwitchRestoresTemporaryEQAndCancelsLockedFilterWithAxisReset() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
    let outer = TouchSurfaceInputGate()
    let input = MixerPaneInputSession()
    input.bindParent(outer)
    input.synchronize(selection: .equalizer, presented: true)
    let fader = FaderGestureSession()
    model.setMixer(.low, value: 1.5, deck: .a)
    let held = SurfaceEvent(
        phase: .began, points: [.init(id: 0, x: 0.2, y: 0.25), .init(id: 1, x: 0.2, y: 0.75)], ending: [])
    fader.handle(held, value: 1.5, range: 0...2, reset: 1, axis: .vertical) {
        model.setMixer(.low, value: $0, deck: .a)
    }
    #expect(model.playbackSnapshot?.a.mixer.low == 0.5)
    let eq = input.equalizer.register {
        fader.handle(
            .init(phase: .cancelled, points: [], ending: []), value: 0.5, range: 0...2, reset: 1, axis: .vertical
        ) { model.setMixer(.low, value: $0, deck: .a) }
    }
    input.select(.filter) { #expect(model.playbackSnapshot?.a.mixer.low == 1.5) }
    model.filterLocked = [.a, .b]
    model.filterTouch(x: 0.4, y: 0.3, deck: .b)
    let state = FilterPadContactState()
    var contact = MouseContactSession()
    let action: (SurfaceEvent) -> Void = { event in
        let updateX = state.update(event)
        if event.phase == .cancelled {
            model.releaseFilter(deck: .a, cancelled: true)
        } else if let p = event.remaining.first {
            model.filterTouch(x: p.x, y: p.y, deck: .a, updateX: updateX)
        }
    }
    let point = SurfacePoint(id: 0, x: 0.25, y: 0.75)
    contact.move(to: point, action: action)
    model.setMixer(.filterX, value: 0.8, deck: .a)
    contact.move(to: .init(id: 0, x: 0.25, y: 0.2), action: action)
    #expect(model.playbackSnapshot?.a.mixer.filterX == 0.8)
    let filter = input.filter.register { contact.cancel(action: action) }
    input.select(.equalizer) { #expect(model.playbackSnapshot?.a.mixer.filterEnabled == false) }
    #expect(model.filterLocked.contains(.a) && model.playbackSnapshot?.b.mixer.filterEnabled == true)
    // Reopening cannot turn the old held contact into a new filter gesture.
    input.select(.filter) {}
    contact.move(to: point, action: action)
    #expect(model.playbackSnapshot?.a.mixer.filterEnabled == false)
    contact.end(at: point, action: action)
    contact.move(to: point, action: action)
    #expect(model.playbackSnapshot?.a.mixer.filterEnabled == true)
    #expect(abs((model.playbackSnapshot?.a.mixer.filterX ?? 0) + 0.5) < 1e-9)
    outer.setEnabled(false)
    #expect(model.playbackSnapshot?.a.mixer.filterEnabled == false)
    // The retained fader owner can begin and restore another temporary hold.
    outer.setEnabled(true)
    input.synchronize(selection: .equalizer, presented: true)
    model.setMixer(.low, value: 1.25, deck: .a)
    fader.handle(held, value: 1.25, range: 0...2, reset: 1, axis: .vertical) {
        model.setMixer(.low, value: $0, deck: .a)
    }
    input.unbind()
    #expect(model.playbackSnapshot?.a.mixer.low == 1.25)
    input.equalizer.unregister(eq)
    input.filter.unregister(filter)
    await model.finishForShutdown()
}

@Test @MainActor func hiddenMixerFilterDisplayDoesNotReadOrObserveTheLiveSweepAndReopensFresh() throws {
    let core = try SampleTransport()
    let display = PlaybackControlDisplay()
    display.update(core.snapshot())
    var cache = MixerPaneDisplayCache(MixerFilterDisplayValue(display[.a].mixer))
    let hiddenChanges = MixerPaneChangeCounter()
    let activeChanges = MixerPaneChangeCounter()
    var reads = 0
    func read() -> MixerFilterDisplayValue {
        reads += 1
        return .init(display[.a].mixer)
    }
    withObservationTracking {
        _ = cache.value(active: false, read: read)
    } onChange: {
        hiddenChanges.changed()
    }
    for index in 1...50 {
        try core.setMixer(.filterY, value: Double(index) / 50, deck: .a)
        core.processControlsWhileIdle()
        display.update(core.snapshot())
    }
    #expect(reads == 0 && hiddenChanges.value == 0)
    #expect(cache.value(active: false, read: read).y == 0)
    let fresh = cache.value(active: true, read: read)
    #expect(fresh.y == display[.a].mixer.filterY && fresh.y != cache.frozen.y && reads == 1)
    withObservationTracking {
        _ = cache.value(active: true, read: read)
    } onChange: {
        activeChanges.changed()
    }
    try core.setMixer(.filterY, value: 0.37, deck: .a)
    core.processControlsWhileIdle()
    display.update(core.snapshot())
    #expect(activeChanges.value == 1 && hiddenChanges.value == 0)
    cache.freeze(read())
    let frozen = cache.frozen
    try core.setMixer(.filterX, value: 0.8, deck: .a)
    core.processControlsWhileIdle()
    display.update(core.snapshot())
    #expect(cache.value(active: false, read: read) == frozen)
    #expect(cache.value(active: true, read: read).x == 0.8)
}

@Test @MainActor func hiddenMixerEqualizerAndLockDisplayStayFrozenAndActivationReadsCurrentValues() throws {
    let core = try SampleTransport()
    let display = PlaybackControlDisplay()
    display.update(core.snapshot())
    var eq = MixerPaneDisplayCache(MixerEqualizerDisplayValue(display[.a].mixer))
    var locked = false
    var lockCache = MixerPaneDisplayCache(false)
    var reads = 0
    func readLock() -> Bool {
        reads += 1
        return locked
    }
    eq.freeze(.init(display[.a].mixer))
    lockCache.freeze(readLock())
    let changes = MixerPaneChangeCounter()
    withObservationTracking {
        _ = eq.value(active: false) { .init(display[.a].mixer) }
    } onChange: {
        changes.changed()
    }
    try core.setMixer(.low, value: 1.4, deck: .a)
    try core.setMixer(.volume, value: 0.75, deck: .a)
    core.processControlsWhileIdle()
    display.update(core.snapshot())
    locked = true
    #expect(eq.value(active: false) { .init(display[.a].mixer) }.low == 1)
    #expect(eq.value(active: true) { .init(display[.a].mixer) }.low == 1.4)
    #expect(eq.value(active: true) { .init(display[.a].mixer) }.volume == 0.75)
    #expect(changes.value == 0)
    #expect(!lockCache.value(active: false, read: readLock) && reads == 1)
    #expect(lockCache.value(active: true, read: readLock) && reads == 2)
}

@Test @MainActor func mixerPaneReconcilesRejectedBindingsAndIgnoresOldParentAfterUnbind() {
    let outer = TouchSurfaceInputGate()
    let input = MixerPaneInputSession()
    input.bindParent(outer)
    input.synchronize(selection: .filter, presented: true)
    let actual = MixerPanel.filter
    var cancelled = 0
    let registration = input.filter.register { cancelled += 1 }
    input.select(.equalizer) {
        #expect(cancelled == 1)// A constant preview binding retains its original value.
    }
    input.synchronize(selection: actual, presented: true)
    #expect(input.filter.isEnabled && !input.equalizer.isEnabled)
    input.unbind()
    #expect(cancelled == 2)
    outer.setEnabled(false)
    outer.setEnabled(true)
    #expect(!input.filter.isEnabled && !input.equalizer.isEnabled && cancelled == 2)
    input.filter.unregister(registration)
}

@Test @MainActor func mixerPaneParentOpeningEnablesTheSelectedPaneWithoutChildResynchronization() {
    for selected in MixerPanel.allCases {
        let outer = TouchSurfaceInputGate()
        let input = MixerPaneInputSession()
        outer.setEnabled(false)
        input.bindParent(outer)
        input.synchronize(selection: selected, presented: true)
        #expect(!input.equalizer.isEnabled && !input.filter.isEnabled)
        outer.setEnabled(true)
        #expect(input.equalizer.isEnabled == (selected == .equalizer))
        #expect(input.filter.isEnabled == (selected == .filter))
        outer.setEnabled(false)
        #expect(!input.equalizer.isEnabled && !input.filter.isEnabled)
        input.unbind()
    }
}

@Test @MainActor func mixerPaneParentOpeningWhileHiddenKeepsBothPanesDisabled() {
    let outer = TouchSurfaceInputGate()
    let input = MixerPaneInputSession()
    outer.setEnabled(false)
    input.bindParent(outer)
    input.synchronize(selection: .filter, presented: false)
    outer.setEnabled(true)
    #expect(!input.equalizer.isEnabled && !input.filter.isEnabled)
    input.synchronize(selection: .filter, presented: true)
    #expect(input.filter.isEnabled && !input.equalizer.isEnabled)
    input.synchronize(selection: .filter, presented: false)
    outer.setEnabled(false)
    outer.setEnabled(true)
    #expect(!input.equalizer.isEnabled && !input.filter.isEnabled)
    input.unbind()
}

@Test @MainActor func gateEnabledObserversAllowRemovalDuringDeliveryAndKeepCancellationSemantics() {
    let gate = TouchSurfaceInputGate()
    var ids: [UUID] = []
    var initial = 0
    var closed = 0
    var cancellations = 0
    for _ in 0..<2 {
        ids.append(
            gate.observeEnabled { enabled in
                if enabled {
                    initial += 1
                } else {
                    closed += 1
                    for id in ids { gate.removeEnabledObserver(id) }
                }
            })
    }
    let cancellation = gate.register { cancellations += 1 }
    #expect(initial == 2 && closed == 0 && cancellations == 0)
    gate.setEnabled(false)
    // The first callback removes both observer registrations, regardless of dictionary order.
    #expect(closed == 1 && cancellations == 1)
    gate.setEnabled(true)
    gate.setEnabled(false)
    #expect(initial == 2 && closed == 1 && cancellations == 2)
    var current: Bool?
    let immediate = gate.observeEnabled { current = $0 }
    #expect(current == false)
    gate.removeEnabledObserver(immediate)
    gate.unregister(cancellation)
}

@Test @MainActor func gateEnabledObserverLifecyclesAndWeakPaneOwnershipDoNotLeaveActiveCallbacks() {
    let outer = TouchSurfaceInputGate()
    var calls = 0
    for cycle in 1...100 {
        let id = outer.observeEnabled { _ in calls += 1 }
        outer.setEnabled(false)
        outer.setEnabled(true)
        outer.removeEnabledObserver(id)
        #expect(calls == cycle * 3)
        outer.setEnabled(false)
        outer.setEnabled(true)
        #expect(calls == cycle * 3)
    }
    weak var released: MixerPaneInputSession?
    do {
        let input = MixerPaneInputSession()
        input.bindParent(outer)
        input.synchronize(selection: .equalizer, presented: true)
        released = input
        input.unbind()
    }
    #expect(released == nil)
    outer.setEnabled(false)
    outer.setEnabled(true)
    #expect(calls == 300)
}
