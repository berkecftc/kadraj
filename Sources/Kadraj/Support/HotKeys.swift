import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32

    init(keyCode: Int, carbonModifiers: Int) {
        self.keyCode = UInt32(keyCode)
        self.carbonModifiers = UInt32(carbonModifiers)
    }

    /// Builds a shortcut from a key event. Requires ⌘, ⌥ or ⌃.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var m = 0
        if flags.contains(.command) { m |= cmdKey }
        if flags.contains(.option) { m |= optionKey }
        if flags.contains(.control) { m |= controlKey }
        if flags.contains(.shift) { m |= shiftKey }
        guard m & (cmdKey | optionKey | controlKey) != 0 else { return nil }
        self.init(keyCode: Int(event.keyCode), carbonModifiers: m)
    }

    var modifierFlags: NSEvent.ModifierFlags {
        var f: NSEvent.ModifierFlags = []
        let m = Int(carbonModifiers)
        if m & controlKey != 0 { f.insert(.control) }
        if m & optionKey != 0 { f.insert(.option) }
        if m & shiftKey != 0 { f.insert(.shift) }
        if m & cmdKey != 0 { f.insert(.command) }
        return f
    }

    var displayString: String {
        let m = Int(carbonModifiers)
        var s = ""
        if m & controlKey != 0 { s += "⌃" }
        if m & optionKey != 0 { s += "⌥" }
        if m & shiftKey != 0 { s += "⇧" }
        if m & cmdKey != 0 { s += "⌘" }
        return s + KeyNames.name(for: Int(keyCode))
    }

    /// Key equivalent for menu items (only for simple printable keys).
    var menuKeyEquivalent: String? {
        let name = KeyNames.name(for: Int(keyCode))
        guard name.count == 1 else { return nil }
        return name.lowercased()
    }
}

enum KeyNames {
    private static let table: [Int: String] = [
        kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E",
        kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J",
        kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O",
        kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
        kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X", kVK_ANSI_Y: "Y",
        kVK_ANSI_Z: "Z",
        kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4",
        kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
        kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]",
        kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".",
        kVK_ANSI_Slash: "/", kVK_ANSI_Backslash: "\\", kVK_ANSI_Grave: "`",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
    ]

    static func name(for keyCode: Int) -> String {
        table[keyCode] ?? "Key \(keyCode)"
    }
}

enum HotKeyAction: String, CaseIterable, Identifiable {
    case captureArea
    case capturePreviousArea
    case captureWindow
    case captureFullscreen
    case captureText
    case recordVideo
    case recordGIF

    var id: String { rawValue }

    var title: String {
        switch self {
        case .captureArea: return L("Capture Area")
        case .capturePreviousArea: return L("Capture Previous Area")
        case .captureWindow: return L("Capture Window")
        case .captureFullscreen: return L("Capture Fullscreen")
        case .captureText: return L("Capture Text (OCR)")
        case .recordVideo: return L("Record Screen")
        case .recordGIF: return L("Record GIF")
        }
    }

    var defaultShortcut: Shortcut? {
        let m = optionKey | shiftKey
        switch self {
        case .captureText: return Shortcut(keyCode: kVK_ANSI_2, carbonModifiers: m)
        case .captureFullscreen: return Shortcut(keyCode: kVK_ANSI_3, carbonModifiers: m)
        case .captureArea: return Shortcut(keyCode: kVK_ANSI_S, carbonModifiers: cmdKey | shiftKey)
        case .captureWindow: return Shortcut(keyCode: kVK_ANSI_5, carbonModifiers: m)
        case .recordVideo: return Shortcut(keyCode: kVK_ANSI_6, carbonModifiers: m)
        case .recordGIF: return Shortcut(keyCode: kVK_ANSI_7, carbonModifiers: m)
        case .capturePreviousArea: return Shortcut(keyCode: kVK_ANSI_8, carbonModifiers: m)
        }
    }

    private var storageKey: String { "hotkey.\(rawValue)" }
    private var disabledKey: String { "hotkey.\(rawValue).disabled" }

    var shortcut: Shortcut? {
        get {
            let d = UserDefaults.standard
            if d.bool(forKey: disabledKey) { return nil }
            if let data = d.data(forKey: storageKey), let s = try? JSONDecoder().decode(Shortcut.self, from: data) {
                return s
            }
            return defaultShortcut
        }
        nonmutating set {
            let d = UserDefaults.standard
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                d.set(data, forKey: storageKey)
                d.set(false, forKey: disabledKey)
            } else {
                d.removeObject(forKey: storageKey)
                d.set(true, forKey: disabledKey)
            }
        }
    }
}

/// Registers system-wide hotkeys through the Carbon event API.
@MainActor
final class HotKeyManager {
    static let shared = HotKeyManager()

    var onAction: ((HotKeyAction) -> Void)?
    private var refs: [EventHotKeyRef] = []
    private var actionsByID: [UInt32: HotKeyAction] = [:]
    private var handlerRef: EventHandlerRef?
    private(set) var failed: Set<HotKeyAction> = []

    func reload() {
        unregisterAll()
        installHandlerIfNeeded()
        for (index, action) in HotKeyAction.allCases.enumerated() {
            guard let s = action.shortcut else { continue }
            let id = UInt32(index + 1)
            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: OSType(0x4B44_524A), id: id) // "KDRJ"
            let status = RegisterEventHotKey(s.keyCode, s.carbonModifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                actionsByID[id] = action
            } else {
                failed.insert(action)
            }
        }
    }

    func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        actionsByID.removeAll()
        failed.removeAll()
    }

    fileprivate func fire(_ id: UInt32) {
        if let action = actionsByID[id] { onAction?(action) }
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            let id = hotKeyID.id
            DispatchQueue.main.async {
                MainActor.assumeIsolated { HotKeyManager.shared.fire(id) }
            }
            return noErr
        }, 1, &spec, nil, &handlerRef)
    }
}
