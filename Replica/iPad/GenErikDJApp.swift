import SwiftUI
import TDJCore
import TDJInterface
import UIKit

@main struct GenErikDJApp: App {
    private let model: ReplicaModel?
    private let startupError: String?
    @Environment(\.scenePhase) private var scenePhase
    init() {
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
                if let model {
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
