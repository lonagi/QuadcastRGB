// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import SwiftUI

/// Draws a view the way it looks in a window, without showing one. For screenshots and visual tests.
///
/// `settle` is how long the view may run first, so `onAppear`, tasks and cached drawings are done.
@MainActor
public func renderPNG(of view: some View, size: CGSize, scale: CGFloat = 2, settle: TimeInterval = 0.12) -> Data? {
    _ = NSApplication.shared
    let bounds = CGRect(origin: .zero, size: size)
    let window = SnapshotWindow(scale: scale, contentRect: bounds)
    let host = NSHostingView(
        rootView: view
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .dark)
            .environment(\.displayScale, scale)
    )
    host.frame = bounds
    window.contentView = host
    defer { window.contentView = nil }

    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: settle))
    host.layoutSubtreeIfNeeded()

    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )?.retagging(with: .sRGB) else { return nil }
    bitmap.size = size
    host.cacheDisplay(in: bounds, to: bitmap)
    return bitmap.representation(using: .png, properties: [:])
}

/// Never on screen, but tells its views that it is a key window on a display with the wanted scale.
private final class SnapshotWindow: NSWindow {
    private let scale: CGFloat

    init(scale: CGFloat, contentRect: CGRect) {
        self.scale = scale
        super.init(contentRect: contentRect, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        appearance = NSAppearance(named: .darkAqua)
        colorSpace = .sRGB
    }

    override var backingScaleFactor: CGFloat { scale }
    override var isKeyWindow: Bool { true }
    override var canBecomeKey: Bool { true }
}
