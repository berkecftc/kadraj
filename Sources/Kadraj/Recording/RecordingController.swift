import AppKit
import ScreenCaptureKit

@MainActor
final class RecordingController {
    static let shared = RecordingController()

    private(set) var isRecording = false
    private(set) var startDate: Date?
    private(set) var recordingGIF = false
    var onStateChange: (() -> Void)?

    private var recorder: ScreenRecorder?
    private var overlay: SelectionOverlay?
    private var borderWindow: NSWindow?
    private var starting = false

    func toggle(gif: Bool) {
        if isRecording { stop() } else { start(gif: gif) }
    }

    func start(gif: Bool) {
        guard !isRecording, !starting, overlay == nil, Permissions.ensureScreenCapture() else { return }
        let hint = [gif ? L("Drag to select GIF area") : L("Drag to select recording area"), L("Return: full screen"), L("Esc to cancel")]
            .joined(separator: "  ·  ")
        let overlay = SelectionOverlay(mode: .area, frozen: [:], allowsWindowMode: false, showsMagnifier: false, hint: hint) { [weak self] result in
            guard let self else { return }
            self.overlay = nil
            guard case let .area(screen, rect) = result else { return }
            Task { await self.begin(screen: screen, rect: rect, gif: gif) }
        }
        self.overlay = overlay
        overlay.begin()
    }

    private func begin(screen: NSScreen, rect: CGRect, gif: Bool) async {
        starting = true
        defer { starting = false }
        let isFullScreen = abs(rect.width - screen.frame.width) < 1 && abs(rect.height - screen.frame.height) < 1
        if !isFullScreen {
            showBorder(around: rect.offsetBy(dx: screen.frame.minX, dy: screen.frame.minY))
        }
        try? await Task.sleep(for: .milliseconds(200))
        let countdown = Settings.recordCountdown
        if countdown > 0 {
            for i in stride(from: countdown, to: 0, by: -1) {
                Toast.show(L("Recording starts in %d…", i), symbol: "record.circle", duration: 0.9)
                try? await Task.sleep(for: .seconds(1))
            }
            try? await Task.sleep(for: .milliseconds(250))
        }

        do {
            let content = try await ScreenCapture.shareableContent()
            let display = try ScreenCapture.display(for: screen, in: content)
            let filter = ScreenCapture.filter(display: display, content: content)
            let source = isFullScreen ? nil : CGRect(x: rect.minX, y: screen.frame.height - rect.maxY, width: rect.width, height: rect.height)
            let name = FileSaver.timestampName(prefix: "\(Settings.fileNamePrefix) \(gif ? "GIF" : L("Recording"))")
            let recorder = ScreenRecorder(outputURL: FileSaver.tempURL(name: name, ext: "mp4"))
            try await recorder.start(
                filter: filter,
                sourceRect: source,
                pointSize: rect.size,
                scale: CGFloat(filter.pointPixelScale),
                fps: gif ? max(Settings.gifFPS, 15) : Settings.recordFPS,
                showsCursor: Settings.recordCursor,
                captureAudio: !gif && Settings.recordAudio
            )
            self.recorder = recorder
            recordingGIF = gif
            isRecording = true
            startDate = Date()
            onStateChange?()
        } catch {
            NSLog("Kadraj could not start recording: \(error)")
            hideBorder()
            Toast.show(L("Could not start recording"), symbol: "exclamationmark.triangle.fill")
        }
    }

    func stop() {
        guard isRecording, let recorder else { return }
        isRecording = false
        self.recorder = nil
        startDate = nil
        hideBorder()
        onStateChange?()
        let gif = recordingGIF

        Task {
            do {
                let url = try await recorder.stop()
                if gif {
                    Toast.show(L("Creating GIF…"), symbol: "hourglass", duration: 3)
                    let gifURL = try await GIFExporter.export(videoURL: url, fps: Settings.gifFPS, maxWidth: Settings.gifMaxWidth)
                    try? FileManager.default.removeItem(at: url)
                    await CaptureOutput.handle(media: gifURL)
                } else {
                    await CaptureOutput.handle(media: url)
                }
            } catch {
                NSLog("Kadraj recording failed: \(error)")
                Toast.show(L("Recording failed"), symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    // MARK: Border

    private func showBorder(around rect: CGRect) {
        let frame = rect.insetBy(dx: -4, dy: -4)
        let w = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.level = .statusBar
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        w.contentView = RecordingBorderView(frame: NSRect(origin: .zero, size: frame.size))
        w.orderFrontRegardless()
        borderWindow = w
    }

    private func hideBorder() {
        borderWindow?.orderOut(nil)
        borderWindow = nil
    }
}

private final class RecordingBorderView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 2, dy: 2)
        let outer = NSBezierPath(rect: r)
        outer.lineWidth = 3
        NSColor.black.withAlphaComponent(0.35).setStroke()
        outer.stroke()
        let dashed = NSBezierPath(rect: r)
        dashed.lineWidth = 1.5
        dashed.setLineDash([6, 4], count: 2, phase: 0)
        NSColor.systemRed.setStroke()
        dashed.stroke()
    }
}
