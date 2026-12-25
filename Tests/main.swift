import Foundation
var failures = 0, checks = 0
func check(_ ok: Bool, _ name: String) { checks += 1; if !ok { failures += 1; print("FAIL", name) } }
func f(_ x: Double, _ y: Double, _ id: Int32 = 1) -> [Finger] { [Finger(id: id, x: x, y: y)] }
func pad() -> PadEngine { var e = PadEngine(); e.setHeld(true, fingersDown: false); return e }

var e = PadEngine()
check(e.update(f(0.05, 0.5)).isEmpty && e.zone == nil, "nothing happens without the key")

e = pad()
check(e.update(f(0.95, 0.3)).isEmpty, "touch alone does nothing")
check(e.update(f(0.95, 0.31)).isEmpty, "dead zone")
check(e.update(f(0.95, 0.33)) == [.sliderBegan(.right)], "slider begins")
var total = 0.0
for i in 1...20 { for case .sliderMoved(.right, let d) in e.update(f(0.5, 0.33 + Double(i) * 0.02)) { total += d } }
check(abs(total - 0.4 * 1.35) < 1e-9, "slide adds up, even after drifting off the edge")
check(e.ownsClick, "a click on a slider is ours")
check(e.update([]).isEmpty, "slider lift is silent")

for (i, x) in [0.1, 0.5, 0.9].enumerated() {
    e = pad(); _ = e.update(f(x, 0.9)); _ = e.update(f(x + 0.01, 0.9))
    check(e.update([]) == [.press(i)], "button \(i)")
    check(e.update([]).isEmpty, "button \(i) fires once")
}
e = pad(); _ = e.update(f(0.1, 0.9)); _ = e.update(f(0.3, 0.9)); _ = e.update(f(0.1, 0.9))
check(e.update([]).isEmpty, "swiping across buttons presses none")

e = pad(); _ = e.update(f(0.5, 0.9)); _ = e.update(f(0.5, 0.9) + f(0.6, 0.5, 2)); _ = e.update(f(0.5, 0.9))
check(e.update([]).isEmpty, "second finger cancels")
_ = e.update(f(0.5, 0.9)); check(e.update([]) == [.press(1)], "works again after lifting")

e = pad(); _ = e.update(f(0.5, 0.9)); e.setHeld(false, fingersDown: true)
check(e.update([]).isEmpty, "letting go of the key cancels")
e = PadEngine(); e.setHeld(true, fingersDown: true); _ = e.update(f(0.5, 0.9))
check(e.update([]).isEmpty, "resting finger is not a press")
e = pad(); _ = e.update(f(0.5, 0.9)); _ = e.update([Finger(id: -1, x: .nan, y: .nan)])
check(e.update([]).isEmpty, "bad sensor data cancels")
e = pad(); _ = e.update(f(0.5, 0.4)); check(!e.ownsClick, "middle still clicks normally")
check(PadLayout().zone(x: 1, y: 1) == .button(2) && PadLayout().zone(x: 0, y: 0) == .slider(.left), "corners")

var g = HoldGate(); g.key(down: true); check(g.active, "hold"); g.otherKeyPressed(); check(!g.active, "shortcut turns pad off")
g.key(down: true); check(!g.active, "stays off while held"); g.key(down: false); g.key(down: true); check(g.active, "on again")
var c = ClickGate(); check(c.swallowDown(owned: true) && c.swallowUp() && !c.swallowUp(), "swallowed press and release pair")
check(!c.swallowDown(owned: false) && !c.swallowUp(), "real click is released")

