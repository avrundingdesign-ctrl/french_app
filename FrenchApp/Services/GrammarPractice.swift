import Foundation
import SwiftData

/// Stellschrauben der Grammatik-Stationen an einer Stelle — wer die Hürde oder die
/// Rundenlänge ändern will, ändert nur hier.
enum GrammarMastery {
    /// Anteil richtiger Antworten, ab dem eine Station als gemeistert gilt.
    static let threshold = 0.9
    /// Höchstzahl an Übungen pro Stationsrunde (weniger, wenn das Thema weniger hat).
    static let sessionSize = 10

    static func isMastered(_ score: Double?) -> Bool {
        guard let score else { return false }
        // Kleine Toleranz gegen Rundungsfehler (9/10 = 0.8999…).
        return score + 1e-9 >= threshold
    }

    /// Wie viele richtige Antworten eine Runde mit `count` Übungen braucht.
    static func requiredCorrect(of count: Int) -> Int {
        Int((Double(count) * threshold - 1e-9).rounded(.up))
    }
}

/// Auffrischen geschaffter Stationen: Nach 3, 10, 30 und 90 Tagen meldet sich eine
/// Station mit einer kurzen Runde. Sie bleibt dabei immer geschafft und sperrt nichts.
enum GrammarRefresh {
    /// Tage bis zur nächsten Auffrischung, je Stufe. Danach sitzt das Thema.
    static let intervals = [3, 10, 30, 90]
    static let sessionSize = 5
    /// Ab hier gilt die kurze Runde als gelungen (4 von 5) — 90 % hieße fehlerfrei.
    static let threshold = 0.8

    static func isPassed(_ score: Double) -> Bool { score + 1e-9 >= threshold }

    static func date(stage: Int, from start: Date) -> Date? {
        guard intervals.indices.contains(stage) else { return nil }
        let day = Calendar.current.startOfDay(for: start)
        return Calendar.current.date(byAdding: .day, value: intervals[stage], to: day)
    }
}

/// Baut Übungssessions zu Grammatikthemen.
///
/// **Überarbeitete Regeln** (mit gegliederter Erklärung `sections`) nehmen **nur** ihre
/// Übungsbank (`grammar_practice*.json`) in die Station: Die Bank ist eigens fürs Thema
/// geschrieben, jede Aufgabe übt die Regel, steht in ihrer Erklärung und trägt mit
/// `afterLesson` den Wortschatz-Riegel. Kopien der Lektionsaufgaben gehören nicht
/// hinein — die waren oft Vokabelfragen („___ tu t'appelles ?“ → Comment) und
/// wiederholten nur die obere Straße.
///
/// Noch nicht überarbeitete Regeln bauen ihre Station wie früher: Grammatik-Übungen
/// der verknüpften Lektionen + Beispielsätze + Bank. So stellt jede Regel genau dann
/// um, wenn Text und Bank zusammen fertig sind.
/// Welche Regeln ins Training dürfen, entscheidet der Aufrufer über die Regelliste.
struct GrammarPractice {
    /// Übungstypen, die Grammatik abfragen — Vokabel-Typen bleiben draußen.
    static let grammarSpecTypes: Set<ExerciseSpecType> = [
        .cloze, .conjugation, .mcSentence, .errorCorrection, .wordOrder, .translate,
    ]

    /// Ref-Präfix der Übungsbank: `practice:<ruleID>`, Index = Position in der Bank.
    static let practiceRefPrefix = "practice:"

    let content: ContentStore
    private let factory: ExerciseFactory
    /// Übungsbank pro Regel-ID — Standard ist die gebündelte `grammar_practice*.json`;
    /// Tests können eine eigene Bank einsetzen.
    private let bank: [String: [ExerciseSpec]]

    init(content: ContentStore = .shared, bank: [String: [ExerciseSpec]]? = nil) {
        self.content = content
        self.factory = ExerciseFactory(content: content)
        self.bank = bank ?? content.grammarPractice
    }

    /// Alle Übungen zu einer Regel (ungemischt, ohne Limit).
    ///
    /// `completedLessons`: Fortschritt des Lernenden. Gesetzt, kommen nur Bank-Aufgaben,
    /// deren `afterLesson` geschafft ist (bzw. ohne Bank: Übungen aus abgeschlossenen
    /// Lektionen) — eine Regel wie „Adjektive“ wächst so mit dem Wortschatz späterer
    /// Einheiten mit, ohne ihn zu früh abzufragen. `nil` = alles.
    func allExercises(for rule: GrammarRule, completedLessons: Set<String>? = nil) -> [RuntimeExercise] {
        let bankSpecs = bank[rule.id] ?? []
        let bankExercises = bankExercises(for: rule, specs: bankSpecs, completedLessons: completedLessons)
        if Self.usesBankOnly(rule) {
            return bankExercises
        }
        return legacyExercises(for: rule, completedLessons: completedLessons) + bankExercises
    }

