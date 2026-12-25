import AppKit

/// Brindle's own mark: tapered streaks, like a brindle coat. Also used by tools/make-icon.swift.
enum Mark {
    /// One streak, pointed at both ends.
    static func streak(_ a: NSPoint, _ b: NSPoint, width: CGFloat, bow: CGFloat = 0) -> NSBezierPath {
        let length = max(hypot(b.x - a.x, b.y - a.y), 0.001)
        let nx = -(b.y - a.y) / length, ny = (b.x - a.x) / length
        func side(_ t: CGFloat, _ off: CGFloat) -> NSPoint {
            NSPoint(x: a.x + (b.x - a.x) * t + nx * off, y: a.y + (b.y - a.y) * t + ny * off)
        }
        let path = NSBezierPath()
        path.move(to: a)
        path.curve(to: b, controlPoint1: side(0.3, bow + width * 0.67), controlPoint2: side(0.7, bow + width * 0.67))
        path.curve(to: a, controlPoint1: side(0.7, bow - width * 0.67), controlPoint2: side(0.3, bow - width * 0.67))
        path.close()
        return path
    }

    static func menuBar() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let pad = NSBezierPath(roundedRect: NSRect(x: 1.25, y: 2.75, width: 15.5, height: 12.5), xRadius: 3.5, yRadius: 3.5)
            pad.lineWidth = 1.4
            pad.stroke()
            for (x, low, high) in [(4.2, 5.0, 11.4), (7.4, 5.2, 13.0), (10.8, 6.6, 12.8)] as [(CGFloat, CGFloat, CGFloat)] {
                streak(NSPoint(x: x, y: low), NSPoint(x: x + 2.6, y: high), width: 2.3).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
