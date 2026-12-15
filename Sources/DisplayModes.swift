import AppKit
import CoreGraphics

struct DisplayMode: Equatable {
    struct Size: Hashable {
        let width, height, pixelsWide, pixelsHigh: Int
        var title: String {
            let hidpi = pixelsWide > width && pixelsHigh > height
            return "\(width) × \(height)" + (hidpi ? " HiDPI" : "")
        }
    }
    let size: Size
    let hz: Double
    let id: Int32

    init(size: Size, hz: Double, id: Int32) {
        self.size = size
        self.hz = hz
        self.id = id
    }

    init(_ mode: CGDisplayMode) {
        self.init(size: Size(width: mode.width, height: mode.height, pixelsWide: mode.pixelWidth,
                             pixelsHigh: mode.pixelHeight), hz: mode.refreshRate, id: mode.ioDisplayModeID)
    }

    var rate: String {
        guard hz > 0 else { return NSLocalizedString("System default", comment: "Unspecified refresh rate") }
        return String(format: hz.rounded() == hz ? "%.0f Hz" : "%.2f Hz", hz)
    }
    var title: String { "\(size.title) · \(rate)" }
}

struct ModeChoices {
    let current: DisplayMode
    let resolutions: [DisplayMode]
    let rates: [DisplayMode]

    init(current: DisplayMode, modes: [DisplayMode]) {
        self.current = current
        let bySize = Dictionary(grouping: [current] + modes, by: \.size)
        resolutions = bySize.compactMap { size, group in
            if size == current.size { return current }
            return group.first { $0.hz == current.hz } ?? group.max { $0.hz < $1.hz }
        }.sorted {
            ($0.size.width, $0.size.height, $0.size.pixelsWide) > ($1.size.width, $1.size.height, $1.size.pixelsWide)
        }
        var seen = Set<Double>()
        rates = (bySize[current.size] ?? []).filter { seen.insert($0.hz).inserted }.sorted { $0.hz > $1.hz }
    }
}

enum ModeResult { case kept, reverted, failed, rollbackFailed }

struct ModePreview {
    let read: () -> DisplayMode?
    let apply: (DisplayMode, CGConfigureOption) -> Bool
    let confirm: () -> Bool

    func run(from previous: DisplayMode, to requested: DisplayMode, previewReady: () -> Void = {}) -> ModeResult {
        guard read() == previous else { return .failed }
        if previous == requested { return .kept }
        // Application scope first, so terminating the process also ends an unconfirmed preview.
        guard apply(requested, CGConfigureOption(rawValue: 0)) else { return .failed }
        if read() == requested {
            previewReady()
            if confirm(), read() == requested,
               apply(requested, .forSession), read() == requested { return .kept }
        }
        return apply(previous, .forSession) && read() == previous ? .reverted : .rollbackFailed
    }
}

final class DisplayModeManager {
    private(set) var busy = false

    private static func modes(_ id: UInt32) -> [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
        let raw = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
        return raw.filter { $0.isUsableForDesktopGUI() && $0.width > 1 && $0.height > 1 }
    }

    static func choices(_ display: Display) -> ModeChoices? {
        guard !display.builtin, display.active, display.identity != nil,
              CGDisplayIsInMirrorSet(display.id) == 0, let current = CGDisplayCopyDisplayMode(display.id) else { return nil }
        let modes = modes(display.id).map(DisplayMode.init)
        guard modes.contains(DisplayMode(current)) else { return nil }
        return ModeChoices(current: DisplayMode(current), modes: modes)
    }

    func change(_ display: Display, from old: DisplayMode, to new: DisplayMode, previewReady: () -> Void) -> ModeResult {
        guard !busy, !display.builtin, Hardware.stillActive(display),
              Self.choices(display)?.current == old else { return .failed }
        busy = true
        defer { busy = false }
        let preview = ModePreview(read: {
            guard Hardware.stillActive(display) else { return nil }
            return CGDisplayCopyDisplayMode(display.id).map(DisplayMode.init)
        }, apply: { mode, scope in
            let valid = mode == old ? Hardware.stillAttached(display) : Hardware.stillActive(display)
            guard valid, CGDisplayIsInMirrorSet(display.id) == 0,
                  let selected = Self.modes(display.id).first(where: { DisplayMode($0) == mode }) else { return false }
            var token: CGDisplayConfigRef?
            guard CGBeginDisplayConfiguration(&token) == .success, let token else { return false }
            guard CGConfigureDisplayWithDisplayMode(token, display.id, selected, nil) == .success else {
                CGCancelDisplayConfiguration(token)
                return false
            }
            return CGCompleteDisplayConfiguration(token, scope) == .success
        }, confirm: { Self.confirm(display, new) })
        return preview.run(from: old, to: new, previewReady: previewReady)
    }

    private static func confirm(_ display: Display, _ mode: DisplayMode) -> Bool {
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("Keep this display mode?", comment: "Preview confirmation")
        let revert = alert.addButton(withTitle: NSLocalizedString("Revert", comment: "Undo preview"))
        revert.keyEquivalent = "\u{1b}"
        let keep = alert.addButton(withTitle: NSLocalizedString("Keep", comment: "Accept preview"))
        keep.keyEquivalent = "\r"
        let format = NSLocalizedString("Reverting in %d seconds", comment: "Mode countdown")
        alert.informativeText = "\(display.name)\n\(mode.title)"
        let deadline = ProcessInfo.processInfo.systemUptime + 15
        let timer = Timer(timeInterval: 0.25, repeats: true) { timer in
            let seconds = Int(ceil(deadline - ProcessInfo.processInfo.systemUptime))
            if seconds <= 0 || CGDisplayIsActive(display.id) == 0 {
                timer.invalidate()
                NSApp.abortModal()
            } else {
                revert.title = String(format: format, seconds)
            }
        }
        revert.title = String(format: format, 15)
        RunLoop.main.add(timer, forMode: .modalPanel)
        defer { timer.invalidate() }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn && ProcessInfo.processInfo.systemUptime < deadline
    }
}
