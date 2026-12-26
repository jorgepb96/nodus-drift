// SPDX-License-Identifier: MIT
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main struct DriftStandBy: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DriftActivityAttributes.self) { context in
            HStack(spacing: 16) {
                Image(systemName: "waveform")
                    .font(.title2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Nodus Drift").font(.caption).foregroundStyle(.secondary)
                    Text(context.state.title).font(.headline).lineLimit(2)
                    if let deadline = context.state.sleepDeadline {
                        Text(timerInterval: min(deadline, Date())...deadline, countsDown: true)
                            .font(.caption.monospacedDigit())
                            .accessibilityLabel("Sleep timer")
                    }
                }
                Spacer(minLength: 0)
                playbackButton(playing: context.state.playing)
            }
            .padding()
            .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "waveform") }
                DynamicIslandExpandedRegion(.trailing) { playbackButton(playing: context.state.playing) }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.title).font(.headline).lineLimit(1)
                }
            } compactLeading: {
                Image(systemName: "waveform")
            } compactTrailing: {
                Image(systemName: context.state.playing ? "play.fill" : "pause.fill")
            } minimal: {
                Image(systemName: "waveform")
            }
        }
    }

    @ViewBuilder private func playbackButton(playing: Bool) -> some View {
        if playing {
            Button(intent: PauseDriftIntent()) {
                Image(systemName: "pause.fill").frame(minWidth: 32, minHeight: 32)
            }.accessibilityLabel("Pause soundscape")
        } else {
            Button(intent: ResumeDriftIntent()) {
                Image(systemName: "play.fill").frame(minWidth: 32, minHeight: 32)
            }.accessibilityLabel("Resume soundscape")
        }
    }
}
