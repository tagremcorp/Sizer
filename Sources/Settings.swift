import AppKit

/// A key combination. `flags` uses NSEvent.ModifierFlags raw values, the same
/// encoding SizeUp stores as "ComboFlags", so its settings import 1:1.
struct Shortcut: Equatable {
    var keyCode: Int          // -1 = no shortcut
    var flags: UInt

    static let none = Shortcut(keyCode: -1, flags: 0)
    var isEmpty: Bool { keyCode < 0 }
    var modifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: flags).intersection([.command, .option, .control, .shift])
    }
}

private let CTRL: UInt = 0x40000, OPT: UInt = 0x80000, CMD: UInt = 0x100000, SHIFT: UInt = 0x20000

enum Action: String, CaseIterable {
    case left = "Left", right = "Right", up = "Up", down = "Down"
    case upperLeft = "Upper Left", upperRight = "Upper Right"
    case lowerLeft = "Lower Left", lowerRight = "Lower Right"
    case fullScreen = "Full Screen", center = "Center"
    case prevMonitor = "Prev Monitor", nextMonitor = "Next Monitor"
    case snapBack = "SnapBack"
    case spacePrev = "Space Prev", spaceNext = "Space Next"
    case spaceAbove = "Space Above", spaceBelow = "Space Below"

    var title: String {
        switch self {
        case .prevMonitor: return "Send Window to Prev. Monitor"
        case .nextMonitor: return "Send Window to Next Monitor"
        case .spacePrev: return "Send Window to Prev. Space"
        case .spaceNext: return "Send Window to Next Space"
        case .spaceAbove: return "Send Window to Space Above"
        case .spaceBelow: return "Send Window to Space Below"
        case .snapBack: return "SnapBack Window"
        case .fullScreen: return "Make Window Full Screen"
        default: return "Send Window \(rawValue)"
        }
    }

    /// SizeUp's factory defaults (also what was on this Mac).
    var defaultShortcut: Shortcut {
        let cco = CTRL | OPT | CMD, cos = CTRL | OPT | SHIFT, co = CTRL | OPT, cc = CTRL | CMD
        switch self {
        case .left: return Shortcut(keyCode: 123, flags: cco)
        case .right: return Shortcut(keyCode: 124, flags: cco)
        case .up: return Shortcut(keyCode: 126, flags: cco)
        case .down: return Shortcut(keyCode: 125, flags: cco)
        case .upperLeft: return Shortcut(keyCode: 123, flags: cos)
        case .upperRight: return Shortcut(keyCode: 126, flags: cos)
        case .lowerLeft: return Shortcut(keyCode: 125, flags: cos)
        case .lowerRight: return Shortcut(keyCode: 124, flags: cos)
        case .fullScreen: return Shortcut(keyCode: 46, flags: cco)   // M
        case .center: return Shortcut(keyCode: 8, flags: cco)        // C
        case .prevMonitor: return Shortcut(keyCode: 123, flags: co)
        case .nextMonitor: return Shortcut(keyCode: 124, flags: co)
        case .snapBack: return Shortcut(keyCode: 44, flags: cco)     // /
        case .spacePrev: return Shortcut(keyCode: 123, flags: cc)
        case .spaceNext: return Shortcut(keyCode: 124, flags: cc)
        case .spaceAbove: return Shortcut(keyCode: 126, flags: cc)
        case .spaceBelow: return Shortcut(keyCode: 125, flags: cc)
        }
    }

    var symbol: String {
        switch self {
        case .left: return "rectangle.lefthalf.filled"
        case .right: return "rectangle.righthalf.filled"
        case .up: return "rectangle.tophalf.filled"
        case .down: return "rectangle.bottomhalf.filled"
        case .upperLeft: return "rectangle.inset.topleft.filled"
        case .upperRight: return "rectangle.inset.topright.filled"
        case .lowerLeft: return "rectangle.inset.bottomleft.filled"
        case .lowerRight: return "rectangle.inset.bottomright.filled"
        case .fullScreen: return "rectangle.inset.filled"
        case .center: return "rectangle.center.inset.filled"
        case .prevMonitor: return "arrow.left.to.line.compact"
        case .nextMonitor: return "arrow.right.to.line.compact"
        case .snapBack: return "arrow.uturn.backward"
        case .spacePrev: return "arrow.left.square"
        case .spaceNext: return "arrow.right.square"
        case .spaceAbove: return "arrow.up.square"
        case .spaceBelow: return "arrow.down.square"
        }
    }

