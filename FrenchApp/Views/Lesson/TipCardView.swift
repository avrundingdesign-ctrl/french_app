import SwiftUI

/// Hinweiskarte: eine Regel oder ein Laut in einem Satz, Beispiele zum Anhören
/// und bei Bedarf der Verweis auf die Station in der Grammatik-Straße.
struct TipCardView: View {
    let card: TipCard
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ExerciseHeader(
                instruction: String(localized: "Hinweis"),
                prompt: card.title,
                detail: nil,
                character: .plume
            )

            VStack(alignment: .leading, spacing: 14) {
                Text(card.text)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(card.examples.indices, id: \.self) { index in
                    Divider()
                    exampleRow(card.examples[index])
                }

                if let station = card.stationTitle {
                    Divider()
                    HStack(spacing: 8) {
                        CastHead(member: .praline, size: 24)
                        Text("Mehr dazu in Pralines Station „\(station)“")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Theme.grammar)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panelBackground()
            .bounceIn(delay: 0.12)

            Button(action: onContinue) {
                Text("Weiter")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.chunky())
            .bounceIn(delay: 0.2)
        }
        .onAppear {
            // Das erste Beispiel hört man gleich einmal.
            if let audio = card.examples.first?.audio {
                SpeechService.shared.speak(audio, level: .a1)
            }
        }
    }

    private func exampleRow(_ example: TipCard.Example) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(example.text)
                    .font(.body.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let audio = example.audio {
                    SpeakerButton(speech: audio, level: .a1, font: .body)
                }
            }
            Text(example.translation)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
