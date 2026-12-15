import AppKit

func testBrandAndImport() {
    check("independent product", ScreenNest.name == "屏栖 · ScreenNest" &&
          ScreenNest.identifier == "com.seaworld008.ScreenNest" && ScreenNest.identifier != ScreenNest.legacyDomain)
    let memory = MemoryPreferences()
    let store = BrightnessStore(defaults: memory)
    let left = "25001-9985-serial-ABC", right = "25001-9985-port-IOService:/arm/dispext1@0"
    let legacy: [String: Any] = [
        "brightness.v1.builtin": 0.4, "brightness.v1." + left: 0.68, "brightness.v1." + right: 0.7,
        "brightness.v1.42-2-uuid-demo": 0.33, "brightness.v1.12-5-id-11": 0.29,
        "saveMonitor.v1." + left: true, "builtinDisplayID": 42, "recentDisplayIDs": [42],
        "displayNames": ["42": "Old"], "brightness.v1.1-1-serial-a": true,
        "brightness.v1.1-1-serial-b": 0, "brightness.v1.1-1-serial-c": 1.1,
        "brightness.v1.1-1-serial-d": Double.nan, "brightness.v1.1-1-serial-e": "0.7",
        "brightness.v1.1-1-location-f": 0.6, "brightness.v1.": 0.5, "brightness.v2.builtin": 0.9
    ]
    check("independent settings start empty", store.value(for: left) == nil && !store.savesHardware(left))
    store.remember(0.5, for: right)
    check("only missing validated brightness values are imported", store.importBrightness(from: legacy) == 4)
    check("built-in and external values imported", store.value(for: "builtin") == 0.4 && store.value(for: left) == 0.68)
    check("no override", store.value(for: right) == 0.5)
    check("hardware consent is never imported", !store.savesHardware(left))
    check("no old routing data", ["displayNames", "recentDisplayIDs", "builtinDisplayID"].allSatisfy {
        memory.object(forKey: $0) == nil
    })
    check("import is idempotent", store.importBrightness(from: legacy) == 0)
    check("absent old domain is a no-op", store.importBrightness(from: [:]) == 0)
    store.forget(left)
    check("no fallback to old preferences", store.value(for: left) == nil)
}

func testMenuPlacement() {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let safe = CGRect(x: 850, y: 950, width: 662, height: 32)
    func reachable(_ x: CGFloat, _ y: CGFloat, right: CGRect? = nil) -> Bool {
        MenuPlacement.fits(CGRect(x: x, y: y, width: 24, height: 24),
                           screen: screen, rightOfCamera: right, barHeight: 32)
    }
    check("menu extra on visible screen", reachable(1320, 955, right: safe))
    check("frame on removed external display rejected", !reachable(3374, 1416, right: safe))
    check("offscreen menu bar frame rejected", !reachable(1200, -2048))
    check("camera area rejected", !reachable(739, 955, right: safe))
    check("left of right safe area rejected", !reachable(841, 955, right: safe))
    check("display with no camera", reachable(739, 955))
    check("geometry on offset external display", MenuPlacement.fits(
        CGRect(x: 2150, y: 1416, width: 24, height: 24),
        screen: CGRect(x: 1512, y: 0, width: 2560, height: 1440), rightOfCamera: nil, barHeight: 24))
}

func routed(_ id: UInt32, _ port: Int, _ active: Bool = true) -> Display {
    var display = screen(id, active)
    display.location = "IOService:/arm/dispext\(port)@0/IOMobileFramebufferShim"
    display.uuid = active ? "uuid-\(port)" : nil
    return display
}

func dual(_ a: Bool, _ b: Bool) -> DisplaySnapshot {
    let left = routed(2, 0, a), right = routed(3, 1, b)
    let outputs = [right, left].map { AttachedHardware(monitor: mi, path: $0.location) }
    return DisplaySnapshot(displays: [lcd, left, right], devices: outputs, recent: [3, 2], usable: [1, 2, 3])
}

