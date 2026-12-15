// Pure snapshots and a simulated clock. Never reconfigure a real display here.
import AppKit

let mi = Monitor(vendor: 25001, product: 9985, serial: 1)
let other = Monitor(vendor: 25001, product: 9985, serial: 42)
let lcd = Display(id: 1, name: "LCD", monitor: Monitor(vendor: 1552, product: 41052),
                  active: true, online: true, builtin: true)

func screen(_ id: UInt32, _ active: Bool, _ monitor: Monitor = mi, online: Bool = false) -> Display {
    Display(id: id, name: "Mi Monitor", monitor: monitor, active: active, online: active || online, builtin: false)
}

func snapshot(_ displays: [Display], _ attached: [Monitor] = [mi], recent: [UInt32] = [],
              usable: Set<UInt32>? = nil) -> DisplaySnapshot {
    DisplaySnapshot(displays: displays, hardware: attached, recent: recent,
                    usable: usable ?? Set(displays.filter(\.active).map(\.id)))
}

var count = 0
func check(_ description: String, _ condition: Bool) {
    guard condition else { print("FAILED: \(description)"); exit(1) }
    count += 1
}

let on = snapshot([lcd, screen(3, false), screen(2, true)])
let off = snapshot([lcd, screen(2, false), screen(3, false)], recent: [2])
let row = on.external[0]
let restore = off.external[0]
check("one monitor, one active row", on.external.map(\.id) == [2] && row.active)
check("one monitor, one restore row", off.external.map(\.id) == [2] && !restore.active)
check("last active wins over lower stale ID",
      snapshot([screen(2, false), screen(3, false)], recent: [3]).external.map(\.id) == [3])
check("online beats recent",
      snapshot([screen(2, false), screen(3, false, online: true)], recent: [2]).external.map(\.id) == [3])
check("stale disconnected screen hidden", snapshot([screen(2, false)], []).external.isEmpty)
check("conflicting serial hidden", snapshot([screen(2, false)], [other]).external.isEmpty)
check("unknown serial still matches", snapshot([screen(2, false)], [Monitor(vendor: 25001, product: 9985)]).external.count == 1)
let unavailable = Monitor(vendor: 25001, product: 9985, serial: .max)
let weak = snapshot([lcd, screen(2, false, unavailable), screen(3, false)], recent: [2])
check("preserve route when serial disappears on disconnect", weak.external.first?.id == 2)
check("use hardware serial when available", weak.current(row)?.monitor == mi)
let twins = snapshot([screen(3, false), screen(2, true), screen(4, false)], [mi, mi], recent: [4])
check("two identical physical monitors retained", twins.external.map(\.id) == [2, 4])
check("distinct serials retained",
      snapshot([screen(2, true), screen(3, false), screen(4, false, other)], [mi, other]).external.map(\.id) == [2, 4])
check("built-in never switchable", !on.canDisable(lcd))
check("independent active screen", on.canDisable(row))
check("last screen protected", !snapshot([row]).canDisable(row))
check("closed lid or unusable backup", !snapshot([lcd, row], usable: [2]).canDisable(row))
check("stale duplicate cannot be a backup", !snapshot([row, screen(3, true)]).canDisable(row))
check("two live copies are separate backups", snapshot([row, screen(3, true)], [mi, mi]).canDisable(row))

var disable = DisplayChange(target: row, enable: false)
check("close once", disable.next(on, at: 0) == .apply(2))
check("no repeat close", disable.next(on, at: 2) == .wait)
check("verify off", disable.next(off, at: 3) == .wait && disable.next(off, at: 4) == .success)
var stale = DisplayChange(target: row, enable: false)
check("fresh safety guard", stale.next(snapshot([row]), at: 0) == .failure)
check("ID reused", stale.next(snapshot([lcd, screen(2, true, other)], [other]), at: 0) == .failure)
check("failed read blocks close", stale.next(nil, at: 0) == .failure)
var builtin = DisplayChange(target: lcd, enable: false)
check("reject built-in request at execution", builtin.next(on, at: 0) == .failure)

