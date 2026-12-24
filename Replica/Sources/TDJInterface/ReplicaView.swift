import SwiftUI
import TDJCore
import UniformTypeIdentifiers

#if os(macOS)
    import AppKit
#else
    import MediaPlayer
    import UIKit
#endif

private let deckBlue = PerformancePalette.cyan
private let surface = PerformancePalette.panel

@MainActor @Observable final class WorkspaceLibrary {
    enum DragOwner { case handle, header }

    @ObservationIgnored private var storedPanel = LibraryPanelState()
    var panel: LibraryPanelState {
        get {
            access(keyPath: \.panel)
            return storedPanel
        }
        set {
            withMutation(keyPath: \.panel) {
                let previous = storedPanel
                storedPanel = newValue
                let closed = newValue.isAtClosedStop
                if closed != previous.isAtClosedStop { isAtClosedStop = closed }
                let dragging = newValue.isDragging
                if !dragging { dragOwner = nil }
                let startedDrag = dragging && !previous.isDragging
                let settledHeightChanged = !dragging && newValue.extent != previous.extent
                if startedDrag || settledHeightChanged {
                    layoutRevision = UUID()
                }
            }
        }
    }
    @ObservationIgnored private var dragOwner: DragOwner?
    @ObservationIgnored private(set) var layoutRevision = UUID()
    @ObservationIgnored var retainsClippedSelection = false
    private(set) var isAtClosedStop = true

    func beginDrag(from owner: DragOwner) -> Bool {
        guard !panel.isDragging else { return false }
        dragOwner = owner
        panel.beginDrag()
        return true
    }

    func updateDrag(translation: Double, from owner: DragOwner) {
        guard dragOwner == owner else { return }
        var next = storedPanel
        next.updateDrag(translation: translation)
        if next.extent == storedPanel.extent {
            // Keep the translation for release without updating the geometry.
            storedPanel = next
        } else {
            panel = next
        }
    }

    func endDrag(velocity: Double, from owner: DragOwner) -> Bool? {
        guard dragOwner == owner else { return nil }
        return panel.endDrag(velocity: velocity)
    }

    func cancelDrag(from owner: DragOwner) -> Bool {
        guard dragOwner == owner else { return false }
        panel.cancelDrag()
        return true
    }

    func finishHeaderPull(close: Bool) -> Bool {
        guard close else { return cancelDrag(from: .header) }
        guard dragOwner == .header else { return false }
        panel.setPresented(false)
        return true
    }
}

// Keep the browser actions stable as the surrounding workspace moves.
@MainActor private struct WorkspaceBrowser: View {
    let model: ReplicaModel
    let library: WorkspaceLibrary
    let isPhone: Bool
    let keepsBrowserLayout: Bool
    @Binding var importPresented: Bool
    @Binding var traktorImportPresented: Bool

    var body: some View {
        BrowserView(
            model: model, importAudio: { importPresented = true },
            linkCollection: { traktorImportPresented = true },
            retainedLibrary: keepsBrowserLayout ? library : nil,
            beginHeaderPull: isPhone ? nil : { library.beginDrag(from: .header) },
            updateHeaderPull: { library.updateDrag(translation: -$0, from: .header) },
            finishHeaderPull: { close in
                if library.finishHeaderPull(close: close), close {
                    model.browserVisible = false
                }
            }
        ).environment(\.browserArtworkModel, model)
    }
}

// Opening the library can start a catalogue read without rebuilding the performance surface.
@MainActor private struct LibraryRefresh: ViewModifier {
    let model: ReplicaModel

    func body(content: Content) -> some View {
        content.task(id: model.browserVisible) {
            if model.browserVisible, model.musicLibraryCatalog == nil, !model.musicLibraryRefreshing {
                await model.openNativeMusicLibrary()
            }
        }
    }
}

@MainActor public struct ReplicaView: View {
    @State private var model: ReplicaModel
    @State private var importPresented = false
    @State private var traktorImportPresented = false
    @State private var tempoWheelVisible = false
    @State private var audioSettingsPresented = false
    @State private var deckAPanels = DeckPanelPresentation()
    @State private var deckBPanels = DeckPanelPresentation()
    @State private var deckCPanels = DeckPanelPresentation()
    @State private var deckDPanels = DeckPanelPresentation()
    @State private var upperDeck = DeckID.a
    @State private var lowerDeck = DeckID.b
    @State private var waveformContacts: Set<DeckID> = []
    @AppStorage(FourDeckTrial.preferenceKey) private var fourDeckTrial = false
    @AppStorage(LiveStemTrial.preferenceKey) private var liveStemTrial = false
    @State private var library = WorkspaceLibrary()
    @State private var browserPresentationID = UUID()
    @State private var deckSplit = DeckSplitState()
    #if os(iOS)
    @Environment(\.isSceneCaptured) private var isSceneCaptured
    @AppStorage(SharedAnalysisOptIn.preferenceKey) private var didAnswerSharedAnalysisOptIn = false
    @State private var showsSharedAnalysisOptIn = false
    #endif
    @State private var touchInterruption = UUID()
    @State private var sectionEdit: (deck: DeckID, identity: SectionEditIdentity)?
    @AppStorage(DeckToolSettings.largePanelHandles) private var largePanelHandles = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    private var handleExtent: Double { max(22, PanelHandleMetrics(expanded: largePanelHandles || voiceOver).extent) }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let snapshotEffectsDeck: DeckID?
    private let snapshotMixerDecks: Set<DeckID>
    private let snapshotFilterDecks: Set<DeckID>
    @Environment(\.scenePhase) private var scenePhase
    public init(
        model: ReplicaModel, snapshotEffectsDeck: DeckID? = nil, snapshotMixerDecks: Set<DeckID> = [],
        snapshotFilterDecks: Set<DeckID> = []
    ) {
        _model = State(initialValue: model)
        self.snapshotEffectsDeck = snapshotEffectsDeck
        self.snapshotMixerDecks = snapshotMixerDecks
        self.snapshotFilterDecks = snapshotFilterDecks
    }

    #if os(macOS)
        init(model: ReplicaModel, workspaceLibrary: WorkspaceLibrary) {
            self.init(model: model)
            _library = State(initialValue: workspaceLibrary)
        }
    #endif

