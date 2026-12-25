import Foundation

struct RGB: Equatable {
    var r: Double, g: Double, b: Double

    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    init(hue: Double, saturation s: Double, value v: Double) {
        func part(_ n: Double) -> Double {
            let k = (n + hue * 6).truncatingRemainder(dividingBy: 6)
            return v - v * s * max(0, min(k, 4 - k, 1))
        }
        self.init(part(5), part(3), part(1))
    }
    var hsv: (h: Double, s: Double, v: Double) {
        let high = max(r, g, b), range = high - min(r, g, b)
        guard range > 0 else { return (0, 0, high) }
        let h = high == r ? (g - b) / range : high == g ? (b - r) / range + 2 : (r - g) / range + 4
        return ((h < 0 ? h + 6 : h) / 6, range / high, high)
    }
    /// WCAG contrast against another colour.
    func contrast(with other: RGB) -> Double {
        func light(_ c: RGB) -> Double {
            func f(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
            return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
        }
        let a = light(self), b = light(other)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

/// Two shades of one colour: `bright` for what you touch, `deep` for the low end of a bar.
struct Palette: Equatable {
    var bright: RGB
    var deep: RGB

    static let ground = RGB(0.06, 0.055, 0.06)
    static let amber = Palette(hue: 0.085, saturation: 0.72)
    /// For black-and-white wallpapers.
    static let silver = Palette(bright: RGB(0.93, 0.94, 0.96), deep: RGB(0.46, 0.47, 0.50))

    init(bright: RGB, deep: RGB) { self.bright = bright; self.deep = deep }
    init(hue: Double, saturation: Double) {
        var s = min(0.85, max(0.45, saturation))
        bright = RGB(hue: hue, saturation: s, value: 1)
        // Pure blues are dark to the eye, so wash them out until they read well.
        while bright.contrast(with: Palette.ground) < 7, s > 0.05 {
            s -= 0.05
            bright = RGB(hue: hue, saturation: s, value: 1)
        }
        deep = RGB(hue: hue, saturation: min(1, s + 0.15), value: 0.58)
    }

    /// The strongest colour in a picture, not its average, which is nearly always mud.
    static func from(_ pixels: [RGB]) -> Palette? {
        guard !pixels.isEmpty else { return nil }
        let bins = 24
        var weights = [Double](repeating: 0, count: bins)
        let colours = pixels.map(\.hsv)
        for c in colours { weights[min(bins - 1, Int(c.h * Double(bins)))] += c.s * c.v }
        guard weights.reduce(0, +) / Double(pixels.count) >= 0.05 else { return .silver }
        let near = { (i: Int) in weights[(i + bins - 1) % bins] + weights[i] + weights[(i + 1) % bins] }
        guard let best = (0..<bins).max(by: { near($0) < near($1) }) else { return nil }
        let centre = (Double(best) + 0.5) / Double(bins)
        var shift = 0.0, saturation = 0.0, total = 0.0
        for c in colours {
            var away = c.h - centre
            away -= away.rounded()
            guard abs(away) <= 1.5 / Double(bins) else { continue }
            let weight = c.s * c.v
            shift += away * weight; saturation += c.s * weight; total += weight
        }
        guard total > 0 else { return .silver }
        let hue = centre + shift / total
        return Palette(hue: hue - hue.rounded(.down), saturation: saturation / total)
    }
}
