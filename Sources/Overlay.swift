import AppKit

/// Everything the picture shows at one moment.
struct PadPicture {
    var layout = PadLayout()
    var buttons = ButtonChoices()
    var shapes = ShapeChoices()
    var zone: Zone?
    var finger: Finger?
    var line: [Spot] = []
    var preview: Shape?
    var brightness: Double?
    var volume: Double?
    var recording = false
    var palette = Palette.amber
}

/// The on-screen picture of the pad. It never takes clicks or focus.
@MainActor
final class Overlay {
    private let view = PadView(frame: NSRect(x: 0, y: 0, width: 440, height: 290))
    private let panel: NSPanel

    init() {
        panel = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        let glass = NSVisualEffectView(frame: view.frame)
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.appearance = NSAppearance(named: .vibrantDark)
        glass.wantsLayer = true
        glass.layer?.cornerRadius = PadView.corner
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        glass.addSubview(view)
        panel.contentView = glass
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    func show() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: area.midX - view.frame.width / 2, y: area.minY + 28))
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }
    }
    /// At once, with no fade, so it is never caught in a screenshot.
    func hide() { panel.orderOut(nil) }

    func update(_ picture: PadPicture) {
        view.picture = picture
        view.needsDisplay = true
    }
}

final class PadView: NSView {
    static let corner: CGFloat = 26
    var picture = PadPicture()

