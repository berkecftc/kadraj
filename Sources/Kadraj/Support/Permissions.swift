import AppKit

@MainActor
enum Permissions {
    static var hasScreenCapture: Bool { CGPreflightScreenCaptureAccess() }

    /// Asks the system for screen-recording access on first launch.
    static func requestOnLaunchIfNeeded() {
        guard !hasScreenCapture, !Settings.askedScreenPermission else { return }
        Settings.askedScreenPermission = true
        CGRequestScreenCaptureAccess()
    }

    /// Returns true if capturing can go ahead. Otherwise explains how to grant access.
    static func ensureScreenCapture() -> Bool {
        if hasScreenCapture { return true }
        if !Settings.askedScreenPermission {
            Settings.askedScreenPermission = true
            if CGRequestScreenCaptureAccess() { return true }
            return false
        }
        // Registers this build in the System Settings list even if an older build was approved.
        if CGRequestScreenCaptureAccess() { return true }
        showDeniedAlert()
        return false
    }

    static func showDeniedAlert() {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("Screen Recording permission required")
        alert.informativeText = L("Kadraj needs permission to capture your screen.\n\nOpen System Settings → Privacy & Security → Screen & System Audio Recording, turn on Kadraj, then quit and reopen the app.")
        alert.addButton(withTitle: L("Open System Settings"))
        alert.addButton(withTitle: L("Cancel"))
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
