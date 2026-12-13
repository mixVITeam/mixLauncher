// A game controller drives the launcher window like a keyboard: the D-pad
// and left stick move between controls (Tab, Shift-Tab, arrows), A presses,
// B goes back and the shoulder buttons change page. In the controller
// layout the buttons drive it directly.
// Input only counts while the launcher is the app in front, and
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
        on(pad.dpad.up) { [weak self] in self?.send(.up) }
        on(pad.dpad.down) { [weak self] in self?.send(.down) }
        on(pad.dpad.left) { [weak self] in self?.send(.left) }
        on(pad.dpad.right) { [weak self] in self?.send(.right) }
        on(pad.buttonA) { [weak self] in self?.send(.a) }
        on(pad.buttonB) { [weak self] in self?.send(.b) }
        on(pad.leftShoulder) { [weak self] in self?.send(.lb) }
        on(pad.rightShoulder) { [weak self] in self?.send(.rb) }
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
        if ny != stick.y, ny != 0 { send(ny > 0 ? .up : .down) }
        if nx != stick.x, nx != 0 { send(nx < 0 ? .left : .right) }
        stick = (nx, ny)
    }

    private enum Command { case up, down, left, right, a, b, lb, rb }

    /// The controller layout takes commands directly; the window gets them as keys.
    private func send(_ command: Command) {
        guard NSApp.isActive, NSApp.keyWindow != nil, let model else { return }
        if model.controllerMode, model.tvTester {
            // Every button is being tested: only B held for a second leaves.
            guard command == .b else { return }
            Task { @MainActor [weak model] in
                try? await Task.sleep(for: .seconds(1))
                if GCController.controllers().contains(where: { $0.extendedGamepad?.buttonB.isPressed == true }) {
                    model?.tvTester = false
                }
            }
            return
        }
        if model.controllerMode {
            let rows = model.tvRows(model.tvTile, rumble: model.tvRumble ?? LivePadMonitor())
            switch command {
            case .up: model.tvMove(0, -1, rows: rows)
            case .down: model.tvMove(0, 1, rows: rows)
            case .left: model.tvMove(-1, 0, rows: rows)
            case .right: model.tvMove(1, 0, rows: rows)
            case .a: model.tvPress(rows: rows)
            case .b: model.tvBack()
            case .lb: model.tvPage(-1)
            case .rb: model.tvPage(1)
            }
            return
        }
        switch command {
        case .up: key(48, "\t", shift: true)
        case .down: key(48, "\t")
        case .left: arrow(123, NSLeftArrowFunctionKey)
        case .right: arrow(124, NSRightArrowFunctionKey)
        case .a: key(49, " ")
        case .b: key(53, "\u{1b}")
        case .lb: page(-1)
        case .rb: page(1)
        }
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
}
