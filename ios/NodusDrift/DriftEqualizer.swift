// SPDX-License-Identifier: MIT
import SwiftUI

struct DriftEqualizer: Codable, Equatable {
    var bass: Float = 0
    var mids: Float = 0
    var treble: Float = 0
    static let flat = Self()
    var gains: [Float] {
        [bass, mids, treble].map { $0.isFinite ? min(6, max(-6, $0)) : 0 }
    }
}

struct DriftEqualizerEditor: View {
    @Binding var settings: DriftEqualizer

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Equalizer", systemImage: "slider.vertical.3")
                Spacer()
                Button("Reset") { settings = .flat }.disabled(settings == .flat)
            }.font(.subheadline)
            band("Bass", value: $settings.bass)
            band("Midrange", value: $settings.mids)
            band("Treble", value: $settings.treble)
        }.padding(18).driftPanel()
    }

    private func band(_ title: LocalizedStringKey, value: Binding<Float>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue.formatted(.number.sign(strategy: .always(includingZero: false))) + " dB")
                    .monospacedDigit()
            }.font(.caption).foregroundStyle(DriftTheme.muted)
            Slider(value: value, in: -6...6, step: 1).accessibilityLabel(Text(title))
        }
    }
}
