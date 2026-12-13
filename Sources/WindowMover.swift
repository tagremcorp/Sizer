import AppKit
import ApplicationServices

// All window geometry here is in global "top-left" coordinates (origin at the top-left of the
// primary display, y grows downward) — the space the Accessibility API uses.

enum AX {
    static var trusted: Bool { AXIsProcessTrusted() }

    static func promptForTrust() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    static func focusedWindow() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(axApp, 1.0)
        for attr in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var v: CFTypeRef?
            if AXUIElementCopyAttributeValue(axApp, attr as CFString, &v) == .success, let v,
               CFGetTypeID(v) == AXUIElementGetTypeID() {
                return (v as! AXUIElement)
            }
        }
        return nil
    }

    static func frame(_ w: AXUIElement) -> CGRect? {
        var pv: CFTypeRef?, sv: CFTypeRef?
        guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &pv) == .success,
              AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &sv) == .success,
              let pv, let sv else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        AXValueGetValue(pv as! AXValue, .cgPoint, &p)
        AXValueGetValue(sv as! AXValue, .cgSize, &s)
        return CGRect(origin: p, size: s)
    }

    static func bool(_ el: AXUIElement, _ attr: String) -> Bool {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success else { return false }
        return (v as? Bool) ?? false
    }

    static func isSettable(_ el: AXUIElement, _ attr: String) -> Bool {
        var b: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(el, attr as CFString, &b) == .success && b.boolValue
    }

    static func role(_ el: AXUIElement) -> String? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &v) == .success else { return nil }
        return v as? String
    }

    static func pid(_ el: AXUIElement) -> pid_t {
        var p: pid_t = 0
        AXUIElementGetPid(el, &p)
        return p
    }

    private static func setPosition(_ w: AXUIElement, _ p: CGPoint) {
        var p = p
        if let v = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, v) }
    }

    private static func setSize(_ w: AXUIElement, _ s: CGSize) {
        var s = s
        if let v = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, v) }
    }

    /// Size, then position, then size again: lets a window that grows across a display
    /// boundary settle correctly. AXEnhancedUserInterface (set by VoiceOver-aware apps)
    /// animates every change, so it is switched off for the move.
    static func setFrame(_ w: AXUIElement, _ r: CGRect, resize: Bool = true) {
        let app = AXUIElementCreateApplication(pid(w))
        let enhanced = bool(app, "AXEnhancedUserInterface")
        if enhanced { AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanFalse) }
        if resize { setSize(w, r.size) }
        setPosition(w, r.origin)
        if resize { setSize(w, r.size) }
        if enhanced { AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) }
    }
}

enum Screens {
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    /// Cocoa (bottom-left) rect → top-left rect, and back (the conversion is its own inverse).
    static func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    static func frame(_ s: NSScreen) -> CGRect { flip(s.frame) }

    /// Visible frame (menu bar and Dock removed) minus the user's margins.
    static func usable(_ s: NSScreen) -> CGRect {
        let v = flip(s.visibleFrame)
        let st = Settings.shared
        return CGRect(x: v.minX + st.marginLeft, y: v.minY + st.marginTop,
                      width: max(100, v.width - st.marginLeft - st.marginRight),
                      height: max(100, v.height - st.marginTop - st.marginBottom))
    }

    static func screen(for r: CGRect) -> NSScreen? {
        var best: NSScreen?, bestArea: CGFloat = 0
        for s in NSScreen.screens {
            let i = frame(s).intersection(r)
            let a = i.isNull ? 0 : i.width * i.height
            if a > bestArea { bestArea = a; best = s }
        }
        if let best { return best }
        let c = CGPoint(x: r.midX, y: r.midY)
        return NSScreen.screens.min { dist(frame($0), c) < dist(frame($1), c) } ?? NSScreen.main
    }

    private static func dist(_ r: CGRect, _ p: CGPoint) -> CGFloat {
        hypot(r.midX - p.x, r.midY - p.y)
    }

    /// Displays left to right (then top to bottom) — the order Next/Prev Monitor walks.
    static var ordered: [NSScreen] {
        NSScreen.screens.sorted {
            let a = frame($0), b = frame($1)
            return a.minX != b.minX ? a.minX < b.minX : a.minY < b.minY
        }
    }
}

