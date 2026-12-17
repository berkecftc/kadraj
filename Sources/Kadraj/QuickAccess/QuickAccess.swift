import AppKit
import SwiftUI

/// Floating thumbnails shown in a screen corner after each capture.
@MainActor
final class QuickAccessManager {
    static let shared = QuickAccessManager()

    private var cards: [QuickAccessCard] = [] // index 0 = newest, bottom of the stack
    private(set) var lastClosed: CaptureItem?
    private var screen: NSScreen?

    var cardWidth: CGFloat { Settings.quickAccessSize.width }
    private let spacing: CGFloat = 12
    private let margin: CGFloat = 20
    private let maxCards = 6

    func show(_ item: CaptureItem) {
        if cards.isEmpty { screen = NSScreen.withMouse }
        let card = QuickAccessCard(item: item, manager: self)
        cards.insert(card, at: 0)
        while cards.count > maxCards, let oldest = cards.last {
            close(oldest, remember: false)
        }
        layout(newCard: card)
        card.scheduleAutoClose()
    }

    func size(for item: CaptureItem) -> NSSize {
        let aspect = CGFloat(item.image.height) / max(1, CGFloat(item.image.width))
        let w = cardWidth
        return NSSize(width: w, height: min(max(w * aspect, w * 0.47), w * 1.05))
    }

    private func layout(newCard: QuickAccessCard? = nil) {
        guard let screen = screen ?? NSScreen.main else { return }
        let vf = screen.visibleFrame
        let position = Settings.quickAccessPosition
        var offset = margin
        for card in cards {
            let x = position.isLeft ? vf.minX + margin : vf.maxX - margin - card.size.width
            let y = position.isBottom ? vf.minY + offset : vf.maxY - offset - card.size.height
            let target = NSRect(x: x, y: y, width: card.size.width, height: card.size.height)
            if card === newCard {
                card.panel.setFrame(target.offsetBy(dx: slideDistance(for: card.size.width), dy: 0), display: false)
                card.panel.alphaValue = 1
                card.panel.orderFrontRegardless()
            }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                card.panel.animator().setFrame(target, display: true)
            }
            offset += card.size.height + spacing
        }
    }

    /// Horizontal distance that moves a card off the screen edge it is docked to.
    private func slideDistance(for width: CGFloat) -> CGFloat {
        let d = width + margin + 30
        return Settings.quickAccessPosition.isLeft ? -d : d
    }

    func close(_ card: QuickAccessCard, remember: Bool = true) {
        card.cancelAutoClose()
        guard let index = cards.firstIndex(where: { $0 === card }) else { return }
        cards.remove(at: index)
        if remember { lastClosed = card.item }
        let panel = card.panel
        let frame = panel.frame.offsetBy(dx: slideDistance(for: panel.frame.width), dy: 0)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })
        if cards.isEmpty { screen = nil } else { layout() }
    }

    func restoreLastClosed() {
        guard let item = lastClosed else {
            NSSound.beep()
            return
        }
        lastClosed = nil
        show(item)
    }

    func closeAll() {
        for card in cards { close(card, remember: false) }
    }
}

@MainActor
final class CardModel: ObservableObject {
    @Published var hovering = false
    @Published var busy = false
}

@MainActor
final class QuickAccessCard {
    let item: CaptureItem
    let panel: NSPanel
    let size: NSSize
    private let model = CardModel()
    private weak var manager: QuickAccessManager?
    private var timer: Timer?

    init(item: CaptureItem, manager: QuickAccessManager) {
        self.item = item
        self.manager = manager
        size = manager.size(for: item)

        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let actions = CardActions(
            copy: { [weak self] in self?.copy() },
            save: { [weak self] in self?.save() },
            annotate: { [weak self] in self?.annotate() },
            pin: { [weak self] in self?.pin() },
            close: { [weak self] in self?.dismiss() },
            reveal: { [weak self] in self?.reveal() },
            open: { [weak self] in self?.openMedia() },
            makeGIF: { [weak self] in self?.makeGIF() },
            dragProvider: { [weak self] in
                guard let url = self?.item.fileForSharing() else { return NSItemProvider() }
                return NSItemProvider(contentsOf: url) ?? NSItemProvider()
            }
        )
        let root = QuickAccessView(item: item, model: model, actions: actions)
            .frame(width: size.width, height: size.height)
        let host = FirstMouseHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: size)
        host.autoresizingMask = [.width, .height]

