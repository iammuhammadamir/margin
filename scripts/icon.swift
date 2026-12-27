import AppKit

let dst = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
func color(_ value: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: 1)
}
func tile(_ rect: NSRect, _ radius: CGFloat, _ top: Int, _ bottom: Int, shadow: Bool = false) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    if shadow {
        NSGraphicsContext.saveGraphicsState()
        let s = NSShadow()
        s.shadowColor = NSColor.black.withAlphaComponent(0.26)
        s.shadowOffset = NSSize(width: 0, height: -14)
        s.shadowBlurRadius = 25
        s.set()
        color(bottom).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGradient(starting: color(top), ending: color(bottom))!.draw(in: path, angle: -90)
}
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
        let ratio = CGFloat(n) / 1024
        NSGraphicsContext.current?.cgContext.scaleBy(x: ratio, y: ratio)
        tile(NSRect(x: 100, y: 100, width: 824, height: 824), 185, 0x3C897E, 0x12483D, shadow: true)
        for (i,c) in [0xEC9667,0xB39ADB,0x77B6F1].enumerated() {
            tile(NSRect(x: 650, y: 600 - i * 144, width: 164, height: 115), 30, c, c)
        }
        tile(NSRect(x: 227, y: 202, width: 519, height: 606), 64, 0xFFFDF4, 0xEFDFBF, shadow: true)
        tile(NSRect(x: 227, y: 224, width: 519, height: 597), 64, 0xFFFEF8, 0xFFF8E6)
        tile(NSRect(x: 301, y: 224, width: 24, height: 597), 0, 0xDDCCAC, 0xE1D6BF)
        for (i,w) in [267,267,172].enumerated() {
            tile(NSRect(x: 391, y: 642 - i * 94, width: w, height: 32), 16, 0x34796D, 0x34796D)
        }
        NSGraphicsContext.restoreGraphicsState()
        let filename = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: dst.appendingPathComponent(filename))
    }
}
