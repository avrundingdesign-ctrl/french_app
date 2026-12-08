import AppIntents

/// Tipp auf eine Antwort im Widget. Nach `perform()` lädt WidgetKit die
/// Timeline neu — das Widget zeigt dann Haken/Kreuz und um +10 Minuten die
/// nächste Vokabel.
struct AnswerVocabQuizIntent: AppIntent {
    static let title: LocalizedStringResource = "Vokabel beantworten"
    static let isDiscoverable = false

    @Parameter(title: "Frage")
    var questionID: String

    @Parameter(title: "Antwort")
    var choice: Int

    init() {}

    init(questionID: String, choice: Int) {
        self.questionID = questionID
        self.choice = choice
    }

    func perform() async throws -> some IntentResult {
        VocabQuizStore.shared.update { state in
            state.answer(questionID: questionID, choice: choice, now: .now)
        }
        return .result()
    }
}
