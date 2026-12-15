import AppKit

struct BrightnessStore {
    let defaults: UserDefaults

    func value(for key: String) -> Double? {
        guard let number = defaults.object(forKey: "brightness.v1." + key) as? NSNumber,
              number.doubleValue > 0, number.doubleValue <= 1 else { return nil }
        return number.doubleValue
    }

    func remember(_ level: Double, for key: String) {
        guard level > 0, level <= 1 else { return }
        defaults.set(level, forKey: "brightness.v1." + key)
    }

    func forget(_ key: String) {
        defaults.removeObject(forKey: "brightness.v1." + key)
        defaults.removeObject(forKey: "saveMonitor.v1." + key)
    }

    func savesHardware(_ key: String) -> Bool { defaults.bool(forKey: "saveMonitor.v1." + key) }
    func setHardwareSave(_ enabled: Bool, for key: String) {
        defaults.set(enabled, forKey: "saveMonitor.v1." + key)
    }
}

enum BrightnessAction: Equatable {
    case read, remember, set(Double), restore(Double)

    var deliberate: Bool {
        switch self {
        case .remember, .set: return true
        default: return false
        }
    }
}

enum BrightnessResult: Equatable {
    case available(Double, canSave: Bool)
    case unavailable, unconfirmed, hardwareSaveFailed(Double)

    var value: Double? {
        switch self {
        case .available(let value, _), .hardwareSaveFailed(let value): return value
        default: return nil
        }
    }

    var canSave: Bool {
        switch self {
        case .available(_, let supported): return supported
        case .hardwareSaveFailed: return true
        default: return false
        }
    }
}

final class BrightnessManager {
    struct ModeBrightness {
        let screen: Display
        let key: String
        let level: Double
        fileprivate let revision: UInt64
    }

    typealias Factory = (Display) -> BrightnessProvider?
    let store: BrightnessStore
    private let factory: Factory
    private let queue = OperationQueue()
    private var connected: [String: Display] = [:]
    private var requests: [String: BlockOperation] = [:]
    private var revisions: [String: UInt64] = [:]
    private var userRequests = Set<String>()
    private var settling: [String: Timer] = [:]
    private let recheckDelay: TimeInterval
    private(set) var readings: [String: BrightnessResult] = [:]
    var onChange: ((String, BrightnessResult) -> Void)?

    init(defaults: UserDefaults = .standard, recheckDelay: TimeInterval = 4,
         factory: @escaping Factory = BrightnessManager.provider) {
        store = BrightnessStore(defaults: defaults)
        self.factory = factory
        self.recheckDelay = recheckDelay
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
    }

    static func provider(_ display: Display) -> BrightnessProvider? {
        if display.builtin || display.monitor.vendor == 0x610 {
            return NativeBrightnessProvider(display: display)
        }
        return DDCBrightnessProvider(display: display)
    }

    // Call on the main thread. Reconfiguration notifications also fire for
    // resolution changes. Only newly active outputs (or a wake) need restoring.
    func reconcile(_ screens: [Display], wake: Bool = false) {
        let groups = Dictionary(grouping: screens.filter { $0.active && $0.identity != nil }) { $0.identity!.key }
        let next = groups.compactMapValues { $0.count == 1 ? $0.first : nil }
        for (key, previous) in connected {
            if next[key]?.id != previous.id || next[key]?.identity != previous.identity ||
                (wake && !userRequests.contains(key)) {
                cancel(key)
                readings[key] = nil
            }
        }
        let old = connected
        connected = next
        for (key, screen) in next {
            guard wake || old[key]?.id != screen.id || old[key]?.identity != screen.identity,
                  let saved = store.value(for: key) else { continue }
            guard !userRequests.contains(key) else { continue }
            restore(ModeBrightness(screen: screen, key: key, level: saved, revision: revisions[key, default: 0]))
        }
    }

    func disconnected(_ id: UInt32) {
        for key in connected.filter({ $0.value.id == id }).keys {
            cancel(key)
            readings[key] = nil
            connected[key] = nil
        }
    }

    // A mode transaction is not a disconnect. Wait for an in-flight slider
    // commit, then sample the hardware before changing the link. A level
    // changed outside ScreenNest must not be replaced by a stale preference.
    func prepareModeChange(_ screen: Display, completion: @escaping (ModeBrightness?) -> Void) {
        guard !screen.builtin, let identity = screen.identity else { completion(nil); return }
        let key = identity.key
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        func prepare() {
            if userRequests.contains(key), ProcessInfo.processInfo.systemUptime < deadline {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { prepare() }
                return
            }
            guard !userRequests.contains(key), connected[key]?.id == screen.id,
                  connected[key]?.identity == identity else { completion(nil); return }
            cancel(key)
            guard let level = store.value(for: key) else { completion(nil); return }
            let plan = ModeBrightness(screen: screen, key: key, level: level, revision: revisions[key, default: 0])
            queue.addOperation { [factory] in
                let actual = factory(screen)?.read()
                DispatchQueue.main.async {
                    guard let actual, abs(actual - level) < 0.001, self.isCurrent(plan) else {
                        completion(nil)
                        return
                    }
                    completion(plan)
                }
            }
        }
        prepare()
    }

