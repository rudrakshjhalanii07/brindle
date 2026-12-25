import AppKit
import os

enum HoldKey: String, CaseIterable {
    case rightCommand, rightOption
    var title: String { self == .rightCommand ? "Right ⌘" : "Right ⌥" }
    /// The bit macOS sets for this physical key, not its left twin.
    var deviceBit: UInt64 { self == .rightCommand ? 0x10 : 0x40 }
    var flag: CGEventFlags { self == .rightCommand ? .maskCommand : .maskAlternate }
}

@MainActor
final class Controller {
    static let shared = Controller()

    private(set) var trackpadFound = false
    private(set) var tapRunning = false
    var holdKey = HoldKey(rawValue: UserDefaults.standard.string(forKey: "holdKey") ?? "") ?? .rightCommand {
        didSet {
            UserDefaults.standard.set(holdKey.rawValue, forKey: "holdKey")
            gate = HoldGate()
            sync()
        }
    }

    var buttons = ButtonChoices(saved: UserDefaults.standard.stringArray(forKey: "buttons") ?? []) {
        didSet { UserDefaults.standard.set(buttons.saved, forKey: "buttons") }
    }

    var shapes = ShapeChoices(saved: UserDefaults.standard.dictionary(forKey: "shapes") as? [String: String] ?? [:]) {
        didSet { UserDefaults.standard.set(shapes.saved, forKey: "shapes") }
    }
    /// How far a slide moves the level.
    var gain: Double {
        get { engine.gain }
        set {
            engine.gain = min(PadEngine.gainRange.upperBound, max(PadEngine.gainRange.lowerBound, newValue))
            UserDefaults.standard.set(engine.gain, forKey: "gain")
        }
    }

    private init() {
        if let saved = UserDefaults.standard.object(forKey: "gain") as? Double, saved.isFinite { gain = saved }
    }

    private var engine = PadEngine()
    private var gate = HoldGate()
    private var clicks = ClickGate()
    private var fingersDown = false
    private var tap: CFMachPort?
    private var generation: UInt64 = 0
    private let log = Logger(subsystem: "dev.brindle.app", category: "permission")
    private var lastHealth = ""
    private lazy var overlay = Overlay()
    let recorder = WindowRecorder()
    let wallpaper = Wallpaper()
    private var overlayTimer: Timer?
    private var brightness: Double?
    private var volume: Double?

    // MARK: Trackpad

    func startTrackpad() {
        MTBridge_Stop()
        generation += 1
        fingersDown = false
        MTBridge_SetFrameCallback(trackpadFrame)
        trackpadFound = MTBridge_Start(generation) > 0
    }

    fileprivate func touches(_ fingers: [Finger], _ token: UInt64) {
        guard token == generation else { return }
        fingersDown = !fingers.isEmpty
        guard engine.held else { return }
        if releaseIfKeyIsUp() { return }
        for event in engine.update(fingers) { perform(event) }
        refreshOverlay()
    }

    /// If the key's release was ever missed, never leave the pointer frozen.
    /// Checked on every touch and on a timer, so a mouse user is not stuck either.
    @discardableResult
    func releaseIfKeyIsUp() -> Bool {
        guard engine.held,
              !CGEventSource.flagsState(.combinedSessionState).contains(holdKey.flag) else { return false }
        gate.key(down: false)
        sync()
        return true
    }

    private func perform(_ event: PadEvent) {
        switch event {
        case .sliderBegan(.left): brightness = Brightness.get()
        case .sliderBegan(.right): volume = Volume.get()
        case .sliderMoved(.left, let change):
            guard let level = brightness else { return }
            brightness = min(1, max(0, level + change))
            Brightness.set(brightness ?? level)
        case .sliderMoved(.right, let change):
            guard let level = volume else { return }
            volume = min(1, max(0, level + change))
            Volume.set(volume ?? level)
        case .press(let index):
            run(buttons.action(at: index))
        case .shape(let shape): run(shapes.action(for: shape))
        }
    }

