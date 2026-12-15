// ScreenNest app and documentation icons. Run from the repository root.
// All artwork uses vector paths, independent of the menu bar symbol.
import AppKit

let output = URL(fileURLWithPath: "Resources/AppIcon.icns")

func drawScreenNest() {
    let outer = NSRect(x: 218, y: 356, width: 588, height: 426)
    let frame = NSBezierPath(roundedRect: outer, xRadius: 83, yRadius: 83)
    NSColor.white.setFill()
    frame.fill()
    let glass = outer.insetBy(dx: 43, dy: 43)
    let panel = NSBezierPath(roundedRect: glass, xRadius: 46, yRadius: 46)
    NSGradient(starting: NSColor(srgbRed: 0.03, green: 0.22, blue: 0.30, alpha: 1),
               ending: NSColor(srgbRed: 0.05, green: 0.45, blue: 0.50, alpha: 1))!
        .draw(in: panel, angle: -90)
    NSGraphicsContext.saveGraphicsState()
    panel.addClip()
    NSColor(srgbRed: 1, green: 0.79, blue: 0.34, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 413, y: 453, width: 198, height: 198)).fill()
    let hills = NSBezierPath()
    hills.move(to: NSPoint(x: 245, y: 556))
    hills.curve(to: NSPoint(x: 780, y: 556), controlPoint1: NSPoint(x: 445, y: 390),
                controlPoint2: NSPoint(x: 583, y: 390))
    hills.line(to: NSPoint(x: 780, y: 365))
    hills.line(to: NSPoint(x: 245, y: 365))
    hills.close()
    NSColor(srgbRed: 0.28, green: 0.86, blue: 0.77, alpha: 1).setFill()
    hills.fill()
    NSGraphicsContext.restoreGraphicsState()
    let cradle = NSBezierPath()
    cradle.move(to: NSPoint(x: 275, y: 306))
    cradle.curve(to: NSPoint(x: 749, y: 306), controlPoint1: NSPoint(x: 415, y: 207),
                 controlPoint2: NSPoint(x: 609, y: 207))
    cradle.lineWidth = 44
    cradle.lineCapStyle = .round
    NSColor.white.setStroke()
    cradle.stroke()
}

func render(size: CGFloat) -> Data {
    let canvas = NSRect(x: 0, y: 0, width: size, height: size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = size / 1024

    // Fit the macOS icon grid on a 1024-point canvas.
    let body = canvas.insetBy(dx: 100 * s, dy: 100 * s)
    let shape = NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s)

    NSGraphicsContext.saveGraphicsState()
    let dropShadow = NSShadow()
    dropShadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    dropShadow.shadowOffset = NSSize(width: 0, height: -10 * s)
    dropShadow.shadowBlurRadius = 20 * s
    dropShadow.set()
    NSColor.white.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(starting: NSColor(srgbRed: 0.04, green: 0.67, blue: 0.65, alpha: 1),
               ending: NSColor(srgbRed: 0.015, green: 0.24, blue: 0.38, alpha: 1))!
        .draw(in: shape, angle: -90)

    let context = NSGraphicsContext.current!.cgContext
    context.saveGState()
    context.scaleBy(x: s, y: s)
    drawScreenNest()
    context.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("ScreenNest-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

for base in [16, 32, 128, 256, 512] {
    try render(size: CGFloat(base)).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(size: CGFloat(base * 2)).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try render(size: 1024).write(to: output.deletingPathExtension().appendingPathExtension("png"))

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { exit(iconutil.terminationStatus) }
try render(size: 256).write(to: URL(fileURLWithPath: "docs/assets/icon.png"))
try render(size: 64).write(to: URL(fileURLWithPath: "docs/assets/favicon.png"))
print("Generated ScreenNest icons")
