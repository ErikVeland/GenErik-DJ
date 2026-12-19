import SwiftUI
import TDJCore
import TDJInterface
import UIKit

@main struct GenErikDJApp: App {
    private let model: ReplicaModel?
    private let startupError: String?
    @Environment(\.scenePhase) private var scenePhase
    private static let replay = Bundle.main.object(forInfoDictionaryKey: "GenErikDeveloperAccess") as? String == "YES"
        && ProcessInfo.processInfo.arguments.contains("--silent-load-check")

    init() {
        if Self.replay {
            model = nil
            startupError = nil
            return
        }
        let root = URL.documentsDirectory.appendingPathComponent("GenErikDJ-Development", isDirectory: true)
        // A collection export placed in the app's Documents (Files › On My iPad) imports automatically.
        // It is only read; the original stays where it is.
        let inbox = ["collection.nml.gz", "collection.nml"].map { URL.documentsDirectory.appendingPathComponent($0) }
        var recoveryMessage: String?
        do {
            let store = try WorkspaceStore(root: root)
            do { try CloudPreparationRecovery.applyPending(store: store) }
            catch {
                if FileManager.default.fileExists(atPath: CloudPreparationRecovery.requestURL(store).path) { throw error }
                recoveryMessage = error.localizedDescription
            }
            model = try ReplicaModel(
                root: root, discoverSyncedTraktor: true, automaticTraktorSources: inbox,
                deferWorkspaceLoad: UIDevice.current.userInterfaceIdiom == .pad)
            startupError = nil
            if let recoveryMessage { model?.cloudStatus = recoveryMessage }
        } catch {
            model = nil
            startupError = "Cannot open the workspace. Saved preparation is retained. \(error.localizedDescription)"
        }
        #if S4_MK3_DRIVERKIT
            model?.useS4MK3DriverKit(DirectS4MK3Client())
        #endif
        if let model { ReplicaLifecycle.configureBackgroundLibraryAnalysis(model) }
    }
    var body: some Scene {
        WindowGroup {
            ZStack {
                Color("LaunchBackground").ignoresSafeArea()
                if Self.replay {
                    SilentLoadCheck()
                } else if let model {
                    ReplicaView(model: model)
                        .onChange(of: scenePhase == .active && model.analysisIsRunning, initial: true) { _, analyzing in
                            updateIdleTimer(whileAnalyzing: analyzing)
                        }
                        .onReceive(
                            NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)
                                .receive(on: RunLoop.main)
                        ) { _ in
                            updateIdleTimer(whileAnalyzing: scenePhase == .active && model.analysisIsRunning)
                        }
                        .onDisappear { updateIdleTimer(whileAnalyzing: false) }
                } else {
                    Text(startupError ?? "Cannot open the workspace. Saved preparation is retained.")
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    private func updateIdleTimer(whileAnalyzing analyzing: Bool) {
        guard analyzing else {
            UIApplication.shared.isIdleTimerDisabled = false
            return
        }
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        let state = device.batteryState
        UIApplication.shared.isIdleTimerDisabled = state == .charging || state == .full
    }
}

@MainActor private struct SilentLoadCheck: View {
    @State private var model: ReplicaModel?
    @State private var status = "Preparing silent playback"
    @State private var running = true

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if let model {
                ReplicaView(model: model).disabled(true).allowsHitTesting(false)
            }
            Text(status).font(.caption).padding(8).background(.regularMaterial)
        }.task { await run() }
    }

    private func run() async {
        guard running else { return }
        running = false
        let idle = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = idle }
        let directory = URL.documentsDirectory.appendingPathComponent("LoadChecks/" + UUID().uuidString)
        let args = ProcessInfo.processInfo.arguments
        let ids = args.filter { $0.hasPrefix("--music-id=") }.map { String($0.dropFirst("--music-id=".count)) }
        do {
            if args.contains("--analysis-audit") {
                status = "Checking saved analysis"
                let root = URL.documentsDirectory.appendingPathComponent("GenErikDJ-Development")
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let catalog = try await LocalMusicLibrary().catalog()
                try await Task.detached(priority: .utility) {
                    try await DeviceAnalysisAudit.run(root: root, catalog: catalog, output: directory)
                }.value
                status = "Analysis check finished"
                try status.write(to: directory.appendingPathComponent("outcome.txt"), atomically: true, encoding: .utf8)
                return
            }
            guard ids.count >= 2, ids.count <= 4, ids.allSatisfy({ UInt64($0) != nil }),
                  LocalMusicLibrary().allowsCachedCatalog else { throw MusicLibraryError.permissionDenied }
            let root = URL.documentsDirectory.appendingPathComponent("GenErikDJ-Development")
            try await Task.detached(priority: .userInitiated) {
                let fm = FileManager.default
                try fm.createDirectory(at: directory.appendingPathComponent("Waveforms"), withIntermediateDirectories: true)
                for file in ["library.json", ".pending-history-v1.json", "performance.json", "mixer-preferences.json", ".music-library-catalog-v1.json"] {
                    let url = root.appendingPathComponent(file)
                    if fm.fileExists(atPath: url.path) {
                        try fm.copyItem(at: url, to: directory.appendingPathComponent(file))
                    }
                }
                let library = try WorkspaceStore(root: directory).load(includeWaveforms: false)
                for track in library.tracks where track.musicLibrarySources?.contains(where: { ids.contains($0.persistentID) }) == true {
                    guard let name = track.analysis.waveformReference, name == (name as NSString).lastPathComponent else { continue }
                    let src = root.appendingPathComponent("Waveforms/" + name)
                    let dst = directory.appendingPathComponent("Waveforms/" + name)
                    if fm.fileExists(atPath: src.path), !fm.fileExists(atPath: dst.path) {
                        try fm.copyItem(at: src, to: dst)
                    }
                }
            }.value
            try Task.checkCancellation()
            let controller = try PlaybackController(validationMode: true)
            let session = try ReplicaModel(root: directory, playback: controller)
            model = session
            status = "Reading Music"
            await session.refreshMusicLibrary()
            guard let catalog = session.musicLibraryCatalog else { throw MusicLibraryError.missingAudio }
            let items = ids.compactMap { id in
                catalog.items.first { $0.source.persistentID == id && $0.isOnDevice }
            }
            guard items.count >= 2, items[0].source.persistentID == ids[0] else { throw MusicLibraryError.missingAudio }
            try Task.checkCancellation()
            status = "Loading the reference deck"
            session.loadNativeMusic(items[0], deck: .b)
            await session.flushNativeMusicLoads()
            guard let peer = session.track(.b) else { throw TransportError.cache(session.status) }
            try controller.perform(.loop, deck: .b, value: 0, end: peer.analysis.sampleRate * 4)
            await controller.flushSourcePreparations()
            session.pressPlay(deck: .b)
            try await Task.sleep(for: .seconds(2))
            let repetitions = args.contains("--extended-load-check") ? 12 : 2
            for pass in 0..<repetitions {
                status = "Silent loop · pass \(pass + 1) of \(repetitions)"
                try await Task.sleep(for: .seconds(repetitions > 2 ? 70 : 5))
                for item in items.dropFirst() {
                    session.refreshPlayback()
                    guard let state = session.playbackSnapshot?.b, state.phase == .playing, state.loopEnabled else {
                        throw TransportError.cache("The reference loop stopped before loading.")
                    }
                    if args.contains("--closed-browser-control") {
                        session.browserVisible = false
                    } else {
                        session.showLibrary(fullyExpanded: true)
                    }
                    try await Task.sleep(for: .seconds(2))
                    session.loadNativeMusic(item, deck: .a)
                    await session.flushNativeMusicLoads()
                    try Task.checkCancellation()
                    session.refreshPlayback()
                    guard let loaded = session.track(.a), abs(loaded.analysis.duration - item.duration) < 2,
                          let after = session.playbackSnapshot?.b, after.phase == .playing, after.loopEnabled,
                          after.generation == state.generation else { throw TransportError.cache(session.status) }
                    try await Task.sleep(for: .seconds(3))
                }
            }
            status = "Load sequence finished"
        } catch {
            status = "Check stopped. " + status + ". " + error.localizedDescription
        }
        if let model {
            model.stopAudio()
            await model.finishForShutdown()
        }
        let result = status
        await Task.detached {
            try? result.write(to: directory.appendingPathComponent("outcome.txt"), atomically: true, encoding: .utf8)
        }.value
    }
}
