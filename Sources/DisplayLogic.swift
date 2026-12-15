import Foundation

struct Monitor: Equatable {
    let vendor: UInt32
    let product: UInt32?
    let serial: UInt32?

    init(vendor: UInt32, product: UInt32?, serial: UInt32? = nil) {
        self.vendor = vendor
        self.product = product
        self.serial = serial == 0 || serial == UInt32.max ? nil : serial
    }

    func matches(_ other: Monitor) -> Bool {
        vendor != 0 && vendor == other.vendor
            && (product == nil || other.product == nil || product == other.product)
            && (serial == nil || other.serial == nil || serial == other.serial)
    }
}

struct AttachedHardware {
    let monitor: Monitor
    var name: String?
    var path: String?
    var serialText: String?
}

struct DisplayIdentity: Hashable {
    let key: String
    let path: String?
    let uuid: String?

    // Avoid the transient CG ID. A port is only a last resort for otherwise
    // indistinguishable displays. Never guess between two unresolved devices.
    static func resolve(_ display: Display, device: AttachedHardware, devices: [AttachedHardware]) -> Self? {
        let m = display.monitor
        let prefix = "\(m.vendor)-\(m.product ?? 0)"
        let peers = devices.filter { $0.monitor.matches(m) }
        let path = device.path ?? display.location
        let key: String
        if let text = device.serialText, text.count > 2, Set(text).count > 1,
           peers.filter({ $0.serialText == text }).count == 1 {
            key = "\(prefix)-serial-\(text)"
        } else if let serial = m.serial, serial > 1, peers.count == 1 {
            key = "\(prefix)-id-\(serial)"
        } else if let path, path == display.location, peers.filter({ $0.path == path }).count == 1 {
            key = "\(prefix)-port-\(path)"
        } else if let uuid = display.uuid, peers.count == 1 {
            key = "\(prefix)-uuid-\(uuid)"
        } else { return nil }
        return Self(key: key, path: path, uuid: display.uuid)
    }
}

struct Display {
    let id: UInt32
    let name: String
    var monitor: Monitor
    let active: Bool
    let online: Bool
    let builtin: Bool
    var unique = false
    var alternatives: [UInt32] = []
    var location: String?
    var uuid: String?
    var identity: DisplayIdentity?
    var controllable = true

    func sameOutput(as other: Display) -> Bool {
        guard builtin == other.builtin, monitor == other.monitor else { return false }
        guard location == other.location else { return false }
        if let uuid, let otherUUID = other.uuid, uuid != otherUUID { return false }
        if let identity, let otherIdentity = other.identity, identity.key != otherIdentity.key { return false }
        return true
    }
}

struct DisplaySnapshot {
    let external: [Display]
    let builtin: Display?
    let usable: Set<UInt32>
    var activeScreens: [Display] {
        ([builtin].compactMap { $0 } + external).filter { $0.active && usable.contains($0.id) && $0.identity != nil }
    }

    init(displays: [Display], hardware: [Monitor], recent: [UInt32], usable: Set<UInt32>) {
        self.init(displays: displays, devices: hardware.map { AttachedHardware(monitor: $0) }, recent: recent, usable: usable)
    }