func testRoutes() {
    let both = dual(true, true), leftOff = dual(false, true), rightOff = dual(true, false)
    let left = both.external[0], right = both.external[1]
    check("both physical screens have independent controls", both.canDisable(left) && both.canDisable(right))
    check("identical screens get separate identities", left.identity != nil && right.identity != nil &&
          left.identity?.key != right.identity?.key)
    check("offline keeps port key", leftOff.external[0].identity?.key == left.identity?.key)
    check("ID reuse on other port is not a match", !left.sameOutput(as: routed(2, 1)))
    let disconnected = DisplaySnapshot(displays: [routed(2, 0, false), routed(3, 1, false)],
        devices: [AttachedHardware(monitor: mi, path: left.location)], recent: [3], usable: [])
    check("port beats stale last ID", disconnected.external.map(\.id) == [2])
    let unknownPath = DisplaySnapshot(displays: [screen(5, false), routed(2, 0, false)],
        devices: [AttachedHardware(monitor: mi, path: left.location)], recent: [5], usable: [])
    check("missing location cannot outrank a matching port", unknownPath.external.map(\.id) == [2])
    check("port-specific request never switches to unknown route", unknownPath.external[0].alternatives.isEmpty)
    check("never retry on a different port", disconnected.external[0].alternatives.isEmpty)
    check("missing twin cannot be redirected", disconnected.current(right) == nil)
    let swapped = DisplaySnapshot(displays: [routed(9, 0), routed(10, 1)],
        devices: [AttachedHardware(monitor: mi, path: left.location), AttachedHardware(monitor: mi, path: right.location)],
        recent: [], usable: [9,10])
    check("re-enumerated twins use port", swapped.current(left)?.id == 9 && swapped.current(right)?.id == 10)
    check("duplicate port numbers use exact tokens", DDC.port("IOService:/arm/dispext10:dcpav-service-epic:0/service") == "dispext10")
    check("built-in has no external port", DDC.port("IOService:/disp0@0") == nil)
    for (target, offState) in [(left, leftOff), (right, rightOff)] {
        var down = DisplayChange(target: target, enable: false)
        check("disable just selected output", down.next(both, at: 0) == .apply(target.id))
        check("verify independent disable", down.next(offState, at: 1) == .wait && down.next(offState, at: 2) == .success)
        var up = DisplayChange(target: offState.current(target)!, enable: true)
        check("restore just selected output", up.next(offState, at: 0) == .apply(target.id))
        check("verify independent recovery", up.next(both, at: 1) == .wait && up.next(both, at: 4) == .success)
    }
}

func testDDC() {
    check("standard brightness query", DDC.packet([1, 16]) == [0x51, 0x82, 1, 16, 0xac])
    check("nonvolatile save command separate", DDC.packet([0x0c]) == [0x51, 0x81, 0x0c, 0xb2])
    func reply(_ current: UInt16, _ max: UInt16, command: UInt8 = 16, status: UInt8 = 0) -> [UInt8] {
        let bytes: [UInt8] = [0x6e, 0x88, 2, status, command, 0, UInt8(max >> 8), UInt8(max & 255),
                              UInt8(current >> 8), UInt8(current & 255)]
        return bytes + [bytes.reduce(0x50, ^)]
    }
    check("full 16-bit brightness", DDC.luminance(reply(320, 640))?.value == 320)
    check("short checksum rejected", DDC.luminance([1,2,3]) == nil)
    check("invalid maximum rejected", DDC.luminance(reply(15, 0)) == nil && DDC.luminance(reply(101, 100)) == nil)
    check("wrong command rejected", DDC.luminance(reply(1, 100, command: 0x12)) == nil)
    check("unsupported response rejected", DDC.luminance(reply(1, 100, status: 1)) == nil)
    var damaged = reply(50,100)
    damaged[9] = 14
    check("checksum rejected", DDC.luminance(damaged) == nil)
    var sent: [[UInt8]] = []
    let ddc = DDCBrightnessProvider { packet, read in
        sent.append(packet)
        return read ? reply(320, 640) : []
    }
    check("no writes before reading hardware range", !ddc.write(0.5) && sent.isEmpty)
    check("read normalized", ddc.read() == 0.5)
    check("write normalized", ddc.write(0.75) && sent.last == DDC.packet([3, 16, 1, 224]))
    check("out of range rejected", !ddc.write(1.01) && !ddc.write(.nan))
}

final class FakeBrightness: BrightnessProvider {
    var value: Double
    var ignoreWrites = false
    var offline = false
    var saves = 0
    var failSave = false
    var writes = 0
    var supportsSave: Bool { true }
    init(_ value: Double) { self.value = value }
    func read() -> Double? { offline ? nil : value }
    func write(_ fraction: Double) -> Bool {
        writes += 1
        if !ignoreWrites { value = fraction }
        return true
    }
    func saveSettings() -> Bool { saves += 1; return !failSave }
}

