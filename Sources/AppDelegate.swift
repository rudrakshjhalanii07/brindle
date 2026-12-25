import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem?
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "slider.vertical.3", accessibilityDescription: "HoldPad")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.item = item

        Controller.shared.startTrackpad()
        if !AXIsProcessTrusted() {
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
        checkPermission()
        let timer = Timer(timeInterval: 1.5, target: self, selector: #selector(checkPermission),
                          userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common) // keeps checking while a menu is open
        self.timer = timer
        // macOS can replace the trackpad device across sleep.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke),
            name: NSWorkspace.didWakeNotification, object: nil)
    }

    @objc private func checkPermission() {
        Controller.shared.releaseIfKeyIsUp()
        Controller.shared.checkTap()
    }
    @objc private func woke() { perform(#selector(restartTrackpad), with: nil, afterDelay: 1) }
    @objc private func restartTrackpad() { Controller.shared.startTrackpad() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let controller = Controller.shared
        let status = !controller.trackpadFound ? "No trackpad found"
            : controller.tapRunning ? "Ready: hold \(controller.holdKey.title)" : "Waiting for Accessibility permission"
        menu.addItem(withTitle: status, action: nil, keyEquivalent: "")
        if !controller.tapRunning { add(menu, "Open Accessibility Settings…", #selector(openSettings)) }
        if !controller.trackpadFound { add(menu, "Look for Trackpad Again", #selector(restartTrackpad)) }
        menu.addItem(.separator())
        for key in HoldKey.allCases {
            let entry = add(menu, "Hold \(key.title)", #selector(chooseKey(_:)))
            entry.representedObject = key.rawValue
            entry.state = key == controller.holdKey ? .on : .off
        }
        menu.addItem(.separator())
        add(menu, "Quit HoldPad", #selector(quit))
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        entry.target = self
        return entry
    }
    @objc private func chooseKey(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let key = HoldKey(rawValue: raw) { Controller.shared.holdKey = key }
    }
    @objc private func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc private func quit() {
        Controller.shared.stopTap()
        MTBridge_Stop()
        NSApp.terminate(nil)
    }
}