    private func isCurrent(_ plan: ModeBrightness) -> Bool {
        let key = plan.key
        return !userRequests.contains(key) && revisions[key, default: 0] == plan.revision &&
            connected[key]?.id == plan.screen.id && connected[key]?.identity == plan.screen.identity &&
            store.value(for: key) == plan.level
    }

    // The monitor can reload its preset several seconds after renegotiation.
    // Preview, commit and rollback all use the same per-display intent.
    func restore(_ plan: ModeBrightness) {
        guard isCurrent(plan) else { return }
        let key = plan.key
        request(plan.screen, .restore(plan.level), automatic: true)
        guard !plan.screen.builtin else { return }
        let check = Timer(timeInterval: recheckDelay, repeats: false) { [weak self] timer in
            guard let self, self.settling[key] === timer else { return }
            self.settling[key] = nil
            guard self.isCurrent(plan) else { return }
            self.request(plan.screen, .restore(plan.level), automatic: true)
        }
        settling[key] = check
        // A mode confirmation runs a nested modal loop for up to 15 seconds.
        RunLoop.main.add(check, forMode: .common)
        RunLoop.main.add(check, forMode: .modalPanel)
    }

    private func cancel(_ key: String, invalidate: Bool = true) {
        if invalidate { revisions[key, default: 0] &+= 1 }
        userRequests.remove(key)
        settling.removeValue(forKey: key)?.invalidate()
        requests.removeValue(forKey: key)?.cancel()
    }

    func forget(_ key: String) {
        cancel(key)
        store.forget(key)
    }

    func beginDrag(_ screen: Display) {
        guard let identity = screen.identity, connected[identity.key]?.id == screen.id,
              connected[identity.key]?.identity == identity else { return }
        // A scheduled automatic restore must not run while the user is aiming.
        if !userRequests.contains(identity.key) { cancel(identity.key) }
    }

    func request(_ screen: Display, _ action: BrightnessAction, automatic: Bool = false) {
        guard let identity = screen.identity, let current = connected[identity.key],
              current.id == screen.id, current.identity == identity else { return }
        let key = identity.key
        if action == .read && requests[key] != nil { return }
        if case .restore(let value) = action {
            guard store.value(for: key) == value, !userRequests.contains(key) else { return }
        }
        if action != .read {
            cancel(key, invalidate: !automatic)
            if !automatic { userRequests.insert(key) }
        }
        let operation = BlockOperation()
        requests[key] = operation
        let save = action.deliberate && store.savesHardware(key)
        operation.addExecutionBlock { [weak self, weak operation, factory, store] in
            guard let operation else { return }
            var result = BrightnessResult.unavailable
            // A newly awakened monitor can publish a mode before its DDC channel is ready.
            let delays: [UInt32]
            if case .restore = action { delays = [0, 400_000, 900_000] } else { delays = [0] }
            for delay in delays {
                if delay > 0 { usleep(delay) }
                guard !operation.isCancelled else { return }
                guard let device = factory(screen) else { continue }
                result = Self.execute(action, device: device, save: save, cancelled: {
                    if operation.isCancelled { return true }
                    if case .restore(let level) = action { return store.value(for: key) != level }
                    return false
                }, stillAllowsSave: { store.savesHardware(key) })
                if result != .unavailable { break }
            }
            let completed = result
            DispatchQueue.main.async { [weak self] in
                guard let self, self.requests[key] === operation, !operation.isCancelled else { return }
                self.requests[key] = nil
                self.userRequests.remove(key)
                if action.deliberate, let value = completed.value { self.store.remember(value, for: key) }
                self.readings[key] = completed
                self.onChange?(key, completed)
            }
        }
        // Coalesce keyboard repeats and rapid successive changes before touching the bus.
        if case .set = action {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self, weak operation] in
                guard let operation, !operation.isCancelled else { return }
                self?.queue.addOperation(operation)
            }
        } else { queue.addOperation(operation) }
    }

    static func execute(_ action: BrightnessAction, device: BrightnessProvider, save: Bool,
                        cancelled: () -> Bool, stillAllowsSave: () -> Bool = { true }) -> BrightnessResult {
        guard let before = device.read(), (0...1).contains(before), !cancelled() else { return .unavailable }
        var confirmed = before
        switch action {
        case .set(let level), .restore(let level):
            guard level > 0, level <= 1 else { return .unconfirmed }
            if abs(before - level) > 0.001 {
                guard !cancelled(), device.write(level) else { return .unconfirmed }
                usleep(100_000)
                guard !cancelled(), let after = device.read(), abs(after - level) <= 0.015 else { return .unconfirmed }
                confirmed = after
            }
        case .read, .remember: break
        }
        guard !action.deliberate || confirmed > 0 else { return .unconfirmed }
        if save && action.deliberate && device.supportsSave && !cancelled() && stillAllowsSave() && !device.saveSettings() {
            return .hardwareSaveFailed(confirmed)
        }
        return .available(confirmed, canSave: device.supportsSave)
    }
}