// Shapes. Corners are in trackpad heights from the bottom left, so they look as drawn.
func stroke(_ corners: [(Double, Double)], wobble: Double = 0, steps: Int = 25) -> [Spot] {
    var out: [Spot] = []
    for (a, b) in zip(corners, corners.dropFirst()) {
        for i in 0..<steps {
            let t = Double(i) / Double(steps), n = Double(out.count)
            out.append(Spot(x: (a.0 + (b.0 - a.0) * t + wobble * sin(n * 1.3)) / ShapeReader.aspect,
                            y: a.1 + (b.1 - a.1) * t + wobble * cos(n * 1.7)))
        }
    }
    out.append(Spot(x: corners.last!.0 / ShapeReader.aspect, y: corners.last!.1)); return out
}
func round(_ from: Double, _ to: Double, w: Double = 0.2, h: Double = 0.2, wobble: Double = 0) -> [Spot] {
    let corners = (0...60).map { i -> (Double, Double) in
        let a = (from + (to - from) * Double(i) / 60) * .pi / 180
        return (0.8 + w * cos(a), 0.4 + h * sin(a))
    }
    return stroke(corners, wobble: wobble, steps: 1)
}
func draw(_ line: [Spot]) -> [PadEvent] {
    var e = pad(); for s in line { _ = e.update(f(s.x, s.y)) }; return e.update([])
}
let vee = [(0.6, 0.65), (0.8, 0.2), (1.0, 0.65)], ell = [(0.6, 0.65), (0.6, 0.2), (0.9, 0.2)]
for w in [0, 0.004, 0.008] {
    check(draw(round(90, 450, wobble: w)) == [.shape(.circle)], "circle, wobble \(w)")
    check(draw(round(90, -270, wobble: w)) == [.shape(.circle)], "circle the other way, wobble \(w)")
    check(draw(stroke(vee, wobble: w)) == [.shape(.v)], "V, wobble \(w)")
    check(draw(stroke(vee.reversed(), wobble: w)) == [.shape(.v)], "V from the right, wobble \(w)")
    check(draw(stroke(ell, wobble: w)) == [.shape(.l)], "L, wobble \(w)")
}
check(draw(round(0, 325)) == [.shape(.circle)], "circle not quite closed")
check(draw(round(0, 400)) == [.shape(.circle)], "circle that overlaps")
check(draw(round(0, 360, w: 0.3, h: 0.2)) == [.shape(.circle)], "oval")
check(draw(stroke(ell, steps: 6)) == [.shape(.l)], "fast L")

let bow = stroke((0...30).map { i in
    let a = (90 - 180 * Double(i) / 30) * .pi / 180
    return (0.6 + 0.35 * cos(a), 0.42 + 0.25 * sin(a))
}, steps: 1)
let dee = stroke([(0.6, 0.17), (0.6, 0.67)]) + bow
let doubleu = [(0.4, 0.65), (0.55, 0.2), (0.7, 0.6), (0.85, 0.2), (1.0, 0.65)]
let em = doubleu.map { ($0.0, 0.85 - $0.1) }
func shaky(_ line: [Spot], _ w: Double) -> [Spot] {
    line.enumerated().map { Spot(x: $1.x + w * sin(Double($0) * 1.3) / ShapeReader.aspect, y: $1.y + w * cos(Double($0) * 1.7)) }
}
for w in [0, 0.004, 0.008] {
    check(draw(stroke(doubleu, wobble: w)) == [.shape(.w)], "W, wobble \(w)")
    check(draw(stroke(em, wobble: w)) == [.shape(.m)], "M, wobble \(w)")
    check(draw(stroke([(0.4, 0.65)] + em, wobble: w)) == [.shape(.m)], "M from the top of its first leg, wobble \(w)")
    check(draw(shaky(dee, w)) == [.shape(.d)], "D from the bottom, wobble \(w)")
    check(draw(shaky(dee.reversed(), w)) == [.shape(.d)], "D the other way, wobble \(w)")
    check(draw(shaky(stroke([(0.6, 0.67), (0.6, 0.17)]) + dee, w)) == [.shape(.d)], "D back up its side, wobble \(w)")
}
check(draw(stroke([(0.4, 0.65), (0.55, 0.2), (0.7, 0.42), (0.85, 0.2), (1.0, 0.65)])) == [.shape(.w)], "W with a low middle")
e = pad(); for s in stroke(ell) { _ = e.update(f(s.x, s.y)) }
check(e.preview == .l, "the shape is known before the finger lifts")
check(Set(Shape.allCases.map { ShapeChoices().action(for: $0) }).count == Shape.allCases.count, "each shape starts with its own action")
for shape in Shape.allCases { check(draw(shape.example) == [.shape(shape)], "the example \(shape) in settings is right") }
var sc = ShapeChoices(); sc.set(.nothing, for: .l); sc.set(.next, for: .circle)
check(sc.action(for: .l) == .nothing && sc.action(for: .circle) == .next && sc.action(for: .v) == .desktop, "each shape changes alone")
check(ShapeChoices(saved: sc.saved) == sc, "shape choices survive a restart")
check(ShapeChoices(saved: [:]) == ShapeChoices(), "nothing saved gives the standard shapes")
check(ShapeChoices(saved: ["l": "gone", "star": "mute", "v": "lock"]).action(for: .l) == .lock
      && ShapeChoices(saved: ["v": "mute"]).action(for: .v) == .mute, "bad saved shapes are ignored")
