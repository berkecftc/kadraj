import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private static var shared: SettingsWindowController?
    private let window: NSWindow
    private var observation: NSKeyValueObservation?

    static func show() {
        if let existing = shared {
            existing.window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let controller = SettingsWindowController()
        shared = controller
        AppActivation.windowOpened()
        controller.window.center()
        controller.window.makeKeyAndOrderFront(nil)
    }

    private override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 560),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.isReleasedWhenClosed = false
        window.title = L("Kadraj Settings")
        window.contentView = NSHostingView(rootView: SettingsView())
        window.delegate = self
        observation = UserDefaults.standard.observe(\.language) { [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.window.title = L("Kadraj Settings") } }
        }
    }

    func windowWillClose(_ notification: Notification) {
        observation?.invalidate()
        Self.shared = nil
        AppActivation.windowClosed()
    }
}

struct SettingsView: View {
    @AppStorage(SettingsKey.language) private var language = AppLanguage.system.rawValue
    @State private var resetToken = UUID()

    var body: some View {
        TabView {
            GeneralSettings(onReset: { resetToken = UUID() })
                .tabItem { Label(L("General"), systemImage: "gearshape") }
            CaptureSettings()
                .tabItem { Label(L("Capture"), systemImage: "camera.viewfinder") }
            EditorSettings()
                .tabItem { Label(L("Editor"), systemImage: "pencil.and.outline") }
            RecordingSettings()
                .tabItem { Label(L("Recording"), systemImage: "record.circle") }
            ShortcutSettings()
                .tabItem { Label(L("Shortcuts"), systemImage: "keyboard") }
        }
        .frame(width: 600, height: 560)
        // Rebuild every label when the language changes or settings are reset.
        .id("\(language)-\(resetToken)")
    }
}

// MARK: - General

private struct GeneralSettings: View {
    let onReset: () -> Void

