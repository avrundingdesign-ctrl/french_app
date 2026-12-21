import Foundation

/// Aufwärmen am Anfang einer Lektion: bis zu vier alte Wörter, die im Vokabeltraining
/// gerade dran sind. So kommen Wörter auch bei Lernenden wieder, die nur Lektionen
/// spielen und den Training-Tab nie öffnen.
///
/// Das Ergebnis zählt im Training (`SRSService.apply`), aber weder in der Punktzahl
/// der Lektion noch im Fehlerprotokoll.
enum WarmUp {
    /// Höchstzahl an Wörtern pro Lektion.
    static let size = 4
    /// Ref-Präfix der Aufwärmfragen: `warmup:<lessonID>`, Index = Position.
    static let refPrefix = "warmup:"

    /// Die Wörter zum Aufwärmen: erst fällige, dann noch nie abgefragte (im Rahmen des
    /// Tagespensums) — ohne die Wörter, die diese Lektion selbst einführt.
    static func select(
        for lesson: CourseLesson,
        states: [ReviewState],
        settings: UserSettings,
        content: ContentStore,
        now: Date = .now
    ) -> [ReviewState] {
        let introduced = Set(lesson.newVocab)
        let mine = states.filter { content.direction.owns(storageID: $0.vocabID) }
        return SRSService.buildQueue(states: mine, settings: settings, now: now).all.filter {
            guard let item = content.vocab(forReviewID: $0.vocabID) else { return false }
            return !introduced.contains(item.id)
        }
    }

    /// Fertige Aufwärmfragen: beim ersten Mal zum Auswählen, danach zum Tippen.
    static func exercises(
        for lesson: CourseLesson,
        states: [ReviewState],
        settings: UserSettings,
        content: ContentStore,
        now: Date = .now
    ) -> [RuntimeExercise] {
        let factory = ExerciseFactory(content: content)
        // Falsche Antworten nur aus Wörtern, die schon einmal dran waren.
        let known = states.compactMap { content.vocab(forReviewID: $0.vocabID)?.id }
        var result: [RuntimeExercise] = []
        for state in select(for: lesson, states: states, settings: settings, content: content, now: now) {
            guard result.count < size else { break }
            guard let item = content.vocab(forReviewID: state.vocabID) else { continue }
            let ref = ExerciseRef(lessonID: refPrefix + lesson.id, exerciseIndex: result.count, subIndex: 0)
            if let exercise = factory.reviewExercise(
                vocabID: item.id,
                known: known,
                typed: state.repetitions >= 1,
                ref: ref
            ) {
                result.append(exercise)
            }
        }
        return result
    }

    /// Wie eine Aufwärmantwort im Vokabeltraining zählt.
    static func grade(for outcome: AnswerOutcome) -> ReviewGrade {
        guard outcome.correct else { return .again }
        return outcome.accentHint ? .hard : .good
    }

    /// Alle Schreibweisen, die beim Tippen eines Vokabeleintrags zählen:
    /// „fatigué(e)“ → fatigué, fatiguée; „vieux / vieille“ → vieux, vieille.
    /// Leer, wenn sich der Eintrag nicht zum Tippen eignet („ne … pas“, lange Wendungen).
    static func typedForms(of entry: String) -> [String] {
        guard !entry.contains("…"), !entry.contains("+") else { return [] }
        var forms: [String] = []
        for part in entry.components(separatedBy: " / ") {
            let short = part.replacingOccurrences(of: "\\s*\\([^)]*\\)", with: "", options: .regularExpression)
            let long = part.replacingOccurrences(of: "[()]", with: "", options: .regularExpression)
            for form in [short, long] {
                let trimmed = form.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty, !forms.contains(trimmed) { forms.append(trimmed) }
            }
        }
        let typeable = forms.allSatisfy { form in
            let normalized = AnswerChecker.normalize(form)
            return !normalized.isEmpty
                && normalized.split(separator: " ").count <= 3
                && normalized.unicodeScalars.allSatisfy { ListeningTrainer.typeable.contains($0) }
        }
        return typeable ? forms : []
    }
}
