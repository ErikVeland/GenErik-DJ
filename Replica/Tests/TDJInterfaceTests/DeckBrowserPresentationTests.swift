#if os(macOS)
    import AppKit
    import Observation
    import os
    import SwiftUI
    import Testing
    import Vision
    import TDJCore
    @testable import TDJInterface

    @MainActor private func presentationFixture() async throws -> (ReplicaModel, URL, Track) {
        var base = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { base.deleteLastPathComponent() }
        let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try WorkspaceStore(root: root)
        let analysis = try await AnalysisWorker.shared.waveformOnly(url: source)
        let track = try Track(
            title: "Presentation fixture", artist: "Fixture", mediaFilename: "clock.wav", analysis: analysis)
        try FileManager.default.copyItem(at: source, to: store.mediaDirectory.appendingPathComponent("clock.wav"))
        var library = LibrarySnapshot()
        library.tracks = [track]
        try store.save(library)
        let model = try ReplicaModel(
            root: root, playback: PlaybackController(offline: true), automaticTraktorSources: [])
        model.loaded[.a] = track.id
        model.loaded[.b] = track.id
        model.nativeMusic.closed = true
        try await model.prepareLoadedWaveforms()
        return (model, root, track)
    }

    @MainActor private final class SongRequestLog {
        let version = UUID()
        var bodyCount = 0
        var started: [Int] = []
        var cancelled: [Int] = []
    }

    @MainActor private struct SongRequestHost: View {
        let model: ReplicaModel
        let log: SongRequestLog

        var body: some View {
            log.bodyCount += 1
            return Color.clear.modifier(LibrarySongRequest(request: {
                guard model.browserVisible else { return nil }
                return LibraryBrowserRequest(
                    revision: model.browserTrackRevision, version: log.version, catalogueVersion: 0, query: "",
                    sort: .title, category: .songs, group: nil, suggestionIDs: nil)
            }) { request in
                log.started.append(request.revision)
                do { try await Task.sleep(for: .seconds(10)) }
                catch is CancellationError { log.cancelled.append(request.revision) }
                catch { Issue.record("The song request failed.") }
            })
        }
    }

    @Test func inlineSectionEditorUsesCurrentHeightOnOpenAndKeepsItsSessionDuringResize() throws {
        var panel = SectionEditorPanelState()
        let load = UUID()
        panel.open(trackID: "track", loadID: load, height: 440, portrait: true, handleExtent: 44)
        let session = try #require(panel.session)
        #expect(panel.maximumExtent == 344)
        #expect(panel.extent == 260)
        #expect(panel.acceptsContentInput)

        panel.configure(height: 280, portrait: true, handleExtent: 44)
        #expect(panel.extent == 184)
        #expect(panel.session?.id == session.id)
        panel.configure(height: 440, portrait: true, handleExtent: 44)
        #expect(panel.extent == 260)

        panel.validate(trackID: "track", loadID: UUID())
        #expect(panel.session == nil)
        #expect(panel.extent == 0)
        panel.open(trackID: "replacement", loadID: UUID(), height: 296, portrait: false, handleExtent: 44)
        #expect(panel.maximumExtent == 200)
        #expect(panel.extent == 200)
        #expect(panel.acceptsContentInput)
    }

    @Test @MainActor func songRefreshReplacesTheRequestWithoutRebuildingItsParent() async throws {
        let (model, root) = try await browserFreezeFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        model.browserVisible = true
        let log = SongRequestLog()
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 80, height: 32),
                              styleMask: .borderless, backing: .buffered, defer: false)
        let host = NSHostingView(rootView: SongRequestHost(model: model, log: log))
        window.contentView = host
        defer { window.contentView = nil }
        let first = model.browserTrackRevision
        host.layoutSubtreeIfNeeded()
        for _ in 0..<100 where log.started.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        try #require(log.started == [first])
        let bodies = log.bodyCount

        var updated = model.library
        updated.tracks[0].title = "Updated song"
        model.adoptLibrary(updated.preparingTrackLookup())
        let second = model.browserTrackRevision
        host.layoutSubtreeIfNeeded()
        for _ in 0..<100 where log.started.count < 2 || log.cancelled.isEmpty {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(second != first)
        #expect(log.started == [first, second])
        #expect(log.cancelled == [first])

        model.browserVisible = false
        host.layoutSubtreeIfNeeded()
        for _ in 0..<100 where log.cancelled.count < 2 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(log.cancelled == [first, second])

        updated.tracks[0].title = "Latest song"
        model.adoptLibrary(updated.preparingTrackLookup())
        let latest = model.browserTrackRevision
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        #expect(log.started == [first, second])

        model.browserVisible = true
        host.layoutSubtreeIfNeeded()
        for _ in 0..<100 where log.started.count < 3 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(log.started == [first, second, latest])
        #expect(log.bodyCount == bodies)
        await model.finishForShutdown()
    }

    @Test @MainActor func libraryHighlightFollowsSelectionAndControllerRefresh() async throws {
        let (model, root) = try await browserFreezeFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = model.library.tracks[0].id
        let second = model.library.tracks[1].id
        let unrelated = OSAllocatedUnfairLock(initialState: 0)
        for index in 0..<148 {
            withObservationTracking {
                _ = LibraryRowBackground(model: model, id: "unrelated-\(index)").body
            } onChange: { unrelated.withLock { $0 += 1 } }
        }
        var changes: [String?] = []
        let view = HStack(spacing: 0) {
            LibraryRowBackground(model: model, id: first)
            LibraryRowBackground(model: model, id: second)
        }.frame(width: 80, height: 32).background(Color.black)
            .modifier(LibrarySelectionObserver(model: model) { changes.append(model.selectedTrackID) })
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 80, height: 32),
                              styleMask: .borderless, backing: .buffered, defer: false)
        let host = NSHostingView(rootView: view)
        window.contentView = host
        func highlighted() throws -> [Bool] {
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try [1, 3].map { column in
                let colour = try #require(bitmap.colorAt(x: bitmap.pixelsWide * column / 4, y: bitmap.pixelsHigh / 2)?
                    .usingColorSpace(.sRGB))
                return colour.greenComponent > colour.redComponent + 0.06
            }
        }
        model.showLibrary(fullyExpanded: true)
        #expect(try highlighted() == [false, false])
        model.selectedTrackID = first
        #expect(try highlighted() == [true, false])
        model.selectedTrackID = first
        #expect(changes == [first])
        model.selectedTrackID = second
        #expect(try highlighted() == [false, true])
        model.revealDeck(for: model.currentLibraryLoadPresentation(), deck: .a)
        #expect(try highlighted() == [false, false])
        #expect(changes == [first, second, nil])
        #expect(unrelated.withLock { $0 } == 0)
        window.contentView = nil
        await model.finishForShutdown()
    }

    @Test(arguments: [false, true]) @MainActor
    func savedSectionsLoadWithEitherDeckHeader(editing: Bool) async throws {
        let (model, root, track) = try await presentationFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        model.load(trackID: track.id, deck: .b)
        await model.playbackLoads?.value
        model.pressPlay(deck: .b)
        _ = model.playback.core.renderOffline(frames: 512)
        model.refreshPlayback()
        let peer = try #require(model.playback.core.snapshot()?.b)
        try #require(peer.phase == .playing)
        let end = Double(track.analysis.frameCount)
        let saved = TrackArrangement(
            sections: [.init(start: 0, end: end, role: .intro)], landmarks: [], musicalEnd: end, rhythmicEnd: nil)
        let cache = ArrangementCache(
            version: MusicalStructureAnalyzer.version, content: track.analysis.contentSHA256,
            configuration: track.analysis.configurationID, context: .init(track: track), arrangement: saved,
            automaticCues: SectionCueAllocator.allocate(sections: saved.sections, existing: [:], alreadyPrepared: false))
        try cache.write(to: model.arrangementURL(track.id))
        let manual = PerformanceCue(frame: 1234)
        model.performance.cues[track.id] = [3: manual]
        if editing { model.toggleGridEditing(deck: .a) }
        try #require(model.arrangements[track] == nil)
        model.nativeMusic.closed = false

        let view = DeckView(model: model, deck: .a, panels: DeckPanelPresentation())
        let host = NSHostingView(rootView: view.frame(width: 1000, height: 320))
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 320)
        let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.frame = bounds
        host.layoutSubtreeIfNeeded()
        let deadline = ContinuousClock.now + .seconds(1)
        while model.arrangements[track] == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(model.editing.contains(.a) == editing)
        #expect(model.arrangements[track] == saved)
        #expect(model.performance.cues[track.id]?[0]?.frame == 0)
        #expect(model.performance.cues[track.id]?[3] == manual)
        #expect(model.playback.core.snapshot()?.b.generation == peer.generation)
        #expect(model.playback.core.snapshot()?.b.phase == .playing)
        window.contentView = nil
        await model.finishForShutdown()
    }

    @Test @MainActor func liveLibraryDismissalRestoresBothDeckHeaders() async throws {
        let (model, root, track) = try await presentationFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        model.load(trackID: track.id, deck: .b)
        await model.playbackLoads?.value
        model.pressPlay(deck: .b)
        _ = model.playback.core.renderOffline(frames: 512)
        model.refreshPlayback()
        let before = try #require(model.playback.core.snapshot()?.b)
        try #require(before.phase == .playing && model.controlDisplay[.b].phase.active)

        let size = CGSize(width: 1112, height: 774)
        var view = ReplicaView(model: model)
        view.usesTabletPanelPolicy = true
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let toolbarHeight = 60.0
        let largeHandles = UserDefaults.standard.bool(forKey: DeckToolSettings.largePanelHandles)
        let handle = max(22, PanelHandleMetrics(expanded: largeHandles).extent)
        let dock = PerformanceDockGeometry(width: size.width, height: size.height - toolbarHeight - handle)
        func titleRows(dockVisible: Bool) throws -> [CGFloat] {
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            for button in [dock.aButtons[0], dock.bButtons[0]] {
                try checkDeckGlyph(
                    Text("FX").font(.system(size: 22, weight: .heavy)), name: "Dock FX",
                    in: bitmap, width: size.width,
                    center: CGPoint(x: button.midX, y: toolbarHeight + button.midY), visible: dockVisible)
            }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.minimumTextHeight = 0.005
            try VNImageRequestHandler(cgImage: try #require(bitmap.cgImage), options: [:]).perform([request])
            return (request.results ?? []).compactMap { result in
                guard let text = result.topCandidates(1).first?.string,
                    text.localizedCaseInsensitiveContains(track.title) else { return nil }
                return result.boundingBox.midY * size.height
            }.sorted()
        }
        let closed = try titleRows(dockVisible: true)
        try #require(closed.count == 2)
        #expect(closed[1] - closed[0] > size.height / 3)
        model.showLibrary(fullyExpanded: true)
        let presentation = try #require(model.currentLibraryLoadPresentation())
        #expect(try titleRows(dockVisible: false) != closed)
        model.revealDeck(for: presentation, deck: .a)
        let restored = try titleRows(dockVisible: true)
        #expect(!model.browserVisible)
        #expect(restored.count == 2)
        for (old, new) in zip(closed, restored) { #expect(abs(old - new) < 2) }
        let after = try #require(model.playback.core.snapshot()?.b)
        #expect(after.phase == .playing && after.generation == before.generation)
        // The offline clock advances only when the test renders another block.
        #expect(after.sourceFrame == before.sourceFrame)
        window.contentView = nil
        await model.finishForShutdown()
    }

    @Test @MainActor func deckFlagIsTheOnlyWayToShowSavedHotcues() async throws {
        let (model, root, track) = try await presentationFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let legacyKey = "deckTools.hotcuePads"
        let previous = UserDefaults.standard.object(forKey: legacyKey)
        defer { UserDefaults.standard.set(previous, forKey: legacyKey) }
        UserDefaults.standard.set(true, forKey: legacyKey)
        let frame = track.analysis.sampleRate
        let cue = PerformanceCue(frame: frame, sectionName: "Cue fixture", sectionColour: 0xFF00FF)
        model.performance.cues[track.id] = [0: cue]
        model.viewport[.a] = frame
        model.viewport[.b] = frame
        let panels = DeckPanelPresentation()
        panels.configure(width: 1004, portrait: false, handleExtent: 12)
        panels.setTrackAvailable(true)

        func cuePixels(_ deck: DeckID) throws -> Int {
            let renderer = ImageRenderer(
                content: DeckView(model: model, deck: deck, panels: panels).frame(width: 1004, height: 344)
                    .environment(\.colorScheme, .dark))
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            var count = 0
            for y in stride(from: 0, to: bitmap.pixelsHigh, by: 4) {
                for x in stride(from: 0, to: bitmap.pixelsWide, by: 4) {
                    if let colour = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                        colour.redComponent > 0.5, colour.greenComponent < 0.15, colour.blueComponent > 0.5
                    {
                        count += 1
                    }
                }
            }
            return count
        }

        #expect(try cuePixels(.a) == 0)
        model.toggleHotcuePads(deck: .a)
        #expect(try cuePixels(.a) > 0)
        #expect(try cuePixels(.b) == 0)
        model.toggleHotcuePads(deck: .a)
        #expect(try cuePixels(.a) == 0)
        #expect(model.performance.cues[track.id]?[0] == cue)
        await model.finishForShutdown()
    }

    @Test(arguments: [CGSize(width: 1112, height: 774), CGSize(width: 834, height: 1052)]) @MainActor
    func minimisedBrowserKeepsBothDecksAndOptionalControlsVisible(size: CGSize) async throws {
        let (model, root, _) = try await presentationFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let keys = [
            DeckToolSettings.cueButton, DeckToolSettings.headphoneButton, DeckToolSettings.tempoFader,
            DeckToolSettings.largePanelHandles,
        ]
        let previous = keys.map { UserDefaults.standard.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, previous) {
                if let value {
                    UserDefaults.standard.set(value, forKey: key)
                } else {
                    UserDefaults.standard.removeObject(forKey: key)
                }
            }
        }
        for key in keys {
            UserDefaults.standard.set(key != DeckToolSettings.largePanelHandles, forKey: key)
        }
        model.toggleHotcuePads(deck: .a)
        model.toggleHotcuePads(deck: .b)
        model.browserVisible = true
        let host = NSHostingView(rootView: ReplicaView(model: model).frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(800))
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.minimumTextHeight = 0.005
        try VNImageRequestHandler(cgImage: try #require(bitmap.cgImage), options: [:]).perform([request])
        let labels = request.results?.compactMap { $0.topCandidates(1).first?.string.uppercased() } ?? []
        #expect(model.browserVisible)
        let deckHeight = AdaptivePerformanceLayout.minimumCompactDeckHeight
        let inset = AdaptiveDeckGeometry.inset
        let layout = AdaptiveDeckGeometry(height: deckHeight - 2 * inset, hotcues: true, compactControls: true)
        let firstY = 60 + deckHeight - inset - layout.footerHeight - layout.hotcueHeight - 24
        let divider = max(22, PanelHandleMetrics(expanded: false).extent)
        for (deck, y) in [(DeckID.a, firstY), (.b, firstY + deckHeight + divider)] {
            try checkDeckGlyph(
                Image(systemName: "slider.horizontal.3").font(.system(size: 13, weight: .semibold)),
                name: "Utility strip for deck \(deck.rawValue)", in: bitmap, width: size.width,
                center: CGPoint(x: 6 + inset + 22, y: y))
        }
        #expect(labels.filter { $0.contains("PRESENTATION FIXTURE") }.count >= 2)
        #expect(labels.filter { $0.contains("0:00") }.count >= 2)
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["DECK_RENDER_OUTPUT"] ?? root.path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try bitmap.representation(using: .png, properties: [:])!.write(
            to: folder.appendingPathComponent("browser-\(Int(size.width)).png"))
        window.contentView = nil
        await model.finishForShutdown()
    }

    @Test @MainActor func mixingHintsCanHideTheSectionLabel() async throws {
        let (model, root, track) = try await presentationFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let key = "interface.mixingHints"
        let previous = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(previous, forKey: key) }
        model.arrangements[track] = TrackArrangement(
            sections: [.init(start: 0, end: Double(track.analysis.frameCount), role: .intro)],
            landmarks: [], musicalEnd: Double(track.analysis.frameCount), rhythmicEnd: nil)

        model.gridDraft[.a] = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: track.analysis.sampleRate)
        model.refreshPlayback()
        let header = try #require(model.controlDisplay[.a].arrangementHeader)
        try #require(header.label == "Intro" && header.next?.label == "Music end")

        func readHeader(width: Double) throws -> String {
            let view = ArrangementDeckStrip(
                model: model, deck: .a, rowHeight: 14, showsEditorButton: false, inHeader: true
            ).frame(width: width, height: 32).background(.black).environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 4
            let image = try #require(renderer.cgImage)
            if let output = ProcessInfo.processInfo.environment["DECK_RENDER_OUTPUT"] {
                let folder = URL(fileURLWithPath: output)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let bitmap = NSBitmapImageRep(cgImage: image)
                try bitmap.representation(using: .png, properties: [:])?.write(
                    to: folder.appendingPathComponent("hints-\(Int(width)).png"))
            }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            return request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ").uppercased() ?? ""
        }

        UserDefaults.standard.removeObject(forKey: key)
        let wide = try readHeader(width: 320)
        #expect(wide.contains("INTRO") && wide.contains("MUSIC END"))
        let narrow = try readHeader(width: 144)
        #expect(!narrow.contains("INTRO") && narrow.contains("MUSIC END"))
        UserDefaults.standard.set(false, forKey: key)
        let hidden = try readHeader(width: 320)
        #expect(!hidden.contains("INTRO") && !hidden.contains("MUSIC END"))
        UserDefaults.standard.set(true, forKey: key)
        #expect(try readHeader(width: 320) == wide)
        #expect(model.arrangements[track]?.sections.first?.role == .intro)
        await model.finishForShutdown()
    }

    @Test @MainActor func sectionWaveformColoursHaveAnExplicitFrequencyAlternativeAndKeepTheHeader() async throws {
        let (model, root, track) = try await presentationFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let key = DeckToolSettings.sectionWaveformColours
        let previous = UserDefaults.standard.object(forKey: key)
        defer {
            if let previous {
                UserDefaults.standard.set(previous, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        let frames = Double(track.analysis.frameCount)
        model.arrangements[track] = TrackArrangement(
            sections: [
                ArrangementSection(start: 0, end: frames / 2, role: .verse),
                ArrangementSection(start: frames / 2, end: frames, role: .chorus),
            ], landmarks: [], musicalEnd: frames, rhythmicEnd: frames)
        #expect(model.sectionColourRanges(deck: .a, track: track).isEmpty)
        model.gridDraft[.a] = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: track.analysis.sampleRate)
        try #require(model.sectionColourRanges(deck: .a, track: track).count == 2)
        model.viewport[.a] = frames / 2
        model.refreshPlayback()
        let analysis = try #require(model.track(.a)?.analysis)
        let indexes = [WaveformIndexKey(analysis): WaveformRangeIndex(analysis.waveform)]
        let panels = DeckPanelPresentation()
        panels.configure(width: 1004, portrait: false, handleExtent: 12)
        panels.setTrackAvailable(true)
        func isChorus(_ pixel: NSColor) -> Bool {
            pixel.redComponent > 0.3 && pixel.redComponent > pixel.greenComponent * 1.35
                && pixel.blueComponent > pixel.greenComponent * 1.20
        }
        var counts: [Int] = []
        for mode in ["default", "frequency", "sections"] {
            if mode == "default" {
                UserDefaults.standard.removeObject(forKey: key)
            } else {
                UserDefaults.standard.set(mode == "sections", forKey: key)
            }
            let renderer = ImageRenderer(
                content: DeckView(model: model, deck: .a, panels: panels).frame(width: 1004, height: 344).environment(
                    \.colorScheme, .dark
                ).environment(\.snapshotWaveformIndexes, indexes))
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            var chorusPixels = 0
            for y in stride(from: 70, to: 240, by: 3) {
                for x in stride(from: 520, to: 930, by: 3) {
                    if let colour = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), isChorus(colour) {
                        chorusPixels += 1
                    }
                }
            }
            counts.append(chorusPixels)
            let header = try #require(bitmap.colorAt(x: 750, y: 5)?.usingColorSpace(.deviceRGB))
            #expect(isChorus(header))
            let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["DECK_RENDER_OUTPUT"] ?? root.path)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try bitmap.representation(using: .png, properties: [:])!.write(
                to: folder.appendingPathComponent("waveform-\(mode).png"))
        }
        #expect(counts[0] > 10 && counts[1] == 0)
        #expect(counts[2] > 10)
        await model.finishForShutdown()
    }
#endif
