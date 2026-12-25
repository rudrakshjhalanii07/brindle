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
    var action: PadAction {
        switch self {
        case .circle: return .screenshot
        case .v: return .desktop
        case .l: return .lock
        case .m: return .mute
        case .w: return .whatsApp
        case .d: return .privateSafari
        }
    }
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