enum Geometry {
    /// The rect a fractional region covers inside `area`, with half the partition gap
    /// taken off each edge that borders another region.
    static func rect(for r: Region, in area: CGRect, gap: CGFloat) -> CGRect {
        var out = CGRect(x: area.minX + r.x * area.width, y: area.minY + r.y * area.height,
                         width: r.w * area.width, height: r.h * area.height)
        let g = gap / 2
        if r.x > 0.001 { out.origin.x += g; out.size.width -= g }
        if r.x + r.w < 0.999 { out.size.width -= g }
        if r.y > 0.001 { out.origin.y += g; out.size.height -= g }
        if r.y + r.h < 0.999 { out.size.height -= g }
        return out.integral
    }

    /// Keep `r` inside `area` (moving, never resizing); a window larger than the area
    /// keeps its top-left corner visible.
    static func clamp(_ r: CGRect, to area: CGRect) -> CGRect {
        var o = r.origin
        if r.maxX > area.maxX { o.x = area.maxX - r.width }
        if r.maxY > area.maxY { o.y = area.maxY - r.height }
        o.x = max(o.x, area.minX)
        o.y = max(o.y, area.minY)
        return CGRect(origin: o, size: r.size)
    }

    static func centered(_ size: CGSize, in area: CGRect) -> CGRect {
        CGRect(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(),
               width: size.width, height: size.height)
    }

    /// Where a window lands on another display: same relative place, optionally resized
    /// in proportion to the display sizes.
    static func translate(_ r: CGRect, from a: CGRect, to b: CGRect, proportional: Bool) -> CGRect {
        let sx = b.width / a.width, sy = b.height / a.height
        if proportional {
            return CGRect(x: b.minX + (r.minX - a.minX) * sx, y: b.minY + (r.minY - a.minY) * sy,
                          width: r.width * sx, height: r.height * sy).integral
        }
        let x = b.minX + (r.minX - a.minX) * sx, y = b.minY + (r.minY - a.minY) * sy
        return CGRect(x: x.rounded(), y: y.rounded(), width: min(r.width, b.width), height: min(r.height, b.height))
    }

    /// "Move on first trigger": the window at its current size, pushed against the
    /// region's outer edge. Along an axis the region spans fully (Down spans the whole
    /// width) the window keeps its place; along one it touches no edge of, it is centered.
    static func movedOnly(_ f: CGRect, region r: Region, area: CGRect, target: CGRect) -> CGRect {
        let size = f.size
        var x = f.minX, y = f.minY
        let left = r.x < 0.001, right = r.x + r.w > 0.999, top = r.y < 0.001, bottom = r.y + r.h > 0.999
        if left && !right { x = area.minX } else if right && !left { x = area.maxX - size.width }
        else if !left && !right { x = target.midX - size.width / 2 }
        if top && !bottom { y = area.minY } else if bottom && !top { y = area.maxY - size.height }
        else if !top && !bottom { y = target.midY - size.height / 2 }
        return clamp(CGRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height), to: area)
    }

    static func close(_ a: CGRect, _ b: CGRect, tol: CGFloat = 2) -> Bool {
        abs(a.minX - b.minX) <= tol && abs(a.minY - b.minY) <= tol &&
            abs(a.width - b.width) <= tol && abs(a.height - b.height) <= tol
    }
}

/// Identity for an AX window element (AXUIElement supports CFEqual / CFHash).
struct WindowKey: Hashable {
    let el: AXUIElement
    static func == (a: WindowKey, b: WindowKey) -> Bool { CFEqual(a.el, b.el) }
    func hash(into h: inout Hasher) { h.combine(CFHash(el)) }
}

final class WindowMover {
    static let shared = WindowMover()

    /// SnapBack memory: the frame a window had before a run of actions, and the frame
    /// the last action left it in (if the user moves it by hand, a new run starts).
    private var snap: [WindowKey: (original: CGRect, lastSet: CGRect)] = [:]

