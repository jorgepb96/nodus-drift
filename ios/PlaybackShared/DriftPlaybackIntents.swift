// SPDX-License-Identifier: MIT
import AppIntents
import Foundation

struct ResumeDriftIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Resume Soundscape"
    static let description = IntentDescription("Continue the current Nodus Drift mix or landscape.")

    @MainActor func perform() async throws -> some IntentResult {
        #if !DRIFT_WIDGET
        try DriftSession.shared.resumePlayback()
        #endif
        return .result()
    }
}

struct PauseDriftIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Pause Soundscape"

    @MainActor func perform() async throws -> some IntentResult {
        #if !DRIFT_WIDGET
        DriftSession.shared.store.audio.pause()
        #endif
        return .result()
    }
}
