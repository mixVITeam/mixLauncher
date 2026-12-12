// Run history: saved runs, log summaries and live samples.
import AppKit
import Foundation
import GameController
import SwiftUI
import UniformTypeIdentifiers

/// A persisted run entry shown in the Runs page.
struct SavedRun: Identifiable, Codable {
    let id: UUID
    let date: Date
    let build: String
    let settings: String
    let logPath: String
    let samples: Int
    let medianFPS: Double?
    let lowFPS: Double?
    let peakMiB: Int?
    let peakDeviceMiB: Int?
    let seconds: Int?
    let outOfMemory: Int
    let gpuErrors: Int

    var summary: RunSummary {
        RunSummary(
            samples: samples, medianFPS: medianFPS, lowFPS: lowFPS,
            peakMiB: peakMiB, peakDeviceMiB: peakDeviceMiB,
            outOfMemory: outOfMemory, gpuErrors: gpuErrors, seconds: seconds)
    }
}

enum RunsStore {
    static var storeURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/mixVI/runs.json")
    }

    static func load() -> [SavedRun] {
        guard let data = try? Data(contentsOf: storeURL),
              let decoded = try? JSONDecoder().decode([SavedRun].self, from: data)
        else { return [] }
        return decoded
    }

    static func save(_ runs: [SavedRun]) {
        let dir = storeURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(Array(runs.prefix(50))) {
            try? data.write(to: storeURL, options: .atomic)
        }
    }
}

/// What a play log says about the run, from the lines the runtime already prints.
struct RunSummary {
    var samples = 0
    var medianFPS: Double?
    var lowFPS: Double?
    var peakMiB: Int?
    var peakDeviceMiB: Int?
    var outOfMemory = 0
    var gpuErrors = 0
    var seconds: Int?
    // The memory and picture settings the run reported, whoever chose them.
    var textureCacheMiB: Int?
    var fullCopiesMiB: Int?
    var gpuBudgetMiB: Int?
    var workingSetMiB: Int?
    var renderSize: String?
    var outputSize: String?
    var drawable: String?

    static func parse(_ raw: String) -> RunSummary {
        let text = raw.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
        var fps: [Double] = []
        var peak: Int?
        var peakDevice: Int?
        var first: Date?
        var last: Date?
        var summary = RunSummary()
        let stamp = ISO8601DateFormatter()
        stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        for line in text.components(separatedBy: "\n") {
            if line.contains("OutOfMemory") { summary.outOfMemory += 1 }
            if line.contains("(MIX_METAL_TEXTURE_CACHE_MB)") {
                summary.textureCacheMiB = field("total_mib", in: line).flatMap(Int.init)
            }
            if let value = field("full_mib", in: line).flatMap(Int.init) { summary.fullCopiesMiB = value }
            if let value = field("budget_mib", in: line).flatMap(Int.init) { summary.gpuBudgetMiB = value }
            if let value = field("working_set_mib", in: line).flatMap(Int.init) { summary.workingSetMiB = value }
            if summary.renderSize == nil, line.contains("resolution: render scale"),
               let match = line.range(of: #"(\d+x\d+) render.* for the (\d+x\d+) output"#, options: .regularExpression) {
                let sizes = line[match].split(separator: " ").map(String.init)
                    .filter { $0.range(of: "^[0-9]+x[0-9]+$", options: .regularExpression) != nil }
                if sizes.count >= 2 { summary.renderSize = sizes[0]; summary.outputSize = sizes[1] }
            }
            guard line.contains("metal frame summary"),
                  let frameFPS = field("fps", in: line).flatMap(Double.init) else { continue }
            if summary.drawable == nil { summary.drawable = field("drawable", in: line) }
            fps.append(frameFPS)
            if let value = field("wrapped_mib", in: line).flatMap(Int.init) { peak = max(peak ?? 0, value) }
            if let value = field("device_mib", in: line).flatMap(Int.init) { peakDevice = max(peakDevice ?? 0, value) }
            if let value = field("gpu_errors", in: line).flatMap(Int.init) { summary.gpuErrors = max(summary.gpuErrors, value) }
            if let token = line.split(separator: " ").first, let date = stamp.date(from: String(token)) {
                first = first ?? date
                last = date
            }
        }
        summary.samples = fps.count
        if !fps.isEmpty {
            let sorted = fps.sorted()
            summary.medianFPS = sorted[sorted.count / 2]
            summary.lowFPS = sorted[sorted.count / 10]
        }
        summary.peakMiB = peak
        summary.peakDeviceMiB = peakDevice
        if let first, let last { summary.seconds = Int(last.timeIntervalSince(first)) }
        return summary
    }