    public var body: some View {
        GeometryReader { window in
            let width = window.size.width + window.safeAreaInsets.leading + window.safeAreaInsets.trailing
            let height = window.size.height + window.safeAreaInsets.top + window.safeAreaInsets.bottom
            let presentation = BrowserPresentation.select(isPhone: isPhone, windowWidth: width, windowHeight: height)
            let phonePortrait = isPhone && width < height
            let innerPhone = presentation == .innerPhone
            let usesFullWidth = if #available(iOS 27.1, macOS 27.1, *) {
                isPhone && presentation != .standard
            } else {
                phonePortrait
            }
            let horizontalEdges: Edge.Set = usesFullWidth ? .horizontal : []
            let frontInsets = EdgeInsets(
                top: 0,
                leading: presentation == .frontPhone && phonePortrait ? window.safeAreaInsets.leading : 0,
                bottom: presentation == .frontPhone ? window.safeAreaInsets.bottom : 0,
                trailing: presentation == .frontPhone && phonePortrait ? window.safeAreaInsets.trailing : 0)
            workspaceRoot(
                presentation: presentation, innerPortrait: phonePortrait && innerPhone,
                innerBottomInset: innerPhone ? window.safeAreaInsets.bottom : nil, frontInsets: frontInsets,
                fourDecks: fourDeckTrial
            ).clippedToDisplay(isPhone)
                .ignoresSafeArea(.container, edges: horizontalEdges.union(isPhone ? .bottom : []))
        }.lineLimit(1).minimumScaleFactor(0.8)
            .environment(\.touchSurfaceInterruption, touchInterruption).background(
                PerformancePalette.frame.ignoresSafeArea()
            ).onChange(of: liveStemTrial, initial: true) { _, enabled in
                model.liveStems.setEnabled(enabled && LiveStemTrial.isAvailable, playback: model.playback)
            }
            #if os(iOS)
                .environment(\.performanceDisplayFrames, model.performanceDisplayFrames)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    model.performanceDisplayFrames?.setActive(phase == .active)
                }
                .onChange(
                    of: UIDevice.current.userInterfaceIdiom == .pad && scenePhase == .active && !reduceMotion,
                    initial: true
                ) { _, enabled in
                    model.setGridInspectionFrames(enabled ? model.performanceDisplayFrames : nil)
                }
                .onChange(of: isSceneCaptured, initial: true) { _, captured in
                    model.performanceDisplayFrames?.setCaptured(captured)
                }
                .onDisappear {
                    model.performanceDisplayFrames?.setActive(false)
                    model.setGridInspectionFrames(nil)
                }
                .task {
                    if !didAnswerSharedAnalysisOptIn { showsSharedAnalysisOptIn = true }
                }
                .sheet(isPresented: $showsSharedAnalysisOptIn) { SharedAnalysisOptIn(model: model) }
                .statusBarHidden(true).persistentSystemOverlays(.hidden)
            #endif
    }

    private func workspaceRoot(
        presentation: BrowserPresentation, innerPortrait: Bool, innerBottomInset: Double?, frontInsets: EdgeInsets,
        fourDecks: Bool
    ) -> some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                if model.helpVisible { GestureHelp { model.helpVisible = false }.frame(width: 280) }
                performanceSurface(
                    presentation: presentation, innerPortrait: innerPortrait, innerBottomInset: innerBottomInset,
                    frontInsets: frontInsets, fourDecks: fourDecks
                ).frame(maxWidth: .infinity, maxHeight: .infinity)
            }.frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading).onChange(
                of: geometry.size
            ) { _, _ in touchInterruption = UUID() }
            .allowsHitTesting(sectionEdit == nil).accessibilityHidden(sectionEdit != nil)
            .overlay {
                if let sectionEdit {
                    ArrangementEditor(
                        model: model, deck: sectionEdit.deck, identity: sectionEdit.identity,
                        isPresented: true, usesColumns: true, close: { self.sectionEdit = nil }
                    ).id(sectionEdit.identity.id).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(PerformancePalette.panel).padding(6)
                        .background(PerformancePalette.frame)
                }
            }.onChange(of: sectionEdit?.identity.id) { _, _ in touchInterruption = UUID() }
        }
    }
    private var isPhone: Bool {
        #if os(iOS)
            UIDevice.current.userInterfaceIdiom == .phone
        #else
            false
        #endif
    }

    #if os(iOS)
        private var usesTabletPanelPolicy: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    #else
        // The offscreen replay can exercise the tablet policy with a playing deck.
        var usesTabletPanelPolicy = false
    #endif

    private var skipLivePanelAnimation: Bool {
        usesTabletPanelPolicy && model.controlDisplay.hasActiveDeck
    }

    private func updateWaveformContact(_ deck: DeckID, active: Bool) {
        if active { waveformContacts.insert(deck) } else { waveformContacts.remove(deck) }
    }

    private func deckSelector(upper isUpper: Bool) -> some View {
        let shown = isUpper ? upperDeck : lowerDeck
        let decks: [DeckID] = isUpper ? [.a, .c] : [.b, .d]
        return HStack(spacing: 0) {
            ForEach(decks, id: \.self) { deck in
                let playing = model.controlDisplay[deck].phase.active
                Button {
                    guard !waveformContacts.contains(shown), !model.previewing.contains(shown),
                        model.playbackSnapshot?[shown].touchActive != true
                    else { return }
                    if isUpper { upperDeck = deck } else { lowerDeck = deck }
                    if deck != shown { TactileFeedback.playSelection() }
                } label: {
                    VStack(spacing: 1) {
                        Text(deck.rawValue.uppercased()).font(.system(size: 14, weight: .bold))
                        Circle().fill(playing ? PerformancePalette.syncGreen : Color.clear).frame(width: 4, height: 4)
                    }.frame(width: 44, height: 44).foregroundStyle(
                        shown == deck ? PerformancePalette.cyan : PerformancePalette.secondaryText
                    ).background(shown == deck ? PerformancePalette.sunken : Color.clear).contentShape(Rectangle())
                }.accessibilityLabel("Show deck \(deck.rawValue.uppercased())")
                    .accessibilityValue(playing ? "Playing" : "")
                    .accessibilityAddTraits(shown == deck ? .isSelected : [])
            }
        }
    }

    private func wideDeck(_ deck: DeckID, panels: DeckPanelPresentation, height: Double) -> some View {
        VStack(spacing: 0) {
            DeckView(
                model: model, deck: deck, panels: panels,
                snapshotEffects: snapshotEffectsDeck == deck,
                snapshotMixer: snapshotMixerDecks.contains(deck),
                snapshotFilter: snapshotFilterDecks.contains(deck),
                openFullHeightSections: openSectionEditor($sectionEdit)
            )
            HStack(spacing: 0) {
                DeckPlaybackButton(model: model, deck: deck).frame(width: 48, height: 44)
                Button {
                    model.toggleLoopFromButton(deck: deck)
                } label: {
                    Image(systemName: "repeat").frame(width: 48, height: 44).contentShape(Rectangle())
                }
                .foregroundStyle(
                    model.controlDisplay[deck].loopEnabled
                        ? PerformancePalette.syncGreen : PerformancePalette.text
                )
                .disabled(model.track(deck) == nil)
                .accessibilityLabel("Loop on deck \(deck.rawValue.uppercased())")
                Spacer(minLength: 0)
            }.tactilePadButtons().background(PerformancePalette.stage)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
    }

    private func performanceSurface(
        presentation: BrowserPresentation, innerPortrait: Bool, innerBottomInset: Double?, frontInsets: EdgeInsets,
        fourDecks: Bool
    ) -> some View {
        let upper = fourDecks ? upperDeck : .a
        let lower = fourDecks ? lowerDeck : .b
        let recallDecks = model.workspaceReady && scenePhase != .background
            ? (fourDecks ? DeckID.allCases : DeckID.primary) : []
        return VStack(spacing: 0) {
            PerformanceToolbar(
                model: model, tempoWheelVisible: $tempoWheelVisible, audioSettingsPresented: $audioSettingsPresented,
                importPresented: $importPresented, traktorImportPresented: $traktorImportPresented,
                isFrontScreen: presentation == .frontPhone, frontInsets: frontInsets,
                togglesLibrary: innerBottomInset != nil)
            GeometryReader { space in
                if presentation == .frontPhone {
                    FrontPerformanceView(
                        model: model, importAudio: { importPresented = true },
                        linkCollection: { traktorImportPresented = true }, outputPresented: $audioSettingsPresented,
                        bottomInset: frontInsets.bottom, fourDecks: fourDecks)
                } else {
                    let deckInset = isPhone ? 0.0 : 6.0
                    let innerPhone = innerBottomInset != nil
                    let workspaceHandle = innerPhone ? 0 : handleExtent
                    let workspaceSize = space.size
                    let workspace = PerformanceWorkspaceGeometry(
                        width: space.size.width, height: workspaceSize.height, libraryExtent: library.panel.extent,
                        handleExtent: workspaceHandle)
                    let layoutHeight = workspace.deckLayoutHeight(
                        keepHiddenLayout: skipLivePanelAnimation && !fourDecks && !library.panel.isDragging)
                    let hiddenDecks = layoutHeight > workspace.deckArea.height
                    let keepsBrowserLayout = usesTabletPanelPolicy && !fourDecks
                    let retainBrowser = keepsBrowserLayout && library.panel.isAtClosedStop
                    let browserHeight = retainBrowser ? library.panel.tabletContentHeight : workspace.libraryArea.height
                    let browserDisabled = !library.panel.acceptsContentInput && !library.panel.isDragging
                        && !retainBrowser && !(skipLivePanelAnimation && library.panel.extent == 0)
                    let split = deckSplit.geometry(
                        width: workspace.deckArea.width - 2 * deckInset, height: layoutHeight,
                        handleExtent: handleExtent)
                    let pairedPreviewHeight = innerBottomInset.map { _ in
                        AdaptiveDeckGeometry.pairedPreviewHeight(upper: split.a.height, lower: split.b.height)
                    }
                    let safeBottom = workspaceSize.height - (innerBottomInset ?? 0)
                    let previewControlInset = max(0, workspace.deckArea.maxY - safeBottom)
                    let showsFour =
                        fourDecks
                        && WideDeckLayout.fits(
                            width: workspace.deckArea.width - 2 * deckInset, height: workspace.deckArea.height)
                    ZStack(alignment: .topTrailing) {
                        VStack(alignment: .leading, spacing: 0) {
                            Group {
                                if showsFour {
                                    let rowHeight = (workspace.deckArea.height - WideDeckLayout.gap) / 2
                                    VStack(spacing: WideDeckLayout.gap) {
                                        HStack(spacing: WideDeckLayout.gap) {
                                            wideDeck(.a, panels: deckAPanels, height: rowHeight)
                                            wideDeck(.b, panels: deckBPanels, height: rowHeight)
                                        }
                                        HStack(spacing: WideDeckLayout.gap) {
                                            wideDeck(.c, panels: deckCPanels, height: rowHeight)
                                            wideDeck(.d, panels: deckDPanels, height: rowHeight)
                                        }
                                    }
                                } else {
                                    VStack(spacing: 0) {
                                        WorkspaceDeck(
                                            model: model, deck: upper, panels: upper == .a ? deckAPanels : deckCPanels,
                                            snapshotEffects: snapshotEffectsDeck == .a,
                                            snapshotMixer: snapshotMixerDecks.contains(.a),
                                            snapshotFilter: snapshotFilterDecks.contains(.a),
                                            upper: true, innerPortrait: innerPortrait,
                                            deckSelector: fourDecks ? AnyView(deckSelector(upper: true)) : nil,
                                            sharedPreviewStripHeight: pairedPreviewHeight,
                                            workspaceSize: workspaceSize, workspaceHandle: workspaceHandle,
                                            handleExtent: handleExtent, height: split.a.height,
                                            library: library, deckSplit: $deckSplit, sectionEdit: $sectionEdit
                                        ).id(upper).frame(height: split.a.height).contentShape(Rectangle()).clipped()
                                        DeckSplitHandle(
                                            interruption: touchInterruption,
                                            aShare: split.a.height / max(1, split.a.height + split.b.height),
                                            begin: {
                                                deckSplit.beginDrag(
                                                    height: workspace.deckArea.height, handleExtent: handleExtent)
                                            }, update: { deckSplit.updateDrag(translation: $0) },
                                            end: {
                                                deckSplit.endDrag(
                                                    height: workspace.deckArea.height, handleExtent: handleExtent)
                                            }, cancel: { deckSplit.cancelDrag() }, balance: { deckSplit.balance() },
                                            adjust: {
                                                deckSplit.adjust(
                                                    by: $0, height: workspace.deckArea.height,
                                                    handleExtent: handleExtent)
                                            }
                                        ).frame(height: split.handle.height).clipped()
                                        WorkspaceDeck(
                                            model: model, deck: lower, panels: lower == .b ? deckBPanels : deckDPanels,
                                            snapshotEffects: snapshotEffectsDeck == .b,
                                            snapshotMixer: snapshotMixerDecks.contains(.b),
                                            snapshotFilter: snapshotFilterDecks.contains(.b),
                                            upper: false, innerPortrait: innerPortrait,
                                            deckSelector: fourDecks ? AnyView(deckSelector(upper: false)) : nil,
                                            sharedPreviewStripHeight: pairedPreviewHeight,
                                            previewControlInset: previewControlInset,
                                            bottomPadding: innerPhone ? 0 : AdaptiveDeckGeometry.inset,
                                            workspaceSize: workspaceSize, workspaceHandle: workspaceHandle,
                                            handleExtent: handleExtent, height: split.b.height,
                                            library: library, deckSplit: $deckSplit, sectionEdit: $sectionEdit
                                        ).id(lower).frame(height: split.b.height).contentShape(Rectangle()).clipped()
                                    }
                                }
                            // Move both decks together when the library slides out of view.
                            }.geometryGroup().padding(.horizontal, deckInset)
                                .frame(width: workspace.deckArea.width, height: layoutHeight)
                                .clipped().allowsHitTesting(!hiddenDecks).accessibilityHidden(hiddenDecks)
                            if !innerPhone {
                                TouchPanelHandle(
                                    presented: library.panel.extent > 0, maximumExtent: library.panel.maximumExtent,
                                    presentationID: browserPresentationID,
                                    atStop: library.panel.isAtStop,
                                    toggle: {
                                        guard !library.panel.isDragging else { return }
                                        TactileFeedback.selection(whenChanging: library.panel.extent) {
                                            library.panel.setPresented(library.panel.extent == 0)
                                            model.browserVisible = library.panel.extent > 0
                                        }
                                    }, begin: {
                                        guard library.beginDrag(from: .handle) else { return false }
                                        model.libraryTrackSelection.restoreDisplay()
                                        return true
                                    },
                                    update: { library.updateDrag(translation: $0, from: .handle) },
                                    end: { velocity in
                                        guard let reachedStop = library.endDrag(velocity: velocity, from: .handle)
                                        else { return }
                                        model.browserVisible = library.panel.extent > 0
                                        if reachedStop { TactileFeedback.playPanelStop() }
                                    },
                                    cancel: {
                                        guard library.cancelDrag(from: .handle) else { return }
                                        model.browserVisible = library.panel.extent > 0
                                    },
                                    adjust: { delta in
                                        guard !library.panel.isDragging else { return }
                                        library.panel.adjust(by: delta)
                                        model.browserVisible = library.panel.extent > 0
                                    }
                                ).frame(maxWidth: .infinity)
                                    .background(largePanelHandles ? PerformancePalette.frame : Color.clear)
                                    .frame(height: workspaceHandle, alignment: .bottom)
                            }
                            WorkspaceBrowser(
                                model: model, library: library, isPhone: isPhone,
                                keepsBrowserLayout: keepsBrowserLayout,
                                importPresented: $importPresented, traktorImportPresented: $traktorImportPresented
                            ).geometryGroup().environment(\.loadDeckTargets, .init(upper: upper, lower: lower))
                            .frame(height: isPhone ? library.panel.contentHeight : library.panel.tabletContentHeight, alignment: .top)
                            .frame(
                                width: workspace.libraryArea.width, height: browserHeight,
                                alignment: .top
                            ).clipped().allowsHitTesting(library.panel.acceptsContentInput || library.panel.isDragging)
                            .disabled(browserDisabled).accessibilityHidden(!library.panel.acceptsContentInput)
                        }.offset(y: hiddenDecks ? -layoutHeight : 0)
                            .frame(width: space.size.width, height: workspaceSize.height, alignment: .topLeading)
                            .clipped().animation(
                                reduceMotion || library.panel.isDragging || deckSplit.isDragging || skipLivePanelAnimation
                                    ? nil : .smooth(
                                        duration: TactileFeedback.isEnabled && library.panel.isAtStop ? 0.18 : 0.25),
                                value: library.panel.extent
                            ).onAppear {
                                model.activeLibraryWorkspace = library
                                library.retainsClippedSelection = keepsBrowserLayout
                                library.panel.updateViewport(
                                    width: space.size.width, height: workspaceSize.height, presented: model.browserVisible,
                                    handleExtent: workspaceHandle)
                                deckSplit.updateViewport(
                                    width: space.size.width, height: workspaceSize.height, innerPortrait: innerPortrait)
                            }.onDisappear {
                                if model.activeLibraryWorkspace === library { model.activeLibraryWorkspace = nil }
                            }.onChange(of: keepsBrowserLayout) { _, retainsSelection in
                                library.retainsClippedSelection = retainsSelection
                                if !retainsSelection { model.libraryTrackSelection.restoreDisplay() }
                            }.onChange(of: workspaceSize) { _, size in
                                library.panel.updateViewport(
                                    width: size.width, height: size.height, presented: model.browserVisible,
                                    handleExtent: workspaceHandle)
                                deckSplit.updateViewport(
                                    width: size.width, height: size.height, innerPortrait: innerPortrait)
                                model.browserVisible = library.panel.extent > 0
                            }.onChange(of: innerPortrait) { _, value in
                                deckSplit.updateViewport(
                                    width: space.size.width, height: workspaceSize.height, innerPortrait: value)
                            }.onChange(of: workspaceHandle) { _, value in
                                library.panel.updateViewport(
                                    width: space.size.width, height: workspaceSize.height, presented: model.browserVisible,
                                    handleExtent: value)
                            }.onReceive(model.browserPresentationRequests) { request in
                                browserPresentationID = request
                                library.panel.present(fullyExpanded: model.browserPresentationExpands)
                                model.browserVisible = library.panel.extent > 0
                            }.onChange(of: model.browserVisible) { _, visible in
                                if visible || library.panel.extent > 0 || library.panel.isDragging {
                                    library.panel.setPresented(visible)
                                }
                            }
                            .onChange(of: scenePhase) { _, phase in
                                if phase != .active {
                                    library.panel.cancelDrag()
                                    deckSplit.cancelDrag()
                                    model.browserVisible = library.panel.extent > 0
                                }
                            }
                        if showsFour {
                            CrossfaderView(model: model, width: 80, showsDeckLabels: false, verticalPadding: 0)
                                .frame(height: 88)
                                .frame(width: PerformanceDockGeometry.dockWidth, height: workspace.deckArea.height)
                                .background(PerformancePalette.frame)
                        } else {
                            PerformanceDock(
                                model: model, panelsA: upper == .a ? deckAPanels : deckCPanels,
                                panelsB: lower == .b ? deckBPanels : deckDPanels, deckA: upper, deckB: lower,
                                geometry: PerformanceDockGeometry(
                                    width: space.size.width, height: layoutHeight,
                                    deckBoundary: split.handle.midY, edgeAligned: innerPhone))
                                .offset(y: hiddenDecks ? -layoutHeight : 0).clipped()
                                .allowsHitTesting(!hiddenDecks).accessibilityHidden(hiddenDecks)
                        }
                    }.frame(width: space.size.width, height: workspaceSize.height, alignment: .topLeading).environment(
                        \.performancePanelPortrait, space.size.width < workspaceSize.height
                    ).environment(\.waveformContactChanged, fourDecks ? updateWaveformContact : nil)
                }
            }

        }.background(PerformancePalette.frame).foregroundStyle(PerformancePalette.text).buttonStyle(.plain)
            #if os(iOS)
            .onReceive(NotificationCenter.default.publisher(for: .MPMediaLibraryDidChange)) { _ in
                model.musicLibraryDidChange()
            }
            .onAppear {
                guard model.musicLibraryProvider is LocalMusicLibrary else { return }
                MPMediaLibrary.default().beginGeneratingLibraryChangeNotifications()
            }
            .onDisappear {
                guard model.musicLibraryProvider is LocalMusicLibrary else { return }
                MPMediaLibrary.default().endGeneratingLibraryChangeNotifications()
            }
            #endif
            .preferredColorScheme(.dark).task {
                ReplicaLifecycle.register(model)
                guard scenePhase != .background else { return }
                model.startPlaybackMonitor()
                async let music: Void = model.openNativeMusicLibrary()
                guard await model.prepareWorkspaceForUse(), scenePhase != .background else { return }
                model.startPlaybackMonitor()
                await music
                // Launch argument for the clean-room comparison: -reference-benchmark <count>.
                let arguments = ProcessInfo.processInfo.arguments
                if let index = arguments.firstIndex(of: "-reference-benchmark"), index + 1 < arguments.count,
                    let count = Int(arguments[index + 1])
                {
                    _ = await model.runReferenceBenchmark(count: count)
                }
            }.task(id: scenePhase) {
                guard scenePhase == .active, await model.prepareWorkspaceForUse(), !Task.isCancelled else { return }
                await model.refreshTraktorPreparation(force: true)
            }.modifier(LibraryRefresh(model: model)).onChange(of: recallDecks, initial: true) { _, decks in
                model.startDeckRecall(visibleDecks: decks)
            }.onDisappear {
                model.pauseDeckRecall()
                model.stopPlaybackMonitor()
                ReplicaLifecycle.suspend(model)
            }.onChange(of: scenePhase) { _, phase in
                if phase != .active { touchInterruption = UUID() }
                #if os(iOS)
                    if phase == .background { ReplicaLifecycle.background(model) }
                #endif
                if phase == .active {
                    ReplicaLifecycle.foreground(model)
                    model.startPlaybackMonitor()
                    Task {
                        async let music: Void = model.openNativeMusicLibrary()
                        guard await model.prepareWorkspaceForUse(), scenePhase == .active else { return }
                        model.startPlaybackMonitor()
                        await music
                    }
                }
            }.fileImporter(
                isPresented: $traktorImportPresented, allowedContentTypes: [.data], allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls): if let url = urls.first { Task { await model.importTraktorPreparation(url) } }
                case .failure(let error): model.status = error.localizedDescription
                }
            }.fileImporter(
                isPresented: $importPresented, allowedContentTypes: [.audio, .mpeg4Movie], allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls): Task { await model.importFiles(urls) }
                case .failure(let error): model.status = error.localizedDescription
                }
            }
    }
}

/// Preserve the selector's six-row menu below the waveform while clipping sideways motion.
private struct DeckPanelHorizontalBounds: Shape {
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: 0, dy: -168)) }
}

/// Build drawers before performance, then move their retained layers. Closing still cancels contacts.
@MainActor private struct SlidingDeckPanel<Content: View>: View {
    let isPresented: Bool
    let edge: Edge
    let panelWidth: CGFloat
    let panelHeight: CGFloat
    let acceptsNewContacts: Bool
    let inputGate: TouchSurfaceInputGate
    @ViewBuilder var content: (CGFloat) -> Content
    @State private var retainedHeight = CGFloat(AdaptiveDeckGeometry.minimumDrawerInteractionHeight)
    var body: some View {
        let presentedHeight = isPresented || panelWidth > 0 ? panelHeight : nil
        let height = presentedHeight ?? retainedHeight
        Color.clear.frame(width: panelWidth).overlay(alignment: edge == .leading ? .leading : .trailing) {
            content(height).environment(\.deckPanelPresented, isPresented).environment(
                \.touchSurfaceAcceptsNewContacts, acceptsNewContacts
            ).geometryGroup().frame(width: max(200, panelWidth), height: height)
        }.clipShape(DeckPanelHorizontalBounds()).contentShape(Rectangle()).allowsHitTesting(isPresented).disabled(
            !isPresented
        ).accessibilityHidden(!acceptsNewContacts).onChange(of: presentedHeight, initial: true) { _, height in
            if let height { retainedHeight = height }
        }.onAppear { inputGate.setEnabled(isPresented) }.onChange(
            of: isPresented
        ) { _, presented in inputGate.setEnabled(presented) }.onDisappear { inputGate.setEnabled(false) }
    }
}

@MainActor private struct WorkspaceDeck: View {
    let model: ReplicaModel
    let deck: DeckID
    let panels: DeckPanelPresentation
    let snapshotEffects: Bool
    let snapshotMixer: Bool
    let snapshotFilter: Bool
    let upper: Bool
    let innerPortrait: Bool
    let deckSelector: AnyView?
    let sharedPreviewStripHeight: Double?
    var previewControlInset: Double = 0
    var bottomPadding = AdaptiveDeckGeometry.inset
    let workspaceSize: CGSize
    let workspaceHandle: Double
    let handleExtent: Double
    let height: Double
    let library: WorkspaceLibrary
    @Binding var deckSplit: DeckSplitState
    @Binding var sectionEdit: (deck: DeckID, identity: SectionEditIdentity)?