func waitUntil(_ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(3)
    while !condition() && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    return condition()
}

func testBrightness() {
    let snapshot = dual(true, true)
    let panel = snapshot.builtin!, a = snapshot.external[0], b = snapshot.external[1]
    let preferences = MemoryPreferences()
    let devices: [UInt32: FakeBrightness] = [1: .init(0.4), 2: .init(0.5), 3: .init(0.7)]
    let key = a.identity!.key, otherKey = b.identity!.key
    let manager = BrightnessManager(defaults: preferences) { devices[$0.id] }
    manager.reconcile(snapshot.activeScreens)
    manager.request(a, .read)
    check("first connection makes no writes", waitUntil { manager.readings[key]?.value == 0.5 } &&
          devices[2]!.writes == 0 && manager.store.value(for: key) == nil)
    manager.request(a, .set(0.2))
    manager.request(a, .set(0.55))
    manager.request(panel, .set(0.65))
    manager.request(b, .remember)
    check("three displays independently stored", waitUntil {
        manager.store.value(for: key) == 0.55 && manager.store.value(for: otherKey) == 0.7 &&
            manager.store.value(for: "builtin") == 0.65
    })
    check("coalesced writes and no SCS default", devices[2]!.writes == 1 && devices[2]!.saves == 0)
    manager.store.setHardwareSave(true, for: key)
    manager.request(a, .set(0.6))
    check("opt-in hardware save", waitUntil { manager.store.value(for: key) == 0.6 } && devices[2]!.saves == 1)
    devices[2]!.ignoreWrites = true
    manager.request(a, .set(0.8))
    check("silent write failure preserves saved brightness", waitUntil { manager.readings[key] == .unconfirmed } &&
          manager.store.value(for: key) == 0.6 && devices[2]!.saves == 1)
    devices[2]!.ignoreWrites = false
    devices[2]!.offline = true
    manager.request(a, .set(0.45))
    check("failed read preserves saved brightness", waitUntil { manager.readings[key] == .unavailable } &&
          manager.store.value(for: key) == 0.6)
    devices[2]!.offline = false
    devices[1]!.value = 0.43
    devices[2]!.value = 0.88
    let restarted = BrightnessManager(defaults: preferences) { devices[$0.id] }
    restarted.reconcile(snapshot.activeScreens)
    check("app restart restores each target", waitUntil { restarted.readings[key]?.value == 0.6 &&
          restarted.readings["builtin"]?.value == 0.65 && restarted.readings[otherKey]?.value == 0.7 })
    check("restore never writes flash", devices[2]!.saves == 1)
    devices[1]!.value = 0.48
    restarted.request(panel, .read)
    check("auto brightness not saved", waitUntil { restarted.readings["builtin"]?.value == 0.48 } &&
          restarted.store.value(for: "builtin") == 0.65)
    restarted.reconcile(snapshot.activeScreens)
    check("mode notification leaves automatic changes alone", devices[1]!.value == 0.48)
    restarted.reconcile(snapshot.activeScreens, wake: true)
    check("wake applies remembered values", waitUntil { restarted.readings["builtin"]?.value == 0.65 &&
          restarted.readings[otherKey]?.value == 0.7 })
    restarted.request(a, .set(0.99))
    restarted.reconcile(dual(false, true).activeScreens)
    let before = devices[2]!.writes
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    check("disconnect cancels pending write", before == devices[2]!.writes && devices[2]!.value == 0.6)
    devices[2]!.value = 0.92
    restarted.reconcile(snapshot.activeScreens)
    check("reconnect after off", waitUntil { restarted.readings[key]?.value == 0.6 })
    restarted.forget(key)
    check("forget only selected monitor", restarted.store.value(for: key) == nil && !restarted.store.savesHardware(key) &&
          restarted.store.value(for: otherKey) == 0.7)
    devices[2]!.value = 0.8
    restarted.reconcile(snapshot.activeScreens, wake: true)
    check("forgotten level stays untouched", waitUntil { restarted.readings[otherKey]?.value == 0.7 } &&
          devices[2]!.value == 0.8)
    let failing = FakeBrightness(0.44)
    failing.failSave = true
    let result = BrightnessManager.execute(.set(0.7), device: failing, save: true, cancelled: { false })
    check("hardware save failure reports local confirmed level", result == .hardwareSaveFailed(0.7))
    let zero = BrightnessManager.execute(.restore(0), device: failing, save: false, cancelled: { false })
    check("never restore a blackout level", zero == .unconfirmed && failing.value == 0.7)
    manager.store.remember(.nan, for: otherKey)
    manager.store.remember(0, for: otherKey)
    check("invalid values cannot overwrite good records", manager.store.value(for: otherKey) == 0.7)
    let prefs = MemoryPreferences()
    let monitor = FakeBrightness(0.51)
    let late = BrightnessManager(defaults: prefs, recheckDelay: 0.5) { _ in monitor }
    late.store.remember(0.51, for: key)
    late.reconcile([a])
    check("immediate read matches saved brightness", waitUntil { late.readings[key]?.value == 0.51 })
    monitor.value = 0.42
    check("recover from delayed monitor reset", waitUntil { monitor.writes == 1 && late.readings[key]?.value == 0.51 } &&
          monitor.value == 0.51)
    late.reconcile([a], wake: true)
    late.request(a, .set(0.56))
    RunLoop.main.run(until: Date().addingTimeInterval(0.75))
    check("pending recovery yields to the user", monitor.value == 0.56 && late.store.value(for: key) == 0.56)
    let panelLevel = FakeBrightness(0.42)
    let sibling = FakeBrightness(0.35)
    let displayLevels = BrightnessManager(defaults: MemoryPreferences(), recheckDelay: 0.45) {
        $0.builtin ? panelLevel : $0.id == a.id ? monitor : sibling
    }
    let all = [panel, a, b]
    displayLevels.reconcile(all)
    displayLevels.store.remember(0.66, for: "builtin")
    displayLevels.store.remember(0.77, for: otherKey)
    displayLevels.store.remember(0.56, for: key)
    func prepare() -> BrightnessManager.ModeBrightness? {
        var done = false
        var result: BrightnessManager.ModeBrightness?
        displayLevels.prepareModeChange(a) { result = $0; done = true }
        check("mode preflight finishes", waitUntil { done })
        return result
    }
    let plan = prepare()!
    let saves = monitor.saves
    monitor.value = 0.5
    displayLevels.restore(plan)
    displayLevels.reconcile(all)
    check("link reset after changing modes restores external preset", waitUntil {
        displayLevels.readings[key]?.value == 0.56
    } && monitor.value == 0.56)
    check("hardware save default is off, local restoration remains enabled", monitor.saves == saves)
    displayLevels.store.setHardwareSave(true, for: key)
    monitor.value = 0.5
    displayLevels.restore(plan)
    check("rollback restores without saving hardware even when opted in", waitUntil { monitor.value == 0.56 } && monitor.saves == saves)
    displayLevels.request(a, .set(0.61))
    displayLevels.store.setHardwareSave(false, for: key)
    let newer = prepare()!
    check("mode change waits for new slider level", newer.level == 0.61 && monitor.saves == saves)
    displayLevels.restore(plan)
    displayLevels.request(a, .restore(0.56))
    check("stale replay and stale menu item rejected", monitor.value == 0.61)
    displayLevels.restore(newer)
    displayLevels.request(a, .set(0.63))
    RunLoop.main.run(until: Date().addingTimeInterval(0.7))
    check("new user action cancels mode recheck", monitor.value == 0.63 && displayLevels.store.value(for:key) == 0.63)
    let beforeForget = prepare()!
    displayLevels.restore(beforeForget)
    displayLevels.forget(key)
    monitor.value = 0.48
    displayLevels.restore(beforeForget)
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    check("forget cancels retries and old rollback", monitor.value == 0.48 && prepare() == nil)
    displayLevels.store.setHardwareSave(true, for: key)
    check("hardware permission alone is not a restoration level", prepare() == nil)
    displayLevels.store.remember(0.63, for: key)
    check("pre-existing manual hardware change beats old preference", prepare() == nil)
    monitor.offline = true
    check("failed preflight read never applies an old preference", prepare() == nil)
    monitor.offline = false
    monitor.value = 0.63
    let beforeUpdate = prepare()!
    displayLevels.restore(beforeUpdate)
    var remembered = false
    displayLevels.onChange = { changed, _ in if changed == key { remembered = true } }
    displayLevels.request(a, .remember)
    check("remember during recovery completes", waitUntil { remembered } && displayLevels.readings[key]?.value == 0.63)
    let writeCount = monitor.writes
    monitor.value = 0.46
    displayLevels.restore(beforeUpdate)
    RunLoop.main.run(until: Date().addingTimeInterval(0.65))
    check("even a same-value remember invalidates the pending recovery", monitor.writes == writeCount)
    check("external mode change leaves identical sibling alone", sibling.writes == 0 && sibling.value == 0.35)
    check("external mode change leaves built-in auto-brightness alone", panelLevel.writes == 0 && panelLevel.value == 0.42)
    monitor.value = 0.63
    displayLevels.request(a, .set(0.65))
    displayLevels.reconcile(all, wake: true)
    check("wake does not overwrite an outstanding manual adjustment", waitUntil {
        displayLevels.store.value(for: key) == 0.65
    })
    displayLevels.store.setHardwareSave(false, for: key)
    let beforeReconnect = prepare()!
    displayLevels.disconnected(a.id)
    let dragDevice = FakeBrightness(0.51)
    let dragging = BrightnessManager(defaults: MemoryPreferences(), recheckDelay: 0.18) { _ in dragDevice }
    dragging.store.remember(0.51, for: key)
    dragging.reconcile([a])
    check("brightness ready before drag", waitUntil { dragging.readings[key]?.value == 0.51 })
    dragging.beginDrag(a)
    dragDevice.value = 0.46
    RunLoop.main.run(until: Date().addingTimeInterval(0.35))
    check("no scheduled restore during slow drag", dragDevice.writes == 0 && dragDevice.value == 0.46)
    dragging.request(a, .set(0.53))
    check("single confirmed write on release", waitUntil { dragging.store.value(for: key) == 0.53 } && dragDevice.writes == 1)
    monitor.value = 0.47
    displayLevels.restore(beforeReconnect)
    check("removed route invalidates preview", monitor.value == 0.47)
    check("true wake still restores other screens", waitUntil { sibling.value == 0.77 && panelLevel.value == 0.66 })
    displayLevels.disconnected(a.id)
}

