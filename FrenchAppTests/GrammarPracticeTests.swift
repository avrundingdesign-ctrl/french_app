import XCTest
@testable import FrenchApp

/// Grammatik-Training: jede Regel liefert Übungen, Musterlösungen werden
/// akzeptiert, gemischte Sessions bleiben ohne Duplikate.
final class GrammarPracticeTests: XCTestCase {
    private var content: ContentStore!
    private var practice: GrammarPractice!

    override func setUpWithError() throws {
        content = try ContentStore(bundle: Bundle(for: ContentStore.self))
        practice = GrammarPractice(content: content)
    }

    func testEveryRuleYieldsExercises() {
        for rule in content.grammarRules {
            let exercises = practice.allExercises(for: rule)
            XCTAssertFalse(
                exercises.isEmpty,
                "\(rule.id): keine Übungen — weder aus Lektionen noch aus Beispielsätzen"
            )
        }
    }

    func testCanonicalAnswersAreAccepted() {
        for rule in content.grammarRules {
            for exercise in practice.allExercises(for: rule) {
                guard case .textInput(let input) = exercise.kind else { continue }
                XCTAssertNotEqual(
                    input.check(input.answer), AnswerChecker.Result.wrong,
                    "\(exercise.id): Musterlösung «\(input.answer)» wird nicht akzeptiert"
                )
            }
        }
    }

    func testExamplesBecomeWordOrderExercises() throws {
        // Die Beispielsätze der Regel tauchen als Satzbau-Übungen auf.
        let rule = try XCTUnwrap(content.grammarByID["g_lequel"])
        let wordOrders = practice.allExercises(for: rule).compactMap { exercise -> WordOrderExercise? in
            guard case .wordOrder(let order) = exercise.kind else { return nil }
            return order
        }
        let sentences = Set(wordOrders.map { $0.tokens.joined(separator: " ") })
        for example in rule.examples where example.fr.split(separator: " ").count >= 3 {
            XCTAssertTrue(sentences.contains(example.fr), "Beispiel «\(example.fr)» fehlt als Übung")
        }
    }

    func testMixedSessionHasNoDuplicatesAndRespectsLimit() {
        let session = practice.session(rules: content.grammarRules, count: 10)
        XCTAssertEqual(session.count, 10)
        XCTAssertEqual(Set(session.map(\.ref)).count, 10, "Duplikate in der Session")
    }

    func testSessionWithNoRulesIsEmpty() {
        XCTAssertTrue(practice.session(rules: []).isEmpty)
    }

    func testOnlyGrammarSpecTypesAreUsed() {
        // Keine Vokabel-Übungen im Grammatik-Training.
        for rule in content.grammarRules.prefix(10) {
            for exercise in practice.allExercises(for: rule) {
                if case .matching = exercise.kind {
                    XCTFail("\(exercise.id): Matching gehört nicht ins Grammatik-Training")
                }
            }
        }
    }

    // MARK: - Nur Bekanntes in der Station

    func testStationOnlyUsesCompletedLessons() throws {
        // Eine Regel, die von mehreren Lektionen behandelt wird.
        let rule = try XCTUnwrap(content.grammarRules.first { content.lessons(covering: $0.id).count >= 2 })
        let lessons = content.lessons(covering: rule.id)
        let first = try XCTUnwrap(lessons.first)
        let later = Set(lessons.dropFirst().map(\.id))

        let early = practice.allExercises(for: rule, completedLessons: [first.id])
        XCTAssertFalse(early.contains { later.contains($0.ref.lessonID) },
                       "\(rule.id): Übungen aus noch nicht geschafften Lektionen in der Station")
        XCTAssertGreaterThan(early.count, 0)
        XCTAssertGreaterThanOrEqual(
            practice.allExercises(for: rule, completedLessons: Set(lessons.map(\.id))).count,
            early.count
        )
    }

    // MARK: - Überarbeitete Regeln: Station nur aus der Bank

    /// Kopie einer Regel mit gegliederter Erklärung (= überarbeitet) und optionalem Öffnungspunkt.
    private func reworked(_ rule: GrammarRule, opensAfter: String? = nil) -> GrammarRule {
        GrammarRule(
            id: rule.id, title: rule.title, level: rule.level, explanation: rule.explanation,
            examples: rule.examples, typicalMistake: rule.typicalMistake, verbTables: rule.verbTables,
            sections: [GrammarSection(title: "Die Formen", text: nil,
                                      table: GrammarTable(headers: nil, rows: [["je", "ich"]]), examples: nil)],
            opensAfter: opensAfter
        )
    }

