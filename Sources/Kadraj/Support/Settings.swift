import AppKit

enum ImageFormat: String, CaseIterable, Identifiable {
    case png, jpg
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}

enum QuickAccessPosition: String, CaseIterable, Identifiable {
    case bottomLeft, bottomRight, topLeft, topRight
    var id: String { rawValue }
    var isLeft: Bool { self == .bottomLeft || self == .topLeft }
    var isBottom: Bool { self == .bottomLeft || self == .bottomRight }

    var title: String {
        switch self {
        case .bottomLeft: return L("Bottom left")
        case .bottomRight: return L("Bottom right")
        case .topLeft: return L("Top left")
        case .topRight: return L("Top right")
        }
    }
}

enum QuickAccessSize: String, CaseIterable, Identifiable {
    case small, medium, large
    var id: String { rawValue }

    var width: CGFloat {
        switch self {
        case .small: return 180
        case .medium: return 232
        case .large: return 300
        }
    }

    var title: String {
        switch self {
        case .small: return L("Small")
        case .medium: return L("Medium")
        case .large: return L("Large")
        }
    }
}

enum WindowAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L("System")
        case .light: return L("Light")
        case .dark: return L("Dark")
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

enum MenuBarIcon {
    static let all = ["viewfinder", "camera.viewfinder", "camera.aperture", "camera.fill", "crop", "rectangle.dashed", "scissors", "sparkles.rectangle.stack"]
}

enum SettingsKey {
    static let language = "language"
    static let menuBarIcon = "menuBarIcon"
    static let showMenuBarIcon = "showMenuBarIcon"
    static let saveDirectory = "saveDirectory"
    static let imageFormat = "imageFormat"
    static let jpegQuality = "jpegQuality"
    static let fileNamePrefix = "fileNamePrefix"
    static let autoCopy = "autoCopy"
    static let autoSave = "autoSave"
    static let showQuickAccess = "showQuickAccess"
    static let openEditorAfterCapture = "openEditorAfterCapture"
    static let quickAccessTimeout = "quickAccessTimeout"
    static let quickAccessPosition = "quickAccessPosition"
    static let quickAccessSize = "quickAccessSize"
    static let playSound = "playSound"
    static let freezeScreen = "freezeScreen"
    static let showMagnifier = "showMagnifier"
    static let showCrosshair = "showCrosshair"
    static let showSelectionHints = "showSelectionHints"
    static let overlayDim = "overlayDim"
    static let windowShadow = "windowShadow"
    static let hideIconsWhileCapturing = "hideIconsWhileCapturing"
    static let selfTimerSeconds = "selfTimerSeconds"
    static let editorColor = "editorColor"
    static let editorLineWidth = "editorLineWidth"
    static let editorFontSize = "editorFontSize"
    static let editorBackground = "editorBackground"
    static let editorBackgroundPreset = "editorBackgroundPreset"
    static let editorAppearance = "editorAppearance"
    static let recordFPS = "recordFPS"
    static let recordCursor = "recordCursor"
    static let recordAudio = "recordAudio"
    static let recordCountdown = "recordCountdown"
    static let gifFPS = "gifFPS"
    static let gifMaxWidth = "gifMaxWidth"
    static let askedScreenPermission = "askedScreenPermission"
}

enum Settings {
    private static var d: UserDefaults { .standard }

    static var defaultSaveDirectory: String {
        FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first?.path
            ?? (NSHomeDirectory() + "/Desktop")
    }

    static let defaultEditorColor = 0xFF2D55

    static func registerDefaults() {
        d.register(defaults: [
            SettingsKey.language: AppLanguage.system.rawValue,
            SettingsKey.menuBarIcon: MenuBarIcon.all[0],
            SettingsKey.showMenuBarIcon: true,
            SettingsKey.saveDirectory: defaultSaveDirectory,
            SettingsKey.imageFormat: ImageFormat.png.rawValue,
            SettingsKey.jpegQuality: 0.9,
            SettingsKey.fileNamePrefix: "Kadraj",
            SettingsKey.autoCopy: true,
            SettingsKey.autoSave: false,
            SettingsKey.showQuickAccess: true,
            SettingsKey.openEditorAfterCapture: false,
            SettingsKey.quickAccessTimeout: 0.0,
            SettingsKey.quickAccessPosition: QuickAccessPosition.bottomLeft.rawValue,
            SettingsKey.quickAccessSize: QuickAccessSize.medium.rawValue,
            SettingsKey.playSound: true,
            SettingsKey.freezeScreen: true,
            SettingsKey.showMagnifier: true,
            SettingsKey.showCrosshair: true,
            SettingsKey.showSelectionHints: true,
            SettingsKey.overlayDim: 0.38,
            SettingsKey.windowShadow: true,
            SettingsKey.hideIconsWhileCapturing: false,
            SettingsKey.selfTimerSeconds: 5,
            SettingsKey.editorColor: defaultEditorColor,
            SettingsKey.editorLineWidth: 4.0,
            SettingsKey.editorFontSize: 24.0,
            SettingsKey.editorBackground: false,
            SettingsKey.editorBackgroundPreset: 0,
            SettingsKey.editorAppearance: WindowAppearance.system.rawValue,
            SettingsKey.recordFPS: 30,
            SettingsKey.recordCursor: true,
            SettingsKey.recordAudio: false,
            SettingsKey.recordCountdown: 0,
            SettingsKey.gifFPS: 15,
            SettingsKey.gifMaxWidth: 960,
        ])
    }

    /// Removes every stored preference and custom shortcut.
    static func resetAll() {
        guard let domain = Bundle.main.bundleIdentifier else { return }
        let asked = askedScreenPermission
        d.removePersistentDomain(forName: domain)
        askedScreenPermission = asked
    }

