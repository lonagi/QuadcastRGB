// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Click it, press the keys. Escape gives up, Delete removes the shortcut.
struct ShortcutRecorder: View {
    var model: AppModel
    var action: ShortcutAction

    @State private var id = UUID()
    @State private var problem: KeyShortcut.Problem?

    private var isRecording: Bool { model.activeRecorder == id }

    var body: some View {
        let shortcut = model.settings.shortcuts[action]
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 4) {
                if shortcut != nil, !isRecording {
                    Button { model.setShortcut(nil, for: action) } label: {
                        Label { Text(.ui("recorder.remove")) } icon: { Image(systemName: "xmark") }
                    }
                    .buttonStyle(.glowIcon)
                    .help(Text(.ui("recorder.remove")))
                }
                Button { isRecording ? stop() : start() } label: {
                    Text(verbatim: isRecording ? .ui("recorder.recording") : shortcut?.title ?? .ui("recorder.none"))
                        .frame(minWidth: 116)
                }
                .buttonStyle(.glowQuiet)
                .background { if isRecording { KeyCatcher(onKey: catchKey, onLeave: stop) } }
                .accessibilityLabel(Text(action.title))
                .accessibilityValue(Text(verbatim: isRecording ? .ui("recorder.recording") : shortcut?.title ?? .ui("recorder.none")))
            }
            if let message {
                Text(message).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        problem = nil
        model.activeRecorder = id
    }

    private func stop() {
        if isRecording { model.activeRecorder = nil }
    }

    private func catchKey(_ event: NSEvent) {
        let shortcut = KeyShortcut(event: event)
        if shortcut.modifiers.isEmpty {
            switch Int(shortcut.keyCode) {
            case kVK_Escape:
                stop()
                return
            case kVK_Delete, kVK_ForwardDelete:
                model.setShortcut(nil, for: action)
                stop()
                return
            default: break
            }
        }
        problem = model.problem(with: shortcut, for: action)
        guard problem == nil else { return NSSound.beep() }
        stop()
        model.setShortcut(shortcut, for: action)
    }

    private var message: LocalizedStringResource? {
        switch problem {
        case .needsModifier: .ui("recorder.needsModifier")
        case .usedByEveryApp: .ui("recorder.usedByEveryApp")
        case .usedBySystem: .ui("recorder.usedBySystem")
        case .usedBy(let other): .ui("recorder.usedBy \(String(localized: other.title))")
        case nil: model.refusedShortcuts.contains(action) ? .ui("recorder.refused") : nil
        }
    }
}

/// Takes every key press of the app while it is on screen. Clicking anywhere else or leaving the window ends it.
private struct KeyCatcher: NSViewRepresentable {
    var onKey: (NSEvent) -> Void
    var onLeave: () -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.onKey = onKey
        view.onLeave = onLeave
    }

    static func dismantleNSView(_ view: CatcherView, coordinator: ()) { view.stop() }

    final class CatcherView: NSView {
        var onKey: ((NSEvent) -> Void)?
        var onLeave: (() -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard let window else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let self else { return event }
                if event.type != .keyDown {
                    // A click on the button itself is the button's business.
                    let isInside = event.window == self.window && bounds.contains(convert(event.locationInWindow, from: nil))
                    if !isInside { onLeave?() }
                    return event
                }
                if !event.isARepeat { onKey?(event) }
                return nil
            }
            NotificationCenter.default.addObserver(self, selector: #selector(windowLeft), name: NSWindow.didResignKeyNotification, object: window)
        }

        @objc private func windowLeft() { onLeave?() }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            NotificationCenter.default.removeObserver(self)
        }
    }
}
