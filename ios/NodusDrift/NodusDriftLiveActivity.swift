// SPDX-License-Identifier: MIT
import ActivityKit
import UIKit

@MainActor final class NodusDriftLiveActivity {
    private var activity: Activity<DriftActivityAttributes>?
    private var presentedTitle: String?
    private var lastState: DriftActivityAttributes.ContentState?
    private var updates: Task<Void, Never>?

    func update(_ state: DriftActivityAttributes.ContentState?, enabled: Bool, audible: Bool) {
        let running = Activity<DriftActivityAttributes>.activities
        if let activity, !running.contains(where: { $0.id == activity.id }) {
            self.activity = nil
            lastState = nil
        }
        if activity == nil { activity = running.first }
        if state?.playing != true || !enabled { presentedTitle = nil }
        guard let state, enabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
            guard !running.isEmpty else { return }
            activity = nil
            lastState = nil
            let previous = updates
            updates = Task {
                await previous?.value
                for item in running { await item.end(nil, dismissalPolicy: .immediate) }
            }
            return
        }
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity {
            if state.playing { presentedTitle = state.title }
            guard lastState != state else { return }
            let previous = updates
            updates = Task {
                await previous?.value
                await activity.update(content)
            }
        } else {
            guard audible, state.playing, presentedTitle != state.title,
                  UIApplication.shared.applicationState == .active else { return }
            do {
                activity = try Activity.request(attributes: DriftActivityAttributes(), content: content)
                presentedTitle = state.title
            } catch { return }
        }
        lastState = state
    }
}
