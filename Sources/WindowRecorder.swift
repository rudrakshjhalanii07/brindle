import AppKit
import ScreenCaptureKit

/// Records the front window to ~/Movies/Brindle. Press once to start, again to stop.
@MainActor
final class WindowRecorder: NSObject {
    private enum State { case idle, starting, recording, stopping }
    private var state = State.idle { didSet { onChange() } }
    private var stream: SCStream?
    private var output: AnyObject? // SCRecordingOutput, which needs macOS 15
    private var file: URL?
    private var stopWanted = false
    private var whenDone: [() -> Void] = []
    private(set) var problem: String?
    var onChange: () -> Void = {}
    var active: Bool { state != .idle }

    func toggle() {
        switch state {
        case .idle: start()
        case .starting: stopWanted = true
        case .recording: stop()
        case .stopping: break
        }
    }

    func stopNow() {
        if state == .starting { stopWanted = true } else { stop() }
    }

    /// For quitting: runs `then` once the file is closed.
    func finish(then: @escaping () -> Void) {
        guard active else { then(); return }
        whenDone.append(then)
        stopNow()
    }

    private func start() {
        guard #available(macOS 15, *) else { problem = "Recording needs macOS 15 or later"; onChange(); return }
        guard CGPreflightScreenCaptureAccess() else {
            problem = "Allow Screen Recording, then reopen Brindle"
            onChange()
            CGRequestScreenCaptureAccess()
            return
        }
        guard let id = Self.frontWindow() else { problem = "No window to record"; onChange(); return }
        problem = nil
        stopWanted = false
        state = .starting
        Task {
            do { try await begin(id) } catch { end("Recording failed: \(error.localizedDescription)") }
        }
    }

    @available(macOS 15, *)
    private func begin(_ id: CGWindowID) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: { $0.windowID == id }) else { end("That window has closed"); return }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        let scale = Double(filter.pointPixelScale)
        config.width = max(2, Int(window.frame.width * scale) / 2 * 2) // video sizes must be even
        config.height = max(2, Int(window.frame.height * scale) / 2 * 2)
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)

        let folder = URL.moviesDirectory.appending(path: "Brindle")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let url = folder.appending(path: "Window \(stamp.string(from: Date())).mp4")
        let settings = SCRecordingOutputConfiguration()
        settings.outputURL = url
        settings.outputFileType = .mp4

        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        let output = SCRecordingOutput(configuration: settings, delegate: self)
        try stream.addRecordingOutput(output)
        self.stream = stream
        self.output = output
        file = url
        try await stream.startCapture()
        guard state == .starting else { return }
        state = .recording
        if stopWanted { stop() }
    }

    private func stop() {
        guard state == .recording, let stream else { return }
        state = .stopping
        Task {
            do { try await stream.stopCapture() } catch { end(nil) }
            // The file is closed in recordingOutputDidFinishRecording. Don't wait for it for ever.
            try? await Task.sleep(for: .seconds(5))
            if self.stream === stream { end(nil) }
        }
    }

    /// Safe to call twice: only the first call for a recording does anything.
    private func end(_ trouble: String?) {
        guard state != .idle else { return }
        let done = file
        stream = nil; output = nil; file = nil
        problem = trouble
        state = .idle
        if whenDone.isEmpty, let done, FileManager.default.fileExists(atPath: done.path) {
            NSWorkspace.shared.activateFileViewerSelecting([done])
        }
        let waiting = whenDone
        whenDone = []
        waiting.forEach { $0() }
    }

    /// The frontmost ordinary window of the app in use. macOS lists windows front to back.
    private static func frontWindow() -> CGWindowID? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[CFString: Any]] else { return nil }
        for entry in list {
            guard entry[kCGWindowOwnerPID] as? Int32 == app.processIdentifier, entry[kCGWindowLayer] as? Int == 0,
                  let bounds = entry[kCGWindowBounds] as? [String: Any],
                  let width = bounds["Width"] as? Double, let height = bounds["Height"] as? Double,
                  width > 80, height > 80 else { continue }
            return entry[kCGWindowNumber] as? CGWindowID
        }
        return nil
    }
}

// macOS calls these on its own threads.
extension WindowRecorder: SCStreamDelegate {
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        let ended = ObjectIdentifier(stream)
        Task { @MainActor in
            // Usually the window was closed. Give the file a moment to finish.
            try? await Task.sleep(for: .seconds(1))
            if let now = self.stream, ObjectIdentifier(now) == ended { self.end(nil) }
        }
    }
}

@available(macOS 15, *)
extension WindowRecorder: SCRecordingOutputDelegate {
    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        let ended = ObjectIdentifier(recordingOutput)
        Task { @MainActor in
            if let now = self.output, ObjectIdentifier(now) == ended { self.end(nil) }
        }
    }
    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        let ended = ObjectIdentifier(recordingOutput), message = error.localizedDescription
        Task { @MainActor in
            if let now = self.output, ObjectIdentifier(now) == ended { self.end("Recording failed: \(message)") }
        }
    }
}