var change = DisplayChange(target: restore, enable: true)
check("restore the last live ID first", change.next(off, at: 0) == .apply(2))
check("do not trust a successful transaction", change.next(off, at: 0.5) == .wait)
check("try an equivalent offline ID", change.next(off, at: 2) == .apply(3))
let rebound = snapshot([lcd, screen(5, true)])
check("recheck a new ID", change.next(rebound, at: 3) == .wait)
check("transient success must settle", change.next(nil, at: 4) == .wait && change.next(rebound, at: 5) == .wait)
check("verified new ID", change.next(rebound, at: 8) == .success)
var retry = DisplayChange(target: restore, enable: true)
check("wait for hardware", retry.next(snapshot([lcd], []), at: 0) == .wait)
check("re-resolve after hotplug", retry.next(snapshot([lcd, screen(7, false)]), at: 1) == .apply(7))
check("bounded failure", retry.next(off, at: 12) == .failure)
var ambiguous = DisplayChange(target: twins.external[1], enable: true)
check("restore only selected twin", ambiguous.next(twins, at: 0) == .apply(4))
check("never redirect a missing twin to its sibling", ambiguous.next(on, at: 3) == .wait)
check("never accept the sibling as success", ambiguous.next(on, at: 6) == .wait)
var delayed = DisplayChange(target: restore, enable: true)
let placeholder = snapshot([lcd, row], usable: [1])
check("active placeholder is not a restore", delayed.next(placeholder, at: 0) == .wait &&
      delayed.next(placeholder, at: 3) == .wait)
check("stable period starts with a usable mode", delayed.next(on, at: 4) == .wait)
check("ID change restarts verification", delayed.next(rebound, at: 7) == .wait)
var limit = DisplayChange(target: restore, enable: true)
check("three attempts at most", limit.next(off, at: 0) == .apply(2) && limit.next(off, at: 2) == .apply(3)
      && limit.next(off, at: 4) == .apply(2) && limit.next(off, at: 6) == .wait && limit.next(off, at: 10) == .failure)
var replaced = DisplayChange(target: restore, enable: true)
let different = snapshot([lcd, screen(2, false, other)], [other])
check("never retry on a known different serial", replaced.next(different, at: 0) == .wait)
check("no late write without time to verify", replaced.next(off, at: 8) == .wait)
var flicker = DisplayChange(target: restore, enable: true)
check("activation followed by dropout resumes recovery", flicker.next(off, at: 0) == .apply(2)
      && flicker.next(on, at: 0.5) == .wait && flicker.next(off, at: 3) == .apply(3))

// Opt-in, read-only integration probe. Do not run the app launch handler, register
// login items, call change/restore, persist names, or send Set VCP commands.
final class MemoryPreferences: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey key: String) -> Any? { values[key] }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func removeObject(forKey key: String) { values[key] = nil }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    override func array(forKey key: String) -> [Any]? { values[key] as? [Any] }
    override func dictionary(forKey key: String) -> [String: Any]? { values[key] as? [String: Any] }
}

func probe() {
    let manager = DisplayManager(defaults: MemoryPreferences())
    guard let live = manager.snapshot() else { print("No stable display snapshot"); exit(1) }
    print("External rows:", live.external.count, "active screens:", live.activeScreens.count)
    for display in live.activeScreens {
        let device = BrightnessManager.provider(display)
        print(display.name, "active", display.active, "native or DDC brightness", device?.read() as Any)
    }
    testMenu(live)
}
if CommandLine.arguments.contains("--probe") { probe() }

testRoutes()
testDDC()
testBrightness()
testModes()
testProductIdentity()
testMenuPlacement()
testBrightnessDrag()
print("Passed \(count) ScreenNest checks")
