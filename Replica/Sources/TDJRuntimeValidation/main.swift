import Foundation
import TDJRuntimeChecks

@main struct RuntimeValidation {
    @MainActor static func main() async {
        await Task(priority: .userInitiated) {
            do {
                let arguments = CommandLine.arguments
                let flags = arguments.dropFirst().filter { $0.hasPrefix("--") }
                let supportedFlags: Set<String> = [
                    "--full-source-analysis", "--async-control", "--cpu-analysis", "--background-qos",
                    "--standard-control-qos",
                ]
                let args = arguments.filter { !$0.hasPrefix("--") }
                guard Set(flags).isSubset(of: supportedFlags), Set(flags).count == flags.count,
                    (3...4).contains(args.count), let seconds = Double(args[2]),
                    args.count == 3 || args[3] == "sequential"
                else {
                    throw NSError(
                        domain: "Validation", code: 1,
                        userInfo: [
                            NSLocalizedDescriptionKey:
                                "Use tdj-runtime-validation OUTPUT_DIRECTORY SECONDS [sequential] [--full-source-analysis] [--async-control] [--cpu-analysis] [--background-qos] [--standard-control-qos]."
                        ])
                }
                let diagnosticWake = ProcessInfo.processInfo.environment["TDJ_DIAGNOSE_CONTROL_WAKE"] == "1"
                let asyncControl = flags.contains("--async-control") || diagnosticWake
                let result = try await AudioRuntimeChecks.run(
                    outputDirectory: URL(fileURLWithPath: args[1], isDirectory: true), seconds: seconds,
                    sequential: args.count == 4,
                    controlConfiguration: .init(
                        driver: asyncControl ? .asyncContinuation : .directMainEvent),
                    backgroundAnalysisUsesPlaybackSource: flags.contains("--full-source-analysis"),
                    accelerateBackgroundAnalysis: !flags.contains("--cpu-analysis"),
                    useUtilityPriorityForValidation: !flags.contains("--background-qos"),
                    useRealtimeHostControl: !flags.contains("--standard-control-qos"),
                    progress: { message in
                        FileHandle.standardError.write(Data((message + "\n").utf8))
                    })
                print(result.passed ? "PASS" : "FAIL")
                if !result.passed { exit(1) }
            } catch {
                FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
                exit(1)
            }
        }.value
    }
}
