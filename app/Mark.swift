import AppKit

/// The CopyTrain mark (the front of a train) on a 100x100 grid, y pointing
/// down. Shared by the menu bar icon and the app icon.
func markPath() -> NSBezierPath {
    let path = NSBezierPath()
    func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
        path.move(to: NSPoint(x: x1, y: y1))
        path.line(to: NSPoint(x: x2, y: y2))
    }
    path.appendRoundedRect(NSRect(x: 24, y: 19, width: 52, height: 62), xRadius: 14, yRadius: 14)
    line(24, 51, 76, 51)       // window sill
    line(36, 67, 36.1, 67)     // headlights: round caps make dots
    line(64, 67, 64.1, 67)
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    return path
}

/// Monochrome, so macOS colours it to match the other menu bar icons.
func menuBarIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
        let transform = NSAffineTransform()
        transform.translateX(by: -1.8, yBy: -1.8)
        transform.scale(by: rect.width * 1.2 / 100)
        transform.concat()
        let path = markPath()
        path.lineWidth = 7.5
        NSColor.black.setStroke()
        path.stroke()
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "CopyTrain"
    return image
}
