import SwiftUI
import WidgetKit

/// Entwickler-Ansicht (`--widget-gallery`): alle Zustände des Vokabel-Quiz-
/// Widgets in Originalgröße, damit sich das Layout per Screenshot prüfen lässt,
/// ohne das Widget von Hand auf dem Sperrbildschirm zu platzieren.
struct VocabQuizGalleryView: View {
    private static let shortQuestion = VocabQuizQuestion(
        id: "g1", vocabID: "g1", direction: "fr", prompt: "le chien",
        options: ["der Hund", "die Katze", "das Sofa"], correctIndex: 0
    )
    private static let longQuestion = VocabQuizQuestion(
        id: "g2", vocabID: "g2", direction: "fr", prompt: "la machine à laver",
        options: ["der Kühlschrank", "die Waschmaschine", "die Spülmaschine"], correctIndex: 1
    )

    private let samples: [(String, VocabQuizSnapshot)] = [
        ("Offen", snapshot(shortQuestion)),
        ("Lange Wörter", snapshot(longQuestion)),
        ("Richtig", snapshot(shortQuestion, chosen: 0)),
        ("Falsch", snapshot(longQuestion, chosen: 2)),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(samples, id: \.0) { title, snapshot in
                    Text(title).font(.headline)
                    HStack(alignment: .top, spacing: 16) {
                        // Sperrbildschirm: weiße Schrift auf Hintergrundbild.
                        VocabQuizWidgetView(snapshot: snapshot, familyOverride: .accessoryRectangular)
                            .frame(width: 160, height: 72)
                            .foregroundStyle(.white)
                            .environment(\.colorScheme, .dark)
                            .padding(10)
                            .background(
                                LinearGradient(colors: [.indigo, .purple], startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: 14)
                            )
                        VocabQuizWidgetView(snapshot: snapshot, familyOverride: .systemSmall)
                            .padding(16)
                            .frame(width: 170, height: 170)
                            .background(VocabQuizPalette.background, in: RoundedRectangle(cornerRadius: 22))
                    }
                }
            }
            .padding()
        }
        .background(Color.gray.opacity(0.25).ignoresSafeArea())
    }

    private static func snapshot(_ question: VocabQuizQuestion, chosen: Int? = nil) -> VocabQuizSnapshot {
        VocabQuizSnapshot(
            date: .now,
            question: question,
            chosenIndex: chosen,
            nextQuestionDate: chosen == nil ? nil : .now.addingTimeInterval(VocabQuiz.newQuestionDelay),
            correctCount: chosen == nil ? 0 : 7,
            answeredCount: chosen == nil ? 0 : 9
        )
    }
}