check(PadEngine.gainRange.contains(PadEngine.standardGain) && PadEngine().gain == PadEngine.standardGain, "standard speed")

let nothing: [(String, [Spot])] = [
    ("line across", stroke([(0.4, 0.4), (1.1, 0.4)])), ("line down", stroke([(0.8, 0.7), (0.8, 0.1)])),
    ("diagonal", stroke([(0.4, 0.7), (1.0, 0.1)])), ("tiny circle", round(0, 360, w: 0.05, h: 0.05)),
    ("half circle", round(0, 180)), ("C", round(50, 310)), ("U", round(180, 360, w: 0.2, h: 0.4)), ("two loops", round(0, 720)),
    ("triangle", stroke([(0.8, 0.65), (0.55, 0.2), (1.05, 0.2), (0.8, 0.65)])),
    ("upside-down V", stroke([(0.6, 0.2), (0.8, 0.65), (1.0, 0.2)])),
    ("tick", stroke([(0.6, 0.35), (0.7, 0.2), (1.0, 0.7)])),
    ("backward L", stroke([(0.9, 0.65), (0.9, 0.2), (0.6, 0.2)])), ("L from its foot", stroke(ell.reversed())),
    ("Z", stroke([(0.5, 0.65), (1.0, 0.65), (0.5, 0.2), (1.0, 0.2)])),
    ("N", stroke([(0.6, 0.2), (0.6, 0.65), (0.9, 0.2), (0.9, 0.65)])),
    ("six-stroke zigzag", stroke([(0.3, 0.2), (0.45, 0.65), (0.6, 0.2), (0.75, 0.65), (0.9, 0.2), (1.05, 0.65), (1.2, 0.2)])),
    ("square", stroke([(0.6, 0.65), (0.6, 0.2), (1.05, 0.2), (1.05, 0.65), (0.6, 0.65)])),
    ("triangle pointing right", stroke([(0.6, 0.65), (0.6, 0.2), (1.0, 0.42), (0.6, 0.65)])),
    ("bow with no side", bow),
    ("P", stroke([(0.6, 0.1), (0.6, 0.7), (0.85, 0.65), (0.85, 0.45), (0.6, 0.4)])),
    ("backward D", dee.map { Spot(x: 1 - $0.x, y: $0.y) }),
    ("scribble", stroke([(0.4, 0.3), (1.0, 0.6), (0.5, 0.65), (0.9, 0.15), (0.6, 0.6), (1.1, 0.3)])),
]
for (name, line) in nothing { check(draw(line).isEmpty, "\(name) does nothing, got \(draw(line))") }

e = pad(); for s in stroke(ell) { _ = e.update(f(s.x, s.y)) }
check(e.line.count > 1, "line is there to show"); e.middleClicked()
check(e.line.isEmpty && e.update([]).isEmpty, "a click cancels the shape")
e = pad(); for s in stroke(ell) { _ = e.update(f(s.x, s.y)) }; e.setHeld(false, fingersDown: true)
check(e.line.isEmpty && e.update([]).isEmpty, "letting go of the key cancels the shape")
e = pad(); for s in stroke(ell) { _ = e.update(f(s.x, s.y)) }; _ = e.update(f(0.5, 0.2) + f(0.6, 0.5, 2))
check(e.update([]).isEmpty, "a second finger cancels the shape")
e = pad(); for s in stroke([(0.05, 0.65), (0.05, 0.2), (0.4, 0.2)]) { for case .shape in e.update(f(s.x, s.y)) { check(false, "slider drew") } }
check(e.update([]).isEmpty, "a line that starts on a slider is not a shape")
e = pad(); _ = e.update(f(0.5, 0.4)); check(e.update([]).isEmpty, "a tap in the middle is not a shape")

// Button choices.
var b = ButtonChoices()
check(b.actions == [.recordWindow, .playPause, .fullScreenshot], "standard buttons")
b.set(.mute, at: 0); b.set(.nothing, at: 2); b.set(.lock, at: 9)
check(b.actions == [.mute, .playPause, .nothing], "each button changes alone")
check(ButtonChoices(saved: b.saved) == b, "choices survive a restart")
check(ButtonChoices(saved: []) == ButtonChoices(), "nothing saved gives the standard buttons")
check(ButtonChoices(saved: ["lock", "gone", "next", "mute"]).actions == [.lock, .playPause, .next], "bad saved data is ignored")
check(b.action(at: 9) == .nothing && b.action(at: -1) == .nothing, "no such button does nothing")
check(ButtonChoices.names.count == PadLayout().buttons && ButtonChoices.standard.count == PadLayout().buttons, "one choice per button")

