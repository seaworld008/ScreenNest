import AppKit
import CoreGraphics
import IOKit
import IOKit.graphics
import OSLog


let log = Logger(subsystem: ScreenNest.identifier, category: "safety")

// Private CoreGraphics/SkyLight API: BetterDisplay'in "disconnect" özelliğinin kullandığı çağrı.
// Ekranı yazılımsal olarak bağlantıdan koparır; monitöre giden sinyal kesilir.
@_silgen_name("CGSConfigureDisplayEnabled")
func CGSConfigureDisplayEnabled(_ config: CGDisplayConfigRef, _ display: CGDirectDisplayID, _ enabled: Bool) -> CGError

// Kapatılmış ekranlar CGGetOnlineDisplayList'ten düşer; bu liste onları da içerir.
@_silgen_name("CGSGetDisplayList")
func CGSGetDisplayList(_ maxCount: UInt32, _ displays: UnsafeMutablePointer<CGDirectDisplayID>?, _ count: UnsafeMutablePointer<UInt32>) -> CGError

final class DisplayManager {
    private let defaults: UserDefaults
    private var recent: [UInt32]
    private(set) var changing = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        recent = defaults.array(forKey: "recentDisplayIDs") as? [UInt32] ?? []
    }

    func snapshot() -> DisplaySnapshot? {
        guard let online = displayIDs(CGGetOnlineDisplayList),
              let active = displayIDs(CGGetActiveDisplayList) else { return nil }
        let hardware = Hardware.attachedHardware()
        let lidClosed = isLidClosed()
        let savedNames = defaults.dictionary(forKey: "displayNames") as? [String: String] ?? [:]
        var names = savedNames
        var liveNames: [UInt32: String] = [:]
        for screen in NSScreen.screens {
            if let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
                liveNames[id] = screen.localizedName
            }
        }

        var displays: [Display] = []
        var usable = Set<UInt32>()
        for id in Set(online).union(active).union(allDisplayIDs()) {
            let isActive = CGDisplayIsActive(id) != 0
            // A hotplug between the list reads and the per-display reads is not a safe snapshot.
            guard isActive == active.contains(id), !isActive || online.contains(id) else { return nil }
            let builtin = CGDisplayIsBuiltin(id) != 0
            let monitor = Monitor(vendor: CGDisplayVendorNumber(id), product: CGDisplayModelNumber(id),
                                  serial: CGDisplaySerialNumber(id))
            let productName = hardware.first { $0.monitor.matches(monitor) }?.name
            let name = liveNames[id] ?? productName ?? names[String(id)]
                ?? String(format: NSLocalizedString("Display %u", comment: "Fallback display name"), id)
            if isActive, let liveName = liveNames[id] { names[String(id)] = liveName }
            if isActive && monitor.vendor != 0 && (!builtin || !lidClosed)
                && CGDisplayPixelsWide(id) > 1 && CGDisplayPixelsHigh(id) > 1
                && CGDisplayIsAsleep(id) == 0 && CGDisplayIsInMirrorSet(id) == 0 {
                usable.insert(id)
            }
            displays.append(Display(id: id, name: name, monitor: monitor, active: isActive,
                                    online: online.contains(id), builtin: builtin,
                                    location: Hardware.location(id), uuid: Hardware.uuid(id)))
        }

        // Only remember routing hints. In particular, a cached ID is never evidence
        // of a connection or of a display being active.
        let live = active.filter { CGDisplayIsBuiltin($0) == 0 }
        let order = Array((live + recent.filter { !live.contains($0) }).prefix(32))
        if order != recent {
            recent = order
            defaults.set(order, forKey: "recentDisplayIDs")
        }
        if names != savedNames {
            defaults.set(names, forKey: "displayNames")
        }
        let known = names.keys.compactMap(UInt32.init).sorted().filter { !recent.contains($0) }
        return DisplaySnapshot(displays: displays, devices: hardware,
                               recent: recent + known, usable: usable)
    }

    private func displayIDs(_ read: (UInt32, UnsafeMutablePointer<UInt32>?, UnsafeMutablePointer<UInt32>?) -> CGError) -> [UInt32]? {
        var ids = [UInt32](repeating: 0, count: 128)
        var count: UInt32 = 0
        guard read(UInt32(ids.count), &ids, &count) == .success, count < ids.count else { return nil }
        return Array(ids.prefix(Int(count)))
    }

    /// Kapalılar dahil tüm ekranlar; üretici kimliği olmayan boş yer tutucular atlanır.
    private func allDisplayIDs() -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 128)
        var count: UInt32 = 0
        guard CGSGetDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).filter { CGDisplayVendorNumber($0) != 0 }
    }

    private var lastSafetyState = ""

    /// Gerçekten görüntü veren ekran sayısı. Sistemin ekran listesi fişi çekilen ekranı bir süre
    /// açık göstermeye devam edebildiği için harici ekranlar ancak kablosu da bağlıysa sayılır.
    /// Üreticisi olmayan 1x1'lik sahte ekran da sayılmaz.
    private func activeDisplayCount() -> Int? {
        guard let active = displayIDs(CGGetActiveDisplayList) else { return nil }
        let hardware = Hardware.attachedHardware()
        let real = active.filter { id in
            let monitor = Monitor(vendor: CGDisplayVendorNumber(id), product: CGDisplayModelNumber(id))
            return monitor.vendor != 0
                && (CGDisplayIsBuiltin(id) != 0 || hardware.contains { $0.monitor.matches(monitor) })
        }
        let state = "active=\(active) real=\(real) attached=\(hardware.count)"
        if state != lastSafetyState {
            log.notice("Safety check: \(state, privacy: .public)")
            lastSafetyState = state
        }
        return real.count
    }

    private let builtinKey = "builtinDisplayID"

    /// Hiç ekran kalmayınca macOS dahili ekranı listelerden düşürebiliyor; kimliğini önceden sakla.
    private func rememberBuiltinDisplay() {
        let online = displayIDs(CGGetOnlineDisplayList) ?? []
        if let id = (online + allDisplayIDs()).first(where: { CGDisplayIsBuiltin($0) != 0 }) {
            defaults.set(Int(id), forKey: builtinKey)
        }
    }

    /// Örneğin dahili ekran kapalıyken harici ekranın fişi çekilirse hiç ekran kalmaz;
    /// bu durumda önce dahili ekranı, o da olmazsa listedeki diğer ekranları geri açar.
    func restoreIfNoActiveDisplay() {
        guard let countActive = activeDisplayCount() else { return }
        guard countActive == 0 else {
            rememberBuiltinDisplay()
            return
        }

        if !isLidClosed(), let builtin = defaults.object(forKey: builtinKey) as? Int,
           let id = UInt32(exactly: builtin), CGDisplayVendorNumber(id) == 0 || CGDisplayIsBuiltin(id) != 0 {
            let accepted = configure(id, true)
            log.notice("Emergency built-in display \(id) request accepted=\(accepted)")
            if accepted { return }
        }

        // Do not send enable requests to stale CGS IDs or turn every monitor on.
        guard !changing, let screens = snapshot()?.external else { return }
        for screen in screens where !screen.active && !screen.online && screen.controllable {
            if configure(screen.id, true) { break }
        }
    }

    /// Dahili ekran artık menüden kapatılamıyor; eski bir sürümle kapatılmış kaldıysa geri aç.
    /// Kapak kapalıyken dahili ekran zaten kapalıdır, o zaman dokunma.
    func turnOnBuiltinDisplayIfLidOpen() {
        rememberBuiltinDisplay()
        guard !isLidClosed(), let builtin = defaults.object(forKey: builtinKey) as? Int,
              let id = UInt32(exactly: builtin) else { return }
        guard CGDisplayIsActive(id) == 0, CGDisplayIsBuiltin(id) != 0 else { return }
        let accepted = configure(id, true)
        log.notice("Built-in display \(id) was off, request accepted=\(accepted)")
    }

    private func isLidClosed() -> Bool {
        let rootDomain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard rootDomain != 0 else { return false }
        defer { IOObjectRelease(rootDomain) }
        let state = IORegistryEntryCreateCFProperty(rootDomain, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Bool
        return state ?? false
    }

    func change(_ display: Display, enable: Bool, completion: @escaping (Bool) -> Void) {
        guard !changing else { completion(false); return }
        changing = true
        var operation = DisplayChange(target: display, enable: enable)
        let start = ProcessInfo.processInfo.systemUptime

        func finish(_ success: Bool) {
            changing = false
            log.notice("Display \(display.id) enable=\(enable) verified=\(success)")
            completion(success)
        }

        func poll() {
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            switch operation.next(snapshot(), at: elapsed) {
            case .success: finish(true); return
            case .failure: finish(false); return
            case .apply(let id):
                log.notice("Request display \(id) enable=\(enable)")
                if !configure(id, enable) && !enable { finish(false); return }
            case .wait: break
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { poll() }
        }
        poll()
    }

    @discardableResult
    private func configure(_ id: CGDirectDisplayID, _ enabled: Bool) -> Bool {
        guard enabled || CGDisplayIsBuiltin(id) == 0 else { return false }
        var config: CGDisplayConfigRef?
        let begin = CGBeginDisplayConfiguration(&config)
        guard begin == .success, let config else {
            log.error("Begin display \(id) failed: \(begin.rawValue)")
            return false
        }
        let result = CGSConfigureDisplayEnabled(config, id, enabled)
        guard result == .success else {
            CGCancelDisplayConfiguration(config)
            log.error("Configure display \(id) failed: \(result.rawValue)")
            return false
        }
        let completed = CGCompleteDisplayConfiguration(config, .forSession)
        if completed != .success { log.error("Complete display \(id) failed: \(completed.rawValue)") }
        return completed == .success
    }
}
