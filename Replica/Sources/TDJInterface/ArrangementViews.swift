import SwiftUI
import TDJCore

extension Color {
    init(arrangementHex: UInt32) {
        let value = WaveformLayerColour(sectionHex: arrangementHex)
        self.init(red: value.red, green: value.green, blue: value.blue)
    }
}

/// Section rectangles share the waveform time axis and retain exact boundaries.
struct ArrangementColourRegion {
    let rect: CGRect
    let colour: Color
    static func visible(
        _ sections: some Collection<ArrangementSection>, left: Double, span: Double, width: Double, height: Double,
        origin: Double = 0
    ) -> [Self] {
        guard span > 0, width > 0 else { return [] }
        return sections.compactMap { section in
            let start = max(0, (section.start - left) / span * width)
            let end = min(width, (section.end - left) / span * width)
            guard end > start else { return nil }
            return Self(
                rect: CGRect(x: origin + start, y: 0, width: end - start, height: height),
                colour: Color(arrangementHex: section.colourHex))
        }
    }
}

@MainActor struct DeckSectionHeader: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let visibleSeconds: Double
    let waveform: CGRect
    var body: some View {
        Canvas { context, size in
            guard model.pendingNativeSelection[deck] == nil, let track = model.track(deck),
                let readout = model.sectionReadout(deck: deck, track: track), !readout.arrangement.sections.isEmpty
            else { return }
            let position = model.sectionHeaderPosition(deck)
            if let current = readout.section(at: position.playhead) {
                context.fill(
                    Path(CGRect(origin: .zero, size: size)),
                    with: .color(Color(arrangementHex: current.colourHex).opacity(0.08)))
            }
            let span = max(1, visibleSeconds * track.analysis.sampleRate)
            let left = position.viewport - span / 2
            for region in ArrangementColourRegion.visible(
                readout.sections(overlapping: left, span: span), left: left, span: span,
                width: waveform.width, height: size.height,
                origin: waveform.minX)
            {
                context.fill(
                    Path(CGRect(x: region.rect.minX, y: 0, width: region.rect.width, height: 3)),
                    with: .color(region.colour))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

// Grid editing replaces the section label while the deck still needs its saved cues.
@MainActor struct DeckArrangementPreparation: ViewModifier {
    let model: ReplicaModel
    let deck: DeckID

    private struct Request: Equatable {
        let source: ArrangementSource
        let load: UUID?
        let hasWaveform: Bool
        let waveformCache: UUID?
    }

    private var request: Request? {
        guard !model.isPreparingTrack(deck), let track = model.track(deck), let source = track.arrangementSource
        else { return nil }
        return Request(
            source: source, load: model.loadIdentity(deck), hasWaveform: !track.analysis.waveform.isEmpty,
            waveformCache: model.nativeWaveformCacheReady[deck])
    }

    func body(content: Content) -> some View {
        let current = request
        content.task(id: current) {
            guard let current, current == request else { return }
            await model.prepareArrangement(deck: deck)
        }
    }
}

@MainActor struct ArrangementDeckStrip: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    var compact = false
    var rowHeight: Double = 44
    var showsEditorButton = true
    var inHeader = false
    var openEditor: () -> Void = {}
    @AppStorage(DeckToolSettings.mixingHints) private var mixingHints = true
    var body: some View {
        let header = mixingHints && model.pendingNativeSelection[deck] == nil
            ? model.controlDisplay[deck].arrangementHeader : nil
        HStack(spacing: 8) {
            if let header {
                let current = Label(header.label, systemImage: header.kind.symbol)
                    .foregroundStyle(header.colour.map { Color(arrangementHex: $0) } ?? .secondary).lineLimit(1)
                if let next = header.next {
                    HStack(spacing: 0) {
                        ViewThatFits(in: .horizontal) {
                            current.fixedSize(horizontal: true, vertical: false).padding(.trailing, 8)
                            Color.clear.frame(width: 0, height: 0)
                        }
                        ArrangementCueBadge(presentation: next).layoutPriority(1)
                    }
                } else {
                    current
                }
            } else if mixingHints {
                Image(systemName: "waveform").foregroundStyle(.secondary)
                    .accessibilityLabel("Song structure is not ready")
            }
            Spacer(minLength: 0)
            if compact { ArrangementEndingCue(model: model, deck: deck) }
            if showsEditorButton {
                Button(action: openEditor) { Image(systemName: "diamond").frame(width: 44, height: 44) }
                    .accessibilityLabel("Edit sections and analysis landmarks").disabled(
                        model.track(deck).flatMap { model.arrangements[$0] } == nil)
            }
        }.font(.system(size: 11, weight: .semibold, design: .monospaced)).padding(.horizontal, inHeader ? 0 : 8).frame(
            height: rowHeight
        ).background(inHeader ? Color.clear : PerformancePalette.sunken)
    }
}

@MainActor struct ArrangementWaveformOverlay: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let track: Track
    let center: Double
    let span: Double
    var overview = false
    var editorDraft: TrackArrangement? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        if editorDraft == nil, !model.editing.contains(deck) {
            PerformanceArrangementOverlay(
                model: model, deck: deck, track: track, center: center, span: span, overview: overview)
        } else {
            editorOverlay
        }
    }
    private var editorOverlay: some View {
        Canvas { context, size in
            guard let source = track.arrangementSource, let arrangement = editorDraft ?? model.arrangements[source]
            else { return }
            let presentation = model.sectionPresentation(deck: deck, track: track, draft: editorDraft)
            let left = center - span / 2
            func x(_ frame: Double) -> Double { (frame - left) / max(1, span) * size.width }
            for section in presentation?.sections ?? []
            where section.end > left && section.start < left + span
            {
                let start = max(0, x(section.start))
                let end = min(size.width, x(section.end))
                let colour = Color(arrangementHex: section.colourHex)
                if overview {
                    context.fill(
                        Path(CGRect(x: start, y: 0, width: max(0, end - start), height: size.height)),
                        with: .color(colour.opacity(0.12)))
                    context.fill(
                        Path(CGRect(x: start, y: 0, width: max(0, end - start), height: 3)), with: .color(colour))
                }
                if start > 0 {
                    var line = Path()
                    line.move(to: .init(x: start, y: 0))
                    line.addLine(to: .init(x: start, y: size.height))
                    context.stroke(line, with: .color(colour.opacity(0.5)), lineWidth: 1)
                }
            }
            var lastX = -100.0
            for landmark in (presentation ?? arrangement).landmarks.sorted(by: { $0.frame < $1.frame })
            where landmark.state != .dismissed
            {
                let px = x(landmark.frame)
                guard px >= 5, px < size.width - 5, px - lastX > (overview ? 38 : 70) else { continue }
                lastX = px
                if let finish = landmark.end {
                    context.fill(
                        Path(
                            CGRect(x: px, y: size.height - 9, width: max(1, min(size.width, x(finish)) - px), height: 8)
                        ), with: .color(Color.white.opacity(0.18)))
                }
                var diamond = Path()
                diamond.move(to: .init(x: px, y: size.height - 10))
                diamond.addLine(to: .init(x: px + 4, y: size.height - 6))
                diamond.addLine(to: .init(x: px, y: size.height - 2))
                diamond.addLine(to: .init(x: px - 4, y: size.height - 6))
                diamond.closeSubpath()
                context.stroke(diamond, with: .color(.white.opacity(0.85)), lineWidth: 1)
            }
            if editorDraft == nil, let status = model.arrangementStatus(deck: deck),
                status.warning == .red || status.warning == .urgent
            {
                let pulse = status.pulseValue(reduceMotion: reduceMotion, audible: model.arrangementAudible(deck: deck))
                let opacity = (status.warning == .urgent ? 0.20 : 0.12) + pulse * 0.08
                context.fill(
                    Path(CGRect(x: 0, y: size.height - 4, width: size.width, height: 4)),
                    with: .color(Color.red.opacity(opacity)))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

@MainActor struct ArrangementRemainingTime: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    @AppStorage("arrangement.prepareBars") private var prepareBars = 32
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        if let status = model.arrangementStatus(deck: deck, prepareBars: prepareBars) {
            HStack(spacing: 12) {
                Text(status.endingText).fontWeight(.semibold)
                Text("Music \(clock(status.musicSeconds)) · File \(clock(status.fileSeconds))").foregroundStyle(
                    .secondary)
            }.font(.system(size: 10, design: .monospaced)).lineLimit(1).foregroundStyle(colour(status.warning)).padding(
                .horizontal, 5
            ).padding(.vertical, 3).background(
                colour(status.warning).opacity(
                    status.warning == .none
                        ? 0
                        : 0.08 + status.pulseValue(
                            reduceMotion: reduceMotion, audible: model.arrangementAudible(deck: deck)) * 0.06)
            ).accessibilityElement(children: .combine)
        }
    }
    private func colour(_ warning: ArrangementWarning) -> Color {
        switch warning {
        case .red, .urgent, .ended: .red
        case .amber: .orange
        default: .secondary
        }
    }
    private func clock(_ seconds: Double) -> String {
        let value = Int(ceil(seconds))
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

@MainActor struct ArrangementEditor: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let identity: SectionEditIdentity
    let isPresented: Bool
    var usesColumns = false
    var close: () -> Void
    @FocusState private var focusedField: EditorField?
    private enum EditorField: Hashable {
        case sectionName(Int)
        case boundary(Int)
        case landmarkName(UUID)
        case landmarkTime(UUID, Bool)
        case reason(UUID)
    }
    private var validLoad: Bool {
        model.pendingNativeSelection[deck] == nil
            && identity.matches(trackID: model.track(deck)?.id, loadID: model.loadIdentity(deck))
    }
    @State private var draft: TrackArrangement?
    @State private var editCursor: Double?
    @AppStorage("arrangement.prepareBars") private var prepareBars = 32
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel", action: close).frame(minWidth: 44, minHeight: 44)
                Spacer(minLength: 8)
                Text("Deck \(deck.rawValue.uppercased()) sections").font(.headline).lineLimit(1)
                Spacer(minLength: 8)
                Button("Save") {
                    guard validLoad, let draft else {
                        close()
                        return
                    }
                    if model.updateArrangement(draft, deck: deck) { close() }
                }.frame(minWidth: 44, minHeight: 44).disabled(!validLoad || draft == nil)
            }.padding(.horizontal, 12).background(PerformancePalette.frame)
            if usesColumns {
                if validLoad, let track = model.track(deck), let draft {
                    ArrangementEditorWaveform(
                        model: model, deck: deck, track: track, draft: draft,
                        cursor: Binding(get: { position }, set: { editCursor = $0 }))
                    placementControls
                }
                GeometryReader { space in
                    if space.size.width >= 740 {
                        HStack(spacing: 0) {
                            Form {
                                options
                                sections
                            }
                            Divider()
                            Form {
                                landmarks
                                statusText
                            }
                        }.formStyle(.grouped).disabled(!validLoad)
                    } else {
                        combinedForm
                    }
                }
            } else {
                combinedForm
            }
        }.onAppear {
            if draft == nil, validLoad, let track = model.track(deck) { draft = model.arrangements[track] }
            if usesColumns, editCursor == nil { editCursor = position }
        }.onChange(
            of: isPresented
        ) { _, visible in if !visible { focusedField = nil } }.onChange(of: model.loaded[deck]) { _, _ in
            if !validLoad { close() }
        }.onChange(of: model.loadIdentity(deck)) { _, _ in if !validLoad { close() } }
            .onChange(of: model.pendingNativeSelection[deck]?.id) { _, _ in if !validLoad { close() } }
    }
    private var combinedForm: some View {
        Form {
            options
            sections
            landmarks
            statusText
        }.formStyle(.grouped).disabled(!validLoad)
    }

    @ViewBuilder private var options: some View {
        Picker("Ending preparation cue", selection: $prepareBars) {
            ForEach([32, 48, 64, 96], id: \.self) { Text("\($0) bars").tag($0) }
        }
    }

    @ViewBuilder private var sections: some View {
        if let value = draft {
            Section("Sections") {
                ForEach(value.sections.indices, id: \.self) { index in
                    DisclosureGroup(value.sections[index].label) {
                        Text(value.sections[index].locked ? "Assignment: Manual" : "Assignment: Automatic")
                            .font(.caption).foregroundStyle(.secondary)
                        TextField("Name", text: sectionBinding(index, \.name)).focused(
                            $focusedField, equals: .sectionName(index))
                        Picker("Musical role", selection: roleBinding(index)) {
                            ForEach(ArrangementRole.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                        Picker("Arrangement behaviour", selection: sectionBinding(index, \.behaviour)) {
                            ForEach(ArrangementBehaviour.allCases, id: \.self) {
                                Text($0 == .sustaining ? "SUSTAINING" : $0.label).tag($0)
                            }
                        }
                        if index > 0 {
                            HStack {
                                Text("Start (seconds)")
                                TextField("Start", value: boundaryBinding(index), format: .number).frame(
                                    width: 100
                                ).focused($focusedField, equals: .boundary(index))
                            }
                        }
                        Text("Edits lock this section against reanalysis.").lineLimit(nil).font(.caption)
                            .foregroundStyle(
                                .secondary)
                    }.foregroundStyle(Color(arrangementHex: value.sections[index].colourHex))
                }
                if !usesColumns { Button("Split section at preview position", action: splitSection) }
            }
        }
    }

    @ViewBuilder private var landmarks: some View {
        if let value = draft {
            Section("Analysis landmarks") {
                ForEach(value.landmarks) { mark in
                    DisclosureGroup(
                        "◇ " + mark.name + (mark.state == .dismissed ? " · DISMISSED" : "")
                    ) {
                        TextField("Name", text: landmarkBinding(mark, \.name)).focused(
                            $focusedField, equals: .landmarkName(mark.id))
                        Picker("Kind", selection: landmarkBinding(mark, \.kind)) {
                            ForEach(ArrangementLandmarkKind.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                        HStack {
                            Text("Position (seconds)")
                            TextField("Position", value: landmarkTime(mark), format: .number).frame(width: 100)
                                .focused($focusedField, equals: .landmarkTime(mark.id, false))
                        }
                        TextField("Mixing reason", text: landmarkBinding(mark, \.reason)).focused(
                            $focusedField, equals: .reason(mark.id))
                        Toggle(
                            "Region",
                            isOn: Binding(
                                get: { self.landmark(mark.id)?.end != nil },
                                set: { enabled in
                                    updateLandmark(mark.id) { landmark in
                                        landmark.end = enabled ? min(fileEnd, landmark.frame + 8 * sampleRate) : nil
                                    }
                                }))
                        if mark.end != nil {
                            HStack {
                                Text("Finish by (seconds)")
                                TextField("Region end", value: landmarkTime(mark, end: true), format: .number)
                                    .frame(width: 100).focused(
                                        $focusedField, equals: .landmarkTime(mark.id, true))
                            }
                        }
                        HStack {
                            Button("Accept") {
                                if let selected = landmark(mark.id), let displayed = model.displayedLandmark(selected, deck: deck) {
                                    updateLandmark(mark.id) {
                                        $0 = displayed
                                        $0.state = .accepted
                                    }
                                }
                            }.disabled(model.displayedLandmark(mark, deck: deck) == nil)
                            Button("Dismiss") { updateLandmark(mark.id) { $0.state = .dismissed } }
                            Button("Promote to hot cue") {
                                if validLoad, let selected = landmark(mark.id) {
                                    model.promoteLandmark(selected, deck: deck)
                                }
                            }.disabled(mark.state == .dismissed || model.displayedLandmark(mark, deck: deck) == nil)
                        }.buttonStyle(.borderless)
                        Text(mark.reason).lineLimit(nil).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !usesColumns { Button("Add landmark at preview position", action: addLandmark) }
            }
        }
    }

    private var placementControls: some View {
        HStack(spacing: 12) {
            Text("Cursor \(position / sampleRate, format: .number.precision(.fractionLength(2))) s").monospacedDigit()
            Spacer(minLength: 0)
            Button("Split Section", action: splitSection)
                .disabled(draft?.sections.contains { $0.start < position && position < $0.end } != true)
            Button("Add Landmark", action: addLandmark)
        }.buttonStyle(.bordered).padding(.horizontal, 12).frame(minHeight: 44)
    }

    private var statusText: some View {
        Text(model.status).lineLimit(nil).font(.caption).foregroundStyle(.secondary)
    }
    private var sampleRate: Double { model.track(deck)?.analysis.sampleRate ?? 44100 }
    private var fileEnd: Double { Double(model.track(deck)?.analysis.frameCount ?? 0) }
    private var position: Double {
        min(fileEnd, max(0, editCursor ?? model.viewport[deck] ?? model.playbackSnapshot?[deck].sourceFrame ?? 0))
    }
    private func sectionBinding<T>(_ index: Int, _ key: WritableKeyPath<ArrangementSection, T>) -> Binding<T> {
        Binding(
            get: { draft!.sections[index][keyPath: key] },
            set: {
                draft?.sections[index][keyPath: key] = $0
                draft?.sections[index].locked = true
            })
    }
    private func landmark(_ id: UUID) -> ArrangementLandmark? {
        draft?.landmarks.first { $0.id == id }
    }
    private func updateLandmark(_ id: UUID, _ update: (inout ArrangementLandmark) -> Void) {
        guard validLoad, var value = draft, let index = value.landmarks.firstIndex(where: { $0.id == id })
        else { return }
        update(&value.landmarks[index])
        value.landmarks[index].locked = true
        draft = value
    }
    private func landmarkBinding<T>(_ mark: ArrangementLandmark, _ key: WritableKeyPath<ArrangementLandmark, T>) -> Binding<T> {
        Binding(
            get: { (landmark(mark.id) ?? mark)[keyPath: key] },
            set: { value in updateLandmark(mark.id) { $0[keyPath: key] = value } })
    }
    private func roleBinding(_ index: Int) -> Binding<ArrangementRole> {
        Binding(
            get: { draft!.sections[index].role },
            set: { role in
                guard let old = draft?.sections[index] else { return }
                if old.name.isEmpty || old.name.hasPrefix("SECTION ") || old.name == old.role.label {
                    draft?.sections[index].name = role.label
                }
                draft?.sections[index].role = role
                draft?.sections[index].labelConfidence = 1
                draft?.sections[index].locked = true
            })
    }
    private func boundaryBinding(_ index: Int) -> Binding<Double> {
        Binding(
            get: { draft!.sections[index].start / sampleRate },
            set: { seconds in
                let frame = seconds * sampleRate
                guard let value = draft, frame.isFinite, frame > value.sections[index - 1].start,
                    frame < value.sections[index].end
                else { return }
                draft?.sections[index].start = frame
                draft?.sections[index - 1].end = frame
                draft?.sections[index].locked = true
                draft?.sections[index - 1].locked = true
            })
    }
    private func landmarkTime(_ mark: ArrangementLandmark, end: Bool = false) -> Binding<Double> {
        Binding(
            get: {
                let current = landmark(mark.id) ?? mark
                let displayed = model.displayedLandmark(current, deck: deck) ?? current
                return (end ? displayed.end ?? 0 : displayed.frame) / sampleRate
            },
            set: { seconds in
                let frame = seconds * sampleRate
                guard frame.isFinite, frame >= 0, frame <= fileEnd else { return }
                updateLandmark(mark.id) {
                    $0 = model.displayedLandmark($0, deck: deck) ?? $0
                    if end { $0.end = frame } else { $0.frame = frame }
                }
            })
    }
    private func addLandmark() {
        draft?.landmarks.append(.init(frame: position, name: "New landmark", state: .accepted, locked: true))
    }

    private func splitSection() {
        guard let value = draft, let i = value.sections.firstIndex(where: { position > $0.start && position < $0.end })
        else { return }
        var next = value.sections[i]
        next.id = UUID()
        next.start = position
        next.name = "New section"
        next.locked = true
        draft?.sections[i].end = position
        draft?.sections[i].locked = true
        draft?.sections.insert(next, at: i + 1)
    }
}

@MainActor private struct ArrangementEditorWaveform: View {
    @Bindable var model: ReplicaModel
    let deck: DeckID
    let track: Track
    let draft: TrackArrangement
    @Binding var cursor: Double
    @State private var detailCenter: Double?

    var body: some View {
        let end = Double(track.analysis.frameCount)
        let duration = track.analysis.duration
        let seconds = min(duration, model.waveformZoomSeconds(deck: deck))
        let center = detailCenter ?? cursor
        VStack(spacing: 2) {
            waveform(center: center, seconds: seconds, overview: false) { frame in
                if detailCenter == nil { detailCenter = center }
                cursor = frame
            }.frame(height: 84)
            waveform(center: end / 2, seconds: duration, overview: true) { frame in
                detailCenter = frame
                cursor = frame
            }.frame(height: 44)
        }.padding(.horizontal, 8).padding(.top, 4)
    }

    private func waveform(
        center: Double, seconds: Double, overview: Bool, select: @escaping (Double) -> Void
    ) -> some View {
        let span = max(1, seconds * track.analysis.sampleRate)
        let left = center - span / 2
        return GeometryReader { space in
            let width = max(1, space.size.width)
            let markerX = (cursor - left) / span * width
            let timing = overview ? nil : model.sectionColourTiming(deck: deck, track: track)
            WaveformView(
                track: track, grid: timing?.fixed, centerFrame: center,
                visibleSeconds: seconds, adaptiveMap: timing?.adaptive,
                sections: model.sectionColourRanges(deck: deck, track: track, draft: draft)
            ).equatable().overlay {
                ArrangementWaveformOverlay(
                    model: model, deck: deck, track: track, center: center, span: span, overview: overview,
                    editorDraft: draft)
            }.overlay(alignment: .leading) {
                Rectangle().fill(PerformancePalette.cyan).frame(width: 2)
                    .offset(x: max(0, min(width - 2, markerX)))
                    .allowsHitTesting(false)
            }.background(PerformancePalette.stage).clipped().contentShape(Rectangle()).gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    let fraction = min(1, max(0, value.location.x / width))
                    select(boundedFrame(left + fraction * span))
                }
            ).accessibilityLabel(overview ? "Track overview" : "Waveform detail")
                .accessibilityValue(
                    Text("\(cursor / track.analysis.sampleRate, format: .number.precision(.fractionLength(2))) s")
                )
                .accessibilityAdjustableAction { direction in
                    let step = span / (overview ? 20 : 32)
                    switch direction {
                    case .increment: select(boundedFrame(min(left + span, cursor + step)))
                    case .decrement: select(boundedFrame(max(left, cursor - step)))
                    @unknown default: break
                    }
                }
        }
    }

    private func boundedFrame(_ frame: Double) -> Double {
        min(max(0, Double(track.analysis.frameCount) - 1), max(0, frame))
    }
}
