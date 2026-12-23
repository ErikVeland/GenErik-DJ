import SwiftUI
import TDJCore

struct PerformanceControls: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    @State private var settings = false
    @Environment(\.deckPanelPresented) private var presented
    var compact = false
    var openSections: (() -> Void)?
    var body: some View {
        Group {
            if compact {
                HStack(spacing: DeckUtilityStripGeometry.spacing) {
                    fluxButton.frame(width: DeckUtilityStripGeometry.buttonWidth)
                    freezeButton.frame(width: DeckUtilityStripGeometry.buttonWidth)
                    cuesButton.frame(width: DeckUtilityStripGeometry.buttonWidth)
                    loopControls.frame(width: DeckUtilityStripGeometry.loopWidth)
                    if let openSections { sectionsButton(openSections).frame(width: DeckUtilityStripGeometry.buttonWidth) }
                    settingsButton.frame(width: DeckUtilityStripGeometry.buttonWidth)
                }
            } else {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        fluxButton
                        settingsButton
                    }
                    HStack(spacing: 8) {
                        freezeButton
                        cuesButton
                    }
                    loopControls
                }
            }
        }.font(.system(size: 16, weight: .semibold)).buttonStyle(PerformanceToolButtonStyle(fillsHeight: !compact))
            .disabled(model.isPreparingTrack(deck) || model.controlDisplay[deck].phase == .queued).onChange(
                of: presented
            ) { _, visible in if !visible { settings = false } }
    }
    private var fluxButton: some View {
        Button {
            TactileFeedback.selection(whenChanging: model.controlDisplay[deck].fluxEnabled) {
                model.perform(.flux, deck: deck, enabled: model.controlDisplay[deck].fluxEnabled != true)
            }
        } label: {
            Image(systemName: "arrow.right.to.line")
        }.foregroundStyle(model.controlDisplay[deck].fluxEnabled == true ? Color.orange : Color.gray)
            .accessibilityLabel("Flux on deck \(deck.rawValue.uppercased())")
    }
    private var settingsButton: some View {
        Button {
            settings.toggle()
        } label: {
            Image(systemName: "gearshape")
        }.popover(isPresented: $settings) {
            DeckUtilitySettings(model: model, deck: deck)
        }
    }
    private func sectionsButton(_ open: @escaping () -> Void) -> some View {
        Button(action: open) {
            Image(systemName: "bookmark.fill")
        }.disabled(model.track(deck).flatMap { model.arrangements[$0] } == nil)
            .accessibilityLabel("Edit sections and analysis landmarks on deck \(deck.rawValue.uppercased())")
    }
    private var freezeButton: some View {
        Button {
            TactileFeedback.selection(whenChanging: model.frozen.contains(deck)) { model.toggleFreeze(deck: deck) }
        } label: {
            Image(systemName: "snowflake")
        }.foregroundStyle(model.frozen.contains(deck) ? Color.cyan : Color.gray)
            .accessibilityLabel("Freeze on deck \(deck.rawValue.uppercased())")
    }
    private var cuesButton: some View {
        Button {
            TactileFeedback.selection(whenChanging: model.hotcuePadsVisible.contains(deck)) {
                model.toggleHotcuePads(deck: deck)
            }
        } label: {
            Image(systemName: "flag.fill")
        }.foregroundStyle(model.hotcuePadsVisible.contains(deck) ? Color.cyan : Color.gray).accessibilityLabel(
            "Hotcues for deck \(deck.rawValue.uppercased())")
    }
    private var loopControls: some View {
        HStack(spacing: 1) {
            Button {
                setLoopSize(direction: -1)
            } label: {
                Image(systemName: "minus")
            }.frame(width: 44).accessibilityLabel("Halve loop length on deck \(deck.rawValue.uppercased())")
            Menu {
                ForEach(PerformancePreparation.loopSizes, id: \.self) { beats in
                    Button("\(PerformancePreparation.loopSizeLabel(beats)) beats") { setLoopSize(beats) }
                }
                if let selection = model.memoryMarksForRecall(deck: deck) {
                    Menu("Park at memory cue or loop") {
                        ForEach(selection.marks.indices, id: \.self) { index in
                            let mark = selection.marks[index]
                            Button {
                                model.recallMemoryMark(selection, index: index, deck: deck)
                            } label: {
                                Label(
                                    memoryMarkLabel(mark, sampleRate: selection.sourceSampleRate),
                                    systemImage: mark.category == .loop ? "repeat" : "flag")
                            }
                        }
                    }
                }
            } label: {
                LoopSizeReadout(beats: model.performance.loopBeats(for: deck)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
            }.accessibilityLabel("Loop length on deck \(deck.rawValue.uppercased())")
            Button {
                setLoopSize(direction: 1)
            } label: {
                Image(systemName: "plus")
            }.frame(width: 44).accessibilityLabel("Double loop length on deck \(deck.rawValue.uppercased())")
        }.background(PerformancePalette.stage, in: RoundedRectangle(cornerRadius: 4))
            .overlay {
                RoundedRectangle(cornerRadius: 4).strokeBorder(PerformancePalette.secondaryText.opacity(0.5))
                    .allowsHitTesting(false)
            }
    }
    private func memoryMarkLabel(_ mark: PerformanceCue, sampleRate: Double) -> String {
        func timestamp(_ frame: Double) -> String {
            guard let milliseconds = Int(exactly: (frame * 1000 / sampleRate).rounded()), milliseconds >= 0
            else { return "–" }
            return String(format: "%d:%02d.%03d", milliseconds / 60000, milliseconds / 1000 % 60, milliseconds % 1000)
        }
        let label = mark.sectionName.flatMap { $0.isEmpty ? nil : $0 } ?? (mark.category == .loop ? "Loop" : "Cue")
        let start = timestamp(mark.frame)
        let position = mark.loopEnd.map { "\(start)–\(timestamp($0))" } ?? start
        return "\(label)  \(position)"
    }
    private func setLoopSize(direction: Int) {
        model.stepLoopSizeFromButton(direction: direction, deck: deck)
    }
    private func setLoopSize(_ beats: Double) {
        TactileFeedback.selection(whenChanging: model.performance.loopBeats(for: deck)) {
            model.setLoopSize(beats, deck: deck)
        }
    }
}

