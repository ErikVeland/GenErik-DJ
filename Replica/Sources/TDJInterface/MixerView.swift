import SwiftUI
import TDJCore

enum MixerPanel: String, CaseIterable {
    case equalizer = "Equalizer"
    case filter = "Filter"
}

@MainActor struct DeckMixerView: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    @Binding var panel: MixerPanel
    var width: CGFloat = 250
    @State private var input = MixerPaneInputSession()
    @Environment(\.deckPanelPresented) private var panelPresented
    @Environment(\.touchSurfaceInputGate) private var parentInput
    @Environment(\.touchSurfaceAcceptsNewContacts) private var acceptsNewContacts
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 1) {
                ForEach(MixerPanel.allCases, id: \.self) { item in
                    Button {
                        input.select(item) { panel = item }
                        input.synchronize(selection: panel, presented: panelPresented)
                    } label: {
                        Text(item.rawValue).font(.system(size: 11)).frame(maxWidth: .infinity).frame(height: 44)
                            .foregroundStyle(panel == item ? PerformancePalette.cyan : Color(white: 0.7)).background(
                                panel == item ? Color.white.opacity(0.12) : Color.black.opacity(0.2))
                    }.accessibilityLabel("Deck \(deck.rawValue.uppercased()) \(item.rawValue)")
                }
            }.disabled(!acceptsNewContacts)
            ZStack {
                RetainedEqualizerPane(model: model, deck: deck, active: panelPresented && panel == .equalizer).padding(
                    6
                ).environment(\.touchSurfaceInputGate, input.equalizer).opacity(panel == .equalizer ? 1 : 0)
                    .allowsHitTesting(panelPresented && panel == .equalizer).accessibilityHidden(
                        !panelPresented || panel != .equalizer
                    ).transaction { $0.animation = nil }
                RetainedFilterPane(model: model, deck: deck, active: panelPresented && panel == .filter).padding(6)
                    .environment(\.touchSurfaceInputGate, input.filter).opacity(panel == .filter ? 1 : 0)
                    .allowsHitTesting(panelPresented && panel == .filter).accessibilityHidden(
                        !panelPresented || panel != .filter
                    ).transaction { $0.animation = nil }
            }
        }.frame(width: width).frame(maxHeight: .infinity).background(Color.black.opacity(0.7)).onAppear {
            input.bindParent(parentInput)
            input.synchronize(selection: panel, presented: panelPresented)
        }.onChange(of: panel) { _, selection in input.synchronize(selection: selection, presented: panelPresented) }
            .onChange(of: panelPresented) { _, presented in input.synchronize(selection: panel, presented: presented) }
            .onChange(of: parentInput.map(ObjectIdentifier.init)) { _, _ in input.bindParent(parentInput) }.onDisappear
        { input.unbind() }
    }
}

@MainActor private struct RetainedEqualizerPane: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let active: Bool
    @State private var display = MixerPaneDisplayCache(MixerEqualizerDisplayValue())
    private func liveValue() -> MixerEqualizerDisplayValue { .init(model.controlDisplay[deck].mixer) }
    var body: some View {
        let value = display.value(active: active, read: liveValue)
        HStack(spacing: 1) {
            control("Low", .low, value.low, range: 0...2)
            control("Mid", .mid, value.mid, range: 0...2)
            control("High", .high, value.high, range: 0...2)
            control("Volume", .volume, value.volume, range: 0...1)
        }.onChange(of: active, initial: true) { _, visible in if !visible { display.freeze(liveValue()) } }
    }
    private func control(_ name: String, _ parameter: MixerParameter, _ value: Double, range: ClosedRange<Double>)
        -> some View
    {
        VStack(spacing: 4) {
            Text(name).font(.system(size: 9)).foregroundStyle(Color(white: 0.6)).padding(.top, 5)
            TouchFader(
                value: value, range: range, reset: parameter == .volume ? nil : 1, axis: .vertical,
                readValue: { model.mixerFaderValue(parameter, deck: deck) ?? value }
            ) { model.setMixer(parameter, value: $0, deck: deck) }.accessibilityLabel(
                "Deck \(deck.rawValue.uppercased()) \(name)")
        }.background(Color.black.opacity(0.3))
    }
}

