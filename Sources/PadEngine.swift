import Foundation

// Pure gesture logic: no AppKit, so it can be tested on its own.
// Coordinates are the trackpad's own: 0...1, with (0, 0) at the bottom left.

struct Finger: Equatable {
    var id: Int32
    var x: Double
    var y: Double
}

enum Side: Equatable { case left, right }

enum Zone: Equatable {
    case slider(Side)
    case button(Int)
    case middle
}

enum PadEvent: Equatable {
    case sliderBegan(Side)
    case sliderMoved(Side, Double) // signed change; 1.0 is the whole range
    case press(Int)
    case shape(Shape)
}

struct PadLayout {
    var edge = 0.12        // width of each slider
    var top = 0.24         // height of the button row
    var buttons = 3

    func zone(x: Double, y: Double) -> Zone {
        if y >= 1 - top { return .button(min(buttons - 1, max(0, Int(x * Double(buttons))))) }
        if x <= edge { return .slider(.left) }
        if x >= 1 - edge { return .slider(.right) }
        return .middle
    }
}

struct PadEngine {
    var layout = PadLayout()
    /// How far the level moves for a full-height slide.
    var gain = standardGain
    static let standardGain = 1.35
    static let gainRange = 0.6...2.4
    /// Travel ignored before a slider starts, so resting a finger changes nothing.
    var deadZone = 0.02
    /// A button press must not wander further than this.
    var tapSlop = 0.08

    private(set) var held = false
    private(set) var zone: Zone?
    private(set) var finger: Finger?
    private var start: Finger?
    private var sliding = false
    private var wandered = false
    /// The line drawn so far by a finger that started in the middle.
    private(set) var line: [Spot] = []
    private var clicked = false
    /// Set when a touch is not ours; everything is ignored until all fingers lift.
    private var waitForLift = false

    /// True while a press on the trackpad belongs to a slider or button,
    /// so it must not also click whatever is under the pointer.
    var ownsClick: Bool {
        guard held, let zone else { return false }
        return zone != .middle
    }

    /// What the line would do if the finger lifted now.
    var preview: Shape? { ShapeReader.read(line) }

    /// A real click in the middle is a click, so that touch cannot also be a shape.
    mutating func middleClicked() {
        guard zone == .middle else { return }
        clicked = true
        line = []
    }

    mutating func setHeld(_ value: Bool, fingersDown: Bool) {
        guard value != held else { return }
        held = value
        clear()
        waitForLift = value && fingersDown
    }

    mutating func update(_ fingers: [Finger]) -> [PadEvent] {
        guard held else { return [] }
        if fingers.isEmpty { return lift() }
        if waitForLift { return [] }
        guard fingers.count == 1, fingers[0].x.isFinite, fingers[0].y.isFinite else {
            clear()              // two fingers: leave scrolling and pinching to macOS
            waitForLift = true
            return []
        }
        let now = fingers[0]
        guard let start, let last = finger, let zone else {
            self.start = now
            finger = now
            self.zone = layout.zone(x: now.x, y: now.y)
            draw(now)
            return []
        }
        guard now.id == last.id else {
            clear()
            waitForLift = true
            return []
        }
        finger = now
        switch zone {
        case .slider(let side):
            if sliding { return now.y == last.y ? [] : [.sliderMoved(side, (now.y - last.y) * gain)] }
            guard abs(now.y - start.y) >= deadZone else { return [] }
            sliding = true
            return [.sliderBegan(side)]
        case .button:
            if hypot(now.x - start.x, now.y - start.y) > tapSlop { wandered = true }
            return []
        case .middle:
            draw(now)
            return []
        }
    }

    private mutating func draw(_ now: Finger) {
        guard zone == .middle, !clicked, line.count < ShapeReader.maximumSpots else { return }
        if let last = line.last, hypot(now.x - last.x, now.y - last.y) < 0.004 { return }
        line.append(Spot(x: now.x, y: now.y))
    }

    private mutating func lift() -> [PadEvent] {
        defer { clear(); waitForLift = false }
        if !waitForLift, !wandered, case .button(let index)? = zone { return [.press(index)] }
        if !waitForLift, zone == .middle, let shape = ShapeReader.read(line) { return [.shape(shape)] }
        return []
    }

    private mutating func clear() {
        zone = nil; finger = nil; start = nil
        sliding = false; wandered = false
        line = []; clicked = false
    }
}

/// Decides when the pad is on. Using the key in a shortcut (right ⌘ + C)
/// turns the pad off until the key is let go.
struct HoldGate {
    private(set) var down = false
    private(set) var spoiled = false
    var active: Bool { down && !spoiled }

    mutating func key(down isDown: Bool) {
        if isDown != down { spoiled = false }
        down = isDown
    }
    mutating func otherKeyPressed() { if down { spoiled = true } }
}

