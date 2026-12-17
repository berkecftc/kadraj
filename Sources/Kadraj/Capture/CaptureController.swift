import AppKit

/// Coordinates every kind of still capture: area, window, fullscreen, previous area and OCR.
@MainActor
final class CaptureController {
    static let shared = CaptureController()

    enum Purpose { case screenshot, text }

    private var overlay: SelectionOverlay?
    private var busy = false
    private var lastArea: (display: CGDirectDisplayID, rect: CGRect)?
    private var temporarilyHidIcons = false

    var hasPreviousArea: Bool { lastArea != nil }

    // MARK: Public actions

    func captureArea() { beginSelection(mode: .area, purpose: .screenshot) }
    func captureWindow() { beginSelection(mode: .window, purpose: .screenshot) }
    func captureText() { beginSelection(mode: .area, purpose: .text) }

    func captureFullscreen(delay: Int = 0) {
        guard !busy, Permissions.ensureScreenCapture() else { return }
        busy = true
        Task {
            defer { busy = false }
            if delay > 0 {
                for i in stride(from: delay, to: 0, by: -1) {
                    Toast.show(L("Capturing in %d…", i), symbol: "timer", duration: 0.9)
                    try? await Task.sleep(for: .seconds(1))
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
            await prepareDesktop()
            let screen = NSScreen.withMouse
            do {
                let image = try await ScreenCapture.captureScreen(screen)
                CaptureOutput.handle(image: image, scale: screen.backingScaleFactor)
            } catch {
                failed(error)
            }
            restoreDesktop()
        }
    }

    func capturePreviousArea() {
        guard let last = lastArea,
              let screen = NSScreen.screens.first(where: { $0.displayID == last.display }) else {
            captureArea()
            return
        }
        guard !busy, Permissions.ensureScreenCapture() else { return }
        busy = true
        Task {
            defer { busy = false }
            await prepareDesktop()
            do {
                let full = try await ScreenCapture.captureScreen(screen)
                if let image = ScreenCapture.crop(full, screenSize: screen.frame.size, rect: last.rect) {
                    CaptureOutput.handle(image: image, scale: screen.backingScaleFactor)
                }
            } catch {
                failed(error)
            }
            restoreDesktop()
        }
    }

    // MARK: Selection

    private func beginSelection(mode: OverlayMode, purpose: Purpose) {
        guard !busy, overlay == nil, Permissions.ensureScreenCapture() else { return }
        busy = true
        Task {
            await prepareDesktop()
            var frozen: [CGDirectDisplayID: CGImage] = [:]
            if Settings.freezeScreen || purpose == .text {
                for screen in NSScreen.screens {
                    if let image = try? await ScreenCapture.captureScreen(screen) {
                        frozen[screen.displayID] = image
                    }
                }
                if frozen.isEmpty {
                    restoreDesktop()
                    busy = false
                    Permissions.showDeniedAlert()
                    return
                }
            }

            let hint: String
            switch (purpose, mode) {
            case (.text, _): hint = [L("Select text to copy"), L("Esc to cancel")].joined(separator: "  ·  ")
            case (_, .window): hint = [L("Click a window"), L("Space: area mode"), L("Esc to cancel")].joined(separator: "  ·  ")
            case (_, .area): hint = [L("Drag to select"), L("Space: window"), L("Return: full screen"), L("Esc to cancel")].joined(separator: "  ·  ")
            }

            let overlay = SelectionOverlay(
                mode: mode,
                frozen: frozen,
                allowsWindowMode: purpose == .screenshot,
                showsMagnifier: Settings.showMagnifier && !frozen.isEmpty,
                hint: hint
            ) { [weak self] result in
                guard let self else { return }
                self.overlay = nil
                Task {
                    await self.handle(result, frozen: frozen, purpose: purpose)
                    self.restoreDesktop()
                    self.busy = false
                }
            }
            self.overlay = overlay
            overlay.begin()
        }
    }

    private func handle(_ result: OverlayResult, frozen: [CGDirectDisplayID: CGImage], purpose: Purpose) async {
        switch result {
        case .cancelled:
            return

        case let .area(screen, rect):
            lastArea = (screen.displayID, rect)
            var image: CGImage?
            if let full = frozen[screen.displayID] {
                image = ScreenCapture.crop(full, screenSize: screen.frame.size, rect: rect)
            } else {
                try? await Task.sleep(for: .milliseconds(120))
                if let full = try? await ScreenCapture.captureScreen(screen) {
                    image = ScreenCapture.crop(full, screenSize: screen.frame.size, rect: rect)
                }
            }
            deliver(image, scale: screen.backingScaleFactor, purpose: purpose)

        case let .window(info):
            let center = CGPoint(x: info.frame.midX, y: info.frame.midY)
            let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.withMouse
            do {
                let image = try await ScreenCapture.captureWindow(id: info.id)
                deliver(image, scale: screen.backingScaleFactor, purpose: purpose)
            } catch {
                failed(error)
            }
        }
    }

    private func deliver(_ image: CGImage?, scale: CGFloat, purpose: Purpose) {
        guard let image else {
            Toast.show(L("Capture failed"), symbol: "exclamationmark.triangle.fill")
            return
        }
        switch purpose {
        case .screenshot:
            CaptureOutput.handle(image: image, scale: scale)
        case .text:
            Task {
                do {
                    let text = try await TextRecognizer.recognize(image)
                    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Toast.show(L("No text found"), symbol: "text.magnifyingglass")
                    } else {
                        Clipboard.copy(text: text)
                        Toast.show(L("Copied %d characters", text.count), symbol: "doc.on.clipboard.fill")
                    }
                } catch {
                    failed(error)
                }
            }
        }
    }

    private func failed(_ error: Error) {
        NSLog("Kadraj capture failed: \(error)")
        Toast.show(L("Capture failed"), symbol: "exclamationmark.triangle.fill")
    }

    // MARK: Desktop icons

    private func prepareDesktop() async {
        guard Settings.hideIconsWhileCapturing, !DesktopIconHider.shared.isHidden else { return }
        DesktopIconHider.shared.setHidden(true)
        temporarilyHidIcons = true
        try? await Task.sleep(for: .milliseconds(180))
    }

    private func restoreDesktop() {
        guard temporarilyHidIcons else { return }
        temporarilyHidIcons = false
        DesktopIconHider.shared.setHidden(false)
    }
}