@MainActor private struct RetainedFilterPane: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let active: Bool
    @State private var contact = FilterPadContactState()
    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                ZStack {
                    Color.black.opacity(0.4)
                    RetainedFilterGrid(size: geometry.size).equatable()
                    RetainedFilterMarker(model: model, deck: deck, active: active, size: geometry.size)
                    TouchSurface(geometryPolicy: .retainContactSpace) { event in
                        let updateX = contact.update(event)
                        if event.phase == .cancelled {
                            model.releaseFilter(deck: deck, cancelled: true)
                        } else if event.phase == .ended && event.remaining.isEmpty {
                            model.releaseFilter(deck: deck)
                        } else if let point = event.remaining.first {
                            model.filterTouch(x: point.x, y: point.y, deck: deck, updateX: updateX)
                        }
                    }.accessibilityLabel("Filter cutoff and resonance")
                }.clipped()
                RetainedFilterLock(model: model, deck: deck, active: active)
            }
        }.onChange(of: active) { _, visible in if !visible { cancelFilterContact() } }.onDisappear {
            cancelFilterContact()
        }
    }
    private func cancelFilterContact() {
        if contact.isTouching { model.releaseFilter(deck: deck, cancelled: true) }
        contact.reset()
    }
}

/// The filter grid depends only on pane size.
private struct RetainedFilterGrid: View, Equatable {
    let size: CGSize
    var body: some View {
        Path { path in
            for tick in 0...8 {
                let x = max(1, size.width - 44) * Double(tick) / 8
                let y = size.height * Double(tick) / 8
                path.move(to: .init(x: x, y: 0))
                path.addLine(to: .init(x: x, y: size.height))
                path.move(to: .init(x: 0, y: y))
                path.addLine(to: .init(x: max(1, size.width - 44), y: y))
            }
        }.stroke(.white.opacity(0.08), lineWidth: 1)
    }
}

@MainActor private struct RetainedFilterMarker: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let active: Bool
    let size: CGSize
    @State private var display = MixerPaneDisplayCache(MixerFilterDisplayValue())
    private func liveValue() -> MixerFilterDisplayValue { .init(model.controlDisplay[deck].mixer) }
    var body: some View {
        let value = display.value(active: active, read: liveValue)
        let colour = value.enabled ? PerformancePalette.cyan : Color.gray
        Circle().stroke(colour.opacity(0.7), lineWidth: 1).frame(width: 28, height: 28).overlay {
            Circle().fill(colour).frame(width: 10, height: 10)
        }.position(x: ((value.x) + 1) / 2 * max(1, size.width - 44), y: (1 - value.y) * size.height).onChange(
            of: active, initial: true
        ) { _, visible in if !visible { display.freeze(liveValue()) } }
    }
}

@MainActor private struct RetainedFilterLock: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let active: Bool
    @State private var display = MixerPaneDisplayCache(false)
    @Environment(\.touchSurfaceAcceptsNewContacts) private var acceptsNewContacts
    private func liveValue() -> Bool { model.filterLocked.contains(deck) }
    var body: some View {
        let locked = display.value(active: active, read: liveValue)
        Button {
            guard active else { return }
            if model.filterLocked.contains(deck) {
                model.filterLocked.remove(deck)
                model.releaseFilter(deck: deck)
            } else {
                model.filterLocked.insert(deck)
            }
        } label: {
            Image(systemName: locked ? "lock.fill" : "lock.open")
        }.frame(width: 44, height: 44).foregroundStyle(locked ? PerformancePalette.cyan : Color(white: 0.65))
            .accessibilityLabel("Lock filter on deck \(deck.rawValue.uppercased())").disabled(!acceptsNewContacts)
            .onChange(of: active, initial: true) { _, visible in if !visible { display.freeze(liveValue()) } }
    }
}

