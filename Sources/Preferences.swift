import AppKit
import ServiceManagement

/// Click to record a shortcut; Esc cancels, Delete clears.
final class ShortcutRecorder: NSButton {
    var shortcut: Shortcut { didSet { refresh() } }
    var onChange: ((Shortcut) -> Void)?
    private var monitor: Any?
    private var recording = false

    init(_ s: Shortcut) {
        shortcut = s
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(clicked)
        widthAnchor.constraint(equalToConstant: 150).isActive = true
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func refresh() {
        title = recording ? "Type shortcut…" : (shortcut.isEmpty ? "Click to record" : KeyNames.display(shortcut))
    }

    @objc private func clicked() { recording ? stop() : start() }

    private func start() {
        ShortcutRecorder.active?.stop()
        ShortcutRecorder.active = self
        recording = true
        refresh()
        HotKeyCenter.shared.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            self?.handle(e)
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        if ShortcutRecorder.active === self { ShortcutRecorder.active = nil }
        refresh()
        HotKeyCenter.shared.resume()
    }

    private static weak var active: ShortcutRecorder?

    private func handle(_ e: NSEvent) {
        let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
        let code = Int(e.keyCode)
        if mods.isEmpty && code == 53 { return stop() }                       // Esc
        if mods.isEmpty && (code == 51 || code == 117) {                       // Delete
            shortcut = .none; onChange?(.none); return stop()
        }
        let needsMods = !KeyNames.functionKeys.contains(code)
        if needsMods && mods.subtracting(.shift).isEmpty { NSSound.beep(); return }
        let s = Shortcut(keyCode: code, flags: mods.rawValue)
        shortcut = s
        onChange?(s)
        stop()
    }
}

final class PreferencesController: NSWindowController, NSWindowDelegate {
    private var recorders: [Action: ShortcutRecorder] = [:]
    private var refreshers: [() -> Void] = []

