import XCTest
import SwiftData
@testable import FrenchApp

/// Vorstellkarten: Jedes neue Lektionswort wird einmal gezeigt, bevor es zum
/// ersten Mal abgefragt wird — ohne Bewertung und ohne die gespeicherten
/// Referenzen von „Fehler üben“ zu verschieben.
@MainActor
final class VocabPresentationTests: XCTestCase {
    private var french: ContentStore!
    private var german: ContentStore!

    override func setUpWithError() throws {
        french = try ContentStore(bundle: Bundle(for: ContentStore.self), direction: .french)
        german = try ContentStore(bundle: Bundle(for: ContentStore.self), direction: .german)
    }

    /// Der Deutschkurs überschreibt Kartentexte, der Französischkurs bleibt unberührt.
    func testGermanCourseOverridesCardTexts() throws {
        let shared = VocabItem(
            id: "v_moi", fr: "moi", de: "ich (betont)", pos: .pronoun, gender: nil,
            note: "Hinweis zum Französischen", exampleFR: "Moi, je m'appelle Léa.", exampleDE: "Ich heiße Léa."
        )
        let plain = shared.forGermanCourse(nil)
        XCTAssertEqual(plain.de, "ich (betont)")
        XCTAssertNil(plain.note, "Hinweise der geteilten Liste erklären Französisch")

        let changed = shared.forGermanCourse(
            VocabOverride(fr: nil, de: "ich", note: nil, exampleFR: "Moi aussi !", exampleDE: "Ich auch!")
        )
        XCTAssertEqual(changed.id, "v_moi")
        XCTAssertEqual(changed.fr, "moi")
        XCTAssertEqual(changed.de, "ich")
        XCTAssertEqual(changed.exampleDE, "Ich auch!")

        XCTAssertEqual(french.vocabulary.map(\.id), german.vocabulary.map(\.id))
        XCTAssertEqual(french.vocabByID["v_moi"]?.de, "ich (betont)")
    }

    /// Vokabel einer Wortkarte (nil für Tabellenkarten und bewertete Übungen).
    private func cardVocab(_ exercise: RuntimeExercise) -> String? {
        guard case .vocabCard(let card) = exercise.kind, card.forms.isEmpty else { return nil }
        return exercise.vocabID
    }

    private func isVocabCard(_ exercise: RuntimeExercise) -> Bool {
        if case .vocabCard = exercise.kind { return true }
        return false
    }

    private func isScene(_ exercise: RuntimeExercise) -> Bool {
        if case .scene = exercise.kind { return true }
        return false
    }

    private func isTip(_ exercise: RuntimeExercise) -> Bool {
        if case .tip = exercise.kind { return true }
        return false
    }

    private func tableCard(_ exercise: RuntimeExercise) -> VocabCard? {
        guard case .vocabCard(let card) = exercise.kind, !card.forms.isEmpty else { return nil }
        return card
    }

    /// Wörter, die eine Kartengruppe der Lektion abfragt (wie die Factory sie liest).
    private func queriedWords(_ lesson: CourseLesson) -> [(word: String, index: Int)] {
        var seen = Set<String>()
        var result: [(String, Int)] = []
        for (index, spec) in lesson.exercises.enumerated() where spec.type.introducesVocab {
            for id in spec.vocab ?? Array(lesson.newVocab.prefix(6))
            where lesson.newVocab.contains(id) && !seen.contains(id) {
                seen.insert(id)
                result.append((id, index))
            }
        }
        return result
    }

    func testEveryQueriedNewWordIsPresentedOnceBeforeItsGroup() {
        for content in [french!, german!] {
            let factory = ExerciseFactory(content: content)
            for lesson in content.orderedLessons {
                let exercises = factory.exercises(for: lesson)
                let cards = exercises.compactMap(cardVocab)
                XCTAssertEqual(cards.count, Set(cards).count, "\(lesson.id): Wort doppelt vorgestellt")

                for (word, groupIndex) in queriedWords(lesson) where content.vocab(word) != nil {
                    guard let cardPosition = exercises.firstIndex(where: { cardVocab($0) == word }) else {
                        XCTFail("\(lesson.id): \(word) wird abgefragt, aber nie vorgestellt")
                        continue
                    }
                    XCTAssertEqual(exercises[cardPosition].ref.exerciseIndex, groupIndex, "\(lesson.id) \(word)")
                    // Die Karte steht vor jeder bewerteten Übung ihrer Gruppe.
                    let firstQuery = exercises.firstIndex {
                        $0.kind.isScored && $0.ref.exerciseIndex == groupIndex
                    }
                    if let firstQuery {
                        XCTAssertLessThan(cardPosition, firstQuery, "\(lesson.id) \(word): Karte nach der Abfrage")
                    }
                }
                for exercise in exercises where isVocabCard(exercise) && tableCard(exercise) == nil {
                    XCTAssertTrue(lesson.newVocab.contains(exercise.vocabID ?? ""), "\(exercise.id): kein Lektionswort")
                }
            }
        }
    }

