import AppKit

enum StretchArtwork {
    static let menu = template(named: "MenuStretch", points: 18)
    static let reminder = template(named: "ReminderStretch", points: 32)

    private static func template(named name: String, points: CGFloat) -> NSImage {
        let size = NSSize(width: points, height: points)
        let image = NSImage(size: size)
        for suffix in ["", "@2x"] {
            guard let url = Bundle.main.url(forResource: name + suffix, withExtension: "png"),
                  let data = try? Data(contentsOf: url), let bitmap = NSBitmapImageRep(data: data) else { continue }
            bitmap.size = size
            image.addRepresentation(bitmap)
        }
        if image.representations.isEmpty,
           let fallback = NSImage(systemSymbolName: "figure.arms.open", accessibilityDescription: nil) {
            return fallback
        }
        image.isTemplate = true
        return image
    }
}
