// The Builds page of the launcher window.
import Charts
import SwiftUI

extension ContentView {
    var buildsPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeader("Builds", subtitle: "Checkouts on this Mac, upstream updates, clean rebuilds and larp tables")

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
}
