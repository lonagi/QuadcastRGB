// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// What a quadcast:// link may do. Any web page can open such a link,
/// so there is deliberately none that unmutes the mic. A voice scene may start the level meter, but only if the user
/// has already allowed the microphone.
enum LinkCommand: Hashable {
    enum Switch: String { case on, off, toggle }

    case scene(name: String)
    case light(Switch)
    case mute

    /// nil for everything we do not know.
    init?(_ url: URL) {
        guard url.scheme?.lowercased() == "quadcast", let command = url.host(percentEncoded: false)?.lowercased(),
              url.query(percentEncoded: true) == nil, url.fragment(percentEncoded: true) == nil,
              url.user(percentEncoded: true) == nil, url.port == nil else { return nil }
        // Split before decoding: a scene name may contain an encoded slash.
        let parts = url.path(percentEncoded: true).split(separator: "/").map { String($0).removingPercentEncoding }
        switch (command, parts.count) {
        case ("scene", 1):
            guard let name = parts[0]?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
            self = .scene(name: name)
        case ("light", 1):
            guard let value = parts[0].flatMap({ Switch(rawValue: $0.lowercased()) }) else { return nil }
            self = .light(value)
        case ("mute", 0):
            self = .mute
        default:
            return nil
        }
    }
}