    private func run(_ action: PadAction) {
        switch action {
        case .previous: MediaKey.previous.press()
        case .playPause: MediaKey.playPause.press()
        case .next: MediaKey.next.press()
        case .mute:
            MediaKey.mute.press()
            // macOS acts on the key a moment later, so look again once it has.
            for delay in [0.08, 0.3] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    MainActor.assumeIsolated { self?.rereadVolume() }
                }
            }
        case .screenshot:
            turnPadOff() // the pointer is needed to choose the area
            SystemAction.screenshotArea()
        case .fullScreenshot:
            turnPadOff() // and take the picture of the pad off the screen first
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { SystemAction.screenshotAll() }
        case .recordWindow:
            // macOS may ask for permission, and that needs the pointer.
            if !CGPreflightScreenCaptureAccess() { turnPadOff() }
            recorder.toggle()
        case .whatsApp:
            turnPadOff()
            SystemAction.openWhatsApp()
        case .privateSafari:
            turnPadOff()
            SystemAction.openPrivateSafari()
        case .desktop: SystemAction.toggleDesktop()
        case .lock:
            turnPadOff() // the key's release may never reach us from the lock screen
            SystemAction.lockScreen()
        case .nothing: break
        }
    }

    private func rereadVolume() {
        guard engine.zone != .slider(.right) else { return } // a slide in progress knows better
        volume = Volume.get()
        refreshOverlay()
    }

    /// Lets go of the pointer now; the pad stays off until the key is pressed again.
    private func turnPadOff() {
        gate.otherKeyPressed()
        sync()
    }

    // MARK: Hold key

    /// Needs Accessibility. Safe to call again until it succeeds.
    func startTap() {
        guard tap == nil, AXIsProcessTrusted() else { return }
        let types: [CGEventType] = [.flagsChanged, .keyDown, .mouseMoved, .leftMouseDown,
                                    .leftMouseUp, .leftMouseDragged, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask,
            callback: inputEvent, userInfo: nil) else { return }
        tap = port
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        tapRunning = true
    }

    /// Run on a timer. macOS can keep calling a running app trusted after its
    /// permission is removed, so this also asks whether the tap is still on and
    /// whether a new one is allowed. Any "no" lets go of all input.
    func checkTap() {
        guard let tap else { startTap(); return }
        let trusted = AXIsProcessTrusted()
        let enabled = CGEvent.tapIsEnabled(tap: tap)
        let allowed = canCreateTap()
        let health = "trusted=\(trusted) enabled=\(enabled) allowed=\(allowed)"
        if health != lastHealth {
            lastHealth = health
            log.notice("\(health, privacy: .public) held=\(self.engine.held, privacy: .public)")
        }
        if !(trusted && enabled && allowed) { stopTap() }
    }

    /// Makes a tap that is thrown away unused. macOS refuses it without permission.
    private func canCreateTap() -> Bool {
        guard let probe = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
            options: .defaultTap, eventsOfInterest: CGEventMask(1) << CGEventMask(CGEventType.flagsChanged.rawValue),
            callback: { _, _, event, _ in Unmanaged.passUnretained(event) }, userInfo: nil) else { return false }
        CGEvent.tapEnable(tap: probe, enable: false)
        CFMachPortInvalidate(probe)
        return true
    }

    /// Permission was taken away: let go of all input at once.
    func stopTap() {
        gate.key(down: false)
        sync()
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        tap = nil
        tapRunning = false
    }

    fileprivate func shouldSwallow(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            gate.key(down: false)
            sync()
            if AXIsProcessTrusted(), let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        case .flagsChanged:
            gate.key(down: event.flags.rawValue & holdKey.deviceBit != 0)
            sync()
            return false
        case .keyDown:
            gate.otherKeyPressed()
            sync()
            return false
        case .leftMouseDown:
            if clicks.swallowDown(owned: engine.ownsClick) { return true }
            engine.middleClicked()
            plain(event)
            return false
        case .leftMouseUp:
            if clicks.swallowUp() { return true }
            plain(event)
            return false
        case .mouseMoved, .leftMouseDragged:
            return engine.held
        case .scrollWheel:
            plain(event)
            return false
        default:
            return false
        }
    }

    /// While the pad is on, a click is a click and not a ⌘-click.
    private func plain(_ event: CGEvent) {
        guard engine.held else { return }
        event.flags = CGEventFlags(rawValue: event.flags.rawValue & ~(holdKey.flag.rawValue | holdKey.deviceBit))
    }

    private func sync() {
        guard gate.active != engine.held else { return }
        engine.setHeld(gate.active, fingersDown: fingersDown)
        CGAssociateMouseAndMouseCursorPosition(engine.held ? 0 : 1) // hold the pointer still
        overlayTimer?.invalidate()
        overlayTimer = nil
        if engine.held {
            // A short wait, so ordinary shortcuts don't flash the picture.
            overlayTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { _ in
                MainActor.assumeIsolated { Controller.shared.showOverlay() }
            }
        } else {
            overlay.hide()
        }
    }

    private func showOverlay() {
        guard engine.held else { return }
        brightness = Brightness.get()
        volume = Volume.get()
        refreshOverlay()
        overlay.show()
        wallpaper.refresh()
    }

    func refreshOverlay() {
        guard engine.held else { return }
        overlay.update(PadPicture(layout: engine.layout, buttons: buttons, shapes: shapes, zone: engine.zone, finger: engine.finger,
                                  line: engine.line, preview: engine.preview, brightness: brightness, volume: volume,
                                  recording: recorder.active, palette: wallpaper.palette))
    }
}

// These two are called by macOS, so they sit outside the main-thread class.

/// Runs on the trackpad's own thread: copy the touches, then hop to main.
private func trackpadFrame(_ count: Int32, _ contacts: UnsafePointer<MTBridgeContact>?,
                           _ time: Double, _ token: UInt64) {
    var fingers: [Finger] = []
    if let contacts {
        for i in 0..<Int(count) {
            fingers.append(Finger(id: contacts[i].identifier, x: Double(contacts[i].x), y: Double(contacts[i].y)))
        }
    }
    let copy = fingers
    DispatchQueue.main.async {
        MainActor.assumeIsolated { Controller.shared.touches(copy, token) }
    }
}

/// Runs on the main run loop, where the tap is installed.
private func inputEvent(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent,
                        _ info: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    let swallow = MainActor.assumeIsolated { Controller.shared.shouldSwallow(type, event) }
    return swallow ? nil : Unmanaged.passUnretained(event)
}
