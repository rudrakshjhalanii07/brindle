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
print(failures == 0 ? "All \(checks) checks passed" : "\(failures) of \(checks) failed"); exit(failures == 0 ? 0 : 1)