    /// Überarbeitete Regel (gegliederte Erklärung): Die Station besteht nur aus der Bank.
    static func usesBankOnly(_ rule: GrammarRule) -> Bool {
        !(rule.sections ?? []).isEmpty
    }

    /// Übungsbank — mit `completedLessons` nur Aufgaben, deren `afterLesson` geschafft ist.
    private func bankExercises(
        for rule: GrammarRule,
        specs: [ExerciseSpec],
        completedLessons: Set<String>?
    ) -> [RuntimeExercise] {
        specs.enumerated().compactMap { index, spec in
            guard Self.grammarSpecTypes.contains(spec.type) else { return nil }
            if let completedLessons, let gate = spec.afterLesson, !completedLessons.contains(gate) {
                return nil
            }
            let ref = ExerciseRef(lessonID: Self.practiceRefPrefix + rule.id, exerciseIndex: index, subIndex: 0)
            return factory.standaloneExercise(spec: spec, ref: ref)
        }
    }

    /// Alte Zusammenstellung (nicht überarbeitete Regeln): Lektionsaufgaben + Beispielsätze.
    private func legacyExercises(for rule: GrammarRule, completedLessons: Set<String>?) -> [RuntimeExercise] {
        var result: [RuntimeExercise] = []

        for lesson in content.lessons(covering: rule.id)
        where completedLessons?.contains(lesson.id) ?? true {
            for (index, spec) in lesson.exercises.enumerated()
            where Self.grammarSpecTypes.contains(spec.type) {
                let ref = ExerciseRef(lessonID: lesson.id, exerciseIndex: index, subIndex: 0)
                if let exercise = factory.standaloneExercise(spec: spec, ref: ref) {
                    result.append(exercise)
                }
            }
        }

        // Beispielsätze der Regel als Satzbau-Übung. Zu kurze Sätze (< 3 Wörter in der
        // Lernsprache) sortiert die Factory selbst aus — richtungsrichtig.
        for (index, example) in rule.examples.enumerated() {
            let spec = ExerciseSpec(type: .wordOrder, fr: example.fr, de: example.de)
            let ref = ExerciseRef(lessonID: rule.id, exerciseIndex: 1000 + index, subIndex: 0)
            if let exercise = factory.standaloneExercise(spec: spec, ref: ref) {
                result.append(exercise)
            }
        }
        return result
    }

    /// Gemischte Session über die übergebenen (freigeschalteten) Regeln — mit
    /// `completedLessons` nur aus dem, was der Lernende schon kennt.
    func session(
        rules: [GrammarRule],
        count: Int = GrammarMastery.sessionSize,
        completedLessons: Set<String>? = nil
    ) -> [RuntimeExercise] {
        var seen = Set<ExerciseRef>()
        return Array(
            rules.flatMap { allExercises(for: $0, completedLessons: completedLessons) }
                .shuffled()
                .filter { seen.insert($0.ref).inserted }
                .prefix(count)
        )
    }
}

extension GrammarProgress {
    /// Hält einen Stationslauf fest — der beste Score bleibt erhalten.
    @discardableResult
    static func record(ruleID: String, score: Double, in context: ModelContext, now: Date = .now) -> GrammarProgress {
        let descriptor = FetchDescriptor<GrammarProgress>(predicate: #Predicate { $0.ruleID == ruleID })
        if let existing = ((try? context.fetch(descriptor)) ?? []).first {
            existing.completedAt = now
            existing.bestScore = max(existing.bestScore, score)
            existing.timesCompleted += 1
            return existing
        }
        let progress = GrammarProgress(ruleID: ruleID, completedAt: now, bestScore: score)
        context.insert(progress)
        return progress
    }

    /// Wann sich die Station zum Auffrischen meldet; `nil`, solange sie nicht geschafft
    /// ist und nach der letzten Stufe.
    var refreshDate: Date? {
        guard GrammarMastery.isMastered(bestScore),
              GrammarRefresh.intervals.indices.contains(reviewStage)
        else { return nil }
        return nextReview ?? GrammarRefresh.date(stage: reviewStage, from: completedAt)
    }

    func needsRefresh(at date: Date) -> Bool {
        refreshDate.map { $0 <= date } ?? false
    }

    /// Hält eine Auffrischrunde fest. Gelungen: nächste Stufe, sonst von vorn in drei
    /// Tagen. Der beste Lauf der Station (Sterne, geschafft) bleibt unberührt.
    @discardableResult
    static func recordRefresh(ruleID: String, score: Double, in context: ModelContext, now: Date = .now) -> GrammarProgress? {
        let descriptor = FetchDescriptor<GrammarProgress>(predicate: #Predicate { $0.ruleID == ruleID })
        guard let progress = ((try? context.fetch(descriptor)) ?? []).first else { return nil }
        progress.reviewStage = GrammarRefresh.isPassed(score) ? progress.reviewStage + 1 : 0
        progress.nextReview = GrammarRefresh.date(stage: progress.reviewStage, from: now)
        return progress
    }
}