// Colours from the wallpaper.
let grey = (0..<100).map { RGB(Double($0) / 100, Double($0) / 100, Double($0) / 100) }
check(Palette.from(grey) == .silver, "a black-and-white picture gives silver")
check(Palette.from([]) == nil, "no picture, no colour")
for hue in stride(from: 0.0, to: 1.0, by: 0.05) {
    let p = Palette.from(grey + [RGB](repeating: RGB(hue: hue, saturation: 0.7, value: 0.8), count: 60))!
    let away = p.bright.hsv.h - hue
    check(abs(away - away.rounded()) < 0.02, "keeps the picture's colour, hue \(hue)")
    check(p.bright.contrast(with: Palette.ground) >= 7, "easy to see on the dark pad, hue \(hue)")
}

// MARK: The sweep. Every shape at many sizes, tilts, proportions, speeds and places, with shaky hands.

/// The same "random" numbers every run, so a failure can be repeated.
struct Dice {
    var state: UInt64
    mutating func roll(_ low: Double, _ high: Double) -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return low + (high - low) * Double(state >> 11) / Double(1 << 53)
    }
}
typealias Outline = [(Double, Double)]
func arc(_ from: Double, _ to: Double, x: Double, y: Double, w: Double, h: Double) -> Outline {
    (0...40).map { let a = (from + (to - from) * Double($0) / 40) * .pi / 180; return (x + w * cos(a), y + h * sin(a)) }
}
/// Outlines in a box one unit high, centred on nothing in particular; `drawn` places them.
let outlines: [(Shape, String, Outline)] = [
    (.circle, "from the top", arc(90, 450, x: 0.5, y: 0.5, w: 0.5, h: 0.5)),
    (.circle, "from the side, backwards", arc(180, -180, x: 0.5, y: 0.5, w: 0.5, h: 0.5)),
    (.circle, "left a little open", arc(70, 400, x: 0.5, y: 0.5, w: 0.5, h: 0.5)),
    (.v, "from the left", [(0, 1), (0.45, 0), (0.9, 1)]), (.v, "from the right", [(0.9, 1), (0.45, 0), (0, 1)]),
    (.l, "plain", [(0, 1), (0, 0), (0.65, 0)]), (.l, "short foot", [(0, 1), (0, 0), (0.48, 0)]),
    (.m, "sharp", [(0, 0), (0.25, 1), (0.5, 0.3), (0.75, 1), (1, 0)]),
    (.m, "with its first leg", [(0, 1), (0, 0), (0.06, 1), (0.5, 0.25), (0.94, 1), (1, 0)]),
    (.w, "sharp", [(0, 1), (0.25, 0), (0.5, 0.7), (0.75, 0), (1, 1)]),
    (.w, "from the right", [(1, 1), (0.75, 0), (0.5, 0.7), (0.25, 0), (0, 1)]),
    (.d, "from the bottom", [(0, 0), (0, 1)] + arc(90, -90, x: 0, y: 0.5, w: 0.75, h: 0.5)),
    (.d, "side drawn twice", [(0, 1), (0, 0), (0, 1)] + arc(90, -90, x: 0, y: 0.5, w: 0.75, h: 0.5)),
]
/// Sizes a hand would draw it: `size` is its height on the trackpad, `tilt` in degrees, `speed` in heights per frame.
func drawn(_ o: Outline, size: Double, stretch: Double = 1, tilt: Double = 0, speed: Double = 0.03,
           shake: Double = 0, at centre: (Double, Double) = (0.5, 0.4), dice: inout Dice) -> [Spot] {
    let mx = (o.map(\.0).min()! + o.map(\.0).max()!) / 2, my = (o.map(\.1).min()! + o.map(\.1).max()!) / 2
    let a = tilt * .pi / 180
    let path = o.map { p -> (Double, Double) in
        let x = (p.0 - mx) * size * stretch, y = (p.1 - my) * size
        return (centre.0 * ShapeReader.aspect + x * cos(a) - y * sin(a), centre.1 + x * sin(a) + y * cos(a))
    }
    var out: [Spot] = []
    for (p, q) in zip(path, path.dropFirst()) {
        let n = max(1, Int((hypot(q.0 - p.0, q.1 - p.1) / speed).rounded()))
        for i in 0..<n {
            let t = Double(i) / Double(n)
            out.append(Spot(x: (p.0 + (q.0 - p.0) * t + dice.roll(-shake, shake)) / ShapeReader.aspect,
                            y: p.1 + (q.1 - p.1) * t + dice.roll(-shake, shake)))
        }
    }
    out.append(Spot(x: path.last!.0 / ShapeReader.aspect, y: path.last!.1))
    return out
}
var dice = Dice(state: 7)
for (shape, how, o) in outlines {
    var missed: [String] = [], tried = 0
    for size in [0.32, 0.45, 0.55] { for stretch in [0.8, 1, 1.25] { for tilt in [-8.0, 0, 8] {
        for speed in [0.008, 0.03, 0.06] { for shake in [0, 0.006] {
            tried += 1; checks += 1
            let got = draw(drawn(o, size: size, stretch: stretch, tilt: tilt, speed: speed, shake: shake, dice: &dice))
            if got != [.shape(shape)] { failures += 1; missed.append("size \(size) stretch \(stretch) tilt \(tilt) speed \(speed) shake \(shake) -> \(got)") }
        } }
    } } }
    if !missed.isEmpty { print("FAIL \(shape) \(how): \(missed.count) of \(tried)"); missed.prefix(4).forEach { print("    ", $0) } }
}

