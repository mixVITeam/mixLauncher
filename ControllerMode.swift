// The controller layout: a TV-style home with one row of tiles and, for each
// tile, a page of large rows. PadNavigation drives it with a controller; the
// arrow keys, Return and Escape drive it from a keyboard.
import AppKit
import SwiftUI

enum TVTile: Int, CaseIterable, Identifiable {
    case play, graphics, controls, storage, builds, settings
    var id: Int { rawValue }

    var name: String {
        switch self {
        case .play: "Play"
        case .graphics: "Graphics"
        case .controls: "Controls"
        case .storage: "Storage"
        case .builds: "Builds"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .play: "play.circle"
        case .graphics: "display"
        case .controls: "gamecontroller"
        case .storage: "internaldrive"
        case .builds: "arrow.triangle.branch"
        case .settings: "gearshape"
        }
    }
}

/// One line of a controller page: A presses it, left and right step it.
struct TVRow: Identifiable {
    enum Value { case toggle(Bool), text(String), none }
    let id: String
    let title: String
    var detail = ""
    var value = Value.none
    var press: (() -> Void)?
    var step: ((Int) -> Void)?
}

extension LauncherModel {
    var tvTile: TVTile { TVTile(rawValue: tvIndex) ?? .play }

    /// PlayStation pads get their own button glyphs.
    var tvPlayStation: Bool {
        guard let pad = connectedPads.first else { return false }
        let id = "\(pad.name) \(pad.category)".lowercased()
        return id.contains("dualsense") || id.contains("dualshock")
    }

    var tvCanPlay: Bool { ready && !busy && !Mac.gameRunning }

    func tvDetail(_ tile: TVTile) -> String {
        switch tile {
        case .play:
            if activity == .playing || Mac.gameRunning { return "The game is running." }
            if busy { return status.isEmpty ? "mixLauncher is busy." : status }
            return ready ? "Everything is ready." : "Something needs attention first. Open the window to see what."
        case .graphics: return "Pick a preset, or tune render scale, ray tracing and frame pacing."
        case .controls: return "Controller profile, rumble, and a quick motor test."
        case .storage: return "Shader cache, streaming store and logs on your disk."
        case .builds: return "Update mixVI or check for new commits."
        case .settings: return "Theme, log window, Discord status and battery saver."
        }
    }

    func tvMeta(_ tile: TVTile) -> String {
        switch tile {
        case .play:
            var parts = [presetName ?? "Custom", sceneSize]
            if let fps = lastRun?.medianFPS { parts.append(String(format: "last run %.1f fps", fps)) }
            return parts.joined(separator: " · ")
        case .graphics: return "Preset: \(presetName ?? "Custom")"
        case .controls:
            guard let pad = connectedPads.first else { return "No controller connected" }
            return pad.name + (pad.battery.map { " · \($0)" } ?? "")
        case .storage:
            guard let disk else { return "Open to measure" }
            return "\(ByteCountFormatter.string(fromByteCount: Int64(disk.free), countStyle: .file)) free on \(disk.name)"
        case .builds: return commit.isEmpty ? "Loading git status…" : commit
        case .settings: return "Theme: \(theme.title)"
        }
    }

