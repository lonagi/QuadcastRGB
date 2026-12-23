// SPDX-License-Identifier: GPL-2.0-only
import Carbon.HIToolbox
import Foundation
@testable import GlowUI
import Testing

struct LinkCommandTests {
    @Test(arguments: [
        ("quadcast://scene/Campfire", LinkCommand.scene(name: "Campfire")),
        ("quadcast://scene/Studio%20red", .scene(name: "Studio red")),
        ("QUADCAST://Scene/a%2Fb", .scene(name: "a/b")),
        ("quadcast://scene/%D0%AD%D1%84%D0%B8%D1%80", .scene(name: "Эфир")),
        ("quadcast://light/on", .light(.on)),
        ("quadcast://light/OFF", .light(.off)),
        ("quadcast://light/toggle/", .light(.toggle)),
        ("quadcast://mute", .mute),
        ("quadcast://mute/", .mute),
    ])
    func known(link: String, command: LinkCommand) throws {
        #expect(LinkCommand(try #require(URL(string: link))) == command)
    }

    @Test(arguments: [
        "quadcast://unmute", "quadcast://mute/off", "quadcast://mute/toggle", "quadcast://toggle-mute", "quadcast://mute?on=0",
        "quadcast://light", "quadcast://light/blink", "quadcast://light/on/now", "quadcast://scene", "quadcast://scene/",
        "quadcast://scene/%20", "quadcast://scene/a/b", "quadcast://", "quadcast:mute", "https://mute", "quadcast://user@mute",
        "quadcast://mute:80", "quadcast://mute#x", "quadcast://scene/%FF",
    ])
    func unknown(link: String) throws {
        #expect(LinkCommand(try #require(URL(string: link))) == nil)
    }
}

struct AppVersionTests {
    @Test func ordering() throws {
        let sorted = ["0.9", "1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-beta.2", "1.0.0-beta.11", "1.0.0-rc.1", "1.0.0", "1.0.1", "1.2", "1.10.0", "2.0.0"]
        let versions = try sorted.map { try #require(AppVersion($0)) }
        for (index, version) in versions.enumerated() {
            for later in versions[(index + 1)...] {
                #expect(version < later)
                #expect(!(later < version))
            }
            #expect(!(version < version))
        }
    }

    @Test func parsing() {
        #expect(AppVersion("v1.2.3")?.description == "1.2.3")
        #expect(AppVersion("1.2")?.description == "1.2.0")
        #expect(AppVersion("1.2.3+build.7") == AppVersion("1.2.3"))
        for text in ["", "v", "1.x", "1.2.3.4", "one", "1..2", "1.2.3-", "-1.0", "\u{0661}.0"] {
            #expect(AppVersion(text) == nil, "\(text)")
        }
    }
}

struct UpdateCheckTests {
    private let current = AppVersion("1.1.0")!

    private func answer(_ tag: String, page: String = "https://github.com/lonagi/QuadcastRGB/releases/tag/x") -> Data {
        Data("{\"tag_name\":\"\(tag)\",\"html_url\":\"\(page)\",\"body\":\"\"}".utf8)
    }

    @Test func answers() {
        func status(_ code: Int, _ body: Data) -> UpdateStatus { UpdateCheck.status(current: current, code: code, body: body) }
        let page = URL(string: "https://github.com/lonagi/QuadcastRGB/releases/tag/x")!
        #expect(status(200, answer("v1.2.0")) == .available(version: "1.2.0", page: page))
        #expect(status(200, answer("v1.1.0")) == .upToDate)
        #expect(status(200, answer("v1.0.9")) == .upToDate)
        #expect(status(404, Data()) == .upToDate)
        #expect(status(403, Data()) == .failed)
        #expect(status(200, Data("<html>".utf8)) == .failed)
        #expect(status(200, answer("nightly")) == .failed)
        #expect(status(200, answer("v9.0.0", page: "https://example.com/evil")) == .failed)
        #expect(status(200, answer("v9.0.0", page: "file:///Applications")) == .failed)
    }
}

struct KeyShortcutTests {
    @Test func needsAModifierUnlessTheKeyTypesNothing() {
        #expect(KeyShortcut(keyCode: UInt32(kVK_ANSI_K), modifiers: []).problem == .needsModifier)
        #expect(KeyShortcut(keyCode: UInt32(kVK_ANSI_K), modifiers: .shift).problem == .needsModifier)
        #expect(KeyShortcut(keyCode: UInt32(kVK_F5), modifiers: []).problem == .needsModifier)
        #expect(KeyShortcut(keyCode: UInt32(kVK_F13), modifiers: []).problem == nil)
        #expect(KeyShortcut(keyCode: UInt32(kVK_F20), modifiers: .shift).problem == nil)
        #expect(KeyShortcut(keyCode: UInt32(kVK_ANSI_K), modifiers: .option).problem == nil)
    }

    @Test func leavesEverydayShortcutsAlone() {
        #expect(KeyShortcut(keyCode: UInt32(kVK_ANSI_C), modifiers: .command).problem == .usedByEveryApp)
        #expect(KeyShortcut(keyCode: UInt32(kVK_ANSI_C), modifiers: [.command, .control]).problem == nil)
    }

    @Test @MainActor func titles() {
        #expect(KeyShortcut(keyCode: UInt32(kVK_Space), modifiers: [.command, .shift, .option, .control]).title == "⌃⌥⇧⌘" + String.ui("key.space"))
        #expect(KeyShortcut(keyCode: UInt32(kVK_F13), modifiers: []).title == "F13")
    }
}

struct PushToTalkTests {
    @Test func mutesUnlessHeldAndRestoresTheOldState() {
        var talk = PushToTalk()
        #expect(talk.press() == nil)
        #expect(talk.engage(isMuted: false, savedMutedBefore: nil) == true)
        #expect(talk.engage(isMuted: true, savedMutedBefore: nil) == nil)
        #expect(talk.press() == false)
        #expect(talk.press() == nil, "key repeat")
        #expect(talk.wantedMute == false)
        #expect(talk.release() == true)
        #expect(talk.release() == nil)
        #expect(talk.wantedMute == true)
        #expect(talk.disengage() == false)
        #expect(talk.disengage() == nil)
        #expect(talk.wantedMute == nil)
    }

    @Test func staysMutedWhenItWasMutedBefore() {
        var talk = PushToTalk()
        _ = talk.engage(isMuted: true, savedMutedBefore: nil)
        _ = talk.press()
        #expect(talk.disengage() == true)
    }

    @Test func rememberedStateWinsAfterACrash() {
        var talk = PushToTalk()
        _ = talk.engage(isMuted: true, savedMutedBefore: false)
        #expect(talk.disengage() == false)
    }
}
