#if os(macOS)
    import Vision
    import AppKit
    import QuartzCore
    import SwiftUI
    import Testing
    import TDJCore
    @testable import TDJInterface

    // Allow a one-point shift for pixel alignment.
    @MainActor func checkDeckGlyph(
        _ glyph: some View, name: String, in bitmap: NSBitmapImageRep, width: CGFloat,
        center: CGPoint, visible: Bool = true
    ) throws {
        let scale = CGFloat(bitmap.pixelsWide) / width
        let tolerance = Int(ceil(scale))
        let renderer = ImageRenderer(content: glyph
            .foregroundStyle(.white).frame(width: 32, height: 32))
        renderer.scale = scale
        let mask = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let left = Int((center.x * scale).rounded()) - mask.pixelsWide / 2
        let top = Int((center.y * scale).rounded()) - mask.pixelsHigh / 2
        try #require(left >= 0 && top >= 0 && left + mask.pixelsWide <= bitmap.pixelsWide)
        try #require(top + mask.pixelsHigh <= bitmap.pixelsHigh)
        let stride = mask.pixelsWide + 2 * tolerance
        var expected = Set<Int>()
        var actual = Set<Int>()
        for row in 0..<mask.pixelsHigh {
            for col in 0..<mask.pixelsWide {
                let key = row * stride + col
                if let ink = mask.colorAt(x: col, y: row), ink.alphaComponent > 0.5 { expected.insert(key) }
                if let pixel = bitmap.colorAt(x: left + col, y: top + row)?.usingColorSpace(.sRGB),
                    pixel.blueComponent > 0.38 { actual.insert(key) }
            }
        }
        try #require(!expected.isEmpty)
        var best = 0
        for dy in -tolerance...tolerance {
            for dx in -tolerance...tolerance {
                let offset = dy * stride + dx
                let overlap = expected.reduce(0) { $0 + (actual.contains($1 + offset) ? 1 : 0) }
                best = max(best, overlap)
            }
        }
        let score = 2 * Double(best) / Double(expected.count + actual.count)
        #expect((score >= 0.80) == visible, "Check \(name) at \(center). Overlap score \(score)")
    }

    @MainActor private func checkDeckControls(
        _ bitmap: NSBitmapImageRep, width: CGFloat, height: CGFloat, visible: Bool
    ) throws {
        let layout = AdaptiveDeckGeometry(
            height: height - 2 * AdaptiveDeckGeometry.inset, hotcues: true, compactControls: true)
        let centerY = height - AdaptiveDeckGeometry.inset - layout.footerHeight - layout.hotcueHeight - 24
        @MainActor func check(_ glyph: some View, x: CGFloat, name: String) throws {
            try checkDeckGlyph(
                glyph.font(.system(size: 16, weight: .semibold)), name: name, in: bitmap, width: width,
                center: CGPoint(x: x, y: centerY), visible: visible)
        }
        try check(Image(systemName: "arrow.right.to.line"), x: 78, name: "Flux")
        try check(Image(systemName: "snowflake"), x: 128, name: "Freeze")
        try check(Image(systemName: "flag.fill"), x: 178, name: "Hotcues")
        try check(Image(systemName: "minus"), x: 228, name: "Halve loop length")
        try check(Text("4").monospacedDigit(), x: 278, name: "Loop length")
        try check(Image(systemName: "plus"), x: 328, name: "Double loop length")
    }

    @Test @MainActor func dockLoadingRotationHonoursReduceMotion() throws {
        let size = CGSize(width: DockLoadRing.diameter, height: DockLoadRing.diameter)
        let rotating = DockLoadRing(rotates: true)
        let layer = rotating.makeCoordinator()
        let arc = try #require(layer.path)
        #expect(layer.bounds.size == size)
        #expect(abs(arc.currentPoint.x - size.width / 2) < 0.01 && abs(arc.currentPoint.y - (size.height - 1)) < 0.01)
        let key = DockLoadRing.rotationKey
        rotating.update(layer, displayScale: 2)
        let rotation = try #require(layer.animation(forKey: key) as? CABasicAnimation)
        #expect(rotation.fromValue as? Double == 0 && rotation.toValue as? Double == -2 * .pi)
        #expect(rotation.duration == 1 && rotation.repeatCount == .greatestFiniteMagnitude)

        DockLoadRing(rotates: false).update(layer, displayScale: 2)
        #expect(layer.animation(forKey: key) == nil && CATransform3DIsIdentity(layer.transform))
        rotating.update(layer, displayScale: 2)
        #expect(layer.animationKeys() == [key])
    }

    @Test @MainActor func dockShowsLoadingAroundPlayOnThePreparingDeckOnly() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
        let size = CGSize(width: PerformanceDockGeometry.dockWidth, height: PerformanceDockGeometry.minimumHeight)
        let geometry = PerformanceDockGeometry(width: 1112, height: size.height)
        let view = PerformanceDock(
            model: model, panelsA: DeckPanelPresentation(), panelsB: DeckPanelPresentation(), geometry: geometry
        ).frame(width: size.width, height: size.height).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        func ringLayers(in view: NSView) -> [CAShapeLayer] {
            if let ring = view.layer as? CAShapeLayer { return [ring] }
            return view.subviews.flatMap { ringLayers(in: $0) }
        }
        host.layoutSubtreeIfNeeded()
        let idleLayers = Set(ringLayers(in: host).map(ObjectIdentifier.init))
        try #require(idleLayers.count == 2)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        func check(_ preparing: Set<DeckID>) throws {
            host.layoutSubtreeIfNeeded()
            let rings = ringLayers(in: host)
            #expect(Set(rings.map(ObjectIdentifier.init)) == idleLayers)
            let rotating = rings.filter { $0.animation(forKey: DockLoadRing.rotationKey) != nil }
            #expect(rotating.count == (reduceMotion ? 0 : preparing.count))
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            if let output = ProcessInfo.processInfo.environment["DECK_RENDER_OUTPUT"] {
                let folder = URL(fileURLWithPath: output, isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let data = try #require(bitmap.representation(using: .png, properties: [:]))
                try data.write(to: folder.appendingPathComponent("dock-loading-\(preparing.count).png"))
            }
            let scale = CGFloat(bitmap.pixelsWide) / size.width
            for (deck, button) in [(DeckID.a, geometry.aButtons[3]), (.b, geometry.bButtons[3])] {
                var ring = 0, play = 0
                for y in -20...20 {
                    for x in -20...20 {
                        let pixel = try #require(bitmap.colorAt(
                            x: Int((size.width / 2 + CGFloat(x)) * scale),
                            y: Int((button.midY + CGFloat(y)) * scale))?.usingColorSpace(.sRGB))
                        let radius = hypot(Double(x), Double(y))
                        if pixel.blueComponent - pixel.redComponent > 0.2 {
                            ring += 1
                            #expect(radius > 14 && radius < 21)
                        } else if radius < 13 && pixel.blueComponent > 0.45 {
                            play += 1
                        }
                    }
                }
                if preparing.contains(deck) {
                    #expect(ring > 50)
                    #expect(play > 60)
                } else {
                    #expect(ring == 0)
                }
            }
        }
        model.preparingNativeMusic = [.a]
        try check([.a])
        model.preparingPlayback = [.a, .b]
        model.preparingNativeMusic = []
        try check([.a, .b])
        model.preparingPlayback = []
        try check([])
        await model.finishForShutdown()
    }

    @Test(arguments: [DeckID.a, .b]) @MainActor
    func pendingDeckShowsOneArtistAndIdentifiesLongMixes(deck: DeckID) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
        let panels = DeckPanelPresentation()
        panels.configure(width: 1004, portrait: false, handleExtent: 12)
        func header(artist: String, duration: Double) throws -> NSBitmapImageRep {
            model.pendingNativeSelection[deck] = .init(
                source: .init(platform: .iosMusic, persistentID: "preview"), title: "Opening", artist: artist,
                duration: duration, assetURL: nil, availability: .available)
            let view = DeckView(model: model, deck: deck, panels: panels, sharedPreviewStripHeight: 36)
                .frame(width: 1004, height: 344).environment(\.colorScheme, .dark)
            let image = try #require(ImageRenderer(content: view).cgImage)
            let bitmap = NSBitmapImageRep(cgImage: try #require(image.cropping(to: .init(x: 52, y: 4, width: 420, height: 44))))
            if let output = ProcessInfo.processInfo.environment["DECK_RENDER_OUTPUT"] {
                let folder = URL(fileURLWithPath: output)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try bitmap.representation(using: .png, properties: [:])?.write(
                    to: folder.appendingPathComponent("pending-\(deck.rawValue)-\(artist)-\(Int(duration)).png"))
            }
            return bitmap
        }
        let short = try header(artist: "Music", duration: NativeAnalysisPlan.mixThresholdSeconds)
        let other = try header(artist: "Sound", duration: NativeAnalysisPlan.mixThresholdSeconds)
        let mix = try header(artist: "Music", duration: 3884)
        var differences = [0, 0]
        var badge = [0, 0]
        for y in 0..<44 {
            for x in 0..<420 {
                if short.colorAt(x: x, y: y) != other.colorAt(x: x, y: y) { differences[y / 22] += 1 }
                for (index, image) in [short, mix].enumerated() {
                    if let p = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                        p.greenComponent > 0.75, p.blueComponent > p.redComponent + 0.25 {
                        badge[index] += 1
                    }
                }
            }
        }
        #expect(differences[0] > 0)
        #expect(differences[1] == 0)
        #expect(badge[0] == 0)
        #expect(badge[1] > 20)
        await model.finishForShutdown()
    }

    @Test(arguments: [DeckID.a, .b]) @MainActor
    func emptyDeckKeepsItsWaveformSpaceWhenHotcuesAreEnabled(deck: DeckID) async throws {
        let (model, root, _) = try await loadPlayheadFixture(prepared: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try #require(model.track(deck) == nil && model.pendingNativeSelection[deck] == nil)
        let width = 1004.0, height = 344.0
        let panels = DeckPanelPresentation()
        panels.configure(width: width, portrait: false, handleExtent: 12)
        let inset = AdaptiveDeckGeometry.inset
        let layout = AdaptiveDeckGeometry(height: height - 2 * inset, previewStripHeight: 36)
        let area = CGRect(x: inset, y: inset + layout.headerHeight, width: width - 2 * inset, height: layout.waveformHeight)
        func waveform() throws -> Data {
            let view = DeckView(model: model, deck: deck, panels: panels, sharedPreviewStripHeight: 36)
                .frame(width: width, height: height).environment(\.colorScheme, .dark)
            let image = try #require(ImageRenderer(content: view).cgImage)
            let region = try #require(image.cropping(to: area))
            return try #require(NSBitmapImageRep(cgImage: region).representation(using: .png, properties: [:]))
        }
        let before = try waveform()
        model.toggleHotcuePads(deck: deck)
        try #require(model.hotcuePadsVisible.contains(deck))
        let after = try waveform()
        #expect(before == after)
        await model.finishForShutdown()
    }

    @Test(arguments: [DeckID.a, .b]) @MainActor
    func pendingHotcueRowCancelsContactsAndHidesEveryPad(deck: DeckID) async throws {
        let (model, root, track) = try await loadPlayheadFixture(prepared: true)
        defer { try? FileManager.default.removeItem(at: root) }
        model.load(trackID: track.id, deck: deck)
        await model.playbackLoads?.value
        let cues = Dictionary(uniqueKeysWithValues: (0..<8).map { slot in
            (slot, PerformanceCue(frame: Double(slot + 1) * 44100, sectionName: "Cue \(slot)"))
        })
        model.performance.cues[track.id] = cues
        let gate = TouchSurfaceInputGate()
        func row(_ ready: Bool) -> some View {
            HotcuePadRow(model: model, deck: deck).frame(width: 900, height: 56)
                .modifier(HotcuePadVisibility(ready: ready, input: gate)).background(Color.black)
        }
        let host = NSHostingView(rootView: row(true))
        let rect = CGRect(x: 0, y: 0, width: 900, height: 56)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        host.frame = rect
        func check(_ ready: Bool) async throws {
            host.rootView = row(ready)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
            host.layoutSubtreeIfNeeded()
            #expect(gate.isEnabled == ready)
            #expect(gate.registeredSurfaceCount == 8)
            let capture = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: capture)
            var visible = 0
            for x in 0..<capture.pixelsWide {
                let pixel = try #require(capture.colorAt(x: x, y: capture.pixelsHigh / 2)?.usingColorSpace(.sRGB))
                if max(pixel.redComponent, pixel.greenComponent, pixel.blueComponent) > 0.15 { visible += 1 }
            }
            if ready { #expect(visible > 0) } else { #expect(visible == 0) }
        }
        try await check(true)
        model.pressHotcuePad(slot: 2, deck: deck)
        try #require(model.hotcuePreviewContacts[deck]?.slot == 2)
        let held = gate.register { model.finishHotcuePad(slot: 2, deck: deck, cancelled: true) }
        model.pendingNativeSelection[deck] = .init(
            source: .init(platform: .iosMusic, persistentID: "replacement"), title: "New selection", artist: "",
            assetURL: model.store.mediaDirectory.appendingPathComponent(track.mediaFilename),
            availability: .available)
        host.rootView = row(false)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.hotcuePreviewContacts[deck] == nil)
        gate.unregister(held)
        try await check(false)
        model.pendingNativeSelection[deck] = nil
        try await check(true)
        #expect(model.performance.cues[track.id] == cues)
        await model.finishForShutdown()
    }

    @Test(arguments: [DeckID.a, .b]) @MainActor
    func pendingMusicOverviewWaitsForItsOwnWaveform(deck: DeckID) async throws {
        let (model, root, track) = try await loadPlayheadFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        model.load(trackID: track.id, deck: deck)
        await model.playbackLoads?.value
        await model.flushWaveforms()
        model.viewport[deck] = Double(track.analysis.frameCount) / 2
        model.previewing.insert(deck)
        try #require(model.waveformTrack(deck)?.analysis.waveform.isEmpty == false)
        let indexes = [WaveformIndexKey(track.analysis): WaveformRangeIndex(track.analysis.waveform)]
        let panels = DeckPanelPresentation()
        panels.configure(width: 1004, portrait: false, handleExtent: 12)
        func overviewInk() throws -> Int {
            let view = DeckView(model: model, deck: deck, panels: panels, sharedPreviewStripHeight: 36)
                .frame(width: 1004, height: 344).environment(\.colorScheme, .dark)
                .environment(\.snapshotWaveformIndexes, indexes)
            let bitmap = NSBitmapImageRep(cgImage: try #require(ImageRenderer(content: view).cgImage))
            var ink = 0
            // Sample the waveform between the two clocks.
            for y in 308..<332 {
                for x in stride(from: 180, to: 824, by: 3) {
                    if let p = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                        max(p.redComponent, p.greenComponent, p.blueComponent) > 0.4 { ink += 1 }
                }
            }
            return ink
        }
        let original = try overviewInk()
        try #require(original > 0)
        model.loadNativeMusic(.init(
            source: .init(platform: .iosMusic, persistentID: "new"), title: "New selection", artist: "",
            assetURL: model.store.mediaDirectory.appendingPathComponent(track.mediaFilename),
            availability: .available), deck: deck)
        try #require(model.pendingNativeSelection[deck] != nil && model.pendingNativeWaveforms[deck] == nil)
        let waiting = try overviewInk()
        #expect(waiting == 0)
        model.pendingNativeWaveforms[deck] = track
        let preview = try overviewInk()
        #expect(preview > 0)
        model.cancelNativeMusicLoad(deck: deck)
        #expect(try overviewInk() == original)
        await model.finishForShutdown()
    }

    @Test(arguments: [true, false]) @MainActor
    func pendingWaveformDrawsTheAcceptedAdaptiveGrid(showsPendingHeader: Bool) async throws {
        let (model, root, fixture) = try await loadPlayheadFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        var track = fixture
        let rate = track.analysis.sampleRate
        track.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate, downbeatOffset: 1)
        let adaptive = BeatGridMap(
            anchors: [.init(beat: 0, frame: 0), .init(beat: 1, frame: 0.4 * rate), .init(beat: 4, frame: 1.75 * rate)],
            sampleRate: rate, downbeatOffset: 1)
        try track.preparation.acceptAdaptive(adaptive, frameCount: track.analysis.frameCount)
        model.loaded[.a] = fixture.id
        if showsPendingHeader {
            model.pendingNativeSelection[.a] = .init(
                source: .init(platform: .iosMusic, persistentID: "pending-grid"), title: track.title, artist: "",
                assetURL: model.store.mediaDirectory.appendingPathComponent(track.mediaFilename), availability: .available)
        }
        let width = 1004.0, height = 344.0
        let inset = AdaptiveDeckGeometry.inset
        let panels = DeckPanelPresentation()
        panels.configure(width: width, portrait: false, handleExtent: 0)
        let layout = AdaptiveDeckGeometry(
            height: height - 2 * inset, hotcues: false, compactControls: true, previewStripHeight: 36)
        let panelWidth = UserDefaults.standard.bool(forKey: DeckToolSettings.tempoFader)
            ? width - DeckTempoFader.width - 4 : width
        let waveform = panels.geometry(width: panelWidth, height: layout.waveformHeight).waveform
        let span = model.waveformZoomSeconds(deck: .a)
        let y = Int(inset + layout.headerHeight + 5)

        func barVisible(at seconds: Double, in bitmap: NSBitmapImageRep) -> Bool {
            let x = Int((inset + waveform.minX + waveform.width * (0.5 + seconds / span)).rounded())
            return ((x - 1)...(x + 1)).contains { column in
                guard let pixel = bitmap.colorAt(x: column, y: y)?.usingColorSpace(.sRGB) else { return false }
                return pixel.greenComponent > 0.5
            }
        }
        func render(_ track: Track) throws -> NSBitmapImageRep {
            model.pendingNativeWaveforms[.a] = track
            let view = DeckView(
                model: model, deck: .a, panels: panels, showsSideHandles: false, sharedPreviewStripHeight: 36
            ).frame(width: width, height: height).environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        }

        let adaptiveImage = try render(track)
        #expect(barVisible(at: 0.4, in: adaptiveImage))
        #expect(!barVisible(at: 0.5, in: adaptiveImage))
        track.preparation.gridMode = .fixed
        let fixedImage = try render(track)
        #expect(!barVisible(at: 0.4, in: fixedImage))
        #expect(barVisible(at: 0.5, in: fixedImage))
        await model.finishForShutdown()
    }

    @Test(arguments: [true, false]) @MainActor
    func pendingOverviewKeepsItsOwnSectionTiming(adaptive: Bool) async throws {
        let (model, root, fixture) = try await loadPlayheadFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let bin = try JSONDecoder().decode(
            WaveformBin.self, from: Data(#"{"minimum":-0.8,"maximum":0.8,"rms":0.4}"#.utf8))
        var preview = fixture
        let rate = preview.analysis.sampleRate
        let frames = Double(preview.analysis.frameCount)
        preview.analysis = fixture.analysis.replacingWaveform(
            Array(repeating: bin, count: fixture.analysis.waveform.count))
        preview.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: rate)
        if adaptive {
            let map = BeatGridMap(anchors: [
                .init(beat: 0, frame: 0), .init(beat: 16, frame: 7.6 * rate), .init(beat: 32, frame: 15.7 * rate),
            ], sampleRate: rate)
            try preview.preparation.acceptAdaptive(map, frameCount: preview.analysis.frameCount)
        }
        let boundary = 8.2 * rate
        model.arrangements[preview] = TrackArrangement(
            sections: [.init(start: 0, end: boundary, role: .verse),
                       .init(start: boundary, end: frames, role: .chorus)], landmarks: [],
            musicalEnd: frames, rhythmicEnd: frames)
        model.loaded[.a] = fixture.id
        model.gridDraft[.a] = try BeatGrid(bpm: 120, anchorFrame: rate, sampleRate: rate)
        model.pendingNativeWaveforms[.a] = preview
        model.pendingNativeSelection[.a] = .init(
            source: .init(platform: .iosMusic, persistentID: "overview-timing"), title: preview.title, artist: "",
            assetURL: model.store.mediaDirectory.appendingPathComponent(preview.mediaFilename), availability: .available)
        let panels = DeckPanelPresentation()
        panels.configure(width: 1004, portrait: false, handleExtent: 0)
        let x = Int(4 + 996 * (adaptive ? 7.8 : 8.5) * rate / frames)
        let indexes = [WaveformIndexKey(preview): WaveformRangeIndex(preview.analysis.waveform)]
        func chorusSamples() throws -> Int {
            let view = DeckView(
                model: model, deck: .a, panels: panels, showsSideHandles: false, sharedPreviewStripHeight: 36
            ).frame(width: 1004, height: 344).environment(\.colorScheme, .dark)
                .environment(\.snapshotWaveformIndexes, indexes)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            return (308..<332).count { y in
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                return pixel.redComponent > 0.3 && pixel.redComponent > pixel.greenComponent * 1.35
                    && pixel.blueComponent > pixel.greenComponent * 1.20
            }
        }
        let before = try chorusSamples()
        try #require(before > 4)
        model.pendingNativeSelection[.a] = nil
        #expect(try chorusSamples() == before)
        await model.finishForShutdown()
    }

    @Test(arguments: [true, false]) @MainActor
    func pendingWaveformObeysColourPreference(showsPendingHeader: Bool) async throws {
        let (model, root, fixture) = try await loadPlayheadFixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let key = DeckToolSettings.sectionWaveformColours
        let suite = "PendingWaveform-" + root.lastPathComponent
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let bin = try JSONDecoder().decode(
            WaveformBin.self, from: Data(#"{"minimum":-0.8,"maximum":0.8,"rms":0.4}"#.utf8))
        var track = fixture
        track.analysis = fixture.analysis.replacingWaveform(Array(repeating: bin, count: fixture.analysis.waveform.count))
        track.preparation.grid = try BeatGrid(bpm: 120, anchorFrame: 0, sampleRate: track.analysis.sampleRate)
        let frames = Double(track.analysis.frameCount)
        model.arrangements[track] = TrackArrangement(
            sections: [.init(start: 0, end: frames, role: .chorus)], landmarks: [],
            musicalEnd: frames, rhythmicEnd: frames)
        model.loaded[.a] = fixture.id
        model.pendingNativeWaveforms[.a] = track
        if showsPendingHeader {
            model.pendingNativeSelection[.a] = .init(
                source: .init(platform: .iosMusic, persistentID: "pending-colours"), title: track.title, artist: "",
                assetURL: model.store.mediaDirectory.appendingPathComponent(track.mediaFilename), availability: .available)
        }

        let panels = DeckPanelPresentation()
        panels.configure(width: 1004, portrait: false, handleExtent: 0)
        for sectionColours in [true, false] {
            defaults.set(sectionColours, forKey: key)
            let view = DeckView(
                model: model, deck: .a, panels: panels, showsSideHandles: false, sharedPreviewStripHeight: 36
            ).frame(width: 1004, height: 344).environment(\.colorScheme, .dark)
                .defaultAppStorage(defaults)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            var visible = 0
            var chorus = 0
            for y in stride(from: 80, to: 235, by: 4) {
                for x in stride(from: 560, to: 880, by: 4) {
                    guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    if max(pixel.redComponent, pixel.greenComponent, pixel.blueComponent) > 0.3 { visible += 1 }
                    if pixel.redComponent > 0.3 && pixel.redComponent > pixel.greenComponent * 1.35
                        && pixel.blueComponent > pixel.greenComponent * 1.20
                    {
                        chorus += 1
                    }
                }
            }
            #expect(visible > 100)
            if sectionColours {
                #expect(chorus > 100)
            } else {
                #expect(chorus == 0)
            }
        }
        await model.finishForShutdown()
    }

    @Test(arguments: [DeckID.a, .b], [false, true]) @MainActor
    func pendingWaveformKeepsHotcueHeight(deck: DeckID, pads: Bool) async throws {
        var base = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { base.deleteLastPathComponent() }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
        let analysis = try await AnalysisWorker.shared.waveformOnly(url: source)
        let track = try Track(title: "Preview", mediaFilename: "clock.wav", analysis: analysis)
        let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
        if pads { model.toggleHotcuePads(deck: deck) }
        model.pendingNativeSelection[deck] = .init(
            source: .init(platform: .iosMusic, persistentID: "preview"), title: track.title, artist: "",
            assetURL: source, availability: .available)
        model.pendingNativeWaveforms[deck] = track
        let width = 1004.0, height = 344.0
        let panels = DeckPanelPresentation()
        panels.configure(width: width, portrait: false, handleExtent: 12)
        let view = DeckView(model: model, deck: deck, panels: panels, sharedPreviewStripHeight: 36)
            .frame(width: width, height: height).environment(\.colorScheme, .dark)
        let image = try #require(ImageRenderer(content: view).cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        let ready = AdaptiveDeckGeometry(
            height: height - 2 * AdaptiveDeckGeometry.inset, hotcues: pads, compactControls: true, previewStripHeight: 36)
        let top = Int(AdaptiveDeckGeometry.inset + ready.headerHeight)
        func red(_ x: Int, _ y: Int) -> Bool {
            guard let p = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
            return p.redComponent > 0.75 && p.greenComponent < 0.45 && p.blueComponent < 0.45
        }
        // The playhead spans the waveform. Its horizontal position depends on the optional tempo fader.
        let middle = image.width / 2
        let x = try #require(((middle - 60)...(middle + 4)).first { red($0, top + 10) && red($0, top + 40) })
        let end = try #require(((top + 10)..<image.height).first { !red(x, $0) })
        #expect(abs(Double(end - top) - ready.waveformHeight) <= 1)
        await model.finishForShutdown()
    }

    @Test(arguments: [DeckID.a, .b], [1004.0, 726]) @MainActor func deckControlsRenderInsideTheirAllocatedSpace(
        deck: DeckID, width: Double
    ) async throws {
        var base = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { base.deleteLastPathComponent() }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try WorkspaceStore(root: root)
        let source = base.appendingPathComponent("Analysis/Traktor-DJ-1x/fixtures/clock-a-120.wav")
        let analysis = try await AnalysisWorker.shared.waveformOnly(url: source)
        let track = try Track(
            title: "Control visibility", artist: "Fixture", mediaFilename: "clock.wav", analysis: analysis)
        var library = LibrarySnapshot()
        library.tracks = [track]
        try store.save(library)
        let model = try ReplicaModel(root: root, playback: PlaybackController(offline: true))
        model.loaded[deck] = track.id
        model.previewing.insert(deck)
        let keys = [
            DeckToolSettings.cueButton, DeckToolSettings.headphoneButton, DeckToolSettings.tempoFader,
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
        for key in keys { UserDefaults.standard.set(true, forKey: key) }
        model.toggleHotcuePads(deck: deck)
        let panels = DeckPanelPresentation()
        panels.configure(width: width, portrait: width < 800, handleExtent: 12)
        panels.setTrackAvailable(true)
        #expect(!panels.extraVisible)
        let folder = URL(
            fileURLWithPath: ProcessInfo.processInfo.environment["DECK_RENDER_OUTPUT"]
                ?? root.appendingPathComponent("renders").path
        ).appendingPathComponent("\(deck.rawValue)-\(Int(width))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for height in [240.0, 344] {
            let view = DeckView(model: model, deck: deck, panels: panels).frame(width: width, height: height)
                .environment(\.colorScheme, .dark)
            let host = NSHostingView(rootView: view)
            let window = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: width, height: height), styleMask: .borderless,
                backing: .buffered, defer: false)
            window.contentView = host
            host.frame = CGRect(x: 0, y: 0, width: width, height: height)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(100))
            if !panels.extraVisible { panels.toggleControls() }
            try await Task.sleep(for: .milliseconds(300))
            host.layoutSubtreeIfNeeded()
            let hosted = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: hosted)
            try hosted.representation(using: .png, properties: [:])!.write(
                to: folder.appendingPathComponent("hosted-\(Int(height)).png"))
            var firstBlueRow: Int?
            for y in 0..<min(88, hosted.pixelsHigh) where firstBlueRow == nil {
                for x in 0..<min(88, hosted.pixelsWide) {
                    if let pixel = hosted.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), pixel.blueComponent > 0.5,
                        pixel.blueComponent > pixel.redComponent * 1.4
                    {
                        firstBlueRow = y
                        break
                    }
                }
            }
            #expect(firstBlueRow != nil && firstBlueRow! < 40)
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.minimumTextHeight = 0.005
            try VNImageRequestHandler(cgImage: hosted.cgImage!, options: [:]).perform([request])
            let labels = request.results?.compactMap { $0.topCandidates(1).first?.string.uppercased() } ?? []
            let current = request.results?.first { $0.topCandidates(1).first?.string == "0:00" }
            let remaining = request.results?.first { $0.topCandidates(1).first?.string.contains("0:16") == true }
            #expect(current != nil)
            #expect(remaining != nil)
            if let current, let remaining {
                #expect(current.boundingBox.minX < 0.04 && current.boundingBox.maxY < 0.15)
                #expect(remaining.boundingBox.maxX > 0.96 && remaining.boundingBox.maxY < 0.15)
            }
            try checkDeckControls(hosted, width: width, height: height, visible: true)
            #expect(labels.contains("CUE"))
            window.contentView = nil
            panels.toggleControls()
            let renderer = ImageRenderer(content: view)
            renderer.scale = max(2, CGFloat(hosted.pixelsWide) / width)
            let image = try #require(renderer.cgImage)
            let hiddenRequest = VNRecognizeTextRequest()
            hiddenRequest.recognitionLevel = .accurate
            hiddenRequest.minimumTextHeight = 0.005
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([hiddenRequest])
            let hiddenCurrent = hiddenRequest.results?.first { $0.topCandidates(1).first?.string == "0:00" }
            let hiddenRemaining = hiddenRequest.results?.first {
                $0.topCandidates(1).first?.string.contains("0:16") == true
            }
            #expect(hiddenCurrent != nil && hiddenRemaining != nil)
            if let hiddenCurrent, let hiddenRemaining {
                #expect(hiddenCurrent.boundingBox.minX < 0.04 && hiddenCurrent.boundingBox.maxY < 0.15)
                #expect(hiddenRemaining.boundingBox.maxX > 0.96 && hiddenRemaining.boundingBox.maxY < 0.15)
            }
            let bitmap = NSBitmapImageRep(cgImage: image)
            try checkDeckControls(bitmap, width: width, height: height, visible: false)
            try bitmap.representation(using: .png, properties: [:])!.write(
                to: folder.appendingPathComponent("deck-\(Int(height)).png"))
        }
        let empty = ImageRenderer(
            content: DeckView(model: model, deck: deck == .a ? .b : .a, panels: DeckPanelPresentation()).frame(
                width: width, height: 344
            ).environment(\.colorScheme, .dark))
        let bitmap = NSBitmapImageRep(cgImage: try #require(empty.cgImage))
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("empty.png"))
        let emptyText = VNRecognizeTextRequest()
        emptyText.recognitionLevel = .accurate
        emptyText.minimumTextHeight = 0.005
        try VNImageRequestHandler(cgImage: try #require(empty.cgImage), options: [:]).perform([emptyText])
        let emptyLabels = emptyText.results?.compactMap { $0.topCandidates(1).first?.string.uppercased() } ?? []
        #expect(!emptyLabels.contains { $0.contains("FLUX") || $0.contains("CUES") || $0.contains("ACTIONS") })
        let background = try #require(bitmap.colorAt(x: 100, y: 162)?.usingColorSpace(.deviceRGB))
        #expect(background.redComponent == 0 && background.greenComponent == 0 && background.blueComponent == 0)
        let geometry = PerformanceDockGeometry(width: 1112, height: 720)
        let dock = NSHostingView(
            rootView: PerformanceDock(
                model: model, panelsA: panels, panelsB: DeckPanelPresentation(), geometry: geometry
            ).frame(width: 96, height: 720).environment(\.colorScheme, .dark))
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 96, height: 720), styleMask: .borderless, backing: .buffered,
            defer: false)
        window.contentView = dock
        dock.frame = CGRect(x: 0, y: 0, width: 96, height: 720)
        dock.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        let dockImage = try #require(dock.bitmapImageRepForCachingDisplay(in: dock.bounds))
        dock.cacheDisplay(in: dock.bounds, to: dockImage)
        try dockImage.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("dock.png"))
        window.contentView = nil
        await model.finishForShutdown()
    }

#endif