    func tvRows(_ tile: TVTile, rumble: LivePadMonitor) -> [TVRow] {
        func toggle(_ id: String, _ title: String, _ detail: String,
                    _ key: ReferenceWritableKeyPath<LauncherModel, Bool>) -> TVRow {
            TVRow(id: id, title: title, detail: detail, value: .toggle(self[keyPath: key]),
                  press: { [unowned self] in self[keyPath: key].toggle() })
        }
        func choice<T: Equatable>(_ id: String, _ title: String, _ detail: String, _ options: [T],
                                  _ current: T?, _ label: (T) -> String, _ set: @escaping (T) -> Void) -> TVRow {
            let index = current.flatMap { options.firstIndex(of: $0) }
            return TVRow(id: id, title: title, detail: detail, value: .text(index.map { label(options[$0]) } ?? "Custom"),
                         press: { set(options[((index ?? -1) + 1) % options.count]) },
                         step: { delta in set(options[min(max((index ?? 0) + delta, 0), options.count - 1)]) })
        }
        switch tile {
        case .play:
            return []
        case .graphics:
            let scales = stride(from: 0.5, through: 1.0001, by: 0.05).map { ($0 * 100).rounded() / 100 }
            var rows = [
                choice("preset", "Preset", "Left and right to change", Graphics.presets.map(\.id), presetName, { $0 }) {
                    [unowned self] id in if let p = Graphics.presets.first(where: { $0.id == id }) { self.apply(p) }
                },
                choice("scale", "Render scale", sceneSize, scales, scales.min { abs($0 - renderScale) < abs($1 - renderScale) },
                       { "\(Int(($0 * 100).rounded()))%" }) { [unowned self] in self.renderScale = $0 },
                toggle("rt", "Ray tracing", "Reflections and lighting", \.rayTracing),
                toggle("rtShadows", "Ray-traced shadows", "Needs ray tracing", \.rayShadows),
                toggle("dof", "Depth of field", "Background blur", \.depthOfField),
                toggle("smooth", "Smooth pacing", "Even frame times", \.smoothPacing),
                toggle("fg", "Frame generation", "Extra frames between rendered ones", \.frameGen),
                toggle("ghost", "TAA ghosting fix", "Less smearing behind moving objects", \.ghostFix),
                toggle("bink", "Skip intro movies", "Straight to the title screen", \.skipBink),
            ]
            if let warning = graphicsWarning { rows.append(TVRow(id: "warn", title: "Memory", detail: warning)) }
            return rows
        case .controls:
            var rows = [
                choice("profile", "Controller profile", "Which buttons the game shows", InputProfile.allCases, inputProfile,
                       { $0.title }) { [unowned self] in self.inputProfile = $0 },
                toggle("rumble", "Rumble in game", "Vibration when the game asks for it", \.padRumble),
                TVRow(id: "tester", title: "Controller tester", detail: "See every button, stick and trigger live",
                      press: { [unowned self] in self.tvTester = true }),
            ]
            for mode in RumbleTestMode.allCases {
                rows.append(TVRow(id: "test-\(mode.id)", title: "Test \(mode.title.lowercased())", detail: mode.detail,
                                  value: .text(rumble.activeRumble == mode ? "Buzzing" : ""),
                                  press: { rumble.testRumble(mode) }))
            }
            if let note = rumble.rumbleNote, rumble.activeRumble == nil {
                rows.append(TVRow(id: "note", title: "Rumble", detail: note))
            }
            return rows
        case .storage:
            var rows = caches.map {
                TVRow(id: $0.id, title: $0.title, detail: $0.detail, value: .text($0.formattedSize))
            }
            if scanningCaches { rows.insert(TVRow(id: "scan", title: "Measuring…", detail: "Adding up the folders"), at: 0) }
            rows.append(TVRow(id: "prewarm", title: "Prepare shaders", detail: "Build the shader cache before playing",
                              value: .text(activity == .prewarm ? prewarmStage : ""),
                              press: { [unowned self] in if !self.busy { self.prewarmShaders() } }))
            rows.append(TVRow(id: "measure", title: "Measure again", detail: "Refresh the sizes",
                              press: { [unowned self] in self.refreshCaches() }))
            return rows
        case .builds:
            var rows: [TVRow] = []
            if checkouts.count > 1 {
                rows.append(choice("build", "Build", "Left and right to switch", checkouts, currentCheckout,
                                   { "\($0.name) · \($0.branch)" }) { [unowned self] in
                    if !self.busy { self.select($0.url) }
                })
            }
            return rows + [
                TVRow(id: "commit", title: "Current build", detail: commit.isEmpty ? "Loading…" : commit),
                TVRow(id: "check", title: "Check for updates", detail: updates ?? "Look for new commits",
                      press: { [unowned self] in self.checkUpdates() }),
                TVRow(id: "update", title: "Update mixVI", detail: "Pull and rebuild",
                      value: .text(activity == .update ? "Running" : ""),
                      press: { [unowned self] in if !self.busy { self.update() } }),
            ]
        case .settings:
            return [
                choice("theme", "Theme", "Left and right to change", LauncherTheme.allCases, theme, { $0.title }) {
                    [unowned self] in self.theme = $0
                },
                toggle("log", "Log window", "Show the game's log while it runs", \.logWindow),
                toggle("discord", "Discord status", "Show what you're playing", \.discordRPC),
                toggle("battery", "Battery saver", "Lower power on battery", \.batterySaver),
                TVRow(id: "exit", title: "Leave controller mode", detail: "Back to the window",
                      press: { [unowned self] in self.setControllerMode(false) }),
            ]
        }
    }