        let container = HoverTrackingView(frame: NSRect(origin: .zero, size: size))
        container.onHover = { [weak self] inside in
            guard let self else { return }
            self.model.hovering = inside
            if inside { self.cancelAutoClose() } else { self.scheduleAutoClose() }
        }
        container.addSubview(host)
        panel.contentView = container
    }

    // MARK: Timer

    func scheduleAutoClose() {
        cancelAutoClose()
        let timeout = Settings.quickAccessTimeout
        guard timeout > 0 else { return }
        timer = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismiss() }
        }
    }

    func cancelAutoClose() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: Actions

    private func dismiss() { manager?.close(self) }

    private func copy() {
        if let url = item.mediaURL {
            Clipboard.copy(file: item.savedURL ?? url)
        } else {
            Clipboard.copy(item.image, scale: item.scale)
        }
        Toast.show(L("Copied to clipboard"), symbol: "doc.on.clipboard.fill")
        dismiss()
    }

    @discardableResult
    private func ensureSaved() -> URL? {
        if let saved = item.savedURL { return saved }
        do {
            if let url = item.mediaURL {
                item.savedURL = try FileSaver.saveFile(copying: url)
            } else {
                item.savedURL = try FileSaver.save(item.image, scale: item.scale)
            }
            return item.savedURL
        } catch {
            Toast.show(L("Could not save: %@", error.localizedDescription), symbol: "exclamationmark.triangle.fill", duration: 2.5)
            return nil
        }
    }

    private func save() {
        guard ensureSaved() != nil else { return }
        Toast.show(L("Saved to %@", FileSaver.saveDirectoryDisplayName), symbol: "checkmark.circle.fill")
        dismiss()
    }

    private func annotate() {
        EditorWindowController.open(image: item.image, scale: item.scale)
        dismiss()
    }

    private func pin() {
        PinWindowController.show(image: item.image, scale: item.scale)
        dismiss()
    }

    private func reveal() {
        guard let url = ensureSaved() else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func openMedia() {
        guard let url = item.savedURL ?? item.mediaURL else { return }
        NSWorkspace.shared.open(url)
    }

    private func makeGIF() {
        guard let url = item.mediaURL, !item.isGIF, !model.busy else { return }
        model.busy = true
        Task {
            do {
                let gif = try await GIFExporter.export(videoURL: url, fps: Settings.gifFPS, maxWidth: Settings.gifMaxWidth)
                model.busy = false
                dismiss()
                await CaptureOutput.handle(media: gif)
            } catch {
                model.busy = false
                Toast.show(L("GIF export failed"), symbol: "exclamationmark.triangle.fill")
            }
        }
    }
}

struct CardActions {
    let copy: () -> Void
    let save: () -> Void
    let annotate: () -> Void
    let pin: () -> Void
    let close: () -> Void
    let reveal: () -> Void
    let open: () -> Void
    let makeGIF: () -> Void
    let dragProvider: () -> NSItemProvider
}

final class HoverTrackingView: NSView {
    var onHover: ((Bool) -> Void)?
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let a = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(a)
        area = a
    }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
}

private struct QuickAccessView: View {
    let item: CaptureItem
    @ObservedObject var model: CardModel
    let actions: CardActions

    var body: some View {
        ZStack {
            Image(decorative: item.image, scale: 1)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

            if item.isMedia && !model.hovering {
                VStack {
                    Spacer()
                    HStack {
                        Label(badgeText, systemImage: item.isGIF ? "photo.stack" : "video.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(.black.opacity(0.6)))
                        Spacer()
                    }
                }
                .padding(8)
            }

            if model.hovering {
                Color.black.opacity(0.45)
                VStack(spacing: 8) {
                    PillButton(title: L("Copy"), action: actions.copy)
                    PillButton(title: L("Save"), action: actions.save)
                }
                VStack {
                    HStack {
                        CornerButton(symbol: "xmark", help: L("Close"), action: actions.close)
                        Spacer()
                        if item.isMedia {
                            if !item.isGIF {
                                CornerButton(symbol: "photo.stack", help: L("Convert to GIF"), action: actions.makeGIF)
                            }
                        } else {
                            CornerButton(symbol: "pin.fill", help: L("Pin to screen"), action: actions.pin)
                        }
                    }
                    Spacer()
                    HStack {
                        if item.isMedia {
                            CornerButton(symbol: "play.fill", help: L("Open"), action: actions.open)
                        } else {
                            CornerButton(symbol: "pencil.tip", help: L("Annotate"), action: actions.annotate)
                        }
                        Spacer()
                        CornerButton(symbol: "folder", help: L("Show in Finder"), action: actions.reveal)
                    }
                }
                .padding(8)
            }

            if model.busy {
                Color.black.opacity(0.55)
                ProgressView().controlSize(.small).tint(.white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { item.isMedia ? actions.open() : actions.annotate() }
        .onDrag { actions.dragProvider() }
        .animation(.easeOut(duration: 0.12), value: model.hovering)
    }

    private var badgeText: String {
        let kind = item.isGIF ? L("GIF") : L("Video")
        guard let d = item.duration, d > 0 else { return kind }
        let s = Int(d.rounded())
        return "\(kind) · \(s / 60):\(String(format: "%02d", s % 60))"
    }
}

private struct PillButton: View {
    let title: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.black)
                .frame(width: 86, height: 26)
                .background(Capsule().fill(Color.white.opacity(hover ? 1 : 0.9)))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

private struct CornerButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.white.opacity(hover ? 0.35 : 0.2)))
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hover = $0 }
    }
}
