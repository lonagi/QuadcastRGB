// SPDX-License-Identifier: GPL-2.0-only
import AppKit
@testable import GlowUI
import Testing

@MainActor
struct WindowReaderTests {
    /// Without this the Dock icon would stay after the red button.
    @Test func closingTheWindowIsReported() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 80, height: 80), styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let reader = WindowReader.ReaderView()
        var reports: [Bool] = []
        reader.onChange = { isOpen, _ in reports.append(isOpen) }
        window.contentView?.addSubview(reader)
        NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: window)
        for _ in 0 ..< 50 where reports.count < 2 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(reports.last == false)
        #expect(reports.count == 2, "one for the start, one for the close")
    }
}