    /// A short plain-text report, to paste into a chat or an issue.
    func report(mac: String, settings: String?) -> String {
        func mb(_ v: Int?) -> String { v.map { "\($0) MiB" } ?? "–" }
        var lines = ["mixVI run on \(mac)"]
        if let settings { lines.append(settings) }
        if let renderSize, let outputSize {
            lines.append("Picture: \(renderSize) scene → \(outputSize) game" + (drawable.map { " → \($0) screen" } ?? ""))
        }
        lines.append(String(format: "FPS: median %.1f, low 10%% %.1f over %d s",
                            medianFPS ?? 0, lowFPS ?? 0, seconds ?? 0))
        let peakDetail = peakDeviceMiB.map { "device peak \($0) MiB, wrapped peak \(mb(peakMiB))" }
            ?? "wrapped peak \(mb(peakMiB))"
        lines.append("GPU memory: \(peakDetail), budget \(mb(gpuBudgetMiB)) of a \(mb(workingSetMiB)) working set")
        lines.append("Texture cache: \(mb(textureCacheMiB))"
                     + (fullCopiesMiB.map { ", \($0) MiB for speculative full-res copies" } ?? ""))
        lines.append("Errors: OOM \(outOfMemory == 0 ? "none" : String(outOfMemory)), GPU \(gpuErrors == 0 ? "none" : String(gpuErrors))")
        return lines.joined(separator: "\n")
    }

    static func field(_ name: String, in line: String) -> String? {
        guard let range = line.range(of: " \(name)=") else { return nil }
        return String(line[range.upperBound...].prefix { !$0.isWhitespace })
    }
}

/// One `metal frame summary` line while a game runs.
struct LivePoint: Identifiable {
    let id: Int
    let fps: Double
    let gib: Double
    let gpuErrors: Int
}

/// Turns the end of a run's or a prewarm's log into what went wrong and
/// what to do, for the cases the scripts and the runtime report.
enum Diagnosis {
    static func explain(_ log: String) -> String? {
        let text = log.suffix(400_000)
        func has(_ s: String) -> Bool { text.range(of: s, options: .caseInsensitive) != nil }
        if has("No space left on device") {
            return "The disk is full. Free some space (see Storage), then try again."
        }
        if has("OutOfMemory") || has("out of memory") {
            return "The game ran out of memory. Lower Render scale in Graphics or the GPU memory budget in Advanced, turn on Viewed mips only, and close other apps."
        }
        if has("could not save every queued Metal pipeline") || has("did not finish resolving native Metal pipelines")
            || unresolvedPipelines(text) {
            return "Some shaders could not be prepared. A switch in Extra switches may be one the Metal converter refuses: remove recent ones and prepare shaders again. If it repeats, turn on Rebuild the shader cache in Storage."
        }
        if has("archive retry did not report archive writes") || has("prepared shaders or Metal archives are missing")
            || has("pipeline archive writes failed") {
            return "The shader cache could not be saved. Turn on Rebuild the shader cache in Storage and prepare shaders again."
        }
        if has("panicked at") {
            return "mixVI crashed. Use Copy report in Runs and share it with the log."
        }
        return nil
    }

    /// "prebuild resolved N of M queued pipelines" with N below M.
    private static func unresolvedPipelines(_ text: Substring) -> Bool {
        guard let range = text.range(of: #"resolved (\d+) of (\d+) queued pipelines"#, options: [.regularExpression, .backwards])
        else { return false }
        let numbers = text[range].split(separator: " ").compactMap { Int($0) }
        return numbers.count == 2 && numbers[0] < numbers[1]
    }
}