    var body: some View {
        DeckView(
            model: model, deck: deck, panels: panels, snapshotEffects: snapshotEffects,
            snapshotMixer: snapshotMixer, snapshotFilter: snapshotFilter,
            isFocused: innerPortrait && deckSplit.focusedUpper == upper,
            focus: innerPortrait ? { deckSplit.focus(upper: upper) } : nil,
            openFullHeightSections: openSectionEditor($sectionEdit), deckSelector: deckSelector,
            sharedPreviewStripHeight: sharedPreviewStripHeight, previewControlInset: previewControlInset,
            bottomPadding: bottomPadding, requestPerformanceSpace: requestPerformanceSpace)
    }

    private func requestPerformanceSpace(_ minimum: Double) {
        func availableHeight() -> Double {
            PerformanceWorkspaceGeometry(
                width: workspaceSize.width, height: workspaceSize.height, libraryExtent: library.panel.extent,
                handleExtent: workspaceHandle).deckArea.height
        }
        if model.browserVisible {
            library.panel.makeRoom(
                by: max(minimum - height,
                        minimum + DeckSplitGeometry.minimumDeckHeight + handleExtent - availableHeight()))
        }
        deckSplit.ensureHeight(upper: upper, minimum: minimum, height: availableHeight(), handleExtent: handleExtent)
    }
}

@MainActor private func openSectionEditor(
    _ selection: Binding<(deck: DeckID, identity: SectionEditIdentity)?>
) -> ((DeckID, SectionEditIdentity) -> Void)? {
    #if os(iOS)
        if UIDevice.current.userInterfaceIdiom == .pad {
            return { deck, identity in selection.wrappedValue = (deck, identity) }
        }
    #endif
    return nil
}

@MainActor struct DeckView: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    @Bindable var panels: DeckPanelPresentation
    var snapshotEffects = false
    var snapshotMixer = false
    var snapshotFilter = false
    var showsSideHandles = true
    var isFocused = false
    var focus: (() -> Void)?
    var openFullHeightSections: ((DeckID, SectionEditIdentity) -> Void)?
    var deckSelector: AnyView? = nil
    var sharedPreviewStripHeight: Double? = nil
    var previewControlInset: Double = 0
    var bottomPadding = AdaptiveDeckGeometry.inset
    var requestPerformanceSpace: (Double) -> Void = { _ in }
    @Environment(\.performancePanelPortrait) private var portrait
    @State private var sectionPanel = SectionEditorPanelState()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(DeckToolSettings.largePanelHandles) private var largePanelHandles = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    private var handleExtent: Double { PanelHandleMetrics(expanded: largePanelHandles || voiceOver).extent }
    @State private var frozenSpan: (loadID: UUID, seconds: Double)?
    private var waveformZoom: Binding<Double> {
        let loadID = model.loadIdentity(deck)
        return Binding {
            if model.gridInspectionZoom[deck] == nil, let frozenSpan,
                frozenSpan.loadID == model.loadIdentity(deck), model.pendingNativeSelection[deck] == nil
            {
                return frozenSpan.seconds
            }
            return model.waveformZoomSeconds(deck: deck)
        } set: { seconds in
            guard let loadID, loadID == model.loadIdentity(deck), model.pendingNativeSelection[deck] == nil else {
                return
            }
            if model.gridInspectionZoom[deck] == nil, frozenSpan?.loadID == loadID {
                frozenSpan = (loadID, seconds)
            } else {
                model.setWaveformZoomSeconds(seconds, deck: deck, loadID: loadID)
            }
        }
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mixerPanel = MixerPanel.equalizer
    @State private var mixerPaneInput = MixerPaneInputSession()
    private var mixerVisible: Bool { panels.mixerVisible }
    private var effectsVisible: Bool { panels.effectsVisible }
    private var effectsInput: TouchSurfaceInputGate { panels.effectsInput }
    private var mixerInput: TouchSurfaceInputGate { panels.mixerInput }
    @AppStorage(BrowserSettings.superSlicerKey) private var superSlicer = true
    @AppStorage(DeckToolSettings.tempoFader) private var tempoFader = false
    @AppStorage(DeckToolSettings.cueButton) private var cueButton = false
    @AppStorage(DeckToolSettings.headphoneButton) private var headphoneButton = false
    @AppStorage(LiveStemTrial.preferenceKey) private var liveStemTrial = false
    private var selection: MusicLibraryItem? { model.pendingNativeSelection[deck] }
    private var track: Track? { selection == nil ? model.track(deck) : nil }
    private var editing: Bool { selection == nil && model.editing.contains(deck) }
    private var playback: DeckPlaybackSnapshot? { model.playbackSnapshot?[deck] }

    private func fitFrozenLoop(_ bounds: Range<Double>) {
        guard let loadID = model.loadIdentity(deck), let track else { return }
        let length = bounds.upperBound - bounds.lowerBound
        frozenSpan = (loadID, length / track.analysis.sampleRate)
        model.viewport[deck] = bounds.lowerBound + length / 2
    }

    var body: some View {
        GeometryReader { deckSpace in
            content(size: deckSpace.size)
        }.modifier(DeckArrangementPreparation(model: model, deck: deck))
        .zIndex(effectsVisible || snapshotEffects ? 1 : 0).onChange(of: track?.id, initial: true) { _, _ in
            panels.setTrackAvailable(track != nil)
            validateSectionPanel()
        }.onChange(of: model.frozen.contains(deck)) { _, enabled in
            if !editing && !enabled { frozenSpan = nil }
        }.onChange(of: model.frozen.contains(deck) ? model.controlDisplay[deck].loopBounds : nil) { _, bounds in
            if !editing, let bounds { fitFrozenLoop(bounds) }
        }.onChange(of: editing) { _, isEditing in
            if !isEditing && !model.frozen.contains(deck) { frozenSpan = nil }
        }
    }
    private var previewStripHeight: Double {
        if let sharedPreviewStripHeight { return sharedPreviewStripHeight }
        #if os(iOS)
            if UIDevice.current.userInterfaceIdiom == .pad { return 60 }
        #endif
        return 24
    }

    @ViewBuilder func content(size: CGSize) -> some View {
        let sideHandleExtent = showsSideHandles ? handleExtent : 0
        let zoom = waveformZoom
        let reserveHotcues = (track != nil || selection != nil) && model.hotcuePadsVisible.contains(deck)
        let inset = AdaptiveDeckGeometry.inset
        let layout = AdaptiveDeckGeometry(
            height: max(0, size.height - inset - bottomPadding),
            hotcues: reserveHotcues,
            compactControls: track != nil || selection != nil, editing: editing, previewStripHeight: previewStripHeight)
        let drawerAcceptsTouch = layout.waveformHeight >= AdaptiveDeckGeometry.minimumDrawerInteractionHeight
        let faderGap = 4.0
        let reserveFader = tempoFader && (track != nil || selection != nil)
        // Prepare the panel limits before the first load. An empty deck still fills the workspace.
        let panelWidth = max(0, size.width - (tempoFader ? DeckTempoFader.width + faderGap : 0))
        let sizes = panels.geometry(
            width: reserveFader ? panelWidth : size.width, height: layout.waveformHeight, inlineControls: true)
        let frozenControlsWidth = track != nil && model.frozen.contains(deck) && !editing && superSlicer ? 44.0 : 0
        let waveformAxis = CGRect(
            x: sizes.waveform.minX + frozenControlsWidth, y: 0,
            width: max(0, sizes.waveform.width - frozenControlsWidth), height: layout.waveformHeight)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button {
                    model.showSuggestions(fromCover: deck)
                } label: {
                    DeckArtwork(
                        source: model.deckArtworkSource(deck, track: track, selection: selection)
                    ).frame(width: min(44, layout.headerHeight), height: min(44, layout.headerHeight)).background(
                        PerformancePalette.sunken
                    ).clipped().overlay { TrackHeadphoneIndicator(model: model, trackID: track?.id) }.overlay(
                        alignment: .bottomLeading
                    ) {
                        Text(deck.rawValue.uppercased()).font(.system(size: 10, weight: .bold))
                            .foregroundStyle(isFocused ? PerformancePalette.cyan : PerformancePalette.text).padding(2)
                            .background(PerformancePalette.frame).allowsHitTesting(false)
                    }
                }.buttonStyle(.plain).accessibilityLabel("Browse from deck \(deck.rawValue.uppercased())").accessibilityHint("Uses this track for suggestions")
                DeckHeader(
                    model: model, deck: deck, dense: true, showsArtwork: false, isFocused: isFocused, focus: focus
                ).buttonStyle(.plain)
                if model.canReturnFromStripePreview(deck) {
                    Button {
                        model.returnToPlayhead(deck: deck)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.uturn.backward").font(.system(size: 16, weight: .semibold))
                            if size.width >= 480 {
                                Text("Return to Playhead").font(.system(size: 11, weight: .semibold)).lineLimit(1)
                            }
                        }.padding(.horizontal, 6)
                            .frame(minWidth: 44, minHeight: min(44, layout.headerHeight))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(PerformancePalette.cyan).protectsFrontDeckSwipe()
                        .accessibilityLabel("Return to Playhead on deck \(deck.rawValue.uppercased())")
                        .accessibilityHint("Follow playback without moving the track")
                        .accessibilityIdentifier("returnToPlayhead-\(deck.rawValue)")
                        .help("Return to Playhead")
                }
                deckSelector
            }.frame(height: layout.headerHeight, alignment: .top).background(
                DeckSectionHeader(model: model, deck: deck, visibleSeconds: zoom.wrappedValue, waveform: waveformAxis)
            ).clipped()
            HStack(spacing: faderGap) {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        SlidingDeckPanel(
                            isPresented: effectsVisible || snapshotEffects, edge: .leading,
                            panelWidth: sizes.effectsContent.width, panelHeight: layout.waveformHeight,
                            acceptsNewContacts: sizes.effectsContent.width >= 200 && drawerAcceptsTouch,
                            inputGate: effectsInput
                        ) { height in
                            EffectsView(model: model, deck: deck, panelHeight: height)
                                .environment(\.touchSurfaceInputGate, effectsInput)
                        }
                        if showsSideHandles { panelHandle(.effects, edge: .leading, title: "FX") }
                        DeckWaveform(
                            model: model, deck: deck, visibleSeconds: zoom, mixerVisible: mixerVisible
                        ).frame(width: sizes.waveform.width).environment(
                            \.touchSurfaceAcceptsNewContacts,
                            layout.waveformHeight >= 44 && sizes.waveform.width >= 44)
                        if showsSideHandles { panelHandle(.mixer, edge: .trailing, title: "EQ") }
                        SlidingDeckPanel(
                            isPresented: mixerVisible || snapshotMixer, edge: .trailing,
                            panelWidth: sizes.mixerContent.width, panelHeight: layout.waveformHeight,
                            acceptsNewContacts: sizes.mixerContent.width >= 200 && drawerAcceptsTouch,
                            inputGate: mixerInput
                        ) { _ in
                            DeckMixerView(
                                model: model, deck: deck, panel: snapshotFilter ? .constant(.filter) : $mixerPanel,
                                width: max(200, sizes.mixerContent.width), input: mixerPaneInput
                            ).environment(\.touchSurfaceInputGate, mixerInput)
                        }
                    }.frame(width: sizes.waveformWidth, height: layout.waveformHeight).clipShape(
                        DeckPanelHorizontalBounds()
                    ).zIndex(effectsVisible || snapshotEffects ? 1 : 0).overlay(alignment: .bottomLeading) {
                        if track != nil {
                            DeckActionPane(model: model, deck: deck, panels: panels, width: sizes.waveformWidth) {
                                openSections(height: size.height)
                            }
                        }
                    }.overlay(alignment: .topLeading) {
                        #if os(iOS)
                            if liveStemTrial, UIDevice.current.userInterfaceIdiom == .pad,
                                DeckID.primary.contains(deck),
                                track != nil, !editing, layout.waveformHeight >= 96
                            {
                                LiveStemPane(experiment: model.liveStems[deck], deck: deck, playback: model.playback)
                            }
                        #endif
                    }
                    if reserveHotcues && model.track(deck) != nil {
                        HotcuePadRow(model: model, deck: deck).frame(height: layout.hotcueHeight).clipped()
                            .allowsHitTesting(layout.hotcueHeight >= 44)
                            .modifier(HotcuePadVisibility(ready: track != nil))
                    } else if reserveHotcues {
                        Color.clear.frame(height: layout.hotcueHeight).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }.frame(width: sizes.mainWidth)
                if reserveFader {
                    if track != nil {
                        DeckTempoFader(model: model, deck: deck)
                    } else {
                        Color.clear.frame(width: DeckTempoFader.width).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            }.frame(height: layout.waveformHeight + layout.hotcueHeight)
            let controlInset = min(previewControlInset, max(0, layout.footerHeight - 24))
            Group {
                if editing {
                    DeckTimeReadout(model: model, deck: deck, editing: true).padding(.bottom, controlInset)
                } else {
                    DeckOverview(model: model, deck: deck, visibleSeconds: zoom, controlInset: controlInset).overlay {
                        DeckTimeReadout(model: model, deck: deck).padding(.bottom, controlInset)
                    }
                }
            }.font(.system(size: 13, weight: .medium).monospacedDigit()).frame(height: layout.footerHeight)
                .clipped()
        }.padding(EdgeInsets(top: inset, leading: inset, bottom: bottomPadding, trailing: inset))
            .background(PerformancePalette.stage).animation(
            reduceMotion || panels.isDragging ? nil : .smooth(duration: 0.22), value: sizes.extraWidth
        ).animation(
            reduceMotion || panels.isDragging ? nil : .smooth(duration: 0.22), value: sizes.effectsContent.width
        ).animation(
            reduceMotion || panels.isDragging ? nil : .smooth(duration: 0.22), value: sizes.mixerContent.width
        ).onAppear {
            panels.configure(width: panelWidth, portrait: portrait, handleExtent: sideHandleExtent)
            panels.setTrackAvailable(track != nil)
            resizeSectionPanel(height: size.height, portrait: portrait, handleExtent: handleExtent)
            if snapshotEffects && !effectsVisible { panels.toggleEffects() }
            if snapshotMixer && !mixerVisible { panels.toggleMixer() }
        }.onChange(of: panelWidth) { _, width in
            panels.configure(width: width, portrait: portrait, handleExtent: sideHandleExtent)
        }.onChange(of: portrait) { _, value in
            panels.configure(width: panelWidth, portrait: value, handleExtent: sideHandleExtent)
            resizeSectionPanel(height: size.height, portrait: value, handleExtent: handleExtent)
        }.onChange(of: handleExtent) { _, value in
            panels.configure(width: panelWidth, portrait: portrait, handleExtent: sideHandleExtent)
            resizeSectionPanel(height: size.height, portrait: portrait, handleExtent: value)
        }.onChange(of: size.height) { _, height in
            resizeSectionPanel(height: height, portrait: portrait, handleExtent: handleExtent)
        }.onChange(of: model.loadIdentity(deck)) { _, _ in
            validateSectionPanel()
        }.onReceive(model.deckPanelShortcuts) { request in
            guard request.deck == deck else { return }
            panels.applyShortcut(request.panel, mixerPane: mixerPaneInput, mixerSelection: mixerPanel) {
                mixerPanel = .equalizer
            }
        }.onChange(of: scenePhase) { _, phase in if phase != .active { sectionPanel.cancelDrag() } }.overlay(
            alignment: .bottom
        ) {
            if let session = sectionPanel.session {
                VStack(spacing: 0) {
                    TouchPanelHandle(
                        presented: sectionPanel.isPresented, maximumExtent: sectionPanel.maximumExtent,
                        presentationID: sectionPanel.presentationID, title: "SECTIONS",
                        accessibilityName: "Section editor",
                        toggle: { sectionPanel.setPresented(!sectionPanel.isPresented) },
                        begin: {
                            sectionPanel.beginDrag()
                            return true
                        }, update: { sectionPanel.updateDrag(translation: $0) },
                        end: { sectionPanel.endDrag(velocity: $0) }, cancel: { sectionPanel.cancelDrag() },
                        adjust: { sectionPanel.adjust(by: $0) })
                    ArrangementEditor(
                        model: model, deck: deck, identity: session, isPresented: sectionPanel.isPresented,
                        close: { sectionPanel.discard() }
                    ).id(session.id).frame(height: sectionPanel.extent).clipped().contentShape(Rectangle())
                        .allowsHitTesting(sectionPanel.isPresented).protectsFrontDeckSwipe().overlay {
                            if !sectionPanel.acceptsContentInput { Color.clear.contentShape(Rectangle()) }
                        }.accessibilityHidden(!sectionPanel.acceptsContentInput)
                }.frame(width: size.width, height: sectionPanel.extent + handleExtent).background(
                    PerformancePalette.panel
                ).clipped()
            }
        }.onChange(of: [effectsVisible, mixerVisible, panels.extraVisible]) { _, _ in
            if sectionPanel.isPresented { sectionPanel.setPresented(false) }
        }.onChange(of: panels.spaceRequestID) { _, _ in
            if panels.spaceRequestKind != .extra && !drawerAcceptsTouch {
                requestPerformanceSpace(236 + (editing ? 44 : previewStripHeight) + (reserveHotcues ? 56 : 0))
            }
        }
    }

    private func resizeSectionPanel(height: Double, portrait: Bool, handleExtent: Double) {
        guard sectionPanel.session != nil else { return }
        sectionPanel.configure(height: height, portrait: portrait, handleExtent: handleExtent)
    }

    private func validateSectionPanel() {
        guard sectionPanel.session != nil else { return }
        sectionPanel.validate(trackID: track?.id, loadID: model.loadIdentity(deck))
    }

    private func openSections(height: Double) {
        guard let track, model.arrangements[track] != nil else { return }
        let loadID = model.loadIdentity(deck)
        if let openFullHeightSections {
            panels.toggleControls()
            openFullHeightSections(deck, .init(trackID: track.id, loadID: loadID))
        } else {
            sectionPanel.open(trackID: track.id, loadID: loadID, height: height, portrait: portrait, handleExtent: handleExtent)
            requestPerformanceSpace(52 + handleExtent + 260)
        }
    }

    private func panelHandle(_ kind: PerformancePanel, edge: TouchPanelEdge, title: String) -> some View {
        TouchPanelHandle(
            presented: panels.isPresented(kind), maximumExtent: panels.maximum(kind),
            presentationID: track == nil ? nil : panels.presentationID(for: kind), edge: edge, title: title,
            accessibilityName: "Deck \(deck.rawValue.uppercased()) \(title)",
            canToggle: kind != .extra || panels.extraVisible || panels.maximum(.extra) >= 144,
            atStop: TactileFeedback.isEnabled && panels.isAtStop(kind),
            toggle: {
                TactileFeedback.selection(whenChanging: panels.isPresented(kind)) { panels.toggle(kind) }
            }, begin: {
                panels.begin(kind)
                return true
            },
            update: { panels.update(kind, translation: $0) },
            end: { if panels.end(kind, velocity: $0) { TactileFeedback.playPanelStop() } },
            cancel: { panels.cancel(kind) }, adjust: { panels.adjust(kind, by: $0) }
        ).opacity(track == nil ? 0 : 1).allowsHitTesting(track != nil).accessibilityHidden(track == nil)
            .protectsFrontDeckSwipe()
    }
}

