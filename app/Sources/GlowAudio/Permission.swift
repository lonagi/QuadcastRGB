// SPDX-License-Identifier: GPL-2.0-only
import AVFoundation
import GlowCore

@MainActor
protocol PermissionSource: AnyObject {
    var status: MicrophonePermission { get }
    func request() async -> Bool
}

@MainActor
final class SystemPermission: PermissionSource {
    var status: MicrophonePermission {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: .granted
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    func request() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }
}
