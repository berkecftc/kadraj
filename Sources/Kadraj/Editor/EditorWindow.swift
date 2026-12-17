import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    private static var open: [EditorWindowController] = []

    let doc: EditorDocument
    let canvas: EditorCanvasView

    static func open(image: CGImage, scale: CGFloat) {
        let controller = EditorWindowController(doc: EditorDocument(image: image, pixelScale: scale))
        open.append(controller)
        AppActivation.windowOpened()
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        controller.window?.makeFirstResponder(controller.canvas)
    }

    /// Opens an image file from disk for annotation.
    static func openFilePanel() {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(fileURL: url)
    }

    /// Opens an image file in a new editor window.
    static func open(fileURL url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            Toast.show(L("Could not open image"), symbol: "exclamationmark.triangle.fill")
            return
        }
        var scale: CGFloat = 1
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let dpi = props[kCGImagePropertyDPIWidth] as? Double, dpi > 72 {
            scale = CGFloat((dpi / 72).rounded())
        }
        open(image: image, scale: scale)
    }

    init(doc: EditorDocument) {
        self.doc = doc
        canvas = EditorCanvasView(doc: doc)

        let screen = NSScreen.withMouse.visibleFrame
        let natural = NSSize(width: doc.canvasSize.width / doc.pixelScale + 80, height: doc.canvasSize.height / doc.pixelScale + 170)
        let size = NSSize(
            width: min(max(natural.width, 860), screen.width * 0.9),
            height: min(max(natural.height, 520), screen.height * 0.9)
        )
        let window = EditorWindow(
            contentRect: NSRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2, width: size.width, height: size.height),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Kadraj"
        window.minSize = NSSize(width: 860, height: 480)
        window.tabbingMode = .disallowed
        window.appearance = Settings.editorAppearance.nsAppearance

        super.init(window: window)
        window.delegate = self
        window.controller = self

        let actions = EditorActions(
            copy: { [weak self] in self?.copyImage() },
            save: { [weak self] in self?.save() },
            saveAs: { [weak self] in self?.saveAs() },
            pin: { [weak self] in self?.pin() },
            share: { [weak self] view in self?.share(from: view) },
            focusCanvas: { [weak self] in
                guard let self else { return }
                self.canvas.toolChanged()
                self.window?.makeFirstResponder(self.canvas)
            }
        )
        window.contentView = NSHostingView(rootView: EditorRootView(doc: doc, canvas: canvas, actions: actions))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func windowWillClose(_ notification: Notification) {
        Self.open.removeAll { $0 === self }
        AppActivation.windowClosed()
    }

    // MARK: Output

    private func rendered() -> CGImage? {
        canvas.commitTextEditing()
        doc.selectedID = nil
        return doc.renderImage()
    }

    func copyImage() {
        guard let image = rendered() else { return }
        Clipboard.copy(image, scale: doc.pixelScale)
        Toast.show(L("Copied to clipboard"), symbol: "doc.on.clipboard.fill")
    }

    func save() {
        guard let image = rendered() else { return }
        do {
            try FileSaver.save(image, scale: doc.pixelScale)
            doc.markSaved()
            Toast.show(L("Saved to %@", FileSaver.saveDirectoryDisplayName))
        } catch {
            Toast.show(L("Could not save"), symbol: "exclamationmark.triangle.fill")
        }
    }

    func saveAs() {
        guard let image = rendered(), let window else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png, .jpeg]
        panel.nameFieldStringValue = FileSaver.timestampName() + ".\(Settings.imageFormat.rawValue)"
        panel.directoryURL = Settings.saveDirectory
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url, let self else { return }
            do {
                try FileSaver.save(image, scale: self.doc.pixelScale, to: url)
                self.doc.markSaved()
                Toast.show(L("Saved %@", url.lastPathComponent))
            } catch {
                Toast.show(L("Could not save"), symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    func pin() {
        guard let image = rendered() else { return }
        PinWindowController.show(image: image, scale: doc.pixelScale)
    }

    func share(from view: NSView) {
        guard let image = rendered(), let url = FileSaver.temporaryFile(for: image, scale: doc.pixelScale) else { return }
        let picker = NSSharingServicePicker(items: [url])
        picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }

    // MARK: Keyboard

    func handleKeyDown(_ event: NSEvent) -> Bool {
        guard !canvas.isEditingText else { return false }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let step: CGFloat = (flags.contains(.shift) ? 10 : 1) * doc.pixelScale

        switch Int(event.keyCode) {
        case 51, 117: // delete
            doc.deleteSelected()
            return true
        case 53: // esc
            if doc.cropRect != nil { doc.cropRect = nil } else { doc.selectedID = nil }
            return true
        case 123: doc.nudgeSelected(dx: -step, dy: 0); return doc.selectedID != nil
        case 124: doc.nudgeSelected(dx: step, dy: 0); return doc.selectedID != nil
        case 125: doc.nudgeSelected(dx: 0, dy: -step); return doc.selectedID != nil
        case 126: doc.nudgeSelected(dx: 0, dy: step); return doc.selectedID != nil
        default:
            break
        }

        guard flags.isEmpty, let ch = event.charactersIgnoringModifiers?.lowercased(),
              let tool = EditorTool.allCases.first(where: { $0.key == ch }) else { return false }
        doc.tool = tool
        canvas.toolChanged()
        return true
    }

    func handleKeyEquivalent(_ event: NSEvent) -> Bool {
        guard !canvas.isEditingText else { return false }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard flags.contains(.command), let ch = event.charactersIgnoringModifiers?.lowercased() else { return false }
        switch (ch, flags) {
        case ("z", [.command]): doc.undo()
        case ("z", [.command, .shift]): doc.redo()
        case ("c", [.command]): copyImage()
        case ("s", [.command]): save()
        case ("s", [.command, .option]): saveAs()
        case ("p", [.command, .shift]): pin()
        case ("w", [.command]): window?.performClose(nil)
        default: return false
        }
        return true
    }
}

final class EditorWindow: NSWindow {
    weak var controller: EditorWindowController?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown,
           !(firstResponder is NSText),
           MainActor.assumeIsolated({ controller?.handleKeyDown(event) == true }) {
            return
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if !(firstResponder is NSText), MainActor.assumeIsolated({ controller?.handleKeyEquivalent(event) == true }) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

struct EditorActions {
    let copy: () -> Void
    let save: () -> Void
    let saveAs: () -> Void
    let pin: () -> Void
    let share: (NSView) -> Void
    let focusCanvas: () -> Void
}

// MARK: - SwiftUI chrome

private struct EditorRootView: View {
    @ObservedObject var doc: EditorDocument
    let canvas: EditorCanvasView
    let actions: EditorActions

    var body: some View {
        VStack(spacing: 0) {
            TopBar(doc: doc, actions: actions)
            Divider()
            CanvasHost(view: canvas)
            Divider()
            BottomBar(doc: doc, actions: actions)
        }
        .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
    }
}

private struct CanvasHost: NSViewRepresentable {
    let view: EditorCanvasView
    func makeNSView(context: Context) -> EditorCanvasView { view }
    func updateNSView(_ nsView: EditorCanvasView, context: Context) {}
}

private struct TopBar: View {
    @ObservedObject var doc: EditorDocument
    let actions: EditorActions

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                IconButton(symbol: "arrow.uturn.backward", help: "Undo (⌘Z)", enabled: doc.canUndo) { doc.undo() }
                IconButton(symbol: "arrow.uturn.forward", help: "Redo (⇧⌘Z)", enabled: doc.canRedo) { doc.redo() }
            }
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                ForEach(EditorTool.allCases) { tool in
                    ToolButton(tool: tool, selected: doc.tool == tool) {
                        doc.tool = tool
                        actions.focusCanvas()
                    }
                    if tool == .select || tool == .highlighter || tool == .counter {
                        Divider().frame(height: 18).padding(.horizontal, 4)
                    }
                }
            }
            Spacer(minLength: 8)
            BackgroundButton(doc: doc)
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }
}

private struct BottomBar: View {
    @ObservedObject var doc: EditorDocument
    let actions: EditorActions

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                ForEach(Array(EditorDocument.palette.enumerated()), id: \.offset) { _, color in
                    ColorSwatch(color: color, selected: colorsMatch(color, doc.color)) {
                        doc.setColor(color)
                        actions.focusCanvas()
                    }
                }
                ColorPicker("", selection: Binding(
                    get: { Color(nsColor: doc.color) },
                    set: { doc.setColor(NSColor($0)) }
                ), supportsOpacity: true)
                .labelsHidden()
                .frame(width: 26)
                .help(L("Custom color"))
            }

            Divider().frame(height: 20)

            HStack(spacing: 8) {
                Image(systemName: doc.sizeRange.upperBound > 20 ? "textformat.size" : "lineweight")
                    .foregroundStyle(.secondary)
                Slider(value: Binding(
                    get: { Double(doc.sizeValue) },
                    set: { doc.setSize(CGFloat($0.rounded())) }
                ), in: Double(doc.sizeRange.lowerBound)...Double(doc.sizeRange.upperBound))
                .frame(width: 100)
                Text("\(Int(doc.sizeValue))")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 22, alignment: .leading)
            }

            Toggle(isOn: Binding(get: { doc.filled }, set: { doc.setFilled($0) })) {
                Image(systemName: doc.filled ? "square.fill" : "square")
            }
            .toggleStyle(.button)
            .help(L("Fill shapes"))

            Spacer()

            HStack(spacing: 8) {
                ShareButton(action: actions.share)
                    .frame(width: 36)
                Button { actions.pin() } label: { Image(systemName: "pin") }
                    .help(L("Pin to screen (⇧⌘P)"))
                Button { actions.copy() } label: { Label(L("Copy"), systemImage: "doc.on.doc") }
                    .help(L("Copy (⌘C)"))
                Button { actions.save() } label: { Label(L("Save"), systemImage: "square.and.arrow.down") }
                    .buttonStyle(.borderedProminent)
                    .help(L("Save (⌘S) · Save As… (⌥⌘S)"))
                    .contextMenu { Button(L("Save As…")) { actions.saveAs() } }
            }
            .fixedSize()
            .controlSize(.regular)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func colorsMatch(_ a: NSColor, _ b: NSColor) -> Bool {
        guard let x = a.usingColorSpace(.sRGB), let y = b.usingColorSpace(.sRGB) else { return false }
        return abs(x.redComponent - y.redComponent) < 0.01
            && abs(x.greenComponent - y.greenComponent) < 0.01
            && abs(x.blueComponent - y.blueComponent) < 0.01
    }
}

