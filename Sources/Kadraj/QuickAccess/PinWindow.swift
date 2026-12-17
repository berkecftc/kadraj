import AppKit

/// Keeps a screenshot floating above all other windows.
@MainActor
final class PinWindowController: NSObject, NSWindowDelegate {
    private static var open: [PinWindowController] = []

    private let panel: PinPanel
    private let image: CGImage
    private let scale: CGFloat

    static func show(image: CGImage, scale: CGFloat) {
        let controller = PinWindowController(image: image, scale: scale)
        open.append(controller)
        controller.panel.orderFrontRegardless()
        controller.panel.makeKey()
    }

    static func closeAll() {
        for c in open { c.panel.close() }
    }

    private init(image: CGImage, scale: CGFloat) {
        self.image = image
        self.scale = scale

        let screen = NSScreen.withMouse
        var size = NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        let maxW = screen.visibleFrame.width * 0.6, maxH = screen.visibleFrame.height * 0.6
        let fit = min(1, maxW / size.width, maxH / size.height)
        size = NSSize(width: size.width * fit, height: size.height * fit)
        let origin = NSPoint(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.midY - size.height / 2)

        panel = PinPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()

        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self

        let view = PinView(frame: NSRect(origin: .zero, size: size), image: image)
        view.autoresizingMask = [.width, .height]
        view.onClose = { [weak self] in self?.panel.close() }
        view.makeMenu = { [weak self] in self?.contextMenu() ?? NSMenu() }
        view.aspect = size.width / size.height
        panel.contentView = view
    }

    func windowWillClose(_ notification: Notification) {
        Self.open.removeAll { $0 === self }
    }

    private func contextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ClosureMenuItem(L("Copy"), symbol: "doc.on.doc", modifiers: []) { [weak self] in
            guard let self else { return }
            Clipboard.copy(self.image, scale: self.scale)
            Toast.show(L("Copied to clipboard"), symbol: "doc.on.clipboard.fill")
        })
        menu.addItem(ClosureMenuItem(L("Save"), symbol: "square.and.arrow.down", modifiers: []) { [weak self] in
            guard let self else { return }
            if (try? FileSaver.save(self.image, scale: self.scale)) != nil {
                Toast.show(L("Saved to %@", FileSaver.saveDirectoryDisplayName))
            }
        })
        menu.addItem(ClosureMenuItem(L("Annotate"), symbol: "pencil.tip", modifiers: []) { [weak self] in
            guard let self else { return }
            EditorWindowController.open(image: self.image, scale: self.scale)
            self.panel.close()
        })
        let opacity = NSMenuItem(title: L("Opacity"), action: nil, keyEquivalent: "")
        opacity.image = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: nil)
        let sub = NSMenu()
        for value in [100, 75, 50, 25] {
            let item = ClosureMenuItem("\(value)%", modifiers: []) { [weak self] in
                self?.panel.alphaValue = CGFloat(value) / 100
            }
            item.state = Int((panel.alphaValue * 100).rounded()) == value ? .on : .off
            sub.addItem(item)
        }
        opacity.submenu = sub
        menu.addItem(opacity)
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(L("Close"), symbol: "xmark", modifiers: []) { [weak self] in
            self?.panel.close()
        })
        return menu
    }
}

final class PinPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class PinView: NSView {
    private let image: CGImage
    var onClose: (() -> Void)?
    var makeMenu: (() -> NSMenu)?
    var aspect: CGFloat = 1
    private var hover = false
    private var trackingArea: NSTrackingArea?

    init(frame: NSRect, image: CGImage) {
        self.image = image
        super.init(frame: frame)
        toolTip = L("Scroll to resize · ⌥ scroll for opacity · double-click or Esc to close")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let a = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(a)
        trackingArea = a
    }

    override func mouseEntered(with event: NSEvent) { hover = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hover = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let path = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
        ctx.saveGState()
        path.addClip()
        ctx.interpolationQuality = .high
        ctx.draw(image, in: bounds)
        ctx.restoreGState()
        let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        (hover ? NSColor.controlAccentColor : NSColor.white.withAlphaComponent(0.25)).setStroke()
        border.lineWidth = hover ? 2 : 1
        border.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        if event.clickCount == 2 {
            onClose?()
        } else {
            window?.performDrag(with: event)
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onClose?() } else { super.keyDown(with: event) }
    }

    override func scrollWheel(with event: NSEvent) {
        guard let window else { return }
        let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY * 0.01 : event.scrollingDeltaY * 0.05
        if event.modifierFlags.contains(.option) {
            window.alphaValue = min(1, max(0.15, window.alphaValue + delta))
            return
        }
        var frame = window.frame
        let newWidth = min(max(frame.width * (1 + delta), 80), 4000)
        let newHeight = newWidth / aspect
        frame.origin.x -= (newWidth - frame.width) / 2
        frame.origin.y -= (newHeight - frame.height) / 2
        frame.size = NSSize(width: newWidth, height: newHeight)
        window.setFrame(frame, display: true)
    }

    override func menu(for event: NSEvent) -> NSMenu? { makeMenu?() }
}
