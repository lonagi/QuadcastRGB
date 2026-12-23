// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// The sound side of the mic. Shows only what this mic really has.
struct SoundTab: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.sound.isPresent {
                MuteButton(model: model)
                LevelPanel(model: model)
                if model.sound.gain != nil { gain }
                if model.sound.monitorIsOn != nil || model.sound.headphones != nil { headphones }
                habits
            } else {
                Notice(title: .ui("status.noMic"), text: .ui("problem.noMic")) { EmptyView() }
            }
        }
    }

    private var gain: some View {
        GlowPanel {
            VStack(alignment: .leading, spacing: 14) {
                GlowSlider(.ui("sound.gain"), value: $model.gain, format: model.gainText)
                GlowSwitch(.ui("sound.holdGain"), detail: .ui("sound.holdGain.detail"), isOn: $model.holdsGain)
            }
        }
    }

    private var headphones: some View {
        GlowPanel {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(.ui("sound.headphones"))
                if model.sound.headphones != nil {
                    GlowSlider(.ui("sound.headphones.volume"), value: $model.headphones)
                }
                if model.sound.monitorIsOn != nil {
                    GlowSwitch(.ui("sound.monitor"), detail: .ui("sound.monitor.detail"), isOn: $model.monitorIsOn)
                    if model.sound.monitorLevel != nil, model.monitorIsOn {
                        GlowSlider(.ui("sound.monitor.level"), value: $model.monitorLevel)
                    }
                }
            }
        }
    }

    private var habits: some View {
        GlowPanel {
            VStack(alignment: .leading, spacing: 14) {
                GlowSwitch(.ui("sound.defaultInput"), detail: .ui("sound.defaultInput.detail"), isOn: $model.settings.keepsDefaultInput)
                if model.canMute { PushToTalkRow(model: model) }
            }
        }
    }
}

/// The switch works once there is a key. Until then the row offers to record one.
private struct PushToTalkRow: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GlowSwitch(.ui("shortcut.pushToTalk"), detail: .ui("sound.pushToTalk.detail"), isOn: $model.settings.pushToTalkIsOn)
                .disabled(model.settings.shortcuts[.pushToTalk] == nil)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(.ui("sound.pushToTalk.key")).font(.system(size: 13)).foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 0)
                ShortcutRecorder(model: model, action: .pushToTalk)
            }
        }
    }
}

/// How loud you are, in a picture and in words, and a short recording to hear it.
private struct LevelPanel: View {
    var model: AppModel

    var body: some View {
        GlowPanel {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(.ui("sound.level")) {
                    if isListening { VerdictText(level: model.audio.level, isMuted: model.isMuted, isPaused: !model.mainWindowIsVisible) }
                }
                if model.permission == .granted {
                    LevelMeter(level: model.audio.level, isActive: isListening && !model.isMuted)
                    MicCheckRow(model: model)
                } else {
                    PermissionNotice(model: model, title: .ui("sound.permission.title"), reason: .ui("sound.permission"))
                }
            }
        }
    }

    private var isListening: Bool { model.permission == .granted && model.sound.isPresent }
}

/// The verdict about the last seconds of speech.
private struct VerdictText: View {
    var level: @Sendable () -> Double
    var isMuted: Bool
    var isPaused: Bool

    @State private var judge = LevelJudge()

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.textPrimary)
            .task(id: isPaused || isMuted) {
                guard !isPaused, !isMuted else { return }
                judge = LevelJudge()
                let step = 0.1
                while !Task.isCancelled {
                    judge.hear(level(), for: step)
                    guard (try? await Task.sleep(for: .seconds(step))) != nil else { return }
                }
            }
    }

    private var text: LocalizedStringResource {
        if isMuted { return .ui("verdict.muted") }
        return switch judge.verdict {
        case .silence: .ui("verdict.silence")
        case .tooQuiet: .ui("verdict.tooQuiet")
        case .good: .ui("verdict.good")
        case .tooLoud: .ui("verdict.tooLoud")
        }
    }
}

/// Records five seconds and plays them back.
private struct MicCheckRow: View {
    var model: AppModel
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if model.micCheck.isRunning { model.audio.cancelMicCheck() } else { Task { await model.startMicCheck() } }
            } label: { Text(model.micCheck.isRunning ? .ui("check.stop") : .ui("check.start")) }
                .buttonStyle(.glowQuiet)
                .fixedSize()
                .disabled(model.isMuted && !model.micCheck.isRunning)
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: text)
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let progress {
                    GeometryReader { geometry in
                        Capsule().fill(Theme.well)
                        Capsule().fill(theme.accent).frame(width: max(geometry.size.width * progress, 3))
                    }
                    .frame(height: 3)
                    .accessibilityHidden(true)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 34)
    }

    private var text: String {
        switch model.micCheck {
        case .idle: model.isMuted ? .ui("check.muted") : .ui("check.detail")
        case .recording(let seconds): .ui("check.recording \(Int(seconds.rounded(.up)))")
        case .playing: .ui("check.playing")
        case .failed(let reason): .ui("check.failed \(Words.translated(reason))")
        }
    }

    private var progress: Double? {
        switch model.micCheck {
        case .recording(let seconds): min(max(1 - seconds / 5, 0), 1)
        case .playing(let progress): min(max(progress, 0), 1)
        case .idle, .failed: nil
        }
    }
}
