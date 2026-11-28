import AppKit

// All three surfaces use the same generated, transparent stretch silhouette.
let source = NSImage(contentsOfFile: CommandLine.arguments[1])!
let iconset = URL(fileURLWithPath: CommandLine.arguments[2])
let resources = URL(fileURLWithPath: CommandLine.arguments[3])
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(pixels: Int, url: URL, appIcon: Bool) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    context.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let canvas = NSRect(x: 0, y: 0, width: 1024, height: 1024)
    if appIcon {
        let tile = canvas.insetBy(dx: 96, dy: 96)
        NSColor(srgbRed: 146/255, green: 71/255, blue: 47/255, alpha: 1).setFill()
        NSBezierPath(roundedRect: tile, xRadius: 180, yRadius: 180).fill()
        source.draw(in: tile.insetBy(dx: 108, dy: 108))
    } else {
        source.draw(in: canvas)
        NSColor.black.setFill()
        canvas.fill(using: .sourceAtop)
    }
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

for scale in [1, 2] {
    let suffix = scale == 2 ? "@2x" : ""
    for size in [16, 32, 128, 256, 512] {
        let name = "icon_\(size)x\(size)\(suffix).png"
        try render(pixels: size * scale, url: iconset.appendingPathComponent(name), appIcon: true)
    }
    for (name, size) in [("MenuStretch", 18), ("ReminderStretch", 32)] {
        try render(pixels: size * scale, url: resources.appendingPathComponent("\(name)\(suffix).png"), appIcon: false)
    }
}
