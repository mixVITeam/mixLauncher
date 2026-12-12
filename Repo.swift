// The mixVI checkout: its checkouts, setup checks, caches, and the game folder.
import AppKit
import Foundation
import GameController
import SwiftUI
import UniformTypeIdentifiers

/// A mixVI checkout the game can be started from: the main one, a worktree
/// with someone's fix on it, or a folder added by hand.
struct Checkout: Identifiable, Hashable {
    let url: URL
    let branch: String
    var id: String { url.path }
    var name: String { url.lastPathComponent }
}

struct Check: Identifiable {
    let id: String
    let ok: Bool
    let detail: String
    var required: Bool = true
}

/// A cache directory managed from the Caches page.
/// A mounted volume: its name, mount point, size and free space.
struct Volume {
    let name: String
    let url: URL
    let total: Int64
    let free: Int64
    private let id: NSObject?

    init?(of url: URL) {
        guard let v = try? url.resourceValues(forKeys: [
            .volumeNameKey, .volumeURLKey, .volumeIdentifierKey,
            .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
            let mount = v.volume, let total = v.volumeTotalCapacity,
            let free = v.volumeAvailableCapacityForImportantUsage
        else { return nil }
        name = v.volumeName ?? mount.lastPathComponent
        self.url = mount
        self.total = Int64(total)
        self.free = free
        id = v.volumeIdentifier as? NSObject
    }

    /// The same volume, even through another mount path (`/` and `/System/Volumes/Data`).
    func same(as other: Volume?) -> Bool {
        guard let other else { return false }
        if let id, let otherID = other.id { return id.isEqual(otherID) }
        return url == other.url
    }
}

struct CacheFolder: Identifiable {
    let id: String
    let title: String
    let detail: String
    let url: URL
    let bytes: UInt64
    let exists: Bool

    var formattedSize: String {
        guard exists else { return "Empty" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

enum Repo {
    static let larpFiles = ["mips-table.rs", "pager-table.rs", "rain-table.rs"]

    static var cacheRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/mixVI")
    }

    static var larpDir: URL {
        cacheRoot.appendingPathComponent("larp")
    }

    static func larpTableCount() -> Int {
        let fm = FileManager.default
        // mixVI writes the generated tables into a generated-<build> folder.
        let generated = ((try? fm.contentsOfDirectory(atPath: larpDir.path)) ?? [])
            .filter { $0.hasPrefix("generated-") }
            .map { larpDir.appendingPathComponent($0) }
        return larpFiles.filter { name in
            ([larpDir] + generated).contains { fm.fileExists(atPath: $0.appendingPathComponent(name).path) }
        }.count
    }

    /// Every MIX_* name this checkout's code mentions, so a switch the launcher
    /// sets but mixVI renamed or dropped shows up. Empty when git cannot say.
    static func knownSwitches(root: URL) -> Set<String> {
        let found = Mac.capture("/usr/bin/git", ["grep", "-h", "-o", "-E", "MIX_[A-Z0-9_]+", "--",
                                                 "crates", "tools", "apps", ":(exclude)tools/macos/launcher"], in: root)
        return Set(found.split(separator: "\n").map(String.init))
    }

    static func isRoot(_ url: URL) -> Bool {
        FileManager.default.isExecutableFile(
            atPath: url.appendingPathComponent("tools/macos/play-main-mac.sh").path)
    }

    /// MIXVI_ROOT, then the folder chosen last time, then the checkout the app
    /// was built into (`<root>/target`), or a sibling `src/` checkout.
    static func locate() -> URL? {
        if let env = ProcessInfo.processInfo.environment["MIXVI_ROOT"] {
            let url = URL(fileURLWithPath: env)
            if isRoot(url) { return url }
        }
        // The checkout chosen in the window wins over the one the app was built in.
        if let saved = UserDefaults.standard.string(forKey: "repoRoot") {
            let url = URL(fileURLWithPath: saved)
            if isRoot(url) { return url }
        }
        let bundleDir = Bundle.main.bundleURL.deletingLastPathComponent()
        let candidates = [
            bundleDir.deletingLastPathComponent(),
            bundleDir,
            bundleDir.appendingPathComponent("src"),
        ]
        for candidate in candidates where isRoot(candidate) {
            return candidate
        }
        return nil
    }

    /// The checkouts the window offers: every git worktree of the current
    /// one (`git worktree list`), and the folders added by hand.
    static func checkouts(from root: URL?) -> [Checkout] {
        var found: [Checkout] = []
        if let root {
            var path: String?
            for line in Mac.capture("/usr/bin/git", ["worktree", "list", "--porcelain"], in: root).components(separatedBy: "\n") {
                if line.hasPrefix("worktree ") {
                    path = String(line.dropFirst("worktree ".count))
                } else if line.hasPrefix("branch "), let p = path {
                    let branch = line.dropFirst("branch refs/heads/".count)
                    found.append(Checkout(url: URL(fileURLWithPath: p), branch: String(branch)))
                    path = nil
                } else if line == "detached", let p = path {
                    found.append(Checkout(url: URL(fileURLWithPath: p), branch: "detached"))
                    path = nil
                }
            }
        }
        for extra in UserDefaults.standard.stringArray(forKey: "extraRoots") ?? [] {
            let url = URL(fileURLWithPath: extra)
            guard !found.contains(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) else { continue }
            let branch = Mac.capture("/usr/bin/git", ["branch", "--show-current"], in: url)
            found.append(Checkout(url: url, branch: branch.isEmpty ? "?" : branch))
        }
        if let root, !found.contains(where: { $0.url.standardizedFileURL == root.standardizedFileURL }) {
            let branch = Mac.capture("/usr/bin/git", ["branch", "--show-current"], in: root)
            found.insert(Checkout(url: root, branch: branch.isEmpty ? "detached" : branch), at: 0)
        }
        return found.filter { isRoot($0.url) }
    }

    /// The checks the window lists, in the order setup.sh makes things,
    /// followed by optional runtime accelerators (larp tables, DirectStorage).
    static func checks(root: URL, gameDir: String?) -> [Check] {
        let fm = FileManager.default
        func has(_ path: String) -> Bool { fm.fileExists(atPath: root.appendingPathComponent(path).path) }
        let wine = "target/wine-cx"
        var list = [
            Check(id: "Wine", ok: fm.isExecutableFile(atPath: root.appendingPathComponent("\(wine)/bin/wine").path),
                  detail: "CrossOver Wine built by setup.sh"),
            Check(id: "D3DMetal", ok: has("\(wine)/lib/external/D3DMetal.framework"),
                  detail: "from Apple's Game Porting Toolkit"),
            Check(id: "Mix", ok: has("target/x86_64-pc-windows-gnullvm/release/mix.exe"),
                  detail: "the runtime, built by setup.sh"),
            Check(id: "Metal bridge",
                  ok: has("target/metal/x86_64-unix/mix_metal.so")
                      && has("target/metal/x86_64-windows/mix_metal.dll"),
                  detail: "built by tools/macos/metal-bridge.sh"),
        ]
        let exe = gameDir.flatMap { GameDir.exe(in: URL(fileURLWithPath: $0)) }
        list.append(Check(id: "Game", ok: exe != nil,
                          detail: gameDir == nil ? "choose your game folder"
                              : exe.map { "\($0.lastPathComponent) in the chosen folder" }
                              ?? "no executable named by MicrosoftGame.config in the chosen folder"))

        let larpCount = larpTableCount()
        list.append(Check(
            id: "larp tables",
            ok: larpCount == larpFiles.count,
            detail: larpCount == larpFiles.count
                ? "mip, pager, and rain tables cached"
                : "Mip, pager, and rain tables are generated at launch for the supported Series build.",
            required: false))

        let dstorage = cacheRoot.appendingPathComponent("dstorage-store")
        let hasDStorage = fm.fileExists(atPath: dstorage.path)
        list.append(Check(
            id: "DirectStorage SSD cache",
            ok: hasDStorage,
            detail: hasDStorage ? "active in ~/Library/Caches/mixVI/dstorage-store"
                : "created automatically on first launch when ≥ 24 GB free",
            required: false))

        return list
    }

    static func directorySize(_ url: URL) -> UInt64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles])
        else { return 0 }
        var total: UInt64 = 0
        // The pool frees each file's URL as it goes: the caches hold tens of
        // thousands of files, which otherwise stay in memory after the scan.
        for case let fileURL as URL in enumerator {
            autoreleasepool {
                if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                   values.isRegularFile == true, let size = values.fileSize {
                    total += UInt64(size)
                }
            }
        }
        return total
    }

    static func cacheFolders(logDir: URL) -> [CacheFolder] {
        let fm = FileManager.default
        let specs: [(String, String, String, URL)] = [
            ("shaders", "Shader & pipeline cache",
             "Shared by every build. Without it the next launch prepares shaders again (~11–20 min).",
             cacheRoot.appendingPathComponent("Radicle")),
            ("dstorage", "DirectStorage store",
             "Finished SSD reads kept locally so replayed routes load much faster.",
             cacheRoot.appendingPathComponent("dstorage-store")),
            ("larp", "larp tables",
             "Generated from a local larp source; kept outside every git checkout.",
             larpDir),
            ("logs", "Launcher logs",
             "Play, setup and update logs written by the launcher.",
             logDir),
        ]
        return specs.map { id, title, detail, url in
            let exists = fm.fileExists(atPath: url.path)
            let bytes = exists ? directorySize(url) : 0
            return CacheFolder(id: id, title: title, detail: detail, url: url, bytes: bytes, exists: exists)
        }
    }
}

/// `game_dir` in mix.toml, which holds a Wine path (`Z:\Users\...`).
enum GameDir {
    /// The executable the folder's MicrosoftGame.config (the GDK package
    /// manifest) names, if it is there.
    static func exe(in dir: URL) -> URL? {
        file(in: dir, #"<Executable\s[^>]*\bName="([^"]+)""#)
    }

    /// The splash image the manifest names, if it is there.
    static func splash(in dir: URL) -> URL? {
        file(in: dir, #"\bSplashScreenImage="([^"]+)""#)
    }

    private static func file(in dir: URL, _ pattern: String) -> URL? {
        guard let text = try? String(contentsOf: dir.appendingPathComponent("MicrosoftGame.config"), encoding: .utf8),
              let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text)
        else { return nil }
        let url = dir.appendingPathComponent(String(text[range]))
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func read(config: URL) -> String? {
        guard let text = try? String(contentsOf: config, encoding: .utf8) else { return nil }
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("game_dir"), let eq = trimmed.firstIndex(of: "=") else { continue }
            var value = trimmed[trimmed.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if value.count >= 2, let quote = value.first, quote == "'" || quote == "\"", value.last == quote {
                value = String(value.dropFirst().dropLast())
            }
            return unixPath(value)
        }
        return nil
    }

    static func unixPath(_ wine: String) -> String {
        var path = wine
        if path.uppercased().hasPrefix("Z:") { path.removeFirst(2) }
        return path.replacingOccurrences(of: "\\", with: "/")
    }

    static func winePath(_ unix: String) -> String {
        "Z:" + unix.replacingOccurrences(of: "/", with: "\\")
    }

    /// Replaces the `game_dir` line, or adds one under `[paths]`. A missing
    /// mix.toml starts from mix.example.toml, as setup.sh does.
    static func write(_ unix: String, config: URL, example: URL) throws {
        guard !unix.contains("'"), !unix.contains("\n") else {
            throw LauncherError("mix.toml cannot hold a folder path with a quote or a line break in it.")
        }
        let text = try (try? String(contentsOf: config, encoding: .utf8))
            ?? String(contentsOf: example, encoding: .utf8)
        try updated(text, unix: unix).write(to: config, atomically: true, encoding: .utf8)
    }

    static func updated(_ text: String, unix: String) -> String {
        let line = "game_dir = '\(winePath(unix))'"
        var lines = text.components(separatedBy: "\n")
        if let i = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("game_dir") }) {
            lines[i] = line
        } else if let i = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "[paths]" }) {
            lines.insert(line, at: i + 1)
        } else {
            lines.insert(contentsOf: ["[paths]", line, ""], at: 0)
        }
        return lines.joined(separator: "\n")
    }
}