/// A click whose press was swallowed must have its release swallowed too, and
/// a press that went through must be released, even if the key changes between.
struct ClickGate {
    private var swallowing = false
    mutating func swallowDown(owned: Bool) -> Bool { swallowing = owned; return owned }
    mutating func swallowUp() -> Bool { defer { swallowing = false }; return swallowing }
}

/// The names are saved with your choices, so don't rename them.
enum Shape: String, CaseIterable { case circle, v, l, m, w, d }

struct Spot: Equatable {
    var x: Double
    var y: Double
}

/// Names a drawn line, or gives nil when it is not clearly one of our shapes.
enum ShapeReader {
    /// A trackpad is wider than it is tall; without this a round circle looks squashed.
    static let aspect = 1.6
    /// Smallest shape, corner to corner, as a share of the trackpad's height.
    static let minimumSize = 0.25
    /// A line this long is a scribble.
    static let maximumSpots = 1000

    static func read(_ line: [Spot]) -> Shape? {
        guard line.count >= 8, line.count < maximumSpots else { return nil }
        let spots = evenly(line.map { Spot(x: $0.x * aspect, y: $0.y) }, count: 40)
        let xs = spots.map(\.x), ys = spots.map(\.y)
        guard spots.count == 40, let left = xs.min(), let right = xs.max(),
              let bottom = ys.min(), let top = ys.max() else { return nil }
        let width = right - left, height = top - bottom
        guard hypot(width, height) >= minimumSize else { return nil }
        // Hands rarely draw dead straight, so D, M and W are also tried turned a little each way.
        let fine = evenly(line.map { Spot(x: $0.x * aspect, y: $0.y) }, count: 64)
        let turned = [0.0, -5, 5, -10, 10].map { boxed(fine, turnedBy: $0) }
        if turned.contains(where: { isD($0.spots, width: $0.width, height: $0.height) }) { return .d }
        // Closed like a circle, but clearly something else.
        let mirrored = { (s: [Spot]) in s.map { Spot(x: 1 - $0.x, y: $0.y) } }
        if turned.contains(where: { isBox($0.spots) || isD(mirrored($0.spots), width: $0.width, height: $0.height) }) { return nil }
        if isCircle(spots, left: left, bottom: bottom, width: width, height: height) { return .circle }
        if let shape = corner(spots) { return shape }
        return turned.lazy.compactMap { zigzag($0.spots, width: $0.width, height: $0.height) }.first
    }

    /// Turned by some degrees, then stretched to a unit square so narrow and wide drawings read the same.
    private static func boxed(_ s: [Spot], turnedBy degrees: Double) -> (spots: [Spot], width: Double, height: Double) {
        let c = cos(degrees * .pi / 180), n = sin(degrees * .pi / 180)
        let t = s.map { Spot(x: $0.x * c - $0.y * n, y: $0.x * n + $0.y * c) }
        let left = t.map(\.x).min() ?? 0, right = t.map(\.x).max() ?? 0
        let bottom = t.map(\.y).min() ?? 0, top = t.map(\.y).max() ?? 0
        let width = max(right - left, 1e-9), height = max(top - bottom, 1e-9)
        return (t.map { Spot(x: ($0.x - left) / width, y: ($0.y - bottom) / height) }, width, height)
    }

    /// A straight left side and one round bow to the right, drawn in any order.
    private static func isD(_ s: [Spot], width: Double, height: Double) -> Bool {
        guard width >= 0.35 * height, height >= 0.35 * width else { return false }
        func gap(_ x: Double, _ y: Double) -> Double { s.map { distance($0, Spot(x: x, y: y)) }.min() ?? 1 }
        // Sharp on the left, rounded on the right. A circle is round everywhere, a box nowhere,
        // and a triangle pointing right cuts its right corners off much further.
        guard gap(0, 0) <= 0.15, gap(0, 1) <= 0.15,
              (0.15...0.39).contains(gap(1, 0)), (0.15...0.39).contains(gap(1, 1)) else { return false }
        let side = { (p: Spot) in p.x <= 0.15 }
        guard s.contains(where: { side($0) && (0.35...0.65).contains($0.y) }) else { return false }
        return s.allSatisfy { side($0) || abs(hypot($0.x, ($0.y - 0.5) * 2) - 1) <= 0.28 }
    }

    /// Reaches all four corners and keeps to the edges. (An M reaches them too, but crosses the middle.)
    private static func isBox(_ s: [Spot]) -> Bool {
        s.allSatisfy { min($0.x, 1 - $0.x, $0.y, 1 - $0.y) <= 0.15 } && [(0.0, 0.0), (0, 1), (1, 0), (1, 1)].allSatisfy { corner in
            s.contains { distance($0, Spot(x: corner.0, y: corner.1)) <= 0.12 }
        }
    }

