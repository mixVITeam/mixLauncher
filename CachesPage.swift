// The Caches page of the launcher window.
import Charts
import SwiftUI

extension ContentView {
    var cachesPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                pageHeader("Caches", subtitle: "Shared shader caches, DirectStorage SSD store and logs")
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
        }
    }
}
