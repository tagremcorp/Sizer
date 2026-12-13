import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var status: NSStatusItem!
    private var prefs: PreferencesController?

    func applicationDidFinishLaunching(_ n: Notification) {
        let st = Settings.shared
        let firstRun = !UserDefaults.standard.bool(forKey: "Launched")
        if !st.hasImported && Settings.sizeUpHasSettings { st.importFromSizeUp() }
        if firstRun {
            UserDefaults.standard.set(true, forKey: "Launched")
            if SMAppService.mainApp.status != .enabled { LoginItem.set(true) }
        }

        HotKeyCenter.shared.handler = { WindowMover.shared.perform($0) }
        st.onChange = { [weak self] in HotKeyCenter.shared.reload(); self?.rebuildMenu() }

        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "rectangle.split.2x2", accessibilityDescription: "Sizer")
        status.menu = NSMenu()
        status.menu?.delegate = self

        offerToQuitSizeUp()
        HotKeyCenter.shared.reload()
        rebuildMenu()

        if !AX.trusted { AX.promptForTrust() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showPrefs(); return true
    }

    /// SizeUp holds the same system-wide shortcuts; while it runs, Sizer cannot register them.
    private func offerToQuitSizeUp() {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.irradiatedsoftware.SizeUp")
        guard !running.isEmpty else { return }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "SizeUp is running"
        a.informativeText = "SizeUp is using the same keyboard shortcuts, so Sizer can't receive them. Quit SizeUp now? (You may also want to remove SizeUp from Login Items.)"
        a.addButton(withTitle: "Quit SizeUp")
        a.addButton(withTitle: "Not Now")
        if a.runModal() == .alertFirstButtonReturn {
            running.forEach { $0.terminate() }
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline && running.contains(where: { !$0.isTerminated }) {
                RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            }
        }
    }

    func menuWillOpen(_ menu: NSMenu) { rebuildMenu() }

    private func rebuildMenu() {
        guard let m = status?.menu else { return }
        m.removeAllItems()
        if !AX.trusted {
            m.addItem(withTitle: "⚠︎ Allow Sizer in Accessibility…", action: #selector(openAccessibility), keyEquivalent: "").target = self
            m.addItem(.separator())
        }
        let failed = HotKeyCenter.shared.failed
        let groups: [[Action]] = [[.left, .right, .up, .down], [.upperLeft, .upperRight, .lowerLeft, .lowerRight],
                                  [.fullScreen, .center, .snapBack], [.prevMonitor, .nextMonitor],
                                  [.spacePrev, .spaceNext, .spaceAbove, .spaceBelow]]
        for g in groups {
            for a in g {
                let s = Settings.shared.shortcut(for: a)
                let title = failed.contains(a) ? "\(a.title)  (shortcut in use by another app)" : a.title
                let item = NSMenuItem(title: title, action: #selector(menuAction(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = a.rawValue
                if !s.isEmpty {
                    item.keyEquivalent = KeyNames.menuKey(s.keyCode)
                    item.keyEquivalentModifierMask = s.modifiers
                }
                item.image = NSImage(systemSymbolName: a.symbol, accessibilityDescription: nil)
                m.addItem(item)
            }
            m.addItem(.separator())
        }
        let en = m.addItem(withTitle: "Shortcuts Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
        en.target = self
        en.state = Settings.shared.enabled ? .on : .off
        m.addItem(withTitle: "Preferences…", action: #selector(showPrefs), keyEquivalent: ",").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "Quit Sizer", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func menuAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let a = Action(rawValue: raw) else { return }
        // Let the menu close and focus return to the window's app first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { WindowMover.shared.perform(a) }
    }

    @objc private func toggleEnabled() { Settings.shared.enabled.toggle() }

    @objc func showPrefs() {
        if prefs == nil { prefs = PreferencesController() }
        prefs?.reloadAll()
        NSApp.activate(ignoringOtherApps: true)
        prefs?.showWindow(nil)
        prefs?.window?.makeKeyAndOrderFront(nil)
    }

    @objc private func openAccessibility() {
        AX.promptForTrust()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    /// sizer://do/<Action name>, e.g. sizer://do/Upper%20Left — for scripts and testing.
    /// sizer://prefs opens Preferences.
    @objc private func handleURL(_ e: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = e.paramDescriptor(forKeyword: keyDirectObject)?.stringValue, let url = URL(string: s) else { return }
        switch url.host {
        case "do":
            let name = String(url.path.dropFirst()).removingPercentEncoding ?? ""
            if let a = Action(rawValue: name) ?? Action.allCases.first(where: {
                $0.rawValue.replacingOccurrences(of: " ", with: "").lowercased() == name.lowercased()
            }) {
                WindowMover.shared.perform(a)
            }
        case "prefs": showPrefs()
        default: break
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
