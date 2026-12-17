import AppKit

enum OverlayMode { case area, window }

enum OverlayResult {
    /// `rect` is in screen-local points with a bottom-left origin.
    case area(screen: NSScreen, rect: CGRect)
    case window(WindowInfo)
    case cancelled
}

/// Full-screen crosshair overlay used to pick an area or a window on every display.
@MainActor
final class SelectionOverlay {
    private(set) var mode: OverlayMode
    let allowsWindowMode: Bool
    let showsMagnifier: Bool
    let hint: String
    private(set) var hoveredWindow: WindowInfo?
    private(set) var isDragging = false

    private var windows: [OverlayWindow] = []
    private var windowList: [WindowInfo] = []
    private let frozen: [CGDirectDisplayID: CGImage]
    private let completion: (OverlayResult) -> Void
    private var finished = false

    init(mode: OverlayMode, frozen: [CGDirectDisplayID: CGImage], allowsWindowMode: Bool, showsMagnifier: Bool, hint: String, completion: @escaping (OverlayResult) -> Void) {
        self.mode = mode
        self.frozen = frozen
        self.allowsWindowMode = allowsWindowMode
        self.showsMagnifier = showsMagnifier
        self.hint = hint
        self.completion = completion
    }

    func begin() {
        windowList = WindowInfo.onScreenWindows()
        for screen in NSScreen.screens {
            windows.append(OverlayWindow(screen: screen, frozen: frozen[screen.displayID], overlay: self))
        }
        NSApp.activate()
        let mouseScreen = NSScreen.withMouse
        for w in windows { w.orderFrontRegardless() }
        (windows.first { $0.screenRef == mouseScreen } ?? windows.first)?.makeKey()
        updateHover()
        NSCursor.crosshair.set()
    }

    func toggleMode() {
        guard allowsWindowMode, !isDragging else { return }
        mode = (mode == .area) ? .window : .area
        updateHover()
        redrawAll()
    }

    func setDragging(_ dragging: Bool) {
        isDragging = dragging
        redrawAll()
    }

    func updateHover() {
        guard mode == .window else { hoveredWindow = nil; return }
        let p = NSEvent.mouseLocation
        let newHover = windowList.first { $0.frame.contains(p) }
        if newHover?.id != hoveredWindow?.id {
            hoveredWindow = newHover
            redrawAll()
        }
    }

    func selectFullScreenUnderMouse() {
        let screen = NSScreen.withMouse
        finish(.area(screen: screen, rect: CGRect(origin: .zero, size: screen.frame.size)))
    }

    func finish(_ result: OverlayResult) {
        guard !finished else { return }
        finished = true
        for w in windows { w.orderOut(nil) }
        windows.removeAll()
        NSCursor.arrow.set()
        completion(result)
    }

    func redrawAll() {
        for w in windows { w.overlayView.needsDisplay = true }
    }
}

final class OverlayWindow: NSWindow {
    let overlayView: OverlayView
    let screenRef: NSScreen

