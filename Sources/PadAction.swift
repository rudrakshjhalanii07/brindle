import Foundation

/// Everything a button or shape can do. The raw values are saved, so don't rename them.
enum PadAction: String, CaseIterable {
    case previous, playPause, next, mute, screenshot, fullScreenshot, recordWindow
    case desktop, lock, whatsApp, privateSafari, nothing

    var title: String {
        switch self {
        case .previous: return "Previous Track"
        case .playPause: return "Play or Pause"
        case .next: return "Next Track"
        case .mute: return "Mute"
        case .screenshot: return "Screenshot of an Area"
        case .fullScreenshot: return "Screenshot of the Full Screen"
        case .recordWindow: return "Record Current Window"
        case .whatsApp: return "Open WhatsApp"
        case .privateSafari: return "Private Safari Window"
        case .desktop: return "Show Desktop"
        case .lock: return "Lock Screen"
        case .nothing: return "Nothing"
        }
    }

    /// An SF Symbols name; nil draws an empty button.
    var icon: String? {
        switch self {
        case .previous: return "backward.fill"
        case .playPause: return "playpause.fill"
        case .next: return "forward.fill"
        case .mute: return "speaker.slash.fill"
        case .screenshot: return "camera.viewfinder"
        case .fullScreenshot: return "camera.fill"
        case .recordWindow: return "record.circle"
        case .whatsApp: return "message.fill"
        case .privateSafari: return "eyeglasses"
        case .desktop: return "menubar.dock.rectangle"
        case .lock: return "lock.fill"
        case .nothing: return nil
        }
    }
}

extension Shape {
    var title: String {
        switch self {
        case .circle: return "Circle"
        case .v, .l, .m, .w, .d: return rawValue.uppercased()
        }
    }

    /// How to draw it, for the settings window. The tests check that each one reads as itself.
    var example: [Spot] {
        func bow(_ from: Double, _ to: Double, _ x: Double, _ y: Double, _ r: Double) -> [(Double, Double)] {
            (0...30).map { let a = (from + (to - from) * Double($0) / 30) * .pi / 180; return (x + r * cos(a), y + r * sin(a)) }
        }
        let corners: [(Double, Double)]
        switch self {
        case .circle: corners = bow(90, 440, 0.8, 0.42, 0.2)
        case .v: corners = [(0.62, 0.62), (0.8, 0.22), (0.98, 0.62)]
        case .l: corners = [(0.67, 0.62), (0.67, 0.22), (0.94, 0.22)]
        case .m: corners = [(0.55, 0.22), (0.67, 0.62), (0.8, 0.32), (0.93, 0.62), (1.05, 0.22)]
        case .w: corners = [(0.55, 0.62), (0.67, 0.22), (0.8, 0.52), (0.93, 0.22), (1.05, 0.62)]
        case .d: corners = [(0.66, 0.22), (0.66, 0.62)] + bow(90, -90, 0.74, 0.42, 0.2) + [(0.66, 0.22)]
        }
        var spots: [Spot] = []
        for (a, b) in zip(corners, corners.dropFirst()) {
            let n = max(1, Int(hypot(b.0 - a.0, b.1 - a.1) / 0.02))
            for i in 0..<n {
                let t = Double(i) / Double(n)
                spots.append(Spot(x: (a.0 + (b.0 - a.0) * t) / ShapeReader.aspect, y: a.1 + (b.1 - a.1) * t))
            }
        }
        let end = corners[corners.count - 1]
        return spots + [Spot(x: end.0 / ShapeReader.aspect, y: end.1)]
    }
}

/// What each shape does.
struct ShapeChoices: Equatable {
    static let standard: [Shape: PadAction] = [.circle: .screenshot, .v: .desktop, .l: .lock,
                                               .m: .mute, .w: .whatsApp, .d: .privateSafari]
    private var actions = standard

    init() {}
    /// Anything missing or unknown in the saved list keeps that shape's standard action.
    init(saved: [String: String]) {
        for (name, raw) in saved {
            if let shape = Shape(rawValue: name), let action = PadAction(rawValue: raw) { actions[shape] = action }
        }
    }
    var saved: [String: String] {
        Dictionary(uniqueKeysWithValues: actions.map { ($0.key.rawValue, $0.value.rawValue) })
    }
    mutating func set(_ action: PadAction, for shape: Shape) { actions[shape] = action }
    func action(for shape: Shape) -> PadAction { actions[shape] ?? .nothing }
}

/// What each top button does, from left to right.
struct ButtonChoices: Equatable {
    static let names = ["Left Button", "Middle Button", "Right Button"]
    static let standard: [PadAction] = [.recordWindow, .playPause, .fullScreenshot]
    private(set) var actions = standard

    init() {}
    /// Anything missing or unknown in the saved list falls back to that button's standard action.
    init(saved: [String]) {
        for (index, raw) in saved.prefix(actions.count).enumerated() {
            if let action = PadAction(rawValue: raw) { actions[index] = action }
        }
    }
    var saved: [String] { actions.map(\.rawValue) }

    mutating func set(_ action: PadAction, at index: Int) {
        if actions.indices.contains(index) { actions[index] = action }
    }
    func action(at index: Int) -> PadAction { actions.indices.contains(index) ? actions[index] : .nothing }
}
