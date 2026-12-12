// Save profiles: importing, locating and backing up game saves.
import AppKit
import Foundation
import GameController
import SwiftUI
import UniformTypeIdentifiers

extension LauncherModel {
    func addSaveProfile() {
        guard !busy, !Mac.gameRunning else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.message = "Choose a saves folder containing the XGameSave user folders."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let path = url.resolvingSymlinksInPath().path
        let user = url.appendingPathComponent("0009000000000001")
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: user.path, isDirectory: &directory), directory.boolValue,
              FileManager.default.isWritableFile(atPath: path) else {
            error = "Choose a writable saves folder containing 0009000000000001."
            return
        }
        if !saveProfiles.contains(path) { saveProfiles.append(path) }
        selectedSave = path
    }

    var savesFolder: URL? {
        guard let root else { return nil }
        let users = root.appendingPathComponent("target/wineprefix-play/drive_c/users")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: users.path)) ?? []
        return names.sorted().lazy
            .map { users.appendingPathComponent("\($0)/AppData/Local/mix/data") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// The XGameSave provider folder inside the play prefix, if initialized.
    var saveProviderFolder: URL? {
        let fm = FileManager.default
        if !selectedSave.isEmpty {
            let user = URL(fileURLWithPath: selectedSave).appendingPathComponent("0009000000000001")
            return (try? fm.contentsOfDirectory(at: user, includingPropertiesForKeys: [.isDirectoryKey]))?
                .first { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        }
        guard let saves = savesFolder else { return nil }
        let titleDirs = (try? fm.contentsOfDirectory(at: saves, includingPropertiesForKeys: nil)) ?? []
        for title in titleDirs {
            let userRoot = title.appendingPathComponent("saves/0009000000000001")
            if let providers = try? fm.contentsOfDirectory(at: userRoot, includingPropertiesForKeys: nil),
               let provider = providers.first {
                return provider
            }
        }
        return nil
    }

    /// Imports a zipped XGameSave container (e.g. SARC0001~.../v1/...) into the play prefix.
    func importSave() {
        guard !busy, !Mac.gameRunning else {
            error = "Close the game before importing a save."
            return
        }
        guard let dest = saveProviderFolder else {
            error = "Launch the game once first so the save folder is created."
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.message = "Choose a zipped save container or an extracted SARC folder."
        guard panel.runModal() == .OK, let zipURL = panel.url else { return }
        status = "Importing save…"
        Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let staging = fm.temporaryDirectory.appendingPathComponent("mixvi-save-import-\(UUID().uuidString)")
            defer { try? fm.removeItem(at: staging) }
            do {
                try fm.createDirectory(at: staging, withIntermediateDirectories: true)
                var isDirectory: ObjCBool = false
                guard fm.fileExists(atPath: zipURL.path, isDirectory: &isDirectory) else {
                    throw LauncherError("The selected save no longer exists.")
                }
                if isDirectory.boolValue {
                    let name = zipURL.lastPathComponent
                    guard name.range(of: #"^SARC[0-9]{4}(~[0-9a-fA-F]{16})?$"#, options: .regularExpression) != nil else {
                        throw LauncherError("Choose an extracted SARC slot folder.")
                    }
                    let slotName = String(name.prefix(8))
                    let hash = slotName.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
                    let target = staging.appendingPathComponent("\(slotName)~\(String(format: "%016llx", hash))")
                    try fm.copyItem(at: zipURL, to: target)
                    let candidates = ((try? fm.contentsOfDirectory(at: target, includingPropertiesForKeys: nil)) ?? []) + [target]
                    guard candidates.contains(where: { folder in
                        ["manifest", "0", "1"].allSatisfy { file in
                            let values = try? folder.appendingPathComponent(file).resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                            return values?.isRegularFile == true && (values?.fileSize ?? 0) > 0
                        }
                    }) else { throw LauncherError("This SARC folder needs its manifest and both save files.") }
                    if fm.fileExists(atPath: target.appendingPathComponent("manifest").path) {
                        let version = target.appendingPathComponent("v1")
                        try fm.createDirectory(at: version, withIntermediateDirectories: false)
                        for name in ["manifest", "0", "1"] {
                            try fm.moveItem(at: target.appendingPathComponent(name), to: version.appendingPathComponent(name))
                        }
                    }
                } else {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
                proc.arguments = ["-qq", "-o", zipURL.path, "-d", staging.path]
                let errPipe = Pipe()
                proc.standardError = errPipe
                proc.standardOutput = Pipe()
                try proc.run()
                proc.waitUntilExit()
                guard proc.terminationStatus == 0 else {
                    let msg = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    throw LauncherError(msg.isEmpty ? "unzip exited with status \(proc.terminationStatus)." : msg)
                }
                }
                let entries = try fm.contentsOfDirectory(
                    at: staging, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
                ).filter { $0.lastPathComponent != "__MACOSX" }
                guard !entries.isEmpty else {
                    throw LauncherError("Archive contains no save files.")
                }
                // Replace each top-level save entry safely: move existing aside first so
                // a failed copy restores the original save intact.
                var backups: [(original: URL, backup: URL)] = []
                var installed: [URL] = []
                do {
                    for entry in entries {
                        let target = dest.appendingPathComponent(entry.lastPathComponent)
                        if fm.fileExists(atPath: target.path) {
                            let bak = dest.appendingPathComponent(".\(entry.lastPathComponent).mixvi-bak-\(UUID().uuidString)")
                            try fm.moveItem(at: target, to: bak)
                            backups.append((target, bak))
                        }
                        try fm.copyItem(at: entry, to: target)
                        installed.append(target)
                    }
                    for pair in backups {
                        try? fm.removeItem(at: pair.backup)
                    }
                } catch {
                    for target in installed { try? fm.removeItem(at: target) }
                    for pair in backups.reversed() {
                        try? fm.removeItem(at: pair.original)
                        try? fm.moveItem(at: pair.backup, to: pair.original)
                    }
                    throw error
                }
                await MainActor.run {
                    self.status = "Save imported from \(zipURL.lastPathComponent)"
                }
            } catch {
                let message = error.localizedDescription
                await MainActor.run {
                    self.error = "Could not import \(zipURL.lastPathComponent): \(message)"
                }
            }
        }
    }

    var backupFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/MIXVI Save Backups")
    }

    func backupSaves() {
        guard !backingUpSaves else { return }
        guard let saves = savesFolder else { error = "No saves yet: play once first."; return }
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let folder = backupFolder
        let zip = folder.appendingPathComponent("Saves \(format.string(from: Date())).zip")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch let e { error = e.localizedDescription; return }
        backingUpSaves = true
        status = "Backing up saves…"
        Task.detached(priority: .userInitiated) {
            let result = Mac.capture("/usr/bin/ditto", ["-c", "-k", "--keepParent", saves.path, zip.path])
            let ok = FileManager.default.fileExists(atPath: zip.path)
            await MainActor.run {
                self.backingUpSaves = false
                if ok {
                    self.status = "Saves backed up"
                    NSWorkspace.shared.activateFileViewerSelecting([zip])
                } else {
                    self.error = "The backup failed. \(result)"
                }
            }
        }
    }
}