    var isSplit: Bool { [.left, .right, .up, .down].contains(self) }
    var isQuarter: Bool { [.upperLeft, .upperRight, .lowerLeft, .lowerRight].contains(self) }
}

/// Fractional region of the usable screen area (top-left origin).
struct Region { var x, y, w, h: CGFloat }

final class Settings {
    static let shared = Settings()
    static let sizeUpDomain = "com.irradiatedsoftware.SizeUp" as CFString
    private let d = UserDefaults.standard
    var onChange: (() -> Void)?

    private init() {
        d.register(defaults: [
            "Enabled": true,
            "MarginTop": 0.0, "MarginLeft": 0.0, "MarginBottom": 0.0, "MarginRight": 0.0,
            "PartitionGap": 0.0,
            "SplitHorizontal": 0.5, "SplitVertical": 0.5,
            "QuarterHorizontal": 0.5, "QuarterVertical": 0.5,
            "MoveThenResize": false,
            "CenterNonResizable": true,
            "KeepInBounds": true,
            "ProportionalMonitor": true,
            "ShowOverlay": true,
        ])
    }

    private func changed() { onChange?() }

    // MARK: shortcuts
    func shortcut(for a: Action) -> Shortcut {
        if let all = d.dictionary(forKey: "Shortcuts"), let e = all[a.rawValue] as? [String: Any],
           let c = e["ComboCode"] as? Int, let f = e["ComboFlags"] as? Int {
            return Shortcut(keyCode: c, flags: UInt(f))
        }
        return a.defaultShortcut
    }

    func setShortcut(_ s: Shortcut, for a: Action) {
        var all = d.dictionary(forKey: "Shortcuts") ?? [:]
        all[a.rawValue] = ["ComboCode": s.keyCode, "ComboFlags": Int(s.flags)]
        d.set(all, forKey: "Shortcuts")
        changed()
    }

    // MARK: values
    private func dbl(_ k: String) -> CGFloat { CGFloat(d.double(forKey: k)) }
    private func setDbl(_ k: String, _ v: CGFloat) { d.set(Double(v), forKey: k); changed() }
    private func setBool(_ k: String, _ v: Bool) { d.set(v, forKey: k); changed() }

    var enabled: Bool { get { d.bool(forKey: "Enabled") } set { setBool("Enabled", newValue) } }
    var marginTop: CGFloat { get { dbl("MarginTop") } set { setDbl("MarginTop", newValue) } }
    var marginLeft: CGFloat { get { dbl("MarginLeft") } set { setDbl("MarginLeft", newValue) } }
    var marginBottom: CGFloat { get { dbl("MarginBottom") } set { setDbl("MarginBottom", newValue) } }
    var marginRight: CGFloat { get { dbl("MarginRight") } set { setDbl("MarginRight", newValue) } }
    var partitionGap: CGFloat { get { dbl("PartitionGap") } set { setDbl("PartitionGap", newValue) } }
    var splitHorizontal: CGFloat { get { dbl("SplitHorizontal") } set { setDbl("SplitHorizontal", newValue) } }
    var splitVertical: CGFloat { get { dbl("SplitVertical") } set { setDbl("SplitVertical", newValue) } }
    var quarterHorizontal: CGFloat { get { dbl("QuarterHorizontal") } set { setDbl("QuarterHorizontal", newValue) } }
    var quarterVertical: CGFloat { get { dbl("QuarterVertical") } set { setDbl("QuarterVertical", newValue) } }
    var moveThenResize: Bool { get { d.bool(forKey: "MoveThenResize") } set { setBool("MoveThenResize", newValue) } }
    var centerNonResizable: Bool { get { d.bool(forKey: "CenterNonResizable") } set { setBool("CenterNonResizable", newValue) } }
    var keepInBounds: Bool { get { d.bool(forKey: "KeepInBounds") } set { setBool("KeepInBounds", newValue) } }
    var proportionalMonitor: Bool { get { d.bool(forKey: "ProportionalMonitor") } set { setBool("ProportionalMonitor", newValue) } }
    var showOverlay: Bool { get { d.bool(forKey: "ShowOverlay") } set { setBool("ShowOverlay", newValue) } }

