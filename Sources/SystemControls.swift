import AppKit
import AudioToolbox
import CoreAudio

enum Volume {
    private static func device() -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != 0 else { return nil }
        return id
    }
    private static func property(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    /// What you can hear: 0 while muted, because macOS keeps the old level underneath.
    /// nil when the output has no software volume, such as many HDMI monitors.
    static func get() -> Double? {
        guard let id = device() else { return nil }
        if muted(id) { return 0 }
        var address = property(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return Double(value)
    }

    private static func muted(_ id: AudioObjectID) -> Bool {
        var address = property(kAudioDevicePropertyMute)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectHasProperty(id, &address)
            && AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr && value != 0
    }

    static func set(_ level: Double) {
        guard let id = device() else { return }
        var address = property(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var value = Float32(level)
        AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        var muteAddress = property(kAudioDevicePropertyMute)
        var mute: UInt32 = level <= 0.001 ? 1 : 0
        if AudioObjectHasProperty(id, &muteAddress) {
            AudioObjectSetPropertyData(id, &muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &mute)
        }
    }
}

/// macOS has no public brightness call, so this uses the DisplayServices framework.
enum Brightness {
    private typealias Getter = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setter = @convention(c) (UInt32, Float) -> Int32
    private static let library = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static let getter: Getter? = library.flatMap { dlsym($0, "DisplayServicesGetBrightness") }
        .map { unsafeBitCast($0, to: Getter.self) }
    private static let setter: Setter? = library.flatMap { dlsym($0, "DisplayServicesSetBrightness") }
        .map { unsafeBitCast($0, to: Setter.self) }

    static func get() -> Double? {
        var value: Float = 0
        guard let getter, getter(CGMainDisplayID(), &value) == 0 else { return nil }
        return Double(value)
    }
    static func set(_ level: Double) { _ = setter?(CGMainDisplayID(), Float(level)) }
}

enum MediaKey: Int {
    case mute = 7, playPause = 16, next = 17, previous = 18

    /// Sends the same event as the keyboard's media key.
    func press() {
        for state in [0xA, 0xB] { // down, up
            NSEvent.otherEvent(with: .systemDefined, location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)), timestamp: 0,
                windowNumber: 0, context: nil, subtype: 8,
                data1: (rawValue << 16) | (state << 8), data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }
}

/// Actions that are not media keys.
enum SystemAction {
    // The standard shortcuts, so screenshots need no screen recording permission.
    static func screenshotArea() { shiftCommand(21) { $0.post(tap: .cghidEventTap) } } // ⇧⌘4
    static func screenshotAll() { shiftCommand(20) { $0.post(tap: .cghidEventTap) } }  // ⇧⌘3

    private static func shiftCommand(_ key: CGKeyCode, send: (CGEvent) -> Void) {
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down) else { return }
            event.flags = [.maskCommand, .maskShift]
            send(event)
        }
    }

    /// The app, or its website if it is not installed.
    static func openWhatsApp() {
        let workspace = NSWorkspace.shared
        if let app = workspace.urlForApplication(withBundleIdentifier: "net.whatsapp.WhatsApp") {
            workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        } else if let site = URL(string: "https://web.whatsapp.com") {
            workspace.open(site)
        }
    }

    /// Brings Safari forward, then presses its own ⇧⌘N. The keys go to Safari alone,
    /// and only once it is in front.
    @MainActor
    static func openPrivateSafari() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") else { return }
        Task { @MainActor in
            guard let safari = try? await NSWorkspace.shared.openApplication(
                at: url, configuration: NSWorkspace.OpenConfiguration()) else { return }
            for _ in 0..<50 {
                try? await Task.sleep(for: .milliseconds(100))
                guard safari.isFinishedLaunching, safari.isActive else { continue }
                try? await Task.sleep(for: .milliseconds(250)) // its menus are ready a moment later
                shiftCommand(45) { $0.postToPid(safari.processIdentifier) } // 45 is the N key
                return
            }
        }
    }

    // macOS has no public call for these two. If one is missing, the action does nothing.

    static func toggleDesktop() {
        typealias Call = @convention(c) (CFString, Int32) -> Int32
        guard let call = symbol("CoreDockSendNotification",
            in: "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices") else { return }
        _ = unsafeBitCast(call, to: Call.self)("com.apple.showdesktop.awake" as CFString, 0)
    }

    /// Not ⌃⌘Q: if the ⌃ were ever lost, that would quit the front app.
    static func lockScreen() {
        typealias Call = @convention(c) () -> Int32
        guard let call = symbol("SACLockScreenImmediate",
            in: "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login") else { return }
        _ = unsafeBitCast(call, to: Call.self)()
    }

    private static func symbol(_ name: String, in path: String) -> UnsafeMutableRawPointer? {
        dlopen(path, RTLD_NOW).flatMap { dlsym($0, name) }
    }
}
