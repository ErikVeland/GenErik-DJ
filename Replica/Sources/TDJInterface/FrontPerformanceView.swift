import SwiftUI
import TDJCore

@MainActor struct FrontPerformanceView: View {
    @Bindable var model: ReplicaModel
    var importAudio: () -> Void
    var linkCollection: () -> Void
    @Binding var outputPresented: Bool
    let bottomInset: CGFloat
    let fourDecks: Bool
    @State private var selection = FrontDeckSelection(selected: DeckID.a)
    @State private var deckSlide = FrontDeckSlideState()
    @State private var panelsA = DeckPanelPresentation()
    @State private var panelsB = DeckPanelPresentation()
    @State private var panelsC = DeckPanelPresentation()
    @State private var panelsD = DeckPanelPresentation()
    @State private var browser = FrontBrowserPanelState()
    @State private var requestedTab = BrowserListTab.songs
    @State private var browserRequest = UUID()
    @State private var previousBrowserVisible = false
    @AppStorage("front.activeDeck") private var savedDeck = "a"
    @ScaledMetric(relativeTo: .body) private var selectorHeight = 44.0
    @ScaledMetric(relativeTo: .subheadline) private var baseControlsHeight = 44.0
    @Environment(\.touchSurfaceInterruption) private var interruption
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var decks: [DeckID] { fourDecks ? DeckID.allCases : DeckID.primary }
    private var activeDeck: DeckID { availableDeck(selection.selected) }
    private var activeDeckIndex: Int { Int(activeDeck.transportIndex) }
    private var visibleDeckIndices: ClosedRange<Int> {
        max(0, activeDeckIndex - 1)...min(decks.count - 1, activeDeckIndex + 1)
    }
    private var panels: DeckPanelPresentation { panels(for: activeDeck) }
    private var controlsHeight: Double { baseControlsHeight + bottomInset }