    /// Vor der ersten Konjugation eines Verbs in einer Zeit (im ganzen Kurs) steht
    /// genau eine Tabellenkarte mit allen Formen — die gesuchte Form ist dabei.
    func testEveryNewConjugationShowsItsTableFirst() {
        for content in [french!, german!] {
            let factory = ExerciseFactory(content: content)
            var conjugated = Set<String>()
            var tables = 0
            for lesson in content.orderedLessons {
                let exercises = factory.exercises(for: lesson)
                var expected = Set<Int>()
                for (index, spec) in lesson.exercises.enumerated() {
                    guard let key = factory.conjugationKey(spec), !conjugated.contains(key) else { continue }
                    conjugated.insert(key)
                    if exercises.contains(where: { $0.kind.isScored && $0.ref.exerciseIndex == index }) {
                        expected.insert(index)
                    }
                }
                for (position, exercise) in exercises.enumerated() {
                    guard let card = tableCard(exercise) else { continue }
                    tables += 1
                    let index = exercise.ref.exerciseIndex
                    XCTAssertTrue(expected.remove(index) != nil, "\(lesson.id) #\(index): Tabelle ohne neue Konjugation")
                    XCTAssertGreaterThanOrEqual(card.forms.count, 3, "\(lesson.id) #\(index)")
                    // Direkt danach kommt die Konjugation, und ihre Lösung steht in der Tabelle.
                    guard exercises.indices.contains(position + 1),
                          case .textInput(let input) = exercises[position + 1].kind
                    else { XCTFail("\(lesson.id) #\(index): nach der Tabelle keine Konjugation"); continue }
                    // „sont venu(e)s“ in der Tabelle deckt die Lösung „sont venus“ ab.
                    let shown = card.forms.map {
                        $0.form.replacingOccurrences(of: "(e)", with: "").replacingOccurrences(of: "(s)", with: "")
                    }
                    XCTAssertTrue(
                        shown.contains { input.answer.hasPrefix($0) || $0.hasPrefix(input.answer) },
                        "\(lesson.id) #\(index): \(input.answer) fehlt in der Tabelle"
                    )
                }
                XCTAssertTrue(expected.isEmpty, "\(lesson.id): ohne Tabelle konjugiert: \(expected.sorted())")
            }
            // Nur gegen Leerlauf: Umgebaute Einheiten konjugieren nicht mehr, die Zahl sinkt
            // mit jedem Umbau (DE nach A1: 37). Die Prüfung je Verb steht oben.
            XCTAssertGreaterThan(tables, 20)
        }
    }

    /// Umgebaute Einheiten konjugieren nicht: Die Tabellen gehören in die Station.
    func testRebuiltUnitsLeaveConjugationToTheStations() throws {
        let lessons = french.orderedLessons.filter { $0.kind != nil }
        XCTAssertEqual(lessons.prefix(5).map(\.id), ["a1_u1_l1", "a1_u1_l2", "a1_u1_l3", "a1_u1_l4", "a1_u1_treff"])
        let factory = ExerciseFactory(content: french)
        for lesson in lessons {
            XCTAssertFalse(lesson.exercises.contains { $0.type == .conjugation }, lesson.id)
            XCTAssertFalse(factory.exercises(for: lesson).contains { tableCard($0) != nil }, lesson.id)
        }
    }

    func testEtreTableShowsAllForms() throws {
        let lesson = UnitFixtures.lesson("t_l1", exercises: [
            ExerciseSpec(type: .conjugation, verb: "être", person: 0, tense: "present"),
        ])
        let exercises = ExerciseFactory(content: try UnitFixtures.store([lesson])).exercises(for: lesson)
        XCTAssertEqual(exercises.count, 2, "erst die Tabelle, dann die Aufgabe")
        let card = try XCTUnwrap(exercises.first.flatMap(tableCard))
        XCTAssertEqual(card.word, "être")
        XCTAssertEqual(card.forms.map(\.form), ["suis", "es", "est", "sommes", "êtes", "sont"])
        XCTAssertEqual(card.forms.first?.audio?.text, "je suis")
        XCTAssertEqual(card.forms[2].audio?.text, "il est")
    }

