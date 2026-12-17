import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins

enum EditorTool: String, CaseIterable, Identifiable {
    case select, arrow, line, rectangle, ellipse, pen, highlighter, text, counter, pixelate, blur, crop

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .select: return "cursorarrow"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .pen: return "scribble"
        case .highlighter: return "highlighter"
        case .text: return "textformat"
        case .counter: return "1.circle"
        case .pixelate: return "square.grid.3x3.fill"
        case .blur: return "drop.halffull"
        case .crop: return "crop"
        }
    }

    var title: String {
        switch self {
        case .select: return L("Select")
        case .arrow: return L("Arrow")
        case .line: return L("Line")
        case .rectangle: return L("Rectangle")
        case .ellipse: return L("Ellipse")
        case .pen: return L("Pen")
        case .highlighter: return L("Highlighter")
        case .text: return L("Text")
        case .counter: return L("Counter")
        case .pixelate: return L("Pixelate")
        case .blur: return L("Blur")
        case .crop: return L("Crop")
        }
    }

    var key: String {
        switch self {
        case .select: return "v"
        case .arrow: return "a"
        case .line: return "l"
        case .rectangle: return "r"
        case .ellipse: return "o"
        case .pen: return "p"
        case .highlighter: return "h"
        case .text: return "t"
        case .counter: return "n"
        case .pixelate: return "x"
        case .blur: return "b"
        case .crop: return "c"
        }
    }

    var kind: Annotation.Kind? {
        switch self {
        case .arrow: return .arrow
        case .line: return .line
        case .rectangle: return .rectangle
        case .ellipse: return .ellipse
        case .pen: return .pen
        case .highlighter: return .highlighter
        case .text: return .text
        case .counter: return .counter
        case .pixelate: return .pixelate
        case .blur: return .blur
        case .select, .crop: return nil
        }
    }
}

/// A single drawn element. Coordinates are image pixels with a bottom-left origin.
struct Annotation: Identifiable {
    enum Kind { case arrow, line, rectangle, ellipse, pen, highlighter, text, counter, pixelate, blur }

    var id = UUID()
    var kind: Kind
    var start: CGPoint
    var end: CGPoint
    var points: [CGPoint] = []
    var color: NSColor
    var lineWidth: CGFloat
    var filled = false
    var text = ""
    var fontSize: CGFloat = 24
    var number = 1

    var rect: CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    var usesColor: Bool { kind != .pixelate && kind != .blur }

    mutating func translate(dx: CGFloat, dy: CGFloat) {
        start.x += dx; start.y += dy
        end.x += dx; end.y += dy
        points = points.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
    }
}

struct BackgroundPreset {
    let key: String
    var name: String { L(key) }
    let colors: [NSColor]

    static let all: [BackgroundPreset] = [
        BackgroundPreset(key: "Sunset", colors: [NSColor(hex: 0xFF7E5F), NSColor(hex: 0xFEB47B)]),
        BackgroundPreset(key: "Candy", colors: [NSColor(hex: 0xF857A6), NSColor(hex: 0xFF5858)]),
        BackgroundPreset(key: "Grape", colors: [NSColor(hex: 0x8E2DE2), NSColor(hex: 0x4A00E0)]),
        BackgroundPreset(key: "Ocean", colors: [NSColor(hex: 0x2E3192), NSColor(hex: 0x1BFFFF)]),
        BackgroundPreset(key: "Sky", colors: [NSColor(hex: 0x56CCF2), NSColor(hex: 0x2F80ED)]),
        BackgroundPreset(key: "Mint", colors: [NSColor(hex: 0x11998E), NSColor(hex: 0x38EF7D)]),
        BackgroundPreset(key: "Peach", colors: [NSColor(hex: 0xEE9CA7), NSColor(hex: 0xFFDDE1)]),
        BackgroundPreset(key: "Dusk", colors: [NSColor(hex: 0x0F2027), NSColor(hex: 0x2C5364)]),
        BackgroundPreset(key: "Graphite", colors: [NSColor(hex: 0x232526), NSColor(hex: 0x414345)]),
        BackgroundPreset(key: "Paper", colors: [NSColor(hex: 0xF5F5F7), NSColor(hex: 0xE8E8ED)]),
    ]
}

