// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import Carbon.HIToolbox

/// Shortcuts that work in every app.
@MainActor
protocol HotKeyRegistry: AnyObject {
    var onPress: ((ShortcutAction) -> Void)? { get set }
    var onRelease: ((ShortcutAction) -> Void)? { get set }
    /// Replaces all shortcuts. Returns the ones macOS refused.
    func register(_ shortcuts: [ShortcutAction: KeyShortcut]) -> Set<ShortcutAction>
}

/// Carbon hot keys: old, but the only way without the Accessibility permission, and they report the key going up.
/// One instance that lives as long as the app: Carbon keeps a plain pointer to it.
@MainActor
final class CarbonHotKeys: HotKeyRegistry {
    var onPress: ((ShortcutAction) -> Void)?
    var onRelease: ((ShortcutAction) -> Void)?

    private var registered: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x474C_4F57 // GLOW

    func register(_ shortcuts: [ShortcutAction: KeyShortcut]) -> Set<ShortcutAction> {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
        guard !shortcuts.isEmpty else { return [] }
        installHandler()

        var refused: Set<ShortcutAction> = []
        for (index, action) in ShortcutAction.allCases.enumerated() {
            guard let shortcut = shortcuts[action] else { continue }
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                shortcut.keyCode, shortcut.modifiers.rawValue, EventHotKeyID(signature: Self.signature, id: UInt32(index)),
                GetApplicationEventTarget(), 0, &reference
            )
            if status == noErr, let reference { registered.append(reference) } else { refused.insert(action) }
        }
        return refused
    }

    private func installHandler() {
        guard handler == nil else { return }
        let events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &id
            )
            guard status == noErr, id.signature == CarbonHotKeys.signature else { return OSStatus(eventNotHandledErr) }
            let isPress = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let index = Int(id.id)
            let address = Int(bitPattern: context)
            // Carbon delivers application events on the main thread.
            MainActor.assumeIsolated {
                guard let pointer = UnsafeRawPointer(bitPattern: address) else { return }
                let hotKeys = Unmanaged<CarbonHotKeys>.fromOpaque(pointer).takeUnretainedValue()
                let action = ShortcutAction.allCases[index]
                if isPress { hotKeys.onPress?(action) } else { hotKeys.onRelease?(action) }
            }
            return noErr
        }, events.count, events, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}