    init(screen: NSScreen, frozen: CGImage?, overlay: SelectionOverlay) {
        screenRef = screen
        let size = screen.frame.size
        overlayView = OverlayView(frame: NSRect(origin: .zero, size: size), screen: screen, frozen: frozen, overlay: overlay)
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        level = .screenSaver
        isOpaque = frozen != nil
        backgroundColor = frozen == nil ? .clear : .black
        hasShadow = false
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let container = NSView(frame: NSRect(origin: .zero, size: size))
        container.wantsLayer = true
        if let frozen {
            container.layer?.contents = frozen
            container.layer?.contentsGravity = .resize
        }
        overlayView.autoresizingMask = [.width, .height]
        container.addSubview(overlayView)
        contentView = container
        setFrame(screen.frame, display: false)
        makeFirstResponder(overlayView)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class OverlayView: NSView {
    private weak var overlay: SelectionOverlay?
    private let screen: NSScreen
    private let frozen: CGImage?
    private var dragStart: NSPoint?
    private var selection: NSRect?
    private var mouse: NSPoint = .zero
    private var mouseInside = false
    private var trackingArea: NSTrackingArea?

    init(frame: NSRect, screen: NSScreen, frozen: CGImage?, overlay: SelectionOverlay) {
        self.screen = screen
        self.frozen = frozen
        self.overlay = overlay
        super.init(frame: frame)
        let p = NSEvent.mouseLocation
        if NSMouseInRect(p, screen.frame, false) {
            mouse = NSPoint(x: p.x - screen.frame.minX, y: p.y - screen.frame.minY)
            mouseInside = true
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect, .cursorUpdate], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }

    // MARK: Mouse

    override func mouseEntered(with event: NSEvent) {
        mouseInside = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        mouseInside = false
        needsDisplay = true
    }

    override func mouseMoved(with event: NSEvent) {
        mouse = convert(event.locationInWindow, from: nil)
        mouseInside = true
        NSCursor.crosshair.set()
        overlay?.updateHover()
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        guard let overlay else { return }
        mouse = clamp(convert(event.locationInWindow, from: nil))
        if overlay.mode == .area {
            dragStart = mouse
            selection = nil
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let overlay, overlay.mode == .area, let start = dragStart else { return }
        mouse = clamp(convert(event.locationInWindow, from: nil))
        var w = mouse.x - start.x
        var h = mouse.y - start.y
        if event.modifierFlags.contains(.shift) {
            let side = max(abs(w), abs(h))
            w = side * (w < 0 ? -1 : 1)
            h = side * (h < 0 ? -1 : 1)
        }
        let rect = NSRect(x: min(start.x, start.x + w), y: min(start.y, start.y + h), width: abs(w), height: abs(h))
        selection = rect.intersection(bounds)
        if !overlay.isDragging { overlay.setDragging(true) }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let overlay else { return }
        switch overlay.mode {
        case .area:
            if let sel = selection, sel.width >= 4, sel.height >= 4 {
                overlay.finish(.area(screen: screen, rect: sel.integral))
            } else {
                dragStart = nil
                selection = nil
                overlay.setDragging(false)
            }
        case .window:
            if let w = overlay.hoveredWindow {
                overlay.finish(.window(w))
            }
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        overlay?.finish(.cancelled)
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        guard let overlay else { return }
        switch Int(event.keyCode) {
        case 53: // Esc
            overlay.finish(.cancelled)
        case 49: // Space
            overlay.toggleMode()
        case 36, 76: // Return
            if overlay.mode == .area && !overlay.isDragging {
                overlay.selectFullScreenUnderMouse()
            }
        default:
            super.keyDown(with: event)
        }
    }

    private func clamp(_ p: NSPoint) -> NSPoint {
        NSPoint(x: min(max(p.x, 0), bounds.width), y: min(max(p.y, 0), bounds.height))
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let overlay, let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dim = NSColor(white: 0, alpha: Settings.overlayDim * (frozen == nil ? 0.75 : 1))

        switch overlay.mode {
        case .area:
            if let sel = selection {
                fillDim(dim, excluding: sel)
                NSColor.white.setStroke()
                let border = NSBezierPath(rect: sel.insetBy(dx: -0.5, dy: -0.5))
                border.lineWidth = 1
                border.stroke()
                drawSizeLabel(for: sel)
            } else {
                if frozen == nil {
                    dim.setFill()
                    bounds.fill()
                }
                if mouseInside && Settings.showCrosshair { drawCrosshair(at: mouse) }
                if mouseInside || NSScreen.withMouse == screen { drawHint(overlay.hint) }
            }
            if mouseInside, overlay.showsMagnifier, frozen != nil {
                drawMagnifier(at: mouse, in: ctx)
            }

        case .window:
            if let w = overlay.hoveredWindow {
                let local = w.frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY).intersection(bounds)
                if !local.isNull, local.width > 0 {
                    fillDim(dim, excluding: local)
                    NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()
                    local.fill()
                    NSColor.controlAccentColor.setStroke()
                    let path = NSBezierPath(rect: local.insetBy(dx: 1.5, dy: 1.5))
                    path.lineWidth = 3
                    path.stroke()
                    let label = w.title.isEmpty ? w.ownerName : "\(w.ownerName) — \(w.title)"
                    drawPill(label, centeredAt: NSPoint(x: local.midX, y: local.midY))
                } else {
                    dim.setFill()
                    bounds.fill()
                }
            } else {
                dim.setFill()
                bounds.fill()
            }
            if mouseInside || NSScreen.withMouse == screen { drawHint(overlay.hint) }
        }
    }

    private func fillDim(_ color: NSColor, excluding hole: NSRect) {
        let path = NSBezierPath(rect: bounds)
        path.append(NSBezierPath(rect: hole))
        path.windingRule = .evenOdd
        color.setFill()
        path.fill()
    }

    private func drawCrosshair(at p: NSPoint) {
        let shadow = NSBezierPath()
        shadow.move(to: NSPoint(x: 0, y: p.y - 0.5)); shadow.line(to: NSPoint(x: bounds.maxX, y: p.y - 0.5))
        shadow.move(to: NSPoint(x: p.x + 0.5, y: 0)); shadow.line(to: NSPoint(x: p.x + 0.5, y: bounds.maxY))
        shadow.lineWidth = 1
        NSColor.black.withAlphaComponent(0.35).setStroke()
        shadow.stroke()

        let line = NSBezierPath()
        line.move(to: NSPoint(x: 0, y: p.y + 0.5)); line.line(to: NSPoint(x: bounds.maxX, y: p.y + 0.5))
        line.move(to: NSPoint(x: p.x - 0.5, y: 0)); line.line(to: NSPoint(x: p.x - 0.5, y: bounds.maxY))
        line.lineWidth = 1
        NSColor.white.withAlphaComponent(0.75).setStroke()
        line.stroke()
    }

    private func pillAttributes(size: CGFloat = 12) -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
    }

    @discardableResult
    private func drawPill(_ text: String, at origin: NSPoint? = nil, centeredAt center: NSPoint? = nil, fontSize: CGFloat = 12) -> NSRect {
        let str = NSAttributedString(string: text, attributes: pillAttributes(size: fontSize))
        let size = str.size()
        let pillSize = NSSize(width: ceil(size.width) + 16, height: ceil(size.height) + 8)
        var o = origin ?? .zero
        if let center { o = NSPoint(x: center.x - pillSize.width / 2, y: center.y - pillSize.height / 2) }
        let rect = NSRect(origin: o, size: pillSize)
        NSColor.black.withAlphaComponent(0.72).setFill()
        NSBezierPath(roundedRect: rect, xRadius: pillSize.height / 2, yRadius: pillSize.height / 2).fill()
        str.draw(at: NSPoint(x: rect.minX + 8, y: rect.minY + 4))
        return rect
    }

    private func drawSizeLabel(for sel: NSRect) {
        let text = "\(Int(sel.width)) × \(Int(sel.height))"
        let str = NSAttributedString(string: text, attributes: pillAttributes())
        let w = ceil(str.size().width) + 16
        var origin = NSPoint(x: sel.maxX - w, y: sel.minY - 28)
        if origin.y < 4 { origin.y = sel.minY + 6; origin.x = sel.maxX - w - 6 }
        origin.x = max(4, origin.x)
        drawPill(text, at: origin)
    }

    private func drawHint(_ hint: String) {
        guard !hint.isEmpty, Settings.showSelectionHints else { return }
        let top = bounds.maxY - (screen.frame.maxY - screen.visibleFrame.maxY) - 44
        drawPill(hint, centeredAt: NSPoint(x: bounds.midX, y: top), fontSize: 12.5)
    }

    private func drawMagnifier(at p: NSPoint, in ctx: CGContext) {
        guard let img = frozen else { return }
        let scale = CGFloat(img.width) / bounds.width
        let n = 15
        let px = Int(p.x * scale) - n / 2
        let py = Int((bounds.height - p.y) * scale) - n / 2
        let src = CGRect(
            x: min(max(px, 0), img.width - n),
            y: min(max(py, 0), img.height - n),
            width: n, height: n
        )
        guard let crop = img.cropping(to: src) else { return }

        let size: CGFloat = 120
        var origin = NSPoint(x: p.x + 22, y: p.y - 22 - size)
        if origin.x + size > bounds.maxX - 4 { origin.x = p.x - 22 - size }
        if origin.y - 26 < bounds.minY { origin.y = p.y + 22 }
        let rect = NSRect(origin: origin, size: NSSize(width: size, height: size))
        let clip = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)

        ctx.saveGState()
        clip.addClip()
        ctx.interpolationQuality = .none
        ctx.draw(crop, in: rect)
        // grid
        let cell = size / CGFloat(n)
        NSColor.white.withAlphaComponent(0.12).setStroke()
        let grid = NSBezierPath()
        for i in 1..<n {
            let o = CGFloat(i) * cell
            grid.move(to: NSPoint(x: rect.minX + o, y: rect.minY)); grid.line(to: NSPoint(x: rect.minX + o, y: rect.maxY))
            grid.move(to: NSPoint(x: rect.minX, y: rect.minY + o)); grid.line(to: NSPoint(x: rect.maxX, y: rect.minY + o))
        }
        grid.lineWidth = 0.5
        grid.stroke()
        let center = NSRect(x: rect.minX + CGFloat(n / 2) * cell, y: rect.minY + CGFloat(n / 2) * cell, width: cell, height: cell)
        NSColor.white.setStroke()
        let c = NSBezierPath(rect: center)
        c.lineWidth = 1.5
        c.stroke()
        ctx.restoreGState()

        NSColor.white.withAlphaComponent(0.9).setStroke()
        clip.lineWidth = 2
        clip.stroke()

        let coords = "\(Int(p.x)), \(Int(bounds.height - p.y))"
        let str = NSAttributedString(string: coords, attributes: pillAttributes(size: 11))
        let w = ceil(str.size().width) + 16
        drawPill(coords, at: NSPoint(x: rect.midX - w / 2, y: rect.minY - 24), fontSize: 11)
    }
}
