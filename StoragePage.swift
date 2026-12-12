// The Storage page of the launcher window: a bar of what the caches take
// on the disk, like the one in macOS settings, then each cache to clear.
import Charts
import SwiftUI

extension ContentView {
    var storagePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                pageHeader("Storage", subtitle: "What the game's caches take on this Mac, and clearing them")
                Spacer()
                Button("Prepare shaders") { model.prewarmShaders() }
                    .glassButton().controlSize(.small).disabled(model.busy || !model.ready || model.extraValidationError != nil)
                Button(model.scanningCaches ? "Scanning…" : "Refresh sizes") { model.refreshCaches() }
                    .glassButton().controlSize(.small).disabled(model.scanningCaches)
            }
            storageBar
            ForEach(model.caches) { cache in
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(cache.title).font(.headline)
                            Spacer()
                            Text(cache.formattedSize).font(.callout.weight(.semibold)).monospacedDigit()
                        }
                        Text(cache.detail).font(.caption).foregroundStyle(.white.opacity(0.75))
                        Text((cache.url.path as NSString).abbreviatingWithTildeInPath)
                            .font(.caption2).foregroundStyle(.white.opacity(0.55))
                    }
                    VStack(spacing: 6) {
                        Button("Show") { NSWorkspace.shared.activateFileViewerSelecting([cache.url]) }
                            .glassButton().controlSize(.small).disabled(!cache.exists)
                        Button("Trash") { model.trashCache(cache) }
                            .glassButton().controlSize(.small).disabled(!cache.exists || model.busy)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
            Text("The game must be closed to clear a cache. Items go to the Trash, so empty it to free disk space.")
                .font(.caption).foregroundStyle(.white.opacity(0.72))
            shaderCacheSection
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("larp tables", systemImage: "doc.badge.gearshape").font(.headline)
                    Spacer()
                    Text("\(Repo.larpTableCount()) of \(Repo.larpFiles.count) cached")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text("MIXVI generates mip, pager, and rain tables at launch. A local larp source folder can supply the optional shader patch table.")
                    .font(.caption).foregroundStyle(.white.opacity(0.75))
                if let src = model.larpSource {
                    Text("Last source: \((src as NSString).abbreviatingWithTildeInPath)")
                        .font(.caption2).foregroundStyle(.white.opacity(0.65))
                }
                HStack {
                    Button("Import from larp source…") { model.writeLarpTables() }
                        .glassButton()
                        .disabled(model.busy)
                    Button("Reveal folder") { NSWorkspace.shared.open(Repo.larpDir) }
                        .glassButton()
                        .disabled(!FileManager.default.fileExists(atPath: Repo.larpDir.path))
                }
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    /// A colour per cache, in the order the bar and its legend list them.
    func storageColor(_ id: String) -> Color {
        switch id {
        case "shaders": .red
        case "dstorage": .orange
        case "larp": .yellow
        case "logs": .green
        case "game": .blue
        default: .teal
        }
    }

    /// One bar per volume: the home one with the caches (and the game when
    /// it is there), and a second one when the game is on another disk.
    var storageBar: some View {
        let caches = model.caches.filter(\.exists)
        var home = caches.map { (id: $0.id, title: $0.title, bytes: Double($0.bytes)) }
        var other: [(id: String, title: String, bytes: Double)] = []
        if let game = model.gameBytes {
            let segment = (id: "game", title: "Game", bytes: Double(game))
            if model.gameDisk == nil { home.insert(segment, at: 0) } else { other = [segment] }
        }
        return VStack(alignment: .leading, spacing: 16) {
            diskBar(model.disk, home)
            if let gameDisk = model.gameDisk {
                Divider()
                diskBar(gameDisk, other)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    func diskBar(_ volume: Volume?, _ segments: [(id: String, title: String, bytes: Double)]) -> some View {
        let total = Double(volume?.total ?? 0)
        let free = Double(volume?.free ?? 0)
        let rest = max(0, total - free - segments.reduce(0) { $0 + $1.bytes })
        let size = { (bytes: Double) in ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(volume?.name ?? "Disk", systemImage: "internaldrive").font(.headline)
                Spacer()
                if total > 0 {
                    Text("\(size(total - free)) of \(size(total)) used")
                        .font(.callout).foregroundStyle(.white.opacity(0.75))
                }
            }
            GeometryReader { geo in
                HStack(spacing: 1) {
                    if total > 0 {
                        ForEach(segments, id: \.id) { segment in
                            Rectangle().fill(storageColor(segment.id))
                                .frame(width: max(2, geo.size.width * segment.bytes / total))
                        }
                        Rectangle().fill(.white.opacity(0.35))
                            .frame(width: geo.size.width * rest / total)
                        ZStack {
                            Rectangle().fill(.white.opacity(0.12))
                            Text(size(free)).font(.caption.weight(.semibold)).lineLimit(1)
                        }
                    } else {
                        Rectangle().fill(.white.opacity(0.12))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .frame(height: 24)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(segments, id: \.id) { segment in
                    HStack(spacing: 5) {
                        Circle().fill(storageColor(segment.id)).frame(width: 8, height: 8)
                        Text("\(segment.title) \(size(segment.bytes))")
                    }
                }
                HStack(spacing: 5) {
                    Circle().fill(.white.opacity(0.35)).frame(width: 8, height: 8)
                    Text(model.scanningCaches ? "Calculating…" : "Other")
                }
            }
            .font(.caption).foregroundStyle(.white.opacity(0.8))
        }
    }

    var shaderCacheSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Shader cache", systemImage: "cpu").font(.headline)
            Toggle("Rebuild the shader cache on this launch (slow)", isOn: $model.rebuildCache)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(model.busy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
