// A game controller drives the launcher window like a keyboard: the D-pad
// and left stick move between controls (Tab, Shift-Tab, arrows), A presses,
// B goes back, the shoulder buttons change page and Menu starts the game
// from Home. Input only counts while the launcher is the app in front, and
// never on the Controls page, whose tester needs every button for itself.
import AppKit
import GameController

@MainActor
final class PadNavigation {
    private weak var model: LauncherModel?
    /// Which stick directions are tilted past the threshold, so a tilt is one press.
    private var stick: (x: Int, y: Int) = (0, 0)

    init(model: LauncherModel) {
        self.model = model
        GCController.controllers().forEach(attach)
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
            guard let pad = note.object as? GCController else { return }
            MainActor.assumeIsolated { self?.attach(pad) }
        }
    }

    private func attach(_ controller: GCController) {
        guard let pad = controller.extendedGamepad else { return }
        func on(_ button: GCControllerButtonInput, _ action: @escaping @MainActor () -> Void) {
            button.pressedChangedHandler = { _, _, pressed in
                if pressed { MainActor.assumeIsolated { action() } }
            }
        }
        on(pad.dpad.up) { [weak self] in self?.key(48, "\t", shift: true) }
        on(pad.dpad.down) { [weak self] in self?.key(48, "\t") }
        on(pad.dpad.left) { [weak self] in self?.arrow(123, NSLeftArrowFunctionKey) }
        on(pad.dpad.right) { [weak self] in self?.arrow(124, NSRightArrowFunctionKey) }
        on(pad.buttonA) { [weak self] in self?.key(49, " ") }
        on(pad.buttonB) { [weak self] in self?.key(53, "\u{1b}") }
        on(pad.leftShoulder) { [weak self] in self?.page(-1) }
        on(pad.rightShoulder) { [weak self] in self?.page(1) }
        on(pad.buttonMenu) { [weak self] in self?.play() }
        pad.leftThumbstick.valueChangedHandler = { [weak self] _, x, y in
            MainActor.assumeIsolated { self?.tilt(x: x, y: y) }
        }
    }

    /// The left stick as a D-pad: one press when it crosses 0.6, none again
    /// until it comes back under 0.3.
    private func tilt(x: Float, y: Float) {
        func step(_ value: Float, _ last: Int) -> Int {
            abs(value) > 0.6 ? (value > 0 ? 1 : -1) : (abs(value) < 0.3 ? 0 : last)
        }
        let nx = step(x, stick.x), ny = step(y, stick.y)
        if ny != stick.y, ny != 0 { key(48, "\t", shift: ny > 0) }
        if nx != stick.x, nx != 0 { nx < 0 ? arrow(123, NSLeftArrowFunctionKey) : arrow(124, NSRightArrowFunctionKey) }
        stick = (nx, ny)
    }

    private var active: Bool { NSApp.isActive && NSApp.keyWindow != nil && model?.page != .controls }

    /// A control has focus: with none, a key other than Tab only beeps.
    private var focused: Bool {
        guard let window = NSApp.keyWindow, let responder = window.firstResponder else { return false }
        return responder !== window && responder !== window.contentView
    }

    private func arrow(_ code: UInt16, _ function: Int) {
        key(code, String(UnicodeScalar(UInt32(function)).map(Character.init) ?? " "))
    }

    private func key(_ code: UInt16, _ characters: String, shift: Bool = false) {
        guard active, let window = NSApp.keyWindow, code == 48 || focused else { return }
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: shift ? .shift : [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: code)
            else { continue }
            NSApp.sendEvent(event)
        }
    }

    private func page(_ step: Int) {
        guard active, let model else { return }
        let pages = AppPage.allCases
        let index = pages.firstIndex(of: model.page) ?? 0
        model.page = pages[(index + step + pages.count) % pages.count]
        if model.page == .storage { model.refreshCaches() }
        if model.page == .controls { model.refreshControllers() }
    }

    private func play() {
        guard active, let model, model.page == .home, model.ready, !model.busy, !Mac.gameRunning else { return }
        model.play()
    }
}
