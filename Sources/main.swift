import AppKit

// Kept in a global because NSApplication does not hold on to its delegate.
let delegate = MainActor.assumeIsolated { AppDelegate() }
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.accessory) // menu bar only, no Dock icon
NSApplication.shared.run()