// Look-alikes, swept the same way. None of these may run anything.
let lookalikes: [(String, Outline)] = [
    ("C", arc(50, 310, x: 0.5, y: 0.5, w: 0.5, h: 0.5)), ("half circle", arc(0, 180, x: 0.5, y: 0.5, w: 0.5, h: 0.5)),
    ("S", arc(30, 270, x: 0.3, y: 0.75, w: 0.3, h: 0.25) + arc(90, -150, x: 0.3, y: 0.25, w: 0.3, h: 0.25)),
    ("figure eight", arc(-90, 270, x: 0.3, y: 0.75, w: 0.25, h: 0.25) + arc(90, -270, x: 0.3, y: 0.25, w: 0.25, h: 0.25)),
    ("two loops", arc(0, 720, x: 0.5, y: 0.5, w: 0.5, h: 0.5)),
    ("N", [(0, 0), (0, 1), (0.7, 0), (0.7, 1)]), ("Z", [(0, 1), (0.8, 1), (0, 0), (0.8, 0)]),
    ("upside-down V", [(0, 0), (0.45, 1), (0.9, 0)]), ("tick", [(0, 0.35), (0.25, 0), (0.8, 1)]),
    ("backward L", [(0.65, 1), (0.65, 0), (0, 0)]), ("upside-down L", [(0, 0), (0, 1), (0.65, 1)]),
    ("arrow right", [(0, 1), (0.6, 0.5), (0, 0)]), ("arrow left", [(0.6, 1), (0, 0.5), (0.6, 0)]),
    ("square", [(0, 1), (0, 0), (1, 0), (1, 1), (0, 1)]), ("triangle", [(0.5, 1), (0, 0), (1, 0), (0.5, 1)]),
    ("triangle pointing right", [(0, 1), (0, 0), (0.8, 0.5), (0, 1)]),
    ("line down", [(0, 1), (0, 0)]), ("slope", [(0, 1), (1, 0)]),
    ("P", [(0, 0), (0, 1)] + arc(90, -90, x: 0, y: 0.75, w: 0.5, h: 0.25)),
    ("B", [(0, 0), (0, 1)] + arc(90, -90, x: 0, y: 0.75, w: 0.5, h: 0.25) + arc(90, -90, x: 0, y: 0.25, w: 0.6, h: 0.25)),
    ("backward D", [(0.75, 0), (0.75, 1)] + arc(90, 270, x: 0.75, y: 0.5, w: 0.75, h: 0.5)),
]
for (name, o) in lookalikes {
    var wrong: [String] = [], tried = 0
    for size in [0.32, 0.45, 0.55] { for stretch in [0.8, 1, 1.25] { for tilt in [-8.0, 0, 8] { for shake in [0, 0.006] {
        tried += 1; checks += 1
        let got = draw(drawn(o, size: size, stretch: stretch, tilt: tilt, shake: shake, dice: &dice))
        if !got.isEmpty { failures += 1; wrong.append("size \(size) stretch \(stretch) tilt \(tilt) shake \(shake) -> \(got)") }
    } } } }
    if !wrong.isEmpty { print("FAIL \(name) ran something: \(wrong.count) of \(tried)"); wrong.prefix(4).forEach { print("    ", $0) } }
}

