import AppKit
import Carbon

/// System-wide shortcuts through Carbon's RegisterEventHotKey (no extra permission needed).
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private var refs: [EventHotKeyRef] = []
    private var actions: [UInt32: Action] = [:]
    private(set) var failed: Set<Action> = []
    private var suspended = false
    var handler: ((Action) -> Void)?

    private init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var id = EventHotKeyID()
            let st = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                       nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            if st == noErr, let a = HotKeyCenter.shared.actions[id.id] {
                DispatchQueue.main.async { HotKeyCenter.shared.handler?(a) }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }

    func reload() {
        unregisterAll()
        guard Settings.shared.enabled, !suspended else { return }
        for (i, a) in Action.allCases.enumerated() {
            let s = Settings.shared.shortcut(for: a)
            guard !s.isEmpty else { continue }
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x537A7230), id: UInt32(i + 1)) // 'Szr0'
            let st = RegisterEventHotKey(UInt32(s.keyCode), carbonModifiers(s.modifiers), id,
                                         GetApplicationEventTarget(), 0, &ref)
            if st == noErr, let ref {
                refs.append(ref)
                actions[id.id] = a
            } else {
                failed.insert(a)
            }
        }
        // Diagnostics: `defaults read local.Sizer LastRegistration`
        UserDefaults.standard.set("\(refs.count) shortcuts registered"
            + (failed.isEmpty ? "" : "; in use elsewhere: " + failed.map(\.rawValue).sorted().joined(separator: ", ")),
            forKey: "LastRegistration")
    }

    func suspend() { suspended = true; unregisterAll() }
    func resume() { suspended = false; reload() }

    private func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        actions.removeAll()
        failed.removeAll()
    }

    private func carbonModifiers(_ f: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if f.contains(.command) { m |= UInt32(cmdKey) }
        if f.contains(.option) { m |= UInt32(optionKey) }
        if f.contains(.control) { m |= UInt32(controlKey) }
        if f.contains(.shift) { m |= UInt32(shiftKey) }
        return m
    }
}

enum KeyNames {
    private static let special: [Int: String] = [
        123: "←", 124: "→", 125: "↓", 126: "↑", 36: "↩", 76: "⌤", 48: "⇥", 49: "Space", 51: "⌫", 117: "⌦",
        53: "⎋", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟", 71: "⌧",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9",
        109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17",
        79: "F18", 80: "F19", 90: "F20",
    ]
    static let functionKeys: Set<Int> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]

    static func keyName(_ code: Int) -> String {
        if let s = special[code] { return s }
        return translate(code)?.uppercased() ?? "#\(code)"
    }

    static func display(_ s: Shortcut) -> String {
        guard !s.isEmpty else { return "" }
        let m = s.modifiers
        var out = ""
        if m.contains(.control) { out += "⌃" }
        if m.contains(.option) { out += "⌥" }
        if m.contains(.shift) { out += "⇧" }
        if m.contains(.command) { out += "⌘" }
        return out + keyName(s.keyCode)
    }

    /// keyEquivalent string for showing a shortcut in an NSMenu.
    static func menuKey(_ code: Int) -> String {
        let fn: [Int: Int] = [123: NSLeftArrowFunctionKey, 124: NSRightArrowFunctionKey,
                              125: NSDownArrowFunctionKey, 126: NSUpArrowFunctionKey]
        if let f = fn[code], let u = UnicodeScalar(f) { return String(Character(u)) }
        if code == 49 { return " " }
        if code == 36 { return "\r" }
        return translate(code)?.lowercased() ?? ""
    }

    private static func translate(_ code: Int) -> String? {
        guard let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        return data.withUnsafeBytes { raw -> String? in
            guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            var dead: UInt32 = 0
            var chars = [UniChar](repeating: 0, count: 4)
            var len = 0
            let st = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                    OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
            guard st == noErr, len > 0 else { return nil }
            return String(utf16CodeUnits: chars, count: len)
        }
    }
}
