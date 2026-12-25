import AppKit
import ScreenCaptureKit

/// Finds the wallpaper's colour. Nothing is saved or sent anywhere.
@MainActor
final class Wallpaper {
    private(set) var palette = Palette.amber
    var onChange: () -> Void = {}
    private var lastFile = ""
    private var lastCheck = Date.distantPast
    private var busy = false

    /// Cheap to call often: it looks at most every ten seconds, and only reads a new picture.
    func refresh() {
        guard !busy, Date().timeIntervalSince(lastCheck) > 10, let screen = NSScreen.main else { return }
        lastCheck = Date()
        let url = NSWorkspace.shared.desktopImageURL(for: screen)
        // macOS names this file when it won't say what is really showing, as with moving wallpapers.
        let known = url.map { $0.lastPathComponent != "DefaultDesktop.heic" } ?? false
        let file = known ? url : nil
        if let file, file.absoluteString == lastFile { return }
        busy = true
        Task {
            var found: Palette?
            if let file { found = await Task.detached { Wallpaper.read(file) }.value }
            if found != nil, let file { lastFile = file.absoluteString }
            if found == nil, CGPreflightScreenCaptureAccess() { found = await Wallpaper.look() }
            if found == nil { found = Wallpaper.systemAccent() }
            busy = false
            if let found, found != palette { palette = found; onChange() }
        }
    }

    nonisolated static func read(_ url: URL) -> Palette? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 96]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return Palette.from(pixels(image))
    }

    /// A tiny picture of the wallpaper alone, used only if screen recording is already allowed.
    private nonisolated static func look() async -> Palette? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) else { return nil }
        let desktop = Int(CGWindowLevelForKey(.desktopWindow))
        let windows = content.windows.filter { $0.windowLayer <= desktop }
        guard !windows.isEmpty else { return nil }
        let config = SCStreamConfiguration()
        config.width = 96; config.height = 60; config.showsCursor = false
        guard let image = try? await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(display: display, including: windows), configuration: config) else { return nil }
        return Palette.from(pixels(image))
    }

    private static func systemAccent() -> Palette? {
        guard let c = NSColor.controlAccentColor.usingColorSpace(.sRGB) else { return nil }
        return Palette.from([RGB(c.redComponent, c.greenComponent, c.blueComponent)])
    }

    private nonisolated static func pixels(_ image: CGImage) -> [RGB] {
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return stride(from: 0, to: bytes.count, by: 4).map {
            RGB(Double(bytes[$0]) / 255, Double(bytes[$0 + 1]) / 255, Double(bytes[$0 + 2]) / 255)
        }
    }
}