@MainActor struct DeckTimeReadout: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    var editing = false
    var body: some View {
        let time = model.deckTimeValues(deck)
        let elapsedTime = time.elapsedText
        let remainingTime = time.remainingText
        Group {
            if editing {
                HStack(spacing: 6) {
                    Text(elapsedTime)
                    DeckFooter(model: model, deck: deck)
                    Text(remainingTime)
                }
            } else {
                HStack(spacing: 6) {
                    Text(elapsedTime).accessibilityLabel(
                        "Current time on deck \(deck.rawValue.uppercased()): \(elapsedTime)"
                    ).padding(.horizontal, 3).background(.black.opacity(0.72))
                    Spacer(minLength: 0)
                    ArrangementEndingCue(model: model, deck: deck)
                        .padding(.horizontal, 3).background(.black.opacity(0.72))
                    Spacer(minLength: 0)
                    Text(remainingTime).accessibilityLabel(
                        "Time left on deck \(deck.rawValue.uppercased()): \(remainingTime)"
                    ).padding(.horizontal, 3).background(.black.opacity(0.72))
                }.allowsHitTesting(false)
            }
        }
    }
}

@MainActor private struct DeckSlideoutHandle: View {
    let open: Bool
    let icon: String
    let label: String
    let opensUpward: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: open ? "xmark" : icon)
                .frame(width: DeckUtilityStripGeometry.handleWidth, height: 48)
                .foregroundStyle(open ? PerformancePalette.cyan : PerformancePalette.text)
                .bevelPanel(cornerRadius: 5, sunken: open)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("\(open ? "Close" : "Open") \(label)")
            .simultaneousGesture(
                DragGesture(minimumDistance: 12).onEnded { value in
                    let vertical = value.translation.height * (opensUpward ? -1 : 1)
                    let expand = vertical > 16 || value.translation.width > 24
                    let collapse = vertical < -16 || value.translation.width < -24
                    if (!open && expand) || (open && collapse) { toggle() }
                }
            ).layoutPriority(1)
    }
}

@MainActor private struct DeckActionPane: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    @Bindable var panels: DeckPanelPresentation
    let width: Double
    let openSections: () -> Void
    @AppStorage(DeckToolSettings.cueButton) private var cueButton = false
    @AppStorage(DeckToolSettings.headphoneButton) private var headphoneButton = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: DeckUtilityStripGeometry.handleGap) {
            DeckSlideoutHandle(
                open: panels.extraVisible, icon: "slider.horizontal.3",
                label: "utility strip for deck \(deck.rawValue.uppercased())", opensUpward: true,
                toggle: {
                    TactileFeedback.selection(whenChanging: panels.extraVisible) { panels.toggleControls() }
                }
            )
            ZStack(alignment: .leading) {
                if panels.extraVisible {
                    Group {
                        if DeckUtilityStripGeometry.fits(width: width, cue: cueButton, headphone: headphoneButton) {
                            controls
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) { controls }
                        }
                    }.transition(.move(edge: .leading).combined(with: .opacity))
                }
            }.clipped()
        }.background {
            if panels.extraVisible { RoundedRectangle(cornerRadius: 5).fill(PerformancePalette.sunken) }
        }.overlay {
            if panels.extraVisible {
                RoundedRectangle(cornerRadius: 5).strokeBorder(PerformancePalette.secondaryText.opacity(0.5))
                    .allowsHitTesting(false)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).environment(\.deckPanelPresented, panels.extraVisible)
            .protectsFrontDeckSwipe().animation(
                reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.9), value: panels.extraVisible)
    }

    private var controls: some View {
        HStack(spacing: DeckUtilityStripGeometry.spacing) {
            PerformanceControls(model: model, deck: deck, compact: true, openSections: openSections)
            if headphoneButton { HeadphoneCueButton(model: model, deck: deck) }
            if cueButton {
                Button("CUE") { model.pressCue(deck: deck) }.frame(width: DeckUtilityStripGeometry.optionalButtonWidth)
            }
        }.buttonStyle(PerformanceToolButtonStyle()).padding(.horizontal, DeckUtilityStripGeometry.inset)
            .fixedSize(horizontal: true, vertical: false)
    }
}

struct DeckRailButtonStyle: ButtonStyle {
    var grouped = false

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label.lineLimit(1).minimumScaleFactor(0.8).tactilePress(configuration.isPressed).frame(
            maxWidth: .infinity, maxHeight: .infinity)
        Group {
            if grouped {
                label.background(configuration.isPressed ? PerformancePalette.sunken : PerformancePalette.panel)
            } else {
                label.bevelPanel(cornerRadius: 3, sunken: configuration.isPressed)
            }
        }.contentShape(Rectangle())
    }
}

@MainActor private struct StripeControls: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let track: Track
    @Binding var visibleSeconds: Double
    var controlInset: Double = 0
    @AppStorage(BrowserSettings.superSlicerKey) private var superSlicerEnabled = true
    @State private var zoomStart: Double?
    @State private var session = StripeGestureSession()
    var body: some View {
        GeometryReader { geometry in
            Color.clear.overlay {
                ArrangementWaveformOverlay(
                    model: model, deck: deck, track: track, center: Double(track.analysis.frameCount) / 2,
                    span: Double(track.analysis.frameCount), overview: true)
            }.overlay {
                if model.hotcuePadsVisible.contains(deck) {
                    OverviewCueFlags(model: model, deck: deck, track: track).padding(.bottom, controlInset)
                }
            }.overlay(alignment: .leading) {
                StripeViewportMarker(
                    model: model, deck: deck, width: geometry.size.width, frameCount: Double(track.analysis.frameCount),
                    duration: track.analysis.duration, visibleSeconds: visibleSeconds)
            }.clipped().contentShape(Rectangle()).overlay {
                TouchSurface(geometryPolicy: .retainContactSpace,
                             systemCancellation: StripeGestureSession.systemCancellation) { event in
                    session.handle(
                        event, model: model, deck: deck, visibleSeconds: visibleSeconds,
                        width: geometry.size.width, height: max(0, geometry.size.height - controlInset),
                        superSlicerEnabled: superSlicerEnabled
                    ) { visibleSeconds = $0 }
                }.id(track.id).padding(.bottom, controlInset)
            }
            #if os(macOS)
                .simultaneousGesture(
                    MagnifyGesture().onChanged { value in
                        if zoomStart == nil { zoomStart = visibleSeconds }
                        visibleSeconds = max(
                            min(1, track.analysis.duration),
                            min(track.analysis.duration, (zoomStart ?? 8) / value.magnification))
                    }.onEnded { _ in zoomStart = nil })
            #endif
        }
    }
}

@MainActor private struct StripeViewportMarker: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let width: CGFloat
    let frameCount: Double
    let duration: Double
    let visibleSeconds: Double
    var body: some View {
        let frames = model.stripeMarkerFrames(deck)
        let layout = StripeMarkerLayout(width: width, frameCount: frameCount, visibleFraction: visibleSeconds / duration)
        let playhead = layout.cursorOffset(for: frames.playhead)
        let jumpBack = layout.cursorOffset(for: frames.jumpBack, avoiding: playhead)
        let local = layout.cursorOffset(for: frames.localJumpBack, avoiding: playhead, and: jumpBack)

        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2).stroke(PerformancePalette.red, lineWidth: 2)
                .frame(width: layout.windowWidth).offset(x: layout.viewportOffset(for: frames.viewport))
            if let playhead { cursor(at: playhead, colour: .white.opacity(0.8)) }
            if let jumpBack { cursor(at: jumpBack, colour: PerformancePalette.cyan) }
            if let local { cursor(at: local, colour: PerformancePalette.syncGreen) }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func cursor(at offset: Double, colour: Color) -> some View {
        Rectangle().fill(colour).frame(width: 1).offset(x: offset)
    }
}

struct WaveformView: View, Equatable {
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        WaveformIndexKey(lhs.track) == WaveformIndexKey(rhs.track)
            && lhs.track.analysis.frameCount == rhs.track.analysis.frameCount
            && lhs.track.analysis.sampleRate == rhs.track.analysis.sampleRate
            && lhs.track.analysis.waveformDecodedFrames == rhs.track.analysis.waveformDecodedFrames
            && lhs.grid == rhs.grid && lhs.adaptiveMap == rhs.adaptiveMap && lhs.centerFrame == rhs.centerFrame
            && lhs.visibleSeconds == rhs.visibleSeconds && lhs.playheadFrame == rhs.playheadFrame
            && lhs.leadInFrame == rhs.leadInFrame && (lhs.band == nil) == (rhs.band == nil)
            && lhs.sections == rhs.sections && lhs.resolution == rhs.resolution
            && lhs.pendingOpening == rhs.pendingOpening && lhs.waitsForSavedIndex == rhs.waitsForSavedIndex
    }
    /// Keep the three audio layers distinct within each section colour.
    static func draw(
        _ waveform: WaveformSilhouette, fallback: [Color], regions: [ArrangementColourRegion], in context: inout GraphicsContext,
        size: CGSize
    ) {
        var gaps = Path(CGRect(origin: .zero, size: size))
        for region in regions { gaps.addRect(region.rect) }
        var uncoloured = context
        uncoloured.clip(to: gaps, style: FillStyle(eoFill: true))
        for (path, colour) in zip(waveform.paths, fallback) { uncoloured.fill(Path(path), with: .color(colour)) }
        for region in regions {
            var coloured = context
            coloured.clip(to: Path(region.rect))
            let paths = waveform.sectionPaths(in: region.rect, count: regions.count)
            for (path, opacity) in zip(paths, WaveformLayerColour.sectionOpacity) {
                coloured.fill(Path(path), with: .color(region.colour.opacity(opacity)))
            }
        }
    }
    static func draw(
        _ bands: BandWaveformColumns, in context: inout GraphicsContext, size: CGSize, scale: Double,
        regions: [ArrangementColourRegion]
    ) {
        draw(
            WaveformSilhouette([bands.low, bands.mid, bands.high], scale: scale, middle: size.height / 2),
            fallback: zip([PerformancePalette.waveLow, PerformancePalette.waveMid, PerformancePalette.waveHigh],
                          WaveformLayerColour.bandOpacity).map { colour, opacity in colour.opacity(opacity) },
            regions: regions, in: &context, size: size)
    }
    /// Use the same section colours while the detailed band waveform prepares.
    static func draw(
        _ layers: WaveformLayers, in context: inout GraphicsContext, size: CGSize, scale: Double, columns: Int,
        regions: [ArrangementColourRegion]
    ) {
        let heights = WaveformSilhouette.heights(layers, count: columns)
        draw(
            WaveformSilhouette(heights, scale: scale, middle: size.height / 2),
            fallback: [PerformancePalette.waveLow, PerformancePalette.waveMid, PerformancePalette.waveHigh],
            regions: regions, in: &context, size: size)
    }
    /// Bar lines are brighter than beat lines. Positions are fractions of the view width.
    static func drawBeats(
        _ beats: [(x: Double, downbeat: Bool)], in context: inout GraphicsContext, size: CGSize
    ) {
        for beat in beats {
            let x = beat.x * size.width
            var line = Path()
            line.move(to: CGPoint(x: x, y: 0))
            line.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(
                line, with: .color(beat.downbeat ? Color(white: 0.82) : PerformancePalette.beatLine.opacity(0.5)),
                lineWidth: beat.downbeat ? 1.5 : 1)
        }
    }
    let track: Track
    let grid: BeatGrid?
    let centerFrame: Double
    let visibleSeconds: Double
    var adaptiveMap: BeatGridMap? = nil
    var playheadFrame: Double? = nil
    var leadInFrame: Double? = nil
    var band: BandWaveform? = nil
    var sections: [ArrangementSection] = []
    var resolution: WaveformDrawingResolution = .display
    var pendingOpening = false
    var waitsForSavedIndex = false
    @Environment(\.displayScale) private var displayScale
    @StateObject private var drawingIndex = WaveformDrawingIndex()
    @Environment(\.snapshotWaveformIndexes) private var snapshotIndexes
    private var matchingBand: BandWaveform? {
        band.flatMap { $0.frameCount == track.analysis.frameCount ? $0 : nil }
    }
    var indexRequest: WaveformIndexKey? {
        guard matchingBand == nil else { return nil }
        if pendingOpening, centerFrame == 0, WaveformIndexes.coversOpening(track.analysis, visibleSeconds: visibleSeconds) {
            return nil
        }
        return WaveformIndexKey(track)
    }
    var body: some View {
        let request = indexRequest
        let band = matchingBand
        let retained = drawingIndex.prepared
        let ready = request.flatMap { key -> WaveformDrawingIndex.Prepared? in
            if retained?.key == key { return retained }
            return WaveformIndexes.shared.readyIndex(for: key).map { (key, $0) }
        }
        let indexToPrepare = waitsForSavedIndex && ready == nil ? nil : request
        Canvas { context, size in
            let a = track.analysis
            let span = max(1, visibleSeconds * a.sampleRate)
            let left = centerFrame - span / 2
            let (columns, scale) = resolution.sampling(width: size.width, displayScale: displayScale)
            if let decoded = a.waveformDecodedFrames {
                let x = max(0, min(size.width, (Double(decoded) - left) / span * size.width))
                context.fill(
                    Path(CGRect(x: x, y: 0, width: size.width - x, height: size.height)),
                    with: .color(Color.gray.opacity(0.10)))
            }
            let regions = ArrangementColourRegion.visible(
                sections, left: left, span: span, width: size.width, height: size.height)
            if let band {
                WaveformView.draw(
                    BandWaveformColumns(band, left: left, span: span, pixelWidth: columns, height: size.height),
                    in: &context, size: size, scale: scale, regions: regions)
            } else if !a.waveform.isEmpty, !waitsForSavedIndex || ready != nil {
                let index = WaveformIndexes.visible(
                    a, nativeFingerprint: track.nativeAudioFingerprint, prepared: request == nil ? nil : (ready ?? retained),
                    snapshots: snapshotIndexes,
                    readyIndexes: request == nil ? nil : .shared,
                    viewport: (left: left, span: span))
                WaveformView.draw(
                    WaveformLayers(
                        index: index, framesPerBin: a.waveformFramesPerBin, left: left, span: span, width: columns,
                        height: size.height), in: &context, size: size, scale: scale, columns: columns, regions: regions)
            }
            if let grid {
                WaveformView.drawBeats(
                    WaveformLayers.beatLines(
                        grid: grid, adaptiveMap: adaptiveMap, left: left, span: span, width: 1), in: &context,
                    size: size)
            }
            let perPixel = span / max(1, size.width)
            for (frame, colour, width) in [
                (playheadFrame, PerformancePalette.red, 2.0), (leadInFrame, Color(white: 0.8), 1.0),
            ] {
                if let frame {
                    let x = (frame - left) / perPixel
                    var marker = Path()
                    marker.move(to: CGPoint(x: x, y: 0))
                    marker.addLine(to: CGPoint(x: x, y: size.height))
                    context.stroke(marker, with: .color(colour), lineWidth: width)
                }
            }
        }.clipped().task(id: indexToPrepare) {
            guard band == nil, !Task.isCancelled else { return }
            guard let key = indexToPrepare, !track.analysis.waveform.isEmpty else {
                drawingIndex.retain(nil)
                return
            }
            if let ready {
                drawingIndex.retain(ready)
                return
            }
            let index = await WaveformIndexes.shared.load(track.analysis, nativeFingerprint: track.nativeAudioFingerprint)
            guard !Task.isCancelled else { return }
            drawingIndex.retain((key, index), redraw: true)
        }
    }
}

