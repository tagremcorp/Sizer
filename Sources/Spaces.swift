import AppKit
import ApplicationServices

/// Moves a window to the neighbouring Space the way SizeUp's "Spaces mouse hack" did:
/// hold the window by its title bar, press Mission Control's "Move left/right a space"
/// shortcut, then let go. The window travels with the Space switch.
final class Spaces {
    static let shared = Spaces()
    private let queue = DispatchQueue(label: "sizer.spaces")
    private var busy = false

    struct MCShortcut { let enabled: Bool; let keyCode: CGKeyCode; let flags: CGEventFlags }

    /// Mission Control's shortcut: symbolic hot key 79 = move left a space, 81 = right.
    static func missionControlShortcut(right: Bool) -> MCShortcut {
        let id = right ? "81" : "79"
        let all = UserDefaults(suiteName: "com.apple.symbolichotkeys")?.dictionary(forKey: "AppleSymbolicHotKeys")
        let e = all?[id] as? [String: Any]
        let enabled = (e?["enabled"] as? NSNumber)?.boolValue ?? true
        if let v = e?["value"] as? [String: Any], let p = v["parameters"] as? [NSNumber], p.count == 3 {
            return MCShortcut(enabled: enabled, keyCode: CGKeyCode(p[1].intValue),
                              flags: CGEventFlags(rawValue: UInt64(p[2].intValue)))
        }
        return MCShortcut(enabled: enabled, keyCode: right ? 124 : 123, flags: CGEventFlags(rawValue: 0x840000))
    }

    func move(_ win: AXUIElement, frame f: CGRect, right: Bool, action: Action) {
        guard !busy else { return }
        let mc = Spaces.missionControlShortcut(right: right)
        guard mc.enabled else {
            Overlay.shared.show(symbol: "exclamationmark.triangle",
                                text: "Turn on “Move \(right ? "right" : "left") a space” in Keyboard Shortcuts › Mission Control",
                                on: Screens.screen(for: f), force: true)
            return
        }
        guard let grab = grabPoint(win, f) else { return }
        busy = true
        let screen = Screens.screen(for: f)

        queue.async {
            // Wait for the user to let go of the shortcut's modifier keys; otherwise they
            // mix into the Mission Control keystroke.
            let mods: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
            var waited = 0
            while !CGEventSource.flagsState(.combinedSessionState).intersection(mods).isEmpty && waited < 3000 {
                if waited == 150 {
                    DispatchQueue.main.async { Overlay.shared.show(symbol: "keyboard", text: "Release Keys", on: screen, hold: true) }
                }
                usleep(10_000); waited += 10
            }

            let src = CGEventSource(stateID: .hidSystemState)
            let restore = CGEvent(source: nil)?.location ?? grab
            func mouse(_ t: CGEventType, _ p: CGPoint) {
                CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?
                    .post(tap: .cghidEventTap)
            }
            func key(_ down: Bool) {
                let e = CGEvent(keyboardEventSource: src, virtualKey: mc.keyCode, keyDown: down)
                e?.flags = mc.flags
                e?.post(tap: .cghidEventTap)
            }

            mouse(.mouseMoved, grab)
            usleep(20_000)
            mouse(.leftMouseDown, grab)
            usleep(60_000)
            mouse(.leftMouseDragged, CGPoint(x: grab.x + 1, y: grab.y))
            usleep(60_000)
            mouse(.leftMouseDragged, grab)
            usleep(60_000)
            key(true); usleep(20_000); key(false)
            usleep(450_000)                       // Space switch animation
            mouse(.leftMouseUp, grab)
            usleep(20_000)
            mouse(.mouseMoved, restore)

            DispatchQueue.main.async {
                self.busy = false
                if let now = AX.frame(win) { WindowMover.shared.remember(win, original: f, now: now) }
                Overlay.shared.show(symbol: action.symbol, text: nil, on: screen)
            }
        }
    }

    /// A point on the window's title bar / toolbar that is not a control, found by
    /// hit-testing the top strip of the window.
    private func grabPoint(_ win: AXUIElement, _ f: CGRect) -> CGPoint? {
        let app = AXUIElementCreateApplication(AX.pid(win))
        let ok: Set<String> = [kAXWindowRole, kAXToolbarRole, kAXStaticTextRole, "AXTitleBar", kAXUnknownRole]
        for dy in [CGFloat(8), 14, 20] {
            var x = f.minX + 90
            while x < f.maxX - 30 {
                var el: AXUIElement?
                if AXUIElementCopyElementAtPosition(app, Float(x), Float(f.minY + dy), &el) == .success,
                   let el, let r = AX.role(el), ok.contains(r) {
                    return CGPoint(x: x, y: f.minY + dy)
                }
                x += 24
            }
        }
        return CGPoint(x: f.midX, y: f.minY + 8)
    }
}
