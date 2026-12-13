// The Game page of the launcher window.
import Charts
import SwiftUI

extension ContentView {
    var gamePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeader("Game", subtitle: "Game folder, saves, console and start-up")
            gameSection
            consoleSection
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
                saveMenu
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

    /// The save the next Play loads; shown on the Game page and the Home banner.
    var saveMenu: some View {
        Menu {
            ForEach([""] + model.saveProfiles, id: \.self) { path in
                let name = path.isEmpty ? "Usual saves" : URL(fileURLWithPath: path).lastPathComponent
                Button { model.selectedSave = path } label: {
                    if path == model.selectedSave { Label(name, systemImage: "checkmark") } else { Text(name) }
                }
            }
            Divider()
            Button("Add save folder…") { model.addSaveProfile() }
        } label: {
            Label(model.selectedSave.isEmpty ? "Usual saves" : URL(fileURLWithPath: model.selectedSave).lastPathComponent, systemImage: "folder")
        }
        .disabled(model.busy || Mac.gameRunning)
        .help(model.selectedSave.isEmpty ? "Use this build's saves" : model.selectedSave)
    }

    var consoleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Console & start-up", systemImage: "play.rectangle").font(.headline)
            Picker("Console", selection: $model.console) {
                Text("Xbox Series S").tag("series-s")
                Text("Xbox Series X").tag("series-x")
            }
            .pickerStyle(.segmented)
            Toggle("Skip intro movies (Bink)", isOn: $model.skipBink)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(model.busy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
