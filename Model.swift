// The launcher's state: what setup.sh produced, the game folder in
// mix.toml, the switches chosen in the window, themes, run history,
// cache management, larp table generation, and the jobs it starts.
// It runs the repository's own scripts and builds nothing itself.
import AppKit
import Foundation
import GameController
import SwiftUI
import UniformTypeIdentifiers

struct LauncherError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Top-level pages in the launcher's navigation rail.
enum AppPage: String, CaseIterable, Identifiable {
    case home
    case game
    case graphics
    case controls
    case runs
    case storage
    case advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .game: "Game"
        case .graphics: "Graphics"
        case .controls: "Controls"
        case .runs: "Runs"
        case .storage: "Storage"
        case .advanced: "Advanced"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .game: "folder.fill"
        case .graphics: "display"
        case .controls: "gamecontroller.fill"
        case .runs: "chart.xyaxis.line"
        case .storage: "internaldrive.fill"
        case .advanced: "gearshape.fill"
        }
    }
}

/// Serializes log file writes and line-buffered output streaming so chunks
/// split across UTF-8 or newline boundaries never corrupt parsing or race with EOF.
private final class PipeStream: @unchecked Sendable {
    private let queue = DispatchQueue(label: "org.mixvi.launcher.pipe")
    private var logHandle: FileHandle?
    private var pendingLine = ""
    private var closed = false
    private let onChunk: @Sendable (String, [String]) -> Void

    init(logHandle: FileHandle, onChunk: @escaping @Sendable (String, [String]) -> Void) {
        self.logHandle = logHandle
        self.onChunk = onChunk
    }

    func receive(_ data: Data) {
        queue.async { [self] in
            guard !closed else { return }
            if data.isEmpty {
                finishLocked()
                return
            }
            try? logHandle?.write(contentsOf: data)
            let raw = String(decoding: data, as: UTF8.self)
            let clean = raw.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
            let combined = pendingLine + clean
            var lines = combined.components(separatedBy: "\n")
            pendingLine = lines.removeLast()
            onChunk(clean, lines)
        }
    }

    func close() {
        queue.async { [self] in
            finishLocked()
        }
    }

    private func finishLocked() {
        guard !closed else { return }
        closed = true
        if !pendingLine.isEmpty {
            let tail = pendingLine
            pendingLine = ""
            onChunk("", [tail])
        }
        try? logHandle?.close()
        logHandle = nil
    }
}

@MainActor
final class LauncherModel: ObservableObject {
    enum Activity: Equatable { case idle, setup, update, playing, rebuild, larp, prewarm }

    @Published var saveProfiles: [String] = UserDefaults.standard.stringArray(forKey: "saveProfiles") ?? [] {
        didSet { UserDefaults.standard.set(saveProfiles, forKey: "saveProfiles") }
    }
    @Published var selectedSave: String = UserDefaults.standard.string(forKey: "selectedSave") ?? "" {
        didSet { UserDefaults.standard.set(selectedSave, forKey: "selectedSave") }
    }

    @Published var page: AppPage = .home
    @Published var theme: LauncherTheme = Stored.theme() { didSet { save() } }

    @Published var root: URL?
    @Published var checkouts: [Checkout] = []
    @Published var checks: [Check] = []
    @Published var caches: [CacheFolder] = []
    @Published var scanningCaches = false
    /// The home volume, read with the cache sizes.
    @Published var disk: Volume?
    /// The game folder's size, and its volume when that is not the home one.
    @Published var gameBytes: UInt64?
    @Published var gameDisk: Volume?
    @Published var runs: [SavedRun] = []
    @Published var gameDir: String?
    @Published var larpSource: String? = UserDefaults.standard.string(forKey: "larpSource") { didSet { save() } }
    @Published var commit = ""
    @Published var updates: String?
    @Published var activity = Activity.idle
    @Published var output = ""
    @Published var status = ""
    @Published var prewarmStage = ""
    @Published var prewarmDetail = ""
    @Published var prewarmProgress: Double?
    @Published var lastRun: RunSummary?
    @Published var lastLog: URL?
    /// The choices the last game was started with, for its report.
    @Published var lastSettings: String?
    @Published var error: String?
    @Published var backingUpSaves = false