private struct ToolButton: View {
    let tool: EditorTool
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: tool.symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 30, height: 28)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? Color.accentColor : (hover ? Color.primary.opacity(0.08) : .clear))
                )
        }
        .buttonStyle(.plain)
        .help("\(tool.title) (\(tool.key.uppercased()))")
        .onHover { hover = $0 }
    }
}

private struct IconButton: View {
    let symbol: String
    let help: String
    var enabled = true
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 28, height: 26)
                .background(RoundedRectangle(cornerRadius: 6).fill(hover && enabled ? Color.primary.opacity(0.08) : .clear))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .help(help)
        .onHover { hover = $0 }
    }
}

private struct ColorSwatch: View {
    let color: NSColor
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(nsColor: color))
                .frame(width: 18, height: 18)
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1))
                .padding(3)
                .overlay(Circle().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }
}

private struct ShareButton: NSViewRepresentable {
    let action: (NSView) -> Void

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: "Share")!, target: context.coordinator, action: #selector(Coordinator.click(_:)))
        button.bezelStyle = .rounded
        button.toolTip = L("Share")
        return button
    }

    func updateNSView(_ nsView: NSButton, context: Context) {
        context.coordinator.action = action
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    final class Coordinator: NSObject {
        var action: (NSView) -> Void
        init(action: @escaping (NSView) -> Void) { self.action = action }
        @objc func click(_ sender: NSButton) { action(sender) }
    }
}

