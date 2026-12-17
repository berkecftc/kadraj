import AppKit
import Combine

/// Interactive canvas that shows the document and turns mouse input into annotations.
final class EditorCanvasView: NSView, NSTextFieldDelegate {
    let doc: EditorDocument
    private var cancellable: AnyCancellable?

    private enum DragMode {
        case none
        case drawing
        case moving(last: CGPoint, didPushUndo: Bool)
        case cropping(start: CGPoint)
    }

    private var dragMode: DragMode = .none
    private var textField: NSTextField?
    private var editingAnnotation: Annotation?
    private var editingIsNew = false

    init(doc: EditorDocument) {
        self.doc = doc
        super.init(frame: .zero)
        wantsLayer = true
        cancellable = doc.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.needsDisplay = true }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Coordinate transform

    private var viewScale: CGFloat {
        let size = doc.canvasSize
        let avail = bounds.insetBy(dx: 28, dy: 28)
        guard size.width > 0, size.height > 0, avail.width > 0, avail.height > 0 else { return 1 }
        return min(1 / doc.pixelScale, avail.width / size.width, avail.height / size.height)
    }

    private var canvasOrigin: CGPoint {
        let s = viewScale
        let size = doc.canvasSize
        return CGPoint(x: (bounds.midX - size.width * s / 2).rounded(), y: (bounds.midY - size.height * s / 2).rounded())
    }

    /// View point → image pixel coordinates.
    private func toImage(_ p: NSPoint) -> CGPoint {
        let s = viewScale, o = canvasOrigin, pad = doc.paddingPx
        return CGPoint(x: (p.x - o.x) / s - pad, y: (p.y - o.y) / s - pad)
    }

    /// Image pixel coordinates → view point.
    private func toView(_ p: CGPoint) -> NSPoint {
        let s = viewScale, o = canvasOrigin, pad = doc.paddingPx
        return NSPoint(x: o.x + (p.x + pad) * s, y: o.y + (p.y + pad) * s)
    }

    private func toView(_ r: CGRect) -> NSRect {
        let a = toView(r.origin)
        let s = viewScale
        return NSRect(x: a.x, y: a.y, width: r.width * s, height: r.height * s)
    }