@MainActor struct CrossfaderView: View {
    @Bindable var model: ReplicaModel
    var width: CGFloat = 36
    var showsDeckLabels = true
    var verticalPadding: CGFloat = 12
    @State private var contact = CrossfaderGestureSession()
    @State private var detent = CrossfaderDetent()
    @GestureState private var dragging = false

    private func setPosition(_ value: Double) {
        model.setMixer(.crossfader, value: value)
    }

    @ViewBuilder private func touchInput(height: CGFloat, inset: CGFloat) -> some View {
        #if os(iOS)
            if UIDevice.current.userInterfaceIdiom == .pad {
                TouchSurface(geometryPolicy: .retainContactSpace) {
                    contact.handle($0, height: height, inset: inset, change: setPosition)
                }
            } else {
                dragInput(height: height, inset: inset)
            }
        #else
            dragInput(height: height, inset: inset)
        #endif
    }

    private func dragInput(height: CGFloat, inset: CGFloat) -> some View {
        Color.clear.contentShape(Rectangle()).gesture(
            DragGesture(minimumDistance: 0).updating($dragging) { _, active, _ in active = true }.onChanged {
                let value = CrossfaderGestureSession.value(y: $0.location.y, height: height, inset: inset)
                setPosition(value)
                if TactileFeedback.hasHardwareHaptics && detent.shouldClick(at: value) {
                    TactileFeedback.playSelection()
                }
            }.onEnded { _ in
                if TactileFeedback.hasHardwareHaptics { detent.reset() }
            }
        ).onChange(of: dragging) { _, active in
            if !active && TactileFeedback.hasHardwareHaptics { detent.reset() }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if showsDeckLabels { Text("A").font(.caption.bold()) }
            GeometryReader { geometry in
                let inset: CGFloat = width > 36 ? 10 : 8
                let travel = geometry.size.height - inset * 2
                let position = model.controlDisplay.crossfader
                let centred = TactileFeedback.isEnabled && TactileFeedback.isAtFaderCentre(value: position, travel: travel)
                let centreMark = centred ? PerformancePalette.cyan : PerformancePalette.secondaryText.opacity(0.5)
                ZStack {
                    RoundedRectangle(cornerRadius: 3).fill(Color.black.opacity(0.6)).overlay {
                        RoundedRectangle(cornerRadius: 3).strokeBorder(PerformancePalette.secondaryText.opacity(0.3))
                    }.frame(width: width > 36 ? width - 16 : 10)
                    if width > 36 {
                        VStack {
                            Text("A")
                            Spacer(minLength: 0)
                            Rectangle().fill(centreMark).frame(height: 1)
                            Spacer(minLength: 0)
                            Text("B")
                        }.font(.system(size: 11, weight: .bold)).foregroundStyle(PerformancePalette.secondaryText)
                            .padding(.vertical, 4).padding(.horizontal, 14).allowsHitTesting(false)
                    } else if TactileFeedback.isEnabled {
                        Rectangle().fill(centreMark).frame(width: 18, height: 1).allowsHitTesting(false)
                    }
                    RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.35)).frame(
                        width: max(24, width - 12), height: inset * 2
                    ).overlay {
                        Rectangle().fill(centred ? PerformancePalette.cyan : Color(white: 0.7))
                            .frame(height: 6).padding(.horizontal, 5)
                    }.position(
                        x: geometry.size.width / 2,
                        y: inset + travel * position)
                }.frame(maxWidth: .infinity, maxHeight: .infinity).overlay {
                    touchInput(height: geometry.size.height, inset: inset)
                }.accessibilityLabel("Crossfader").accessibilityValue(
                    String(format: "%.0f percent toward B", (model.controlDisplay.crossfader) * 100)
                ).accessibilityAdjustableAction { direction in
                    let current = model.controlDisplay.crossfader
                    model.setMixer(
                        .crossfader, value: min(1, max(0, current + (direction == .increment ? 0.05 : -0.05))))
                }
            }
            if showsDeckLabels { Text("B").font(.caption.bold()) }
        }.padding(.vertical, verticalPadding).frame(width: width).background(PerformancePalette.panel)
    }
}