private struct BackgroundButton: View {
    @ObservedObject var doc: EditorDocument
    @State private var showing = false

    var body: some View {
        Button {
            showing.toggle()
        } label: {
            Label(L("Background"), systemImage: doc.background.enabled ? "rectangle.inset.filled" : "rectangle.dashed")
        }
        .help(L("Add a background, padding and shadow"))
        .popover(isPresented: $showing, arrowEdge: .bottom) {
            BackgroundPanel(doc: doc).padding(16).frame(width: 280)
        }
    }
}

private struct BackgroundPanel: View {
    @ObservedObject var doc: EditorDocument

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(L("Background"), isOn: $doc.background.enabled)
                .toggleStyle(.switch)
                .font(.headline)

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(42), spacing: 8), count: 5), spacing: 8) {
                ForEach(Array(BackgroundPreset.all.enumerated()), id: \.offset) { index, preset in
                    Button {
                        doc.background.preset = index
                        doc.background.enabled = true
                    } label: {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(LinearGradient(colors: preset.colors.map { Color(nsColor: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 42, height: 30)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(doc.background.preset == index && doc.background.enabled ? Color.accentColor : Color.primary.opacity(0.15), lineWidth: doc.background.preset == index && doc.background.enabled ? 2.5 : 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(preset.name)
                }
            }

            Group {
                LabeledSlider(title: L("Padding"), value: $doc.background.padding, range: 8...160)
                LabeledSlider(title: L("Corner radius"), value: $doc.background.cornerRadius, range: 0...40)
                Toggle(L("Shadow"), isOn: $doc.background.shadow)
            }
            .disabled(!doc.background.enabled)
        }
    }
}

private struct LabeledSlider: View {
    let title: String
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value))").foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.system(size: 12))
            Slider(value: $value, in: range)
        }
    }
}
