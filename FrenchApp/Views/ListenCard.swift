import SwiftUI

/// Abspielkarte für Hörtexte in Lektionen: startet einmal von selbst und ist
/// danach beliebig oft abspielbar (Training, keine Prüfung). Gaston „spricht",
/// solange die Aufnahme läuft.
struct ListenCard: View {
    let speech: SpeechText
    /// Bestimmt das Sprechtempo (A1/A2 langsamer).
    var level: CEFRLevel = .a1
    var autoPlay = true
    var tint: Color = Theme.accent

    @State private var isPlaying = false
    @State private var plays = 0

    var body: some View {
        HStack(spacing: 14) {
            Button(action: play) {
                Image(systemName: isPlaying ? "speaker.wave.3.fill" : "play.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(tint)
                    .symbolEffect(.pulse, isActive: isPlaying)
            }
            .buttonStyle(.plain)
            .disabled(isPlaying)
            .accessibilityLabel("Aufnahme abspielen")

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text("Beliebig oft abspielbar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            CharacterView(member: .gaston, mood: isPlaying ? .talking : .idle, size: 58)
        }
        .padding(14)
        .panelBackground(radius: 14)
        .task {
            guard autoPlay, plays == 0 else { return }
            try? await Task.sleep(for: .seconds(0.6))
            play()
        }
        .onDisappear {
            if isPlaying { SpeechService.shared.stop() }
        }
    }

    private var title: String {
        if isPlaying { return String(localized: "Läuft …") }
        return plays == 0 ? String(localized: "Aufnahme abspielen") : String(localized: "Nochmal anhören")
    }

    private func play() {
        guard !isPlaying else { return }
        isPlaying = true
        plays += 1
        SpeechService.shared.speak(speech, level: level) {
            isPlaying = false
        }
    }
}
