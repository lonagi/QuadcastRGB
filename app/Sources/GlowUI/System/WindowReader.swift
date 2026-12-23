// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import SwiftUI

/// Tells whether the window around it is open and whether any part of it can be seen.
struct WindowReader: NSViewRepresentable {
    var onChange: (_ isOpen: Bool, _ isVisible: Bool) -> Void

    func makeNSView(context: Context) -> ReaderView { ReaderView() }
    func updateNSView(_ view: ReaderView, context: Context) { view.onChange = onChange }

    final class ReaderView: NSView {
        var onChange: ((Bool, Bool) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            guard let window else { return report(isOpen: false, isVisible: false) }
            for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification, NSWindow.didMiniaturizeNotification] {
                center.addObserver(self, selector: #selector(windowChanged), name: name, object: window)
            }
            center.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: window)
            // The window may be closed already, when the app was opened at login. The occlusion notification tells when
            // it can be seen.
            report(isOpen: window.isVisible || window.isMiniaturized, isVisible: false)
        }

        @objc private func windowChanged() {
            guard let window else { return }
            report(isOpen: window.isVisible || window.isMiniaturized, isVisible: window.occlusionState.contains(.visible))
        }

        @objc private func windowWillClose() { report(isOpen: false, isVisible: false) }

        /// Later, because the model must not change while SwiftUI builds its views.
        private func report(isOpen: Bool, isVisible: Bool) {
            Task { onChange?(isOpen, isVisible) }
        }
    }
}
