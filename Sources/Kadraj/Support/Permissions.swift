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
        showDeniedAlert()
        return false
    }

    static func showDeniedAlert() {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Screen Recording permission required"
        alert.informativeText = """
        Kadraj needs permission to capture your screen.

        Open System Settings → Privacy & Security → Screen & System Audio Recording, \
        turn on Kadraj, then quit and reopen the app.
        """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