    // Display & runtime switches, kept between launches.
    @Published var hudMode = Stored.hudMode() { didSet { save() } }
    /// Stay windowed by default (commit ec90057); toggle sets MIX_FULLSCREEN=1.
    @Published var fullscreen = Stored.flag("fullscreen", false) { didSet { save() } }
    /// macOS Game Mode (MIX_GAME_MODE=1 by default; off sets 0).
    @Published var gameMode = Stored.flag("gameMode", true) { didSet { save() } }
    /// Opens a Terminal window tailing stdout + game.log (MIX_LOG_WINDOW=1).
    @Published var logWindow = Stored.flag("logWindow", false) { didSet { save() } }
    /// Discord Rich Presence (enabled by default; off sets MIX_DISCORD_RPC=0).
    @Published var discordRPC = Stored.flag("discordRPC", true) { didSet { save() } }
    /// Skip intro logos and Bink movies (MIX_SKIP_BINK=1).
    @Published var skipBink = Stored.flag("skipBink", false) { didSet { save() } }
    /// Tuned command-buffer batching & 4 ms shader wait budget (opt-in).
    @Published var smoothPacing = Stored.flag("smoothPacing", false) { didSet { save() } }
    /// Metal 2x optical-flow frame generation on world plane (UI stays crisp; MIX_METAL_FRAMEGEN=1).
    @Published var frameGen = Stored.flag("frameGen", false) { didSet { save() } }
    /// Narrow KEEP_STALE to same-memory views to eliminate TAA ghosting trails (MIX_GHOST_FIX=1).
    @Published var ghostFix = Stored.flag("ghostFix", true) { didSet { save() } }
    /// Lower CPU/GPU wakeups and P-core boost on battery (MIX_THREAD_QOS=0, fewer sync threads & CBs).
    @Published var batterySaver = Stored.flag("batterySaver", false) { didSet { save() } }
    /// Zero-cost stall/deadlock detector (logs thread & lock only if frames stop for >2 s).
    @Published var stallDiagnostics = Stored.flag("stallDiagnostics", true) { didSet { save() } }

    // Quality switches.
    @Published var rayTracing = Stored.flag("rayTracing", true) { didSet { save() } }
    @Published var rayShadows = Stored.flag("rayShadows", true) { didSet { save() } }
    @Published var depthOfField = Stored.flag("depthOfField", true) { didSet { save() } }

    // Compare / larp switches (from Dec 6 launcher).
    @Published var larpMips = Stored.flag("larpMips", true) { didSet { save() } }
    @Published var larpLanePairs = Stored.flag("larpLanePairs", true) { didSet { save() } }
    @Published var larpRain = Stored.flag("larpRain", true) { didSet { save() } }
    @Published var viewedMips = Stored.flag("viewedMips", false) { didSet { save() } }
    @Published var viewedMipFix = Stored.flag("viewedMipFix", true) { didSet { save() } }

    // Controller & input settings (MIX_HOST_PADS, MIX_ONE_PAD, MIX_STICK_DEADZONE, MIX_PAD_RUMBLE, MIX_XBOX_USB).
    @Published var inputProfile: InputProfile = {
        let raw = UserDefaults.standard.string(forKey: "inputProfile") ?? ""
        if raw == "xbox" { return .xboxSeries }
        return InputProfile(rawValue: raw) ?? .auto
    }() { didSet { save() } }
    @Published var stickDeadzone: Double = {
        let v = UserDefaults.standard.double(forKey: "stickDeadzone")
        return (0.05...0.35).contains(v) ? v : 0.15
    }() { didSet { save() } }
    @Published var padRumble = Stored.flag("padRumble", false) { didSet { save() } }
    @Published var xboxOneUSB = Stored.flag("xboxOneUSB", false) { didSet { save() } }
    @Published var onePad = Stored.flag("onePad", true) { didSet { save() } }
    @Published var inputRefocus = Stored.flag("inputRefocus", true) { didSet { save() } }
    @Published var inputLatch = Stored.flag("inputLatch", true) { didSet { save() } }
    @Published var connectedPads: [ConnectedPad] = []
    /// The TV-style controller layout (ControllerMode.swift) and where it is.
    @Published var controllerMode = false
    @Published var tvIndex = 0
    @Published var tvOpen = false
    @Published var tvRow = 0
    /// The controller tester is open over the Controls page; the pad only tests, B held leaves.
    @Published var tvTester = false
    var tvEnteredFullScreen = false
    weak var tvRumble: LivePadMonitor?

    /// MiB; 0 leaves the launcher's own choice.
    @Published var gpuBudgetMB = Stored.number("gpuBudgetMB", Mac.memoryGB < 20 ? 11100 : 0) { didSet { save() } }
    @Published var textureCacheMB = UserDefaults.standard.integer(forKey: "textureCacheMB") { didSet { save() } }
    @Published var rebuildCache = false
    /// Use the title's own splash from the game folder as the window background.
    /// It is read from the user's files at run time and never copied anywhere.
    @Published var useSplash = Stored.flag("useSplash", false) { didSet { save(); loadSplash() } }
    @Published var splash: NSImage?
    @Published var console = UserDefaults.standard.string(forKey: "console") ?? "series-s" { didSet { save() } }
    @Published var titleOutput = UserDefaults.standard.string(forKey: "titleOutput") ?? Graphics.profileOutput { didSet { save() } }
    @Published var renderScale = Stored.decimal("renderScale", Graphics.profileScale) { didSet { save() } }
    /// "off", or the MetalFX drawable size.
    @Published var upscale = UserDefaults.standard.string(forKey: "upscale") ?? Graphics.profileUpscale { didSet { save() } }
    /// Spatial MetalFX post-upscale sharpening strength (MIX_METALFX_SHARPEN, 0.0..0.5).
    @Published var metalFXSharpen: Double = {
        let v = UserDefaults.standard.double(forKey: "metalFXSharpen")
        return (0.0...0.5).contains(v) ? v : 0.0
    }() { didSet { save() } }

