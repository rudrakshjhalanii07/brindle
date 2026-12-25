import AppKit

// Draws the app icon: make-icon <file.icns> <preview.png>. See README for the full command.
// A letter B cut from a brindle coat: tapered streaks on a dark ground.

func icon(_ size: CGFloat) -> Data? {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: size / 1024, y: size / 1024)
    func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(starting: c(0.17, 0.12, 0.10), ending: c(0.05, 0.04, 0.045))?.draw(in: tile, angle: -90)

    // One line makes the B; its thickness makes the letter.
    let b = CGMutablePath()
    b.move(to: CGPoint(x: 372, y: 300))
    b.addLine(to: CGPoint(x: 372, y: 724))
    b.addLine(to: CGPoint(x: 520, y: 724))
    b.addArc(center: CGPoint(x: 520, y: 625), radius: 99, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
    b.addLine(to: CGPoint(x: 372, y: 526))
    b.addLine(to: CGPoint(x: 550, y: 526))
    b.addArc(center: CGPoint(x: 550, y: 413), radius: 113, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
    b.closeSubpath()
    let letter = b.copy(strokingWithWidth: 118, lineCap: .round, lineJoin: .round, miterLimit: 1)

    let g = context.cgContext
    g.saveGState()
    g.addPath(letter)
    g.clip()
    NSGradient(starting: c(1.0, 0.76, 0.40), ending: c(0.86, 0.33, 0.10))?.draw(in: NSRect(x: 280, y: 220, width: 470, height: 580), angle: -70)
    c(0.13, 0.07, 0.05).setFill()
    let bows: [CGFloat] = [10, -14, 18, -8, 14]
    let widths: [CGFloat] = [34, 22, 40, 26, 30]
    let shifts: [CGFloat] = [0, 70, -40, 110, 30]
    for i in 0..<13 {
        let y = 130 + CGFloat(i) * 58, s = shifts[i % 5]
        Mark.streak(NSPoint(x: 240 + s, y: y), NSPoint(x: 560 + s, y: y + 120), width: widths[i % 5], bow: bows[i % 5]).fill()
        Mark.streak(NSPoint(x: 540 + s, y: y + 80), NSPoint(x: 800 + s, y: y + 185), width: widths[(i + 2) % 5], bow: bows[(i + 1) % 5]).fill()
    }
    g.restoreGState()
    return rep.representation(using: .png, properties: [:])
}

// An .icns file is a list of PNGs, each with a four-letter size code and its length.
var body = Data()
func word(_ n: Int) -> Data { withUnsafeBytes(of: UInt32(n).bigEndian) { Data($0) } }
for (code, size) in [("icp4", 16), ("ic11", 32), ("icp5", 32), ("ic12", 64), ("ic07", 128), ("ic13", 256),
                     ("ic08", 256), ("ic14", 512), ("ic09", 512), ("ic10", 1024)] {
    guard let png = icon(CGFloat(size)) else { fatalError("could not draw \(size)") }
    body += Data(code.utf8) + word(png.count + 8) + png
}
try (Data("icns".utf8) + word(body.count + 8) + body).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
try icon(512)?.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
