// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import Carbon.HIToolbox

/// A key with its modifiers, as Carbon hot keys take it.
struct KeyShortcut: Codable, Hashable, Sendable {
    struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        let rawValue: UInt32
        static let command = Modifiers(rawValue: UInt32(cmdKey))
        static let shift = Modifiers(rawValue: UInt32(shiftKey))
        static let option = Modifiers(rawValue: UInt32(optionKey))
        static let control = Modifiers(rawValue: UInt32(controlKey))

        /// Apple's order: control, option, shift, command.
        var symbols: String {
            [(Modifiers.control, "\u{2303}"), (.option, "\u{2325}"), (.shift, "\u{21E7}"), (.command, "\u{2318}")]
                .filter { contains($0.0) }.map(\.1).joined()
        }
    }

    var keyCode: UInt32
    var modifiers: Modifiers

    enum Problem: Hashable {
        /// The key alone is needed for typing.
        case needsModifier
        /// Copy, paste, quit and the like would stop working in every app.
        case usedByEveryApp
        case usedBySystem
        case usedBy(ShortcutAction)
    }

    /// What makes the shortcut a bad global one, whatever the Mac's settings are.
    var problem: Problem? {
        let keyIsFree = Self.keysAllowedAlone.contains(Int(keyCode))
        if modifiers.isDisjoint(with: [.command, .option, .control]), !keyIsFree { return .needsModifier }
        if modifiers == .command, Self.everydayCommandKeys.contains(Int(keyCode)) { return .usedByEveryApp }
        return nil
    }

    /// F13 to F20 type nothing: extra keyboards and macro pads send them.
    private static let keysAllowedAlone: Set<Int> = [
        kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    private static let everydayCommandKeys: Set<Int> = [
        kVK_ANSI_A, kVK_ANSI_C, kVK_ANSI_V, kVK_ANSI_X, kVK_ANSI_Z, kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_H, kVK_ANSI_M,
        kVK_ANSI_S, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_T, kVK_ANSI_F, kVK_ANSI_Comma,
        kVK_Return, kVK_Delete, kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow,
    ]
}

extension KeyShortcut {
    @MainActor
    init(event: NSEvent) {
        var modifiers: Modifiers = []
        if event.modifierFlags.contains(.command) { modifiers.insert(.command) }
        if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
        if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
        self.init(keyCode: UInt32(event.keyCode), modifiers: modifiers)
    }

    /// For example "⌃⌥M".
    @MainActor var title: String { modifiers.symbols + keyName }

    @MainActor private var keyName: String {
        if Int(keyCode) == kVK_Space { return .ui("key.space") }
        return Self.namedKeys[Int(keyCode)] ?? Self.character(of: keyCode) ?? "#\(keyCode)"
    }

    private static let namedKeys: [Int: String] = [
        kVK_Return: "\u{21A9}", kVK_Tab: "\u{21E5}", kVK_Delete: "\u{232B}", kVK_ForwardDelete: "\u{2326}",
        kVK_Escape: "\u{238B}", kVK_LeftArrow: "\u{2190}", kVK_RightArrow: "\u{2192}", kVK_UpArrow: "\u{2191}", kVK_DownArrow: "\u{2193}",
        kVK_Home: "\u{2196}", kVK_End: "\u{2198}", kVK_PageUp: "\u{21DE}", kVK_PageDown: "\u{21DF}", kVK_ANSI_KeypadEnter: "\u{2305}",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    /// What the key types on the user's Latin layout, so the same key is not "Ь" today and "M" tomorrow.
    @MainActor private static func character(of keyCode: UInt32) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = layout.withUnsafeBytes { bytes in
            UCKeyTranslate(
                bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0,
                UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length, &characters
            )
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length).uppercased()
        return text.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)).isEmpty ? nil : text
    }

    /// Whether macOS itself uses the shortcut, for example for Spotlight or screenshots.
    var isUsedBySystem: Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        let relevant = Modifiers([.command, .shift, .option, .control]).rawValue
        return keys.contains { key in
            key[kHISymbolicHotKeyEnabled as String] as? Bool == true
                && key[kHISymbolicHotKeyCode as String] as? Int == Int(keyCode)
                && (key[kHISymbolicHotKeyModifiers as String] as? Int).map { UInt32(truncatingIfNeeded: $0) & relevant } == modifiers.rawValue
        }
    }
}