// Twenty thousand random scribbles: curved wandering and jagged lines. Few may look like a shape by luck.
var lucky = [String: Int](), scribbles = 0
for round in 0..<20_000 {
    var line: [Spot] = []
    if round % 2 == 0 {
        var x = dice.roll(0.3, 0.7), y = dice.roll(0.2, 0.6), way = dice.roll(0, 6.28), bend = 0.0
        for _ in 0..<Int(dice.roll(20, 120)) {
            bend = max(-0.5, min(0.5, bend + dice.roll(-0.15, 0.15))); way += bend
            x = min(0.86, max(0.14, x + 0.012 * cos(way))); y = min(0.74, max(0.02, y + 0.02 * sin(way)))
            line.append(Spot(x: x, y: y))
        }
    } else {
        let corners = (0..<Int(dice.roll(5, 9))).map { _ in (dice.roll(0.25, 1.35), dice.roll(0.05, 0.73)) }
        line = stroke(corners, steps: 12)
    }
    scribbles += 1
    if let shape = ShapeReader.read(line) { lucky["\(shape)", default: 0] += 1 }
}
print("Scribbles read as a shape by luck, of \(scribbles):", lucky.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
check(lucky.values.reduce(0, +) * 50 < scribbles, "under 2% of scribbles do anything")
check(lucky["l", default: 0] * 1000 < scribbles, "under 0.1% of scribbles lock the screen")

// Lines with nothing to measure must be safe, not just wrong.
for line in [[], [Spot(x: 0.5, y: 0.5)], [Spot](repeating: Spot(x: 0.5, y: 0.5), count: 50),
             (0..<50).map { Spot(x: 0.5, y: Double($0) / 100) }, (0..<50).map { Spot(x: Double($0) / 100, y: 0.5) },
             (0..<5000).map { Spot(x: 0.5 + 0.2 * cos(Double($0)), y: 0.4 + 0.2 * sin(Double($0))) }] {
    check(ShapeReader.read(line) == nil, "nothing to read in \(line.count) spots")
}

// Stopping a shape part way, at every point of every shape.
for (shape, how, o) in outlines {
    let line = drawn(o, size: 0.45, dice: &dice)
    for cut in stride(from: 1, to: line.count, by: 3) {
        func begun() -> PadEngine { var e = pad(); for s in line[..<cut] { _ = e.update(f(s.x, s.y)) }; return e }
        func rest(_ e: inout PadEngine) -> [PadEvent] { var out: [PadEvent] = []; for s in line[cut...] { out += e.update(f(s.x, s.y)) }; return out + e.update([]) }
        let here = line[cut]
        var a = begun(); a.middleClicked()
        check(rest(&a).isEmpty, "a click stops \(shape) \(how) at \(cut)")
        a = begun(); _ = a.update(f(here.x, here.y) + f(0.3, 0.3, 2))
        check(rest(&a).isEmpty, "a second finger stops \(shape) \(how) at \(cut)")
        a = begun(); _ = a.update(f(here.x, here.y, 9))
        check(rest(&a).isEmpty, "a different finger stops \(shape) \(how) at \(cut)")
        a = begun(); a.setHeld(false, fingersDown: true)
        check(rest(&a).isEmpty && a.line.isEmpty, "letting go of the key stops \(shape) \(how) at \(cut)")
        a = begun(); a.setHeld(false, fingersDown: true); a.setHeld(true, fingersDown: true)
        check(rest(&a).isEmpty, "pressing the key again does not resume \(shape) \(how) at \(cut)")
        check(draw(line) == [.shape(shape)], "the next \(shape) still works")
    }
}

// Sliders: any start on the edge, any wandering, and the changes add up to the distance moved.
for side in [Side.left, .right] { for _ in 0..<300 {
    e = pad()
    let x = side == .left ? dice.roll(0, 0.12) : dice.roll(0.88, 1)
    var y = dice.roll(0.05, 0.7), from: Double?, sum = 0.0, other = false
    _ = e.update(f(x, y))
    for _ in 0..<40 {
        y = min(1, max(0, y + dice.roll(-0.05, 0.05)))
        for event in e.update(f(dice.roll(0, 1), y)) {
            switch event {
            case .sliderBegan(side): if from != nil { other = true }; from = y
            case .sliderMoved(side, let d): sum += d
            default: other = true
            }
        }
    }
    check(!other && abs(sum - (from.map { y - $0 } ?? 0) * e.gain) < 1e-9, "\(side) slider adds up")
    check(e.ownsClick && e.update([]).isEmpty, "\(side) slider owns its click and lifts silently")
} }

// Buttons: every place on the row, and exactly how far a finger may slip.
for i in 0...100 {
    let x = Double(i) / 100, want = min(2, Int(x * 3))
    e = pad(); _ = e.update(f(x, 0.88)); check(e.ownsClick, "button owns its click at \(x)")
    check(e.update([]) == [.press(want)], "button \(want) at \(x)")
}
for angle in stride(from: 0.0, to: 360, by: 15) {
    let dx = cos(angle * .pi / 180), dy = sin(angle * .pi / 180)
    e = pad(); _ = e.update(f(0.5, 0.88)); _ = e.update(f(0.5 + 0.07 * dx, 0.88 + 0.07 * dy))
    check(e.update([]) == [.press(1)], "a small slip still presses, \(angle)")
    e = pad(); _ = e.update(f(0.5, 0.88)); _ = e.update(f(0.5 + 0.09 * dx, 0.88 + 0.09 * dy)); _ = e.update(f(0.5, 0.88))
    check(e.update([]).isEmpty, "a big slip does not, \(angle)")
}
check(PadLayout().zone(x: 0.5, y: 0.76) == .button(1) && PadLayout().zone(x: 0.5, y: 0.7599) == .middle, "row edge")
check(PadLayout().zone(x: 0.12, y: 0.4) == .slider(.left) && PadLayout().zone(x: 0.1201, y: 0.4) == .middle, "slider edge")

// Fifty thousand random touches, clicks and key changes. These must hold whatever happens.
e = PadEngine(); var broken = "", touching = false, crowded = false
for _ in 0..<50_000 {
    var out: [PadEvent] = [], lifted = false
    switch Int(dice.roll(0, 20)) {
    case 0: e.setHeld(!e.held, fingersDown: touching); if touching { crowded = true }
    case 1: e.middleClicked()
    case 2, 3: out = e.update([]); lifted = true
    case 4: out = e.update(f(dice.roll(0, 1), dice.roll(0, 1)) + f(0.5, 0.5, 2)); touching = true; crowded = true
    case 5: out = e.update(f(.nan, .infinity)); touching = true; crowded = true
    default: out = e.update(f(dice.roll(0, 1), dice.roll(0, 1))); touching = true
    }
    if !e.held && (!out.isEmpty || e.ownsClick || !e.line.isEmpty || e.finger != nil) { broken = "acted without the key" }
    if crowded && !out.isEmpty { broken = "a spoiled touch acted" }
    if out.count > 1 { broken = "two things at once" }
    for event in out {
        switch event {
        case .press, .shape: if !lifted { broken = "acted before the lift" }
        case .sliderMoved(_, let d): if !d.isFinite { broken = "bad slider change" }
        case .sliderBegan: break
        }
    }
    if lifted { touching = false; crowded = false }
}
check(broken.isEmpty, "random input: \(broken)")

// The key and click gates against the plainest possible description of each.
g = HoldGate(); c = ClickGate()
var keyDown = false, typed = false, gatesAgree = true, ours = false
for _ in 0..<10_000 {
    switch Int(dice.roll(0, 5)) {
    case 0: g.key(down: true); if !keyDown { typed = false }; keyDown = true
    case 1: g.key(down: false); keyDown = false; typed = false
    case 2: g.otherKeyPressed(); if keyDown { typed = true }
    case 3: ours = dice.roll(0, 1) > 0.5; if c.swallowDown(owned: ours) != ours { gatesAgree = false }
    default: if c.swallowUp() != ours { gatesAgree = false }; ours = false
    }
    if g.active != (keyDown && !typed) { gatesAgree = false }
}
check(gatesAgree, "key and click gates")
print(failures == 0 ? "All \(checks) checks passed" : "\(failures) of \(checks) failed"); exit(failures == 0 ? 0 : 1)