    // While a game runs, and the Mac's memory state.
    @Published var live: [LivePoint] = []
    @Published var pressure = 1
    @Published var swapGiB = 0.0
    @Published var extra = UserDefaults.standard.string(forKey: "extra") ?? "" { didSet { save() } }

    let memoryGB = Mac.memoryGB
    let chip = Mac.chip
    private var job: Process?
    private var pipeStream: PipeStream?

    var requiredChecks: [Check] { checks.filter(\.required) }
    var optionalChecks: [Check] { checks.filter { !$0.required } + [switchCheck].compactMap { $0 } }
    var ready: Bool { !requiredChecks.isEmpty && requiredChecks.allSatisfy(\.ok) }

    /// The first-run steps, in order, and whether each is done.
    var gettingStarted: [(title: String, detail: String, done: Bool)] {
        let built = ["Wine", "D3DMetal", "Mix", "Metal bridge"].allSatisfy { id in checks.contains { $0.id == id && $0.ok } }
        let shaders = Repo.cacheRoot.appendingPathComponent("Radicle")
        return [
            ("Build mixVI", "Run setup: about an hour the first time.", built),
            ("Choose the game folder", "The folder with MicrosoftGame.config, outside this checkout.",
             checks.contains { $0.id == "Game" && $0.ok }),
            ("Prepare shaders", "Translates the game's shaders once: 11 to 20 minutes.",
             FileManager.default.enumerator(atPath: shaders.path)?.nextObject() != nil),
            ("Play", "Your first run is saved in Runs.", !runs.isEmpty),
        ]
    }

    @Published var gettingStartedHidden = UserDefaults.standard.bool(forKey: "gettingStartedHidden") {
        didSet { UserDefaults.standard.set(gettingStartedHidden, forKey: "gettingStartedHidden") }
    }
    var busy: Bool { activity != .idle }
    var logDir: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/MIXVI") }

    var bestMedianRunID: UUID? {
        runs.filter { ($0.medianFPS ?? 0) > 0 }
            .max(by: { ($0.medianFPS ?? 0) < ($1.medianFPS ?? 0) })?.id
    }

    private var sampler: Timer?
    private var padNavigation: PadNavigation?

