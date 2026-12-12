// The Mac itself: chip, memory, processes and the running game.
import AppKit
import Foundation
import GameController
import SwiftUI
import UniformTypeIdentifiers

enum Mac {
    static var memoryGB: Int { Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824).rounded()) }

    static var chip: String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "Mac" }
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }

    /// The kernel's memory pressure: 1 normal, 2 warning, 4 critical.
    static var pressureLevel: Int {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 ? Int(level) : 1
    }

    static var swapGiB: Double {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return 0 }
        return Double(usage.xsu_used) / 1_073_741_824
    }

    /// Runs a short command and returns what it printed.
    static func capture(_ path: String, _ args: [String], in dir: URL? = nil) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        if let dir { process.currentDirectoryURL = dir }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The game's own bundle (tools/macos/run-game-mode.sh) is running.
    static var game: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "org.mixvi.game").first
    }

    static var gameRunning: Bool { game != nil }

    /// Every process started under `pid`, deepest first.
    static func descendants(of pid: pid_t) -> [pid_t] {
        var children: [pid_t: [pid_t]] = [:]
        for row in capture("/bin/ps", ["-A", "-o", "pid=,ppid="]).components(separatedBy: "\n") {
            let parts = row.split(separator: " ").compactMap { pid_t($0) }
            if parts.count == 2 { children[parts[1], default: []].append(parts[0]) }
        }
        var order: [pid_t] = []
        func walk(_ p: pid_t) { for c in children[p] ?? [] { walk(c); order.append(c) } }
        walk(pid)
        return order
    }
}