    var body: some View {
        GeometryReader { space in
            let layout = FrontWorkspaceGeometry(
                width: space.size.width, height: space.size.height, browserExtent: browser.extent,
                selectorHeight: selectorHeight, controlsHeight: controlsHeight)
            let bottomOcclusions = space.horizontalOcclusionInsets(in: layout.controls)
            VStack(spacing: 0) {
                deckSelector.frame(height: layout.selector.height)
                ZStack {
                    ForEach(visibleDeckIndices, id: \.self) { index in
                        let deck = decks[index]
                        retainedDeck(deck, panels: panels(for: deck))
                            .frame(width: layout.deck.width, height: layout.deck.height)
                            .offset(x: deckSlide.offset(deck: index, width: layout.deck.width))
                    }
                }.environment(\.touchSurfaceInterruption, selection.contactID).frame(height: layout.deck.height)
                    .clipped()
                browserBar.frame(width: layout.handle.width, height: layout.handle.height)
                FrontBrowserView(
                    model: model, importAudio: importAudio, linkCollection: linkCollection, requestedTab: requestedTab,
                    navigationID: browserRequest, destinationDeck: activeDeck, fourDecks: fourDecks
                ).environment(\.browserArtworkModel, model)
                    .environment(\.touchSurfaceInterruption, browser.contactID).frame(
                    width: layout.library.width, height: layout.library.height, alignment: .top
                ).clipped().allowsHitTesting(browser.acceptsContentInput).disabled(!browser.acceptsContentInput)
                    .accessibilityHidden(!browser.acceptsContentInput)
                HStack(spacing: 4) {
                    performanceControls(height: layout.controls.height).id(activeDeck)
                    AudioQuickButton(model: model, isPresented: $outputPresented)
                        .buttonStyle(FrontControlButtonStyle(height: layout.controls.height, corner: .trailing))
                        .frame(width: 56)
                }.buttonStyle(FrontControlButtonStyle(height: layout.controls.height))
                    .padding(.leading, bottomOcclusions.leading).padding(.trailing, bottomOcclusions.trailing)
                    .frame(width: layout.controls.width, height: layout.controls.height)
                    .background(PerformancePalette.frame).protectsFrontDeckSwipe()
            }.frame(width: space.size.width, height: space.size.height, alignment: .top).clipped().background(
                PerformancePalette.stage
            ).overlayPreferenceValue(FrontDeckSwipeProtectionKey.self) { anchors in
                GeometryReader { geometry in
                    FrontDeckSwipeCapture(
                        protectedRegions: anchors.map { geometry[$0] }, selectorRegion: layout.selector,
                        contactID: deckSlide.sessionID, acceptsNewSwipe: !deckSlide.blocksDeckInput
                    ) { event in handleSwipe(event, width: layout.deck.width) }.allowsHitTesting(false)
                }
            }.environment(\.frontDeckSwipeEnabled, true).environment(\.performancePanelPortrait, true).animation(
                reduceMotion || browser.isDragging ? nil : .smooth(duration: 0.22), value: browser.extent
            ).onAppear {
                browser.configure(
                    width: space.size.width, height: space.size.height, selectorHeight: selectorHeight,
                    controlsHeight: controlsHeight)
                selection.select(availableDeck(DeckID(rawValue: savedDeck) ?? .a))
                deckSlide.reset(selected: activeDeckIndex)
                previousBrowserVisible = model.browserVisible
                model.browserVisible = false
            }.onChange(of: selection.selected) { _, deck in savedDeck = deck.rawValue }.onChange(of: fourDecks) {
                selection.select(activeDeck)
                resetDeckSlide()
            }.onChange(of: space.size) {
                _, size in
                resetDeckSlide()
                browser.configure(
                    width: size.width, height: size.height, selectorHeight: selectorHeight,
                    controlsHeight: controlsHeight)
            }.onChange(of: selectorHeight) { _, _ in
                resetDeckSlide()
                browser.configure(
                    width: space.size.width, height: space.size.height, selectorHeight: selectorHeight,
                    controlsHeight: controlsHeight)
            }.onChange(of: controlsHeight) { _, _ in
                resetDeckSlide()
                browser.configure(
                    width: space.size.width, height: space.size.height, selectorHeight: selectorHeight,
                    controlsHeight: controlsHeight)
            }.onChange(of: model.browserPresentationID) { _, _ in
                browser.apply(.expand)
                model.browserVisible = true
            }.onChange(of: model.browserVisible) { _, visible in browser.setPresented(visible) }
            .onReceive(model.browserLoadDismissals) {
                if let destination = model.browserLoadDestination {
                    let deck = availableDeck(destination)
                    resetDeckSlide()
                    selection.select(deck)
                    savedDeck = deck.rawValue
                }
                browser.setPresented(false)
            }.onChange(
                of: interruption
            ) { _, _ in
                resetDeckSlide()
                selection.interrupt()
                browser.interrupt()
            }.onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    resetDeckSlide()
                    selection.interrupt()
                    browser.interrupt()
                }
            }.onDisappear {
                browser.interrupt()
                resetDeckSlide()
                selection.interrupt()
                model.browserVisible = previousBrowserVisible
            }
        }
    }

    private func availableDeck(_ deck: DeckID) -> DeckID {
        if fourDecks { return deck }
        return deck.leftSide ? .a : .b
    }

    private func panels(for deck: DeckID) -> DeckPanelPresentation {
        switch deck {
        case .a: panelsA
        case .b: panelsB
        case .c: panelsC
        case .d: panelsD
        }
    }

    @ViewBuilder private var deckSelector: some View {
        if fourDecks {
            HStack(spacing: 1) {
                ForEach(decks, id: \.self) { deck in
                    let selected = activeDeck == deck
                    let label = deck.rawValue.uppercased()
                    Button {
                        settleDeck(on: deck)
                    } label: {
                        VStack(spacing: 2) {
                            Text(label).font(.headline)
                            Circle().fill(model.controlDisplay[deck].phase.active ? PerformancePalette.syncGreen : .clear)
                                .frame(width: 4, height: 4)
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                            .foregroundStyle(selected ? PerformancePalette.cyan : PerformancePalette.text)
                            .background(selected ? PerformancePalette.sunken : PerformancePalette.panel)
                            .contentShape(Rectangle())
                    }.accessibilityLabel("Show deck \(label)")
                        .accessibilityValue(status(deck))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        } else {
            twoDeckSelector
        }
    }

    private var twoDeckSelector: some View {
        let otherDeck: DeckID = activeDeck == .a ? .b : .a
        let title = model.pendingNativeSelection[otherDeck]?.title ?? model.track(otherDeck)?.title ?? "No track"
        return Button {
            settleDeck(on: otherDeck)
        } label: {
            otherDeckWaveform(otherDeck).opacity(0.5).allowsHitTesting(false).accessibilityHidden(true).overlay {
                HStack(spacing: 8) {
                    Text(otherDeck.rawValue.uppercased()).font(.headline)
                    Text(title).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(status(otherDeck))
                    Image(systemName: "arrow.left.arrow.right")
                }.font(.caption.weight(.semibold)).padding(.horizontal, 10).allowsHitTesting(false)
            }.background(PerformancePalette.panel).contentShape(Rectangle())
        }.accessibilityLabel(
            "Switch to deck \(otherDeck.rawValue.uppercased()), \(status(otherDeck)), \(title)")
    }

    private func otherDeckWaveform(_ deck: DeckID) -> some View {
        ZStack {
            PerformancePalette.sunken
            if let track = model.track(deck), model.pendingNativeSelection[deck] == nil {
                WaveformView(
                    track: track, grid: nil, centerFrame: Double(track.analysis.frameCount) / 2,
                    visibleSeconds: track.analysis.duration, sections: model.sectionColourRanges(deck: deck, track: track)
                ).equatable()
            }
        }
    }

    private func status(_ deck: DeckID) -> String {
        if model.preparingTrack.contains(deck) || model.preparingPlayback.contains(deck) { return "Loading" }
        return switch model.controlDisplay[deck].phase {
        case .playing: "Playing"
        case .queued: "Queued"
        case .paused: "Paused"
        case .ended: "Ended"
        case .empty: "Empty"
        case .ready: "Ready"
        }
    }

    private func retainedDeck(_ deck: DeckID, panels: DeckPanelPresentation) -> some View {
        DeckView(
            model: model, deck: deck, panels: panels, showsSideHandles: false,
            requestPerformanceSpace: { _ in
                guard activeDeck == deck else { return }
                apply(.performance)
            }
        ).allowsHitTesting(activeDeck == deck && !deckSlide.blocksDeckInput).disabled(
            activeDeck != deck || deckSlide.blocksDeckInput
        ).accessibilityHidden(activeDeck != deck || deckSlide.blocksDeckInput).environment(
            \.frontDeckSwipeEnabled, activeDeck == deck)
    }

    private func handleSwipe(_ event: FrontDeckSwipeEvent, width: Double) {
        switch event {
        case .began(let horizontal, let vertical):
            guard deckSlide.begin(selected: activeDeckIndex, deckCount: decks.count, width: width) else { return }
            selection.interrupt()
            deckSlide.update(horizontal: horizontal, vertical: vertical)
        case .changed(let horizontal, let vertical): deckSlide.update(horizontal: horizontal, vertical: vertical)
        case .ended(let horizontal, let vertical, let velocity):
            guard deckSlide.isDragging else { return }
            deckSlide.update(horizontal: horizontal, vertical: vertical)
            let settlementID = UUID()
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.24), completionCriteria: .logicallyComplete) {
                deckSlide.end(velocity: velocity, settlementID: settlementID)
            } completion: {
                completeDeckSlide(settlementID)
            }
        case .cancelled: settleDeck(on: activeDeck)
        }
    }

    private func settleDeck(on deck: DeckID) {
        guard deckSlide.blocksDeckInput || deck != activeDeck else { return }
        let index = Int(deck.transportIndex)
        if abs(index - activeDeckIndex) > 1 {
            TactileFeedback.selection(whenChanging: activeDeck) { selection.select(deck) }
            resetDeckSlide()
            return
        }
        selection.interrupt()
        let settlementID = UUID()
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.24), completionCriteria: .logicallyComplete) {
            deckSlide.settle(on: index, settlementID: settlementID)
        } completion: {
            completeDeckSlide(settlementID)
        }
    }

    private func completeDeckSlide(_ settlementID: UUID) {
        guard let index = deckSlide.complete(settlementID: settlementID), decks.indices.contains(index) else { return }
        TactileFeedback.selection(whenChanging: activeDeck) {
            selection.select(decks[index])
        }
    }

    private func resetDeckSlide() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { deckSlide.reset(selected: activeDeckIndex) }
    }

    private var browserBar: some View {
        HStack(spacing: 4) {
            FrontLibraryGrip(
                begin: { browser.beginDrag() }, update: { browser.updateDrag(translation: $0) },
                end: {
                    let reachedStop = browser.endDrag(velocity: $0)
                    model.browserVisible = browser.extent > 0
                    if reachedStop { TactileFeedback.playPanelStop() }
                }, cancel: { browser.cancelDrag() },
                adjust: {
                    browser.adjust(by: $0)
                    model.browserVisible = browser.extent > 0
                }
            ).protectsFrontDeckSwipe()
            crossfader.protectsFrontDeckSwipe()
            Menu {
                Button("Songs", systemImage: "music.note") { open(.songs) }
                Button("Suggestions", systemImage: "sparkles") { open(.suggestions) }
                Divider()
                ForEach(LibraryWorkspaceShortcut.allCases, id: \.self) { shortcut in
                    Button(shortcut.rawValue) { apply(shortcut) }
                }
            } label: {
                Image(systemName: "music.note.list").frame(width: 44, height: 44)
            }.accessibilityLabel("Library and workspace").protectsFrontDeckSwipe()
        }.font(.subheadline.weight(.semibold)).foregroundStyle(PerformancePalette.text).background(
            PerformancePalette.frame)
    }

    private func open(_ tab: BrowserListTab) {
        let changed = requestedTab != tab || browser.extent != browser.maximumExtent
        requestedTab = tab
        browserRequest = UUID()
        browser.apply(.expand)
        model.browserVisible = true
        if changed { TactileFeedback.playSelection() }
    }

    private func apply(_ shortcut: LibraryWorkspaceShortcut) {
        TactileFeedback.selection(whenChanging: browser.extent) {
            browser.apply(shortcut)
            model.browserVisible = browser.extent > 0
        }
    }

    private func performanceControls(height: CGFloat) -> some View {
        HStack(spacing: 4) {
            Button("FX") {
                TactileFeedback.selection(whenChanging: panels.effectsVisible) { panels.toggleEffects() }
            }.foregroundStyle(
                panels.effectsVisible ? Color.orange : PerformancePalette.text)
                .buttonStyle(FrontControlButtonStyle(height: height, corner: .leading))
            Button("EQ") {
                TactileFeedback.selection(whenChanging: panels.mixerVisible) { panels.toggleMixer() }
            }.foregroundStyle(
                panels.mixerVisible ? PerformancePalette.cyan : PerformancePalette.text)
            Button {
                model.toggleLoopFromButton(deck: activeDeck)
            } label: {
                Image(systemName: "repeat")
            }.foregroundStyle(
                model.playbackSnapshot?[activeDeck].loopEnabled == true
                    ? PerformancePalette.syncGreen : PerformancePalette.text
            ).accessibilityLabel("Loop on deck \(activeDeck.rawValue.uppercased())")
            Button {
                model.toggleSyncFromButton(deck: activeDeck)
            } label: {
                Text("Sync").foregroundStyle(
                    model.playbackSnapshot?[activeDeck].synced == true
                        ? PerformancePalette.syncGreen : PerformancePalette.text
                )
            }.accessibilityLabel("Sync deck \(activeDeck.rawValue.uppercased())")
                .accessibilityAddTraits(model.playbackSnapshot?[activeDeck].synced == true ? .isSelected : [])
            DeckPlaybackButton(model: model, deck: activeDeck)
        }.disabled(model.track(activeDeck) == nil)
    }

    private var crossfader: some View {
        HStack(spacing: 8) {
            LibraryDeckBadge(model: model, deck: .a, showsPlayback: browser.acceptsContentInput)
            TouchFader(
                value: model.controlDisplay.crossfader, range: 0...1, reset: 0.5, horizontalHeight: 44, centreHaptics: true,
                readValue: { model.controlDisplay.crossfader }, change: { model.setMixer(.crossfader, value: $0) }
            ).accessibilityElement(children: .ignore).accessibilityLabel("Crossfader").accessibilityValue(
                String(format: "%.0f percent toward B", model.controlDisplay.crossfader * 100)
            ).accessibilityAdjustableAction { direction in
                model.setMixer(
                    .crossfader,
                    value: min(1, max(0, model.controlDisplay.crossfader + (direction == .increment ? 0.05 : -0.05))))
            }
            LibraryDeckBadge(model: model, deck: .b, showsPlayback: browser.acceptsContentInput)
        }.padding(.horizontal, 12).background(PerformancePalette.panel)
    }
}

