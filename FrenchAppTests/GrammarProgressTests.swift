import XCTest
import SwiftData
@testable import FrenchApp

/// Grammatik als Prüfungsvoraussetzung: Stationen, Hürde, „Filou wartet am Ziel",
/// Bestandsschutz und die erweiterbare Übungsbank.
@MainActor
final class GrammarProgressTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var content: ContentStore!

    override func setUpWithError() throws {
        let schema = Schema([LessonProgress.self, GrammarProgress.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: config)
        context = ModelContext(container)
        content = try ContentStore(bundle: Bundle(for: ContentStore.self))
    }

    private func lessons(_ level: CEFRLevel) -> [LessonProgress] {
        content.lessons(for: level).map { LessonProgress(lessonID: $0.id, bestScore: 1.0) }
    }

    private func mastered(_ level: CEFRLevel, score: Double = 1.0) -> [GrammarProgress] {
        content.grammarRules(for: level).map { GrammarProgress(ruleID: $0.id, bestScore: score) }
    }

    // MARK: - Hürde

    func testMasteryThreshold() {
        XCTAssertEqual(GrammarMastery.threshold, 0.9)
        XCTAssertTrue(GrammarMastery.isMastered(9.0 / 10.0), "9 von 10 reicht")
        XCTAssertTrue(GrammarMastery.isMastered(1.0))
        XCTAssertFalse(GrammarMastery.isMastered(8.0 / 10.0))
        XCTAssertFalse(GrammarMastery.isMastered(nil))
        XCTAssertEqual(GrammarMastery.requiredCorrect(of: 10), 9)
        XCTAssertEqual(GrammarMastery.requiredCorrect(of: 20), 18)
        XCTAssertEqual(GrammarMastery.requiredCorrect(of: 8), 8, "Unter 10 Aufgaben heißt 90 % fehlerfrei")
        XCTAssertEqual(GrammarMastery.requiredCorrect(of: 4), 4)
    }

    // MARK: - Gate

    func testLevelFinishedNeedsLessonsAndEveryStation() {
        let rules = content.grammarRules(for: .a1)
        XCTAssertFalse(rules.isEmpty)

        var grammar = mastered(.a1)
        grammar[0].bestScore = 0.8
        let almost = ProgressSnapshot(progress: lessons(.a1), grammar: grammar, content: content)
        XCTAssertFalse(almost.isLevelFinished(.a1))
        XCTAssertEqual(almost.missingGrammar(.a1).map(\.id), [rules[0].id])
        XCTAssertEqual(almost.grammarProgress(.a1).done, rules.count - 1)

        let done = ProgressSnapshot(progress: lessons(.a1), grammar: mastered(.a1, score: 0.9), content: content)
        XCTAssertTrue(done.isLevelFinished(.a1))
        XCTAssertTrue(done.isExamUnlocked(.a1))

        let grammarOnly = ProgressSnapshot(progress: [], grammar: mastered(.a1), content: content)
        XCTAssertFalse(grammarOnly.isLevelFinished(.a1), "Praline allein reicht nicht — Filou muss auch ankommen")
    }

    func testFoxWaitsAtLevelGoalButMidLevelLearnersContinue() throws {
        let firstA2 = try XCTUnwrap(content.lessons(for: .a2).first)
        let secondA2 = try XCTUnwrap(content.lessons(for: .a2).dropFirst().first)

        let waiting = ProgressSnapshot(progress: lessons(.a1), content: content)
        XCTAssertEqual(waiting.nextLesson?.id, firstA2.id)
        XCTAssertFalse(waiting.isUnlocked(firstA2))
        XCTAssertEqual(waiting.waitingAtLevel, .a1)

        let together = ProgressSnapshot(progress: lessons(.a1), grammar: mastered(.a1), content: content)
        XCTAssertTrue(together.isUnlocked(firstA2))
        XCTAssertNil(together.waitingAtLevel)

        // Wer A2 schon begonnen hat (Altbestand), wird nicht zurückgeworfen.
        let started = lessons(.a1) + [LessonProgress(lessonID: firstA2.id, bestScore: 1.0)]
        let midLevel = ProgressSnapshot(progress: started, content: content)
        XCTAssertTrue(midLevel.isUnlocked(firstA2))
        XCTAssertTrue(midLevel.isUnlocked(secondA2))
        XCTAssertNil(midLevel.waitingAtLevel)
    }

    func testCertificateGrandfathersTheLevel() throws {
        let firstA2 = try XCTUnwrap(content.lessons(for: .a2).first)
        let snapshot = ProgressSnapshot(progress: lessons(.a1), earnedLevels: [.a1], content: content)
        XCTAssertTrue(snapshot.isLevelFinished(.a1))
        XCTAssertTrue(snapshot.isExamUnlocked(.a1), "Wiederholen bleibt möglich")
        XCTAssertTrue(snapshot.isUnlocked(firstA2))
    }

    func testCoveredRulesOpenStationsButAreNotMastered() throws {
        let rule = try XCTUnwrap(content.grammarRules(for: .a1).first)
        let lesson = try XCTUnwrap(content.openingLesson(for: rule))
        let snapshot = ProgressSnapshot(
            progress: [LessonProgress(lessonID: lesson.id, bestScore: 1.0)],
            content: content
        )
        XCTAssertTrue(snapshot.isGrammarCovered(rule.id))
        XCTAssertFalse(snapshot.isGrammarMastered(rule.id))
    }

    func testEtreStationOpensTogetherWithItsLesson() throws {
        // opensAfter = die Lektion davor: Die être-Station ist offen, sobald Lektion 3
        // („être — sein“) freigeschaltet ist — man kann die Formen vorher lernen.
        let rule = try XCTUnwrap(content.grammarByID["g_etre"])
        let first = try XCTUnwrap(content.lessons(covering: rule.id).first)
        let opening = try XCTUnwrap(content.openingLesson(for: rule))
        XCTAssertEqual(content.lesson(after: opening)?.id, first.id)

        func done(through lesson: CourseLesson) -> [LessonProgress] {
            let index = content.orderedLessons.firstIndex { $0.id == lesson.id } ?? 0
            return content.orderedLessons.prefix(index + 1).map { LessonProgress(lessonID: $0.id, bestScore: 1.0) }
        }
        let before = try XCTUnwrap(content.lesson(before: opening))
        XCTAssertFalse(ProgressSnapshot(progress: done(through: before), content: content).isGrammarCovered(rule.id))
        let atLesson = ProgressSnapshot(progress: done(through: opening), content: content)
        XCTAssertFalse(atLesson.isCompleted(first.id))
        XCTAssertTrue(atLesson.isGrammarCovered(rule.id), "\(rule.id): Station offen, bevor \(first.id) gespielt ist")
        // Beim Öffnen reicht die Übungsbank für eine volle Runde.
        let known = GrammarPractice(content: content).allExercises(for: rule, completedLessons: atLesson.completedLessonIDs)
        XCTAssertGreaterThanOrEqual(known.count, GrammarMastery.sessionSize)
    }

    // MARK: - Speichern

    func testRecordKeepsBestScore() throws {
        GrammarProgress.record(ruleID: "g_etre", score: 0.7, in: context)
        GrammarProgress.record(ruleID: "g_etre", score: 0.9, in: context)
        GrammarProgress.record(ruleID: "g_etre", score: 0.5, in: context)
        let stored = try context.fetch(FetchDescriptor<GrammarProgress>())
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored[0].bestScore, 0.9, accuracy: 0.001)
        XCTAssertEqual(stored[0].timesCompleted, 3)

        let snapshot = ProgressSnapshot(progress: [], grammar: stored, content: content)
        XCTAssertTrue(snapshot.isGrammarMastered("g_etre"))
    }

    // MARK: - Übungsbank

    func testPracticeBankFeedsTheStation() throws {
        let rule = try XCTUnwrap(content.grammarByID["g_numbers70"])
        let base = GrammarPractice(content: content, bank: [:]).allExercises(for: rule)
        let extra = ExerciseSpec(
            type: .cloze,
            text: "Il a ___ ans.",
            answer: "soixante-quinze",
            translation: "Er ist 75 Jahre alt."
        )
        let practice = GrammarPractice(content: content, bank: [rule.id: [extra]])
        let all = practice.allExercises(for: rule)
        XCTAssertEqual(all.count, base.count + 1)
        let fromBank = try XCTUnwrap(all.last)
        XCTAssertEqual(fromBank.ref.lessonID, GrammarPractice.practiceRefPrefix + rule.id)
        guard case .textInput(let input) = fromBank.kind else {
            return XCTFail("Cloze ohne choices wird Freitext")
        }
        XCTAssertNotEqual(input.check(input.answer), AnswerChecker.Result.wrong)
    }

    /// Alles, was künftig in grammar_practice*.json landet, wird hier automatisch
    /// mitgeprüft: gültige Regel-ID, baubar, Musterlösung wird akzeptiert.
    func testBundledPracticeBanksAreValid() throws {
        for direction in CourseDirection.allCases {
            let store = try ContentStore(bundle: Bundle(for: ContentStore.self), direction: direction)
            let practice = GrammarPractice(content: store)
            for (ruleID, specs) in store.grammarPractice {
                let rule = try XCTUnwrap(store.grammarByID[ruleID], "\(direction): unbekannte Regel \(ruleID)")
                let built = practice.allExercises(for: rule)
                    .filter { $0.ref.lessonID == GrammarPractice.practiceRefPrefix + ruleID }
                XCTAssertEqual(built.count, specs.count, "\(ruleID): nicht jede Bank-Übung ist baubar")
                for exercise in built {
                    guard case .textInput(let input) = exercise.kind else { continue }
                    XCTAssertNotEqual(
                        input.check(input.answer), AnswerChecker.Result.wrong,
                        "\(exercise.id): Musterlösung «\(input.answer)» wird nicht akzeptiert"
                    )
                }
            }
        }
    }

    /// Bugfix: Beispielsätze wurden an der französischen Seite gemessen — im
    /// Deutsch-Kurs fielen dadurch deutsche Sätze mit ≥ 3 Wörtern heraus.
    /// Beispielsätze üben nur noch die nicht überarbeiteten Regeln (sonst nur die Bank).
    func testGermanExamplesUseTheTargetSentence() throws {
        let german = try ContentStore(bundle: Bundle(for: ContentStore.self), direction: .german)
        let rule = try XCTUnwrap(german.grammarByID["de_g_dativ"])
        XCTAssertFalse(GrammarPractice.usesBankOnly(rule), "Inzwischen überarbeitet — andere Regel wählen")
        let sentences = GrammarPractice(content: german).allExercises(for: rule).compactMap { exercise -> String? in
            guard case .wordOrder(let order) = exercise.kind else { return nil }
            return order.tokens.joined(separator: " ")
        }
        for example in rule.examples where example.de.split(separator: " ").count >= 3 {
            XCTAssertTrue(sentences.contains(example.de), "Beispiel «\(example.de)» fehlt als Übung")
        }
    }
}
