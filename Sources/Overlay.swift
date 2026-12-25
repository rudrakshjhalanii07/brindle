import AppKit

/// The on-screen picture of the pad. It never takes clicks or focus.
@MainActor
final class Overlay {
    private let view = PadView(frame: NSRect(x: 0, y: 0, width: 340, height: 220))
    private let panel: NSPanel

    init() {
        panel = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.contentView = view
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
        panel.orderFrontRegardless()
    }
    func hide() { panel.orderOut(nil) }

    func update(layout: PadLayout, zone: Zone?, finger: Finger?, line: [Spot], brightness: Double?, volume: Double?) {
        view.padLayout = layout
        view.zone = zone
        view.finger = finger
        view.line = line
        view.brightness = brightness
        view.volume = volume
        view.needsDisplay = true
    }
}

final class PadView: NSView {
    var padLayout = PadLayout()
    var zone: Zone?
    var finger: Finger?
    var line: [Spot] = []
    var brightness: Double?
    var volume: Double?

    private let accent = NSColor(srgbRed: 0.30, green: 0.82, blue: 0.66, alpha: 1)
    private let gap: CGFloat = 6

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.09, alpha: 0.94).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 22, yRadius: 22).fill()

        let area = bounds.insetBy(dx: 10, dy: 10)
        let topHeight = area.height * CGFloat(padLayout.top)
        let bodyHeight = area.height - topHeight - gap
        let edge = area.width * CGFloat(padLayout.edge)

        let icons = ["backward.fill", "playpause.fill", "forward.fill"]
        let width = (area.width - gap * CGFloat(padLayout.buttons - 1)) / CGFloat(padLayout.buttons)
        for index in 0..<padLayout.buttons {
            let rect = NSRect(x: area.minX + CGFloat(index) * (width + gap), y: area.maxY - topHeight,
                              width: width, height: topHeight)
            let on = zone == .button(index)
            fill(rect, on ? accent : NSColor(white: 0.2, alpha: 1))
            symbol(icons[index % icons.count], in: rect, color: on ? .black : .white)
        }

        slider(NSRect(x: area.minX, y: area.minY, width: edge, height: bodyHeight),
               level: brightness, icon: "sun.max.fill", on: zone == .slider(.left))
        slider(NSRect(x: area.maxX - edge, y: area.minY, width: edge, height: bodyHeight),
               level: volume, icon: "speaker.wave.2.fill", on: zone == .slider(.right))
        fill(NSRect(x: area.minX + edge + gap, y: area.minY,
                    width: area.width - 2 * (edge + gap), height: bodyHeight), NSColor(white: 0.14, alpha: 1))

        if line.count > 1 {
            let path = NSBezierPath()
            for (index, spot) in line.enumerated() {
                let point = NSPoint(x: area.minX + CGFloat(spot.x) * area.width,
                                    y: area.minY + CGFloat(spot.y) * area.height)
                if index == 0 { path.move(to: point) } else { path.line(to: point) }
            }
            path.lineWidth = 4
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            accent.setStroke()
            path.stroke()
        }

        if let finger {
            let point = NSPoint(x: area.minX + CGFloat(finger.x) * area.width,
                                y: area.minY + CGFloat(finger.y) * area.height)
            NSColor(white: 1, alpha: 0.85).setFill()
            NSBezierPath(ovalIn: NSRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14)).fill()
        }
    }

    private func fill(_ rect: NSRect, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
    }

    private func slider(_ rect: NSRect, level: Double?, icon: String, on: Bool) {
        fill(rect, NSColor(white: 0.2, alpha: 1))
        if let level {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).addClip()
            (on ? accent : NSColor(white: 0.55, alpha: 1)).setFill()
            NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * CGFloat(level)).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        let iconRect = NSRect(x: rect.minX, y: rect.minY + 4, width: rect.width, height: 26)
        symbol(icon, in: iconRect, color: level == nil ? .darkGray : ((level ?? 0) > 0.15 ? .black : .white))
    }

    private func symbol(_ name: String, in rect: NSRect, color: NSColor) {
        let style = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(style) else { return }
        image.draw(in: NSRect(x: rect.midX - image.size.width / 2, y: rect.midY - image.size.height / 2,
                              width: image.size.width, height: image.size.height))
    }
}
