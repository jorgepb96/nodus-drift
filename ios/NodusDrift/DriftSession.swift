// SPDX-License-Identifier: MIT
import Combine
import Foundation

/// The phone and the CarPlay scene share one transport, library and Studio clock.
@MainActor final class DriftSession {
    static let shared = DriftSession()
    let store: DriftStore
    let studio: StudioStore
    let artwork = DriftArtwork()
    let metadata: DriftPlaybackMetadata
    let carPlay: DriftCarPlayLibrary
    private let liveActivity = NodusDriftLiveActivity()
    private var watch: DriftWatchBridge?
    private var observations = Set<AnyCancellable>()

    init(defaults: UserDefaults = .standard, library: StudioLibrary = StudioLibrary()) {
        let store = DriftStore(defaults: defaults)
        let studio = StudioStore(audio: store.audio, library: library)
        self.store = store; self.studio = studio
        metadata = DriftPlaybackMetadata(store: store, studio: studio, artwork: artwork)
        carPlay = DriftCarPlayLibrary(store: store, studio: studio, defaults: defaults)
    }

    func connectSystemPlayback() {
        guard watch == nil else { return }
        watch = DriftWatchBridge(session: self)
        DriftShortcuts.updateAppShortcutParameters()
        let previous = store.audio.didStartVoice
        store.audio.didStartVoice = { [weak self] id in
            previous?(id)
            self?.publishPlayback()
        }
        let changes = [
            store.$config.map { _ in () }.eraseToAnyPublisher(),
            store.$sleepDeadline.map { _ in () }.eraseToAnyPublisher(),
            store.audio.$playing.map { _ in () }.eraseToAnyPublisher(),
            store.audio.$owner.map { _ in () }.eraseToAnyPublisher(),
            studio.$scene.map { _ in () }.eraseToAnyPublisher(),
            studio.$preview.map { _ in () }.eraseToAnyPublisher()
        ]
        Publishers.MergeMany(changes).debounce(for: .milliseconds(50), scheduler: RunLoop.main)
            .sink { [weak self] in self?.publishPlayback() }.store(in: &observations)
    }

    func publishPlayback() {
        let state = carPlay.current.map {
            DriftActivityAttributes.ContentState(title: $0.title, playing: store.audio.playing, sleepDeadline: store.sleepDeadline)
        }
        liveActivity.update(state, enabled: store.config.showLiveActivity != false, audible: store.audio.activeVoiceCount > 0)
        watch?.publish()
    }

    func resumePlayback() throws {
        guard !store.audio.playing else { return }
        guard let current = carPlay.current ?? carPlay.recents.first(where: { $0.isAvailable() }) else {
            throw StudioError.invalid("Choose a soundscape in Nodus Drift first.")
        }
        try carPlay.play(current.id)
    }

    func setSleepTimer(minutes: Int) throws {
        guard (0...180).contains(minutes) else { throw StudioError.invalid("Choose between 0 and 180 minutes.") }
        guard minutes == 0 || store.audio.playing else { throw StudioError.invalid("Play a soundscape before setting the timer.") }
        store.setSleepTimer(minutes: minutes == 0 ? nil : minutes)
    }
}