func testModes() {
    func mode(_ width: Int, _ hz: Double, _ id: Int32, scale: Int = 1) -> DisplayMode {
        let height = width * 9 / 16
        return DisplayMode(size: .init(width: width, height: height, pixelsWide: width * scale, pixelsHigh: height * scale),
                           hz: hz, id: id)
    }
    let current = mode(2560, 144, 60), alt = mode(2560, 60, 2), other = mode(1920, 144, 3)
    let choices = ModeChoices(current: current, modes: [alt, current, mode(2560, 60, 6), mode(1920, 60, 4),
        other, mode(1280, 60, 5, scale: 2), mode(1280, 60, 7)])
    check("HiDPI and ordinary modes remain distinct", choices.resolutions.count == 4)
    check("preserve refresh rate by default", choices.resolutions.contains(other))
    check("rates filtered by resolution, deduplicated", choices.rates == [current, alt])
    var selected = current
    var operations: [Int32] = []
    var keep = false, failRevert = false
    let preview = ModePreview(read: { selected }, apply: { mode, scope in
        operations.append(mode.id)
        if failRevert && mode == current { return false }
        selected = mode
        return true
    }, confirm: { keep })
    check("cancel or timeout rolls back", preview.run(from: current, to: alt) == .reverted && selected == current)
    keep = true
    check("confirm retains selection", preview.run(from: current, to: alt) == .kept && selected == alt)
    let before = operations
    check("reject stale mode menu", preview.run(from: current, to: other) == .failed && operations == before)
    selected = current
    failRevert = true
    keep = false
    check("surface rollback failure", preview.run(from: current, to: other) == .rollbackFailed)
    var scopes: [CGConfigureOption] = []
    let silent = ModePreview(read: { current }, apply: { _, scope in
        scopes.append(scope)
        return true
    }, confirm: { fatalError("an unverified mode should not reach confirmation") })
    check("unverified mode rolled back without confirmation", silent.run(from: current, to: other) == .reverted)
    check("temporary preview and session rollback only", scopes == [CGConfigureOption(rawValue: 0), .forSession])
}

