// Controllers and input: the layers and pads the Controls page shows.
import AppKit
import Foundation
import GameController
import SwiftUI
import UniformTypeIdentifiers

/// Gameplay control context layer shown in the Controls preview and layout table.
enum ControlLayer: String, CaseIterable, Identifiable {
    case onFoot
    case driving

    var id: String { rawValue }

    var title: String {
        switch self {
        case .onFoot: "On foot"
        case .driving: "Driving"
        }
    }
}

/// Visual hardware device rendered in the Launcher's Controls preview.
enum ControllerVisualKind: String, CaseIterable, Identifiable {
    case xboxSeries
    case xboxOne
    case dualsense
    case dualshock4
    case keyboardMouse

    var id: String { rawValue }

    var title: String {
        switch self {
        case .xboxSeries: "Xbox Series X|S"
        case .xboxOne: "Xbox One"
        case .dualsense: "PlayStation DualSense (PS5)"
        case .dualshock4: "PlayStation DualShock 4 (PS4)"
        case .keyboardMouse: "Keyboard & Mouse"
        }
    }

    var subtitle: String {
        switch self {
        case .xboxSeries: "Asymmetric sticks · Hybrid D-Pad · Share button"
        case .xboxOne: "Asymmetric sticks · Classic cross D-Pad"
        case .dualsense: "Symmetric sticks · Touchpad & blue light strips"
        case .dualshock4: "Symmetric sticks · Top lightbar · DualShock layout"
        case .keyboardMouse: "Native WASD + Mouse capture + Auto On-Foot / Driving layers"
        }
    }

    var symbol: String {
        switch self {
        case .keyboardMouse: "keyboard.fill"
        default: "gamecontroller.fill"
        }
    }

    func mappings(for layer: ControlLayer) -> [(action: String, control: String)] {
        switch (self, layer) {
        case (.dualsense, .onFoot), (.dualshock4, .onFoot):
            let share = self == .dualsense ? "Create" : "Share"
            return [
                ("Sprint / Climb (hold/tap)", "✕ (A)"),
                ("Reload / Melee", "○ (B)"),
                ("Jump / Vault", "□ (X)"),
                ("Enter / Exit Vehicle", "△ (Y)"),
                ("Weapon Wheel / Aim", "L1 / L2"),
                ("Cover / Fire / Punch", "R1 / R2"),
                ("Move / Look · Crouch / Back", "LS / RS · L3 / R3"),
                ("Phone / Interact / Pause", "D-Pad Up / D-Pad Right / Options · \(share)"),
            ]
        case (.dualsense, .driving), (.dualshock4, .driving):
            let share = self == .dualsense ? "Create" : "Share"
            return [
                ("Throttle / Brake & Reverse", "R2 / L2"),
                ("Steer / Lean / Pitch", "LS Left-Right / LS Up-Down"),
                ("Handbrake / Headlights", "R1 / D-Pad Right"),
                ("Drive-by Aim & Fire", "L1 / R1"),
                ("Radio / Horn", "D-Pad Left / L3"),
                ("Switch Weapon", "□ (X)"),
                ("Exit Vehicle / Cinematic", "△ (Y) / ○ (B)"),
                ("Pause Map / Camera View", "Options / \(share)"),
            ]
        case (.xboxSeries, .onFoot), (.xboxOne, .onFoot):
            let center = self == .xboxSeries ? "View / Share / Menu" : "View / Menu"
            return [
                ("Sprint / Confirm", "A"),
                ("Reload / Melee", "B"),
                ("Jump / Vault", "X"),
                ("Enter / Exit Vehicle", "Y"),
                ("Weapon Wheel / Aim", "LB / LT"),
                ("Cover / Fire / Punch", "RB / RT"),
                ("Move / Look · Crouch / Back", "LS / RS · LS Click / RS Click"),
                ("Phone / Interact / System", "D-Pad Up / Right · \(center)"),
            ]
        case (.xboxSeries, .driving), (.xboxOne, .driving):
            let center = self == .xboxSeries ? "View / Share / Menu" : "View / Menu"
            return [
                ("Throttle / Brake & Reverse", "RT / LT"),
                ("Steer / Lean / Pitch", "LS Left-Right / LS Up-Down"),
                ("Handbrake / Headlights", "RB / D-Pad Right"),
                ("Drive-by Aim & Fire", "LB / RB"),
                ("Radio / Horn", "D-Pad Left / LS Click"),
                ("Switch Weapon", "X"),
                ("Exit Vehicle / Cinematic", "Y / B"),
                ("Pause Map / Camera View", center),
            ]
        case (.keyboardMouse, .onFoot):
            return [
                ("Move / Strafe", "W A S D"),
                ("Look / Aim / Fire", "Mouse / Right Click / Left Click"),
                ("Sprint / Jump / Reload", "Shift / Space / R"),
                ("Enter or Leave Vehicle", "F"),
                ("Interact / Cover / Wheel", "E / Q / Tab"),
                ("Crouch / Look Behind / Camera", "Ctrl / C / V"),
                ("Phone & Menus", "Arrows / Enter / Backspace"),
                ("Pause Map / Resync Layer", "Esc or P / ` (Backtick)"),
            ]
        case (.keyboardMouse, .driving):
            return [
                ("Throttle / Brake & Reverse", "W / S"),
                ("Steer Left / Right", "A / D"),
                ("Handbrake / Lean & Pitch", "Space / Shift & Ctrl"),
                ("Drive-by Aim & Fire", "Left & Right Click"),
                ("Horn / Radio / Headlights", "E / Q / H"),
                ("Enter / Leave Vehicle", "F"),
                ("Camera / Menus", "V / Arrows / Enter"),
                ("Pause Map / Resync Layer", "Esc or P / ` (Backtick)"),
            ]
        }
    }
}

/// Preferred input profile shown in the Controls page and forwarded via MIX_* switches.
enum InputProfile: String, CaseIterable, Identifiable {
    case auto
    case dualsense
    case dualshock4
    case xboxSeries
    case xboxOne
    case keyboardMouse

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: "Auto-detect (Recommended)"
        case .dualsense: "PlayStation DualSense (PS5)"
        case .dualshock4: "PlayStation DualShock 4 (PS4)"
        case .xboxSeries: "Xbox Series X|S"
        case .xboxOne: "Xbox One"
        case .keyboardMouse: "Keyboard & Mouse"
        }
    }

    var symbol: String {
        switch self {
        case .keyboardMouse: "keyboard.fill"
        default: "gamecontroller.fill"
        }
    }

    var usesGamepad: Bool { self != .keyboardMouse }

    var mappings: [(action: String, control: String)] {
        mappings(for: .onFoot)
    }

    func mappings(for layer: ControlLayer) -> [(action: String, control: String)] {
        switch self {
        case .dualsense: ControllerVisualKind.dualsense.mappings(for: layer)
        case .dualshock4: ControllerVisualKind.dualshock4.mappings(for: layer)
        case .xboxSeries, .auto: ControllerVisualKind.xboxSeries.mappings(for: layer)
        case .xboxOne: ControllerVisualKind.xboxOne.mappings(for: layer)
        case .keyboardMouse: ControllerVisualKind.keyboardMouse.mappings(for: layer)
        }
    }
}

/// Snapshot of a connected macOS GameController device.
struct ConnectedPad: Identifiable {
    let id: String
    let name: String
    let category: String
    let battery: String?
}
