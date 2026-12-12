// The Runs page of the launcher window.
import Charts
import SwiftUI

extension ContentView {
    var runsPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeader("Runs", subtitle: "Recorded sessions started from Play, with FPS and Metal memory peaks")
            if model.runs.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Label("No runs recorded yet", systemImage: "chart.xyaxis.line").font(.headline)
                    Text("Runs started from Play appear here with their numbers so you can compare builds and switches.")
                        .font(.callout).foregroundStyle(.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            } else {
                ForEach(model.runs) { entry in
                    runRow(entry, isBest: entry.id == model.bestMedianRunID)
                }
            }
        }
    }

    func runRow(_ entry: SavedRun, isBest: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(entry.build).font(.callout.weight(.semibold))
                        if isBest {
                            Text("Best median")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(model.theme.accent.opacity(0.35), in: Capsule())
                        }
                    }
                    Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2).foregroundStyle(.white.opacity(0.65))
                }
                Spacer()
                HStack(spacing: 14) {
                    metricBadge("Median", entry.medianFPS.map { String(format: "%.1f fps", $0) } ?? "–")
                    metricBadge("Low 10%", entry.lowFPS.map { String(format: "%.1f fps", $0) } ?? "–")
                    metricBadge("Peak", (entry.peakDeviceMiB ?? entry.peakMiB).map { String(format: "%.1f GB", Double($0) / 1024) } ?? "–")
                }
            }
            if !entry.settings.isEmpty {
                Text(entry.settings.replacingOccurrences(of: "\n", with: " · "))
                    .font(.caption).foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2)
            }
            HStack(spacing: 8) {
                if let s = entry.seconds {
                    Text("\(s / 60)m \(s % 60)s").font(.caption2).foregroundStyle(.white.opacity(0.65))
                }
                if entry.outOfMemory > 0 {
                    Text("OOM: \(entry.outOfMemory)").font(.caption2.weight(.semibold)).foregroundStyle(.red)
                }
                if entry.gpuErrors > 0 {
                    Text("GPU err: \(entry.gpuErrors)").font(.caption2.weight(.semibold)).foregroundStyle(.red)
                }
                Spacer()
                Button("Copy report") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(
                        entry.summary.report(mac: "\(model.chip), \(model.memoryGB) GB", settings: entry.settings),
                        forType: .string)
                    model.status = "Report copied"
                }.glassButton().controlSize(.mini)
                if FileManager.default.fileExists(atPath: entry.logPath) {
                    Button("Show log") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.logPath)])
                    }.glassButton().controlSize(.mini)
                }
                Button {
                    model.deleteRun(entry)
                } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white.opacity(0.6))
                    .help("Remove from history")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    func metricBadge(_ title: String, _ value: String) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(.white.opacity(0.6))
            Text(value).font(.callout.weight(.semibold)).monospacedDigit()
        }
    }
}
