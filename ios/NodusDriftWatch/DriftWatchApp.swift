// SPDX-License-Identifier: MIT
import SwiftUI
import WatchConnectivity

@MainActor final class WatchPlayback: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var title = "Nodus Drift"
    @Published private(set) var playing = false
    @Published private(set) var canPlay = false
    @Published private(set) var deadline: Date?
    @Published private(set) var reachable = false
    @Published private(set) var working = false
    @Published private(set) var error: String?

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func send(_ action: String, minutes: Int? = nil) {
        guard reachable, !working else { return }
        working = true
        error = nil
        var command: [String: Any] = ["action": action]
        if let minutes { command["minutes"] = minutes }
        WCSession.default.sendMessage(command) { [weak self] reply in
            Task { @MainActor in
                self?.apply(reply)
                self?.error = reply["error"] as? String
                self?.working = false
            }
        } errorHandler: { [weak self] _ in
            Task { @MainActor in
                self?.working = false
                self?.error = "iPhone did not respond. Try again."
            }
        }
    }

    private func apply(_ state: [String: Any]) {
        guard let title = state["title"] as? String else { return }
        self.title = title
        playing = state["playing"] as? Bool ?? false
        canPlay = state["canPlay"] as? Bool ?? false
        deadline = state["deadline"] as? Date
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            self.apply(session.receivedApplicationContext)
            self.reachable = session.isReachable
            self.send("status")
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.reachable = session.isReachable
            self.send("status")
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.apply(applicationContext) }
    }
}

@main struct DriftWatchApp: App {
    @StateObject private var playback = WatchPlayback()
    @Environment(\.scenePhase) private var phase
    @State private var choosingTimer = false

    var body: some Scene {
        WindowGroup {
            ScrollView {
                VStack(spacing: 10) {
                    Image(systemName: "waveform").foregroundStyle(.mint)
                    Text(playback.title).font(.headline).multilineTextAlignment(.center)
                    if !playback.reachable {
                        Text("Connect to your iPhone to control playback.")
                            .foregroundStyle(.secondary).font(.footnote).multilineTextAlignment(.center)
                    }
                    Button {
                        playback.send(playback.playing ? "pause" : "resume")
                    } label: {
                        Label(playback.playing ? "Pause" : "Play",
                              systemImage: playback.playing ? "pause.fill" : "play.fill")
                    }.tint(.mint).buttonStyle(.borderedProminent)
                    .disabled(!playback.reachable || playback.working || !playback.canPlay)

                    Button { choosingTimer = true } label: {
                        if let deadline = playback.deadline {
                            Label { Text(timerInterval: min(deadline, Date())...deadline, countsDown: true) } icon: { Image(systemName: "moon.zzz") }
                        } else { Label("Sleep timer", systemImage: "moon.zzz") }
                    }.disabled(!playback.reachable || playback.working || !playback.playing)
                    if let error = playback.error {
                        Text(error).font(.footnote).multilineTextAlignment(.center)
                    }
                }.padding(.horizontal, 4)
            }
            .confirmationDialog("Sleep timer", isPresented: $choosingTimer, titleVisibility: .visible) {
                ForEach([15, 30, 60], id: \.self) { minutes in
                    Button("\(minutes) minutes") { playback.send("timer", minutes: minutes) }
                }
                if playback.deadline != nil {
                    Button("Turn off timer") { playback.send("timer", minutes: 0) }
                }
            }
            .onChange(of: phase) { _, value in if value == .active { playback.send("status") } }
        }
    }
}
