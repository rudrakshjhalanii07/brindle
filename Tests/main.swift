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
let nothing: [(String, [Spot])] = [
    ("line across", stroke([(0.4, 0.4), (1.1, 0.4)])), ("line down", stroke([(0.8, 0.7), (0.8, 0.1)])),
    ("diagonal", stroke([(0.4, 0.7), (1.0, 0.1)])), ("tiny circle", round(0, 360, w: 0.05, h: 0.05)),
    ("half circle", round(0, 180)), ("C", round(50, 310)), ("U", round(180, 360, w: 0.2, h: 0.4)), ("two loops", round(0, 720)),
    ("triangle", stroke([(0.8, 0.65), (0.55, 0.2), (1.05, 0.2), (0.8, 0.65)])),
    ("upside-down V", stroke([(0.6, 0.2), (0.8, 0.65), (1.0, 0.2)])),
    ("tick", stroke([(0.6, 0.35), (0.7, 0.2), (1.0, 0.7)])),
    ("backward L", stroke([(0.9, 0.65), (0.9, 0.2), (0.6, 0.2)])), ("L from its foot", stroke(ell.reversed())),
    ("Z", stroke([(0.5, 0.65), (1.0, 0.65), (0.5, 0.2), (1.0, 0.2)])),
    ("W", stroke([(0.4, 0.65), (0.55, 0.2), (0.7, 0.6), (0.85, 0.2), (1.0, 0.65)])),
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
print(failures == 0 ? "All \(checks) checks passed" : "\(failures) of \(checks) failed"); exit(failures == 0 ? 0 : 1)
