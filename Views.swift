// The launcher window. On macOS 26 and newer the cards and buttons use
// Liquid Glass; on macOS 15 they fall back to the system materials.
import Charts
import SwiftUI

// MARK: - Glass with a fallback

extension View {
    @ViewBuilder func card(_ radius: CGFloat = 22) -> some View {
        if #available(macOS 26, *) {
            padding(16).glassEffect(.regular.tint(.black.opacity(0.38)), in: .rect(cornerRadius: radius))
        } else {
            padding(16)
                .background(.black.opacity(0.38), in: RoundedRectangle(cornerRadius: radius))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius))
        }
    }

    @ViewBuilder func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }

    @ViewBuilder func softScrollEdges() -> some View {
        let faded = mask(
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 20)
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 20)
            })
        if #available(macOS 26, *) {
            faded.scrollEdgeEffectStyle(.soft, for: .vertical)
        } else {
            faded
        }
    }

    func inputWell() -> some View {
        padding(8)
            .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.25)))
    }
}

/// Slow animated mesh backdrop driven by the chosen LauncherTheme.
/// Pauses automatically while the game is playing or the window is inactive so
/// the launcher consumes zero GPU time behind a running game.
struct Backdrop: View {
    let theme: LauncherTheme
    var paused: Bool
    @Environment(\.controlActiveState) private var activeState

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: paused || activeState == .inactive)) { timeline in
            let t = Float(timeline.date.timeIntervalSinceReferenceDate)
            let drift = 0.12 * sin(t * 0.25)
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.5 + drift, 0], [1, 0],
                    [0, 0.5 - drift], [0.5 - drift, 0.5 + drift], [1, 0.5 + drift],
                    [0, 1], [0.5 + drift, 1], [1, 1],
                ],
                colors: theme.colors)
        }
        .overlay(.black.opacity(0.28))
        .ignoresSafeArea()
    }
}

/// The title's own splash from the game folder, darkened so Liquid Glass cards
/// and white typography stay crisp and legible everywhere.
struct SplashBackdrop: View {
    let image: NSImage

    var body: some View {
        GeometryReader { geo in
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: geo.size.width, height: geo.size.height)
                .blur(radius: 2)
                .clipped()
                .overlay(
                    LinearGradient(colors: [.black.opacity(0.74), .black.opacity(0.52), .black.opacity(0.76)],
                                   startPoint: .top, endPoint: .bottom))
        }
        .ignoresSafeArea()
    }
}

// MARK: - Window

struct ContentView: View {
    @EnvironmentObject var model: LauncherModel
    @State var showOutput = false
    @State var confirmCleanRebuild = false
    @State var controlLayer: ControlLayer = .onFoot

    var body: some View {
        ZStack {
            if let splash = model.splash {
                SplashBackdrop(image: splash)
            } else {
                Backdrop(theme: model.theme, paused: model.activity == .playing)
            }
            if model.root == nil {
                noRepo
            } else if model.controllerMode {
                ControllerModeView()
            } else {
                GeometryReader { geo in
                    let compact = geo.size.width < 760
                    HStack(spacing: 16) {
                        rail(compact: compact)
                        VStack(alignment: .leading, spacing: 14) {
                            ScrollView {
                                pageHost(wide: geo.size.width >= 960)
                                    .padding(.bottom, 6)
                            }
                            .scrollIndicators(.automatic)
                            .contentMargins(.vertical, 16, for: .scrollContent)
                            .softScrollEdges()
                            if showOutput { outputCard }
                            bottomBar(compact: compact)
                        }
                    }
                    .padding(compact ? 14 : 20)
                }
            }
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 680, minHeight: 560)
        .alert("mixLauncher", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
        } message: {
            Text(model.error ?? "")
        }
        .alert("Clean rebuild?", isPresented: $confirmCleanRebuild) {
            Button("Cancel", role: .cancel) {}
            Button("Start clean rebuild") { model.cleanRebuild() }
        } message: {
            Text("Creates a fresh clone beside your current checkout, runs setup.sh and the Metal bridge, and copies mix.toml and your saves. Nothing in your current build is deleted. Takes about an hour.")
        }
        .onChange(of: model.activity) { _, now in
            if now == .setup || now == .update || now == .rebuild || now == .larp {
                showOutput = true
            }
        }
    }

