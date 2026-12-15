import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let manager: DisplayManager
    private let brightness: BrightnessManager
    private let modes = DisplayModeManager()
    private var identifying: [NSPanel] = []
    private var restoring = false
    private var wakePending = false
    private var screensSleeping = false
    private var preparingMode = false
    private var reopenPending = false
    private var busy: Bool { manager.changing || restoring || modes.busy || preparingMode }
    private let access = MenuAccess()
    private var hasDisconnectedScreen = false
    private var message: String?
    private weak var openMenu: NSMenu?
    private var appNapBlocker: NSObjectProtocol?

    init(manager: DisplayManager = DisplayManager(), brightness: BrightnessManager = BrightnessManager()) {
        self.manager = manager
        self.brightness = brightness
        super.init()
        brightness.onChange = { [weak self] key, result in
            guard let self, let menu = self.openMenu else { return }
            for item in menu.items {
                guard let row = item.view as? DisplayRowView, row.display.identity?.key == key else { continue }
                row.render(result, saved: self.brightness.store.value(for: key))
                if let settings = row.brightnessMenu {
                    self.populateBrightness(settings, row.display, key)
                }
            }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        access.install(delegate: self)

        // Fiş çekme/takma gibi her ekran değişikliğinde ekransız kalıp kalmadığımızı kontrol et.
        CGDisplayRegisterReconfigurationCallback({ id, flags, userInfo in
            guard !flags.contains(.beginConfigurationFlag), let userInfo else { return }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(userInfo).takeUnretainedValue()
            DispatchQueue.main.async {
                if !delegate.modes.busy && (flags.contains(.removeFlag) || flags.contains(.disabledFlag)) {
                    delegate.brightness.disconnected(id)
                }
                delegate.scheduleSafetyCheck()
            }
        }, Unmanaged.passUnretained(self).toOpaque())
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(woke),
            name: NSWorkspace.didWakeNotification, object: nil)
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(screensSlept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(screensWoke), name: NSWorkspace.screensDidWakeNotification, object: nil)
        // Değişiklik bildirimi kaçarsa kullanıcı ekransız kalmasın diye ayrıca düzenli kontrol.
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.manager.restoreIfNoActiveDisplay()
            if let self, self.hasDisconnectedScreen, !self.busy {
                self.access.update(disconnected: true, tracking: self.openMenu != nil)
            }
        }
        // Penceresiz arka plan uygulaması App Nap'e girip bu kontrolü geciktirmesin.
        appNapBlocker = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep],
            reason: "Turns a display back on if none is left")
        manager.restoreIfNoActiveDisplay()
        manager.turnOnBuiltinDisplayIfLidOpen()

        scheduleSafetyCheck()
    }

    // Disconnecting a large monitor can leave too little room for menu extras
    // on the remaining screen. Finder's Reopen event must work without the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !reopenPending, NSApp.modalWindow == nil else { return false }
        reopenPending = true
        DispatchQueue.main.async { [weak self] in self?.showRecovery() }
        return false
    }

    private func showRecovery() {
        guard !busy else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.showRecovery() }
            return
        }
        defer { reopenPending = false }
        let off = manager.snapshot()?.external.filter { !$0.active && $0.controllable } ?? []
        NSApp.activate(ignoringOtherApps: true)
        guard !off.isEmpty else {
            access.menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
            return
        }
        let alert = NSAlert()
        alert.messageText = L("Restore disconnected displays?")
        alert.informativeText = off.map(\.name).joined(separator: "\n")
        alert.addButton(withTitle: L("Cancel"))
        alert.addButton(withTitle: L("Restore all external displays"))
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        restoreAll(off)
    }

    @objc private func showAbout() {
        let credits = NSMutableAttributedString(
            string: NSLocalizedString("Turn displays on and off from the menu bar.", comment: "About panel description") + "\n",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor])
        credits.append(NSAttributedString(
            string: L("Based on Unplug by Sezer Iltekin"),
            attributes: [.font: NSFont.systemFont(ofSize: 11), .link: ScreenNest.upstream]))
        credits.append(NSAttributedString(string: "\n" + L("Redistributable under GPLv3. No warranty.") + "\n",
                                          attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor]))
        for (file, label) in [("LICENSE", "GPL-3.0-only"), ("NOTICE", "  ·  " + L("Notices"))] {
            if let url = Bundle.main.url(forResource: file, withExtension: nil) {
                credits.append(NSAttributedString(string: label, attributes: [
                    .font: NSFont.systemFont(ofSize: 11), .link: url
                ]))
            }
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        credits.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: credits.length))

        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: ScreenNest.name, .credits: credits])
    }

    private func offerImport() {
        let alert = NSAlert()
        alert.messageText = L("Import saved brightness from Unplug?")
        alert.informativeText = L("Only missing brightness levels are copied. Existing settings stay unchanged. Levels apply on the next launch, wake or reconnection.")
        alert.addButton(withTitle: L("Cancel"))
        alert.addButton(withTitle: L("Import"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        let values = UserDefaults.standard.persistentDomain(forName: ScreenNest.legacyDomain) ?? [:]
        let count = brightness.store.importBrightness(from: values)
        let result = NSAlert()
        result.messageText = count == 0 ? L("No new brightness levels found") : String(format: L("Imported brightness levels: %d"), count)
        result.runModal()
    }

    private var safetyCheck: DispatchWorkItem?
    private var retries = 0

    @objc private func screensSlept() { screensSleeping = true }

    @objc private func screensWoke() {
        // A link renegotiation alone is not a wake of all displays.
        if screensSleeping { woke() }
    }

    @objc private func woke() {
        screensSleeping = false
        wakePending = true
        scheduleSafetyCheck()
    }

    /// Değişiklikler art arda geldiği için sistem durulunca tek sefer kontrol eder.
    @objc func scheduleSafetyCheck() {
        safetyCheck?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.manager.restoreIfNoActiveDisplay()
            guard !self.busy else { return }
            self.refreshScreens()
        }
        safetyCheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    private func refreshScreens() {
        if let snapshot = manager.snapshot() {
            hasDisconnectedScreen = snapshot.external.contains { !$0.active && $0.controllable }
            access.update(disconnected: hasDisconnectedScreen, tracking: openMenu != nil)
            brightness.reconcile(snapshot.activeScreens, wake: wakePending)
            wakePending = false
            retries = 0
        } else if retries < 3 {
            retries += 1
            scheduleSafetyCheck()
        }
        if let menu = openMenu { menuNeedsUpdate(menu) }
    }

    func menuWillOpen(_ menu: NSMenu) { openMenu = menu }

    func menuDidClose(_ menu: NSMenu) {
        openMenu = nil
        message = nil
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.busy, self.openMenu == nil else { return }
            self.access.update(disconnected: self.hasDisconnectedScreen, tracking: false)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.autoenablesItems = false
        menu.removeAllItems()
        if busy { menu.section(L("Checking display…")) }
        else if let message { menu.section(message) }
        if let snapshot = manager.snapshot() {
            if !busy { brightness.reconcile(snapshot.activeScreens) }
            populate(menu, snapshot)
        } else { menu.section(L("Display list unavailable")) }

        menu.addItem(.separator())
        let settings = menu.group(L("Settings"))
        settings.addItem(ActionItem(L("Import brightness from Unplug…"), enabled: !busy) { [weak self] in
            self?.offerImport()
        })
        settings.addItem(ActionItem(L("Open Displays Settings…")) {
            if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        })
        let service = SMAppService.mainApp
        settings.addItem(ActionItem(L("Launch at login"), checked: service.status == .enabled) {
            do {
                if service.status == .enabled { try service.unregister() }
                else { try service.register() }
            } catch { NSAlert(error: error).runModal() }
        })
        menu.addItem(ActionItem(L("About")) { [weak self] in self?.showAbout() })
        menu.addItem(NSMenuItem(title: L("Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    func populate(_ menu: NSMenu, _ snapshot: DisplaySnapshot) {
        let screens = snapshot.external
        if let panel = snapshot.builtin, snapshot.usable.contains(panel.id) {
            addRow(panel, menu: menu, snapshot: snapshot, number: nil)
            menu.addItem(.separator())
        }
        if screens.isEmpty { menu.section(L("No external displays")) }
        for (offset, display) in screens.enumerated() {
            if offset > 0 { menu.addItem(.separator()) }
            addRow(display, menu: menu, snapshot: snapshot, number: screens.count > 1 ? offset + 1 : nil)
        }
        if screens.count > 1 {
            menu.addItem(.separator())
            menu.addItem(ActionItem(L("Identify displays"), enabled: !busy && screens.contains(where: \.active)) {
                [weak self] in self?.identify(screens)
            })
            let off = screens.filter { !$0.active }
            menu.addItem(ActionItem(L("Restore all external displays"), enabled: !busy && !off.isEmpty) {
                [weak self] in self?.restoreAll(off)
            })
        }
    }

    private func addRow(_ display: Display, menu: NSMenu, snapshot: DisplaySnapshot, number: Int?) {
        let choices = DisplayModeManager.choices(display)
        let key = display.identity?.key
        let saved = key.flatMap { brightness.store.value(for: $0) }
        let summary: String
        if !display.active {
            summary = L("Disconnected") + (saved.map { " · " + String(format: L("Remembered %d%%"), Int(($0 * 100).rounded())) } ?? "")
        } else {
            summary = display.builtin ? L("Built-in display") : choices?.current.title ?? L("External display")
        }
        let row = DisplayRowView(display: display, number: number, summary: summary)
        row.locked = busy || !snapshot.usable.contains(display.id)
        row.toggle.isEnabled = !busy && display.controllable && (!display.active || snapshot.canDisable(display))
        if !display.controllable { row.toolTip = L("Cannot identify this display safely") }
        else if !busy && !row.toggle.isEnabled && !display.builtin {
            row.toolTip = L("The last active display can't be turned off")
        }
        row.onChange = { [weak self] row in self?.switchChanged(row) }
        let item = NSMenuItem()
        item.view = row
        menu.addItem(item)
        guard display.active else { return }
        if let key, snapshot.usable.contains(display.id) {
            row.onDragBegan = { [weak self] in self?.brightness.beginDrag(display) }
            row.onBrightness = { [weak self] fraction in
                guard let self, !self.busy else { return }
                self.brightness.request(display, .set(fraction))
            }
            row.render(brightness.readings[key], saved: saved)
            let settings = menu.group(L("Brightness settings"), enabled: !busy)
            row.brightnessMenu = settings
            populateBrightness(settings, display, key)
            if !busy { brightness.request(display, .read) }
        } else { row.render(.unavailable, saved: nil) }
        if let choices {
            let sizes = menu.group(L("Resolution"), enabled: !row.locked)
            let rates = menu.group(L("Refresh rate"), enabled: !row.locked && choices.rates.count > 1)
            for mode in choices.resolutions {
                let title = mode.size.title + (mode.hz != choices.current.hz ? " · " + mode.rate : "")
                sizes.addItem(modeItem(title, display, choices.current, mode))
            }
            for mode in choices.rates {
                rates.addItem(modeItem(mode.rate, display, choices.current, mode))
            }
        }
    }

    private func populateBrightness(_ menu: NSMenu, _ display: Display, _ key: String) {
        menu.removeAllItems()
        let saved = brightness.store.value(for: key)
        let reading = brightness.readings[key]
        menu.addItem(ActionItem(L("Remember current brightness"), enabled: reading?.value != nil) { [weak self] in
            self?.brightness.request(display, .remember)
        })
        if let saved {
            let title = String(format: L("Restore %d%%"), Int((saved * 100).rounded()))
            menu.addItem(ActionItem(title) { [weak self] in self?.brightness.request(display, .restore(saved)) })
            menu.addItem(ActionItem(L("Forget saved brightness")) { [weak self] in self?.brightness.forget(key) })
        }
        if reading?.canSave == true || brightness.store.savesHardware(key) {
            menu.addItem(.separator())
            let enabled = brightness.store.savesHardware(key)
            menu.addItem(ActionItem(L("Save to monitor hardware"), checked: enabled) { [weak self] in
                guard let self else { return }
                if !enabled {
                    let alert = NSAlert()
                    alert.messageText = L("Save monitor settings?")
                    alert.informativeText = L("The monitor may also save other settings. Only manual brightness changes will request a hardware save.")
                    alert.addButton(withTitle: L("Cancel"))
                    alert.addButton(withTitle: L("Enable"))
                    NSApp.activate(ignoringOtherApps: true)
                    guard alert.runModal() == .alertSecondButtonReturn else { return }
                }
                self.brightness.store.setHardwareSave(!enabled, for: key)
            })
        }
    }

    private func modeItem(_ title: String, _ display: Display, _ old: DisplayMode, _ new: DisplayMode) -> ActionItem {
        ActionItem(title, checked: old == new) { [weak self] in
            guard let self, !self.busy, old != new else { return }
            self.preparingMode = true
            self.brightness.prepareModeChange(display) { [weak self] plan in
                guard let self else { return }
                self.preparingMode = false
                let result = self.modes.change(display, from: old, to: new) {
                    if let plan { self.brightness.restore(plan) }
                }
                self.refreshScreens()
                if let plan, result == .kept || result == .reverted {
                    self.brightness.restore(plan)
                }
                if result == .failed || result == .rollbackFailed {
                    let alert = NSAlert()
                    alert.messageText = L(result == .failed ? "Display change not confirmed" : "Could not restore the previous display mode")
                    alert.runModal()
                }
            }
        }
    }

    private func switchChanged(_ row: DisplayRowView) {
        guard !busy, !row.display.builtin else { return }
        let enable = row.toggle.state == .on
        access.menu.cancelTracking()
        brightness.disconnected(row.display.id)
        manager.change(row.display, enable: enable) { [weak self] success in
            guard let self else { return }
            if !success {
                self.message = L("Display change not confirmed")
                NSSound.beep()
            }
            self.refreshScreens()
        }
    }

    private func restoreAll(_ displays: [Display]) {
        guard !busy else { return }
        restoring = true
        var failures: [String] = []
        func step(_ index: Int) {
            guard index < displays.count else {
                restoring = false
                if !failures.isEmpty {
                    message = L("Display change not confirmed") + " · " + failures.joined(separator: ", ")
                    NSSound.beep()
                }
                refreshScreens()
                return
            }
            let target = displays[index]
            manager.change(target, enable: true) { success in
                if !success { failures.append(target.name) }
                step(index + 1)
            }
        }
        step(0)
    }

    private func identify(_ displays: [Display]) {
        identifying.forEach { $0.orderOut(nil) }
        identifying = []
        for (index, display) in displays.enumerated() where display.active {
            guard let screen = NSScreen.screens.first(where: {
                $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 == display.id
            }) else { continue }
            let rect = NSRect(x: screen.frame.midX - 85, y: screen.frame.midY - 65, width: 170, height: 130)
            let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.ignoresMouseEvents = true
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let label = NSTextField(labelWithString: "\(index + 1)")
            label.alignment = .center
            label.font = .systemFont(ofSize: 92, weight: .semibold)
            label.textColor = .white
            label.wantsLayer = true
            label.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
            label.layer?.cornerRadius = 24
            panel.contentView = label
            panel.orderFrontRegardless()
            identifying.append(panel)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [panels = identifying] in
            panels.forEach { $0.orderOut(nil) }
        }
    }
}