func testBrightnessDrag() {
    let row = DisplayRowView(display: lcd, number: nil, summary: "Built-in")
    let slider = row.slider
    row.render(.available(0.48, canSave: false), saved: 0.48)
    var committed: [Double] = []
    row.onBrightness = { committed.append($0) }
    check("native slider delivers intermediate positions", slider.isContinuous)
    slider.trackBrightness {
        check("drag replaces previous saved value with a prompt", row.note.stringValue == L("Release to apply"))
        for (raw, text) in [(0.0,"1%"), (37.2,"37%"), (55.9,"56%"), (100.0,"100%"), (49.6,"50%")] {
            slider.doubleValue = raw
            _ = slider.sendAction(slider.action, to: slider.target)
            check("visible bubble plus right readout at \(text)", !row.preview.isHidden &&
                  row.preview.stringValue == text && row.level.stringValue == text)
            check("preview stays above track and within row", row.bounds.contains(row.preview.frame) &&
                  row.preview.frame.maxY <= slider.frame.minY)
            check("drag does not write brightness", committed.isEmpty)
        }
        row.render(.available(0.48, canSave: false), saved: 0.48)
        check("late hardware read cannot move the thumb", slider.doubleValue == 49.6 && row.level.stringValue == "50%")
    }
    check("release applies the last preview exactly once", committed == [0.50] &&
          slider.doubleValue == 50 && row.preview.isHidden && row.level.stringValue == "50%")
    slider.doubleValue = 51.8
    _ = slider.sendAction(slider.action, to: slider.target)
    check("non-pointer change applies immediately", committed == [0.50, 0.52] && row.preview.isHidden)
    row.render(.available(0.52, canSave: false), saved: 0.52)
    slider.trackBrightness { slider.doubleValue = 69; _ = slider.sendAction(slider.action, to: slider.target); slider.isEnabled = false }
    check("disabled during drag skips the write", committed.count == 2 && row.preview.isHidden &&
          slider.doubleValue == 52 && row.level.stringValue == "52%")
}