extension ReplicaModel {
    func stepLoopSizeFromButton(direction: Int, deck: DeckID) {
        TactileFeedback.selection(whenChanging: performance.loopBeats(for: deck)) {
            stepLoopSize(direction: direction, deck: deck)
        }
    }

    func toggleLoopFromButton(deck: DeckID, syncedExit: Bool = false) {
        let active = playbackSnapshot?[deck].loopEnabled == true
        TactileFeedback.selection(
            whenChanging: active || playback.hasPendingLoop(deck)
        ) {
            if active && syncedExit {
                perform(.loop, deck: deck, enabled: false, quantum: 1)
            } else {
                toggleLoop(deck: deck)
            }
        }
    }

    func toggleSyncFromButton(deck: DeckID) {
        if let snapshot = playbackSnapshot, snapshot[deck].phase == .playing,
            snapshot[deck].releasedSyncedWaveform == true || snapshot[deck].retainedSyncNeedsAlignment == true,
            snapshot.syncButtonNeedsAlignment(deck),
            snapshot.deckIDs.contains(where: { peer in
                peer != deck && snapshot[peer].phase == .playing && snapshot[peer].synced &&
                    snapshot[peer].timing != nil &&
                    !(snapshot[peer].retainedSyncNeedsAlignment ?? snapshot.syncNeedsAlignment(peer))
            })
        {
            return
        }
        TactileFeedback.selection(whenChanging: playbackSnapshot?[deck].synced) { toggleSync(deck: deck) }
    }
}

struct PerformanceToolButtonStyle: ButtonStyle {
    var fillsHeight = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.lineLimit(1).minimumScaleFactor(0.8)
            .tactilePress(configuration.isPressed)
            .frame(maxWidth: .infinity).frame(minHeight: 48, maxHeight: fillsHeight ? .infinity : nil)
            .contentShape(Rectangle()).bevelPanel(cornerRadius: 4, sunken: configuration.isPressed)
    }
}

struct SuperSlicerControls: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    var body: some View {
        VStack(spacing: 0) {
            ForEach(SuperSlicerFamily.allCases) { family in
                let selected = model.usesSuperSlicer(deck: deck, enabled: true)
                    && model.superSlicerFamily(deck: deck) == family
                Button {
                    model.selectSuperSlicerFamily(family, deck: deck)
                } label: {
                    Image(systemName: family.symbol).font(.system(size: 18, weight: .semibold)).frame(width: 44).frame(
                        maxHeight: .infinity
                    ).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(
                    selected ? Color.green : Color.gray
                ).accessibilityLabel("\(family.title) on deck \(deck.rawValue.uppercased())").accessibilityAddTraits(
                    selected ? [.isSelected] : [])
            }
        }.frame(width: 44).background(.black.opacity(0.3)).disabled(
            model.preparingPlayback.contains(deck) || model.controlDisplay[deck].phase == .queued)
    }
}

@MainActor struct HeadphoneCueButton: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    var body: some View {
        Button {
            model.toggleHeadphoneCue(deck: deck)
        } label: {
            Image(systemName: "headphones").foregroundStyle(
                model.controlDisplay[deck].mixer.cue ? PerformancePalette.cyan : PerformancePalette.secondaryText)
        }.frame(width: DeckUtilityStripGeometry.optionalButtonWidth)
            .accessibilityLabel("Headphone cue for deck \(deck.rawValue.uppercased())")
    }
}

@MainActor struct TrackHeadphoneIndicator: View {
    @Bindable var model: ReplicaModel
    let trackID: String?
    var active: Bool {
        guard let trackID else { return false }
        return model.loadedTrackDecks[trackID].contains { model.controlDisplay[$0].mixer.cue }
    }
    var body: some View {
        if active {
            Image(systemName: "headphones").font(.system(size: 18, weight: .bold)).foregroundStyle(
                PerformancePalette.cyan
            ).padding(5).background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 5)).accessibilityLabel(
                "Headphone cue active"
            ).allowsHitTesting(false)
        }
    }
}
