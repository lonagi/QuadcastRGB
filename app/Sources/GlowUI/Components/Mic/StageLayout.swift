// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// Where the mic stands in a view, and which part of it is under the pointer.
struct StageLayout: Equatable {
    let scale: CGFloat
    /// The view point of the mic's x = 0, y = 0.
    let origin: CGPoint
    let size: CGSize

    enum Part: Hashable, CaseIterable { case sensor, top, bottom, dial }

    init(size: CGSize, topInset: CGFloat, bottomInset: CGFloat) {
        self.size = size
        let free = max(size.height - topInset - bottomInset, 1)
        scale = max(min(free / MicShape.height, size.width / 300), 0.3)
        origin = CGPoint(x: size.width / 2, y: topInset + (free - MicShape.height * scale) * 0.62)
    }

    /// For pictures: a mic of a given size that stands on a given point.
    init(size: CGSize, scale: CGFloat, foot: CGPoint) {
        self.size = size
        self.scale = scale
        origin = CGPoint(x: foot.x, y: foot.y - MicShape.height * scale)
    }

    var transform: CGAffineTransform { CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: origin.x, ty: origin.y) }

    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y).applying(transform) }
    func rect(_ rect: CGRect) -> CGRect { rect.applying(transform) }

    func part(at location: CGPoint) -> Part? {
        let point = location.applying(transform.inverted())
        return Part.allCases.first { Self.outline(of: $0).contains(point) }
    }

    static func outline(of part: Part) -> Path {
        switch part {
        case .sensor: MicShape.sensor
        case .top: MicShape.zone(.top)
        case .bottom: MicShape.zone(.bottom)
        case .dial: dialArea
        }
    }

    /// Roomier than the drawn dial: it is a small target.
    private static let dialArea = Path(CGRect(x: -MicShape.dialRadius - 8, y: MicShape.bodyBottom - 12, width: MicShape.dialRadius * 2 + 16, height: 52))
}