    // MARK: Saving

    static var saveDirectory: URL {
        let path = d.string(forKey: SettingsKey.saveDirectory) ?? defaultSaveDirectory
        return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
    }

    static var imageFormat: ImageFormat {
        ImageFormat(rawValue: d.string(forKey: SettingsKey.imageFormat) ?? "") ?? .png
    }

    static var jpegQuality: Double { min(1, max(0.1, d.double(forKey: SettingsKey.jpegQuality))) }

    static var fileNamePrefix: String {
        let raw = (d.string(forKey: SettingsKey.fileNamePrefix) ?? "Kadraj")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespaces)
        return raw.isEmpty ? "Kadraj" : raw
    }

    // MARK: After capture

    static var autoCopy: Bool { d.bool(forKey: SettingsKey.autoCopy) }
    static var autoSave: Bool { d.bool(forKey: SettingsKey.autoSave) }
    static var showQuickAccess: Bool { d.bool(forKey: SettingsKey.showQuickAccess) }
    static var openEditorAfterCapture: Bool { d.bool(forKey: SettingsKey.openEditorAfterCapture) }
    static var quickAccessTimeout: Double { d.double(forKey: SettingsKey.quickAccessTimeout) }
    static var quickAccessPosition: QuickAccessPosition {
        QuickAccessPosition(rawValue: d.string(forKey: SettingsKey.quickAccessPosition) ?? "") ?? .bottomLeft
    }
    static var quickAccessSize: QuickAccessSize {
        QuickAccessSize(rawValue: d.string(forKey: SettingsKey.quickAccessSize) ?? "") ?? .medium
    }
    static var playSound: Bool { d.bool(forKey: SettingsKey.playSound) }
    static var showMenuBarIcon: Bool {
        get { d.bool(forKey: SettingsKey.showMenuBarIcon) }
        set { d.set(newValue, forKey: SettingsKey.showMenuBarIcon) }
    }

    static var menuBarIcon: String {
        let name = d.string(forKey: SettingsKey.menuBarIcon) ?? MenuBarIcon.all[0]
        return MenuBarIcon.all.contains(name) ? name : MenuBarIcon.all[0]
    }

    // MARK: Capture

    static var freezeScreen: Bool { d.bool(forKey: SettingsKey.freezeScreen) }
    static var showMagnifier: Bool { d.bool(forKey: SettingsKey.showMagnifier) }
    static var showCrosshair: Bool { d.bool(forKey: SettingsKey.showCrosshair) }
    static var showSelectionHints: Bool { d.bool(forKey: SettingsKey.showSelectionHints) }
    static var overlayDim: CGFloat { CGFloat(min(0.8, max(0, d.double(forKey: SettingsKey.overlayDim)))) }
    static var windowShadow: Bool { d.bool(forKey: SettingsKey.windowShadow) }
    static var hideIconsWhileCapturing: Bool { d.bool(forKey: SettingsKey.hideIconsWhileCapturing) }
    static var selfTimerSeconds: Int { max(1, d.integer(forKey: SettingsKey.selfTimerSeconds)) }

    // MARK: Editor

    static var editorColor: NSColor { NSColor(hex: UInt32(truncatingIfNeeded: d.integer(forKey: SettingsKey.editorColor))) }
    static var editorLineWidth: CGFloat { CGFloat(min(20, max(1, d.double(forKey: SettingsKey.editorLineWidth)))) }
    static var editorFontSize: CGFloat { CGFloat(min(96, max(10, d.double(forKey: SettingsKey.editorFontSize)))) }
    static var editorBackground: Bool { d.bool(forKey: SettingsKey.editorBackground) }
    static var editorBackgroundPreset: Int { max(0, d.integer(forKey: SettingsKey.editorBackgroundPreset)) }
    static var editorAppearance: WindowAppearance {
        WindowAppearance(rawValue: d.string(forKey: SettingsKey.editorAppearance) ?? "") ?? .system
    }

    // MARK: Recording

    static var recordFPS: Int { max(1, d.integer(forKey: SettingsKey.recordFPS)) }
    static var recordCursor: Bool { d.bool(forKey: SettingsKey.recordCursor) }
    static var recordAudio: Bool { d.bool(forKey: SettingsKey.recordAudio) }
    static var recordCountdown: Int { max(0, d.integer(forKey: SettingsKey.recordCountdown)) }
    static var gifFPS: Int { max(1, d.integer(forKey: SettingsKey.gifFPS)) }
    static var gifMaxWidth: Int { max(120, d.integer(forKey: SettingsKey.gifMaxWidth)) }

    static var askedScreenPermission: Bool {
        get { d.bool(forKey: SettingsKey.askedScreenPermission) }
        set { d.set(newValue, forKey: SettingsKey.askedScreenPermission) }
    }
}

extension NSColor {
    /// 0xRRGGBB value of the color in sRGB.
    var hexValue: Int {
        guard let c = usingColorSpace(.sRGB) else { return Settings.defaultEditorColor }
        let r = Int((c.redComponent * 255).rounded()), g = Int((c.greenComponent * 255).rounded()), b = Int((c.blueComponent * 255).rounded())
        return (r << 16) | (g << 8) | b
    }
}

extension UserDefaults {
    /// Observable (KVO) views of preferences that change always-visible UI.
    @objc dynamic var language: String? { string(forKey: SettingsKey.language) }
    @objc dynamic var menuBarIcon: String? { string(forKey: SettingsKey.menuBarIcon) }
    @objc dynamic var showMenuBarIcon: Bool { bool(forKey: SettingsKey.showMenuBarIcon) }
}
