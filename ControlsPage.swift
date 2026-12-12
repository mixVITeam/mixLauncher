// The Controls page of the launcher window.
import Charts
import SwiftUI

extension ContentView {
    var controlsPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeader("Controls", subtitle: "DualSense (PS5), DualShock 4 (PS4), Xbox One / Series X|S, and Keyboard & Mouse")

            // Connected controllers (live via GameController framework)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Connected controllers", systemImage: "gamecontroller.fill").font(.headline)
                    Spacer()
                    Button("Refresh") { model.refreshControllers() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                if model.connectedPads.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "keyboard")
                            .foregroundStyle(.white.opacity(0.65))
                        Text("No controller detected right now. Pair a DualSense, DualShock 4 or Xbox pad over Bluetooth/USB, or play with Keyboard & Mouse.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                } else {
                    ForEach(model.connectedPads) { pad in
                        HStack(spacing: 10) {
                            Circle().fill(.green).frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pad.name).font(.callout.weight(.medium))
                                Text(pad.category).font(.caption2).foregroundStyle(.white.opacity(0.65))
                            }
                            Spacer()
                            if let battery = pad.battery {
                                Text(battery)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()

            // Visual interactive preview & live tester of the detected or selected device
            ControllerPreviewCard(
                kind: model.resolvedVisualDevice,
                isAutoDetected: model.inputProfile == .auto,
                detectedName: model.connectedPads.first?.name,
                deadzone: model.stickDeadzone,
                paused: model.activity == .playing,
                accent: model.theme.accent,
                layer: $controlLayer
            )

            // Input profile & MIX_* controller switches
            VStack(alignment: .leading, spacing: 14) {
                Label("Input device & tuning", systemImage: "slider.horizontal.3").font(.headline)

                HStack {
                    Text("Input profile").font(.callout)
                    Spacer()
                    Picker("", selection: $model.inputProfile) {
                        ForEach(InputProfile.allCases) { p in
                            Text(p.title).tag(p)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 240)
                }

                Text("The launcher chooses button prompts when the game opens.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if model.inputProfile.usesGamepad {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Stick deadzone (MIX_STICK_DEADZONE)").font(.callout)
                            Spacer()
                            Text(String(format: "%.0f%%", model.stickDeadzone * 100))
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        Slider(value: $model.stickDeadzone, in: 0.05...0.35, step: 0.01)
                            .tint(model.theme.accent)
                    }

                    Toggle("Controller vibration / rumble (MIX_PAD_RUMBLE)", isOn: $model.padRumble)
                        .toggleStyle(.switch).controlSize(.small)
                    Toggle("Single controller mode (MIX_ONE_PAD)", isOn: $model.onePad)
                        .toggleStyle(.switch).controlSize(.small)
                    Toggle("Original Xbox One controller over USB (MIX_XBOX_USB)", isOn: $model.xboxOneUSB)
                        .toggleStyle(.switch).controlSize(.small)
                }

                Toggle("Re-focus input when returning to game window (MIX_INPUT_REFOCUS)", isOn: $model.inputRefocus)
                    .toggleStyle(.switch).controlSize(.small)
                Toggle("Latch held inputs across slow frames (MIX_INPUT_LATCH)", isOn: $model.inputLatch)
                    .toggleStyle(.switch).controlSize(.small)
            }
            .disabled(model.busy)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()

            // Dynamic button reference table for the chosen/detected device and active layer
            let device = model.resolvedVisualDevice
            VStack(alignment: .leading, spacing: 10) {
                Label("Button layout — \(device.title) (\(controlLayer.title))", systemImage: device.symbol).font(.headline)
                ForEach(Array(device.mappings(for: controlLayer).enumerated()), id: \.offset) { _, row in
                    HStack {
                        Text(row.action)
                            .font(.callout)
                            .foregroundStyle(.white.opacity(0.85))
                        Spacer()
                        Text(row.control)
                            .font(.callout.monospaced())
                            .foregroundStyle(.white)
                    }
                    .padding(.vertical, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}
