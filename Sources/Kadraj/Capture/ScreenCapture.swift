import AppKit
import ScreenCaptureKit

enum CaptureError: LocalizedError {
    case noDisplay, noWindow, noFrames

    var errorDescription: String? {
        switch self {
        case .noDisplay: return "Display not found"
        case .noWindow: return "Window not found"
        case .noFrames: return "No frames were recorded"
        }
    }
}

/// A visible application window, as reported by the window server.
struct WindowInfo {
    let id: CGWindowID
    /// Frame in Cocoa global coordinates (origin at the bottom-left of the primary screen).
    let frame: CGRect
    let ownerName: String
    let title: String

    /// On-screen windows ordered front to back.
    static func onScreenWindows() -> [WindowInfo] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let myPID = ProcessInfo.processInfo.processIdentifier
        return list.compactMap { info in
            guard
                let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != myPID,
                let number = info[kCGWindowNumber as String] as? CGWindowID,
                let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                bounds.width >= 40, bounds.height >= 40
            else { return nil }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha <= 0.01 { return nil }
            let frame = CGRect(x: bounds.minX, y: primaryHeight - bounds.maxY, width: bounds.width, height: bounds.height)
            return WindowInfo(
                id: number,
                frame: frame,
                ownerName: info[kCGWindowOwnerName as String] as? String ?? "",
                title: info[kCGWindowName as String] as? String ?? ""
            )
        }
    }
}

@MainActor
enum ScreenCapture {
    static func shareableContent() async throws -> SCShareableContent {
        try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    }

    /// Display filter that hides Kadraj's own windows (except the desktop-icon cover).
    static func filter(display: SCDisplay, content: SCShareableContent) -> SCContentFilter {
        let pid = ProcessInfo.processInfo.processIdentifier
        let keep = DesktopIconHider.shared.windowNumbers
        if let me = content.applications.first(where: { $0.processID == pid }) {
            let keepWindows = content.windows.filter { keep.contains($0.windowID) }
            return SCContentFilter(display: display, excludingApplications: [me], exceptingWindows: keepWindows)
        }
        return SCContentFilter(display: display, excludingWindows: [])
    }

    static func display(for screen: NSScreen, in content: SCShareableContent) throws -> SCDisplay {
        let id = screen.displayID
        guard let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.noDisplay }
        return display
    }

    static func captureScreen(_ screen: NSScreen) async throws -> CGImage {
        let content = try await shareableContent()
        let display = try display(for: screen, in: content)
        let filter = filter(display: display, content: content)
        let config = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        config.width = Int((CGFloat(display.width) * scale).rounded())
        config.height = Int((CGFloat(display.height) * scale).rounded())
        config.showsCursor = false
        config.captureResolution = .best
        config.colorSpaceName = CGColorSpace.sRGB
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    static func captureWindow(id: CGWindowID) async throws -> CGImage {
        let content = try await shareableContent()
        guard let window = content.windows.first(where: { $0.windowID == id }) else { throw CaptureError.noWindow }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        let rect = filter.contentRect
        config.width = max(1, Int((rect.width * scale).rounded()))
        config.height = max(1, Int((rect.height * scale).rounded()))
        config.showsCursor = false
        config.captureResolution = .best
        config.ignoreShadowsSingleWindow = !Settings.windowShadow
        config.shouldBeOpaque = false
        config.colorSpaceName = CGColorSpace.sRGB
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    /// Crops a full-screen capture to `rect` (screen-local points, bottom-left origin).
    nonisolated static func crop(_ image: CGImage, screenSize: CGSize, rect: CGRect) -> CGImage? {
        let sx = CGFloat(image.width) / screenSize.width
        let sy = CGFloat(image.height) / screenSize.height
        let r = CGRect(
            x: rect.minX * sx,
            y: (screenSize.height - rect.maxY) * sy,
            width: rect.width * sx,
            height: rect.height * sy
        ).integral
        return image.cropping(to: r)
    }
}