    @AppStorage(SettingsKey.language) private var language = AppLanguage.system.rawValue
    @AppStorage(SettingsKey.menuBarIcon) private var menuBarIcon = MenuBarIcon.all[0]
    @AppStorage(SettingsKey.showMenuBarIcon) private var showMenuBarIcon = true
    @AppStorage(SettingsKey.showQuickAccess) private var showQuickAccess = true
    @AppStorage(SettingsKey.openEditorAfterCapture) private var openEditor = false
    @AppStorage(SettingsKey.autoCopy) private var autoCopy = true
    @AppStorage(SettingsKey.autoSave) private var autoSave = false
    @AppStorage(SettingsKey.playSound) private var playSound = true
    @AppStorage(SettingsKey.quickAccessPosition) private var position = QuickAccessPosition.bottomLeft.rawValue
    @AppStorage(SettingsKey.quickAccessSize) private var size = QuickAccessSize.medium.rawValue
    @AppStorage(SettingsKey.quickAccessTimeout) private var timeout = 0.0
    @AppStorage(SettingsKey.saveDirectory) private var saveDirectory = Settings.defaultSaveDirectory
    @AppStorage(SettingsKey.fileNamePrefix) private var prefix = "Kadraj"
    @AppStorage(SettingsKey.imageFormat) private var imageFormat = ImageFormat.png.rawValue
    @AppStorage(SettingsKey.jpegQuality) private var jpegQuality = 0.9
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section(L("Language & appearance")) {
                Picker(L("Language"), selection: $language) {
                    ForEach(AppLanguage.allCases) { Text($0.title).tag($0.rawValue) }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Toggle(L("Show icon in menu bar"), isOn: $showMenuBarIcon)
                    Text(L("When hidden, shortcuts keep working. Open Kadraj again from Applications to reach settings. You can also hold ⌘ and drag the icon out of the menu bar."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                LabeledContent(L("Menu bar icon")) {
                    HStack(spacing: 4) {
                        ForEach(MenuBarIcon.all, id: \.self) { name in
                            Button {
                                menuBarIcon = name
                            } label: {
                                Image(systemName: name)
                                    .font(.system(size: 13))
                                    .frame(width: 28, height: 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(menuBarIcon == name ? Color.accentColor.opacity(0.25) : Color.clear)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(menuBarIcon == name ? Color.accentColor : Color.primary.opacity(0.12))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Section(L("After capture")) {
                Toggle(L("Show Quick Access overlay"), isOn: $showQuickAccess)
                    .disabled(openEditor)
                Toggle(L("Open editor right away"), isOn: $openEditor)
                Toggle(L("Copy to clipboard"), isOn: $autoCopy)
                Toggle(L("Save to folder automatically"), isOn: $autoSave)
                Toggle(L("Play capture sound"), isOn: $playSound)
            }

            Section(L("Quick Access overlay")) {
                Picker(L("Position"), selection: $position) {
                    ForEach(QuickAccessPosition.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker(L("Size"), selection: $size) {
                    ForEach(QuickAccessSize.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                Picker(L("Close automatically"), selection: $timeout) {
                    Text(L("Never")).tag(0.0)
                    ForEach([5, 10, 30], id: \.self) { s in
                        Text(L("After %d seconds", s)).tag(Double(s))
                    }
                }
            }
            .disabled(!showQuickAccess || openEditor)

            Section(L("Saving")) {
                LabeledContent(L("Save location")) {
                    HStack {
                        Text((saveDirectory as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button(L("Choose…")) { chooseFolder() }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    TextField(L("File name prefix"), text: $prefix)
                    Text(L("Example: %@", "\(FileSaver.timestampName(prefix: Settings.fileNamePrefix)).\(imageFormat)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Picker(L("Image format"), selection: $imageFormat) {
                    ForEach(ImageFormat.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                if imageFormat == ImageFormat.jpg.rawValue {
                    LabeledContent(L("JPEG quality")) {
                        HStack {
                            Slider(value: $jpegQuality, in: 0.3...1, step: 0.05).frame(width: 180)
                            Text("\(Int((jpegQuality * 100).rounded()))%")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                }
            }

            Section(L("Startup")) {
                Toggle(L("Launch at login"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            NSSound.beep()
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                HStack {
                    Spacer()
                    Button(L("Reset all settings"), role: .destructive) { confirmReset() }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: saveDirectory)
        if panel.runModal() == .OK, let url = panel.url {
            saveDirectory = url.path
        }
    }

    private func confirmReset() {
        let alert = NSAlert()
        alert.messageText = L("Reset all settings to their defaults?")
        alert.informativeText = L("Shortcuts and the save location are reset too.")
        alert.addButton(withTitle: L("Reset"))
        alert.addButton(withTitle: L("Cancel"))
        alert.buttons.first?.hasDestructiveAction = true
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Settings.resetAll()
        HotKeyManager.shared.reload()
        launchAtLogin = SMAppService.mainApp.status == .enabled
        onReset()
    }
}

// MARK: - Capture

private struct CaptureSettings: View {
    @AppStorage(SettingsKey.freezeScreen) private var freezeScreen = true
    @AppStorage(SettingsKey.showMagnifier) private var showMagnifier = true
    @AppStorage(SettingsKey.showCrosshair) private var showCrosshair = true
    @AppStorage(SettingsKey.showSelectionHints) private var showHints = true
    @AppStorage(SettingsKey.overlayDim) private var dim = 0.38
    @AppStorage(SettingsKey.windowShadow) private var windowShadow = true
    @AppStorage(SettingsKey.hideIconsWhileCapturing) private var hideIcons = false
    @AppStorage(SettingsKey.selfTimerSeconds) private var timer = 5

    var body: some View {
        Form {
            Section(L("Area selection")) {
                Toggle(L("Freeze screen while selecting"), isOn: $freezeScreen)
                Toggle(L("Show magnifier"), isOn: $showMagnifier)
                    .disabled(!freezeScreen)
                Toggle(L("Show crosshair lines"), isOn: $showCrosshair)
                Toggle(L("Show keyboard hints"), isOn: $showHints)
                LabeledContent(L("Dim background")) {
                    HStack {
                        Slider(value: $dim, in: 0...0.7).frame(width: 180)
                        Text("\(Int((dim * 100).rounded()))%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }
            }
            Section(L("Window capture")) {
                Toggle(L("Include window shadow"), isOn: $windowShadow)
            }
            Section(L("Self-timer")) {
                Picker(L("Delay"), selection: $timer) {
                    ForEach([3, 5, 10], id: \.self) { Text(L("%d seconds", $0)).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section(L("Desktop")) {
                Toggle(L("Hide desktop icons while capturing"), isOn: $hideIcons)
            }
            Section {
                Text(L("Tip: while selecting an area press Space to switch to window capture, Return to capture the whole screen and hold Shift for a square selection."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Editor

private struct EditorSettings: View {
    @AppStorage(SettingsKey.editorColor) private var colorHex = Settings.defaultEditorColor
    @AppStorage(SettingsKey.editorLineWidth) private var lineWidth = 4.0
    @AppStorage(SettingsKey.editorFontSize) private var fontSize = 24.0
    @AppStorage(SettingsKey.editorBackground) private var background = false
    @AppStorage(SettingsKey.editorBackgroundPreset) private var preset = 0
    @AppStorage(SettingsKey.editorAppearance) private var appearance = WindowAppearance.system.rawValue

    var body: some View {
        Form {
            Section(L("New annotations")) {
                LabeledContent(L("Default color")) {
                    HStack(spacing: 6) {
                        ForEach(Array(EditorDocument.palette.enumerated()), id: \.offset) { _, color in
                            let hex = color.hexValue
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(nsColor: color))
                                    .frame(width: 16, height: 16)
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.2)))
                                    .padding(3)
                                    .overlay(Circle().strokeBorder(colorHex == hex ? Color.accentColor : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                        ColorPicker("", selection: Binding(
                            get: { Color(nsColor: NSColor(hex: UInt32(truncatingIfNeeded: colorHex))) },
                            set: { colorHex = NSColor($0).hexValue }
                        ), supportsOpacity: false)
                        .labelsHidden()
                    }
                }
                LabeledContent(L("Line width")) {
                    HStack {
                        Slider(value: $lineWidth, in: 1...20, step: 1).frame(width: 180)
                        Text("\(Int(lineWidth))").monospacedDigit().foregroundStyle(.secondary).frame(width: 30, alignment: .trailing)
                    }
                }
                LabeledContent(L("Text size")) {
                    HStack {
                        Slider(value: $fontSize, in: 10...96, step: 1).frame(width: 180)
                        Text("\(Int(fontSize))").monospacedDigit().foregroundStyle(.secondary).frame(width: 30, alignment: .trailing)
                    }
                }
            }

            Section(L("Background")) {
                Toggle(L("Background by default"), isOn: $background)
                LabeledContent(L("Background style")) {
                    HStack(spacing: 6) {
                        ForEach(Array(BackgroundPreset.all.enumerated()), id: \.offset) { index, p in
                            Button {
                                preset = index
                            } label: {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(LinearGradient(colors: p.colors.map { Color(nsColor: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 26, height: 20)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .strokeBorder(preset == index ? Color.accentColor : Color.primary.opacity(0.15), lineWidth: preset == index ? 2 : 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(p.name)
                        }
                    }
                }
                .disabled(!background)
            }

            Section(L("Window appearance")) {
                Picker(L("Window appearance"), selection: $appearance) {
                    ForEach(WindowAppearance.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Recording

private struct RecordingSettings: View {
    @AppStorage(SettingsKey.recordFPS) private var fps = 30
    @AppStorage(SettingsKey.recordCursor) private var cursor = true
    @AppStorage(SettingsKey.recordAudio) private var audio = false
    @AppStorage(SettingsKey.recordCountdown) private var countdown = 0
    @AppStorage(SettingsKey.gifFPS) private var gifFPS = 15
    @AppStorage(SettingsKey.gifMaxWidth) private var gifWidth = 960

    var body: some View {
        Form {
            Section(L("Video")) {
                Picker(L("Frame rate"), selection: $fps) {
                    ForEach([24, 30, 60], id: \.self) { Text("\($0) fps").tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle(L("Show mouse cursor"), isOn: $cursor)
                Toggle(L("Record system audio"), isOn: $audio)
                Picker(L("Countdown before recording"), selection: $countdown) {
                    Text(L("Off")).tag(0)
                    ForEach([3, 5], id: \.self) { Text(L("%d seconds", $0)).tag($0) }
                }
            }
            Section(L("GIF")) {
                Picker(L("Frame rate"), selection: $gifFPS) {
                    ForEach([10, 15, 20, 25], id: \.self) { Text("\($0) fps").tag($0) }
                }
                .pickerStyle(.segmented)
                Picker(L("Maximum width"), selection: $gifWidth) {
                    ForEach([480, 640, 960, 1280, 1920], id: \.self) { Text("\($0) px").tag($0) }
                }
            }
            Section {
                Text(L("Click the menu bar icon or press the recording shortcut again to stop."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Shortcuts

private struct ShortcutSettings: View {
    var body: some View {
        Form {
            Section(L("Global shortcuts")) {
                ForEach(HotKeyAction.allCases) { action in
                    LabeledContent(action.title) {
                        ShortcutRecorder(action: action)
                    }
                }
            }
            Section {
                Text(L("Click a shortcut and press a new key combination. It must include ⌘, ⌥ or ⌃. Press Esc to cancel."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct ShortcutRecorder: View {
    let action: HotKeyAction
    @State private var shortcut: Shortcut?
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                recording ? stop() : start()
            } label: {
                Text(recording ? L("Press keys…") : (shortcut?.displayString ?? L("None")))
                    .font(.system(size: 12, weight: .medium).monospaced())
                    .frame(minWidth: 96)
            }
            .foregroundStyle(recording ? Color.accentColor : Color.primary)

            Button {
                set(shortcut == nil ? action.defaultShortcut : nil)
            } label: {
                Image(systemName: shortcut == nil ? "arrow.counterclockwise" : "xmark.circle.fill")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(shortcut == nil ? L("Restore default") : L("Remove shortcut"))
        }
        .onAppear { shortcut = action.shortcut }
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        HotKeyManager.shared.unregisterAll()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stop()
                return nil
            }
            if let s = Shortcut(event: event) {
                set(s)
                stop()
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func stop() {
        guard recording || monitor != nil else { return }
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        HotKeyManager.shared.reload()
    }

    private func set(_ s: Shortcut?) {
        action.shortcut = s
        shortcut = s
        HotKeyManager.shared.reload()
    }
}