struct LoadDeckTargets: Equatable, Sendable {
    var upper = DeckID.a
    var lower = DeckID.b

    func deck(for direction: DeckID) -> DeckID { direction == .a ? upper : lower }

    func protectedLoadTarget(armedDirection: DeckID?, phase: (DeckID) -> PlaybackPhase) -> DeckID? {
        guard let armedDirection else { return nil }
        let target = deck(for: armedDirection)
        return phase(target).active ? target : nil
    }
}

private struct LoadDeckTargetsKey: EnvironmentKey { static let defaultValue = LoadDeckTargets() }

extension EnvironmentValues {
    var loadDeckTargets: LoadDeckTargets {
        get { self[LoadDeckTargetsKey.self] }
        set { self[LoadDeckTargetsKey.self] = newValue }
    }
}

@MainActor struct LoadSlider: View {
    var tall = false
    var trackLoaderFeedback = false
    var selectionID: String? = nil
    var currentSelectionRevision: (() -> UInt64)? = nil
    var phase: (DeckID) -> PlaybackPhase = { _ in .empty }
    var pulse: (DeckID) -> Double = { _ in 0 }
    var canLoadDeck: ((DeckID) -> Bool)? = nil
    var diagnostic: ((String) -> Void)? = nil
    let load: (DeckID) -> Void

    private func canLoad(_ deck: DeckID) -> Bool { canLoadDeck?(deck) ?? !phase(deck).active }
    @State private var gesture = LoadSliderGestureSession()
    @State private var detent = LoadSliderDetent()
    @State private var contact: (targets: LoadDeckTargets, selectionRevision: UInt64?)?
    @Environment(\.loadDeckTargets) private var targets
    @State private var nativeContact: NativeLoadSliderContact?
    private var displayedTargets: LoadDeckTargets { nativeContact?.targets ?? contact?.targets ?? targets }
    @State private var contactGeometry = LoadSliderContactGeometry()
    @State private var ignoreUntilRelease = false
    @GestureState private var dragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.deckPanelPresented) private var panelPresented
    @Environment(\.touchSurfaceAcceptsNewContacts) private var acceptsNewContacts
    @Environment(\.touchSurfaceInterruption) private var touchInterruption
    private var maximumTravel: Double { tall ? TallLoadSliderMetrics.maximumTravel : 18 }
    #if os(macOS)
        static let replaysTabletSpring: Bool = {
            let replay = ProcessInfo.processInfo.environment
            return (replay["TDJ_MIX_REPLAY_LOADER_SPRING"] ?? replay["TDJ_MIX_REPLAY_TABLET"]) == "1"
        }()
    #endif
    private var springLoaded: Bool {
        #if os(macOS)
            trackLoaderFeedback && (TactileFeedback.isEnabled || Self.replaysTabletSpring)
        #else
            trackLoaderFeedback && TactileFeedback.isEnabled
        #endif
    }
    private var requiresKnobContact: Bool {
        #if os(iOS)
            UIDevice.current.userInterfaceIdiom == .pad
        #else
            false
        #endif
    }
    var body: some View {
        let usesSpringTravel = springLoaded && !reduceMotion
        let seated = springLoaded && gesture.armedDeck != nil
        let warning = displayedTargets.protectedLoadTarget(
            armedDirection: (dragging || nativeContact != nil) ? gesture.armedDeck : nil, phase: phase)
        VStack(spacing: 0) {
            targetLabel(displayedTargets.upper, direction: .a, warning: warning)
            ZStack {
                if tall { RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.3)) }
                VStack(spacing: 2) {
                    if tall { Image(systemName: "chevron.up").font(.system(size: 10)) }
                    Text("LOAD").font(.system(size: tall ? 17 : 10, weight: .bold))
                    if tall { Image(systemName: "chevron.down").font(.system(size: 10)) }
                }.padding(tall ? 4 : 6).frame(maxWidth: tall ? .infinity : nil).frame(
                    height: tall ? TallLoadSliderMetrics.handleHeight : nil
                ).bevelPanel(cornerRadius: 4, sunken: seated)
                    .scaleEffect(x: 1, y: usesSpringTravel && seated ? 0.95 : 1)
                    .offset(y: usesSpringTravel ? gesture.springOffset(maximumTravel: maximumTravel) : gesture.offset)
            }.frame(height: tall ? TallLoadSliderMetrics.railHeight : nil)
            targetLabel(displayedTargets.lower, direction: .b, warning: warning)
        }.frame(width: tall ? 96 : 64, height: tall ? TallLoadSliderMetrics.height : 56).padding(tall ? 4 : 0)
            .background(RoundedRectangle(cornerRadius: 6).fill(PerformancePalette.sunken)).contentShape(Rectangle())
            .overlay {
                GeometryReader { geometry in
                    #if os(iOS)
                        TouchSurface(capturesDrag: true, geometryPolicy: .retainContactSpace) { event in
                            handleNative(event, height: Double(geometry.size.height))
                        }
                    #else
                    Color.clear.contentShape(Rectangle()).highPriorityGesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .global).updating($dragging) { _, active, _ in
                            active = true
                        }.onChanged { value in
                            guard isEnabled, !ignoreUntilRelease else { return }
                            if contact == nil {
                                guard panelPresented, acceptsNewContacts,
                                    contactGeometry.begin(frame: geometry.frame(in: .global))
                                else {
                                    ignoreUntilRelease = true
                                    return
                                }
                                contact = (targets, currentSelectionRevision?())
                                handle(.began, at: value.startLocation)
                            }
                            handle(.moved, at: value.location)
                        }.onEnded { value in
                            let ownsSelection = contact?.selectionRevision == currentSelectionRevision?()
                            let deck = isEnabled && !ignoreUntilRelease && panelPresented && ownsSelection
                                ? handle(.ended, at: value.location) : nil
                            cancelContact(untilRelease: false, animated: usesSpringTravel && gesture.offset != 0)
                            if let deck, canLoad(deck) { load(deck) }
                        })
                    #endif
                }
            }.onChange(of: dragging) { _, active in if !active { cancelContact(untilRelease: false) } }.onChange(
                of: panelPresented
            ) { _, presented in if !presented { cancelContact() } }.onChange(of: touchInterruption) { _, _ in
                cancelContact()
            }.onChange(of: selectionID) { _, _ in
                cancelContact()
            }.accessibilityLabel(
                "Load track. Drag up for deck \(targets.upper.rawValue.uppercased()) or down for deck \(targets.lower.rawValue.uppercased())."
            ).accessibilityValue(
                Text([targets.upper, targets.lower].filter { phase($0).active }.map { deck in
                    let name = deck.rawValue.uppercased()
                    return phase(deck) == .queued ? "Deck \(name) is queued and protected" : "Deck \(name) is playing and protected"
                }.joined(separator: ". "))
            ).accessibilityAction(named: "Load deck \(targets.upper.rawValue.uppercased())") {
                if panelPresented && acceptsNewContacts && canLoad(targets.upper) { load(targets.upper) }
            }.accessibilityAction(named: "Load deck \(targets.lower.rawValue.uppercased())") {
                if panelPresented && acceptsNewContacts && canLoad(targets.lower) { load(targets.lower) }
            }.onDisappear { cancelContact() }
    }
    private func targetLabel(_ deck: DeckID, direction: DeckID, warning: DeckID?) -> some View {
        let warns = gesture.armedDeck == direction && warning == deck
        return LoadDeckLetter(deck: deck, tall: tall, armed: gesture.armedDeck == direction,
                              phase: phase, pulse: pulse)
            .frame(height: tall ? TallLoadSliderMetrics.labelHeight : nil)
            .overlay(alignment: .trailing) {
                if warns {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: tall ? 12 : 8, weight: .semibold))
                        .foregroundStyle(PerformancePalette.red)
                        .offset(x: tall ? 18 : 12)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
    }

    private func cancelContact(untilRelease: Bool = true, animated: Bool = false) {
        ignoreUntilRelease = untilRelease && dragging
        guard contact != nil || nativeContact != nil else { return }
        contact = nil
        nativeContact = nil
        contactGeometry.cancel()
        detent = LoadSliderDetent()
        withAnimation(animated ? .spring(response: 0.20, dampingFraction: 0.86) : nil) {
            gesture = LoadSliderGestureSession()
        }
    }
    #if os(iOS)
        private func handleNative(_ event: SurfaceEvent, height: Double) {
            if event.phase == .cancelled {
                if nativeContact != nil { diagnostic?("Load slider: system cancelled a held contact.") }
                cancelContact(untilRelease: false)
                return
            }
            guard isEnabled && panelPresented else {
                if nativeContact != nil { diagnostic?("Load slider: control hidden or disabled during contact.") }
                cancelContact()
                return
            }
            if nativeContact == nil {
                guard event.phase == .began, acceptsNewContacts, event.remaining.count == 1,
                      height.isFinite, height > 0 else { return }
                nativeContact = .init(targets: targets, selectionID: selectionID,
                                      revision: currentSelectionRevision?(), height: height,
                                      maximumTravel: maximumTravel, edgeTapThreshold: tall ? 0.22 : 0.25,
                                      requiresKnobContact: requiresKnobContact)
                if trackLoaderFeedback && TactileFeedback.hasHardwareHaptics { TactileFeedback.prepareLoaderClick() }
            }
            guard var capture = nativeContact else { return }
            guard capture.selectionID == selectionID, capture.revision == currentSelectionRevision?() else {
                diagnostic?("Load slider: selection changed during contact.")
                cancelContact()
                return
            }
            let armedBeforeRelease = capture.gesture.armedDeck
            let deck = capture.handle(event, currentID: selectionID, currentRevision: currentSelectionRevision?())
            if trackLoaderFeedback && TactileFeedback.hasHardwareHaptics,
               detent.shouldClick(at: capture.gesture.armedDeck ?? deck.map {
                   $0 == capture.targets.upper ? .a : .b
               }, offset: capture.gesture.offset, maximumTravel: capture.maximumTravel) {
                TactileFeedback.playLoaderClick()
            }
            if event.phase == .ended && event.remaining.isEmpty {
                let permitted = deck.map(canLoad) ?? false
                diagnostic?("Load slider: release target \(deck?.rawValue ?? "none"), prior detent \(armedBeforeRelease?.rawValue ?? "none"), allowed \(permitted), A \(phase(.a)), B \(phase(.b)).")
                cancelContact(untilRelease: false, animated: springLoaded && !reduceMotion && gesture.offset != 0)
                if let deck, permitted { load(deck) }
            } else {
                nativeContact = capture
                gesture = capture.gesture
            }
        }
    #endif

    @discardableResult
    private func handle(_ phase: SurfaceEvent.Phase, at point: CGPoint) -> DeckID? {
        guard let contact, let mapped = contactGeometry.point(at: point) else { return nil }
        let event = SurfaceEvent(phase: phase, points: [mapped], ending: phase == .ended ? [1] : [])
        var nextGesture = gesture
        let deck = nextGesture.handle(
            event, height: contactGeometry.height, maximumTravel: maximumTravel, edgeTapThreshold: tall ? 0.22 : 0.25,
            edgeTapMovementTolerance: 10, requiresKnobContact: requiresKnobContact, selectionID: selectionID)
        if phase != .ended { gesture = nextGesture }
        if trackLoaderFeedback && isEnabled && TactileFeedback.hasHardwareHaptics {
            if phase == .began { TactileFeedback.prepareLoaderClick() }
            if detent.shouldClick(at: deck ?? nextGesture.armedDeck, offset: nextGesture.offset, maximumTravel: maximumTravel) {
                TactileFeedback.playLoaderClick()
            }
        }
        return deck.map { contact.targets.deck(for: $0) }
    }

}

extension ReplicaView {
    /// ImageRenderer does not mount asynchronous view tasks. Prepare its waveforms explicitly.
    public func preparedForSnapshot() async throws -> some View {
        try await model.prepareLoadedWaveforms()
        for deck in DeckID.primary { await model.prepareArrangement(deck: deck) }
        var indexes: [WaveformIndexKey: WaveformRangeIndex] = [:]
        for deck in DeckID.primary {
            if let track = model.track(deck) {
                indexes[WaveformIndexKey(track)] = await WaveformIndexes.shared.load(
                    track.analysis, nativeFingerprint: track.nativeAudioFingerprint)
            }
        }
        let collection =
            model.browserVisible
            ? try? await CollectionProjection.build(
                tracks: model.library.tracks, suggestionIDs: nil, search: "", sort: .title, category: .songs,
                group: nil, playlists: .init(), catalog: nil) : nil
        var bands: [PCMCache.Identity: BandWaveform] = [:]
        for deck in DeckID.primary {
            if let track = model.track(deck) {
                _ = try? PCMCache.prepare(track: track, store: model.store)
                bands[PCMCache.Identity(track)] = await BandWaveforms.shared.load(
                    track: track, store: model.store, core: model.playback.core, patience: 5)
            }
        }
        return environment(\.snapshotWaveformIndexes, indexes).environment(\.snapshotCollectionProjection, collection)
            .environment(\.snapshotBandWaveforms, bands)
    }
}

