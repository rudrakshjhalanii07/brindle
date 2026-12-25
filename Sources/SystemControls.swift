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

    /// nil when the output has no software volume, such as many HDMI monitors.
    static func get() -> Double? {
        guard let id = device() else { return nil }
        var address = property(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return Double(value)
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
    case playPause = 16, next = 17, previous = 18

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

/// What the drawn shapes do.
enum ShapeAction {
    /// Presses ⇧⌘4, the standard shortcut, so HoldPad needs no screen recording permission.
    static func screenshotArea() {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 21, keyDown: down) // 21 is the 4 key
            event?.flags = [.maskCommand, .maskShift]
            event?.post(tap: .cghidEventTap)
        }
    }

    // macOS has no public call for these two. If one is missing, the shape does nothing.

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
