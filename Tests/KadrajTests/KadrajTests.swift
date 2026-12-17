import AppKit
import Carbon.HIToolbox
import Testing
@testable import Kadraj

/// Draws a simple test picture: gradient background with a line of text.
private func makeImage(width: Int, height: Int, text: String? = nil) -> CGImage {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    for i in 0..<20 {
        ctx.setFillColor(NSColor(hue: CGFloat(i) / 20, saturation: 0.25, brightness: 1, alpha: 1).cgColor)
        ctx.fill(CGRect(x: CGFloat(i) * CGFloat(width) / 20, y: 0, width: CGFloat(width) / 20, height: CGFloat(height) / 3))
    }
    if let text {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: CGFloat(height) / 8, weight: .regular),
            .foregroundColor: NSColor.black,
        ]).draw(at: CGPoint(x: 40, y: CGFloat(height) * 0.55))
        NSGraphicsContext.restoreGraphicsState()
    }
    return ctx.makeImage()!
}

private func pixel(_ image: CGImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
    let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // y is measured from the top of the image
    ctx.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
    let p = ctx.data!.assumingMemoryBound(to: UInt8.self)
    return (p[0], p[1], p[2])
}

@MainActor
@Suite struct EditorTests {
    @Test func rendersEveryAnnotationWithBackground() throws {
        let doc = EditorDocument(image: makeImage(width: 1200, height: 700, text: "Kadraj"), pixelScale: 2)
        let red = NSColor(hex: 0xFF2D55)
        doc.annotations = [
            Annotation(kind: .arrow, start: CGPoint(x: 100, y: 600), end: CGPoint(x: 420, y: 420), color: red, lineWidth: 4),
            Annotation(kind: .line, start: CGPoint(x: 100, y: 120), end: CGPoint(x: 400, y: 160), color: .systemBlue, lineWidth: 3),
            Annotation(kind: .rectangle, start: CGPoint(x: 500, y: 380), end: CGPoint(x: 760, y: 560), color: red, lineWidth: 4),
            Annotation(kind: .ellipse, start: CGPoint(x: 800, y: 380), end: CGPoint(x: 1100, y: 560), color: .systemGreen, lineWidth: 4),
            Annotation(kind: .pen, start: .zero, end: .zero, points: (0..<40).map { CGPoint(x: 500 + Double($0) * 8, y: 300 + sin(Double($0) / 4) * 30) }, color: .systemPurple, lineWidth: 3),
            Annotation(kind: .highlighter, start: .zero, end: .zero, points: [CGPoint(x: 60, y: 260), CGPoint(x: 460, y: 260)], color: .systemYellow, lineWidth: 6),
            Annotation(kind: .text, start: CGPoint(x: 820, y: 330), end: .zero, color: red, lineWidth: 4, text: "Merhaba", fontSize: 24),
            Annotation(kind: .counter, start: CGPoint(x: 1120, y: 620), end: .zero, color: red, lineWidth: 4, number: 1),
            Annotation(kind: .counter, start: CGPoint(x: 1050, y: 620), end: .zero, color: .systemBlue, lineWidth: 4, number: 2),
            Annotation(kind: .pixelate, start: CGPoint(x: 40, y: 20), end: CGPoint(x: 300, y: 200), color: red, lineWidth: 4),
            Annotation(kind: .blur, start: CGPoint(x: 900, y: 20), end: CGPoint(x: 1180, y: 200), color: red, lineWidth: 4),
        ]
        doc.background.enabled = true
        doc.background.preset = 2

        let out = try #require(doc.renderImage())
        let pad = Int(doc.background.padding * 2)
        #expect(out.width == 1200 + pad * 2)
        #expect(out.height == 700 + pad * 2)

        // Background corner should come from the gradient, not the screenshot (white).
        let corner = pixel(out, x: 4, y: 4)
        #expect(!(corner.r > 240 && corner.g > 240 && corner.b > 240))

        if let path = ProcessInfo.processInfo.environment["KADRAJ_TEST_OUTPUT"] {
            try ImageEncoding.data(out, format: .png, scale: 2)!.write(to: URL(fileURLWithPath: path))
        }
    }

    @Test func plainExportReturnsOriginalPixels() {
        let image = makeImage(width: 300, height: 200)
        let doc = EditorDocument(image: image, pixelScale: 2)
        #expect(doc.renderImage() === image)
    }

    @Test func cropMovesAnnotationsAndSupportsUndo() {
        let doc = EditorDocument(image: makeImage(width: 400, height: 300), pixelScale: 1)
        doc.annotations = [Annotation(kind: .rectangle, start: CGPoint(x: 150, y: 150), end: CGPoint(x: 200, y: 200), color: .red, lineWidth: 2)]
        doc.crop(to: CGRect(x: 100, y: 100, width: 200, height: 150))
        #expect(doc.imageSize == CGSize(width: 200, height: 150))
        #expect(doc.annotations[0].start == CGPoint(x: 50, y: 50))
        #expect(doc.canUndo)

        doc.undo()
        #expect(doc.imageSize == CGSize(width: 400, height: 300))
        #expect(doc.annotations[0].start == CGPoint(x: 150, y: 150))
        doc.redo()
        #expect(doc.imageSize == CGSize(width: 200, height: 150))
    }