    func testReworkedRuleUsesOnlyItsBank() throws {
        let rule = try XCTUnwrap(content.grammarByID["g_pronouns"])
        let bankCount = content.practiceExercises(for: rule.id).count
        XCTAssertGreaterThan(bankCount, 0)

        let exercises = practice.allExercises(for: reworked(rule))
        XCTAssertEqual(exercises.count, bankCount, "Nur die Bank, keine Lektionskopien oder Beispielsätze")
        // Keine Kopien aus „Je m'appelle …“ (dort: Comment, Enchantée, toi = Vokabelfragen).
        XCTAssertTrue(exercises.allSatisfy { $0.ref.lessonID.hasPrefix(GrammarPractice.practiceRefPrefix) })
    }

    func testRuleWithoutSectionsKeepsLegacyStation() throws {
        // Eine noch nicht überarbeitete Regel mit Bank und verknüpfter Lektion.
        let rule = try XCTUnwrap(content.grammarRules.first {
            !GrammarPractice.usesBankOnly($0) && !content.practiceExercises(for: $0.id).isEmpty
                && !content.lessons(covering: $0.id).isEmpty
        })
        let exercises = practice.allExercises(for: rule)
        XCTAssertTrue(exercises.contains { !$0.ref.lessonID.hasPrefix(GrammarPractice.practiceRefPrefix) },
                      "Nicht überarbeitete Regeln behalten Lektionsaufgaben + Beispielsätze")
        XCTAssertGreaterThan(exercises.count, content.practiceExercises(for: rule.id).count)
    }

    func testOpeningLessonPrefersOpensAfter() throws {
        let rule = try XCTUnwrap(content.grammarByID["g_pronouns"])
        let first = try XCTUnwrap(content.lessons(covering: rule.id).first)
        XCTAssertEqual(content.openingLesson(for: rule)?.id, rule.opensAfter ?? first.id)
        let later = try XCTUnwrap(content.lesson(after: first))
        XCTAssertEqual(content.openingLesson(for: reworked(rule, opensAfter: later.id))?.id, later.id)
    }

    /// Jede überarbeitete Station füllt schon beim Öffnen eine volle Runde — mit dem
    /// Wortschatz-Stand genau dieses Moments.
    func testReworkedStationsFillARoundWhenTheyOpen() throws {
        for rule in content.grammarRules where GrammarPractice.usesBankOnly(rule) {
            let opening = try XCTUnwrap(content.openingLesson(for: rule), "\(rule.id): keine Öffnungs-Lektion")
            let index = try XCTUnwrap(content.orderedLessons.firstIndex { $0.id == opening.id })
            let known = Set(content.orderedLessons.prefix(index + 1).map(\.id))
            let count = practice.allExercises(for: rule, completedLessons: known).count
            XCTAssertGreaterThanOrEqual(count, GrammarMastery.sessionSize,
                                        "\(rule.id): nur \(count) Aufgaben beim Öffnen nach \(opening.id)")
        }
    }

    func testBankExerciseWaitsForItsLesson() throws {
        let rule = try XCTUnwrap(content.grammarRules.first)
        let lesson = try XCTUnwrap(content.orderedLessons.last)
        let gated = ExerciseSpec(type: .cloze, text: "Je ___ là.", answer: "suis", afterLesson: lesson.id)
        let open = ExerciseSpec(type: .cloze, text: "Tu ___ là.", answer: "es")
        let custom = GrammarPractice(content: content, bank: [rule.id: [gated, open]])
        let bankIDs = { (exercises: [RuntimeExercise]) in
            Set(exercises.filter { $0.ref.lessonID.hasPrefix(GrammarPractice.practiceRefPrefix) }.map(\.ref.exerciseIndex))
        }

        XCTAssertEqual(bankIDs(custom.allExercises(for: rule, completedLessons: [])), [1])
        XCTAssertEqual(bankIDs(custom.allExercises(for: rule, completedLessons: [lesson.id])), [0, 1])
        XCTAssertEqual(bankIDs(custom.allExercises(for: rule)), [0, 1], "Ohne Fortschritt-Filter: alles")
    }
}