private struct FrontControlButtonStyle: ButtonStyle {
    let height: CGFloat
    var corner: HorizontalEdge? = nil

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if #available(iOS 26, macOS 26, *), let corner {
            label(configuration, in: ConcentricRectangle(
                uniformTopCorners: .fixed(4),
                bottomLeadingCorner: corner == .leading ? .concentric : .fixed(4),
                bottomTrailingCorner: corner == .trailing ? .concentric : .fixed(4)))
        } else {
            label(configuration, in: RoundedRectangle(cornerRadius: 4))
        }
    }

    private func label(_ configuration: Configuration, in outline: some Shape) -> some View {
        configuration.label.lineLimit(1).minimumScaleFactor(0.8)
            .font(.subheadline.weight(.bold)).frame(maxWidth: .infinity).frame(height: height).background(
                configuration.isPressed ? PerformancePalette.raised : PerformancePalette.panel,
                in: outline
            ).contentShape(outline)
    }
}

private struct FrontLibraryGrip: View {
    let begin: () -> Void
    let update: (Double) -> Void
    let end: (Double) -> Void
    let cancel: () -> Void
    let adjust: (Double) -> Void
    @GestureState private var touching = false
    @State private var vertical: Bool?

    var body: some View {
        Image(systemName: "line.3.horizontal").frame(width: 44, height: 44).contentShape(Rectangle()).gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .global).updating($touching) { _, active, _ in
                active = true
            }.onChanged { value in
                if vertical == nil {
                    vertical = abs(value.translation.height) >= abs(value.translation.width)
                    if vertical == true { begin() }
                }
                if vertical == true { update(-value.translation.height) }
            }.onEnded { value in
                if vertical == true {
                    update(-value.translation.height)
                    end(-value.velocity.height)
                }
                vertical = nil
            }
        ).onChange(of: touching) { _, active in
            if !active {
                cancel()
                vertical = nil
            }
        }.onDisappear { cancel() }.accessibilityLabel("Resize song browser").accessibilityAdjustableAction {
            direction in adjust(direction == .increment ? 44 : -44)
        }
    }
}
