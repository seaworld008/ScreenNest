import AppKit

/// Menü pencereleri hiçbir zaman "key" olmadığı için NSSwitch orada hep pasif (gri) çizilir.
/// Bu yüzden açıkken yeşil görünen kendi anahtarımızı çiziyoruz.
final class ToggleSwitch: NSControl {
    var state: NSControl.StateValue = .off {
        didSet {
            needsDisplay = true
            setAccessibilityValue(NSNumber(value: state == .on))
        }
    }
    override var isEnabled: Bool { didSet { needsDisplay = true } }

    override var intrinsicContentSize: NSSize { NSSize(width: 42, height: 24) }
    // Menünün buzlu arka planı rengi soldurmasın.
    override var allowsVibrancy: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let isOn = state == .on
        let track = bounds.insetBy(dx: 1, dy: 1)
        let trackPath = NSBezierPath(roundedRect: track, xRadius: track.height / 2, yRadius: track.height / 2)
        (isOn ? NSColor.systemGreen : NSColor.tertiaryLabelColor).setFill()
        trackPath.fill()

        let knobSize = track.height - 4
        let knobX = isOn ? track.maxX - knobSize - 2 : track.minX + 2
        let knob = NSRect(x: knobX, y: track.minY + 2, width: knobSize, height: knobSize)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
        shadow.shadowOffset = NSSize(width: 0, height: -0.5)
        shadow.shadowBlurRadius = 1.5
        shadow.set()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: knob).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        guard isEnabled, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        _ = accessibilityPerformPress()
    }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        state = state == .on ? .off : .on
        return sendAction(action, to: target)
    }
}


func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }

/// NSSlider runs its native mouse tracking loop inside mouseDown. Keep
/// continuous actions local until that loop finishes, even during a pause.
final class BrightnessSlider: NSSlider {
    private(set) var trackingBrightness = false
    var trackingBegan: (() -> Void)?
    var trackingEnded: ((Bool) -> Void)?

    override func mouseDown(with event: NSEvent) {
        trackBrightness { super.mouseDown(with: event) }
    }

    func trackBrightness(_ track: () -> Void) {
        guard isEnabled, !trackingBrightness else { return }
        let host = window
        let initial = doubleValue
        trackingBrightness = true
        trackingBegan?()
        track()
        trackingBrightness = false
        let commit = isEnabled && window === host
        if !commit { doubleValue = initial }
        trackingEnded?(commit)
    }

    var percent: Int { min(100, max(1, Int(doubleValue.rounded()))) }
}

final class DisplayRowView: NSView {
    let display: Display
    let toggle = ToggleSwitch()
    let slider = BrightnessSlider(value: 0, minValue: 0, maxValue: 100, target: nil, action: nil)
    let level = NSTextField(labelWithString: "—")
    let preview = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    let note = NSTextField(labelWithString: "")
    var onChange: ((DisplayRowView) -> Void)?
    var onBrightness: ((Double) -> Void)?
    var onDragBegan: (() -> Void)?
    weak var brightnessMenu: NSMenu?
    var locked = false
    override var isFlipped: Bool { true }

