// Draws the app icon and writes an .iconset folder: swift scripts/make-icon.swift <folder>
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func draw(_ s: CGFloat) {
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x * s, y: y * s, width: w * s, height: h * s), xRadius: r * s, yRadius: r * s)
    }
    NSGradient(starting: NSColor(red: 0.09, green: 0.42, blue: 0.40, alpha: 1), ending: NSColor(red: 0.04, green: 0.17, blue: 0.22, alpha: 1))!
        .draw(in: box(0.1, 0.1, 0.8, 0.8, 0.18), angle: -90)
    NSColor.white.withAlphaComponent(0.14).setFill()
    box(0.2, 0.28, 0.6, 0.44, 0.05).fill()
    NSColor.white.withAlphaComponent(0.55).setFill()
    box(0.225, 0.305, 0.05, 0.39, 0.02).fill()
    for i in 0..<3 { box(0.295 + CGFloat(i) * 0.14, 0.62, 0.13, 0.075, 0.02).fill() }
    NSColor(red: 1, green: 0.78, blue: 0.33, alpha: 1).setFill()
    box(0.725, 0.305, 0.05, 0.25, 0.02).fill()
    let stroke = NSBezierPath()
    stroke.move(to: NSPoint(x: 0.39 * s, y: 0.46 * s))
    stroke.line(to: NSPoint(x: 0.47 * s, y: 0.37 * s))
    stroke.line(to: NSPoint(x: 0.62 * s, y: 0.55 * s))
    stroke.lineWidth = 0.04 * s
    stroke.lineCapStyle = .round
    stroke.lineJoinStyle = .round
    NSColor(red: 1, green: 0.78, blue: 0.33, alpha: 1).setStroke()
    stroke.stroke()
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
        draw(CGFloat(pixels))
        try image.representation(using: .png, properties: [:])!
            .write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
    }
}
