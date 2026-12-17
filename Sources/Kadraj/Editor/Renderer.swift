import AppKit

/// Draws documents and annotations. Shared by the on-screen canvas and image export.
@MainActor
enum Renderer {
    // MARK: Document

    static func renderDocument(_ doc: EditorDocument, in ctx: CGContext) {
        let size = doc.canvasSize
        let p = doc.paddingPx
        let u = doc.unit
        let imageRect = CGRect(x: p, y: p, width: doc.imageSize.width, height: doc.imageSize.height)

        if doc.background.enabled {
            let preset = BackgroundPreset.all[min(doc.background.preset, BackgroundPreset.all.count - 1)]
            drawGradient(preset.colors, in: CGRect(origin: .zero, size: size), ctx: ctx)
            let radius = min(doc.background.cornerRadius * u, min(imageRect.width, imageRect.height) / 2)
            let path = CGPath(roundedRect: imageRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
            if doc.background.shadow {
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 0, height: -10 * u), blur: 36 * u, color: NSColor.black.withAlphaComponent(0.4).cgColor)
                ctx.addPath(path)
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.fillPath()
                ctx.restoreGState()
            }
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            ctx.draw(doc.baseImage, in: imageRect)
            ctx.restoreGState()
        } else {
            ctx.draw(doc.baseImage, in: imageRect)
        }