    init(synchronous: Bool = false) {
        root = Repo.locate()
        runs = RunsStore.load()
        if synchronous {
            refreshSync()
        } else {
            refresh()
            // Cache sizes are scanned when the Caches page opens: the folders hold
            // tens of GB in tens of thousands of files.
            refreshControllers()
            loadLatestRun()
            sampleMemory()
            padNavigation = PadNavigation(model: self)
            if CommandLine.arguments.contains("--controller-mode") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.setControllerMode(true) }
            }
            sampler = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.sampleMemory()
                    // The original Xbox One over USB sends no GameController notice.
                    if XboxOneUSB.isConnected != self.connectedPads.contains(where: { $0.id == "usb-xbox-one" }) {
                        self.refreshControllers()
                    }
                }
            }
            for name in [NSNotification.Name.GCControllerDidConnect, NSNotification.Name.GCControllerDidDisconnect] {
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor in self?.refreshControllers() }
                }
            }
        }
    }

    var resolvedVisualDevice: ControllerVisualKind {
        switch inputProfile {
        case .dualsense: return .dualsense
        case .dualshock4: return .dualshock4
        case .xboxSeries: return .xboxSeries
        case .xboxOne: return .xboxOne
        case .keyboardMouse: return .keyboardMouse
        case .auto:
            guard let pad = connectedPads.first else { return .keyboardMouse }
            let id = "\(pad.name) \(pad.category)".lowercased()
            if id.contains("dualsense") || id.contains("ps5") { return .dualsense }
            if id.contains("dualshock") || id.contains("ps4") { return .dualshock4 }
            if id.contains("series") { return .xboxSeries }
            if id.contains("xbox") { return .xboxOne }
            return .xboxSeries
        }
    }

    func refreshControllers() {
        var pads = GCController.controllers().enumerated().map { idx, gc in
            let name = gc.vendorName ?? "Game Controller"
            let cat = gc.productCategory
            let battery: String? = gc.battery.map { b in
                let pct = Int((b.batteryLevel * 100).rounded())
                switch b.batteryState {
                case .charging: return "\(pct)% (charging)"
                case .full: return "100%"
                case .discharging: return "\(pct)%"
                default: return nil
                }
            } ?? nil
            return ConnectedPad(id: "\(idx)-\(name)", name: name, category: cat, battery: battery)
        }
        if XboxOneUSB.isConnected {
            pads.append(
                ConnectedPad(
                    id: "usb-xbox-one",
                    name: "Xbox One Controller (USB)",
                    category: "USB · GIP (model 1537)",
                    battery: nil
                )
            )
        }
        connectedPads = pads
    }

    func loadLatestRun() {
        let dir = logDir
        Task.detached(priority: .utility) {
            let fm = FileManager.default
            let logs = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            guard let newest = logs.filter({ $0.lastPathComponent.hasPrefix("play-") && $0.pathExtension == "log" })
                .max(by: { a, b in
                    let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return da < db
                }),
                let text = try? String(contentsOf: newest, encoding: .utf8)
            else { return }
            let run = RunSummary.parse(text)
            guard run.samples > 0 else { return }
            await MainActor.run {
                self.lastRun = run
                self.lastLog = newest
            }
        }
    }

    func refreshCaches() {
        guard !scanningCaches else { return }
        scanningCaches = true
        let dir = logDir
        let game = gameDir.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
        Task.detached(priority: .utility) {
            let found = Repo.cacheFolders(logDir: dir)
            let disk = Volume(of: FileManager.default.homeDirectoryForCurrentUser)
            let gameURL = game.map { URL(fileURLWithPath: $0) }
            let gameVolume = gameURL.flatMap { Volume(of: $0) }
            let gameBytes = gameURL.map { Repo.directorySize($0) }
            await MainActor.run {
                self.caches = found
                self.disk = disk
                self.gameBytes = gameBytes
                self.gameDisk = gameVolume?.same(as: disk) == false ? gameVolume : nil
                self.scanningCaches = false
            }
        }
    }

    func trashCache(_ cache: CacheFolder) {
        guard !busy, !Mac.gameRunning else {
            error = "The game must be closed to clear a cache. Items go to the Trash, so empty it to free the space."
            return
        }
        guard cache.exists else { return }
        do {
            try FileManager.default.trashItem(at: cache.url, resultingItemURL: nil)
            status = "Moved \(cache.title) to Trash"
            refresh()
            refreshCaches()
        } catch let e {
            error = e.localizedDescription
        }
    }

    func sampleMemory() {
        // Publish only changes: every assignment redraws the window.
        let level = Mac.pressureLevel
        if pressure != level { pressure = level }
        let swap = (Mac.swapGiB * 10).rounded() / 10 // shown to 0.1 GB
        if swapGiB != swap { swapGiB = swap }
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(theme.rawValue, forKey: "theme")
        d.set(hudMode.rawValue, forKey: "hudMode")
        d.set(hudMode == .apple, forKey: "hud")
        d.set(fullscreen, forKey: "fullscreen")
        d.set(gameMode, forKey: "gameMode")
        d.set(logWindow, forKey: "logWindow")
        d.set(discordRPC, forKey: "discordRPC")
        d.set(skipBink, forKey: "skipBink")
        d.set(smoothPacing, forKey: "smoothPacing")
        d.set(frameGen, forKey: "frameGen")
        d.set(ghostFix, forKey: "ghostFix")
        d.set(batterySaver, forKey: "batterySaver")
        d.set(stallDiagnostics, forKey: "stallDiagnostics")
        d.set(useSplash, forKey: "useSplash")
        d.set(rayTracing, forKey: "rayTracing")
        d.set(rayShadows, forKey: "rayShadows")
        d.set(depthOfField, forKey: "depthOfField")
        d.set(larpMips, forKey: "larpMips")
        d.set(larpLanePairs, forKey: "larpLanePairs")
        d.set(larpRain, forKey: "larpRain")
        d.set(viewedMips, forKey: "viewedMips")
        d.set(viewedMipFix, forKey: "viewedMipFix")
        d.set(inputProfile.rawValue, forKey: "inputProfile")
        d.set(stickDeadzone, forKey: "stickDeadzone")
        d.set(padRumble, forKey: "padRumble")
        d.set(xboxOneUSB, forKey: "xboxOneUSB")
        d.set(onePad, forKey: "onePad")
        d.set(inputRefocus, forKey: "inputRefocus")
        d.set(inputLatch, forKey: "inputLatch")
        d.set(gpuBudgetMB, forKey: "gpuBudgetMB")
        d.set(textureCacheMB, forKey: "textureCacheMB")
        d.set(extra, forKey: "extra")
        d.set(console, forKey: "console")
        d.set(titleOutput, forKey: "titleOutput")
        d.set(renderScale, forKey: "renderScale")
        d.set(upscale, forKey: "upscale")
        d.set(metalFXSharpen, forKey: "metalFXSharpen")
        if let larpSource { d.set(larpSource, forKey: "larpSource") }
    }

    func refreshSync() {
        checkouts = Repo.checkouts(from: root)
        guard let root else { checks = []; return }
        gameDir = GameDir.read(config: root.appendingPathComponent("mix.toml"))
        checks = Repo.checks(root: root, gameDir: gameDir)
        loadSplash()
        commit = Mac.capture("/usr/bin/git", ["log", "-1", "--format=%h %s"], in: root)
        knownSwitches = Repo.knownSwitches(root: root)
    }

    /// MIX_* names the current checkout's code mentions; empty until read.
    private var knownSwitches: Set<String> = []

    /// Switches the current settings set that this checkout never mentions.
    var unknownSwitches: [String] {
        guard !knownSwitches.isEmpty, let vars = try? switches() else { return [] }
        return vars.keys.filter { $0.hasPrefix("MIX_") && !knownSwitches.contains($0) }.sorted()
    }

    /// Whether this checkout still knows every switch the settings set; worked
    /// out each time it is shown, so a switch typed in Extra counts at once.
    var switchCheck: Check? {
        guard !knownSwitches.isEmpty else { return nil }
        let unknown = unknownSwitches
        return Check(
            id: "Switches", ok: unknown.isEmpty,
            detail: unknown.isEmpty ? "every switch the launcher sets is in this checkout"
                : "not in this checkout, renamed or removed? " + unknown.joined(separator: ", "),
            required: false)
    }

    func refresh() {
        guard let root else {
            checks = []
            checkouts = []
            commit = ""
            return
        }
        gameDir = GameDir.read(config: root.appendingPathComponent("mix.toml"))
        checks = Repo.checks(root: root, gameDir: gameDir)
        loadSplash()
        let currentRoot = root
        Task.detached(priority: .userInitiated) {
            let found = Repo.checkouts(from: currentRoot)
            let head = Mac.capture("/usr/bin/git", ["log", "-1", "--format=%h %s"], in: currentRoot)
            let known = Repo.knownSwitches(root: currentRoot)
            await MainActor.run {
                guard self.root == currentRoot else { return }
                self.checkouts = found
                self.commit = head
                self.knownSwitches = known
            }
        }
    }

    var splashURL: URL? {
        gameDir.flatMap { GameDir.splash(in: URL(fileURLWithPath: $0)) }
    }

    private var splashPath: String?

    func loadSplash() {
        guard useSplash, let url = splashURL else { splash = nil; splashPath = nil; return }
        guard splashPath != url.path else { return }
        splashPath = url.path
        splash = NSImage(contentsOf: url)
    }

    @Published var downloading = false

    /// First launch without a checkout: clones mixVI into a folder the user picks,
    /// then runs the usual setup there.
    func downloadMixVI() {
        guard !downloading, !busy else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Download Here"
        panel.message = "Choose where to put mixVI. A mixVI folder is created inside it."
        guard panel.runModal() == .OK, let parent = panel.url else { return }
        let dest = parent.appendingPathComponent("mixVI")
        guard !FileManager.default.fileExists(atPath: dest.path) else {
            if Repo.isRoot(dest) { select(dest); return }
            error = "\(dest.path) already exists. Choose another folder."
            return
        }
        downloading = true
        status = "Downloading mixVI…"
        Task.detached(priority: .userInitiated) {
            _ = Mac.capture("/usr/bin/git", ["clone", "https://github.com/mixVITeam/mixVI.git", dest.path])
            await MainActor.run {
                self.downloading = false
                guard Repo.isRoot(dest) else {
                    self.error = "Could not download mixVI. Check your connection and that git works (xcode-select --install)."
                    return
                }
                var extra = UserDefaults.standard.stringArray(forKey: "extraRoots") ?? []
                if !extra.contains(dest.path) { extra.append(dest.path) }
                UserDefaults.standard.set(extra, forKey: "extraRoots")
                self.select(dest)
                self.setup()
            }
        }
    }

    func chooseRepo() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose your mixVI checkout (the folder with setup.sh)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard Repo.isRoot(url) else { error = "That folder is not a mixVI checkout."; return }
        var extra = UserDefaults.standard.stringArray(forKey: "extraRoots") ?? []
        if !extra.contains(url.path) { extra.append(url.path) }
        UserDefaults.standard.set(extra, forKey: "extraRoots")
        select(url)
    }

    func select(_ url: URL) {
        guard !busy, Repo.isRoot(url) else { return }
        UserDefaults.standard.set(url.path, forKey: "repoRoot")
        root = url
        lastRun = nil
        refresh()
        loadLatestRun()
        status = "Using \(url.lastPathComponent)"
    }

    var currentCheckout: Checkout? { checkouts.first { $0.url.standardizedFileURL == root?.standardizedFileURL } }

    func chooseGame() {
        guard let root else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose the game folder (the one with MicrosoftGame.config)"
        if let gameDir { panel.directoryURL = URL(fileURLWithPath: gameDir) }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard GameDir.exe(in: url) != nil else {
            error = "No game executable in that folder. Choose the folder with MicrosoftGame.config, keeping the game's layout as it is."
            return
        }
        let chosenPath = url.standardizedFileURL.path
        let repoPath = root.standardizedFileURL.path
        guard chosenPath != repoPath && !chosenPath.hasPrefix(repoPath + "/") else {
            error = "The game must stay outside the repository."
            return
        }
        do {
            try GameDir.write(url.path, config: root.appendingPathComponent("mix.toml"),
                              example: root.appendingPathComponent("mix.example.toml"))
        } catch let e {
            error = e.localizedDescription
        }
        refresh()
    }

    /// Picks a larp source folder and generates the 4 tables into ~/Library/Caches/mixVI/larp.
    func writeLarpTables() {
        guard root != nil, !busy else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose larp's source folder (with Cargo.toml and crates)"
        if let larpSource { panel.directoryURL = URL(fileURLWithPath: larpSource) }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard FileManager.default.fileExists(atPath: url.appendingPathComponent("crates").path) else {
            error = "That folder has no crates folder: choose larp's source folder."
            return
        }
        larpSource = url.path
        let outDir = Repo.larpDir.path
        let cmd = """
        mkdir -p "$LARP_OUT" && \
        python3 -I tools/macos/larp-code-patches.py "$LARP_SRC" "$LARP_OUT/code-patches.txt" && \
        python3 -I tools/macos/larp-mips-table.py "$LARP_SRC" "$LARP_OUT/mips-table.rs" && \
        python3 -I tools/macos/larp-pager-table.py "$LARP_SRC" "$LARP_OUT/pager-table.rs" && \
        python3 -I tools/macos/larp-rain-table.py "$LARP_SRC" "$LARP_OUT/rain-table.rs" && \
        echo "larp tables written to $LARP_OUT"
        """
        start(.larp, name: "larp-tables", command: cmd, env: ["LARP_SRC": url.path, "LARP_OUT": outDir])
    }

    /// Clones a fresh checkout beside the current one, runs setup.sh + metal-bridge.sh,
    /// and carries over mix.toml and saves. Nothing in the old checkout is deleted.
    func cleanRebuild() {
        guard let root, !busy else { return }
        let remote = Mac.capture("/usr/bin/git", ["remote", "get-url", "origin"], in: root)
        guard !remote.isEmpty else {
            error = "Could not read git remote 'origin' for this checkout."
            return
        }
        let format = DateFormatter()
        format.dateFormat = "yyyyMMdd-HHmm"
        let newDir = root.deletingLastPathComponent()
            .appendingPathComponent("mixVI-\(format.string(from: Date()))")
        var vars: [String: String] = [
            "MIXVI_REMOTE": remote,
            "MIXVI_OLD": root.path,
            "MIXVI_NEW": newDir.path,
        ]
        if let saves = savesFolder { vars["MIXVI_SAVES"] = saves.path }
        let cmd = """
        set -e
        git clone "$MIXVI_REMOTE" "$MIXVI_NEW"
        cd "$MIXVI_NEW"
        [ ! -f "$MIXVI_OLD/mix.toml" ] || cp "$MIXVI_OLD/mix.toml" mix.toml
        ./setup.sh
        sh tools/macos/metal-bridge.sh target/metal tools/macos/gnullvm-cc.sh
        sh tools/macos/thread-qos.sh target/metal tools/macos/gnullvm-cc.sh
        if [ -n "${MIXVI_SAVES:-}" ] && [ -d "$MIXVI_SAVES" ]; then
          user="$MIXVI_NEW/target/wineprefix-play/drive_c/users/$USER"
          mkdir -p "$user/AppData/Local/mix" && cp -Rp "$MIXVI_SAVES" "$user/AppData/Local/mix/"
          echo "saves copied to $user/AppData/Local/mix/data"
        fi
        echo "clean build ready: $MIXVI_NEW"
        """
        var extraRoots = UserDefaults.standard.stringArray(forKey: "extraRoots") ?? []
        if !extraRoots.contains(newDir.path) {
            extraRoots.append(newDir.path)
            UserDefaults.standard.set(extraRoots, forKey: "extraRoots")
        }
        start(.rebuild, name: "clean-rebuild", command: cmd, env: vars)
    }

    func play() {
        guard let gameDir else { return }
        if Mac.gameRunning { error = "mixVI is already running."; return }
        guard var vars = gameEnv(gameDir) else { return }
        vars["MIX_SAVE_DIR"] = ""
        if !selectedSave.isEmpty {
            var directory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: selectedSave, isDirectory: &directory), directory.boolValue,
                  FileManager.default.isWritableFile(atPath: selectedSave) else {
                error = "The selected save folder is unavailable or not writable. Choose another save."
                return
            }
            vars["MIX_SAVE_DIR"] = "Z:" + selectedSave.replacingOccurrences(of: "/", with: "\\")
        }
        lastRun = nil
        live = []
        lastSettings = (currentCheckout.map { "Build: \($0.name) (\($0.branch)) \(commit.split(separator: " ").first ?? "")\n" } ?? "")
            + "Settings: Xbox Series \(console == "series-x" ? "X" : "S"), "
            + (fullscreen ? "fullscreen" : "windowed")
            + ", ray tracing " + (rayTracing ? (rayShadows ? "on" : "on without ray-traced shadows") : "off")
            + ", depth of field \(depthOfField ? "on" : "off")"
            + (viewedMips ? ", viewed mips" : "")
            + (extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : ", extra switches")
        start(.playing, name: "play",
              command: "exec tools/macos/play-main-mac.sh \"$MIXVI_GAME_EXE\" --console \"$MIXVI_CONSOLE\"",
              env: vars)
        rebuildCache = false
    }

    /// The switches, executable and console a run or a prewarm of the game
    /// in `gameDir` starts with; nil, with the reason in `error`, if it cannot.
    private func gameEnv(_ gameDir: String) -> [String: String]? {
        var vars: [String: String]
        do { vars = try switches() } catch let e { error = e.localizedDescription; return nil }
        guard let exe = GameDir.exe(in: URL(fileURLWithPath: gameDir)) else {
            error = "No game executable in the game folder. Choose it again in Game."
            return nil
        }
        vars["MIX_PREWARM"] = "1"
        vars["MIXVI_GAME_EXE"] = exe.path
        vars["MIXVI_CONSOLE"] = console == "series-x" ? "series-x" : "series-s"
        return vars
    }

    /// Builds the runtime and the Metal bridge, as setup and update both do.
    private static let build = "./setup.sh && sh tools/macos/metal-bridge.sh target/metal tools/macos/gnullvm-cc.sh && sh tools/macos/thread-qos.sh target/metal tools/macos/gnullvm-cc.sh"

    func setup() {
        start(.setup, name: "setup", command: Self.build, env: [:])
    }

    func update() {
        start(.update, name: "update", command: "git pull --ff-only && " + Self.build, env: [:])
    }

    func clearOutput() {
        output = ""
    }

    func deleteRun(_ run: SavedRun) {
        runs.removeAll { $0.id == run.id }
        RunsStore.save(runs)
    }

    func checkUpdates() {
        guard let root else { return }
        updates = "Checking…"
        Task.detached {
            _ = Mac.capture("/usr/bin/git", ["fetch", "--quiet"], in: root)
            let count = Mac.capture("/usr/bin/git", ["rev-list", "--count", "HEAD..@{u}"], in: root)
            await MainActor.run {
                switch Int(count) {
                case nil: self.updates = "Could not check"
                case 0: self.updates = "Up to date"
                case let n?: self.updates = n == 1 ? "1 new commit" : "\(n) new commits"
                }
            }
        }
    }

    func stop() {
        guard busy else { return }
        status = "Stopping…"
        if activity == .playing, let game = Mac.game {
            game.terminate()
            Task {
                for _ in 0..<40 where !game.isTerminated { try? await Task.sleep(nanoseconds: 500_000_000) }
                if !game.isTerminated {
                    kill(game.processIdentifier, SIGTERM)
                    status = "Asked the game to end; if it stays, close its window."
                }
                for _ in 0..<20 where job?.isRunning == true { try? await Task.sleep(nanoseconds: 500_000_000) }
                interruptJob()
            }
        } else {
            interruptJob()
        }
    }

    private func interruptJob() {
        guard let job, job.isRunning else { return }
        for pid in Mac.descendants(of: job.processIdentifier) { kill(pid, SIGINT) }
        job.interrupt()
    }

    private func start(_ kind: Activity, name: String, command: String, env: [String: String]) {
        guard let root, !busy else { return }
        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        let format = DateFormatter()
        format.dateFormat = "yyyyMMdd-HHmmss"
        let log = logDir.appendingPathComponent("\(name)-\(format.string(from: Date())).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        guard let handle = try? FileHandle(forWritingTo: log) else { error = "Cannot write \(log.path)"; return }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-l", "-c", command]
        process.currentDirectoryURL = root
        var environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("MIX_") }
        environment.merge(env) { $1 }
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        let stream = PipeStream(logHandle: handle) { [weak self] chunk, lines in
            Task { @MainActor in self?.append(chunk: chunk, lines: lines) }
        }
        pipeStream = stream

        pipe.fileHandleForReading.readabilityHandler = { reader in
            let data = reader.availableData
            if data.isEmpty {
                reader.readabilityHandler = nil
            }
            stream.receive(data)
        }
        process.terminationHandler = { [weak self] done in
            pipe.fileHandleForReading.readabilityHandler = nil
            stream.close()
            let code = done.terminationStatus
            Task { @MainActor in self?.finished(kind, code: code, log: log) }
        }
        output = ""
        lastLog = log
        activity = kind
        status = switch kind {
        case .playing: "Starting mixVI…"
        case .larp: "Writing larp tables…"
        case .rebuild: "Running clean rebuild…"
        default: "Running \(name)…"
        }
        do {
            try process.run()
            job = process
        } catch let e {
            pipe.fileHandleForReading.readabilityHandler = nil
            stream.close()
            pipeStream = nil
            activity = .idle
            error = e.localizedDescription
        }
    }

    var isPrewarming: Bool {
        activity == .prewarm || (activity == .playing && !prewarmStage.isEmpty)
    }

    func prewarmShaders() {
        guard let gameDir else {
            error = "Choose the game folder first."
            return
        }
        if Mac.gameRunning { error = "Close mixVI before prewarming shaders."; return }
        guard let vars = gameEnv(gameDir) else { return }
        prewarmStage = vars["MIX_PREWARM_REBUILD"] == "1" ? "Rebuilding shader & pipeline cache…" : "Preparing Metal shader cache…"
        prewarmDetail = "Scanning game shaders"
        prewarmProgress = nil
        page = .home
        start(.prewarm, name: "prewarm",
              command: "exec tools/macos/play-main-mac.sh --prepare \"$MIXVI_GAME_EXE\" --console \"$MIXVI_CONSOLE\"",
              env: vars)
    }

    private func updatePrewarm(from line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let lower = trimmed.lowercased()
        if lower.contains("metal prewarm: using the prepared") {
            prewarmStage = ""
            prewarmDetail = ""
            prewarmProgress = nil
            return
        }
        if lower.contains("prewarm") || lower.contains("prebuild") || lower.contains("pipelines") || lower.contains("translating") || lower.contains("shader") {
            if lower.contains("pipeline") {
                prewarmStage = "Compiling Metal pipelines…"
            } else if lower.contains("translat") || lower.contains("shader") {
                prewarmStage = "Translating shaders for Apple Silicon…"
            } else if prewarmStage.isEmpty {
                prewarmStage = "Warming Metal shader cache…"
            }
            prewarmDetail = String(trimmed.prefix(120))
            if let range = trimmed.range(of: #"\b([0-9]{1,5})\s*/\s*([0-9]{1,5})\b"#, options: .regularExpression) {
                let parts = trimmed[range].split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
                if parts.count == 2, let a = Double(parts[0]), let b = Double(parts[1]), b > 0, a <= b {
                    prewarmProgress = a / b
                    status = String(format: "Prewarming shaders · %.0f%% (%d/%d)", (a / b) * 100, Int(a), Int(b))
                }
            }
        }
    }

    private func append(chunk: String, lines: [String]) {
        if !chunk.isEmpty {
            output += chunk
            if output.utf8.count > 60_000 { output = String(output.suffix(40_000)) }
        }
        if activity == .prewarm {
            for line in lines { updatePrewarm(from: line) }
            return
        }
        guard activity == .playing else { return }
        for line in lines {
            if line.contains("metal frame summary"),
               let fps = RunSummary.field("fps", in: line).flatMap(Double.init) {
                if !prewarmStage.isEmpty {
                    prewarmStage = ""
                    prewarmDetail = ""
                    prewarmProgress = nil
                }
                let mib = RunSummary.field("device_mib", in: line).flatMap(Double.init)
                    ?? RunSummary.field("wrapped_mib", in: line).flatMap(Double.init)
                    ?? 0
                let errors = RunSummary.field("gpu_errors", in: line).flatMap(Int.init) ?? 0
                live.append(LivePoint(id: (live.last?.id ?? 0) + 1, fps: fps, gib: mib / 1024, gpuErrors: errors))
                if live.count > 120 { live.removeFirst(live.count - 120) }
                status = String(format: "Playing · %.1f fps", fps)
            } else if live.isEmpty {
                updatePrewarm(from: line)
            }
        }
    }

    private func finished(_ kind: Activity, code: Int32, log: URL) {
        job = nil
        pipeStream = nil
        activity = .idle
        prewarmStage = ""
        prewarmDetail = ""
        prewarmProgress = nil
        let buildLabel = currentCheckout.map { "\($0.name) · \($0.branch)" } ?? (root?.lastPathComponent ?? "mixVI")
        let settingsText = lastSettings ?? ""
        if kind == .playing {
            Task.detached(priority: .userInitiated) {
                guard let text = try? String(contentsOf: log, encoding: .utf8) else { return }
                let parsed = RunSummary.parse(text)
                await MainActor.run {
                    self.lastRun = parsed
                    if parsed.samples > 0 {
                        let entry = SavedRun(
                            id: UUID(), date: Date(), build: buildLabel, settings: settingsText,
                            logPath: log.path, samples: parsed.samples, medianFPS: parsed.medianFPS,
                            lowFPS: parsed.lowFPS, peakMiB: parsed.peakMiB, peakDeviceMiB: parsed.peakDeviceMiB,
                            seconds: parsed.seconds, outOfMemory: parsed.outOfMemory, gpuErrors: parsed.gpuErrors)
                        self.runs.insert(entry, at: 0)
                        RunsStore.save(self.runs)
                    }
                }
            }
        }
        status = code == 0 ? (kind == .playing ? "Game closed" : "Done") : "Ended with code \(code). See the output."
        // Explain a failed job, or a run that ran out of memory, from its log.
        Task.detached(priority: .userInitiated) {
            guard let text = try? String(contentsOf: log, encoding: .utf8) else { return }
            guard let why = Diagnosis.explain(text),
                  code != 0 || why.hasPrefix("The game ran out of memory") else { return }
            await MainActor.run { self.error = why }
        }
        refresh()
        refreshCaches()
    }
}