// Keep playback observations in the leaf views that render them.

@MainActor private struct PerformanceToolbar: View {
    @Bindable var model: ReplicaModel
    @AppStorage(BrowserSettings.notificationCenterKey) private var notifications = true
    @Binding var tempoWheelVisible: Bool
    @Binding var audioSettingsPresented: Bool
    @Binding var importPresented: Bool
    @Binding var traktorImportPresented: Bool
    @State private var settingsPresented = false
    @State private var pendingImport: SettingsImport?
    #if os(iOS)
        @State private var savedAnalysisCoverage: LibraryAnalysisCoverage?
        private var analysisCoverageKey: String? {
            guard UIDevice.current.userInterfaceIdiom == .pad, !model.storeAccess.hasActivePerformance else { return nil }
            return "\(model.library.revision):\(model.musicLibraryCatalogVersion)"
        }
    #endif
    private enum SettingsImport { case audio, collection }
    let isFrontScreen: Bool
    let frontInsets: EdgeInsets
    let togglesLibrary: Bool

    private var horizontalInset: CGFloat {
        #if os(iOS)
            if UIDevice.current.userInterfaceIdiom == .pad { return 12 }
        #endif
        return 32
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { row in
                let insets = toolbarInsets(in: row)
                ViewThatFits(in: .horizontal) {
                    toolbarRow(showClock: true, showsWordmark: true)
                    toolbarRow(showClock: false, showsWordmark: true)
                    toolbarRow(showClock: false, showsWordmark: false)
                }.padding(.leading, insets.leading).padding(.trailing, insets.trailing)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }.frame(height: 60)
            #if os(iOS)
            let isPad = UIDevice.current.userInterfaceIdiom == .pad
            let needsSavedCounts = savedAnalysisCoverage?.isCompleteForDevice(
                deepCapable: AnalysisExecution.supportsAcceleration,
                localWorkRemaining: model.libraryAnalysisNeedsWork) != true
            let showsSavedCounts = isPad && !model.storeAccess.hasActivePerformance
                && (needsSavedCounts || model.analysisIsRunning)
            let showsResume = isPad && needsSavedCounts && model.libraryAnalysisCanResume
            let showsAnalysisProgress = model.analysisProgress != nil &&
                (UIDevice.current.userInterfaceIdiom != .pad || model.analysisProgress?.isLibraryAnalysis != true)
            #else
            let showsSavedCounts = false
            let showsResume = model.libraryAnalysisCanResume
            let showsAnalysisProgress = model.analysisProgress != nil
            #endif
            if model.preparationImport != nil || showsSavedCounts || showsAnalysisProgress || showsResume {
                HStack(spacing: 12) {
                    if let progress = model.preparationImport { PreparationImportPill(progress: progress) }
                    #if os(iOS)
                    if showsSavedCounts { IPadLibraryAnalysisSummary(model: model, counts: savedAnalysisCoverage) }
                    #endif
                    if showsAnalysisProgress, let progress = model.analysisProgress {
                        PreparationImportPill(progress: progress)
                    }
                    if showsResume {
                        if model.storeAccess.hasActivePerformance {
                            Text("Analysis paused").font(.caption).foregroundStyle(.secondary)
                        }
                        LibraryAnalysisResumeControl(model: model)
                    }
                    Spacer(minLength: 0)
                }.padding(.horizontal, horizontalInset).frame(height: showsResume ? 44 : 24).clipped()
            }
        }
        #if os(iOS)
            .task(id: analysisCoverageKey) {
                guard analysisCoverageKey != nil else { return }
                let source = model.libraryReadSource()
                let catalog = model.musicLibraryCatalog
                let updated = await model.nativeMusic.analysisProjection.run {
                    source.withValue { LibraryAnalysisCoverage($0.tracks, catalog: catalog) }
                }
                if !Task.isCancelled { savedAnalysisCoverage = updated }
            }
        #endif
        .background(
            LinearGradient(
                colors: [PerformancePalette.raised, PerformancePalette.frame], startPoint: .top, endPoint: .bottom))
        .sheet(isPresented: $settingsPresented, onDismiss: {
            switch pendingImport {
            case .audio: importPresented = true
            case .collection: traktorImportPresented = true
            case nil: break
            }
            pendingImport = nil
        }) {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Done") { settingsPresented = false }.padding()
                }
                SettingsBrowser(model: model, importAudio: {
                    pendingImport = .audio
                    settingsPresented = false
                }, linkCollection: {
                    pendingImport = .collection
                    settingsPresented = false
                })
            }
            #if os(macOS)
                .frame(minWidth: 720, minHeight: 480)
            #endif
        }
    }
    private func toolbarRow(showClock: Bool, showsWordmark: Bool) -> some View {
        HStack(spacing: 8) {
            GenErikBrandLockup(model: model, showsWordmark: showsWordmark)
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                if showClock {
                    TimelineView(.everyMinute) { context in
                        HStack(spacing: 6) {
                            Image(systemName: "clock.fill")
                            Text(context.date.formatted(date: .omitted, time: .shortened)).monospacedDigit()
                        }.padding(.horizontal, 12)
                    }
                    Divider().frame(height: 22)
                }
                MasterTempoButton(model: model, tempoWheelVisible: $tempoWheelVisible).padding(.horizontal, 12).popover(
                    isPresented: $tempoWheelVisible
                ) { TempoWheel(model: model).padding(16) }
                #if os(macOS)
                    BatteryReadout()
                #else
                    if showClock { BatteryReadout() }
                #endif
            }.font(.system(size: 16, weight: .medium)).foregroundStyle(PerformancePalette.text).fixedSize(
                horizontal: true, vertical: false
            ).frame(height: 44).bevelPanel(cornerRadius: 6, sunken: true)
            Spacer(minLength: 8)
            if isFrontScreen { libraryButton.bevelPanel(cornerRadius: 5) }
            Button {
                settingsPresented = true
            } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 18)).frame(width: 44, height: 44)
                    .bevelPanel(cornerRadius: 5)
            }.accessibilityLabel("Settings")
            if !isFrontScreen {
                if notifications { NotificationCenterButton(model: model) }
                HStack(spacing: 0) {
                    libraryButton
                    Divider().frame(height: 22)
                    AudioQuickButton(model: model, isPresented: $audioSettingsPresented)
                }.frame(height: 44).bevelPanel(cornerRadius: 5)
            }
        }
    }

    private func toolbarInsets(in row: GeometryProxy) -> EdgeInsets {
        let leading = max(horizontalInset, frontInsets.leading + 12)
        let trailing = max(horizontalInset, frontInsets.trailing + 12)
        #if os(iOS)
            if #available(iOS 27.1, *), isFrontScreen || togglesLibrary {
                let band = CGRect(x: 0, y: (row.size.height - 44) / 2, width: row.size.width, height: 44)
                let reserved = row.horizontalOcclusionInsets(in: band)
                return EdgeInsets(
                    top: 0, leading: max(horizontalInset, reserved.leading), bottom: 0,
                    trailing: max(horizontalInset, reserved.trailing))
            }
        #endif
        return EdgeInsets(top: 0, leading: leading, bottom: 0, trailing: isFrontScreen ? max(56, trailing) : trailing)
    }

    private var libraryButton: some View {
        LibraryToolbarButton(model: model, togglesLibrary: togglesLibrary)
    }
}

@MainActor private struct LibraryToolbarButton: View {
    let model: ReplicaModel
    let togglesLibrary: Bool

    var body: some View {
        Button {
            TactileFeedback.selection(whenChanging: model.browserVisible) {
                if togglesLibrary && model.browserVisible {
                    model.browserVisible = false
                } else {
                    model.showLibrary(fullyExpanded: true)
                }
            }
        } label: {
            Image(systemName: "music.note").font(.system(size: 18)).foregroundStyle(
                model.browserVisible ? PerformancePalette.cyan : PerformancePalette.text
            ).frame(width: 44, height: 44)
        }.accessibilityLabel(togglesLibrary && model.browserVisible ? "Hide music library" : "Music library")
    }
}

extension GeometryProxy {
    func horizontalOcclusionInsets(in band: CGRect) -> HorizontalOcclusionInsets {
        #if os(iOS)
            if #available(iOS 27.1, *) {
                return HorizontalOcclusionInsets(band: band, frames: reservedRegions(kind: .occlusion).map(\.frame))
            }
        #endif
        return HorizontalOcclusionInsets(band: band, frames: [])
    }
}

extension View {
    @ViewBuilder
    fileprivate func clippedToDisplay(_ enabled: Bool) -> some View {
        if #available(iOS 26, macOS 26, *), enabled {
            clipShape(ConcentricRectangle())
        } else {
            self
        }
    }
}

@MainActor struct AudioQuickButton: View {
    @Bindable var model: ReplicaModel
    @Binding var isPresented: Bool

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Group {
                if state == .recording {
                    HStack(spacing: 3) {
                        Circle().frame(width: 6, height: 6)
                        Text("REC").font(.system(size: 9, weight: .heavy, design: .monospaced))
                    }.foregroundStyle(PerformancePalette.red)
                } else {
                    Image(systemName: "speaker.wave.2.fill").font(.system(size: 18))
                }
            }.frame(width: 44, height: 44).contentShape(Rectangle())
        }.accessibilityLabel("Output").accessibilityValue(state.accessibilityValue)
            .popover(isPresented: $isPresented) {
                AudioQuickPanel(model: model)
            }
    }

    private var state: RecordingOutputIndicator {
        .init(active: model.isRecording, starting: model.recordingStarting, finishing: model.recordingFinishing)
    }
}

enum RecordingOutputIndicator {
    case idle, starting, recording, finishing

    init(active: Bool, starting: Bool, finishing: Bool) {
        if finishing { self = .finishing }
        else if starting { self = .starting }
        else if active { self = .recording }
        else { self = .idle }
    }

    var accessibilityValue: String {
        switch self {
        case .idle: ""
        case .starting: "Starting recording"
        case .recording: "Recording"
        case .finishing: "Finishing recording"
        }
    }
}

@MainActor struct AudioQuickPanel: View {
    @Bindable var model: ReplicaModel
    @State private var details = false
    @State private var locationEditor: UUID?
    @State private var locationDraft = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("RECORD") {
                Button {
                    let wasRecording = model.isRecording
                    if wasRecording, let owner = locationEditor {
                        model.setRecordingLocation(locationDraft, owner: owner)
                    }
                    Task {
                        guard model.isRecording == wasRecording else { return }
                        await model.toggleRecording()
                    }
                } label: {
                    Image(systemName: model.isRecording ? "stop.circle.fill" : "record.circle").font(.system(size: 26))
                        .foregroundStyle(model.isRecording ? PerformancePalette.red : PerformancePalette.text)
                }
                .disabled(model.recordingStarting || model.recordingFinishing)
                .accessibilityLabel(model.isRecording ? "Stop recording" : "Record")
                .accessibilityIdentifier("startStopRecording")
                if model.recordingStarting { Text("Starting…").font(.caption) }
            }
            if let error = model.recordingStartError {
                Text("Couldn’t start recording: " + error)
                    .font(.caption).padding(.horizontal, 14).padding(.bottom, 10)
            }
            if let owner = model.recordingLocationOwner, model.isRecording {
                if locationEditor == owner {
                    HStack {
                        TextField("Venue or location (optional)", text: $locationDraft,
                                  prompt: Text("Venue or location (optional)").foregroundStyle(PerformancePalette.secondaryText))
                            .textFieldStyle(.plain)
                            .foregroundStyle(PerformancePalette.text)
                            .tint(PerformancePalette.cyan)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 44)
                            .background(PerformancePalette.sunken, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(PerformancePalette.secondaryText.opacity(0.5))
                                .allowsHitTesting(false))
                            .onSubmit { saveLocation(owner: owner) }
                        Button("Save") { saveLocation(owner: owner) }
                        Button("Skip") { locationEditor = nil }
                    }.padding(.horizontal, 14).padding(.bottom, 10)
                } else {
                    Button(model.recordingLocation.isEmpty ? "Add location" : "Edit location") {
                        showLocationEditor(owner: owner)
                    }.padding(.horizontal, 14).padding(.bottom, 10)
                }
            }
            Divider()
            row("MASTER") {
                Slider(
                    value: Binding(
                        get: { model.playbackSnapshot?.masterGain ?? 0.5 }, set: { model.setMixer(.master, value: $0) }),
                    in: 0...1
                ).frame(width: 170).tint(PerformancePalette.cyan).accessibilityLabel("Master level")
            }
            Divider()
            DisclosureGroup(isExpanded: $details) {
                OutputSettingsView(model: model).padding(.bottom, 14)
            } label: {
                HStack {
                    rowTitle("OUTPUT")
                    Spacer(minLength: 8)
                    Text(outputSummary).foregroundStyle(PerformancePalette.secondaryText).lineLimit(1)
                }.frame(minHeight: 54, alignment: .leading)
            }.padding(.horizontal, 14).font(.system(size: 13))
        }.frame(width: 360).foregroundStyle(PerformancePalette.text).background(PerformancePalette.panel)
            .onChange(of: model.recordingLocationOwner) { _, owner in
                if let owner { showLocationEditor(owner: owner) } else { locationEditor = nil }
            }
    }
    private func showLocationEditor(owner: UUID) {
        locationDraft = model.recordingLocation
        locationEditor = owner
    }
    private func saveLocation(owner: UUID) {
        model.setRecordingLocation(locationDraft, owner: owner)
        locationEditor = nil
    }
    private var outputSummary: String {
        if let device = model.automaticOutputDevice { return "\(device) · Auto" }
        return model.outputRoute == .masterAndHeadphones ? "Split" : "Stereo"
    }

    private func rowTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 14, weight: .bold)).foregroundStyle(PerformancePalette.secondaryText)
    }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            rowTitle(title)
            Spacer()
            content()
        }.padding(.horizontal, 14).frame(height: 54)
    }
}

@MainActor struct BatteryReadout: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var level: Float = -1
    @State private var isCharging = false
    @State private var connectedFull = false
    #if os(macOS)
        @State private var observation: MacBatteryObservation?
        private let readBattery: @MainActor () -> MacBatterySource?

        init(readBattery: @escaping @MainActor () -> MacBatterySource? = MacBatterySource.current) {
            self.readBattery = readBattery
        }
    #endif

    var body: some View {
        HStack(spacing: 0) {
            if let reading = Self.presentation(for: level, isCharging: isCharging) {
                HStack(spacing: 5) {
                    Image(systemName: reading.symbol)
                        .foregroundStyle(reading.tint)
                    if let symbol = connectedFull ? "powerplug.fill" : reading.chargingSymbol {
                        Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                    }
                    Text("\(reading.percent)%").monospacedDigit()
                }.padding(.horizontal, 14).overlay(alignment: .leading) { Divider().frame(height: 22) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Battery")
                    .accessibilityValue(connectedFull ? "\(reading.percent)%, connected to power" : isCharging ? "\(reading.percent)%, charging" : "\(reading.percent)%")
            }
        }.onAppear {
            #if os(iOS)
                UIDevice.current.isBatteryMonitoringEnabled = true
            #elseif os(macOS)
                if observation == nil {
                    observation = MacBatteryObservation { refresh() }
                }
            #endif
            refresh()
        }
        #if os(iOS)
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(5), tolerance: .milliseconds(500)) }
                    catch { return }
                    refresh()
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)
                    .merge(with: NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification))
                    .receive(on: RunLoop.main)
            ) { _ in
                refresh()
            }
        #endif
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refresh() }
        }.onDisappear {
            #if os(macOS)
                observation = nil
            #endif
        }
    }
    private func refresh() {
        #if os(iOS)
            let device = UIDevice.current
            let state = device.batteryState
            let reading = device.batteryLevel
            if level != reading { level = reading }
            if isCharging != (state == .charging) { isCharging = state == .charging }
            if connectedFull != (state == .full) { connectedFull = state == .full }
        #elseif os(macOS)
            let reading = readBattery()
            level = reading?.level ?? -1
            isCharging = reading?.isCharging ?? false
        #endif
    }

    static func presentation(for level: Float, isCharging: Bool = false)
        -> (percent: Int, symbol: String, tint: Color, chargingSymbol: String?)?
    {
        guard (0...1).contains(level) else { return nil }
        let percent = Int((level * 100).rounded())
        let fill =
            switch percent {
            case 100: 100
            case 63...: 75
            case 38...: 50
            case 1...: 25
            default: 0
            }
        let tint: Color =
            if level < 0.10 {
                PerformancePalette.red
            } else if level < 0.20 {
                .orange
            } else {
                PerformancePalette.text
            }
        return (percent, "battery.\(fill)percent", tint, isCharging ? "bolt.fill" : nil)
    }
}

