import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private static var shared: SettingsWindowController?
    private let window: NSWindow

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
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 460),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.isReleasedWhenClosed = false
        window.title = "Kadraj Settings"
        window.contentView = NSHostingView(rootView: SettingsView())
        window.delegate = self
    }

    func windowWillClose(_ notification: Notification) {
        Self.shared = nil
        AppActivation.windowClosed()
    }
}

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            CaptureSettings().tabItem { Label("Capture", systemImage: "camera.viewfinder") }
            RecordingSettings().tabItem { Label("Recording", systemImage: "record.circle") }
            ShortcutSettings().tabItem { Label("Shortcuts", systemImage: "keyboard") }
        }
        .frame(width: 560, height: 460)
    }
}

private struct GeneralSettings: View {
    @AppStorage(SettingsKey.showQuickAccess) private var showQuickAccess = true
    @AppStorage(SettingsKey.autoCopy) private var autoCopy = true
    @AppStorage(SettingsKey.autoSave) private var autoSave = false
    @AppStorage(SettingsKey.quickAccessTimeout) private var timeout = 0.0
    @AppStorage(SettingsKey.playSound) private var playSound = true
    @AppStorage(SettingsKey.saveDirectory) private var saveDirectory = Settings.defaultSaveDirectory
    @AppStorage(SettingsKey.imageFormat) private var imageFormat = ImageFormat.png.rawValue
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("After capture") {
                Toggle("Show Quick Access overlay", isOn: $showQuickAccess)
                Picker("Close overlay automatically", selection: $timeout) {
                    Text("Never").tag(0.0)
                    Text("After 5 seconds").tag(5.0)
                    Text("After 10 seconds").tag(10.0)
                    Text("After 30 seconds").tag(30.0)
                }
                .disabled(!showQuickAccess)
                Toggle("Copy to clipboard", isOn: $autoCopy)
                Toggle("Save to folder automatically", isOn: $autoSave)
                Toggle("Play capture sound", isOn: $playSound)
            }
            Section("Saving") {
                LabeledContent("Save location") {
                    HStack {
                        Text((saveDirectory as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button("Choose…") { chooseFolder() }
                    }
                }
                Picker("Image format", selection: $imageFormat) {
                    ForEach(ImageFormat.allCases) { Text($0.title).tag($0.rawValue) }
                }
            }
            Section {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            NSSound.beep()
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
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
}

private struct CaptureSettings: View {
    @AppStorage(SettingsKey.freezeScreen) private var freezeScreen = true
    @AppStorage(SettingsKey.showMagnifier) private var showMagnifier = true
    @AppStorage(SettingsKey.windowShadow) private var windowShadow = true
    @AppStorage(SettingsKey.hideIconsWhileCapturing) private var hideIcons = false

    var body: some View {
        Form {
            Section("Area selection") {
                Toggle("Freeze screen while selecting", isOn: $freezeScreen)
                Toggle("Show magnifier", isOn: $showMagnifier)
                    .disabled(!freezeScreen)
            }
            Section("Window capture") {
                Toggle("Include window shadow", isOn: $windowShadow)
            }
            Section("Desktop") {
                Toggle("Hide desktop icons while capturing", isOn: $hideIcons)
            }
            Section {
                Text("Tip: while selecting an area press Space to switch to window capture, Return to capture the whole screen and hold Shift for a square selection.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct RecordingSettings: View {
    @AppStorage(SettingsKey.recordFPS) private var fps = 30
    @AppStorage(SettingsKey.recordCursor) private var cursor = true
    @AppStorage(SettingsKey.recordAudio) private var audio = false
    @AppStorage(SettingsKey.gifFPS) private var gifFPS = 15
    @AppStorage(SettingsKey.gifMaxWidth) private var gifWidth = 960

    var body: some View {
        Form {
            Section("Video") {
                Picker("Frame rate", selection: $fps) {
                    Text("24 fps").tag(24)
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }
                Toggle("Show mouse cursor", isOn: $cursor)
                Toggle("Record system audio", isOn: $audio)
            }
            Section("GIF") {
                Picker("Frame rate", selection: $gifFPS) {
                    Text("10 fps").tag(10)
                    Text("15 fps").tag(15)
                    Text("20 fps").tag(20)
                    Text("25 fps").tag(25)
                }
                Picker("Maximum width", selection: $gifWidth) {
                    Text("480 px").tag(480)
                    Text("640 px").tag(640)
                    Text("960 px").tag(960)
                    Text("1280 px").tag(1280)
                    Text("1920 px").tag(1920)
                }
            }
            Section {
                Text("Click the menu bar icon or press the recording shortcut again to stop.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct ShortcutSettings: View {
    var body: some View {
        Form {
            Section("Global shortcuts") {
                ForEach(HotKeyAction.allCases) { action in
                    LabeledContent(action.title) {
                        ShortcutRecorder(action: action)
                    }
                }
            }
            Section {
                Text("Click a shortcut and press a new key combination. It must include ⌘, ⌥ or ⌃. Press Esc to cancel.")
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
                Text(recording ? "Press keys…" : (shortcut?.displayString ?? "None"))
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
            .help(shortcut == nil ? "Restore default" : "Remove shortcut")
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
