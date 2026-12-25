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
    var gain = 1.35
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
    /// Set when a touch is not ours; everything is ignored until all fingers lift.
    private var waitForLift = false

    /// True while a press on the trackpad belongs to a slider or button,
    /// so it must not also click whatever is under the pointer.
    var ownsClick: Bool {
        guard held, let zone else { return false }
        return zone != .middle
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
            return []
        }
    }

    private mutating func lift() -> [PadEvent] {
        defer { clear(); waitForLift = false }
        if !waitForLift, !wandered, case .button(let index)? = zone { return [.press(index)] }
        return []
    }

    private mutating func clear() {
        zone = nil; finger = nil; start = nil
        sliding = false; wandered = false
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