    private let gap: CGFloat = 7
    private var bright: NSColor { color(picture.palette.bright) }
    private func color(_ c: RGB) -> NSColor { NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1) }
    /// From deep at 0 to bright at 1.
    private func shade(_ t: Double) -> NSColor {
        let a = picture.palette.deep, b = picture.palette.bright
        return color(RGB(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t))
    }

    override func draw(_ dirtyRect: NSRect) {
        color(Palette.ground).withAlphaComponent(0.80).setFill()
        bounds.fill()
        let rim = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: Self.corner, yRadius: Self.corner)
        NSColor(white: 1, alpha: 0.13).setStroke()
        rim.stroke()

        let area = bounds.insetBy(dx: 14, dy: 14)
        let topHeight = area.height * CGFloat(picture.layout.top) - gap / 2
        let bodyHeight = area.height - topHeight - gap
        let edge = area.width * CGFloat(picture.layout.edge)
        let count = picture.layout.buttons

        let width = (area.width - gap * CGFloat(count - 1)) / CGFloat(count)
        for index in 0..<count {
            button(index, NSRect(x: area.minX + CGFloat(index) * (width + gap), y: area.maxY - topHeight,
                                 width: width, height: topHeight))
        }
        slider(NSRect(x: area.minX, y: area.minY, width: edge, height: bodyHeight),
               level: picture.brightness, icon: "sun.max.fill", on: picture.zone == .slider(.left), lean: 1)
        slider(NSRect(x: area.maxX - edge, y: area.minY, width: edge, height: bodyHeight),
               level: picture.volume, icon: "speaker.wave.2.fill", on: picture.zone == .slider(.right), lean: -1)

        let middle = NSRect(x: area.minX + edge + gap, y: area.minY, width: area.width - 2 * (edge + gap), height: bodyHeight)
        func place(_ x: Double, _ y: Double) -> NSPoint {
            NSPoint(x: area.minX + CGFloat(x) * area.width, y: area.minY + CGFloat(y) * area.height)
        }
        let touch = picture.finger.map { place($0.x, $0.y) }
        field(middle, touch: touch)
        trail(picture.line.map { place($0.x, $0.y) })
        // A pressed button lights up whole, so a dot there would only hide its icon.
        if case .button? = picture.zone { return }
        if let touch { fingertip(touch) }
    }

    private func cell(_ rect: NSRect) {
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 13, yRadius: 13)
        NSColor(white: 1, alpha: 0.05).setFill()
        path.fill()
        NSColor(white: 1, alpha: 0.08).setStroke()
        path.stroke()
    }

    private func button(_ index: Int, _ rect: NSRect) {
        let action = picture.buttons.action(at: index)
        let live = action == .recordWindow && picture.recording
        guard let icon = live ? "stop.fill" : action.icon else { cell(rect); return }
        let red = NSColor(srgbRed: 1, green: 0.36, blue: 0.32, alpha: 1)
        if picture.zone == .button(index) {
            (live ? red : bright).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 13, yRadius: 13).fill()
            symbol(icon, in: rect, size: 20, color: color(Palette.ground))
        } else {
            cell(rect)
            symbol(icon, in: rect, size: 18, color: live ? red : NSColor(white: 1, alpha: 0.88))
        }
    }

    /// A bar made of streaks that light from the bottom up.
    private func slider(_ rect: NSRect, level: Double?, icon: String, on: Bool, lean: CGFloat) {
        cell(rect)
        let ink = NSColor(white: 1, alpha: level == nil ? 0.25 : 0.88)
        symbol(icon, in: NSRect(x: rect.minX, y: rect.minY + 6, width: rect.width, height: 22), size: 13, color: ink)
        text(level.map { "\(Int(($0 * 100).rounded()))" } ?? "–", in: NSRect(x: rect.minX, y: rect.maxY - 25, width: rect.width, height: 16),
             font: .monospacedDigitSystemFont(ofSize: 11, weight: .semibold), color: on ? bright : ink)

        let bars = NSRect(x: rect.minX + 9, y: rect.minY + 34, width: rect.width - 18, height: rect.height - 34 - 32)
        let count = 17, step = bars.height / CGFloat(count)
        // Uneven like a real coat, but the same every time.
        let starts: [CGFloat] = [0, 0.14, 0.03, 0.2, 0.07, 0, 0.17], ends: [CGFloat] = [1, 0.93, 0.8, 1, 0.88, 1, 0.84]
        for i in 0..<count {
            let y = bars.minY + step * (CGFloat(i) + 0.5), t = Double(i) / Double(count - 1)
            var x0 = bars.minX + bars.width * starts[i % 7], x1 = bars.minX + bars.width * ends[i % 7]
            if lean < 0 { (x0, x1) = (bars.maxX - (x1 - bars.minX), bars.maxX - (x0 - bars.minX)) }
            let lit = min(1, max(0, (level ?? 0) * Double(count) - Double(i)))
            let path = Mark.streak(NSPoint(x: x0, y: y - 2.5 * lean), NSPoint(x: x1, y: y + 2.5 * lean), width: step * 0.78)
            NSColor(white: 1, alpha: 0.10).setFill()
            path.fill()
            if lit > 0 { shade(0.25 + 0.75 * t).withAlphaComponent((on ? 1 : 0.8) * lit).setFill(); path.fill() }
        }
    }

    /// A quiet grid of dots that wakes up around the finger.
    private func field(_ rect: NSRect, touch: NSPoint?) {
        cell(rect)
        let step: CGFloat = 14, columns = Int((rect.width - 24) / step), rows = Int((rect.height - 24) / step)
        let x0 = rect.midX - CGFloat(columns) * step / 2, y0 = rect.midY - CGFloat(rows) * step / 2
        for column in 0...columns {
            for row in 0...rows {
                let p = NSPoint(x: x0 + CGFloat(column) * step, y: y0 + CGFloat(row) * step)
                let near = touch.map { max(0, 1 - hypot(p.x - $0.x, p.y - $0.y) / 62) } ?? 0
                (near > 0 ? bright.withAlphaComponent(0.16 + 0.6 * near) : NSColor(white: 1, alpha: 0.13)).setFill()
                let r = 0.9 + 1.3 * near
                NSBezierPath(ovalIn: NSRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)).fill()
            }
        }
        guard picture.zone == .middle, let shape = picture.preview,
              picture.shapes.action(for: shape) != .nothing else { return }
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold), title = picture.shapes.action(for: shape).title
        let width = (title as NSString).size(withAttributes: [.font: font]).width + 26
        let pill = NSRect(x: rect.midX - width / 2, y: rect.minY + 10, width: width, height: 25)
        bright.setFill()
        NSBezierPath(roundedRect: pill, xRadius: 12.5, yRadius: 12.5).fill()
        text(title, in: pill.offsetBy(dx: 0, dy: -4.5), font: font, color: color(Palette.ground))
    }

    /// The drawn line: thin and deep where it began, full and bright at the finger.
    private func trail(_ points: [NSPoint]) {
        guard points.count > 1 else { return }
        let glow = NSBezierPath()
        glow.move(to: points[0])
        points.dropFirst().forEach { glow.line(to: $0) }
        glow.lineCapStyle = .round
        glow.lineJoinStyle = .round
        for (width, alpha) in [(CGFloat(20), 0.07), (12, 0.12)] {
            glow.lineWidth = width
            bright.withAlphaComponent(alpha).setStroke()
            glow.stroke()
        }
        for i in 1..<points.count {
            let t = Double(i) / Double(points.count - 1)
            let path = NSBezierPath()
            path.move(to: points[i - 1])
            path.line(to: points[i])
            path.lineWidth = 2 + 3.5 * CGFloat(t)
            path.lineCapStyle = .round
            shade(0.35 + 0.65 * t).setStroke()
            path.stroke()
        }
    }

    private func fingertip(_ p: NSPoint) {
        func disc(_ r: CGFloat) -> NSBezierPath { NSBezierPath(ovalIn: NSRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }
        bright.withAlphaComponent(0.22).setFill()
        disc(17).fill()
        let ring = disc(11)
        ring.lineWidth = 1.5
        bright.setStroke()
        ring.stroke()
        NSColor.white.setFill()
        disc(4.5).fill()
    }

    private func text(_ string: String, in rect: NSRect, font: NSFont, color: NSColor) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        (string as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }

    private func symbol(_ name: String, in rect: NSRect, size: CGFloat, color: NSColor) {
        let style = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(style) else { return }
        image.draw(in: NSRect(x: rect.midX - image.size.width / 2, y: rect.midY - image.size.height / 2,
                              width: image.size.width, height: image.size.height))
    }
}
