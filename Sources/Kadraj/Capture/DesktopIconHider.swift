import AppKit

/// Hides desktop icons by covering them with a window that shows the wallpaper.
@MainActor
final class DesktopIconHider {
    static let shared = DesktopIconHider()

    private(set) var isHidden = false
    private var windows: [NSWindow] = []
    private var observer: NSObjectProtocol?

    var windowNumbers: Set<CGWindowID> {
        Set(windows.map { CGWindowID($0.windowNumber) })
    }

    func toggle() { setHidden(!isHidden) }

    func setHidden(_ hidden: Bool) {
        guard hidden != isHidden else { return }
        isHidden = hidden
        if hidden {
            buildWindows()
            observer = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { _ in
                MainActor.assumeIsolated {
                    DesktopIconHider.shared.rebuild()
                }
            }
        } else {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            windows.forEach { $0.orderOut(nil) }
            windows.removeAll()
        }
    }

    private func rebuild() {
        guard isHidden else { return }
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        buildWindows()
    }

    private func buildWindows() {
        let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        for screen in NSScreen.screens {
            let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.level = level
            w.ignoresMouseEvents = true
            w.hasShadow = false
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            w.backgroundColor = .black

            let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor.black.cgColor
            if let url = NSWorkspace.shared.desktopImageURL(for: screen),
               let image = NSImage(contentsOf: url) {
                view.layer?.contents = image
                view.layer?.contentsGravity = .resizeAspectFill
            }
            w.contentView = view
            w.setFrame(screen.frame, display: false)
            w.orderFront(nil)
            windows.append(w)
        }
    }
}
