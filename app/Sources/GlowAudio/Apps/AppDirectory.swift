// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore

/// Turns a process into the app a person knows.
@MainActor
protocol AppDirectory: AnyObject {
    func app(pid: pid_t, bundleID: String?) -> ListeningApp
}

@MainActor
final class SystemAppDirectory: AppDirectory {
    func app(pid: pid_t, bundleID: String?) -> ListeningApp {
        if let bundleID, let known = AppNames.systemServices[bundleID] { return known }

        let path = Self.path(of: pid)
        if let appPath = path.flatMap(AppNames.outermostApp) {
            let bundle = Bundle(path: appPath)
            let id = bundle?.bundleIdentifier ?? bundleID
            if let parent = id.flatMap(AppNames.parentOfHelper).flatMap(Self.running) { return parent }
            let name = id.flatMap(Self.running)?.name ?? bundle?.displayName ?? AppNames.fileName(appPath)
            return ListeningApp(name: name, bundleID: id)
        }

        if let parent = bundleID.flatMap(AppNames.parentOfHelper).flatMap(Self.running) { return parent }
        let ownName = NSRunningApplication(processIdentifier: pid)?.localizedName
        if let owner = ownName.flatMap(AppNames.webViewOwner) {
            let app = NSWorkspace.shared.runningApplications.first { $0.localizedName == owner && $0.bundleURL != nil }
            return ListeningApp(name: owner, bundleID: app?.bundleIdentifier)
        }
        return ListeningApp(name: ownName ?? path.map(AppNames.fileName) ?? bundleID ?? "\(pid)", bundleID: bundleID)
    }

    private static func running(_ bundleID: String) -> ListeningApp? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.localizedName
            .map { ListeningApp(name: $0, bundleID: bundleID) }
    }

    private static func path(of pid: pid_t) -> String? {
        // PROC_PIDPATHINFO_MAXSIZE, a macro Swift does not import.
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }
}

private extension Bundle {
    var displayName: String? {
        for key in ["CFBundleDisplayName", "CFBundleName"] {
            if let name = object(forInfoDictionaryKey: key) as? String, !name.isEmpty { return name }
        }
        return nil
    }
}

/// The naming rules, without asking the system anything.
enum AppNames {
    /// Background services that record on behalf of an app with another name.
    static let systemServices: [String: ListeningApp] = [
        "com.apple.avconferenced": ListeningApp(name: "FaceTime", bundleID: "com.apple.FaceTime"),
        "com.apple.CoreSpeech": ListeningApp(name: "Siri", bundleID: "com.apple.Siri"),
        "com.apple.assistantd": ListeningApp(name: "Siri", bundleID: "com.apple.Siri"),
    ]

    /// "/Applications/Google Chrome.app" for a helper app buried anywhere inside of it.
    static func outermostApp(inPath path: String) -> String? {
        let parts = path.split(separator: "/")
        guard let index = parts.firstIndex(where: { $0.hasSuffix(".app") }) else { return nil }
        return "/" + parts[...index].joined(separator: "/")
    }

    /// "com.hnc.Discord" for "com.hnc.Discord.helper.Renderer". Some apps keep their helpers outside of the bundle.
    static func parentOfHelper(bundleID: String) -> String? {
        guard let range = bundleID.range(of: ".helper", options: .caseInsensitive), range.lowerBound > bundleID.startIndex
        else { return nil }
        return String(bundleID[..<range.lowerBound])
    }

    /// Web pages in Safari and in apps with a web view record through a shared WebKit process,
    /// which macOS calls "Safari Graphics and Media".
    static func webViewOwner(processName: String) -> String? {
        let suffix = " Graphics and Media"
        guard processName.hasSuffix(suffix), processName.count > suffix.count else { return nil }
        return String(processName.dropLast(suffix.count))
    }

    static func fileName(_ path: String) -> String {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}