func testMenu(_ live: DisplaySnapshot) {
    _ = NSApplication.shared
    let memory = MemoryPreferences()
    let levels = BrightnessManager(defaults: memory) { _ in FakeBrightness(0.54) }
    let app = AppDelegate(manager: DisplayManager(defaults: memory), brightness: levels)
    let menu = NSMenu()
    menu.autoenablesItems = false
    app.menuWillOpen(menu)
    defer { app.menuDidClose(menu) }
    func rows() -> [DisplayRowView] { menu.items.compactMap { $0.view as? DisplayRowView } }
    let fake = dual(false, true)
    levels.reconcile(fake.activeScreens)
    app.populate(menu, fake)
    let views = rows()
    check("one built-in and two external rows", views.count == 3 && views[0].display.builtin)
    check("built-in has no switch", views[0].toggle.superview == nil)
    check("offline only offers restore", views[1].slider.superview == nil &&
          views[1].toggle.state == .off && views[1].toggle.isEnabled)
    check("multi-display menu actions", menu.item(withTitle: L("Identify displays")) != nil &&
          menu.item(withTitle: L("Restore all external displays"))?.isEnabled == true)
    check("readings reach live rows", waitUntil { views[0].slider.isEnabled && views[2].slider.isEnabled })
    let slider = views[2].slider
    slider.doubleValue = 67
    _ = slider.sendAction(slider.action, to: slider.target)
    check("slider persists the correct display", waitUntil {
        levels.store.value(for: views[2].display.identity!.key) == 0.67 &&
            levels.store.value(for: views[0].display.identity!.key) == nil
    })
    app.menuNeedsUpdate(menu)
    check("native menu includes all live external displays", rows().filter { !$0.display.builtin }.count == live.external.count)
    for screen in live.external where screen.active {
        if let choices = DisplayModeManager.choices(screen) {
            print("Mode options:", choices.resolutions.count, "rates:", choices.rates.map(\.rate))
            check("menu includes live resolutions", menu.items.contains {
                $0.title == L("Resolution") && $0.submenu?.items.count == choices.resolutions.count
            })
            check("current refresh rate selected", menu.items.contains {
                $0.title == L("Refresh rate") && $0.submenu?.items.contains {
                    $0.title == choices.current.rate && $0.state == .on
                } == true
            })
        }
    }
}