    func setControllerMode(_ on: Bool) {
        guard controllerMode != on else { return }
        tvOpen = false
        tvTester = false
        tvRow = 0
        controllerMode = on
        // Full screen like a console; leave it again only if we entered it.
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: \.isVisible) else { return }
        let full = window.styleMask.contains(.fullScreen)
        if on, !full { tvEnteredFullScreen = true; window.toggleFullScreen(nil) }
        if !on, full, tvEnteredFullScreen { window.toggleFullScreen(nil) }
        if !on { tvEnteredFullScreen = false }
    }

    // MARK: Input, from the controller or the keyboard

    func tvMove(_ dx: Int, _ dy: Int, rows: [TVRow]) {
        guard !tvTester else { return }
        if tvOpen {
            if dy != 0 { tvRow = min(max(tvRow + dy, 0), max(rows.count - 1, 0)) }
            if dx != 0, rows.indices.contains(tvRow) { rows[tvRow].step?(dx) }
        } else if dx != 0 {
            tvIndex = min(max(tvIndex + dx, 0), TVTile.allCases.count - 1)
        }
    }

    func tvPress(rows: [TVRow]) {
        guard !tvTester else { return }
        if tvOpen {
            if rows.indices.contains(tvRow) { rows[tvRow].press?() }
        } else if tvTile == .play {
            if tvCanPlay { play() }
        } else {
            tvRow = 0
            tvOpen = true
            if tvTile == .storage, caches.isEmpty { refreshCaches() }
            if tvTile == .builds, updates == nil { checkUpdates() }
        }
    }

    func tvBack() {
        if tvTester { tvTester = false } else { tvOpen = false }
    }

    func tvPage(_ step: Int) {
        guard !tvTester else { return }
        tvIndex = (tvIndex + step + TVTile.allCases.count) % TVTile.allCases.count
        tvRow = 0
        if tvTile == .play { tvOpen = false }
    }
}

struct ControllerModeView: View {
    @EnvironmentObject var model: LauncherModel
    @StateObject private var rumble = LivePadMonitor()
    @State private var splash: NSImage?
    @FocusState private var focused: Bool
    @State private var testerLayer: ControlLayer = .onFoot
    @State private var testerSize: CGSize = .zero