        ctx.saveGState()
        ctx.translateBy(x: p, y: p)
        let fx = doc.effects()
        for a in doc.annotations where a.id != doc.editingTextID {
            draw(a, in: ctx, unit: u, effects: fx, imageSize: doc.imageSize)
        }
        if let d = doc.draft {
            draw(d, in: ctx, unit: u, effects: fx, imageSize: doc.imageSize)
        }
        ctx.restoreGState()
    }

    static func drawGradient(_ colors: [NSColor], in rect: CGRect, ctx: CGContext) {
        let cgColors = colors.map { $0.cgColor } as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: cgColors, locations: nil) else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.maxY), end: CGPoint(x: rect.maxX, y: rect.minY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    // MARK: Annotation metrics

    static func font(size: CGFloat) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: .bold)
        if let rounded = base.fontDescriptor.withDesign(.rounded), let f = NSFont(descriptor: rounded, size: size) {
            return f
        }
        return base
    }

    static func textAttributes(_ a: Annotation, unit: CGFloat) -> [NSAttributedString.Key: Any] {
        [.font: font(size: a.fontSize * unit), .foregroundColor: a.color]
    }

    static func textRect(_ a: Annotation, unit: CGFloat) -> CGRect {
        let str = NSAttributedString(string: a.text.isEmpty ? " " : a.text, attributes: textAttributes(a, unit: unit))
        let s = str.size()
        return CGRect(x: a.start.x, y: a.start.y - ceil(s.height), width: ceil(s.width), height: ceil(s.height))
    }

    static func counterRadius(_ a: Annotation, unit: CGFloat) -> CGFloat {
        (10 + a.lineWidth * 1.6) * unit
    }

    static func bounds(_ a: Annotation, unit: CGFloat) -> CGRect {
        let lw = a.lineWidth * unit
        switch a.kind {
        case .text:
            return textRect(a, unit: unit)
        case .counter:
            let r = counterRadius(a, unit: unit)
            return CGRect(x: a.start.x - r, y: a.start.y - r, width: r * 2, height: r * 2)
        case .pen, .highlighter:
            guard let first = a.points.first else { return .zero }
            var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
            for p in a.points {
                minX = min(minX, p.x); maxX = max(maxX, p.x)
                minY = min(minY, p.y); maxY = max(maxY, p.y)
            }
            let pad = a.kind == .highlighter ? lw * 2 : lw / 2
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY).insetBy(dx: -pad, dy: -pad)
        case .arrow:
            return a.rect.insetBy(dx: -lw * 2.5, dy: -lw * 2.5)
        case .pixelate, .blur:
            return a.rect
        default:
            return a.rect.insetBy(dx: -lw / 2, dy: -lw / 2)
        }
    }

    static func hitTest(_ a: Annotation, point p: CGPoint, unit: CGFloat, tolerance tol: CGFloat) -> Bool {
        let lw = a.lineWidth * unit
        switch a.kind {
        case .line:
            return distanceToSegment(p, a.start, a.end) <= max(lw / 2, 0) + tol
        case .arrow:
            return distanceToSegment(p, a.start, a.end) <= lw + tol
        case .pen, .highlighter:
            let reach = (a.kind == .highlighter ? lw * 2 : lw / 2) + tol
            if a.points.count == 1 { return a.points[0].distance(to: p) <= reach }
            return zip(a.points, a.points.dropFirst()).contains { distanceToSegment(p, $0, $1) <= reach }
        case .rectangle, .ellipse:
            if a.filled { return a.rect.insetBy(dx: -tol, dy: -tol).contains(p) }
            let outer = a.rect.insetBy(dx: -(tol + lw / 2), dy: -(tol + lw / 2))
            let inner = a.rect.insetBy(dx: tol + lw / 2, dy: tol + lw / 2)
            return outer.contains(p) && !(inner.width > 0 && inner.height > 0 && inner.contains(p))
        default:
            return bounds(a, unit: unit).insetBy(dx: -tol, dy: -tol).contains(p)
        }
    }

    // MARK: Drawing

    static func draw(_ a: Annotation, in ctx: CGContext, unit u: CGFloat, effects: EffectImages?, imageSize: CGSize) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let lw = a.lineWidth * u
        let color = a.color.cgColor

        func dropShadow() {
            ctx.setShadow(offset: CGSize(width: 0, height: -1 * u), blur: 3 * u, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        }

        switch a.kind {
        case .line:
            dropShadow()
            ctx.setStrokeColor(color)
            ctx.setLineWidth(lw)
            ctx.setLineCap(.round)
            ctx.move(to: a.start)
            ctx.addLine(to: a.end)
            ctx.strokePath()

        case .arrow:
            dropShadow()
            ctx.setFillColor(color)
            ctx.addPath(arrowPath(from: a.start, to: a.end, width: lw))
            ctx.fillPath()

        case .rectangle:
            dropShadow()
            let r = a.rect
            let radius = min(3 * u, r.width / 2, r.height / 2)
            if a.filled {
                ctx.setFillColor(color)
                ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
                ctx.fillPath()
            } else {
                ctx.setStrokeColor(color)
                ctx.setLineWidth(lw)
                ctx.setLineJoin(.round)
                ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
                ctx.strokePath()
            }

        case .ellipse:
            dropShadow()
            if a.filled {
                ctx.setFillColor(color)
                ctx.fillEllipse(in: a.rect)
            } else {
                ctx.setStrokeColor(color)
                ctx.setLineWidth(lw)
                ctx.strokeEllipse(in: a.rect)
            }

        case .pen:
            dropShadow()
            ctx.setStrokeColor(color)
            ctx.setLineWidth(lw)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.addPath(smoothPath(a.points))
            ctx.strokePath()

        case .highlighter:
            ctx.setBlendMode(.multiply)
            ctx.setStrokeColor(a.color.withAlphaComponent(0.45).cgColor)
            ctx.setLineWidth(lw * 4)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.addPath(smoothPath(a.points))
            ctx.strokePath()

        case .text:
            guard !a.text.isEmpty else { return }
            dropShadow()
            let rect = textRect(a, unit: u)
            NSAttributedString(string: a.text, attributes: textAttributes(a, unit: u)).draw(with: rect, options: [.usesLineFragmentOrigin])

        case .counter:
            let r = counterRadius(a, unit: u)
            let circle = CGRect(x: a.start.x - r, y: a.start.y - r, width: r * 2, height: r * 2)
            ctx.saveGState()
            dropShadow()
            ctx.setFillColor(color)
            ctx.fillEllipse(in: circle)
            ctx.restoreGState()
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(max(1.5 * u, r * 0.1))
            ctx.strokeEllipse(in: circle.insetBy(dx: r * 0.05, dy: r * 0.05))
            let textColor: NSColor = isLight(a.color) ? .black : .white
            let str = NSAttributedString(string: "\(a.number)", attributes: [
                .font: font(size: r * 1.05),
                .foregroundColor: textColor,
            ])
            let s = str.size()
            str.draw(at: CGPoint(x: a.start.x - s.width / 2, y: a.start.y - s.height / 2))

        case .pixelate, .blur:
            let r = a.rect
            guard r.width > 0, r.height > 0 else { return }
            ctx.clip(to: r)
            if let img = (a.kind == .pixelate ? effects?.pixelated : effects?.blurred) {
                ctx.draw(img, in: CGRect(origin: .zero, size: imageSize))
            } else {
                ctx.setFillColor(NSColor.gray.cgColor)
                ctx.fill(r)
            }
        }
    }

    static func isLight(_ c: NSColor) -> Bool {
        guard let rgb = c.usingColorSpace(.sRGB) else { return false }
        return (0.299 * rgb.redComponent + 0.587 * rgb.greenComponent + 0.114 * rgb.blueComponent) > 0.72
    }

    /// Tapered arrow with a solid head.
    static func arrowPath(from s: CGPoint, to e: CGPoint, width lw: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let dx = e.x - s.x, dy = e.y - s.y
        let len = hypot(dx, dy)
        guard len > 1 else { return path }
        let ux = dx / len, uy = dy / len
        let nx = -uy, ny = ux

        let headLen = min(max(lw * 4, 10), len * 0.7)
        let headHalf = headLen * 0.55
        let tailHalf = lw * 0.22
        let neckHalf = lw * 0.6

        func pt(_ o: CGPoint, along: CGFloat, side: CGFloat) -> CGPoint {
            CGPoint(x: o.x + ux * along + nx * side, y: o.y + uy * along + ny * side)
        }
        let headBase = pt(e, along: -headLen, side: 0)
        let neck = pt(e, along: -headLen * 0.82, side: 0)

        path.move(to: pt(s, along: 0, side: tailHalf))
        path.addLine(to: pt(neck, along: 0, side: neckHalf))
        path.addLine(to: pt(headBase, along: 0, side: headHalf))
        path.addLine(to: e)
        path.addLine(to: pt(headBase, along: 0, side: -headHalf))
        path.addLine(to: pt(neck, along: 0, side: -neckHalf))
        path.addLine(to: pt(s, along: 0, side: -tailHalf))
        path.addArc(center: s, radius: tailHalf, startAngle: atan2(-ny, -nx), endAngle: atan2(ny, nx), clockwise: true)
        path.closeSubpath()
        return path
    }

    static func smoothPath(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        if points.count == 1 {
            path.addLine(to: first)
            return path
        }
        if points.count == 2 {
            path.addLine(to: points[1])
            return path
        }
        for i in 1..<(points.count - 1) {
            let mid = CGPoint(x: (points[i].x + points[i + 1].x) / 2, y: (points[i].y + points[i + 1].y) / 2)
            path.addQuadCurve(to: mid, control: points[i])
        }
        path.addLine(to: points[points.count - 1])
        return path
    }
}
