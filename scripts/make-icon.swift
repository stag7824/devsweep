// Renders the DevSweep app icon.
// Usage: swift scripts/make-icon.swift Resources/AppIcon.icns
import AppKit

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/AppIcon.icns"

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Four-pointed sparkle centred on `c`.
func sparkle(_ c: CGPoint, _ r: CGFloat) -> NSBezierPath {
    let p = NSBezierPath()
    let k = r * 0.22
    p.move(to: CGPoint(x: c.x, y: c.y + r))
    p.curve(to: CGPoint(x: c.x + r, y: c.y), controlPoint1: CGPoint(x: c.x + k, y: c.y + k), controlPoint2: CGPoint(x: c.x + k, y: c.y + k))
    p.curve(to: CGPoint(x: c.x, y: c.y - r), controlPoint1: CGPoint(x: c.x + k, y: c.y - k), controlPoint2: CGPoint(x: c.x + k, y: c.y - k))
    p.curve(to: CGPoint(x: c.x - r, y: c.y), controlPoint1: CGPoint(x: c.x - k, y: c.y - k), controlPoint2: CGPoint(x: c.x - k, y: c.y - k))
    p.curve(to: CGPoint(x: c.x, y: c.y + r), controlPoint1: CGPoint(x: c.x - k, y: c.y + k), controlPoint2: CGPoint(x: c.x - k, y: c.y + k))
    p.close()
    return p
}

/// Draws the icon on a 1024-point canvas (scaled to `size`).
func render(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

    // macOS icon grid: 824pt body centred on 1024, continuous-corner squircle.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: body, xRadius: 186, yRadius: 186)

    // Drop shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: color(0x000000, 0.35).cgColor)
    color(0x2B3A8F).setFill()
    shape.fill()
    ctx.restoreGState()

    // Background gradient.
    ctx.saveGState()
    shape.addClip()
    NSGradient(colors: [color(0x5B8CFF), color(0x6D5BF6), color(0x8E3FD9)], atLocations: [0, 0.55, 1], colorSpace: .sRGB)!
        .draw(in: body, angle: -60)
    // Soft top light.
    NSGradient(colors: [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)])!
        .draw(in: CGRect(x: 100, y: 520, width: 824, height: 404), angle: -90)
    ctx.restoreGState()

    // Storage layers: two solid bars, the top one breaking into particles.
    let barX: CGFloat = 250, barW: CGFloat = 524, barH: CGFloat = 112, radius: CGFloat = 40

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: color(0x1B1060, 0.35).cgColor)
    color(0xFFFFFF, 0.96).setFill()
    NSBezierPath(roundedRect: CGRect(x: barX, y: 250, width: barW, height: barH), xRadius: radius, yRadius: radius).fill()
    color(0xFFFFFF, 0.82).setFill()
    NSBezierPath(roundedRect: CGRect(x: barX, y: 392, width: barW, height: barH), xRadius: radius, yRadius: radius).fill()

    // Top bar: left part intact, right part dissolving.
    color(0xFFFFFF, 0.62).setFill()
    NSBezierPath(roundedRect: CGRect(x: barX, y: 534, width: 250, height: barH), xRadius: radius, yRadius: radius).fill()
    ctx.restoreGState()

    // Particles drifting up and to the right, shrinking and fading.
    let particles: [(x: CGFloat, y: CGFloat, s: CGFloat, a: CGFloat)] = [
        (532, 556, 68, 0.58), (618, 572, 54, 0.50), (566, 652, 46, 0.46),
        (690, 620, 42, 0.42), (648, 704, 34, 0.36), (742, 690, 28, 0.30),
        (712, 762, 22, 0.26), (604, 760, 20, 0.24),
    ]
    for p in particles {
        color(0xFFFFFF, p.a).setFill()
        NSBezierPath(roundedRect: CGRect(x: p.x, y: p.y, width: p.s, height: p.s), xRadius: p.s * 0.3, yRadius: p.s * 0.3).fill()
    }

    // Sparkles.
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 24, color: color(0xFFFFFF, 0.8).cgColor)
    color(0xFFFFFF).setFill()
    sparkle(CGPoint(x: 352, y: 742), 86).fill()
    color(0xFFFFFF, 0.9).setFill()
    sparkle(CGPoint(x: 464, y: 818), 38).fill()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let png = render(size: base * scale).representation(using: .png, properties: [:])!
        try png.write(to: iconset.appendingPathComponent(name))
    }
}
// Full-size preview for the README.
let previewURL = URL(fileURLWithPath: output).deletingLastPathComponent().appendingPathComponent("AppIcon.png")
try fm.createDirectory(at: previewURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try render(size: 1024).representation(using: .png, properties: [:])!.write(to: previewURL)

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", output]
try task.run()
task.waitUntilExit()
try? fm.removeItem(at: iconset)
print(task.terminationStatus == 0 ? "Wrote \(output) and \(previewURL.path)" : "iconutil failed")
