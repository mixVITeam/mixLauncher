// The Home page of the launcher window.
import Charts
import SwiftUI

extension ContentView {
    func homePage(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            bannerCard
            if !model.gettingStartedHidden && model.gettingStarted.contains(where: { !$0.done }) {
                gettingStartedCard
            }
            if model.isPrewarming {
                prewarmCard
            }
            if wide {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        readiness
                        if model.activity == .playing || !model.live.isEmpty { liveCard }
                    }
                    .frame(width: 310)
                    VStack(spacing: 16) {
                        presetsCard
                        if let run = model.lastRun { lastRun(run) }
                    }
                }
            } else {
                readiness
                presetsCard
                if model.activity == .playing || !model.live.isEmpty { liveCard }
                if let run = model.lastRun { lastRun(run) }
            }
        }
    }

    /// The first-run steps, with a button for the next one only.
    var gettingStartedCard: some View {
        let steps = model.gettingStarted
        let next = steps.firstIndex { !$0.done }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Getting started", systemImage: "list.number").font(.headline)
                Spacer()
                Button("Hide") { model.gettingStartedHidden = true }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: step.done ? "checkmark.circle.fill" : "\(index + 1).circle")
                        .foregroundStyle(step.done ? .green : (index == next ? model.theme.accent : .white.opacity(0.5)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(step.title).font(.callout.weight(.medium))
                        Text(step.detail).font(.caption).foregroundStyle(.white.opacity(0.72))
                    }
                    Spacer()
                    if index == next {
                        Button(gettingStartedAction(index)) { runGettingStarted(index) }
                            .glassButton(prominent: true).controlSize(.small)
                            .disabled(model.busy || (index >= 2 && !model.ready))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    func gettingStartedAction(_ step: Int) -> String {
        ["Run setup", "Choose…", "Prepare shaders", "Play"][step]
    }

    func runGettingStarted(_ step: Int) {
        switch step {
        case 0: model.setup()
        case 1: model.chooseGame()
        case 2: model.prewarmShaders()
        default: model.play()
        }
    }

    var prewarmCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(model.prewarmStage.isEmpty ? "Warming Metal shader cache…" : model.prewarmStage,
                      systemImage: "flame.fill")
                    .font(.headline)
                    .foregroundStyle(model.theme.accent)
                Spacer()
                if let p = model.prewarmProgress {
                    Text(String(format: "%.0f%%", p * 100))
                        .font(.callout.monospacedDigit().weight(.semibold))
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            if let p = model.prewarmProgress {
                ProgressView(value: p)
                    .tint(model.theme.accent)
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(model.theme.accent)
            }
            if !model.prewarmDetail.isEmpty {
                Text(model.prewarmDetail)
                    .font(.caption.monospaced())
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var bannerCard: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("MIXVI ON APPLE SILICON")
                    .font(.caption2.weight(.bold))
                    .tracking(1.2)
                    .foregroundStyle(model.theme.accent)
                Text(model.currentCheckout.map { "\($0.name) · \($0.branch)" } ?? "mixVI")
                    .font(.title2.weight(.bold))
                Text(model.commit.isEmpty ? "Loading git status…" : model.commit)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                checkoutMenu
                saveMenu.menuStyle(.button).glassButton().controlSize(.small).fixedSize()
                HStack(spacing: 8) {
                    Button("Builds") { model.page = .advanced }.glassButton().controlSize(.small)
                    Button("Look") { model.page = .advanced }.glassButton().controlSize(.small)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var checkoutMenu: some View {
        Menu {
            ForEach(model.checkouts) { checkout in
                Button {
                    model.select(checkout.url)
                } label: {
                    if checkout == model.currentCheckout {
                        Label("\(checkout.name) — \(checkout.branch)", systemImage: "checkmark")
                    } else {
                        Text("\(checkout.name) — \(checkout.branch)")
                    }
                }
            }
            Divider()
            Button("Add a checkout folder…") { model.chooseRepo() }
        } label: {
            Label(model.currentCheckout.map { "\($0.name) · \($0.branch)" } ?? "Choose build",
                  systemImage: "arrow.triangle.branch")
        }
        .menuStyle(.button)
        .glassButton()
        .controlSize(.small)
        .fixedSize()
        .disabled(model.busy)
    }

    var presetsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Quick presets", systemImage: "sparkles.rectangle.stack").font(.headline)
                Spacer()
                Button("Customize Graphics →") { model.page = .graphics }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Graphics.presets) { preset in
                    let active = model.presetName == preset.id
                    Button {
                        model.apply(preset)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(preset.id).font(.callout.weight(.semibold))
                                Spacer()
                                if active {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(model.theme.accent)
                                }
                            }
                            Text(preset.detail)
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.72))
                                .multilineTextAlignment(.leading)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(active ? .white.opacity(0.18) : .black.opacity(0.22),
                                    in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(active ? model.theme.accent.opacity(0.8) : .white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .disabled(model.busy)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var readiness: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(model.ready ? "Ready to play" : "Setup needed",
                  systemImage: model.ready ? "checkmark.seal.fill" : "wrench.and.screwdriver.fill")
                .font(.headline)
            if model.ready {
                DisclosureGroup("Everything required is built") { checkList }
                    .font(.callout)
            } else {
                checkList
            }
            if model.requiredChecks.prefix(4).contains(where: { !$0.ok }) {
                Button("Run setup") { model.setup() }.glassButton().disabled(model.busy)
                Text("About an hour the first time. Leave Apple's Game Porting Toolkit .dmg in Downloads.")
                    .font(.caption).foregroundStyle(.white.opacity(0.72))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var checkList: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(model.requiredChecks) { check in checkRow(check) }
            if !model.optionalChecks.isEmpty {
                Divider().padding(.vertical, 2)
                ForEach(model.optionalChecks) { check in checkRow(check) }
            }
        }
        .padding(.top, 4)
    }

    func checkRow(_ check: Check) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: check.ok ? "checkmark.circle.fill"
                  : (check.required ? "xmark.circle.fill" : "info.circle.fill"))
                .foregroundStyle(check.ok ? .green : (check.required ? .red : .orange.opacity(0.85)))
            VStack(alignment: .leading, spacing: 1) {
                Text(check.id).font(.callout.weight(.medium))
                Text(check.detail).font(.caption).foregroundStyle(.white.opacity(0.72))
            }
        }
    }

    var liveCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Live", systemImage: "waveform.path.ecg").font(.headline)
                Spacer()
                if let last = model.live.last {
                    HStack(spacing: 6) {
                        Text(String(format: "%.1f fps · %.1f GB", last.fps, last.gib))
                            .font(.callout.weight(.semibold)).monospacedDigit()
                        if last.gpuErrors > 0 {
                            Text("\(last.gpuErrors) err")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.red.opacity(0.8), in: Capsule())
                        }
                    }
                }
            }
            if model.live.isEmpty {
                Text("Waiting for the first frames…").font(.callout).foregroundStyle(.white.opacity(0.72))
            } else {
                Chart(model.live) { point in
                    AreaMark(x: .value("Sample", point.id), y: .value("fps", point.fps))
                        .foregroundStyle(.linearGradient(colors: [model.theme.accent.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Sample", point.id), y: .value("fps", point.fps))
                        .foregroundStyle(model.theme.accent)
                }
                .chartXAxis(.hidden)
                .chartYScale(domain: 0...max(30, (model.live.map(\.fps).max() ?? 30)))
                .frame(height: 90)
                Text("fps every 5 seconds, last 10 minutes").font(.caption).foregroundStyle(.white.opacity(0.72))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var memoryMeter: some View {
        let (name, color): (String, Color) = switch model.pressure {
        case 4: ("Memory critical", .red)
        case 2: ("Memory tight", .orange)
        default: ("Memory OK", .green)
        }
        return HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(name)
            if model.swapGiB >= 0.1 { Text(String(format: "· swap %.1f GB", model.swapGiB)) }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.white)
        .help("macOS memory pressure. If it turns red while playing, close other apps or stop the game before the Mac freezes.")
    }

    func lastRun(_ run: RunSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Last run", systemImage: "chart.xyaxis.line").font(.headline)
                Spacer()
                if !model.runs.isEmpty {
                    Button("All runs →") { model.page = .runs }
                        .buttonStyle(.plain).font(.caption).foregroundStyle(.white.opacity(0.75))
                }
            }
            if run.samples == 0 {
                Text("No frames were recorded.").font(.callout).foregroundStyle(.white.opacity(0.72))
            } else {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
                    stat("Median", run.medianFPS.map { String(format: "%.1f fps", $0) })
                    stat("Low 10%", run.lowFPS.map { String(format: "%.1f fps", $0) })
                    if let devicePeak = run.peakDeviceMiB {
                        stat("Metal device peak", String(format: "%.1f GB", Double(devicePeak) / 1024))
                    }
                    stat("Wrapped peak", run.peakMiB.map { String(format: "%.1f GB", Double($0) / 1024) })
                    stat("Played", run.seconds.map { "\($0 / 60) min \($0 % 60) s" })
                    stat("Out of memory", run.outOfMemory == 0 ? "none" : "\(run.outOfMemory)",
                         highlight: run.outOfMemory > 0 ? .red : nil)
                    stat("GPU errors", run.gpuErrors == 0 ? "none" : "\(run.gpuErrors)",
                         highlight: run.gpuErrors > 0 ? .red : nil)
                    Divider().gridCellColumns(2)
                    stat("Scene", run.renderSize?.replacingOccurrences(of: "x", with: "×"))
                    stat("Game output", run.outputSize?.replacingOccurrences(of: "x", with: "×"))
                    stat("Screen", run.drawable?.replacingOccurrences(of: "x", with: "×"))
                    stat("GPU budget", run.gpuBudgetMiB.map { "\($0) MiB" })
                    stat("Working set", run.workingSetMiB.map { "\($0) MiB" })
                    stat("Texture cache", run.textureCacheMiB.map { "\($0) MiB" })
                    stat("Full-res copies", run.fullCopiesMiB.map { "\($0) MiB" })
                }
                .font(.callout)
            }
            HStack {
                Button("Copy report") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(
                        run.report(mac: "\(model.chip), \(model.memoryGB) GB", settings: model.lastSettings),
                        forType: .string)
                    model.status = "Report copied"
                }
                .glassButton()
                if let log = model.lastLog {
                    Button("Show log") { NSWorkspace.shared.activateFileViewerSelecting([log]) }.glassButton()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    func stat(_ name: String, _ value: String?, highlight: Color? = nil) -> some View {
        GridRow {
            Text(name).foregroundStyle(.white.opacity(0.72))
            Text(value ?? "–")
                .monospacedDigit()
                .foregroundStyle(highlight ?? .white)
        }
    }

    var outputCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Label("Output", systemImage: "terminal").font(.headline)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.output, forType: .string)
                    model.status = "Output copied"
                } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.plain)
                    .help("Copy output")
                    .disabled(model.output.isEmpty)
                Button {
                    model.clearOutput()
                } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain)
                    .help("Clear output")
                    .disabled(model.output.isEmpty)
                Button { showOutput = false } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .help("Hide output")
            }
            ScrollViewReader { proxy in
                ScrollView {
                    Text(model.output.isEmpty ? "Nothing yet." : model.output)
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(height: 1).id("end")
                }
                .frame(height: 140)
                .onChange(of: model.output) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
            }
        }
        .card()
    }
}