    func region(for a: Action) -> Region? {
        let sh = splitHorizontal, sv = splitVertical, qh = quarterHorizontal, qv = quarterVertical
        switch a {
        case .left: return Region(x: 0, y: 0, w: sh, h: 1)
        case .right: return Region(x: sh, y: 0, w: 1 - sh, h: 1)
        case .up: return Region(x: 0, y: 0, w: 1, h: sv)
        case .down: return Region(x: 0, y: sv, w: 1, h: 1 - sv)
        case .upperLeft: return Region(x: 0, y: 0, w: qh, h: qv)
        case .upperRight: return Region(x: qh, y: 0, w: 1 - qh, h: qv)
        case .lowerLeft: return Region(x: 0, y: qv, w: qh, h: 1 - qv)
        case .lowerRight: return Region(x: qh, y: qv, w: 1 - qh, h: 1 - qv)
        case .fullScreen: return Region(x: 0, y: 0, w: 1, h: 1)
        default: return nil
        }
    }

    func restoreDefaults() {
        for k in ["Shortcuts", "MarginTop", "MarginLeft", "MarginBottom", "MarginRight", "PartitionGap",
                  "SplitHorizontal", "SplitVertical", "QuarterHorizontal", "QuarterVertical",
                  "MoveThenResize", "CenterNonResizable", "KeepInBounds", "ProportionalMonitor", "ShowOverlay"] {
            d.removeObject(forKey: k)
        }
        changed()
    }

    // MARK: SizeUp import
    static var sizeUpHasSettings: Bool {
        CFPreferencesCopyAppValue("Left" as CFString, sizeUpDomain) != nil
    }

    private func sizeUp(_ key: String) -> Any? {
        CFPreferencesAppSynchronize(Settings.sizeUpDomain)
        return CFPreferencesCopyAppValue(key as CFString, Settings.sizeUpDomain)
    }

    /// Copies SizeUp's shortcuts, split positions and options. Returns how many shortcuts were found.
    @discardableResult
    func importFromSizeUp() -> Int {
        var found = 0
        var all = d.dictionary(forKey: "Shortcuts") ?? [:]
        for a in Action.allCases {
            guard let e = sizeUp(a.rawValue) as? [String: Any] else { continue }
            if let c = (e["ComboCode"] as? NSNumber)?.intValue, let f = (e["ComboFlags"] as? NSNumber)?.intValue {
                all[a.rawValue] = ["ComboCode": c, "ComboFlags": f]
                found += 1
            }
            let w = (e["Width"] as? NSNumber).map { CGFloat($0.doubleValue) }
            let h = (e["Height"] as? NSNumber).map { CGFloat($0.doubleValue) }
            switch a {
            case .left: if let w, w > 0, w < 1 { d.set(Double(w), forKey: "SplitHorizontal") }
            case .up: if let h, h > 0, h < 1 { d.set(Double(h), forKey: "SplitVertical") }
            case .upperLeft:
                if let w, w > 0, w < 1 { d.set(Double(w), forKey: "QuarterHorizontal") }
                if let h, h > 0, h < 1 { d.set(Double(h), forKey: "QuarterVertical") }
            default: break
            }
        }
        d.set(all, forKey: "Shortcuts")

        let margins = [("MarginUp", "MarginTop"), ("MarginLeft", "MarginLeft"),
                       ("MarginDown", "MarginBottom"), ("MarginRight", "MarginRight")]
        for (src, dst) in margins {
            if let n = sizeUp(src) as? NSNumber, n.doubleValue >= 0 { d.set(n.doubleValue, forKey: dst) }
        }
        if let on = sizeUp("PartitionMarginsEnabled") as? NSNumber, on.boolValue,
           let n = (sizeUp("MarginHorizontal") ?? sizeUp("MarginVertical")) as? NSNumber {
            d.set(n.doubleValue, forKey: "PartitionGap")
        }
        if let n = sizeUp("CenterNonResizableWindows") as? NSNumber { d.set(n.boolValue, forKey: "CenterNonResizable") }
        if let n = sizeUp("ShowOverlay") as? NSNumber { d.set(n.boolValue, forKey: "ShowOverlay") }
        if let n = sizeUp("ShortcutsDisabled") as? NSNumber { d.set(!n.boolValue, forKey: "Enabled") }
        d.set(true, forKey: "ImportedFromSizeUp")
        changed()
        return found
    }

    var hasImported: Bool { d.bool(forKey: "ImportedFromSizeUp") }
}