    init(display: Display, number: Int?, summary: String?) {
        self.display = display
        let expanded = display.active
        super.init(frame: NSRect(x: 0, y: 0, width: 310, height: expanded ? 96 : 50))
        let icon = NSImageView(image: NSImage(systemSymbolName: display.builtin ? "laptopcomputer" : "display",
                                             accessibilityDescription: nil)!)
        icon.frame = NSRect(x: 15, y: 12, width: 22, height: 20)
        icon.contentTintColor = .secondaryLabelColor
        let title = (number.map { "\($0)  " } ?? "") + display.name
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.frame = NSRect(x: 44, y: 5, width: display.builtin ? 250 : 202, height: 18)
        label.lineBreakMode = .byTruncatingTail
        detail.stringValue = summary ?? ""
        detail.frame = NSRect(x: 44, y: 23, width: 210, height: 16)
        detail.font = .systemFont(ofSize: 11)
        detail.textColor = .secondaryLabelColor
        detail.lineBreakMode = .byTruncatingTail
        for control in [icon, label, detail] { addSubview(control) }
        if !display.builtin {
            toggle.frame = NSRect(x: 254, y: 10, width: 42, height: 24)
            toggle.setAccessibilityElement(true)
            toggle.setAccessibilityRole(.checkBox)
            toggle.state = display.active ? .on : .off
            toggle.target = self
            toggle.action = #selector(switchChanged)
            toggle.setAccessibilityLabel(title)
            addSubview(toggle)
        }
        guard expanded else { return }
        let sun = NSImageView(image: NSImage(systemSymbolName: "sun.max", accessibilityDescription: nil)!)
        sun.frame = NSRect(x: 16, y: 49, width: 18, height: 18)
        sun.contentTintColor = .secondaryLabelColor
        slider.frame = NSRect(x: 42, y: 46, width: 205, height: 24)
        slider.target = self
        slider.action = #selector(sliderChanged)
        slider.isContinuous = true
        var previousNote = ""
        slider.trackingBegan = { [weak self] in
            guard let self else { return }
            self.onDragBegan?()
            previousNote = self.note.stringValue
            self.note.stringValue = L("Release to apply")
            self.note.toolTip = nil
            self.detail.stringValue = ""
            self.showPreview()
        }
        slider.trackingEnded = { [weak self] commit in
            guard let self else { return }
            self.preview.isHidden = true
            self.detail.stringValue = summary ?? ""
            if commit { self.commitBrightness() }
            else {
                self.note.stringValue = previousNote
                self.note.toolTip = previousNote
                self.level.stringValue = "\(self.slider.percent)%"
            }
        }
        slider.isEnabled = false
        slider.setAccessibilityLabel("\(title) \(L("Brightness"))")
        level.frame = NSRect(x: 248, y: 50, width: 48, height: 18)
        level.alignment = .right
        level.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        note.frame = NSRect(x: 44, y: 72, width: 252, height: 18)
        note.font = .systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor
        note.lineBreakMode = .byTruncatingTail
        preview.frame = NSRect(x: 0, y: 23, width: 46, height: 19)
        preview.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        preview.alignment = .center
        preview.textColor = .white
        preview.wantsLayer = true
        preview.layer?.backgroundColor = NSColor(srgbRed: 0.02, green: 0.36, blue: 0.38, alpha: 1).cgColor
        preview.layer?.cornerRadius = 9
        preview.layer?.masksToBounds = true
        preview.isHidden = true
        for control in [sun, slider, level, note, preview] { addSubview(control) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func render(_ result: BrightnessResult?, saved: Double?) {
        guard !slider.trackingBrightness else { return }
        slider.isEnabled = !locked && (result?.value != nil || result == .unconfirmed)
        if let value = result?.value {
            slider.doubleValue = value * 100
            level.stringValue = "\(Int((value * 100).rounded()))%"
        } else { level.stringValue = "—" }
        switch result {
        case nil: note.stringValue = L("Reading brightness…")
        case .unavailable: note.stringValue = L("Hardware brightness unavailable")
        case .unconfirmed: note.stringValue = L("Brightness change not confirmed")
        case .hardwareSaveFailed: note.stringValue = L("Saved in ScreenNest only")
        case .available:
            note.stringValue = saved.map { String(format: L("Remembered %d%%"), Int(($0 * 100).rounded())) }
                ?? L("Adjust to remember brightness")
        }
        note.toolTip = note.stringValue
    }

    @objc private func switchChanged() { onChange?(self) }
    @objc private func sliderChanged() {
        if slider.trackingBrightness { showPreview() }
        else { commitBrightness() } // Keyboard and accessibility actions.
    }

    private func showPreview() {
        let cell = slider.cell as? NSSliderCell
        let knob = cell?.knobRect(flipped: slider.isFlipped) ?? .zero
        let x = knob.isEmpty ? slider.frame.midX : convert(knob, from: slider).midX
        let left = min(slider.frame.maxX - preview.frame.width,
                       max(slider.frame.minX, x - preview.frame.width / 2))
        // Implicit layer animations would make the bubble trail the pointer.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.frame.origin.x = left.rounded()
        preview.stringValue = "\(slider.percent)%"
        level.stringValue = preview.stringValue
        preview.isHidden = false
        CATransaction.commit()
    }

    private func commitBrightness() {
        let percent = slider.percent
        slider.integerValue = percent
        level.stringValue = "\(percent)%"
        note.stringValue = L("Checking display…")
        onBrightness?(Double(percent) / 100)
    }
}

final class ActionItem: NSMenuItem {
    private let perform: () -> Void

    init(_ title: String, enabled: Bool = true, checked: Bool = false, perform: @escaping () -> Void) {
        self.perform = perform
        super.init(title: title, action: #selector(invoke), keyEquivalent: "")
        target = self
        isEnabled = enabled
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) { fatalError() }
    @objc private func invoke() { perform() }
}

extension NSMenu {
    func section(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        addItem(item)
    }

    func group(_ title: String, enabled: Bool = true) -> NSMenu {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: title)
        submenu.autoenablesItems = false
        item.submenu = submenu
        item.isEnabled = enabled
        addItem(item)
        return submenu
    }
}
