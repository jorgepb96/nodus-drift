// SPDX-License-Identifier: MIT
import XCTest
@testable import NodusDrift

final class PlaybackUpdateTests: XCTestCase {
    @MainActor func testAuditionAndEditingRecoveryPreserveTheDraftAndItsRecordings() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let library = StudioLibrary(root: root)
        let audio = DriftAudioEngine()
        let studio = StudioStore(audio: audio, library: library)
        defer { audio.pause(immediate: true); try? FileManager.default.removeItem(at: root) }

        let name = UUID().uuidString.lowercased() + ".m4a"
        let file = library.recordings.appendingPathComponent(name)
        XCTAssertTrue(studio.create())
        try library.prepare()
        try Data([1]).write(to: file)
        let recording = StudioRecording(fileName: name, sha256: String(repeating: "a", count: 64), bytes: 1,
                                        seconds: 5, prompt: "Rain", model: "sfx", seed: 1, revision: "test")
        studio.scene.layers.append(StudioLayer(name: "Rain", recording: recording))
        studio.changed()
        studio.flushDraft()
        let draft = studio.scene

        studio.removeLayer(draft.layers[0].id)
        studio.flushDraft()
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "Undo must keep the original recording")
        studio.undo()
        XCTAssertEqual(studio.scene.layers, draft.layers)
        studio.redo()
        XCTAssertTrue(studio.scene.layers.isEmpty)
        studio.undo()

        studio.audition(StudioScene.starters[1])
        XCTAssertEqual(studio.playbackScene.id, StudioScene.starters[1].id)
        XCTAssertEqual(studio.scene.id, draft.id)
        studio.flushDraft()
        XCTAssertEqual(try library.loadDraft()?.id, draft.id)

        XCTAssertTrue(studio.create())
        XCTAssertEqual(try library.loadRecovery().first?.layers, draft.layers)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        let reopened = StudioStore(audio: audio, library: library)
        reopened.restore(try XCTUnwrap(reopened.recovery.first))
        XCTAssertEqual(try library.loadDraft()?.layers, draft.layers)
        XCTAssertTrue(reopened.recovery.isEmpty)
    }

    @MainActor func testAudioHandoffFromMixToSceneAndBackKeepsTimerAndUpdatesHistory() async throws {
        let name = "playback-update.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let library = StudioLibrary(root: FileManager.default.temporaryDirectory.appendingPathComponent(name))
        let session = DriftSession(defaults: defaults, library: library)
        let audio = session.store.audio
        defer {
            audio.pause(immediate: true)
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: library.root)
        }

        session.store.load(DriftPreset(name: "Night noise", icon: "moon", selection: ["white-noise"],
                                      volumes: [:], master: 0.08, equalizer: .init(bass: -3)), play: true)
        try await waitForVoices(1, audio: audio)
        XCTAssertEqual(audio.equalizer.bass, -3)
        session.store.setSleepTimer(minutes: 15)
        let deadline = session.store.sleepDeadline
        try session.carPlay.play("starter-scene:0")
        try await waitForVoices(3, audio: audio)
        XCTAssertEqual(session.store.sleepDeadline, deadline)
        XCTAssertTrue(session.studio.playing)
        XCTAssertEqual(audio.equalizer, .flat)
        XCTAssertEqual(session.carPlay.recents.first?.id, "starter-scene:0")

        let recent = try XCTUnwrap(session.carPlay.recents.first { $0.title == "Night noise" })
        try session.carPlay.play(recent.id)
        try await waitForVoices(1, audio: audio)
        XCTAssertFalse(session.studio.playing)
        XCTAssertTrue(audio.listening)
        XCTAssertEqual(session.store.sleepDeadline, deadline)
        XCTAssertEqual(audio.equalizer.bass, -3)
        XCTAssertEqual(session.carPlay.recents.first?.id, recent.id)
        let reopened = DriftCarPlayLibrary(store: session.store, studio: session.studio, defaults: defaults)
        XCTAssertEqual(reopened.recents.first?.title, "Night noise")
    }

    @MainActor private func waitForVoices(_ count: Int, audio: DriftAudioEngine) async throws {
        for _ in 0..<120 where audio.activeVoiceCount < count && audio.errors.isEmpty {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertGreaterThanOrEqual(audio.activeVoiceCount, count, "\(audio.errors)")
        XCTAssertTrue(audio.errors.isEmpty, "\(audio.errors)")
    }
}
