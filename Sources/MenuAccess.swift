import AppKit

/// Geometry uses AppKit screen coordinates. A status item can report
/// isVisible even when it has no on-screen position.
enum MenuPlacement {
    static func fits(_ item: CGRect, screen: CGRect, rightOfCamera: CGRect?, barHeight: CGFloat) -> Bool {
        guard !item.isEmpty, screen.contains(CGPoint(x: item.midX, y: item.midY)),
              item.midY >= screen.maxY - barHeight - 2 else { return false }
        if let rightOfCamera, !rightOfCamera.isEmpty {
            return item.minX >= rightOfCamera.minX && item.maxX <= rightOfCamera.maxX
        }
        return item.minX >= screen.minX && item.maxX <= screen.maxX
    }
}

/// Expose one NSMenu, even if the remaining display cannot host a menu extra.
/// No changes to application placement preferences or other status items.
final class MenuAccess: NSObject {
    let menu = NSMenu()
    private var item: NSStatusItem!
    private var panel: NSPanel?
    private var missing = false
    private var dismissed = false
    private var retry: DispatchWorkItem?

    func install(delegate: NSMenuDelegate) {
        menu.delegate = delegate
        makeItem()
    }

    private func makeItem() {
        let bar = NSStatusBar.system
        if let item {
            item.menu = nil
            bar.removeStatusItem(item)
        }
        item = bar.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "display", accessibilityDescription: ScreenNest.name)
        item.button?.toolTip = ScreenNest.name
        item.menu = menu
    }

    private var reachable: Bool {
        guard item.isVisible, let window = item.button?.window, window.isVisible,
              NSApp.accessibilityExtrasMenuBar() != nil else { return false }
        return NSScreen.screens.contains {
            MenuPlacement.fits(window.frame, screen: $0.frame, rightOfCamera: $0.auxiliaryTopRightArea,
                               barHeight: max($0.safeAreaInsets.top, NSStatusBar.system.thickness))
        }
    }

    func update(disconnected: Bool, tracking: Bool) {
        guard item != nil else { return }
        if !disconnected || reachable {
            retry?.cancel()
            retry = nil
            missing = false
            if !disconnected { dismissed = false }
            if !tracking { panel?.orderOut(nil) }
            return
        }
        guard !tracking, !dismissed else { return }
        if !missing {
            missing = true
            // Retry registration at most once per loss of the status slot.
            // Never force visibility if the user intentionally hid the icon.
            if item.isVisible { makeItem() }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.retry = nil
                if self.missing && !self.reachable && !self.dismissed { self.showButton() }
            }
            retry = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
        } else if retry == nil { showButton() }
    }

    private func showButton() {
        guard let screen = NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        if let panel, panel.isVisible, area.contains(panel.frame) { return }
        let rect = NSRect(x: area.maxX - 166, y: area.maxY - 50, width: 150, height: 36)
        if let panel {
            panel.setFrame(rect, display: true)
            panel.orderFrontRegardless()
            return
        }
        let window = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.title = ScreenNest.name
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.isMovableByWindowBackground = true
        let surface = NSVisualEffectView(frame: NSRect(origin: .zero, size: rect.size))
        surface.material = .popover
        surface.state = .active
        surface.wantsLayer = true
        surface.layer?.cornerRadius = 14
        surface.layer?.masksToBounds = true
        window.contentView = surface

        let button = NSButton(title: " ScreenNest ▾", target: self, action: #selector(showMenu(_:)))
        button.image = NSImage(systemSymbolName: "display", accessibilityDescription: nil)
        button.imagePosition = .imageLeading
        button.isBordered = false
        button.font = .systemFont(ofSize: 12, weight: .medium)
        button.frame = NSRect(x: 6, y: 2, width: 113, height: 32)
        button.setAccessibilityLabel(ScreenNest.name)
        button.toolTip = ScreenNest.name
        surface.addSubview(button)

        let close = NSButton(image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: L("Dismiss"))!,
                             target: self, action: #selector(dismiss))
        close.contentTintColor = .secondaryLabelColor
        close.frame = NSRect(x: 119, y: 6, width: 24, height: 24)
        close.isBordered = false
        close.toolTip = L("Dismiss")
        surface.addSubview(close)
        panel = window
        window.orderFrontRegardless()
        log.notice("Menu bar slot unavailable. Showing the same display menu on the remaining screen.")
    }

    @objc private func showMenu(_ button: NSButton) {
        button.setAccessibilityChildren([menu])
        defer { button.setAccessibilityChildren(nil) }
        menu.popUp(positioning: nil, at: NSPoint(x: button.bounds.maxX - menu.size.width, y: -5), in: button)
    }

    @objc private func dismiss() {
        dismissed = true
        panel?.orderOut(nil)
    }
}