    func perform(_ a: Action) {
        guard AX.trusted else {
            AX.promptForTrust()
            Overlay.shared.show(symbol: "lock", text: "Allow Sizer in Accessibility", on: NSScreen.main)
            return
        }
        guard let win = AX.focusedWindow(), let f = AX.frame(win) else { return fail() }
        if AX.bool(win, "AXFullScreen") { return fail() }   // native full screen: leave it alone
        let st = Settings.shared

        switch a {
        case .left, .right, .up, .down, .upperLeft, .upperRight, .lowerLeft, .lowerRight, .fullScreen:
            guard let screen = Screens.screen(for: f), let region = st.region(for: a) else { return fail() }
            let area = Screens.usable(screen)
            let target = Geometry.rect(for: region, in: area, gap: st.partitionGap)
            if st.moveThenResize && a != .fullScreen {
                let moved = Geometry.movedOnly(f, region: region, area: area, target: target)
                if !Geometry.close(f, moved) && !Geometry.close(f, target) {
                    apply(win, from: f, to: moved, resize: false, fit: area)
                    return show(a, screen)
                }
            }
            apply(win, from: f, to: target, resize: true, fit: target)
            show(a, screen)

        case .center:
            guard let screen = Screens.screen(for: f) else { return fail() }
            let area = Screens.usable(screen)
            var r = Geometry.centered(f.size, in: area)
            if st.keepInBounds { r = Geometry.clamp(r, to: area) }
            apply(win, from: f, to: r, resize: false, fit: area)
            show(a, screen)

        case .nextMonitor, .prevMonitor:
            let list = Screens.ordered
            guard list.count > 1, let cur = Screens.screen(for: f), let i = list.firstIndex(of: cur) else {
                return fail()
            }
            let next = list[(i + (a == .nextMonitor ? 1 : list.count - 1)) % list.count]
            let from = Screens.usable(cur), to = Screens.usable(next)
            var r = Geometry.translate(f, from: from, to: to, proportional: st.proportionalMonitor)
            if st.keepInBounds { r = Geometry.clamp(r, to: to) }
            apply(win, from: f, to: r, resize: true, fit: to)
            show(a, next)

        case .snapBack:
            let key = WindowKey(el: win)
            guard let e = snap[key] else { return fail() }
            AX.setFrame(win, e.original)
            let now = AX.frame(win) ?? e.original
            snap[key] = (original: f, lastSet: now)
            show(a, Screens.screen(for: now))

        case .spacePrev, .spaceNext:
            Spaces.shared.move(win, frame: f, right: a == .spaceNext, action: a)

        case .spaceAbove, .spaceBelow:
            // macOS Spaces have been a single row since 10.7; there is no space above or below.
            fail()
        }
    }

    /// Set the frame, remember it for SnapBack, and center a window that would not
    /// take the full size (non-resizable windows, dialogs, max sizes) within `fit`.
    private func apply(_ win: AXUIElement, from f: CGRect, to r: CGRect, resize: Bool, fit: CGRect) {
        let key = WindowKey(el: win)
        let original: CGRect
        if let e = snap[key], Geometry.close(e.lastSet, f) { original = e.original } else { original = f }

        let canResize = AX.isSettable(win, kAXSizeAttribute)
        AX.setFrame(win, r, resize: resize && canResize)
        var now = AX.frame(win) ?? r

        if resize && Settings.shared.centerNonResizable &&
            (abs(now.width - r.width) > 2 || abs(now.height - r.height) > 2) {
            var c = now
            if abs(now.width - r.width) > 2 { c.origin.x = (fit.midX - now.width / 2).rounded() }
            if abs(now.height - r.height) > 2 { c.origin.y = (fit.midY - now.height / 2).rounded() }
            if Settings.shared.keepInBounds, let s = Screens.screen(for: fit) { c = Geometry.clamp(c, to: Screens.usable(s)) }
            if !Geometry.close(c, now) {
                AX.setFrame(win, c, resize: false)
                now = AX.frame(win) ?? c
            }
        }
        snap[key] = (original: original, lastSet: now)
        if snap.count > 300 { snap.removeAll() }   // stale elements from closed windows
    }

    func remember(_ win: AXUIElement, original: CGRect, now: CGRect) {
        let key = WindowKey(el: win)
        if let e = snap[key], Geometry.close(e.lastSet, original) {
            snap[key] = (original: e.original, lastSet: now)
        } else {
            snap[key] = (original: original, lastSet: now)
        }
    }

    private func show(_ a: Action, _ s: NSScreen?) {
        Overlay.shared.show(symbol: a.symbol, text: nil, on: s)
    }

    private func fail() {
        Overlay.shared.show(symbol: "nosign", text: nil, on: NSScreen.main)
    }
}
