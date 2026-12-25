import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem?
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.item = item

        showIcon()
        Controller.shared.recorder.onChange = { [weak self] in
            self?.showIcon()
            Controller.shared.refreshOverlay()
        }
        Controller.shared.wallpaper.onChange = { Controller.shared.refreshOverlay() }
        Controller.shared.wallpaper.refresh()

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

    /// Brindle's mark, or a red dot while a window is being recorded.
    private func showIcon() {
        let recording = Controller.shared.recorder.active
        item?.button?.image = recording
            ? NSImage(systemSymbolName: "record.circle.fill", accessibilityDescription: "Brindle, recording")?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [.white, .systemRed]))
            : Mark.menuBar()
        item?.button?.setAccessibilityLabel(recording ? "Brindle, recording" : "Brindle")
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
        if controller.recorder.active { add(menu, "Stop Recording", #selector(stopRecording)) }
        if let problem = controller.recorder.problem {
            menu.addItem(withTitle: problem, action: nil, keyEquivalent: "")
            if !CGPreflightScreenCaptureAccess() { add(menu, "Open Screen Recording Settings…", #selector(openRecordingSettings)) }
        }
        if !controller.tapRunning { add(menu, "Open Accessibility Settings…", #selector(openSettings)) }
        if !controller.trackpadFound { add(menu, "Look for Trackpad Again", #selector(restartTrackpad)) }
        menu.addItem(.separator())
        for key in HoldKey.allCases {
            let entry = add(menu, "Hold \(key.title)", #selector(chooseKey(_:)))
            entry.representedObject = key.rawValue
            entry.state = key == controller.holdKey ? .on : .off
        }
        menu.addItem(.separator())
        for (index, name) in ButtonChoices.names.enumerated() {
            let current = controller.buttons.action(at: index)
            let choices = NSMenu()
            for action in PadAction.allCases {
                let entry = add(choices, action.title, #selector(chooseAction(_:)))
                entry.tag = index
                entry.representedObject = action.rawValue
                entry.state = action == current ? .on : .off
            }
            menu.addItem(withTitle: "\(name): \(current.title)", action: nil, keyEquivalent: "").submenu = choices
        }
        menu.addItem(.separator())
        add(menu, "Quit Brindle", #selector(quit))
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
    @objc private func chooseAction(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let action = PadAction(rawValue: raw) {
            Controller.shared.buttons.set(action, at: sender.tag)
        }
    }
    @objc private func stopRecording() { Controller.shared.recorder.stopNow() }
    @objc private func openSettings() { openPrivacy("Privacy_Accessibility") }
    @objc private func openRecordingSettings() { openPrivacy("Privacy_ScreenCapture") }
    private func openPrivacy(_ page: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Closes a recording properly before quitting, so its file is not lost.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Controller.shared.stopTap()
        guard Controller.shared.recorder.active else { return .terminateNow }
        Controller.shared.recorder.finish { NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }
    @objc private func quit() {
        Controller.shared.stopTap()
        MTBridge_Stop()
        NSApp.terminate(nil)
    }
}
