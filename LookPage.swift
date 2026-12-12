// The Look page of the launcher window.
import Charts
import SwiftUI

extension ContentView {
    var lookPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeader("Look", subtitle: "Change the theme or use the game's own splash as backdrop")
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
                     ? "Choose your game folder in Picture first to enable its splash as background."
                     : "Read directly from your game folder at runtime; never copied into the repository.")
                    .font(.caption).foregroundStyle(.white.opacity(0.72))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}
