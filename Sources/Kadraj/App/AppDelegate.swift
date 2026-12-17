import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private var recordingTimer: Timer?
    private var observations: [NSKeyValueObservation] = []
    private var appliedLanguage = L10n.language
    private var appliedIcon = ""
    private var visibilityObservation: NSKeyValueObservation?

    func applicationWillFinishLaunching(_ notification: Notification) {
        Settings.registerDefaults()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        FileSaver.clearTemporaryFiles()
        installMainMenu()
        setupStatusItem()

        HotKeyManager.shared.onAction = { [weak self] action in self?.run(action) }
        HotKeyManager.shared.reload()

        RecordingController.shared.onStateChange = { [weak self] in
            self?.updateStatusItem()
            self?.applyStatusItemVisibility()
        }
        let onChange: () -> Void = { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.settingsChanged() } }
        }
        observations = [
            UserDefaults.standard.observe(\.language) { _, _ in onChange() },
            UserDefaults.standard.observe(\.menuBarIcon) { _, _ in onChange() },
            UserDefaults.standard.observe(\.showMenuBarIcon) { _, _ in onChange() },
        ]
        Permissions.requestOnLaunchIfNeeded()
    }

    /// Images opened from Finder ("Open With") or dropped on the Dock icon go to the editor.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { EditorWindowController.open(fileURL: url) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { SettingsWindowController.show() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if RecordingController.shared.isRecording { RecordingController.shared.stop() }
        DesktopIconHider.shared.setHidden(false)
    }

    /// Re-applies preferences that affect always-visible UI (language, menu bar icon).
    private func settingsChanged() {
        if L10n.language != appliedLanguage {
            appliedLanguage = L10n.language
            installMainMenu()
        }
        if Settings.menuBarIcon != appliedIcon, !RecordingController.shared.isRecording {
            updateStatusItem()
        }
        applyStatusItemVisibility()
    }

    // MARK: Actions

    func run(_ action: HotKeyAction) {
        let recorder = RecordingController.shared
        if recorder.isRecording, action == .recordVideo || action == .recordGIF {
            recorder.stop()
            return
        }
        switch action {
        case .captureArea: CaptureController.shared.captureArea()
        case .capturePreviousArea: CaptureController.shared.capturePreviousArea()
        case .captureWindow: CaptureController.shared.captureWindow()
        case .captureFullscreen: CaptureController.shared.captureFullscreen()
        case .captureText: CaptureController.shared.captureText()
        case .recordVideo: recorder.start(gif: false)
        case .recordGIF: recorder.start(gif: true)
        }
    }

    /// Lets the status menu close before an overlay appears.
    private func runAfterMenu(_ action: HotKeyAction) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.run(action)
        }
    }

    // MARK: Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "KadrajStatusItem"
        // Lets the user Command-drag the icon out of the menu bar.
        statusItem.behavior = .removalAllowed
        menu.delegate = self
        updateStatusItem()
        applyStatusItemVisibility()
        visibilityObservation = statusItem.observe(\.isVisible) { item, _ in
            let visible = item.isVisible
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    // Removed by Command-dragging: remember it, so it stays hidden.
                    if !visible, Settings.showMenuBarIcon, !RecordingController.shared.isRecording {
                        Settings.showMenuBarIcon = false
                        Toast.show(L("Menu bar icon hidden. Open Kadraj again to show settings."), symbol: "menubar.rectangle", duration: 3)
                    }
                }
            }
        }
    }

    /// The icon is always shown while recording, so the recording can be stopped.
    private func applyStatusItemVisibility() {
        guard let statusItem else { return }
        let visible = Settings.showMenuBarIcon || RecordingController.shared.isRecording
        if statusItem.isVisible != visible { statusItem.isVisible = visible }
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        recordingTimer?.invalidate()
        recordingTimer = nil

        if RecordingController.shared.isRecording {
            statusItem.menu = nil
            let image = NSImage(systemSymbolName: "stop.circle.fill", accessibilityDescription: L("Stop recording"))
            let config = NSImage.SymbolConfiguration(paletteColors: [.white, .systemRed])
            button.image = image?.withSymbolConfiguration(config)
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(stopRecording)
            updateRecordingTitle()
            recordingTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateRecordingTitle() }
            }
        } else {
            appliedIcon = Settings.menuBarIcon
            let image = NSImage(systemSymbolName: appliedIcon, accessibilityDescription: "Kadraj")
            image?.isTemplate = true
            button.image = image
            button.title = ""
            button.action = nil
            button.target = nil
            statusItem.menu = menu
        }
    }

    private func updateRecordingTitle() {
        guard let start = RecordingController.shared.startDate else { return }
        let s = Int(Date().timeIntervalSince(start))
        statusItem.button?.title = " \(s / 60):\(String(format: "%02d", s % 60))"
    }

    @objc private func stopRecording() {
        RecordingController.shared.stop()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        func item(_ action: HotKeyAction, symbol: String) -> NSMenuItem {
            let i = ClosureMenuItem(action.title, symbol: symbol) { [weak self] in self?.runAfterMenu(action) }
            if let s = action.shortcut, let key = s.menuKeyEquivalent {
                i.keyEquivalent = key
                i.keyEquivalentModifierMask = s.modifierFlags
            } else {
                i.keyEquivalent = ""
            }
            return i
        }

        menu.addItem(item(.captureArea, symbol: "rectangle.dashed"))
        let previous = item(.capturePreviousArea, symbol: "arrow.counterclockwise.square")
        previous.isEnabled = CaptureController.shared.hasPreviousArea
        menu.addItem(previous)
        menu.addItem(item(.captureWindow, symbol: "macwindow"))
        menu.addItem(item(.captureFullscreen, symbol: "display"))
        menu.addItem(ClosureMenuItem(L("Self-Timer (%d s)", Settings.selfTimerSeconds), symbol: "timer", modifiers: []) {
            CaptureController.shared.captureFullscreen(delay: Settings.selfTimerSeconds)
        })
        menu.addItem(.separator())
        menu.addItem(item(.recordVideo, symbol: "record.circle"))
        menu.addItem(item(.recordGIF, symbol: "photo.stack"))
        menu.addItem(.separator())
        menu.addItem(item(.captureText, symbol: "text.viewfinder"))
        menu.addItem(.separator())

        menu.addItem(ClosureMenuItem(L("Open Image to Annotate…"), symbol: "pencil.tip.crop.circle", modifiers: []) {
            EditorWindowController.openFilePanel()
        })
        let restore = ClosureMenuItem(L("Restore Last Closed"), symbol: "arrow.uturn.backward.circle", modifiers: []) {
            QuickAccessManager.shared.restoreLastClosed()
        }
        restore.isEnabled = QuickAccessManager.shared.lastClosed != nil
        menu.addItem(restore)
        let hide = ClosureMenuItem(L("Hide Desktop Icons"), symbol: "eye.slash", modifiers: []) {
            DesktopIconHider.shared.toggle()
        }
        hide.state = DesktopIconHider.shared.isHidden ? .on : .off
        menu.addItem(hide)
        menu.addItem(ClosureMenuItem(L("Close All Pinned"), symbol: "pin.slash", modifiers: []) {
            PinWindowController.closeAll()
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(L("Settings…"), symbol: "gearshape", key: ",") {
            SettingsWindowController.show()
        })
        menu.addItem(ClosureMenuItem(L("About Kadraj"), symbol: "info.circle", modifiers: []) {
            NSApp.activate()
            NSApp.orderFrontStandardAboutPanel(nil)
        })
        menu.addItem(ClosureMenuItem(L("Quit Kadraj"), symbol: "power", key: "q") {
            NSApp.terminate(nil)
        })
    }

    // MARK: Main menu (visible while editor or settings windows are open)

    private func installMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("About Kadraj"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(ClosureMenuItem(L("Settings…"), key: ",") { SettingsWindowController.show() })
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("Hide Kadraj"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: L("Quit Kadraj"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: L("Edit"))
        editMenu.addItem(withTitle: L("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: L("Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: L("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: L("Window"))
        windowMenu.addItem(withTitle: L("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: L("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = main
    }
}
