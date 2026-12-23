// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import Testing
@testable import GlowAudio

@MainActor
struct RecordingAppsTests {
    @Test func listsOnlyAppsRecordingFromThisMic() {
        let rig = Rig()
        rig.directory.names = [
            1: ListeningApp(name: "zoom.us", bundleID: "us.zoom.xos"),
            2: ListeningApp(name: "Voice Memos", bundleID: "com.apple.VoiceMemos"),
        ]
        rig.addProcess(501, pid: 1, records: [186])
        rig.addProcess(502, pid: 2, records: [Rig.builtIn])
        rig.addProcess(503, pid: 3)
        rig.addProcess(504, pid: Rig.ownPID, records: [186])
        rig.start()
        #expect(rig.service.state.listeners == [ListeningApp(name: "zoom.us", bundleID: "us.zoom.xos")])
    }

    @Test func followsAppsAsTheyStartAndStop() {
        let rig = Rig()
        rig.addProcess(501, pid: 1, bundleID: "a")
        rig.start()
        #expect(rig.service.state.listeners.isEmpty)

        rig.hal.put(.number(1), .processIsRecording, of: 501)
        rig.hal.put(.ids([186]), .processInputs, of: 501)
        rig.scheduler.settle()
        #expect(rig.service.state.listeners.map(\.bundleID) == ["a"])

        rig.hal.put(.ids([Rig.builtIn]), .processInputs, of: 501)
        rig.scheduler.settle()
        #expect(rig.service.state.listeners.isEmpty, "switched to another mic")

        rig.addProcess(502, pid: 2, bundleID: "b", records: [186])
        #expect(rig.service.state.listeners.map(\.bundleID) == ["b"])
        rig.removeProcess(502)
        #expect(rig.service.state.listeners.isEmpty, "quit while recording")
    }

    /// What a real Mac does: both values change, only the input list is announced.
    @Test func oneOfTheTwoNotificationsIsEnough() {
        let rig = Rig()
        rig.addProcess(501, pid: 1, bundleID: "a")
        rig.start()
        rig.hal.putSilently(.number(1), .processIsRecording, of: 501)
        rig.hal.put(.ids([186]), .processInputs, of: 501)
        rig.scheduler.settle()
        #expect(rig.service.state.listeners.count == 1)
        rig.hal.putSilently(.number(0), .processIsRecording, of: 501)
        rig.hal.put(.ids([]), .processInputs, of: 501)
        rig.scheduler.settle()
        #expect(rig.service.state.listeners.isEmpty)
    }

    @Test func helpersOfOneAppAreOneEntry() {
        let rig = Rig()
        let chrome = ListeningApp(name: "Google Chrome", bundleID: "com.google.Chrome")
        rig.directory.names = [1: chrome, 2: chrome, 3: ListeningApp(name: "Audacity", bundleID: "org.audacityteam.audacity")]
        for pid in Int32(1)...3 { rig.addProcess(UInt32(500 + pid), pid: pid, records: [186]) }
        rig.start()
        #expect(rig.service.state.listeners.map(\.name) == ["Audacity", "Google Chrome"])
    }

    @Test func looksUpEachNameOnce() {
        let rig = Rig()
        rig.addProcess(501, pid: 1, records: [186])
        rig.start()
        for value in [UInt32(0), 1, 0, 1] {
            rig.hal.put(.number(value), .processIsRecording, of: 501)
            rig.scheduler.settle()
        }
        #expect(rig.directory.questions == 1)
    }

    @Test func keepsWatchingWhileTheMicIsUnplugged() {
        let rig = Rig()
        rig.start()
        rig.unplug()
        rig.addProcess(501, pid: 1, records: [190])
        #expect(rig.service.state.listeners.isEmpty)
        rig.plugIn(input: 190, output: 191)
        rig.scheduler.settle()
        #expect(rig.service.state.listeners.count == 1)
    }
}

struct AppNamesTests {
    @Test(arguments: [
        ("/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/140.0/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper",
         "/Applications/Google Chrome.app"),
        ("/Applications/zoom.us.app/Contents/MacOS/zoom.us", "/Applications/zoom.us.app"),
        ("/usr/libexec/avconferenced", nil),
        ("/opt/my.apps/tool", nil),
    ]) func findsTheAppAroundAHelper(path: String, app: String?) {
        #expect(AppNames.outermostApp(inPath: path) == app)
    }

    @Test(arguments: [
        ("com.hnc.Discord.helper.Renderer", "com.hnc.Discord"),
        ("com.valvesoftware.steam.helper", "com.valvesoftware.steam"),
        ("com.google.Chrome.Helper", "com.google.Chrome"),
        ("com.google.Chrome", nil),
        (".helper", nil),
    ]) func findsTheParentOfAHelper(helper: String, parent: String?) {
        #expect(AppNames.parentOfHelper(bundleID: helper) == parent)
    }

    @Test func namesTheOwnerOfAWebView() {
        #expect(AppNames.webViewOwner(processName: "Safari Graphics and Media") == "Safari")
        #expect(AppNames.webViewOwner(processName: "Safari") == nil)
        #expect(AppNames.webViewOwner(processName: " Graphics and Media") == nil)
    }

    @Test func shortensPaths() {
        #expect(AppNames.fileName("/Applications/zoom.us.app") == "zoom.us")
        #expect(AppNames.fileName("/usr/local/bin/sox") == "sox")
    }
}
