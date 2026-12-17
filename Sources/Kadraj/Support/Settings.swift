import AppKit

enum ImageFormat: String, CaseIterable, Identifiable {
    case png, jpg
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}

enum SettingsKey {
    static let saveDirectory = "saveDirectory"
    static let imageFormat = "imageFormat"
    static let autoCopy = "autoCopy"
    static let autoSave = "autoSave"
    static let showQuickAccess = "showQuickAccess"
    static let quickAccessTimeout = "quickAccessTimeout"
    static let playSound = "playSound"
    static let freezeScreen = "freezeScreen"
    static let showMagnifier = "showMagnifier"
    static let windowShadow = "windowShadow"
    static let hideIconsWhileCapturing = "hideIconsWhileCapturing"
    static let recordFPS = "recordFPS"
    static let recordCursor = "recordCursor"
    static let recordAudio = "recordAudio"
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

    static func registerDefaults() {
        d.register(defaults: [
            SettingsKey.saveDirectory: defaultSaveDirectory,
            SettingsKey.imageFormat: ImageFormat.png.rawValue,
            SettingsKey.autoCopy: true,
            SettingsKey.autoSave: false,
            SettingsKey.showQuickAccess: true,
            SettingsKey.quickAccessTimeout: 0.0,
            SettingsKey.playSound: true,
            SettingsKey.freezeScreen: true,
            SettingsKey.showMagnifier: true,
            SettingsKey.windowShadow: true,
            SettingsKey.hideIconsWhileCapturing: false,
            SettingsKey.recordFPS: 30,
            SettingsKey.recordCursor: true,
            SettingsKey.recordAudio: false,
            SettingsKey.gifFPS: 15,
            SettingsKey.gifMaxWidth: 960,
        ])
    }

    static var saveDirectory: URL {
        let path = d.string(forKey: SettingsKey.saveDirectory) ?? defaultSaveDirectory
        return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
    }

    static var imageFormat: ImageFormat {
        ImageFormat(rawValue: d.string(forKey: SettingsKey.imageFormat) ?? "") ?? .png
    }

    static var autoCopy: Bool { d.bool(forKey: SettingsKey.autoCopy) }
    static var autoSave: Bool { d.bool(forKey: SettingsKey.autoSave) }
    static var showQuickAccess: Bool { d.bool(forKey: SettingsKey.showQuickAccess) }
    static var quickAccessTimeout: Double { d.double(forKey: SettingsKey.quickAccessTimeout) }
    static var playSound: Bool { d.bool(forKey: SettingsKey.playSound) }
    static var freezeScreen: Bool { d.bool(forKey: SettingsKey.freezeScreen) }
    static var showMagnifier: Bool { d.bool(forKey: SettingsKey.showMagnifier) }
    static var windowShadow: Bool { d.bool(forKey: SettingsKey.windowShadow) }
    static var hideIconsWhileCapturing: Bool { d.bool(forKey: SettingsKey.hideIconsWhileCapturing) }
    static var recordFPS: Int { max(1, d.integer(forKey: SettingsKey.recordFPS)) }
    static var recordCursor: Bool { d.bool(forKey: SettingsKey.recordCursor) }
    static var recordAudio: Bool { d.bool(forKey: SettingsKey.recordAudio) }
    static var gifFPS: Int { max(1, d.integer(forKey: SettingsKey.gifFPS)) }
    static var gifMaxWidth: Int { max(120, d.integer(forKey: SettingsKey.gifMaxWidth)) }

    static var askedScreenPermission: Bool {
        get { d.bool(forKey: SettingsKey.askedScreenPermission) }
        set { d.set(newValue, forKey: SettingsKey.askedScreenPermission) }
    }
}