struct BackgroundStyle: Equatable {
    var enabled = false
    var padding: CGFloat = 56      // points
    var cornerRadius: CGFloat = 10 // points
    var shadow = true
    var preset = 0
}

struct EffectImages {
    let pixelated: CGImage?
    let blurred: CGImage?
}

@MainActor
final class EditorDocument: ObservableObject {
    @Published private(set) var baseImage: CGImage
    @Published var annotations: [Annotation] = []
    @Published var selectedID: UUID? { didSet { styleUndoID = nil } }
    @Published var tool: EditorTool = .arrow {
        didSet { if tool != .select { selectedID = nil } }
    }
    @Published var color: NSColor = NSColor(hex: 0xFF2D55)
    @Published var lineWidth: CGFloat = 4
    @Published var fontSize: CGFloat = 24
    @Published var filled = false
    @Published var background = BackgroundStyle()
    @Published var draft: Annotation?
    @Published var editingTextID: UUID?
    @Published var cropRect: CGRect?
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false

    let pixelScale: CGFloat
    private(set) var hasUnsavedChanges = false

    private struct Snapshot {
        let base: CGImage
        let annotations: [Annotation]
    }

    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private var styleUndoID: UUID?
    private var effectsCache: (ObjectIdentifier, EffectImages)?
    private static let ciContext = CIContext(options: [.cacheIntermediates: false])

    static let palette: [NSColor] = [
        NSColor(hex: 0xFF2D55), NSColor(hex: 0xFF9500), NSColor(hex: 0xFFCC00), NSColor(hex: 0x34C759),
        NSColor(hex: 0x0A84FF), NSColor(hex: 0xAF52DE), NSColor.white, NSColor.black,
    ]

    init(image: CGImage, pixelScale: CGFloat) {
        baseImage = image
        self.pixelScale = max(1, pixelScale)
        color = Settings.editorColor
        lineWidth = Settings.editorLineWidth
        fontSize = Settings.editorFontSize
        background.enabled = Settings.editorBackground
        background.preset = min(Settings.editorBackgroundPreset, BackgroundPreset.all.count - 1)
    }

    // MARK: Geometry

    /// Multiplier that turns point-based sizes into image pixels.
    var unit: CGFloat { pixelScale }
    var imageSize: CGSize { baseImage.pixelSize }
    var paddingPx: CGFloat { background.enabled ? background.padding * pixelScale : 0 }
    var canvasSize: CGSize {
        CGSize(width: imageSize.width + paddingPx * 2, height: imageSize.height + paddingPx * 2)
    }

    // MARK: Undo

    func pushUndo() {
        undoStack.append(Snapshot(base: baseImage, annotations: annotations))
        if undoStack.count > 200 { undoStack.removeFirst() }
        redoStack.removeAll()
        hasUnsavedChanges = true
        updateUndoFlags()
    }

    func undo() {
        guard let s = undoStack.popLast() else { return }
        redoStack.append(Snapshot(base: baseImage, annotations: annotations))
        apply(s)
    }

    func redo() {
        guard let s = redoStack.popLast() else { return }
        undoStack.append(Snapshot(base: baseImage, annotations: annotations))
        apply(s)
    }

    private func apply(_ s: Snapshot) {
        baseImage = s.base
        annotations = s.annotations
        selectedID = nil
        hasUnsavedChanges = true
        updateUndoFlags()
    }

    private func updateUndoFlags() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    func markSaved() { hasUnsavedChanges = false }

    // MARK: Selection & styling

    var selectedIndex: Int? {
        guard let id = selectedID else { return nil }
        return annotations.firstIndex { $0.id == id }
    }

    /// Pushes one undo step per selected element for a burst of style edits.
    private func prepareStyleEdit() -> Int? {
        guard let i = selectedIndex else { return nil }
        if styleUndoID != annotations[i].id {
            pushUndo()
            styleUndoID = annotations[i].id
        }
        return i
    }

    func setColor(_ c: NSColor) {
        color = c
        if let i = selectedIndex, annotations[i].usesColor, let i = prepareStyleEdit() {
            annotations[i].color = c
        }
    }

    func setSize(_ value: CGFloat) {
        let isText = selectedIndex.map { annotations[$0].kind == .text } ?? (tool == .text)
        if isText { fontSize = value } else { lineWidth = value }
        if let i = prepareStyleEdit() {
            if annotations[i].kind == .text { annotations[i].fontSize = value } else { annotations[i].lineWidth = value }
        }
    }

