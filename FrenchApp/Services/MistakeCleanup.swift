import Foundation
import SwiftData

/// Erledigt Fehlereinträge, deren Aufgabe es so nicht mehr gibt.
///
/// „Fehler üben“ merkt sich Lektion, Index und Unterindex. Wird eine Lektion umgebaut,
/// steht dort eine andere Aufgabe — sie als „Fehler“ zu wiederholen wäre falsch.
enum MistakeCleanup {
    /// Passt der Eintrag noch? Es reicht, wenn Aufgabentext oder Lösung gleich geblieben
    /// ist: So überlebt er kleine Korrekturen und eine andere App-Sprache.
    static func isCurrent(_ record: MistakeRecord, factory: ExerciseFactory) -> Bool {
        let ref = ExerciseRef(
            lessonID: record.lessonID,
            exerciseIndex: record.exerciseIndex,
            subIndex: record.subIndex
        )
        guard let exercise = factory.exercise(for: ref) else { return false }
        return exercise.promptSummary == record.prompt || exercise.answerSummary == record.correctAnswer
    }

    /// Beim Start: offene Einträge des Kurses prüfen, Unpassendes als erledigt markieren.
    @discardableResult
    static func run(context: ModelContext, content: ContentStore, now: Date = .now) -> Int {
        let open = ((try? context.fetch(FetchDescriptor<MistakeRecord>())) ?? []).filter {
            // Einträge des anderen Kurses nicht anfassen.
            !$0.isResolved && content.lessonByID[$0.lessonID] != nil
        }
        let factory = ExerciseFactory(content: content)
        let outdated = open.filter { !isCurrent($0, factory: factory) }
        for record in outdated { record.resolvedAt = now }
        return outdated.count
    }
}