    convenience init() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 560),
                         styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
        w.title = "Sizer Preferences"
        self.init(window: w)
        w.delegate = self
        let tabs = NSTabView()
        tabs.addTabViewItem(item("Shortcuts", shortcutsView()))
        tabs.addTabViewItem(item("Behavior", behaviorView()))
        tabs.addTabViewItem(item("Margins", marginsView()))
        w.contentView = tabs
        w.center()
    }

    private func item(_ label: String, _ v: NSView) -> NSTabViewItem {
        let i = NSTabViewItem(identifier: label)
        i.label = label
        let holder = NSView()
        holder.addSubview(v)
        v.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: holder.topAnchor, constant: 16),
            v.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: 20),
            v.trailingAnchor.constraint(lessThanOrEqualTo: holder.trailingAnchor, constant: -20),
        ])
        i.view = holder
        return i
    }

    func reloadAll() {
        for (a, r) in recorders { r.shortcut = Settings.shared.shortcut(for: a) }
        refreshers.forEach { $0() }
    }

    func windowWillClose(_ notification: Notification) {
        recorders.values.forEach { $0.stop() }
    }

    // MARK: Shortcuts tab
    private func shortcutsView() -> NSView {
        let groups: [(String, [Action])] = [
            ("Split Screen", [.left, .right, .up, .down]),
            ("Quarter Screen", [.upperLeft, .upperRight, .lowerLeft, .lowerRight]),
            ("Multiple Monitors", [.prevMonitor, .nextMonitor]),
            ("Spaces", [.spacePrev, .spaceNext, .spaceAbove, .spaceBelow]),
            ("Other", [.fullScreen, .center, .snapBack]),
        ]
        func column(_ gs: [(String, [Action])]) -> NSGridView {
            var rows: [[NSView]] = []
            for (name, actions) in gs {
                let h = NSTextField(labelWithString: name)
                h.font = .boldSystemFont(ofSize: 12)
                rows.append([h, NSGridCell.emptyContentView])
                for a in actions {
                    let r = ShortcutRecorder(Settings.shared.shortcut(for: a))
                    r.onChange = { [weak self] s in self?.assign(s, to: a) }
                    recorders[a] = r
                    rows.append([NSTextField(labelWithString: a.title.replacingOccurrences(of: "Send Window ", with: "") + ":"), r])
                }
            }
            let g = NSGridView(views: rows)
            g.rowSpacing = 6
            g.column(at: 0).xPlacement = .trailing
            return g
        }
        let left = column(Array(groups[0...1]) + [groups[4]])
        let right = column(Array(groups[2...3]))
        let cols = NSStackView(views: [left, right])
        cols.alignment = .top
        cols.spacing = 30

        let note = NSTextField(wrappingLabelWithString:
            "Click a shortcut to record a new one. Esc cancels, Delete clears it. "
            + "Space Above/Below have nothing to do on current macOS (Spaces are one row).")
        note.textColor = .secondaryLabelColor
        note.font = .systemFont(ofSize: 11)
        note.preferredMaxLayoutWidth = 580

        let reset = NSButton(title: "Restore Defaults", target: self, action: #selector(restoreDefaults))
        let imp = NSButton(title: "Import from SizeUp", target: self, action: #selector(importSizeUp))
        imp.isEnabled = Settings.sizeUpHasSettings
        let buttons = NSStackView(views: [reset, imp])

        let v = NSStackView(views: [cols, note, buttons])
        v.orientation = .vertical
        v.alignment = .leading
        v.spacing = 14
        return v
    }

    /// One combo per action: taking a shortcut clears it from any other action.
    private func assign(_ s: Shortcut, to a: Action) {
        if !s.isEmpty {
            for other in Action.allCases where other != a && Settings.shared.shortcut(for: other) == s {
                Settings.shared.setShortcut(.none, for: other)
                recorders[other]?.shortcut = .none
            }
        }
        Settings.shared.setShortcut(s, for: a)
    }

    @objc private func restoreDefaults() { Settings.shared.restoreDefaults(); reloadAll() }

    @objc private func importSizeUp() {
        Settings.shared.importFromSizeUp()
        reloadAll()
    }

    // MARK: Behavior tab
    private func check(_ title: String, _ help: String, get: @escaping () -> Bool, set: @escaping (Bool) -> Void) -> NSView {
        let b = NSButton(checkboxWithTitle: title, target: nil, action: nil)
        let box = ClosureTarget { set(b.state == .on) }
        b.target = box; b.action = #selector(ClosureTarget.fire)
        objc_setAssociatedObject(b, "t", box, .OBJC_ASSOCIATION_RETAIN)
        refreshers.append { b.state = get() ? .on : .off }
        b.state = get() ? .on : .off
        let h = NSTextField(wrappingLabelWithString: help)
        h.font = .systemFont(ofSize: 11)
        h.textColor = .secondaryLabelColor
        h.preferredMaxLayoutWidth = 560
        let s = NSStackView(views: [b, h])
        s.orientation = .vertical
        s.alignment = .leading
        s.spacing = 2
        s.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        h.translatesAutoresizingMaskIntoConstraints = false
        h.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 20).isActive = true
        return s
    }

    private func behaviorView() -> NSView {
        let st = Settings.shared
        let rows: [NSView] = [
            check("Enable Shortcuts", "Turn off when another app needs the same keys (Screen Sharing, remote desktops).",
                  get: { st.enabled }, set: { st.enabled = $0 }),
            check("Move on First Trigger, Resize on Second",
                  "Press Left once to move the window to the left edge, again to resize it to half the screen.",
                  get: { st.moveThenResize }, set: { st.moveThenResize = $0 }),
            check("Center Windows That Don't Resize Fully",
                  "Dialogs and windows with a fixed or maximum size are centered in the area instead.",
                  get: { st.centerNonResizable }, set: { st.centerNonResizable = $0 }),
            check("Try To Keep Windows in Bounds", "Center and monitor moves never leave part of a window off screen.",
                  get: { st.keepInBounds }, set: { st.keepInBounds = $0 }),
            check("Resize Windows Proportionally", "Next/Prev Monitor scales the window to the other display's size.",
                  get: { st.proportionalMonitor }, set: { st.proportionalMonitor = $0 }),
            check("Show Visual Action Overlay", "Flash a badge in the middle of the screen after each action.",
                  get: { st.showOverlay }, set: { st.showOverlay = $0 }),
            check("Start Sizer Automatically at Login", "",
                  get: { SMAppService.mainApp.status == .enabled },
                  set: { on in LoginItem.set(on) }),
        ]
        let v = NSStackView(views: rows + [splitsView()])
        v.orientation = .vertical
        v.alignment = .leading
        v.spacing = 12
        return v
    }

    private func slider(_ get: @escaping () -> CGFloat, _ set: @escaping (CGFloat) -> Void) -> NSView {
        let s = NSSlider(value: Double(get()) * 100, minValue: 10, maxValue: 90, target: nil, action: nil)
        s.widthAnchor.constraint(equalToConstant: 220).isActive = true
        let l = NSTextField(labelWithString: "")
        l.widthAnchor.constraint(equalToConstant: 44).isActive = true
        let upd = { l.stringValue = "\(Int(s.doubleValue.rounded()))%" }
        let box = ClosureTarget { set(CGFloat(s.doubleValue.rounded()) / 100); upd() }
        s.target = box; s.action = #selector(ClosureTarget.fire)
        objc_setAssociatedObject(s, "t", box, .OBJC_ASSOCIATION_RETAIN)
        refreshers.append { s.doubleValue = Double(get()) * 100; upd() }
        upd()
        return NSStackView(views: [s, l])
    }

    private func splitsView() -> NSView {
        let st = Settings.shared
        let h = NSTextField(labelWithString: "Partitions")
        h.font = .boldSystemFont(ofSize: 12)
        let g = NSGridView(views: [
            [NSTextField(labelWithString: "Split Screen – Left/Right width:"),
             slider({ st.splitHorizontal }, { st.splitHorizontal = $0 })],
            [NSTextField(labelWithString: "Split Screen – Up/Down height:"),
             slider({ st.splitVertical }, { st.splitVertical = $0 })],
            [NSTextField(labelWithString: "Quarter Screen – left column width:"),
             slider({ st.quarterHorizontal }, { st.quarterHorizontal = $0 })],
            [NSTextField(labelWithString: "Quarter Screen – top row height:"),
             slider({ st.quarterVertical }, { st.quarterVertical = $0 })],
        ])
        g.column(at: 0).xPlacement = .trailing
        g.rowSpacing = 4
        let v = NSStackView(views: [h, g])
        v.orientation = .vertical
        v.alignment = .leading
        return v
    }

    // MARK: Margins tab
    private func number(_ get: @escaping () -> CGFloat, _ set: @escaping (CGFloat) -> Void) -> NSView {
        let f = NSTextField()
        let fmt = NumberFormatter()
        fmt.minimum = 0; fmt.maximum = 2000; fmt.allowsFloats = false
        f.formatter = fmt
        f.widthAnchor.constraint(equalToConstant: 60).isActive = true
        let box = ClosureTarget { set(CGFloat(f.integerValue)) }
        f.target = box; f.action = #selector(ClosureTarget.fire)
        objc_setAssociatedObject(f, "t", box, .OBJC_ASSOCIATION_RETAIN)
        NotificationCenter.default.addObserver(forName: NSControl.textDidEndEditingNotification, object: f, queue: .main) { _ in box.fire() }
        refreshers.append { f.integerValue = Int(get()) }
        f.integerValue = Int(get())
        return NSStackView(views: [f, NSTextField(labelWithString: "px")])
    }

    private func marginsView() -> NSView {
        let st = Settings.shared
        let h1 = NSTextField(labelWithString: "Screen Edge Margins")
        h1.font = .boldSystemFont(ofSize: 12)
        let n1 = NSTextField(wrappingLabelWithString: "Space kept free at the edges of every screen. The menu bar and Dock are already taken into account.")
        n1.font = .systemFont(ofSize: 11); n1.textColor = .secondaryLabelColor; n1.preferredMaxLayoutWidth = 560
        let g = NSGridView(views: [
            [NSTextField(labelWithString: "Top:"), number({ st.marginTop }, { st.marginTop = $0 })],
            [NSTextField(labelWithString: "Left:"), number({ st.marginLeft }, { st.marginLeft = $0 })],
            [NSTextField(labelWithString: "Bottom:"), number({ st.marginBottom }, { st.marginBottom = $0 })],
            [NSTextField(labelWithString: "Right:"), number({ st.marginRight }, { st.marginRight = $0 })],
        ])
        g.column(at: 0).xPlacement = .trailing
        let h2 = NSTextField(labelWithString: "Partition (Between Window) Margins")
        h2.font = .boldSystemFont(ofSize: 12)
        let n2 = NSTextField(wrappingLabelWithString: "Space kept between windows placed with Split Screen and Quarter Screen actions.")
        n2.font = .systemFont(ofSize: 11); n2.textColor = .secondaryLabelColor; n2.preferredMaxLayoutWidth = 560
        let g2 = NSGridView(views: [[NSTextField(labelWithString: "Gap:"), number({ st.partitionGap }, { st.partitionGap = $0 })]])
        let v = NSStackView(views: [h1, n1, g, h2, n2, g2])
        v.orientation = .vertical
        v.alignment = .leading
        v.spacing = 8
        v.setCustomSpacing(24, after: g)
        return v
    }
}

final class ClosureTarget: NSObject {
    let f: () -> Void
    init(_ f: @escaping () -> Void) { self.f = f }
    @objc func fire() { f() }
}

enum LoginItem {
    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Sizer login item: \(error)")
        }
    }
}