    var body: some View {
        let tile = model.tvTile
        let rows = model.tvRows(tile, rumble: rumble)
        ZStack {
            Backdrop(theme: model.theme, paused: model.activity == .playing)
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    art(tile)
                        .frame(width: geo.size.width * 0.42, height: geo.size.height * 0.5)
                        .position(x: geo.size.width * 0.72, y: geo.size.height * 0.4)
                        .opacity(model.tvOpen ? 0.25 : 1)
                    VStack(alignment: .leading, spacing: 0) {
                        topBar
                        Spacer(minLength: 20)
                        hero(tile, width: geo.size.width * 0.5)
                        Spacer(minLength: 20)
                        tiles
                        legend
                    }
                    .padding(.horizontal, geo.size.width * 0.05)
                    .padding(.vertical, 24)
                    .opacity(model.tvOpen ? 0 : 1)
                    if model.tvOpen { page(tile, rows: rows).opacity(model.tvTester ? 0 : 1) }
                    if model.tvTester { tester }
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear {
            focused = true
            splash = model.splashURL.flatMap { NSImage(contentsOf: $0) }
            model.tvRumble = rumble
        }
        .onDisappear { rumble.stopRumble(); model.tvRumble = nil }
        .onKeyPress(.leftArrow) { model.tvMove(-1, 0, rows: rows); return .handled }
        .onKeyPress(.rightArrow) { model.tvMove(1, 0, rows: rows); return .handled }
        .onKeyPress(.upArrow) { model.tvMove(0, -1, rows: rows); return .handled }
        .onKeyPress(.downArrow) { model.tvMove(0, 1, rows: rows); return .handled }
        .onKeyPress(.return) { model.tvPress(rows: rows); return .handled }
        .onKeyPress(.space) { model.tvPress(rows: rows); return .handled }
        .onKeyPress(.escape) {
            if model.tvOpen || model.tvTester { model.tvBack() } else { model.setControllerMode(false) }
            return .handled
        }
        .animation(.spring(duration: 0.25), value: model.tvIndex)
        .animation(.easeOut(duration: 0.18), value: model.tvOpen)
        .animation(.easeOut(duration: 0.18), value: model.tvTester)
        .animation(.easeOut(duration: 0.12), value: model.tvRow)
    }

    private var a: String { model.tvPlayStation ? "✕" : "A" }
    private var b: String { model.tvPlayStation ? "○" : "B" }

    private var topBar: some View {
        HStack(spacing: 18) {
            Logo(size: 26)
            Spacer()
            if let pad = model.connectedPads.first {
                Label(pad.name + (pad.battery.map { " · \($0)" } ?? ""), systemImage: "gamecontroller.fill")
            } else {
                Label("No controller", systemImage: "gamecontroller").opacity(0.6)
            }
            TimelineView(.everyMinute) { context in
                Text(context.date, format: .dateTime.hour().minute())
            }
            Button { model.setControllerMode(false) } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).padding(7)
                    .background(.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Leave controller mode")
        }
        .font(.callout.weight(.medium))
        .foregroundStyle(.white.opacity(0.9))
    }

    private func hero(_ tile: TVTile, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tile.name).font(.system(size: 54, weight: .heavy))
            Text(model.tvDetail(tile)).font(.title2).opacity(0.92).fixedSize(horizontal: false, vertical: true)
            if tile != .play || model.tvCanPlay {
                HStack(spacing: 4) {
                    Text("Press")
                    Text(a).bold().foregroundStyle(Color(red: 1, green: 0.77, blue: 0.42))
                    Text(tile == .play ? "to start" : "to open")
                }
                .font(.callout)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .overlay(Capsule().strokeBorder(Color(red: 1, green: 0.77, blue: 0.42), lineWidth: 1.5))
            }
            Text(model.tvMeta(tile)).font(.callout).opacity(0.7)
        }
        .frame(width: width, alignment: .leading)
        .foregroundStyle(.white)
        .id(tile)
        .transition(.opacity)
    }

    @ViewBuilder private func art(_ tile: TVTile) -> some View {
        if tile == .play, let splash {
            Image(nsImage: splash).resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .shadow(color: .black.opacity(0.5), radius: 30, y: 18)
        } else {
            Image(systemName: tile.symbol + (tile == .play ? ".fill" : ""))
                .resizable().scaledToFit()
                .padding(60)
                .foregroundStyle(.white.opacity(0.85))
                .shadow(color: .black.opacity(0.45), radius: 24, y: 14)
                .id(tile)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
        }
    }

    private var tiles: some View {
        HStack(spacing: 14) {
            ForEach(TVTile.allCases) { tile in
                let on = tile == model.tvTile
                VStack(spacing: 8) {
                    Image(systemName: tile.symbol)
                        .font(.system(size: 30, weight: .medium))
                        .frame(width: 130, height: 84)
                        .background(on ? model.theme.accent : .white.opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(on ? 0.85 : 0), lineWidth: 2))
                        .shadow(color: .black.opacity(on ? 0.4 : 0), radius: 14, y: 8)
                    Text(tile.name).font(.callout.weight(on ? .semibold : .regular)).opacity(on ? 1 : 0.6)
                }
                .scaleEffect(on ? 1.07 : 1)
                .offset(y: on ? -8 : 0)
                .onTapGesture {
                    if on { model.tvPress(rows: []) } else { model.tvIndex = tile.rawValue }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.bottom, 14)
    }

    private var legend: some View {
        HStack(spacing: 18) {
            Spacer()
            key(a, "Select")
            key(b, "Back")
            key(model.tvPlayStation ? "L1 R1" : "LB RB", "Pages", square: true)
        }
        .font(.caption)
        .foregroundStyle(.white.opacity(0.85))
    }

    private func key(_ glyph: String, _ label: String, square: Bool = false) -> some View {
        HStack(spacing: 6) {
            Text(glyph).font(.caption2.weight(.heavy)).foregroundStyle(.black)
                .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                .background(.white, in: RoundedRectangle(cornerRadius: square ? 4 : 9))
            Text(label)
        }
    }

    private func page(_ tile: TVTile, rows: [TVRow]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tile.name).font(.system(size: 34, weight: .bold))
                Spacer()
                key(b, "Back")
            }
            .padding(.bottom, 6)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            rowView(row, on: index == model.tvRow).id(index)
                                .onTapGesture { model.tvRow = index; model.tvPress(rows: rows) }
                        }
                    }
                    .padding(16)
                }
                .onChange(of: model.tvRow) { _, row in withAnimation { proxy.scrollTo(row, anchor: .center) } }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 80)
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.black.opacity(0.3))
        .transition(.opacity)
    }

    private var tester: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Controller tester").font(.system(size: 34, weight: .bold))
                Spacer()
                key(b, "Hold to go back")
            }
            GeometryReader { geo in
                // Laid out at the window's card width, then scaled to fill the screen.
                let scale = testerSize.height > 0 ? min(geo.size.width / testerSize.width, geo.size.height / testerSize.height) : 1
                ControllerPreviewCard(
                    kind: model.resolvedVisualDevice,
                    isAutoDetected: model.inputProfile == .auto,
                    detectedName: model.connectedPads.first?.name,
                    deadzone: model.stickDeadzone,
                    paused: model.activity == .playing,
                    accent: model.theme.accent,
                    layer: $testerLayer
                )
                .frame(width: 900)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { testerSize = $0 }
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 80)
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.black.opacity(0.45))
        .transition(.opacity)
    }

    private func rowView(_ row: TVRow, on: Bool) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title).font(.title3.weight(.semibold))
                if !row.detail.isEmpty { Text(row.detail).font(.callout).opacity(0.65).lineLimit(2) }
            }
            Spacer()
            switch row.value {
            case .toggle(let isOn):
                Capsule().fill(isOn ? Color.green : .white.opacity(0.22))
                    .frame(width: 46, height: 26)
                    .overlay(Circle().fill(.white).padding(3).offset(x: isOn ? 10 : -10))
            case .text(let text):
                HStack(spacing: 8) {
                    if row.step != nil { Image(systemName: "chevron.left").opacity(on ? 0.8 : 0.3) }
                    Text(text).font(.callout.weight(.semibold))
                    if row.step != nil { Image(systemName: "chevron.right").opacity(on ? 0.8 : 0.3) }
                }
            case .none:
                if row.press != nil { Image(systemName: "chevron.right").opacity(0.5) }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.08), lineWidth: 1))
        // The focus ring sits just outside the row, so it frames it evenly.
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(.white, lineWidth: 3)
                .padding(-5)
                .shadow(color: model.theme.accent.opacity(0.7), radius: 8)
                .opacity(on ? 1 : 0)
        )
        .contentShape(Rectangle())
    }
}
