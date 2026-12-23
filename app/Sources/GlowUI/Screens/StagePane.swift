// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// The mic in its room, with its name and state below.
struct StagePane: View {
    var model: AppModel

    var body: some View {
        MicStage(
            frame: { model.frame(at: $0) },
            isAnimated: model.decision.scene?.isAnimated ?? false,
            isConnected: model.isConnected,
            isMuted: model.isMuted,
            gain: model.sound.gain?.value,
            selectedZone: model.markedZone,
            onSelectZone: { model.zone = $0 },
            onToggleMute: { model.toggleMute() },
            onGainChange: { model.gain = $0 },
            gainText: model.gainText
        )
        .overlay(alignment: .bottom) {
            VStack(spacing: 4) {
                Text(verbatim: model.micName)
                    .font(.system(size: 15, weight: .semibold))
                    .fontWidth(.expanded)
                    .foregroundStyle(Theme.textPrimary)
                Text(model.status)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 24)
            .padding(.bottom, 22)
        }
    }
}
