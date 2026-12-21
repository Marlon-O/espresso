// Draws the app icon and writes the PNG sizes iconutil needs.
// Usage: swift scripts/make-icon.swift <folder.iconset>
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

/// Coordinates are for a 1024-point canvas with the origin at the bottom left.
func draw() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: color(0x6B3E26), ending: color(0x2B1610))!.draw(in: tile, angle: -90)

    let cream = color(0xFFF4E3)
    cream.setStroke()
    let handle = NSBezierPath(ovalIn: NSRect(x: 610, y: 400, width: 170, height: 170))
    handle.lineWidth = 44
    handle.stroke()

    cream.setFill()
    let cup = NSBezierPath()
    cup.move(to: NSPoint(x: 290, y: 610))
    cup.curve(to: NSPoint(x: 420, y: 320), controlPoint1: NSPoint(x: 290, y: 450), controlPoint2: NSPoint(x: 330, y: 320))
    cup.line(to: NSPoint(x: 560, y: 320))
    cup.curve(to: NSPoint(x: 690, y: 610), controlPoint1: NSPoint(x: 650, y: 320), controlPoint2: NSPoint(x: 690, y: 450))
    cup.close()
    cup.fill()
    NSBezierPath(ovalIn: NSRect(x: 290, y: 560, width: 400, height: 100)).fill()
    NSBezierPath(roundedRect: NSRect(x: 250, y: 236, width: 480, height: 44), xRadius: 22, yRadius: 22).fill()

    color(0xC9803F).setFill() // crema
    NSBezierPath(ovalIn: NSRect(x: 322, y: 578, width: 336, height: 64)).fill()

    color(0xE8B98A).setStroke() // steam
    for x in [420.0, 550.0] {
        let steam = NSBezierPath()
        steam.move(to: NSPoint(x: x, y: 700))
        steam.curve(to: NSPoint(x: x, y: 830), controlPoint1: NSPoint(x: x - 50, y: 745), controlPoint2: NSPoint(x: x + 50, y: 785))
        steam.lineWidth = 30
        steam.lineCapStyle = .round
        steam.stroke()
    }
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let transform = NSAffineTransform()
        transform.scale(by: CGFloat(pixels) / 1024)
        transform.concat()
        draw()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
