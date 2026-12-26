// SPDX-License-Identifier: MIT
import Foundation
import Combine

extension DriftPreset {
    static let starters: [DriftPreset] = [
        .init(id: "rainy-pages", name: "Rainy pages", icon: "book", selection: ["light-rain", "brown-noise"], volumes: [:], master: 0.35),
        .init(id: "by-the-sea", name: "By the sea", icon: "water.waves", selection: ["waves", "seagulls"], volumes: [:], master: 0.35),
        .init(id: "nightfall", name: "Nightfall", icon: "moon", selection: ["crickets", "wind"], volumes: [:], master: 0.35)
    ]
}

struct DriftCarPlayEntry: Identifiable, Equatable {
    enum Source: Equatable { case mix(DriftPreset), scene(StudioScene) }
    let id: String
    let title: String
    let landscape: StudioLandscape
    let source: Source

    static func mix(_ preset: DriftPreset, prefix: String = "mix") -> Self {
        let sounds = preset.selection.compactMap(DriftCatalog.sound)
        return .init(id: "\(prefix):\(preset.id)", title: preset.name,
                     landscape: MeditationComposition.scene(sounds: sounds, volumes: preset.volumes).visuals.landscape,
                     source: .mix(preset))
    }
    static func scene(_ scene: StudioScene, id: String? = nil) -> Self {
        .init(id: id ?? "scene:\(scene.id.uuidString)", title: scene.name,
              landscape: scene.visuals.landscape, source: .scene(scene))
    }

    func isAvailable(recordings: URL = StudioLibrary.recordingsURL) -> Bool {
        switch source {
        case .mix(let preset):
            return !preset.selection.isEmpty && preset.selection.allSatisfy { DriftCatalog.sound($0) != nil }
        case .scene(let scene):
            guard (try? scene.validate()) != nil, scene.layers.contains(where: { !$0.muted }) else { return false }
            return scene.layers.allSatisfy { layer in
                guard !layer.muted, let recording = layer.recording else { return true }
                guard StudioScene.safeAudioName(recording.fileName),
                      let size = try? recordings.appendingPathComponent(recording.fileName).resourceValues(forKeys: [.fileSizeKey]).fileSize else { return false }
                return size == recording.bytes
            }
        }
    }
}

/// Resolves identifiers against the current library: deleted or edited scenes never
/// play an old snapshot kept by a CarPlay cell or recent-history record.
@MainActor final class DriftCarPlayLibrary: ObservableObject {
    let store: DriftStore
    let studio: StudioStore
    @Published private(set) var recentIDs: [String]
    @Published private var recentMixes: [DriftPreset]
    private let recentMixKey = "drift.local-recent-mixes.v1"
    private let defaults: UserDefaults
    private let recentKey = "drift.carplay.recents.v1"

    init(store: DriftStore, studio: StudioStore, defaults: UserDefaults = .standard) {
        self.store = store; self.studio = studio; self.defaults = defaults
        recentMixes = Array((defaults.data(forKey: recentMixKey)
            .flatMap { try? JSONDecoder().decode([DriftPreset].self, from: $0) } ?? []).prefix(12))
        var seen = Set<String>()
        recentIDs = Array((defaults.stringArray(forKey: recentKey) ?? []).filter {
            $0.count <= 256 && seen.insert($0).inserted
        }.prefix(12))
        let previous = store.audio.didStartVoice
        store.audio.didStartVoice = { [weak self] id in
            previous?(id)
            self?.recordPlayback()
        }
    }
    var mixes: [DriftCarPlayEntry] { store.config.presets.map { .mix($0) } }
    var scenes: [DriftCarPlayEntry] { studio.saved.map { .scene($0) } }
    var explore: [DriftCarPlayEntry] {
        DriftPreset.starters.map { .mix($0, prefix: "starter-mix") } + StudioScene.starters.enumerated().map {
            .scene($0.element, id: "starter-scene:\($0.offset)")
        }
    }
    var recents: [DriftCarPlayEntry] { recentIDs.compactMap(resolve) }
    var current: DriftCarPlayEntry? {
        if store.audio.owner == .studio { return .scene(studio.playbackScene, id: "current-scene") }
        guard !store.selection.isEmpty else { return nil }
        let preset = DriftPreset(id: "current", name: store.playbackName, icon: "headphones", selection: store.selection,
                                 volumes: store.config.volumes, master: store.config.master, equalizer: store.equalizer)
        return .mix(preset, prefix: "current")
    }
    func resolve(_ id: String) -> DriftCarPlayEntry? {
        if id == "current-scene" || id == "current:current" { return current?.id == id ? current : nil }
        if id.hasPrefix("draft:") {
            return ([studio.scene] + studio.recovery).first { "draft:\($0.id.uuidString)" == id }
                .map { .scene($0, id: id) }
        }
        return (mixes + scenes + explore).first { $0.id == id }
            ?? recentMixes.first { "recent-mix:\($0.id)" == id }.map { .mix($0, prefix: "recent-mix") }
    }
    func play(_ id: String) throws {
        guard let entry = resolve(id), entry.isAvailable() else {
            throw StudioError.invalid("This soundscape is unavailable. Choose another from your library or Explore.")
        }
        let tab = store.tab
        switch entry.source {
        case .mix(let preset):
            if id == "current:current" { store.playMix() }
            else { store.load(preset, play: true) }
        case .scene(let value):
            if id == "current-scene" { studio.play() }
            else { studio.audition(value, entryID: id) }
        }
        store.tab = tab
    }

    func recordPlayback() {
        let id: String
        if store.audio.owner == .studio {
            let value = studio.playbackScene
            if let selected = studio.previewEntryID {
                id = selected
            } else if studio.saved.contains(where: { $0.id == value.id }) {
                id = "scene:\(value.id.uuidString)"
            } else if let index = StudioScene.starters.firstIndex(where: { $0.id == value.id }) {
                id = "starter-scene:\(index)"
            } else { id = "draft:\(value.id.uuidString)" }
        } else if let preset = store.matchingPreset, store.config.presets.contains(where: { $0.id == preset.id }) {
            id = "mix:\(preset.id)"
        } else if let preset = store.matchingPreset, DriftPreset.starters.contains(where: { $0.id == preset.id }) {
            id = "starter-mix:\(preset.id)"
        } else {
            guard case .mix(var preset)? = current?.source else { return }
            preset.id = store.selection.joined(separator: "+")
            id = "recent-mix:\(preset.id)"
            if recentMixes.first(where: { $0.id == preset.id }) != preset {
                recentMixes.removeAll { $0.id == preset.id }
                recentMixes.insert(preset, at: 0)
                recentMixes = Array(recentMixes.prefix(12))
                if let data = try? JSONEncoder().encode(recentMixes) { defaults.set(data, forKey: recentMixKey) }
            }
        }
        guard recentIDs.first != id else { return }
        recentIDs.removeAll { $0 == id }
        recentIDs.insert(id, at: 0)
        recentIDs = Array(recentIDs.prefix(12))
        defaults.set(recentIDs, forKey: recentKey)
    }
}