    init(displays: [Display], devices: [AttachedHardware], recent: [UInt32], usable: Set<UInt32>) {
        var panel = displays.first { $0.builtin && $0.active }
        if let value = panel { panel?.identity = DisplayIdentity(key: "builtin", path: nil, uuid: value.uuid) }
        builtin = panel
        let hardware = devices.map(\.monitor)
        // CGS can retain several IDs for one monitor, even with the same serial.
        // Allocate each attached output once, giving live IDs first choice.
        func rank(_ d: Display) -> (Int, Int, Int, Int, UInt32) {
            let ambiguous = d.monitor.serial == nil && hardware.filter { $0.matches(d.monitor) }.count > 1
            let exact = d.location != nil && devices.contains { $0.path == d.location && $0.monitor.matches(d.monitor) }
            return (d.active ? 0 : d.online ? 1 : 2, exact ? 0 : 1, ambiguous ? 1 : 0,
                    recent.firstIndex(of: d.id) ?? .max, d.id)
        }
        let candidates = displays.filter { !$0.builtin }.sorted { rank($0) < rank($1) }
        var remaining = devices
        var verified = Set(displays.filter { $0.builtin && $0.active }.map(\.id))
        var rows: [Display] = []
        for var display in candidates {
            let monitor = display.monitor
            let matches = remaining.indices.filter { remaining[$0].monitor.matches(monitor) }
            let exact = matches.first { display.location != nil && remaining[$0].path == display.location }
            let compatible = matches.filter { display.location == nil || remaining[$0].path == nil }
            let slot = exact ?? compatible.first { remaining[$0].monitor == monitor } ?? compatible.first
            if let slot {
                let attached = remaining.remove(at: slot)
                // CG may lose the serial while disconnected. Only fill it in
                // when one physical device could have supplied it.
                if monitor.serial == nil, hardware.filter({ $0.matches(monitor) }).count == 1 {
                    display.monitor = Monitor(vendor: monitor.vendor, product: monitor.product, serial: attached.monitor.serial)
                }
                let ambiguous = devices.filter { $0.monitor.matches(monitor) }.count > 1 && exact == nil
                display.controllable = !ambiguous || display.active || (matches.count == 1 && recent.contains(display.id))
                if !ambiguous {
                    display.identity = DisplayIdentity.resolve(display, device: attached, devices: devices)
                }
                if display.active && display.controllable { verified.insert(display.id) }
            } else if !display.active {
                continue
            } else {
                display.controllable = false
            }
            rows.append(display)
        }
        for i in rows.indices {
            let row = rows[i]
            // A sibling with the same model/serial must never be used as a retry.
            guard hardware.filter({ $0.matches(row.monitor) }).count == 1,
                  rows.filter({ $0.monitor.matches(row.monitor) }).count == 1 else { continue }
            rows[i].unique = true
            rows[i].alternatives = candidates.filter {
                !$0.active && $0.id != row.id && $0.sameOutput(as: row)
            }.map(\.id)
        }
        external = rows.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
        self.usable = verified.intersection(usable)
    }

    func canDisable(_ target: Display) -> Bool {
        !target.builtin && usable.count > 1 && usable.contains(target.id)
            && external.contains { $0.id == target.id && $0.sameOutput(as: target) && $0.active && $0.controllable }
    }

    func current(_ target: Display) -> Display? {
        if let sameID = external.first(where: { $0.id == target.id }) {
            return sameID.controllable && sameID.sameOutput(as: target) ? sameID : nil
        }
        if let path = target.location {
            return external.first { $0.controllable && $0.location == path && $0.sameOutput(as: target) }
        }
        guard target.unique else { return nil }
        return external.first { $0.unique && $0.controllable && $0.sameOutput(as: target) }
    }
}

/// Pure state machine. All observations come from new snapshots, never the switch or a saved on/off flag.
struct DisplayChange {
    enum Step: Equatable { case apply(UInt32), wait, success, failure }
    let target: Display
    let enable: Bool
    private var attempts: [UInt32] = []
    private var retryAt: TimeInterval = 0
    private var stable: (id: UInt32, since: TimeInterval)?
    private let timeout: TimeInterval = 10
    private var settlingTime: TimeInterval { enable ? 3 : 0.5 }

    init(target: Display, enable: Bool) {
        self.target = target
        self.enable = enable
    }

    mutating func next(_ snapshot: DisplaySnapshot?, at elapsed: TimeInterval) -> Step {
        guard !target.builtin, elapsed < timeout else { return .failure }
        if !enable && attempts.isEmpty {
            guard snapshot?.canDisable(target) == true else { return .failure }
            attempts.append(target.id)
            return .apply(target.id)
        }
        let current = snapshot?.current(target)
        if let current, current.active == enable, !enable || snapshot?.usable.contains(current.id) == true {
            if stable?.id != current.id { stable = (current.id, elapsed) }
            if let stable, elapsed - stable.since >= settlingTime { return .success }
            return .wait
        }
        stable = nil
        guard enable, let current, !current.active, elapsed >= retryAt,
              elapsed + settlingTime < timeout, attempts.count < 3 else { return .wait }
        let ids = [current.id] + (target.unique ? current.alternatives : [])
        let id = ids.first { !attempts.contains($0) } ?? current.id
        attempts.append(id)
        retryAt = elapsed + 2
        return .apply(id)
    }
}