@MainActor struct OutputSettingsView: View {
    @Bindable var model: ReplicaModel

    private var splitOutput: Bool { model.outputRoute == .masterAndHeadphones }
    private var recording: Bool { model.isRecording || model.recordingFinishing }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let device = model.automaticOutputDevice {
                VStack(alignment: .leading, spacing: 4) {
                    Text(device).fontWeight(.semibold)
                    detail("This device routes master and headphones automatically.")
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle(
                        "Split Output",
                        isOn: Binding(
                            get: { splitOutput },
                            set: { model.setOutputRoute($0 ? .masterAndHeadphones : .stereoMaster) })
                    ).tint(PerformancePalette.cyan).disabled(recording)
                    if splitOutput {
                        detail("Master 1–2 · Headphones 3–4")
                        detail("Requires a four-channel audio device.")
                    } else {
                        detail("Stereo master only. Headphone cue is off.")
                    }
                    if recording { detail("Finish recording to change the output.") }
                }
            }

            Divider()
            if model.storeAccess.hasPerformanceTiming {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.storeAccess.isUnlocked(.openFormat)
                        ? "Open Format · Unlocked"
                        : "Open Format · \(remainingPerformanceTime)")
                        .font(.caption.monospacedDigit())
                    Button("End Performance") { model.endPerformance() }
                        .disabled(!model.canEndPerformance)
                    detail("Stop all decks and finish recording to reset the per-performance limits.")
                }
                Divider()
            }
            Toggle("Main Compressor", isOn: $model.mainCompressorEnabled)
            detail("Softens loud peaks on the main output. Headphones and recordings are unchanged.")
            level("Headphone Level", .monitor, model.playbackSnapshot?.monitorGain ?? 0.5)
            VStack(alignment: .leading, spacing: 2) {
                Text("Headphones Mix").fontWeight(.semibold)
                TouchFader(value: cueBlend, range: 0...1, reset: 0.5, horizontalHeight: 44, readValue: { cueBlend }) {
                    model.setMixer(.cueBlend, value: $0)
                }.accessibilityRepresentation {
                    Slider(
                        value: Binding(get: { cueBlend }, set: { model.setMixer(.cueBlend, value: $0) }),
                        in: 0...1, step: 0.05
                    ).accessibilityLabel("Headphones Mix").accessibilityHint("Cue at zero percent, Master at 100 percent.")
                }
                HStack {
                    detail("Cue")
                    Spacer()
                    detail("Master")
                }.accessibilityHidden(true)
            }
            #if os(macOS)
                Divider()
                Button(model.z1Enabled ? "Disconnect Z1" : "Connect original Z1") { model.toggleZ1() }
                detail(model.z1Status)
            #endif
            SettingsPageLink("Feature access", detail: "View purchase options and restore purchases") {
                SettingsDetailPage("Feature access") { StoreAccessSettings(model: model) }
            }
        }
    }

    private var cueBlend: Double { model.playbackSnapshot?.cueBlend ?? 0 }
    private var remainingPerformanceTime: String {
        let seconds = Int(ceil(model.storeAccess.performanceRemaining))
        return String(format: "%d:%02d remaining", seconds / 60, seconds % 60)
    }

    private func detail(_ title: String) -> some View {
        Text(title).font(.caption).foregroundStyle(PerformancePalette.secondaryText)
    }

    private func level(_ title: String, _ parameter: MixerParameter, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).fontWeight(.semibold)
            Slider(value: Binding(get: { value }, set: { model.setMixer(parameter, value: $0) }), in: 0...1)
                .tint(PerformancePalette.cyan).accessibilityLabel(title)
        }
    }
}
