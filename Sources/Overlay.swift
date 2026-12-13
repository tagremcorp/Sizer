import AppKit

/// The brief translucent badge shown in the middle of the screen after an action.
final class Overlay {
    static let shared = Overlay()
    private var panel: NSPanel?
    private var image: NSImageView!
    private var label: NSTextField!
    private var hideWork: DispatchWorkItem?

    private func build() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 180, height: 180),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.hasShadow = false
        p.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        p.appearance = NSAppearance(named: .vibrantDark)

        let fx = NSVisualEffectView(frame: p.contentView!.bounds)
        fx.autoresizingMask = [.width, .height]
        fx.material = .hudWindow
        fx.state = .active
        fx.blendingMode = .behindWindow
        fx.wantsLayer = true
        fx.layer?.cornerRadius = 22
        fx.layer?.masksToBounds = true
        p.contentView = fx

        image = NSImageView()
        image.translatesAutoresizingMaskIntoConstraints = false
        image.contentTintColor = .white
        image.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 76, weight: .regular)
        label = NSTextField(wrappingLabelWithString: "")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.alignment = .center
        label.textColor = .white
        label.font = .systemFont(ofSize: 13, weight: .medium)
        fx.addSubview(image)
        fx.addSubview(label)
        NSLayoutConstraint.activate([
            image.centerXAnchor.constraint(equalTo: fx.centerXAnchor),
            image.centerYAnchor.constraint(equalTo: fx.centerYAnchor, constant: -8),
            label.leadingAnchor.constraint(equalTo: fx.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: fx.trailingAnchor, constant: -12),
            label.bottomAnchor.constraint(equalTo: fx.bottomAnchor, constant: -14),
        ])
        return p
    }

    /// `force` shows it even with the overlay turned off (for messages the user must see);
    /// `hold` keeps it up until the next show.
    func show(symbol: String, text: String?, on screen: NSScreen?, force: Bool = false, hold: Bool = false) {
        guard force || text != nil || Settings.shared.showOverlay else { return }
        let p = panel ?? build()
        panel = p
        image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        label.stringValue = text ?? ""
        let size = NSSize(width: text == nil ? 180 : 260, height: text == nil ? 180 : 200)
        let s = (screen ?? NSScreen.main ?? NSScreen.screens.first!).frame
        p.setFrame(NSRect(x: s.midX - size.width / 2, y: s.midY - size.height / 2,
                          width: size.width, height: size.height), display: true)
        hideWork?.cancel()
        p.alphaValue = 1
        p.orderFrontRegardless()
        guard !hold else { return }
        let work = DispatchWorkItem { [weak p] in
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                p?.animator().alphaValue = 0
            }, completionHandler: { p?.orderOut(nil) })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (text == nil ? 0.45 : 2.5), execute: work)
    }
}