    private var tolerance: CGFloat { 6 / viewScale }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.13, alpha: 1) : NSColor(white: 0.9, alpha: 1)
        }.setFill()
        bounds.fill()

        let s = viewScale
        let o = canvasOrigin
        let size = doc.canvasSize

        // Canvas drop shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 12, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.setFillColor(NSColor.black.withAlphaComponent(doc.background.enabled ? 1 : 0.01).cgColor)
        ctx.fill(CGRect(x: o.x, y: o.y, width: size.width * s, height: size.height * s))
        ctx.restoreGState()

        ctx.saveGState()
        ctx.translateBy(x: o.x, y: o.y)
        ctx.scaleBy(x: s, y: s)
        ctx.interpolationQuality = s < 1 ? .high : .none
        Renderer.renderDocument(doc, in: ctx)
        ctx.restoreGState()

        // Selection outline
        if let i = doc.selectedIndex {
            let a = doc.annotations[i]
            let r = toView(Renderer.bounds(a, unit: doc.unit)).insetBy(dx: -4, dy: -4)
            let path = NSBezierPath(roundedRect: r, xRadius: 3, yRadius: 3)
            path.lineWidth = 1.5
            path.setLineDash([5, 3], count: 2, phase: 0)
            NSColor.controlAccentColor.setStroke()
            path.stroke()
        }

        // Crop overlay
        if let crop = doc.cropRect {
            let imageRect = toView(CGRect(origin: .zero, size: doc.imageSize))
            let r = toView(crop).intersection(imageRect)
            let dim = NSBezierPath(rect: imageRect)
            dim.append(NSBezierPath(rect: r))
            dim.windingRule = .evenOdd
            NSColor.black.withAlphaComponent(0.5).setFill()
            dim.fill()
            NSColor.white.setStroke()
            let border = NSBezierPath(rect: r)
            border.lineWidth = 1.5
            border.stroke()
            let label = "\(Int(crop.width)) × \(Int(crop.height))"
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.white]
            let str = NSAttributedString(string: label, attributes: attrs)
            let ls = str.size()
            let pill = NSRect(x: r.midX - ls.width / 2 - 8, y: r.minY + 8, width: ls.width + 16, height: ls.height + 6)
            NSColor.black.withAlphaComponent(0.7).setFill()
            NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
            str.draw(at: NSPoint(x: pill.minX + 8, y: pill.minY + 3))
        }
    }

    override func resetCursorRects() {
        let cursor: NSCursor
        switch doc.tool {
        case .select: cursor = .arrow
        case .text: cursor = .iBeam
        default: cursor = .crosshair
        }
        addCursorRect(bounds, cursor: cursor)
    }

    func toolChanged() {
        window?.invalidateCursorRects(for: self)
        commitTextEditing()
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        let hadTextEditing = textField != nil
        commitTextEditing()
        window?.makeFirstResponder(self)
        let p = toImage(convert(event.locationInWindow, from: nil))

        switch doc.tool {
        case .select:
            if let hit = doc.hitTest(p, tolerance: tolerance) {
                doc.selectedID = hit.id
                doc.adoptStyle(of: hit)
                if event.clickCount == 2, hit.kind == .text {
                    beginTextEditing(hit, isNew: false)
                    return
                }
                dragMode = .moving(last: p, didPushUndo: false)
            } else {
                doc.selectedID = nil
            }

        case .text:
            if let hit = doc.hitTest(p, tolerance: tolerance), hit.kind == .text {
                beginTextEditing(hit, isNew: false)
            } else if !hadTextEditing {
                beginTextEditing(doc.newAnnotation(kind: .text, at: p), isNew: true)
            }

        case .counter:
            if let hit = doc.hitTest(p, tolerance: tolerance), hit.kind == .counter {
                doc.selectedID = hit.id
                dragMode = .moving(last: p, didPushUndo: false)
                return
            }
            doc.pushUndo()
            let a = doc.newAnnotation(kind: .counter, at: p)
            doc.annotations.append(a)

        case .crop:
            dragMode = .cropping(start: p)
            doc.cropRect = CGRect(origin: p, size: .zero)

        default:
            guard let kind = doc.tool.kind else { return }
            doc.selectedID = nil
            doc.draft = doc.newAnnotation(kind: kind, at: p)
            dragMode = .drawing
        }
    }

    override func mouseDragged(with event: NSEvent) {
        var p = toImage(convert(event.locationInWindow, from: nil))
        let shift = event.modifierFlags.contains(.shift)

        switch dragMode {
        case .none:
            break

        case .drawing:
            guard var d = doc.draft else { return }
            switch d.kind {
            case .pen, .highlighter:
                if let last = d.points.last, last.distance(to: p) < 1.5 / viewScale { return }
                if shift, let first = d.points.first {
                    d.points = [first, p]
                } else {
                    d.points.append(p)
                }
            case .line, .arrow:
                if shift { p = snapAngle(from: d.start, to: p) }
                d.end = p
            default:
                if shift {
                    let dx = p.x - d.start.x, dy = p.y - d.start.y
                    let side = max(abs(dx), abs(dy))
                    p = CGPoint(x: d.start.x + side * (dx < 0 ? -1 : 1), y: d.start.y + side * (dy < 0 ? -1 : 1))
                }
                d.end = p
            }
            doc.draft = d

        case let .moving(last, didPushUndo):
            guard let i = doc.selectedIndex else { return }
            if !didPushUndo { doc.pushUndo() }
            doc.annotations[i].translate(dx: p.x - last.x, dy: p.y - last.y)
            dragMode = .moving(last: p, didPushUndo: true)

        case let .cropping(start):
            let r = CGRect(x: min(start.x, p.x), y: min(start.y, p.y), width: abs(p.x - start.x), height: abs(p.y - start.y))
            doc.cropRect = r.intersection(CGRect(origin: .zero, size: doc.imageSize))
        }
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragMode = .none }
        switch dragMode {
        case .drawing:
            guard let d = doc.draft else { return }
            doc.draft = nil
            let minSize = 3 / viewScale
            let significant: Bool
            switch d.kind {
            case .pen, .highlighter: significant = d.points.count > 1
            case .line, .arrow: significant = d.start.distance(to: d.end) > minSize
            default: significant = d.rect.width > minSize && d.rect.height > minSize
            }
            guard significant else { return }
            doc.pushUndo()
            doc.annotations.append(d)
        case .cropping:
            if let r = doc.cropRect, r.width > 4 / viewScale, r.height > 4 / viewScale {
                doc.crop(to: r)
            }
            doc.cropRect = nil
        default:
            break
        }
    }

    private func snapAngle(from s: CGPoint, to p: CGPoint) -> CGPoint {
        let dx = p.x - s.x, dy = p.y - s.y
        let len = hypot(dx, dy)
        let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4)
        return CGPoint(x: s.x + cos(angle) * len, y: s.y + sin(angle) * len)
    }

    // MARK: Text editing

    func beginTextEditing(_ annotation: Annotation, isNew: Bool) {
        commitTextEditing()
        editingAnnotation = annotation
        editingIsNew = isNew
        doc.editingTextID = annotation.id
        doc.selectedID = nil

        let field = NSTextField(string: annotation.text)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.isEditable = true
        field.isSelectable = true
        field.font = Renderer.font(size: annotation.fontSize * doc.unit * viewScale)
        field.textColor = annotation.color
        field.delegate = self
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        addSubview(field)
        textField = field
        layoutTextField()
        window?.makeFirstResponder(field)
        field.currentEditor()?.selectedRange = NSRange(location: field.stringValue.count, length: 0)
    }

    private func layoutTextField() {
        guard let field = textField, let a = editingAnnotation else { return }
        field.sizeToFit()
        let h = field.frame.height
        let w = max(field.frame.width + 24, 80)
        let topLeft = toView(a.start)
        field.frame = NSRect(x: topLeft.x - 2, y: topLeft.y - h, width: w, height: h)
    }

    func controlTextDidChange(_ obj: Notification) {
        layoutTextField()
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        commitTextEditing()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            commitTextEditing()
            return true
        }
        return false
    }

    func commitTextEditing() {
        guard let field = textField, var a = editingAnnotation else { return }
        textField = nil
        editingAnnotation = nil
        field.delegate = nil
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        field.removeFromSuperview()
        doc.editingTextID = nil
        window?.makeFirstResponder(self)

        if editingIsNew {
            guard !text.isEmpty else { return }
            a.text = text
            doc.pushUndo()
            doc.annotations.append(a)
        } else if let i = doc.annotations.firstIndex(where: { $0.id == a.id }) {
            guard doc.annotations[i].text != text else { return }
            doc.pushUndo()
            if text.isEmpty {
                doc.annotations.remove(at: i)
            } else {
                doc.annotations[i].text = text
            }
        }
    }

    var isEditingText: Bool { textField != nil }

    override func layout() {
        super.layout()
        layoutTextField()
    }
}