    func setFilled(_ f: Bool) {
        filled = f
        if let i = selectedIndex, [.rectangle, .ellipse].contains(annotations[i].kind), let i = prepareStyleEdit() {
            annotations[i].filled = f
        }
    }

    /// Reflects a selected element's style in the toolbar.
    func adoptStyle(of a: Annotation) {
        if a.usesColor { color = a.color }
        if a.kind == .text { fontSize = a.fontSize } else { lineWidth = a.lineWidth }
        if a.kind == .rectangle || a.kind == .ellipse { filled = a.filled }
    }

    var sizeValue: CGFloat {
        let isText = selectedIndex.map { annotations[$0].kind == .text } ?? (tool == .text)
        return isText ? fontSize : lineWidth
    }

    var sizeRange: ClosedRange<CGFloat> {
        let isText = selectedIndex.map { annotations[$0].kind == .text } ?? (tool == .text)
        return isText ? 10...96 : 1...20
    }

    func deleteSelected() {
        guard let i = selectedIndex else { return }
        pushUndo()
        annotations.remove(at: i)
        selectedID = nil
    }

    func nudgeSelected(dx: CGFloat, dy: CGFloat) {
        guard let i = prepareStyleEdit() else { return }
        annotations[i].translate(dx: dx, dy: dy)
    }

    func hitTest(_ p: CGPoint, tolerance: CGFloat) -> Annotation? {
        annotations.reversed().first { Renderer.hitTest($0, point: p, unit: unit, tolerance: tolerance) }
    }

    var nextCounterNumber: Int {
        (annotations.filter { $0.kind == .counter }.map(\.number).max() ?? 0) + 1
    }

    func newAnnotation(kind: Annotation.Kind, at p: CGPoint) -> Annotation {
        Annotation(
            kind: kind, start: p, end: p, points: [p],
            color: color, lineWidth: lineWidth, filled: filled,
            fontSize: fontSize, number: nextCounterNumber
        )
    }

    // MARK: Crop

    func crop(to rect: CGRect) {
        let r = rect.intersection(CGRect(origin: .zero, size: imageSize)).integral
        guard r.width >= 4, r.height >= 4 else { return }
        let flipped = CGRect(x: r.minX, y: imageSize.height - r.maxY, width: r.width, height: r.height)
        guard let cropped = baseImage.cropping(to: flipped) else { return }
        pushUndo()
        baseImage = cropped
        annotations = annotations.map { a in
            var a = a
            a.translate(dx: -r.minX, dy: -r.minY)
            return a
        }
        selectedID = nil
    }

    // MARK: Effects

    func effects() -> EffectImages? {
        let needed = annotations.contains { $0.kind == .pixelate || $0.kind == .blur }
            || draft.map { $0.kind == .pixelate || $0.kind == .blur } == true
        guard needed else { return nil }
        let key = ObjectIdentifier(baseImage)
        if let cache = effectsCache, cache.0 == key { return cache.1 }

        let input = CIImage(cgImage: baseImage)
        let extent = input.extent

        let pix = CIFilter.pixellate()
        pix.inputImage = input.clampedToExtent()
        pix.scale = Float(max(10 * pixelScale, min(extent.width, extent.height) / 90))
        pix.center = .zero
        let pixelated = pix.outputImage.flatMap { Self.ciContext.createCGImage($0.cropped(to: extent), from: extent) }

        let blur = CIFilter.gaussianBlur()
        blur.inputImage = input.clampedToExtent()
        blur.radius = Float(14 * pixelScale)
        let blurred = blur.outputImage.flatMap { Self.ciContext.createCGImage($0.cropped(to: extent), from: extent) }

        let fx = EffectImages(pixelated: pixelated, blurred: blurred)
        effectsCache = (key, fx)
        return fx
    }

    // MARK: Export

    func renderImage() -> CGImage? {
        if annotations.isEmpty && !background.enabled { return baseImage }
        let size = canvasSize
        let colorSpace = (baseImage.colorSpace?.model == .rgb ? baseImage.colorSpace : nil)
            ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(
            data: nil,
            width: Int(size.width.rounded()),
            height: Int(size.height.rounded()),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        Renderer.renderDocument(self, in: ctx)
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }
}