    /// „Fehler üben“ speichert lessonID + exerciseIndex + subIndex. Die Karten dürfen
    /// diese Nummern nicht verschieben: Jede bewertete Übung baut sich über ihren Ref
    /// genau so wieder auf.
    func testScoredReferencesStillRebuildTheSameExercise() {
        for content in [french!, german!] {
            let factory = ExerciseFactory(content: content)
            for lesson in content.orderedLessons {
                for exercise in factory.exercises(for: lesson) {
                    if !exercise.kind.isScored {
                        XCTAssertGreaterThanOrEqual(exercise.ref.subIndex, ExerciseRef.vocabCardSubIndexBase)
                        continue
                    }
                    XCTAssertLessThan(exercise.ref.subIndex, ExerciseRef.vocabCardSubIndexBase, exercise.id)
                    let rebuilt = factory.exercise(for: exercise.ref)
                    XCTAssertEqual(rebuilt?.id, exercise.id)
                    XCTAssertEqual(rebuilt?.promptSummary, exercise.promptSummary, exercise.id)
                    XCTAssertEqual(rebuilt?.answerSummary, exercise.answerSummary, exercise.id)
                }
            }
        }
    }

    func testCardsDoNotCountInTheScore() throws {
        let schema = Schema([
            ReviewState.self, ReviewLogEntry.self, LessonProgress.self,
            MistakeRecord.self, UserSettings.self,
            ExamAttempt.self, EarnedCertificate.self, ChallengeProgress.self, GrammarProgress.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let context = ModelContext(try ModelContainer(for: schema, configurations: config))

        let lesson = french.orderedLessons[0]
        let session = LessonSession(mode: .lesson(lesson), content: french)
        XCTAssertTrue(isScene(try XCTUnwrap(session.current)), "Lektion 1 beginnt mit der Szene")
        XCTAssertTrue(session.exercises.contains(where: isVocabCard))
        XCTAssertTrue(session.exercises.contains(where: isTip))

        while session.phase == .active, let exercise = session.current {
            if exercise.kind.isScored {
                session.record(AnswerOutcome(correct: true))
            } else {
                // Karte, Szene und Hinweis nehmen keine Antwort an.
                session.record(AnswerOutcome(correct: false))
                XCTAssertNil(session.feedback, exercise.id)
            }
            session.advance(context: context)
        }
        let scored = session.exercises.filter(\.kind.isScored).count
        XCTAssertEqual(session.summary.total, scored)
        XCTAssertEqual(session.summary.score, 1.0, accuracy: 0.001)
        XCTAssertTrue(try context.fetch(FetchDescriptor<MistakeRecord>()).isEmpty)
    }

    /// Beim Wiederholen lassen sich Karten und Hinweise überspringen: Es bleiben genau
    /// die bewerteten Übungen, in derselben Reihenfolge und mit denselben Refs, dazu
    /// die Szenen, weil sich Fragen auf sie beziehen.
    func testSkippingCardsKeepsExactlyTheScoredExercises() {
        for content in [french!, german!] {
            let factory = ExerciseFactory(content: content)
            for lesson in content.orderedLessons {
                let withCards = factory.exercises(for: lesson)
                let withoutCards = factory.exercises(for: lesson, presentingVocab: false)
                XCTAssertTrue(
                    withoutCards.allSatisfy { $0.kind.isScored || isScene($0) },
                    "\(lesson.id): Karte trotz Überspringen"
                )
                XCTAssertEqual(
                    withoutCards.map(\.ref),
                    withCards.filter { $0.kind.isScored || isScene($0) }.map(\.ref),
                    "\(lesson.id): bewertete Übungen oder Szenen weichen ab"
                )
                XCTAssertEqual(
                    factory.presentsVocab(lesson),
                    withCards.contains { isVocabCard($0) || isTip($0) },
                    "\(lesson.id): presentsVocab passt nicht zu den Karten"
                )
            }
        }
    }

    func testRepeatWithoutCardsScoresLikeWithCards() throws {
        let schema = Schema([
            ReviewState.self, ReviewLogEntry.self, LessonProgress.self,
            MistakeRecord.self, UserSettings.self,
            ExamAttempt.self, EarnedCertificate.self, ChallengeProgress.self, GrammarProgress.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let context = ModelContext(try ModelContainer(for: schema, configurations: config))

        let lesson = french.orderedLessons[0]
        XCTAssertTrue(ExerciseFactory(content: french).presentsVocab(lesson))
        let scored = LessonSession(mode: .lesson(lesson), content: french)
            .exercises.filter(\.kind.isScored).count

        let session = LessonSession(mode: .lesson(lesson), content: french, presentVocab: false)
        XCTAssertEqual(session.exercises.filter(\.kind.isScored).count, scored)
        XCTAssertFalse(session.exercises.contains { isVocabCard($0) || isTip($0) })

        while session.phase == .active, let exercise = session.current {
            if exercise.kind.isScored { session.record(AnswerOutcome(correct: true)) }
            session.advance(context: context)
        }
        XCTAssertEqual(session.summary.total, scored)
        XCTAssertEqual(session.summary.score, 1.0, accuracy: 0.001)
    }
}
