// The Performance page of the launcher window.
import Charts
import SwiftUI

extension ContentView {
    var performancePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeader("Performance", subtitle: "Memory budgets, larp comparison toggles and runtime options")
            memorySection
            compareSection
            runtimeOptionsSection
        }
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

    var runtimeOptionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Runtime & extra switches", systemImage: "slider.horizontal.3").font(.headline)
            Toggle("Open live log in Terminal (MIX_LOG_WINDOW=1)", isOn: $model.logWindow)
            Toggle("Discord Rich Presence", isOn: $model.discordRPC)
            Toggle("Skip intro movies (Bink)", isOn: $model.skipBink)
            Toggle("Smooth frame pacing (cuts driving stutter on M4)", isOn: $model.smoothPacing)
            Toggle("Metal 2x Frame Generation (30+ FPS feel, crisp UI)", isOn: $model.frameGen)
            Toggle("TAA Ghosting Fix (MIX_GHOST_FIX=1)", isOn: $model.ghostFix)
            Toggle("Battery Saver / Eco mode (fewer wakeups & P-core boost)", isOn: $model.batterySaver)
            Toggle("Stall / freeze diagnostics (0% overhead)", isOn: $model.stallDiagnostics)
            Toggle("Rebuild the shader cache on this launch (slow)", isOn: $model.rebuildCache)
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