    var noRepo: some View {
        VStack(spacing: 14) {
            Logo(size: 54)
            Text("Download mixVI, or choose a checkout you already have.").foregroundStyle(.white.opacity(0.85))
            Button(model.downloading ? "Downloading…" : "Download mixVI") { model.downloadMixVI() }
                .glassButton(prominent: true).controlSize(.large).disabled(model.downloading)
            Button("Choose folder…") { model.chooseRepo() }.glassButton().controlSize(.large).disabled(model.downloading)
            Text("Setup builds mixVI after the download: about an hour the first time.")
                .font(.caption).foregroundStyle(.white.opacity(0.7))
        }
        .card(28)
    }

    // MARK: - Navigation Rail

    func rail(compact: Bool) -> some View {
        VStack(alignment: compact ? .center : .leading, spacing: 6) {
            Logo(size: compact ? 22 : 34)
                .padding(.top, 8)
                .padding(.bottom, 10)
                .padding(.horizontal, compact ? 0 : 6)

            ForEach(AppPage.allCases) { item in
                railButton(item, compact: compact)
            }
            Spacer()
            if compact {
                padStatus
            } else {
                HStack(alignment: .center, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.chip).font(.caption2.weight(.semibold)).lineLimit(1)
                        Text("\(model.memoryGB) GB Unified").font(.caption2).foregroundStyle(.white.opacity(0.65))
                    }
                    Spacer(minLength: 0)
                    padStatus
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
            }
        }
        .frame(width: compact ? 54 : 168)
        .card(24)
    }

    /// Lit while a controller is connected; opens the controller layout.
    var padStatus: some View {
        let pad = model.connectedPads.first
        return Button { model.setControllerMode(true) } label: { padGlyph(pad) }
            .buttonStyle(.plain)
            .help((pad.map { "\($0.name) connected" + ($0.battery.map { " · \($0)" } ?? "") } ?? "No controller connected")
                  + ". Click for controller mode.")
            .accessibilityLabel("Controller mode")
    }

    private func padGlyph(_ pad: ConnectedPad?) -> some View {
        Image(systemName: "gamecontroller.fill")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white.opacity(pad != nil ? 0.95 : 0.25))
            .frame(maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
    }

    func railButton(_ item: AppPage, compact: Bool) -> some View {
        let selected = model.page == item
        return Button {
            model.page = item
            if item == .storage { model.refreshCaches() }
            if item == .controls { model.refreshControllers() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.symbol)
                    .frame(width: 18)
                    .foregroundStyle(selected ? model.theme.accent : .white.opacity(0.8))
                if !compact {
                    Text(item.title)
                        .font(.callout.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? .white : .white.opacity(0.82))
                    Spacer()
                    if item == .runs && !model.runs.isEmpty {
                        Text("\(model.runs.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, compact ? 8 : 10)
            .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
            .background(selected ? .white.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .help(item.title)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Page Host

    @ViewBuilder
    func pageHost(wide: Bool) -> some View {
        switch model.page {
        case .home: homePage(wide: wide)
        case .game: gamePage
        case .graphics: graphicsPage
        case .controls: controlsPage
        case .runs: runsPage
        case .storage: storagePage
        case .advanced: advancedPage
        }
    }

    // MARK: - Home Page

    // MARK: - Picture Page

    // MARK: - Performance Page

    // MARK: - Controls Page

    // MARK: - Builds Page

    // MARK: - Runs Page

    // MARK: - Caches Page

    // MARK: - Look Page

    // MARK: - Shared Cards & Bottom Bar

    func pageHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.title.weight(.bold))
            Text(subtitle).font(.caption).foregroundStyle(.white.opacity(0.75))
        }
    }

    func bottomBar(compact: Bool) -> some View {
        HStack(spacing: 12) {
            Button {
                showOutput.toggle()
            } label: {
                Image(systemName: showOutput ? "terminal.fill" : "terminal")
            }
            .glassButton()
            .help(showOutput ? "Hide output" : "Show output")

            VStack(alignment: .leading, spacing: 2) {
                Text(model.status.isEmpty ? "Ready" : model.status).font(.callout).foregroundStyle(.white).lineLimit(1)
                memoryMeter
            }
            .layoutPriority(-1)
            Spacer(minLength: 0)
            if model.busy {
                ProgressView().controlSize(.small).tint(.white)
                Button(model.activity == .playing ? "Stop game" : "Stop") { model.stop() }
                    .glassButton()
                    .controlSize(.large)
            } else {
                Button {
                    model.play()
                } label: {
                    Label("Play", systemImage: "play.fill")
                        .font(.title3.weight(.bold))
                        .padding(.horizontal, compact ? 8 : 18)
                }
                .glassButton(prominent: true)
                .controlSize(.extraLarge)
                .keyboardShortcut(.defaultAction)
                .disabled(!model.ready || model.extraValidationError != nil)
            }
        }
        .padding(compact ? -4 : 0)
        .card(30)
    }
}