@MainActor private struct LiveStemPane: View {
    let experiment: LiveStemExperiment
    let deck: DeckID
    let playback: PlaybackController
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            DeckSlideoutHandle(
                open: open, icon: "waveform.path", label: "stem strip for deck \(deck.rawValue.uppercased())",
                opensUpward: false, toggle: { open.toggle() }
            )
            if open {
                HStack(spacing: 4) {
                    ForEach(LiveStemExperiment.Mode.allCases, id: \.rawValue, content: modeButton)
                    statusLabel
                }.padding(.trailing, 6)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }.background {
            if open { RoundedRectangle(cornerRadius: 5).fill(PerformancePalette.sunken) }
        }.overlay {
            if open {
                RoundedRectangle(cornerRadius: 5).strokeBorder(PerformancePalette.secondaryText.opacity(0.5))
                    .allowsHitTesting(false)
            }
        }.clipped().protectsFrontDeckSwipe()
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.9), value: open)
    }

    private var activeDeck: Bool { experiment.deck == deck }

    private func modeButton(_ mode: LiveStemExperiment.Mode) -> some View {
        let selected = activeDeck ? experiment.mode == mode : mode == .mix
        let icon: String
        switch mode {
        case .mix: icon = "waveform"
        case .vocal: icon = "mic.fill"
        case .instrumental: icon = "music.note"
        }
        return Button {
            experiment.select(selected ? .mix : mode, deck: deck, playback: playback)
        } label: {
            Image(systemName: icon)
                .frame(width: 44, height: 48)
                .foregroundStyle(selected ? PerformancePalette.cyan : PerformancePalette.text)
                .bevelPanel(cornerRadius: 5, sunken: selected)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(mode == .instrumental ? "Instrumental" : mode.title)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .disabled(!experiment.canSelect(mode, deck: deck))
    }

    @ViewBuilder private var statusLabel: some View {
        Group {
            if let owner = experiment.deck, owner != deck {
                Text("Deck \(owner.rawValue.uppercased()) in use")
            } else if activeDeck && experiment.mode != .mix {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    Text(experiment.isCovered(in: playback.core.snapshot())
                            ? (experiment.isSeparating ? "Live" : "Prepared")
                            : (experiment.isSeparating ? "Preparing" : "Original mix"))
                }
            } else {
                Text(experiment.status.isEmpty ? "Original mix" : experiment.status)
            }
        }.font(.caption2)
            .foregroundStyle(PerformancePalette.secondaryText)
            .frame(width: 96, alignment: .leading)
    }
}

@MainActor private struct DeckHeader: View {
    @AppStorage(BrowserSettings.keyNotationKey) private var keyNotation = KeyNotation.openKey
    @Bindable var model: ReplicaModel
    let deck: DeckID
    var dense = false
    var showsArtwork = true
    var isFocused = false
    var focus: (() -> Void)?
    @AppStorage(DeckToolSettings.beatJump) private var beatJump = false

    var body: some View {
        let selection = model.pendingNativeSelection[deck]
        let track = selection == nil ? model.track(deck) : nil
        let editing = selection == nil && model.editing.contains(deck)
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                if showsArtwork {
                    Button {
                        model.showSuggestions(fromCover: deck)
                    } label: {
                        ZStack {
                            PerformancePalette.sunken
                            DeckArtwork(
                                source: model.deckArtworkSource(deck, track: track, selection: selection))
                        }.frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 3)).overlay(
                            RoundedRectangle(cornerRadius: 3).strokeBorder(Color.black.opacity(0.7)))
                    }.accessibilityLabel("Browse from deck \(deck.rawValue.uppercased())").accessibilityHint("Uses this track for suggestions")
                }
                if editing {
                    GridEditBar(model: model, deck: deck).protectsFrontDeckSwipe()
                } else if let focus {
                    Button(action: focus) {
                        trackDetails(track, selection).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }.accessibilityHint("Give this deck more waveform space")
                        .accessibilityAddTraits(isFocused ? .isSelected : [])
                } else {
                    trackDetails(track, selection)
                    Spacer()
                }
                if !editing {
                    if beatJump && track != nil {
                        ForEach([-1.0, 1.0], id: \.self) { direction in
                            Button {
                                model.beatJump(beats: direction * model.performance.loopBeats(for: deck), deck: deck)
                            } label: {
                                Image(systemName: direction < 0 ? "chevron.left.2" : "chevron.right.2").font(
                                    .system(size: 15, weight: .semibold)
                                ).foregroundStyle(PerformancePalette.text).frame(width: 54, height: 44).bevelPanel(
                                    cornerRadius: 3)
                            }.protectsFrontDeckSwipe().accessibilityLabel(
                                "Beat jump \(direction < 0 ? "back" : "forward") on deck \(deck.rawValue.uppercased())")
                        }
                    }
                    HStack(spacing: 1) {
                        Button {
                            model.toggleSyncFromButton(deck: deck)
                        } label: {
                            Text("SYNC").font(.system(size: 17, weight: .medium)).foregroundStyle(syncColour).padding(
                                .horizontal, 12
                            ).frame(height: 44).background(
                                RoundedRectangle(cornerRadius: 3).fill(
                                    playback?.synced == true
                                        ? PerformancePalette.syncGreenBackground : PerformancePalette.sunken)
                            ).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.08)))
                        }.disabled(track == nil || preparing).protectsFrontDeckSwipe().accessibilityLabel(
                            "Sync deck \(deck.rawValue.uppercased())")
                        QuickFlexGridButton(model: model, deck: deck)
                        Button {
                            model.toggleGridEditing(deck: deck)
                        } label: {
                            FourBeatGridIcon().foregroundStyle(editing ? Color.orange : PerformancePalette.text).frame(
                                width: 44, height: 44
                            ).bevelPanel(cornerRadius: 3)
                        }.disabled(track == nil || preparing || playback?.phase == .queued).protectsFrontDeckSwipe()
                            .accessibilityLabel("Edit grid on deck \(deck.rawValue.uppercased())")
                    }.background(PerformancePalette.sunken, in: RoundedRectangle(cornerRadius: 5))
                        .overlay {
                            RoundedRectangle(cornerRadius: 5).strokeBorder(
                                PerformancePalette.secondaryText.opacity(0.5)
                            )
                            .allowsHitTesting(false)
                        }.layoutPriority(1)
                }
            }.frame(minWidth: 0, maxWidth: .infinity).clipped().contentShape(Rectangle())
        }.padding(.horizontal, 8).padding(.vertical, dense ? 0 : 8)

    }
    private func trackDetails(_ track: Track?, _ selection: MusicLibraryItem?) -> some View {
        let recall = selection == nil && track == nil ? model.pendingDeckRecall[deck] : nil
        let artist = selection?.artist ?? track?.artist ?? recall?.artist
        let duration = selection?.duration ?? track?.analysis.duration
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(selection?.title ?? track?.title ?? recall?.title ?? "Deck \(deck.rawValue.uppercased())").font(
                    .system(size: dense ? 16 : 19, weight: .semibold)
                ).foregroundStyle(PerformancePalette.text).lineLimit(1)
                if dense {
                    Text(artist ?? "").font(.system(size: 12)).foregroundStyle(PerformancePalette.secondaryText).lineLimit(1)
                }
                if NativeAnalysisPlan.isMix(duration: duration) { MixBadge(size: 14) }
            }
            HStack(spacing: 10) {
                if selection != nil || recall != nil {
                    Image(systemName: "clock").accessibilityLabel("Opening audio")
                    if !dense { Text(artist ?? "").lineLimit(1) }
                    if let preview = model.pendingNativeWaveforms[deck], preview.grid != nil {
                        if let key = preview.key { Text(keyNotation.format(key)) }
                        if let bpm = preview.bpm { Text(String(format: "%.1f", bpm)).monospacedDigit() }
                    }
                } else if !dense || track == nil {
                    Text(artist ?? "Swipe up to browse your collection").lineLimit(1)
                }
                if let track {
                    let key = track.key.map(keyNotation.format)
                    HStack(spacing: 3) {
                        Image(systemName: playback?.keylock == true ? "lock.fill" : "music.note").font(
                            .system(size: 11))
                        Text(key ?? "—")
                    }.accessibilityLabel("Key. Keylock \(playback?.keylock == true ? "on" : "off")")
                        .accessibilityValue(key ?? "No key")
                    HStack(spacing: 3) {
                        Image(systemName: "waveform.path.ecg").font(.system(size: 11))
                        DeckTempoReadout(model: model, deck: deck)
                    }
                    ArrangementDeckStrip(
                        model: model, deck: deck, rowHeight: 14, showsEditorButton: false, inHeader: true)
                }
            }.font(.system(size: dense ? 12 : 15)).foregroundStyle(PerformancePalette.secondaryText)
        }
    }
    private var playback: DeckControlDisplay? { model.controlDisplay[deck] }
    private var preparing: Bool { model.isPreparingTrack(deck) }
    private var syncColour: Color {
        guard let playback, playback.synced else { return Color(white: 0.6) }
        if model.controlDisplay[deck].needsAlignment { return PerformancePalette.red }
        return PerformancePalette.syncGreen
    }
}

@MainActor private struct DeckWaveform: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    @Binding var visibleSeconds: Double
    let mixerVisible: Bool
    @AppStorage(BrowserSettings.superSlicerKey) private var superSlicer = true
    @AppStorage(DeckToolSettings.sectionWaveformColours) private var sectionColours = true
    @State private var rasterCache = DeckWaveformRasterCache()

    var body: some View {
        Group {
            if let failure = model.trackLoadFailures[deck], !model.isPreparingTrack(deck) {
                Text(failure).lineLimit(nil).font(.callout).foregroundStyle(.orange).padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black)
                    .onAppear { rasterCache.window = nil }
            } else if model.pendingNativeSelection[deck] != nil || model.pendingNativeWaveforms[deck] != nil {
                Group {
                    if let preview = model.pendingNativeDetailWaveform(deck), !preview.analysis.waveform.isEmpty {
                        let timing = preview.timing
                        let sections = sectionColours
                            ? model.pendingSectionColourRanges(deck: deck, track: preview, timing: timing) : []
                        WaveformView(
                            track: preview, grid: timing?.fixed, centerFrame: 0, visibleSeconds: visibleSeconds,
                            adaptiveMap: timing?.adaptive, playheadFrame: 0, sections: sections, pendingOpening: true)
                    } else {
                        Color.black
                    }
                }.onAppear { [owner = model.nativeMusic.loadOwners[deck]] in
                    if let owner { model.performanceHealth.markLoad(owner, "pendingMounted") }
                }
                #if os(iOS)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    rasterCache.window = nil
                }
                #endif
            } else if let track {
                HStack(spacing: 0) {
                    if model.frozen.contains(deck), !editing, superSlicer {
                        SuperSlicerControls(model: model, deck: deck)
                    }
                    DeckWaveformDrawing(model: model, deck: deck, track: track, visibleSeconds: visibleSeconds,
                                        load: model.loadIdentity(deck), sectionColours: sectionColours,
                                        rasterCache: rasterCache).overlay
                    {
                        if model.waveformPreparation[deck] == .audio {
                            Text("Preparing audio…").font(.caption).foregroundStyle(.secondary).allowsHitTesting(false)
                        } else if model.waveformPreparation[deck] == .waveform {
                            Text("Preparing waveform…").font(.caption).foregroundStyle(.secondary).allowsHitTesting(
                                false)
                        } else if track.analysis.waveformDecodedFrames != nil {
                            Text("Waveform incomplete").font(.caption).foregroundStyle(.secondary).allowsHitTesting(false)
                        }
                    }.contentShape(Rectangle()).overlay {
                        WaveformTouch(model: model, deck: deck, span: visibleSeconds * track.analysis.sampleRate) {
                            frameSpan in
                            visibleSeconds = frameSpan / track.analysis.sampleRate
                        }.id(model.loadIdentity(deck))
                    }.overlay(alignment: .topLeading) {
                        if editing, let grid = model.grid(deck) {
                            GridBeatMarkers(
                                model: model, deck: deck, grid: grid, center: model.viewport[deck] ?? 0,
                                span: visibleSeconds * track.analysis.sampleRate)
                        }
                    }
                }

            } else {
                ZStack {
                    Color.black
                    Text(model.pendingDeckRecall[deck] == nil ? "No track loaded" : "Preparing audio…")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }.onAppear { rasterCache.window = nil }.contentShape(Rectangle()).gesture(
                    DragGesture(minimumDistance: 40).onEnded { value in
                        if !mixerVisible && value.translation.height < -70
                            && abs(value.translation.height) > abs(value.translation.width)
                        {
                            model.showLibrary()
                        }
                    })
            }
        }
    }
    private var track: Track? { model.waveformTrack(deck, forDetail: true) }
    private var editing: Bool { model.editing.contains(deck) }

}

