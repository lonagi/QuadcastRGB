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

    /// Without this the app would leave the Dock and Command-Tab after Command-H.
    @Test func hidingTheAppKeepsTheWindowOpen() async throws {
        let window = TestWindow(contentRect: NSRect(x: 0, y: 0, width: 80, height: 80), styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.isOnScreen = true
        let reader = WindowReader.ReaderView()
        var appIsHidden = false
        reader.appIsHidden = { appIsHidden }
        var reports: [Bool] = []
        reader.onChange = { isOpen, _ in reports.append(isOpen) }
        func report(after name: Notification.Name) async throws -> Bool? {
            let count = reports.count
            NotificationCenter.default.post(name: name, object: window)
            for _ in 0 ..< 50 where reports.count == count { try await Task.sleep(for: .milliseconds(10)) }
            return reports.count == count + 1 ? reports.last : nil
        }
        window.contentView?.addSubview(reader)
        for _ in 0 ..< 50 where reports.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(try await report(after: NSWindow.didBecomeKeyNotification) == true)

        appIsHidden = true
        window.isOnScreen = false
        #expect(try await report(after: NSWindow.didChangeOcclusionStateNotification) == true, "hidden, not closed")
        #expect(try await report(after: NSWindow.willCloseNotification) == false)
        #expect(try await report(after: NSWindow.didChangeOcclusionStateNotification) == false, "closed while hidden")

        // macOS can show the window a moment before it says that the app is not hidden any more.
        window.isOnScreen = true
        #expect(try await report(after: NSWindow.didBecomeKeyNotification) == true, "open again")
        appIsHidden = false
        #expect(try await report(after: NSWindow.didChangeOcclusionStateNotification) == true)
    }
}

/// Says that it is on the screen without ever being there.
private final class TestWindow: NSWindow {
    var isOnScreen = false
    override var isVisible: Bool { isOnScreen }
}
