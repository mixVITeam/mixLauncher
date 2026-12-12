// The Advanced page of the launcher window: storage, builds, memory,
// test options and appearance, in that order.
import Charts
import SwiftUI

extension ContentView {
    var advancedPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                pageHeader("Advanced", subtitle: "Storage, builds, memory, test options and appearance")
                Spacer()
                Button("Prepare shaders") { model.prewarmShaders() }
                    .glassButton().controlSize(.small).disabled(model.busy || !model.ready || model.extraValidationError != nil)
                Button(model.scanningCaches ? "Scanning…" : "Refresh sizes") { model.refreshCaches() }
                    .glassButton().controlSize(.small).disabled(model.scanningCaches)
            }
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
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Builds on this Mac", systemImage: "arrow.triangle.branch").font(.headline)
                    Spacer()
                    Button("Add folder…") { model.chooseRepo() }.glassButton().controlSize(.small).disabled(model.busy)
                }
                ForEach(model.checkouts) { checkout in
                    let active = checkout == model.currentCheckout
                    HStack {
                        Image(systemName: active ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(active ? model.theme.accent : .white.opacity(0.4))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(checkout.name) · \(checkout.branch)").font(.callout.weight(.semibold))
                            Text((checkout.url.path as NSString).abbreviatingWithTildeInPath)
                                .font(.caption2).foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        if !active {
                            Button("Use") { model.select(checkout.url) }.glassButton().controlSize(.small).disabled(model.busy)
                        }
                    }
                    .padding(10)
                    .background(active ? .white.opacity(0.12) : .black.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                }
                HStack(spacing: 10) {
                    Button(model.updates ?? "Check for updates") { model.checkUpdates() }.glassButton()
                    Button("Update & rebuild") { model.update() }.glassButton(prominent: true).disabled(model.busy)
                    Button("Clean rebuild…") { confirmCleanRebuild = true }.glassButton().disabled(model.busy)
                }
                .controlSize(.small)
                Text("For a big change upstream, use Clean rebuild: a fresh clone beside this one, built from zero, with this build's game folder and saves.")
                    .font(.caption).foregroundStyle(.white.opacity(0.72))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            memorySection
            compareSection
            advancedOptionsSection
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(LauncherTheme.allCases) { item in
                    let active = model.theme == item && !model.useSplash
                    Button {
                        model.useSplash = false
                        model.theme = item
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            LinearGradient(colors: [item.colors[0], item.colors[4], item.colors[8]],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                                .frame(height: 54)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(alignment: .topTrailing) {
                                    if active {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(.white)
                                            .padding(6)
                                    }
                                }
                            Text(item.title).font(.callout.weight(.semibold))
                            Text(item.subtitle).font(.caption2).foregroundStyle(.white.opacity(0.72))
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(active ? .white.opacity(0.16) : .black.opacity(0.22),
                                    in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(active ? item.accent.opacity(0.85) : .white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Use game splash as window background (from your game folder)", isOn: $model.useSplash)
                    .toggleStyle(.switch)
                    .disabled(model.splashURL == nil)
                Text(model.splashURL == nil
                     ? "Choose your game folder in Game first to enable its splash as background."
                     : "Read directly from your game folder at runtime; never copied into the repository.")
                    .font(.caption).foregroundStyle(.white.opacity(0.72))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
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

    var memorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Memory & texture cache", systemImage: "memorychip").font(.headline)
            Picker("GPU memory budget", selection: $model.gpuBudgetMB) {
                Text("Launcher default").tag(0)
                ForEach(model.budgetChoices, id: \.self) { mb in
                    Text(mb == 11100 ? "10.8 GB (measured on 16 GB)" : String(format: "%.0f GB", Double(mb) / 1024)).tag(mb)
                }
            }
            Picker("Texture cache", selection: $model.textureCacheMB) {
                Text("Launcher default").tag(0)
                ForEach(model.textureChoices, id: \.self) { mb in
                    Text(mb == 6144 ? "6.0 GB (measured on 24 GB)" : String(format: "%.1f GB", Double(mb) / 1024)).tag(mb)
                }
            }
            Text("More memory keeps more of the world and sharper textures resident. On \(model.memoryGB) GB the choices stop at what the Mac can hold.")
                .font(.caption).foregroundStyle(.white.opacity(0.72))
        }
        .controlSize(.small)
        .disabled(model.busy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var compareSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Compare options (larp & streaming)", systemImage: "arrow.left.arrow.right").font(.headline)
            Toggle("larp streamed textures (MIX_LARP_MIPS)", isOn: $model.larpMips)
            Toggle("larp lane pairs (cascade shadows)", isOn: $model.larpLanePairs)
            Toggle("larp rain height range", isOn: $model.larpRain)
            Divider()
            Toggle("Viewed mips only (less memory on 16 GB)", isOn: $model.viewedMips)
            Toggle("Fix mips a view names later", isOn: $model.viewedMipFix)
                .disabled(!model.viewedMips)
                .padding(.leading, 14)
            Text("The larp pieces are on by default; turn one off to compare. Viewed mips keeps only the texture levels the game shows, saving memory on 16 GB Macs.")
                .font(.caption).foregroundStyle(.white.opacity(0.72))
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(model.busy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var advancedOptionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Diagnostics & extra switches", systemImage: "slider.horizontal.3").font(.headline)
            Toggle("Open live log in Terminal (MIX_LOG_WINDOW=1)", isOn: $model.logWindow)
            Toggle("Discord Rich Presence", isOn: $model.discordRPC)
            Toggle("Battery Saver / Eco mode (fewer wakeups & P-core boost)", isOn: $model.batterySaver)
            Toggle("Stall / freeze diagnostics (0% overhead)", isOn: $model.stallDiagnostics)
            DisclosureGroup("Extra switches") {
                TextEditor(text: $model.extra)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.white)
                    .frame(minHeight: 68)
                    .scrollContentBackground(.hidden)
                    .inputWell()
                if let validationError = model.extraValidationError {
                    Label(validationError, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                } else {
                    Text("One MIX_NAME=value a line. They win over every setting in the launcher.")
                        .font(.caption).foregroundStyle(.white.opacity(0.72))
                }
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(model.busy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
