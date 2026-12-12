// Stored settings: themes, HUD modes, graphics profiles and UserDefaults helpers.
import AppKit
import Foundation
import GameController
import SwiftUI
import UniformTypeIdentifiers

/// Selectable visual themes for the launcher backdrop.
enum LauncherTheme: String, CaseIterable, Identifiable {
    case sunset
    case molten
    case ocean
    case carbon

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sunset: "Vice Sunset"
        case .molten: "Molten Grid"
        case .ocean: "Midnight Ocean"
        case .carbon: "Carbon Slate"
        }
    }

    var subtitle: String {
        switch self {
        case .sunset: "Warm dusk violet, magenta horizon and gold"
        case .molten: "Charcoal sky, molten sun, red grid"
        case .ocean: "Deep indigo, teal currents and cool glass"
        case .carbon: "Quiet dark graphite for maximum contrast"
        }
    }

    var colors: [Color] {
        switch self {
        case .sunset:
            return [
                Color(red: 0.16, green: 0.05, blue: 0.32), Color(red: 0.55, green: 0.12, blue: 0.48), Color(red: 0.98, green: 0.36, blue: 0.45),
                Color(red: 0.08, green: 0.12, blue: 0.38), Color(red: 0.85, green: 0.25, blue: 0.50), Color(red: 1.0, green: 0.58, blue: 0.32),
                Color(red: 0.02, green: 0.30, blue: 0.45), Color(red: 0.10, green: 0.62, blue: 0.70), Color(red: 1.0, green: 0.78, blue: 0.42),
            ]
        case .molten:
            return [
                Color(red: 0.08, green: 0.07, blue: 0.09), Color(red: 0.20, green: 0.07, blue: 0.09), Color(red: 0.42, green: 0.10, blue: 0.11),
                Color(red: 0.09, green: 0.08, blue: 0.10), Color(red: 0.65, green: 0.14, blue: 0.12), Color(red: 0.95, green: 0.42, blue: 0.16),
                Color(red: 0.06, green: 0.05, blue: 0.07), Color(red: 0.28, green: 0.06, blue: 0.08), Color(red: 0.78, green: 0.22, blue: 0.14),
            ]
        case .ocean:
            return [
                Color(red: 0.04, green: 0.08, blue: 0.22), Color(red: 0.06, green: 0.18, blue: 0.38), Color(red: 0.10, green: 0.36, blue: 0.54),
                Color(red: 0.03, green: 0.14, blue: 0.30), Color(red: 0.06, green: 0.32, blue: 0.48), Color(red: 0.12, green: 0.55, blue: 0.64),
                Color(red: 0.02, green: 0.09, blue: 0.18), Color(red: 0.04, green: 0.24, blue: 0.36), Color(red: 0.16, green: 0.48, blue: 0.58),
            ]
        case .carbon:
            return [
                Color(red: 0.07, green: 0.07, blue: 0.09), Color(red: 0.11, green: 0.12, blue: 0.15), Color(red: 0.15, green: 0.16, blue: 0.20),
                Color(red: 0.08, green: 0.09, blue: 0.11), Color(red: 0.13, green: 0.14, blue: 0.18), Color(red: 0.17, green: 0.18, blue: 0.22),
                Color(red: 0.05, green: 0.06, blue: 0.08), Color(red: 0.10, green: 0.11, blue: 0.14), Color(red: 0.13, green: 0.14, blue: 0.17),
            ]
        }
    }

    var accent: Color {
        switch self {
        case .sunset: .pink
        case .molten: .orange
        case .ocean: .cyan
        case .carbon: .white
        }
    }
}

enum HUDMode: String, CaseIterable, Identifiable {
    case overlay
    case apple
    case off

    var id: String { rawValue }

    var label: String {
        switch self {
        case .overlay: "mixVI HUD"
        case .apple: "Apple Metal HUD"
        case .off: "Off"
        }
    }
}

/// The title's own output modes (docs/macos.md, MIX_OUTPUT).
enum Graphics {
    static let outputs = ["1280x720", "1664x936", "1920x1080", "2560x1440", "3840x2160"]
    static let upscales = ["1920x1080", "2560x1440", "3840x2160"]
    /// What the mixVI profile uses when nothing is chosen.
    static let profileOutput = "1280x720"
    static let profileScale = 0.833334
    static let profileUpscale = "1920x1080"

    struct Preset: Identifiable {
        let id: String
        let detail: String
        let console: String
        let output: String
        let scale: Double
        let upscale: String
    }

    static let presets = [
        Preset(id: "Performance", detail: "Series S, 640×360 scene to 1080p",
               console: "series-s", output: "1280x720", scale: 0.5, upscale: "1920x1080"),
        Preset(id: "M4 15+ FPS (RT)", detail: "Series S + RT, 922×518 scene to 1080p (verified 16–17 FPS on 16 GB M4)",
               console: "series-s", output: profileOutput, scale: 0.72, upscale: profileUpscale),
        Preset(id: "M4 20+ FPS", detail: "Series S, 832×468 scene to 1080p (20+ FPS with RT off)",
               console: "series-s", output: profileOutput, scale: 0.65, upscale: profileUpscale),
        Preset(id: "Measured", detail: "Series S, 1066×600 scene to 1080p (the mixVI profile)",
               console: "series-s", output: profileOutput, scale: profileScale, upscale: profileUpscale),
        Preset(id: "Sharper", detail: "Series S, 1386×780 scene to 1440p",
               console: "series-s", output: "1664x936", scale: profileScale, upscale: "2560x1440"),
        Preset(id: "Series X", detail: "Series X, 1600×900 scene to 1440p",
               console: "series-x", output: "1920x1080", scale: profileScale, upscale: "2560x1440"),
    ]

    static func size(_ mode: String) -> (Int, Int)? {
        let parts = mode.split(separator: "x").compactMap { Int($0) }
        return parts.count == 2 ? (parts[0], parts[1]) : nil
    }
}

/// Saved choices. Values given as `-key value` arguments arrive as strings,
/// which the typed getters read too (tools/macos/tests/launcher-check.sh).
enum Stored {
    static func flag(_ key: String, _ fallback: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) == nil ? fallback : UserDefaults.standard.bool(forKey: key)
    }
    static func number(_ key: String, _ fallback: Int) -> Int {
        UserDefaults.standard.object(forKey: key) == nil ? fallback : UserDefaults.standard.integer(forKey: key)
    }
    static func decimal(_ key: String, _ fallback: Double) -> Double {
        UserDefaults.standard.object(forKey: key) == nil ? fallback : UserDefaults.standard.double(forKey: key)
    }
    static func hudMode() -> HUDMode {
        if let raw = UserDefaults.standard.string(forKey: "hudMode"), let mode = HUDMode(rawValue: raw) {
            return mode
        }
        if UserDefaults.standard.bool(forKey: "hud") {
            return .apple
        }
        return .overlay
    }
    static func theme() -> LauncherTheme {
        if let raw = UserDefaults.standard.string(forKey: "theme"), let t = LauncherTheme(rawValue: raw) {
            return t
        }
        return .sunset
    }
}