    /// M and W go up and down four times while moving steadily sideways.
    private static func zigzag(_ s: [Spot], width: Double, height: Double) -> Shape? {
        guard width >= 0.4 * height, height >= 0.3 * width else { return nil }
        // Keep only the peaks and dips, ignoring wobbles smaller than a fifth of the height.
        var turns = [s[0]], far = s[0], rising: Bool?
        for p in s.dropFirst() {
            if let up = rising {
                if up ? p.y >= far.y : p.y <= far.y { far = p; continue }
                if abs(p.y - far.y) >= 0.2 { turns.append(far); far = p; rising = !up }
            } else if abs(p.y - s[0].y) >= 0.2 {
                rising = p.y > s[0].y; far = p
            }
        }
        turns.append(far)
        guard let lastRising = rising else { return nil }
        let strokes = turns.count - 1
        let steps = zip(turns, turns.dropFirst()).map { (across: $1.x - $0.x, up: abs($1.y - $0.y)) }
        let sideways: Double = turns[strokes].x > turns[0].x ? 1 : -1
        guard steps.allSatisfy({ $0.across * sideways >= -0.08 && $0.up >= 0.3 }),
              steps[0].up >= 0.55, steps[strokes - 1].up >= 0.55 else { return nil }
        if strokes == 4 { return lastRising ? .w : .m }
        // An M that starts at the top of its first leg: down, then back up the same line.
        if strokes == 5, !lastRising, abs(steps[0].across) <= 0.3, abs(steps[1].across) <= 0.3 { return .m }
        return nil
    }

    /// Ends near where it began, turns about once, and stays round. Either direction.
    private static func isCircle(_ s: [Spot], left: Double, bottom: Double, width: Double, height: Double) -> Bool {
        guard min(width, height) >= 0.5 * max(width, height),
              distance(s[0], s[s.count - 1]) <= 0.3 * hypot(width, height) else { return false }
        var turn = 0.0
        for i in 1..<(s.count - 1) {
            let a = angle(s[i - 1], s[i]), b = angle(s[i], s[i + 1])
            turn += remainder(b - a, 360)
        }
        guard (240...520).contains(abs(turn)) else { return false }
        // Stretched to a square first, so an oval counts too.
        let radii = s.map { hypot(($0.x - left) / width - 0.5, ($0.y - bottom) / height - 0.5) }
        let mean = radii.reduce(0, +) / Double(radii.count)
        let spread = (radii.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(radii.count)).squareRoot()
        return spread <= 0.16 * mean
    }

    /// V and L are two straight strokes; the corner is the spot furthest from the line joining the ends.
    private static func corner(_ s: [Spot]) -> Shape? {
        let first = s[0], last = s[s.count - 1]
        guard let bend = s.indices.max(by: { offset(s[$0], first, last) < offset(s[$1], first, last) }),
              bend > 3, bend < s.count - 4 else { return nil }
        let one = distance(first, s[bend]), two = distance(s[bend], last)
        guard straight(s[0...bend]), straight(s[bend...]) else { return nil }
        let down = angle(first, s[bend]), out = angle(s[bend], last)
        // L: down, then right.
        if abs(down + 90) <= 18, abs(out) <= 18, (0.35...1.6).contains(two / one) { return .l }
        // V: down, then up, keeping the same sideways direction. A short first stroke is a tick, not a V.
        let forward = (-82 ... -35).contains(down) && (35...82).contains(out)
        let backward = (-145 ... -98).contains(down) && (98...145).contains(out)
        if forward || backward, (0.6...1.7).contains(two / one) { return .v }
        return nil
    }

    private static func straight(_ part: ArraySlice<Spot>) -> Bool {
        guard let a = part.first, let b = part.last else { return false }
        return part.allSatisfy { offset($0, a, b) <= 0.13 * distance(a, b) }
    }

    /// The same line as evenly spaced spots, so drawing speed makes no difference.
    private static func evenly(_ line: [Spot], count: Int) -> [Spot] {
        let total = zip(line, line.dropFirst()).map { distance($0, $1) }.reduce(0, +)
        guard total > 0 else { return [] }
        let step = total / Double(count - 1)
        var result = [line[0]], walked = 0.0
        for (a, b) in zip(line, line.dropFirst()) {
            let length = distance(a, b)
            while result.count < count - 1, Double(result.count) * step <= walked + length, length > 0 {
                let part = (Double(result.count) * step - walked) / length
                result.append(Spot(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part))
            }
            walked += length
        }
        result.append(line[line.count - 1])
        return result
    }

    private static func distance(_ a: Spot, _ b: Spot) -> Double { hypot(b.x - a.x, b.y - a.y) }
    /// Degrees: 0 is right, 90 is up, -90 is down.
    private static func angle(_ a: Spot, _ b: Spot) -> Double { atan2(b.y - a.y, b.x - a.x) * 180 / .pi }
    /// How far a spot lies from the straight line through a and b.
    private static func offset(_ p: Spot, _ a: Spot, _ b: Spot) -> Double {
        let length = distance(a, b)
        guard length > 0 else { return distance(p, a) }
        return abs((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)) / length
    }
}
