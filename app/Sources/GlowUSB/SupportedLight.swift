// SPDX-License-Identifier: GPL-2.0-only
import GlowCore

/// A light this app can drive. The mic's light is a USB device of its own, next to the audio one.
struct SupportedLight: Hashable, Sendable {
    var model: MicModel
    /// Checked on a real mic by us. The others are known from the quadcastrgb project to speak the same protocol.
    var isTested: Bool

    /// The interface of the USB device that takes the light packets. No system driver claims it,
    /// so opening it needs neither an entitlement nor admin rights.
    static let interfaceNumber = 0
    static let configurationValue = 1

    /// QuadCast 2 and 2 S are left out on purpose: they use another protocol.
    static let all: [SupportedLight] = [
        SupportedLight("HyperX QuadCast S", 0x03F0, 0x048C, isTested: true),
        SupportedLight("HyperX QuadCast S", 0x0951, 0x171F),
        SupportedLight("HyperX QuadCast S", 0x03F0, 0x0F8B),
        SupportedLight("HyperX QuadCast S", 0x03F0, 0x028C),
        SupportedLight("HyperX QuadCast S", 0x03F0, 0x068C),
        SupportedLight("HyperX DuoCast", 0x03F0, 0x098C),
    ]

    private init(_ name: String, _ vendorID: Int, _ productID: Int, isTested: Bool = false) {
        model = MicModel(name: name, vendorID: vendorID, productID: productID)
        self.isTested = isTested
    }
}
