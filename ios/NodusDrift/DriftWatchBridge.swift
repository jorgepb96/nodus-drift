// SPDX-License-Identifier: MIT
import Foundation
import WatchConnectivity

@MainActor final class DriftWatchBridge: NSObject, WCSessionDelegate {
    private weak var session: DriftSession?

    init(session: DriftSession) {
        self.session = session
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    private var snapshot: [String: Any] {
        guard let session else { return [:] }
        let current = session.carPlay.current
        var state: [String: Any] = [
            "title": current?.title ?? "Nodus Drift",
            "canPlay": current != nil,
            "playing": session.store.audio.playing
        ]
        if let deadline = session.store.sleepDeadline { state["deadline"] = deadline }
        return state
    }

    func publish() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        try? WCSession.default.updateApplicationContext(snapshot)
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.publish() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        let action = message["action"] as? String
        let minutes = message["minutes"] as? Int
        Task { @MainActor in
            guard let drift = self.session else { replyHandler(["error": "Open Nodus Drift on iPhone."]); return }
            do {
                switch action {
                case "resume": try drift.resumePlayback()
                case "pause": drift.store.audio.pause()
                case "timer": try drift.setSleepTimer(minutes: minutes ?? 0)
                case "status": break
                default: throw StudioError.invalid("This command is unavailable.")
                }
                self.publish()
                replyHandler(self.snapshot)
            } catch {
                replyHandler(self.snapshot.merging(["error": error.localizedDescription]) { _, new in new })
            }
        }
    }
}