@MainActor private struct DeckWaveformDrawing: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let track: Track
    let visibleSeconds: Double
    let load: UUID?
    let sectionColours: Bool
    let rasterCache: DeckWaveformRasterCache
    @AppStorage(DeckToolSettings.mixingHints) private var mixingHints = true
    @State private var band: (PCMCache.Identity, BandWaveform)?
    @Environment(\.snapshotBandWaveforms) private var snapshotBands
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
        @Environment(\.replayScrollingWaveforms) private var replayScrollingWaveforms
    #endif

    private struct BandRequest: Equatable {
        let source: PCMCache.Identity
        let ready: UUID?
    }

    private struct WaveformMount: Equatable {
        let load: UUID?
        let coverage: PerformanceHealthRecorder.WaveformCoverage
    }

    private var waveformMount: WaveformMount {
        let analysis = track.analysis
        let complete = analysis.waveformDecodedFrames == nil && !analysis.waveform.isEmpty
        return .init(load: load, coverage: complete ? .complete : .awaitingFullWaveform)
    }

    var body: some View {
        // SwiftUI can update this drawing once more while the pending preview replaces it.
        if model.pendingNativeSelection[deck] == nil { drawing }
    }

    private var usesScrollingWaveform: Bool {
        #if os(iOS)
            UIDevice.current.userInterfaceIdiom == .pad
        #else
            replayScrollingWaveforms
        #endif
    }

    @ViewBuilder private var drawing: some View {
        let transport = model.waveformTransport(deck)
        let loop = transport?.loop.map { WaveformLoopBounds(start: $0.lowerBound, end: $0.upperBound) }
        let timing = model.sectionColourTiming(deck: deck, track: track)
        let source = PCMCache.Identity(track)
        let bands = band?.0 == source ? band?.1 : snapshotBands[source]
        let sections = model.sectionColourRanges(deck: deck, track: track)
        let span = visibleSeconds * track.analysis.sampleRate
        Group {
            if usesScrollingWaveform {
                let position = waveformPosition(transport)
                let overlays = ScrollingOverlayState(model: model, deck: deck, trackID: track.id, mixingHints: mixingHints)
                GeometryReader { geometry in
                    if geometry.size.height > 0, geometry.size.width > 0 {
                        ScrollingDeckWaveform(
                            model: model, deck: deck, track: track, visibleSeconds: visibleSeconds,
                            grid: timing?.fixed, map: timing?.adaptive, band: bands, sections: sections,
                            showsSectionColours: sectionColours, loop: loop, position: position, size: geometry.size,
                            overlays: overlays, rasterCache: rasterCache
                        ).id(model.loadIdentity(deck)).onChange(of: waveformMount, initial: true) { _, mount in
                            model.performanceHealth.waveformMounted(mount.load, deck: deck, coverage: mount.coverage)
                        }
                    }
                }
            } else {
                stationary(model.waveformPlayback(deck), timing, bands, sectionColours ? sections : [],
                           loop, model.viewport[deck] ?? 0, span)
                    .onChange(of: waveformMount, initial: true) { _, mount in
                        model.performanceHealth.waveformMounted(mount.load, deck: deck, coverage: mount.coverage)
                    }
            }
        }.task(id: BandRequest(source: source, ready: model.nativeWaveformCacheReady[deck])) {
            guard
                let loaded = await BandWaveforms.shared.load(
                    track: track, store: model.store, core: model.playback.core), !Task.isCancelled
            else { return }
            band = (source, loaded)
        }
    }

    private func waveformPosition(_ transport: WaveformTransportDisplay?) -> DeckWaveformPosition {
        #if os(macOS)
            let displayIsActive = replayScrollingWaveforms
        #else
            let displayIsActive = scenePhase == .active
        #endif
        let canFollow = displayIsActive
            && !model.previewing.contains(deck) && !model.editing.contains(deck) && !model.frozen.contains(deck)
        if canFollow, let transport, transport.followsPlayback {
            return .following(generation: transport.generation, initialFrame: model.controlDisplay[deck].waveformStartFrame)
        }
        let playback = model.waveformPlayback(deck)
        let center = model.viewport[deck] ?? 0
        if model.waveformDragOwners[deck] != nil, model.previewing.contains(deck) {
            return .parked(center: center, playhead: center, leadIn: nil)
        }
        let playhead = model.displayedStripePlayhead(deck) ?? playback?.waveformPlayheadFrame ?? 0
        let leadIn = playback?.leadInSourceFrame
        if canFollow, let transport, transport.awaitsPlayback {
            return .queued(generation: transport.generation, center: center, playhead: playhead, leadIn: leadIn)
        }
        return .parked(center: center, playhead: playhead, leadIn: leadIn)
    }

    private func stationary(_ playback: DeckPlaybackSnapshot?, _ timing: BeatTiming?, _ bands: BandWaveform?,
                            _ sections: [ArrangementSection], _ loop: WaveformLoopBounds?, _ center: Double,
                            _ span: Double) -> some View {
        WaveformView(track: track, grid: timing?.fixed, centerFrame: center, visibleSeconds: visibleSeconds,
                     adaptiveMap: timing?.adaptive, playheadFrame: model.displayedStripePlayhead(deck) ?? playback?.waveformPlayheadFrame ?? 0,
                     leadInFrame: playback?.leadInSourceFrame, band: bands, sections: sections)
            .overlay { WaveformLoopOverlay(loop: loop, span: span, center: center) }
            .overlay { ArrangementWaveformOverlay(model: model, deck: deck, track: track, center: center, span: span) }
            .overlay { PerformanceOverlay(model: model, deck: deck, span: span, center: center) }
    }

}

@MainActor struct DeckOverview: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    @Binding var visibleSeconds: Double
    var controlInset: Double = 0

    var body: some View {
        let preview = model.pendingNativeWaveforms[deck]
        let retained = preview.flatMap { $0.analysis.waveform.isEmpty ? model.cachedNativePreview(for: $0) : nil }
        if let track = retained ?? preview ?? (model.pendingNativeSelection[deck] == nil ? model.waveformTrack(deck) : nil) {
            let sections = if let preview {
                model.pendingSectionColourRanges(deck: deck, track: preview, timing: preview.timing)
            } else {
                model.sectionColourRanges(deck: deck, track: track)
            }
            // A repeat can use its mounted index while the shared copy rebuilds.
            WaveformView(
                track: track, grid: nil, centerFrame: Double(track.analysis.frameCount) / 2,
                visibleSeconds: track.analysis.duration, sections: sections, waitsForSavedIndex: retained != nil
            ).equatable().overlay {
                if preview == nil {
                    StripeControls(model: model, deck: deck, track: track, visibleSeconds: $visibleSeconds,
                                   controlInset: controlInset).id(model.loadIdentity(deck))
                }
            }
        } else {
            Color.black
        }
    }

}

@MainActor private struct DeckFooter: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID

    var body: some View {
        HStack(spacing: 18) {
            if let track, model.arrangements[track] != nil {
                ArrangementRemainingTime(model: model, deck: deck)
            } else {
                Text(remainingTime).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            }
            if let recovery = model.recoveryLabel(deck: deck) {
                Text(recovery).font(.system(size: 11)).foregroundStyle(PerformancePalette.syncGreen).accessibilityLabel(
                    recovery)
            }
            Spacer()
        }.padding(.horizontal, 8).frame(height: 44).background(surface)

    }
    private var track: Track? { model.track(deck) }
    private var remainingTime: String {
        guard track != nil else { return "—:—" }
        return model.deckTimeValues(deck, usesStripe: false).remainingText
    }
}

@MainActor private struct DeckTransportButtons: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID

    var body: some View {
        Group {
            Button {
                model.toggleHeadphoneCue(deck: deck)
            } label: {
                Image(systemName: "headphones").foregroundStyle(
                    playback?.mixer.cue == true ? deckBlue : Color(white: 0.65))
            }.accessibilityLabel("Headphone cue for deck \(deck.rawValue.uppercased())")
            DeckPlaybackButton(model: model, deck: deck)
        }
    }
    private var track: Track? { model.track(deck) }
    private var playback: DeckControlDisplay? { model.controlDisplay[deck] }
}

@MainActor private struct MasterTempoButton: View {
    @Bindable var model: ReplicaModel
    @Binding var tempoWheelVisible: Bool
    var body: some View {
        Button {
            tempoWheelVisible.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "waveform.path.ecg")
                Text(String(format: "%.1f", model.controlDisplay.masterBPM)).monospacedDigit()
            }
        }.accessibilityLabel("Master tempo")
    }
}
@MainActor private struct DeckTempoReadout: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    var body: some View {
        let text = model.editing.contains(deck)
            ? model.gridInspectionBPM(deck).map { String(format: "%.1f", $0) } ?? "—"
            : model.controlDisplay[deck].tempoText
        Text(text).monospacedDigit()
    }
}

/// Grid editing controls: lock, tap mode, halve, tempo (tap when in tap mode), double, reset and done.
@MainActor struct GridEditBar: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    @State private var showingSharedGrids = false
    var body: some View {
        ViewThatFits(in: .horizontal) {
            controls.fixedSize(horizontal: true, vertical: false).frame(maxWidth: .infinity, alignment: .trailing)
            ScrollView(.horizontal) {
                controls.fixedSize(horizontal: true, vertical: false)
            }.defaultScrollAnchor(.trailing).scrollIndicators(.visible)
        }.frame(height: 44).lineLimit(1)
            .sheet(isPresented: $showingSharedGrids) { SharedGridSheet(model: model, deck: deck) }
    }
    private var controls: some View {
        let locked = model.gridLocked.contains(deck)
        let tapping = model.gridTapMode.contains(deck)
        return HStack(spacing: 6) {
            Menu {
                Button("Automatic") { model.selectGridMode(.automatic, deck: deck) }
                Button("Fixed") { model.selectGridMode(.fixed, deck: deck) }
                Button("Adaptive") { model.selectGridMode(.adaptive, deck: deck) }
                Button(model.detectingGrids.contains(deck) ? "Detecting grid…" : "Detect grid from audio") {
                    model.detectGrid(deck: deck)
                }.disabled(
                    locked || model.detectingGrids.contains(deck) || model.arrangementPlaybackActive
                        || (model.gridPreparation(deck)?.gridMode != .fixed
                            && model.gridPreparation(deck)?.adaptiveMap != nil)
                )
                Button("Correct local anchor") { model.correctLocalAnchor(deck: deck) }.disabled(
                    model.gridPreparation(deck)?.adaptiveMap == nil)
                Button("Undo correction") { model.undoGridCorrection(deck: deck) }
                Button(model.gridPreparation(deck)?.gridLocked == true ? "Unlock preparation" : "Lock preparation") {
                    model.setGridLocked(model.gridPreparation(deck)?.gridLocked != true, deck: deck)
                }
                if model.sharedGridPilotEnabled {
                    Button("Community beatgrids") { showingSharedGrids = true }
                }
                if let confidence = model.candidateConfidence(deck) {
                    Text("Candidate confidence estimate: \(Int(confidence * 100))%")
                }
            } label: {
                Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
            }
            button(locked ? "lock.fill" : "lock.open", label: "Lock grid") {
                if model.gridLocked.remove(deck) == nil { model.gridLocked.insert(deck) }
                model.setGridLocked(model.gridLocked.contains(deck), deck: deck)
            }.frame(width: 44)
            text("TAP MODE", active: tapping) {
                if model.gridTapMode.remove(deck) == nil { model.gridTapMode.insert(deck) }
            }.disabled(locked)
            HStack(spacing: 0) {
                text("/2") { model.correctTempo(deck: deck, factor: 0.5) }
                if tapping {
                    text("TAP", active: true) { model.tapTempo(deck: deck) }
                } else {
                    Text(
                        model.gridInspectionBPM(deck).map { String(format: "%.1f", $0) } ?? "—"
                    ).font(.system(size: 15).monospacedDigit()).foregroundStyle(PerformancePalette.cyan).frame(
                        width: 70, height: 44
                    ).background(PerformancePalette.sunken)
                }
                text("x2") { model.correctTempo(deck: deck, factor: 2) }
            }.disabled(locked || model.grid(deck) == nil)
            if tapping, model.timing(deck)?.adaptive == nil {
                HStack(spacing: 0) {
                    text("APPLY") { model.applyBeatFixTaps(deck: deck) }.disabled(!model.canApplyBeatFixTaps(deck: deck))
                    text("CLEAR") { model.clearBeatFixTaps(deck: deck) }.disabled(!model.canEditGrid(deck))
                }
            }
            text("RESET") { model.resetGrid(deck: deck) }.disabled(locked)
            text("DONE") { model.toggleGridEditing(deck: deck) }
        }.font(.system(size: 14, weight: .medium)).foregroundStyle(PerformancePalette.text)
    }
    private func button(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(maxWidth: .infinity).frame(height: 44).bevelPanel(cornerRadius: 3)
        }.accessibilityLabel(label)
    }
    private func text(_ title: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10).frame(minWidth: 44, minHeight: 44).foregroundStyle(
                    active ? PerformancePalette.cyan : PerformancePalette.text
                ).bevelPanel(cornerRadius: 3)
        }
    }
}

/// Tap a numbered beat to set beat one.
@MainActor struct GridBeatMarkers: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let grid: BeatGrid
    let center: Double
    let span: Double
    var body: some View {
        GeometryReader { geometry in
            let left = center - span / 2
            let perPoint = span / max(1, geometry.size.width)
            let timing = model.gridInspectionTiming(deck) ?? BeatTiming(fixed: grid)
            let endFrame = Double(model.track(deck)?.analysis.frameCount ?? 0)
            let first = Int(exactly: ceil(timing.beat(atFrame: left))) ?? 0
            let last = Int(exactly: ceil(timing.beat(atFrame: left + span))) ?? first
            ForEach(0..<max(0, min(64, last - first + 1)), id: \.self) { offset in
                let beat = first + offset
                let frame = timing.frame(atBeat: Double(beat))
                let x = (frame - left) / perPoint
                if frame >= 0, frame < endFrame, x >= 0, x <= geometry.size.width {
                    let beatNumber = ((beat - timing.downbeatOffset) % 4 + 4) % 4 + 1
                    Button {
                        model.chooseGridDownbeat(beat: beat, deck: deck)
                    } label: {
                        Text("\(beatNumber)").font(.system(size: 14, weight: .bold))
                            .foregroundStyle(beatNumber == 1 ? .orange : PerformancePalette.text)
                            .frame(width: 44, height: 44).bevelPanel(
                                cornerRadius: 3)
                    }.position(x: x, y: 22).accessibilityLabel(
                        "Set beat \(beatNumber) as the downbeat.")
                }
            }
        }.disabled(model.gridLocked.contains(deck) || model.gridPreparation(deck)?.gridLocked == true)
    }
    static func count(span: Double, grid: BeatGrid) -> Int { max(0, min(64, Int(ceil(span / grid.framesPerBeat)) + 1)) }
    /// 1 to 4 within the bar.
    static func number(beat: Int, grid: BeatGrid) -> Int {
        var index = 0
        while index < 4 && !grid.isDownbeat(beat - index) { index += 1 }
        return index % 4 + 1
    }
}

/// Only the active letter observes the changing playhead; the browser and loader do not tick.
@MainActor private struct LoadDeckLetter: View {
    let deck: DeckID
    let tall: Bool
    let armed: Bool
    let phase: (DeckID) -> PlaybackPhase
    let pulse: (DeckID) -> Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let state = phase(deck)
        let strength = state == .playing && !reduceMotion ? pulse(deck) : 1
        let color = state.active
            ? PerformancePalette.protectedOrange.opacity(LibraryDeckBeat.protectionOpacity(phase: state, strength: strength, reduceMotion: reduceMotion))
            : (armed ? PerformancePalette.cyan : Color(white: tall ? 0.45 : 0.88))
        Text(deck.rawValue.uppercased()).font(.system(size: tall ? 28 : 9, weight: .heavy))
            .foregroundStyle(color)
    }
}

/// A quick switch between an accepted adaptive map and the original fixed grid.
@MainActor private struct QuickFlexGridButton: View {
    let model: ReplicaModel
    let deck: DeckID
    @State private var reviewPresented = false
    @State private var reviewTrackID: String?

    var body: some View {
        let state = model.quickFlexGridState(deck)
        let active = model.gridPreparation(deck).map {
            $0.adaptiveMap != nil && $0.gridMode != .fixed
        } ?? false
        let groove = model.playbackSnapshot?[deck].grooveSync
        let acquiring = active && (groove == .acquiring || groove == .limited)
        Button {
            if state == .review {
                reviewTrackID = model.track(deck)?.id
                reviewPresented = true
            } else {
                model.toggleQuickFlexGrid(deck)
            }
        } label: {
            Text("Q").font(.system(size: 17, weight: .semibold))
                .foregroundStyle(acquiring || state == .review ? Color.orange : active ? PerformancePalette.syncGreen : PerformancePalette.text)
                .frame(width: 44, height: 44).bevelPanel(cornerRadius: 3, sunken: active)
        }.disabled(state == .unavailable || state == .protected)
            .protectsFrontDeckSwipe()
            .accessibilityLabel("Flex Grid on deck \(deck.rawValue.uppercased())")
            .accessibilityValue(acquiring ? "Adaptive, aligning" : active ? "Adaptive" : state == .review ? "Review candidate" : "Fixed")
            .accessibilityAddTraits(active ? .isSelected : [])
            .help("Switch between the accepted Flex Grid and the fixed grid")
            .confirmationDialog("Use the detected Flex Grid?", isPresented: $reviewPresented, titleVisibility: .visible) {
                Button("Use Review Candidate") {
                    guard reviewTrackID != nil, model.track(deck)?.id == reviewTrackID else { return }
                    model.toggleQuickFlexGrid(deck, acceptReview: true)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Check the timing against the audio before relying on Sync. The original grid is retained.")
            }
    }
}
