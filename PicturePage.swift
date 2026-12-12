// The Picture page of the launcher window.
import Charts
import SwiftUI

extension ContentView {
    var picturePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeader("Picture", subtitle: "Game folder, resolution, upscaling, ray tracing and display")
            gameSection
            graphicsSection
            qualitySection
            displaySection
        }
    }

    var gameSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Game folder & saves", systemImage: "folder.fill").font(.headline)
            HStack {
                Text(model.gameDir.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "Not chosen yet")
                    .font(.callout).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(model.gameDir == nil ? .white.opacity(0.72) : .white)
                Spacer()
                Button("Choose…") { model.chooseGame() }.glassButton().disabled(model.busy)
            }
            HStack {
                Menu {
                    Button("Usual saves") { model.selectedSave = "" }
                    ForEach(model.saveProfiles, id: \.self) { path in
                        Button(URL(fileURLWithPath: path).lastPathComponent) { model.selectedSave = path }
                    }
                    Divider()
                    Button("Add save folder…") { model.addSaveProfile() }
                } label: {
                    Label(model.selectedSave.isEmpty ? "Usual saves" : URL(fileURLWithPath: model.selectedSave).lastPathComponent, systemImage: "folder")
                }
                .disabled(model.busy || Mac.gameRunning)
                .help(model.selectedSave.isEmpty ? "Use this build's saves" : model.selectedSave)
                Spacer()
                Button("Import save…") { model.importSave() }
                    .glassButton()
                    .disabled(model.saveProviderFolder == nil || model.busy)
                Button(model.backingUpSaves ? "Backing up…" : "Back up saves") { model.backupSaves() }
                    .glassButton()
                    .disabled(model.savesFolder == nil || model.activity == .playing || model.backingUpSaves)
                Button {
                    NSWorkspace.shared.open(model.backupFolder)
                } label: { Image(systemName: "folder") }
                    .glassButton()
                    .help("Open the backups folder")
                    .disabled(!FileManager.default.fileExists(atPath: model.backupFolder.path))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var graphicsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Resolution & MetalFX", systemImage: "display").font(.headline)
                Spacer()
                Menu(model.presetName ?? "Custom") {
                    ForEach(Graphics.presets) { preset in
                        Button("\(preset.id) — \(preset.detail)") { model.apply(preset) }
                    }
                }
                .menuStyle(.button)
                .glassButton()
                .fixedSize()
            }
            Picker("Console", selection: $model.console) {
                Text("Xbox Series S").tag("series-s")
                Text("Xbox Series X").tag("series-x")
            }
            .pickerStyle(.segmented)
            Picker("Game output", selection: $model.titleOutput) {
                ForEach(Graphics.outputs, id: \.self) { Text($0.replacingOccurrences(of: "x", with: "×")).tag($0) }
            }
            HStack {
                Text("Render scale")
                Slider(value: $model.renderScale, in: 0.5...1.0, step: 0.05)
                Text("\(Int((model.renderScale * 100).rounded()))%").monospacedDigit().frame(width: 40, alignment: .trailing)
            }
            Picker("MetalFX upscale to", selection: $model.upscale) {
                Text("Off").tag("off")
                ForEach(Graphics.upscales, id: \.self) { Text($0.replacingOccurrences(of: "x", with: "×")).tag($0) }
            }
            if model.upscale != "off" {
                HStack {
                    Text("MetalFX sharpen")
                    Slider(value: $model.metalFXSharpen, in: 0.0...0.5, step: 0.05)
                    Text(model.metalFXSharpen < 0.005 ? "Off" : String(format: "%.2f", model.metalFXSharpen))
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
            }
            Text("Scene \(model.sceneSize) → game \(model.titleOutput.replacingOccurrences(of: "x", with: "×"))"
                + (model.upscale == "off" ? "" : " → screen \(model.upscale.replacingOccurrences(of: "x", with: "×"))"))
                .font(.caption).foregroundStyle(.white.opacity(0.72))
            if let warning = model.graphicsWarning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
        .controlSize(.small)
        .disabled(model.busy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var qualitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Lighting & post-processing", systemImage: "sparkles").font(.headline)
            Toggle("Ray tracing", isOn: $model.rayTracing)
            Toggle("Ray-traced shadows", isOn: $model.rayShadows)
                .disabled(!model.rayTracing)
                .padding(.leading, 14)
            Toggle("Depth of field", isOn: $model.depthOfField)
            Text("Turning ray tracing off is faster but flatter; screen-space shadows stay when only ray-traced shadows are off.")
                .font(.caption).foregroundStyle(.white.opacity(0.72))
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(model.busy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var displaySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Window & HUD", systemImage: "macwindow").font(.headline)
            Picker("Performance HUD", selection: $model.hudMode) {
                ForEach(HUDMode.allCases) { mode in Text(mode.label).tag(mode) }
            }
            .pickerStyle(.segmented)
            Toggle("Fullscreen on launch (MIX_FULLSCREEN=1)", isOn: $model.fullscreen)
            Toggle("macOS Game Mode", isOn: $model.gameMode)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(model.busy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
