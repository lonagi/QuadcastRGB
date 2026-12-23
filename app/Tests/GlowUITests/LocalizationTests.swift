// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
@testable import GlowUI
import Testing

struct LocalizationTests {
    private static let tables = ["Localizable", "Components"]
    private static let sources = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/GlowUI").standardized.resolvingSymlinksInPath()

    private func strings(_ language: String, _ table: String) throws -> [String: String] {
        let file = Self.sources.appending(path: "Resources/\(language).lproj/\(table).strings")
        return try #require(try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: String])
    }

    @Test(arguments: tables) func bothLanguagesHaveTheSameKeys(table: String) throws {
        let english = try strings("en", table), russian = try strings("ru", table)
        #expect(Set(english.keys).symmetricDifference(russian.keys).isEmpty)
        for (key, text) in english {
            #expect(!text.isEmpty && !(russian[key] ?? "").isEmpty, "\(key)")
            #expect(placeholders(text) == placeholders(russian[key] ?? ""), "\(key)")
        }
    }

    @Test(arguments: tables, ["en", "ru"]) func noDotsAndDashesAsPunctuation(table: String, language: String) throws {
        for (key, text) in try strings(language, table) {
            #expect(!text.contains { "\u{B7}\u{2022}\u{2014}\u{2013}".contains($0) }, "\(key)")
        }
    }

    /// A missing key shows up on screen as "sound.gain", an unused one is a leftover.
    @Test func everyKeyInTheCodeIsTranslatedAndUsed() throws {
        var used: Set<String> = []
        let files = try #require(FileManager.default.enumerator(at: Self.sources, includingPropertiesForKeys: nil))
        for case let file as URL in files where file.pathExtension == "swift" {
            let code = try String(contentsOf: file, encoding: .utf8)
            for match in code.matches(of: /\.ui\("/) { used.insert(key(in: code[match.range.upperBound...])) }
        }
        let known = Set(try strings("en", "Localizable").keys.map { $0.replacing(/%(@|lld)/, with: "%") })
        #expect(used.subtracting(known).sorted() == [])
        // Whole sentences are reasons that come from the services, see below.
        #expect(known.subtracting(used).filter { !$0.hasSuffix(".") && $0.contains(".") }.sorted() == [])
    }

    @Test func reasonsFromTheServicesAreTranslated() throws {
        let known = try strings("ru", "Localizable")
        let service = try String(contentsOf: Self.sources.appending(path: "../GlowAudio/Capture/MicCheck.swift"), encoding: .utf8)
        let reasons = service.matches(of: /case \w+ = "([^"]+)"/).map { String($0.output.1) }
        #expect(!reasons.isEmpty)
        for reason in reasons { #expect(known[reason] != nil, "\(reason)") }
    }

    @Test func detailsOfAFailureKeepTheErrorCode() {
        #expect(AppModel.details(of: "The light does not respond (USB error 0xE00002ED)").contains("0xE00002ED"))
        #expect(AppModel.details(of: "Something new") == "Something new")
    }

    @Test func builtInScenesAndEffectsHaveNames() {
        for scene in LightScene.builtIn {
            #expect(!scene.localizedName.isEmpty)
            #expect(!scene.localizedName.contains("scene."))
        }
        let titles = EffectKind.allCases.map { String(localized: $0.title) }
        #expect(Set(titles).count == titles.count)
        #expect(!titles.contains { $0.contains("effect.") })
    }

    @Test func valuesAreFilledIn() {
        #expect(String.ui("listeners.one \("Zoom")").contains("Zoom"))
        #expect(!String.ui("check.recording \(3)").contains("%"))
        #expect(String(localized: LocalizedStringResource.ui("updates.available \("2.0.0")")).contains("2.0.0"))
    }

    private func placeholders(_ text: String) -> [String] {
        text.matches(of: /%(?:\d\$)?(@|lld)/).map { String($0.output.1) }.sorted()
    }

    /// Reads a string literal up to its closing quote, with every interpolation replaced by "%".
    private func key(in code: Substring) -> String {
        var key = "", depth = 0, isEscaped = false
        for character in code {
            if depth > 0 {
                depth += character == "(" ? 1 : character == ")" ? -1 : 0
            } else if isEscaped {
                isEscaped = false
                key += "%"
                depth = 1
            } else if character == "\\" {
                isEscaped = true
            } else if character == "\"" {
                break
            } else {
                key.append(character)
            }
        }
        return key
    }
}

struct LevelJudgeTests {
    private func verdict(_ levels: [(level: Double, seconds: Double)]) -> LevelVerdict {
        var judge = LevelJudge()
        for (level, seconds) in levels {
            for _ in 0..<Int((seconds * 10).rounded()) { judge.hear(level, for: 0.1) }
        }
        return judge.verdict
    }

    @Test func judgesSpeech() {
        #expect(verdict([]) == .silence)
        #expect(verdict([(0.05, 3)]) == .silence)
        #expect(verdict([(0.35, 3)]) == .tooQuiet)
        #expect(verdict([(0.7, 3)]) == .good)
        #expect(verdict([(0.95, 1)]) == .tooLoud)
        #expect(verdict([(.nan, 1)]) == .silence)
    }

    @Test func pauseBetweenWordsChangesNothing() {
        #expect(verdict([(0.7, 2), (0.05, 1)]) == .good)
        #expect(verdict([(0.7, 2), (0.05, 5)]) == .silence)
    }
}
