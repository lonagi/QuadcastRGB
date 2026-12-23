// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// A version like 1.2.3 or 2.0.0-beta.1, ordered the way semver.org says.
struct AppVersion: Comparable, CustomStringConvertible, Sendable {
    var numbers: [Int]
    var prerelease: [String]

    init?(_ text: String) {
        var text = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if text.first == "v" || text.first == "V" { text.removeFirst() }
        text = text.prefix { $0 != "+" }
        let halves = text.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let parts = halves[0].split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { part in part.allSatisfy(\.isASCII) && part.allSatisfy(\.isNumber) ? Int(part) : nil }
        guard (1...3).contains(parts.count), numbers.count == parts.count else { return nil }
        self.numbers = numbers + Array(repeating: 0, count: 3 - numbers.count)
        prerelease = halves.count == 2 ? halves[1].split(separator: ".").map(String.init) : []
        if halves.count == 2, prerelease.isEmpty { return nil }
    }

    var description: String {
        numbers.map(String.init).joined(separator: ".") + (prerelease.isEmpty ? "" : "-" + prerelease.joined(separator: "."))
    }

    static func < (left: AppVersion, right: AppVersion) -> Bool {
        if left.numbers != right.numbers { return left.numbers.lexicographicallyPrecedes(right.numbers) }
        // 1.0.0-beta comes before 1.0.0.
        if left.prerelease.isEmpty || right.prerelease.isEmpty { return !left.prerelease.isEmpty && right.prerelease.isEmpty }
        for (a, b) in zip(left.prerelease, right.prerelease) where a != b {
            return switch (Int(a), Int(b)) {
            case let (a?, b?): a < b
            case (_?, nil): true
            case (nil, _?): false
            case (nil, nil): a < b
            }
        }
        return left.prerelease.count < right.prerelease.count
    }
}

enum UpdateStatus: Hashable, Sendable {
    case notChecked, checking, upToDate, failed
    case available(version: String, page: URL)
}

/// Asks GitHub for the newest release. The only network request of the app, made only when the user clicks.
enum UpdateCheck {
    static let releases = URL(string: "https://api.github.com/repos/lonagi/QuadcastRGB/releases/latest")!

    static func run(current: AppVersion) async -> UpdateStatus {
        var request = URLRequest(url: releases, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("QuadCast Light", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request) else { return .failed }
        return status(current: current, code: (response as? HTTPURLResponse)?.statusCode ?? 0, body: data)
    }

    static func status(current: AppVersion, code: Int, body: Data) -> UpdateStatus {
        // GitHub answers 404 while there is no release at all.
        if code == 404 { return .upToDate }
        guard code == 200, let release = try? JSONDecoder().decode(Release.self, from: body),
              let version = AppVersion(release.tag_name),
              release.html_url.scheme == "https", release.html_url.host() == "github.com" else { return .failed }
        return version > current ? .available(version: version.description, page: release.html_url) : .upToDate
    }

    private struct Release: Decodable {
        var tag_name: String
        var html_url: URL
    }
}
