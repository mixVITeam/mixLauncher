// The MIX_* switches a run gets from the settings in the window.
import AppKit
import Foundation
import GameController
import SwiftUI
import UniformTypeIdentifiers

extension LauncherModel {
    var budgetChoices: [Int] {
        [8192, 10240, 11100, 12288, 16384, 20480, 24576, 32768, 49152, 65536]
            .filter { Double($0) <= Double(memoryGB) * 1024 * 0.8 }
    }

    var textureChoices: [Int] {
        [2304, 3072, 4096, 5120, 6144, 8192, 12288, 16384].filter { Double($0) <= Double(memoryGB) * 1024 / 3 }
    }

    func apply(_ preset: Graphics.Preset) {
        console = preset.console
        titleOutput = preset.output
        renderScale = preset.scale
        upscale = preset.upscale
    }

    var presetName: String? {
        Graphics.presets.first {
            $0.console == console && $0.output == titleOutput
                && abs($0.scale - renderScale) < 0.001 && $0.upscale == upscale
        }?.id
    }

    var sceneSize: String {
        guard let (w, h) = Graphics.size(titleOutput) else { return titleOutput }
        return "\(Int(Double(w) * renderScale))×\(Int(Double(h) * renderScale))"
    }

    var extraValidationError: String? {
        do {
            _ = try parseExtraSwitches()
            return nil
        } catch let e {
            return e.localizedDescription
        }
    }

    var graphicsWarning: String? {
        guard memoryGB < 20 else { return nil }
        var risky: [String] = []
        if console == "series-x" { risky.append("the Series X profile") }
        if titleOutput != Graphics.profileOutput { risky.append("an output above 720p") }
        if renderScale > Graphics.profileScale + 0.001 { risky.append("a render scale above 83%") }
        if upscale != "off" && upscale != Graphics.profileUpscale { risky.append("upscaling above 1080p") }
        if gpuBudgetMB == 0 || gpuBudgetMB > 11100 { risky.append("a GPU budget above 11,100 MiB") }
        if textureCacheMB > 2304 { risky.append("a texture cache above 2,304 MiB") }
        guard !risky.isEmpty else { return nil }
        return "Untested on \(memoryGB) GB: " + risky.joined(separator: ", ")
            + ". Watch the memory meter; the first launch prepares shaders again."
    }

    func parseExtraSwitches() throws -> [String: String] {
        var parsed: [String: String] = [:]
        for raw in extra.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2, parts[0].range(of: "^[A-Z_][A-Z0-9_]*$", options: .regularExpression) != nil else {
                throw LauncherError("Extra switches take one NAME=value a line; \"\(line)\" is not one.")
            }
            parsed[parts[0]] = parts[1]
        }
        return parsed
    }

    /// The switches the window adds to the mixVI profile, then the free-form lines.
    func switches() throws -> [String: String] {
        var env = ["MIX_MIXVI_PROFILE": "1"]
        switch hudMode {
        case .overlay: break
        case .apple: env["MIX_METAL_HUD"] = "1"
        case .off: env["MIX_METAL_FPS_OVERLAY"] = "0"
        }
        if fullscreen { env["MIX_FULLSCREEN"] = "1" }
        if !gameMode { env["MIX_GAME_MODE"] = "0" }
        if logWindow { env["MIX_LOG_WINDOW"] = "1" }
        if !discordRPC { env["MIX_DISCORD_RPC"] = "0" }
        if skipBink { env["MIX_SKIP_BINK"] = "1" }
        if smoothPacing {
            env["MIX_METAL_EARLY_COMMIT_SEGS"] = "16"
            env["MIX_METAL_EARLY_COMMIT_US"] = "3000"
            env["MIX_GRAPHICS_BUDGET_MS"] = "4"
        }
        if frameGen {
            env["MIX_METAL_FRAMEGEN"] = "1"
            env["MIX_METAL_FRAMEGEN_OCCL"] = "1"
            env["MIX_METAL_FRAMEGEN_PRESENT"] = "1"
        }
        env["MIX_GHOST_FIX"] = ghostFix ? "1" : "0"
        if batterySaver {
            env["MIX_THREAD_QOS"] = "0"
            env["MIX_HEAP_SYNC_THREADS"] = "2"
            env["MIX_METAL_EARLY_COMMIT_SEGS"] = "24"
            env["MIX_METAL_EARLY_COMMIT_US"] = "5000"
            env["MIX_METAL_NO_APP_NAP"] = "0"
        }
        if stallDiagnostics { env["MIX_METAL_STALL_DIAGNOSTICS"] = "1" }
        if !rayTracing {
            env["MIX_BVH_BUILDER"] = "0"
            env["MIX_RAY_SKIP"] = "resolve,activate,shadow"
            env["MIX_AMBIENT"] = "estimate"
        } else if !rayShadows {
            env["MIX_RAY_SKIP"] = "shadow"
            env["MIX_METAL_SCREEN_SHADOWS"] = "1"
        }
        // play-main-mac.sh defaults MIX_DOF_SKIP to 0 (DOF on).
        if !depthOfField { env["MIX_DOF_SKIP"] = "1" }

        // Compare / larp options.
        if !larpMips { env["MIX_LARP_MIPS"] = "0" }
        if !larpLanePairs { env["MIX_LARP_LANE_PAIRS"] = "0" }
        if !larpRain { env["MIX_LARP_RAIN"] = "0" }
        if viewedMips {
            env["MIX_METAL_TEXTURE_VIEWED_MIPS"] = "1"
            if viewedMipFix { env["MIX_METAL_TEXTURE_VIEWED_MIP_FIX"] = "1" }
        }

        // Controller & input switches.
        if !inputProfile.usesGamepad {
            env["MIX_HOST_PADS"] = "0"
        } else {
            env["MIX_HOST_PADS"] = "1"
            env["MIX_ONE_PAD"] = onePad ? "1" : "0"
            env["MIX_PAD_RUMBLE"] = padRumble ? "1" : "0"
            env["MIX_XBOX_USB"] = xboxOneUSB ? "1" : "0"
            env["MIX_STICK_DEADZONE"] = String(format: "%.2f", stickDeadzone)
            if inputProfile != .auto || !connectedPads.isEmpty {
                env["MIX_KEY_PROMPTS"] = "0"
            }
        }
        if !inputRefocus { env["MIX_INPUT_REFOCUS"] = "0" }
        if !inputLatch { env["MIX_INPUT_LATCH"] = "0" }

        if gpuBudgetMB > 0 { env["MIX_METAL_WRAP_BUDGET_MB"] = String(gpuBudgetMB) }
        if textureCacheMB > 0 { env["MIX_METAL_TEXTURE_CACHE_MB"] = String(textureCacheMB) }
        if rebuildCache { env["MIX_PREWARM_REBUILD"] = "1" }
        if titleOutput != Graphics.profileOutput {
            env["MIX_OUTPUT"] = titleOutput
            env["MIX_UI_SIZE"] = titleOutput
        }
        if abs(renderScale - Graphics.profileScale) > 0.001 {
            env["MIX_RENDER_SCALE"] = String(format: "%.6g", renderScale)
        }
        if upscale == "off" {
            env["MIX_METALFX"] = "0"
        } else {
            if upscale != Graphics.profileUpscale {
                env["MIX_METALFX_OUTPUT"] = upscale
            }
            if metalFXSharpen > 0.005 {
                env["MIX_METALFX_SHARPEN"] = String(format: "%.2f", min(0.5, metalFXSharpen))
            }
        }
        for (k, v) in try parseExtraSwitches() {
            env[k] = v
        }
        return env
    }
}
