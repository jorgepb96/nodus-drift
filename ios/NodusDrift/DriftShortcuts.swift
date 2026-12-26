// SPDX-License-Identifier: MIT
import AppIntents

struct DriftSoundscapeEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Soundscape")
    static let defaultQuery = DriftSoundscapeQuery()

    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct DriftSoundscapeQuery: EntityStringQuery {
    @MainActor private func libraryEntries() -> [DriftSoundscapeEntity] {
        let library = DriftSession.shared.carPlay
        return (library.mixes + library.scenes + library.explore)
            .filter { $0.isAvailable() }
            .map { DriftSoundscapeEntity(id: $0.id, name: $0.title) }
    }

    @MainActor func entities(for identifiers: [String]) async throws -> [DriftSoundscapeEntity] {
        let entries = libraryEntries()
        return identifiers.compactMap { id in entries.first { $0.id == id } }
    }

    @MainActor func entities(matching string: String) async throws -> [DriftSoundscapeEntity] {
        libraryEntries().filter { $0.name.localizedStandardContains(string) }
    }

    @MainActor func suggestedEntities() async throws -> [DriftSoundscapeEntity] { libraryEntries() }
}

struct PlayDriftSoundscapeIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play Soundscape"
    static let description = IntentDescription("Play a saved mix, a saved landscape, or a built-in soundscape.")

    @Parameter(title: "Soundscape") var soundscape: DriftSoundscapeEntity

    static var parameterSummary: some ParameterSummary { Summary("Play \(\.$soundscape)") }

    @MainActor func perform() async throws -> some IntentResult {
        try DriftSession.shared.carPlay.play(soundscape.id)
        return .result()
    }
}

struct DriftSleepTimerIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Set Drift Sleep Timer"

    @Parameter(title: "Minutes", inclusiveRange: (0, 180)) var minutes: Int

    static var parameterSummary: some ParameterSummary { Summary("Set sleep timer to \(\.$minutes) minutes") }

    @MainActor func perform() async throws -> some IntentResult {
        try DriftSession.shared.setSleepTimer(minutes: minutes)
        return .result()
    }
}

struct DriftShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ResumeDriftIntent(), phrases: [
            "Resume \(.applicationName)"
        ], shortTitle: "Resume Drift", systemImageName: "play.fill")
        AppShortcut(intent: PauseDriftIntent(), phrases: [
            "Pause \(.applicationName)"
        ], shortTitle: "Pause Drift", systemImageName: "pause.fill")
        AppShortcut(intent: PlayDriftSoundscapeIntent(), phrases: [
            "Play \(\.$soundscape) in \(.applicationName)"
        ], shortTitle: "Play Soundscape", systemImageName: "waveform")
        AppShortcut(intent: DriftSleepTimerIntent(), phrases: [
            "Set a sleep timer in \(.applicationName)"
        ], shortTitle: "Sleep Timer", systemImageName: "moon.zzz")
    }
}
