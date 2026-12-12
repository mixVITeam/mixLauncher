// mixLauncher: a native front end for the scripts in mixVI's tools/macos.
// Build and open it with ./launcher.sh.
//
// `--check` prints what the window would show and exits, for scripts and tests.
// `--write-icon <png>` draws the app icon (launcher.sh makes the .icns from it).
import SwiftUI

struct LauncherApp: App {
    @StateObject private var model = LauncherModel()

    var body: some Scene {
        Window("mixLauncher", id: "main") {
            ContentView().environmentObject(model)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1020, height: 860)
        .windowResizability(.contentMinSize)
        .commands {
            CommandMenu("mixLauncher") {
                Button("Play") { model.play() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!model.ready || model.busy)
                Button("Stop") { model.stop() }
                    .keyboardShortcut(".", modifiers: .command)
                    .disabled(!model.busy)
                Divider()
                Button("Refresh Checks") { model.refresh() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("Check for Updates") { model.checkUpdates() }
                    .keyboardShortcut("u", modifiers: [.command, .shift])
                Divider()
                Button("Open Logs Folder") { NSWorkspace.shared.open(model.logDir) }
                    .keyboardShortcut("l", modifiers: [.command, .shift])
            }
        }
    }
}

@main
enum Entry {
    static func main() {
        if let i = CommandLine.arguments.firstIndex(of: "--write-icon"), i + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[i + 1]
            exit(MainActor.assumeIsolated { Icon.write(to: path) } ? 0 : 1)
        } else if let i = CommandLine.arguments.firstIndex(of: "--write-icon-layer"), i + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[i + 1]
            exit(MainActor.assumeIsolated { Icon.writeLayer(to: path) } ? 0 : 1)
        } else if let i = CommandLine.arguments.firstIndex(of: "--diagnose"), i + 1 < CommandLine.arguments.count {
            let text = (try? String(contentsOfFile: CommandLine.arguments[i + 1], encoding: .utf8)) ?? ""
            print(Diagnosis.explain(text) ?? "nothing known")
            exit(0)
        } else if CommandLine.arguments.contains("--check") {
            check()
        } else {
            // Tab reaches every control in this app only, whatever the Mac's
            // keyboard navigation setting, so a controller can move through them.
            var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            arguments["AppleKeyboardUIMode"] = 2
            UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
            LauncherApp.main()
        }
    }

    @MainActor static func check() {
        let model = LauncherModel(synchronous: true)
        guard let root = model.root else {
            print("no mixVI checkout found (set MIXVI_ROOT)")
            exit(1)
        }
        print("checkout: \(root.path)")
        print("mac: \(model.chip), \(model.memoryGB) GB")
        print("commit: \(model.commit)")
        for checkout in model.checkouts {
            print("checkout: \(checkout == model.currentCheckout ? "*" : " ") \(checkout.name) \(checkout.branch)")
        }
        print("game_dir: \(model.gameDir ?? "(not set)")")
        print("console: \(model.console)")
        for check in model.requiredChecks + model.optionalChecks {
            let tag = check.ok ? "ok  " : (check.required ? "MISS" : "opt ")
            print("\(tag) \(check.id): \(check.detail)")
        }
        if let env = try? model.switches() {
            print("switches: " + env.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
        }
        if let log = CommandLine.arguments.drop(while: { $0 != "--log" }).dropFirst().first,
           let text = try? String(contentsOfFile: log, encoding: .utf8) {
            let run = RunSummary.parse(text)
            print("log: samples=\(run.samples) median_fps=\(run.medianFPS ?? 0) low_fps=\(run.lowFPS ?? 0) "
                + "peak_mib=\(run.peakMiB ?? 0) device_peak_mib=\(run.peakDeviceMiB ?? 0) "
                + "seconds=\(run.seconds ?? 0) out_of_memory=\(run.outOfMemory) gpu_errors=\(run.gpuErrors)")
            print("memory: texture_cache_mib=\(run.textureCacheMiB ?? 0) full_mib=\(run.fullCopiesMiB ?? 0) "
                + "budget_mib=\(run.gpuBudgetMiB ?? 0) working_set_mib=\(run.workingSetMiB ?? 0)")
            print("picture: render=\(run.renderSize ?? "-") output=\(run.outputSize ?? "-") drawable=\(run.drawable ?? "-")")
        }
        exit(model.ready ? 0 : 2)
    }
}
