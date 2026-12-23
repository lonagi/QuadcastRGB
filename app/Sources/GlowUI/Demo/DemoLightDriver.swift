// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore

/// A light that is always there, or in whatever state a screenshot needs.
final class DemoLightDriver: LightDriver {
    static let mic = MicModel(name: "QuadCast S", vendorID: 0x03F0, productID: 0x048C)

    let links: AsyncStream<LightLink>
    private let continuation: AsyncStream<LightLink>.Continuation
    private let link: LightLink

    init(link: LightLink = .live(mic)) {
        self.link = link
        (links, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    func start() { continuation.yield(link) }
    func stop() { continuation.finish() }
    func show(_ scene: LightScene?) {}
    func retry() { continuation.yield(link) }
    func setVoiceLevelSource(_ source: @escaping @Sendable () -> Double) {}
}