    @Test func styleChangesApplyToSelectionWithSingleUndoStep() {
        let doc = EditorDocument(image: makeImage(width: 200, height: 200), pixelScale: 1)
        let a = Annotation(kind: .arrow, start: .zero, end: CGPoint(x: 100, y: 100), color: .red, lineWidth: 4)
        doc.annotations = [a]
        doc.selectedID = a.id
        doc.setSize(8)
        doc.setSize(10)
        doc.setColor(.blue)
        #expect(doc.annotations[0].lineWidth == 10)
        #expect(doc.annotations[0].color == .blue)
        doc.undo()
        #expect(doc.annotations[0].lineWidth == 4)
        #expect(!doc.canUndo)
    }

    @Test func hitTestingFindsTopmostShape() {
        let doc = EditorDocument(image: makeImage(width: 400, height: 400), pixelScale: 1)
        let line = Annotation(kind: .line, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 400, y: 400), color: .red, lineWidth: 4)
        let box = Annotation(kind: .rectangle, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 300, y: 300), color: .red, lineWidth: 4, filled: true)
        doc.annotations = [line, box]
        #expect(doc.hitTest(CGPoint(x: 200, y: 200), tolerance: 3)?.id == box.id)
        #expect(doc.hitTest(CGPoint(x: 50, y: 50), tolerance: 3)?.id == line.id)
        #expect(doc.hitTest(CGPoint(x: 350, y: 20), tolerance: 3) == nil)
    }

    @Test func counterNumbersIncrease() {
        let doc = EditorDocument(image: makeImage(width: 100, height: 100), pixelScale: 1)
        doc.annotations.append(doc.newAnnotation(kind: .counter, at: .zero))
        doc.annotations.append(doc.newAnnotation(kind: .counter, at: .zero))
        #expect(doc.annotations.map(\.number) == [1, 2])
    }
}

@Suite struct CaptureMathTests {
    @Test func cropConvertsPointsToPixelsWithFlippedY() throws {
        let image = makeImage(width: 2000, height: 1000) // 2× display of 1000×500 pt
        let cropped = try #require(ScreenCapture.crop(image, screenSize: CGSize(width: 1000, height: 500), rect: CGRect(x: 100, y: 400, width: 200, height: 50)))
        #expect(cropped.width == 400)
        #expect(cropped.height == 100)
    }

    @Test func shortcutDisplayAndModifiers() {
        let s = Shortcut(keyCode: kVK_ANSI_4, carbonModifiers: optionKey | shiftKey)
        #expect(s.displayString == "⌥⇧4")
        #expect(s.modifierFlags == [.option, .shift])
        #expect(s.menuKeyEquivalent == "4")
    }

    @Test func captureAreaDefaultsToShiftCommandS() {
        let s = HotKeyAction.captureArea.defaultShortcut
        #expect(s?.displayString == "⇧⌘S")
        #expect(s?.modifierFlags == [.command, .shift])
    }

    @Test func uniqueFileNamesDoNotOverwrite() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = FileSaver.uniqueURL(directory: dir, name: "Shot", ext: "png")
        try Data().write(to: first)
        let second = FileSaver.uniqueURL(directory: dir, name: "Shot", ext: "png")
        #expect(second.lastPathComponent == "Shot (2).png")
    }
}

@Suite struct TextRecognitionTests {
    @Test func recognizesRenderedText() async throws {
        let image = makeImage(width: 1400, height: 400, text: "Hello Kadraj 2026")
        let text = try await TextRecognizer.recognize(image)
        #expect(text.contains("Kadraj"))
        #expect(text.contains("2026"))
    }
}

@Suite(.serialized) struct LocalizationTests {
    private func withLanguage(_ lang: AppLanguage, _ body: () -> Void) {
        let d = UserDefaults.standard
        let old = d.string(forKey: SettingsKey.language)
        d.set(lang.rawValue, forKey: SettingsKey.language)
        body()
        if let old { d.set(old, forKey: SettingsKey.language) } else { d.removeObject(forKey: SettingsKey.language) }
    }

    @Test func turkishTableLoadsAndTranslates() {
        #expect(L10n.turkish.count > 150)
        withLanguage(.tr) {
            #expect(L("Capture Area") == "Alan Yakala")
            #expect(L("Copied %d characters", 12) == "12 karakter kopyalandı")
            #expect(L("Saved to %@", "Masaüstü") == "Masaüstü klasörüne kaydedildi")
        }
        withLanguage(.en) {
            #expect(L("Capture Area") == "Capture Area")
            #expect(L("Copied %d characters", 3) == "Copied 3 characters")
        }
    }

    @Test func everyVisibleNameHasATurkishTranslation() {
        var keys = ["Capture Area", "Capture Previous Area", "Capture Window", "Capture Fullscreen",
                    "Capture Text (OCR)", "Record Screen", "Record GIF"]
        keys += ["Select", "Arrow", "Line", "Rectangle", "Ellipse", "Pen", "Highlighter", "Text",
                 "Counter", "Pixelate", "Blur", "Crop"]
        keys += BackgroundPreset.all.map(\.key)
        let missing = keys.filter { L10n.turkish[$0] == nil }
        #expect(missing.isEmpty, "Missing: \(missing)")
    }

    @Test func formatPlaceholdersMatch() {
        for (key, value) in L10n.turkish {
            for token in ["%d", "%@"] {
                #expect(key.components(separatedBy: token).count == value.components(separatedBy: token).count,
                        "Placeholder mismatch for \(key)")
            }
        }
    }
}
