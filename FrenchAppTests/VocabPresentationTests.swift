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

    /// Vokabel einer Wortkarte (nil für Tabellenkarten und bewertete Übungen).
    private func cardVocab(_ exercise: RuntimeExercise) -> String? {
        guard case .vocabCard(let card) = exercise.kind, card.forms.isEmpty else { return nil }
        return exercise.vocabID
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
                for exercise in exercises where !exercise.kind.isScored && tableCard(exercise) == nil {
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
            XCTAssertGreaterThan(tables, 50)
        }
    }

    func testFrenchLessonThreeShowsEtreBeforeAskingForIt() throws {
        let lesson = try XCTUnwrap(french.lessonByID["a1_u1_l3"])
        let exercises = ExerciseFactory(content: french).exercises(for: lesson)
        let tableIndex = try XCTUnwrap(exercises.firstIndex { tableCard($0) != nil })
        let card = try XCTUnwrap(tableCard(exercises[tableIndex]))
        XCTAssertEqual(card.word, "être")
        XCTAssertEqual(card.forms.map(\.form), ["suis", "es", "est", "sommes", "êtes", "sont"])
        XCTAssertEqual(card.forms.first?.audio?.text, "je suis")
        XCTAssertEqual(card.forms[2].audio?.text, "il est")
        // Vor der Tabelle wird keine Form von être getippt.
        let firstTyped = try XCTUnwrap(exercises.firstIndex {
            if case .textInput = $0.kind { return true }
            return false
        })
        XCTAssertLessThan(tableIndex, firstTyped)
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
        let first = try XCTUnwrap(session.current)
        guard case .vocabCard = first.kind else {
            return XCTFail("Lektion 1 beginnt mit einer Vorstellkarte")
        }
        // Eine Karte nimmt keine Antwort an.
        session.record(AnswerOutcome(correct: false))
        XCTAssertNil(session.feedback)

        while session.phase == .active, let exercise = session.current {
            if exercise.kind.isScored {
                session.record(AnswerOutcome(correct: true))
            }
            session.advance(context: context)
        }
        let scored = session.exercises.filter(\.kind.isScored).count
        XCTAssertEqual(session.summary.total, scored)
        XCTAssertEqual(session.summary.score, 1.0, accuracy: 0.001)
        XCTAssertTrue(try context.fetch(FetchDescriptor<MistakeRecord>()).isEmpty)
    }

    /// Beim Wiederholen lassen sich die Karten überspringen: Es bleiben genau die
    /// bewerteten Übungen, in derselben Reihenfolge und mit denselben Refs.
    func testSkippingCardsKeepsExactlyTheScoredExercises() {
        for content in [french!, german!] {
            let factory = ExerciseFactory(content: content)
            for lesson in content.orderedLessons {
                let withCards = factory.exercises(for: lesson)
                let withoutCards = factory.exercises(for: lesson, presentingVocab: false)
                XCTAssertTrue(withoutCards.allSatisfy(\.kind.isScored), "\(lesson.id): Karte trotz Überspringen")
                XCTAssertEqual(
                    withoutCards.map(\.ref),
                    withCards.filter(\.kind.isScored).map(\.ref),
                    "\(lesson.id): bewertete Übungen weichen ab"
                )
                XCTAssertEqual(
                    factory.presentsVocab(lesson),
                    withCards.contains { !$0.kind.isScored },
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
        XCTAssertEqual(session.exercises.count, scored)
        let first = try XCTUnwrap(session.current)
        XCTAssertTrue(first.kind.isScored, "Ohne Karten beginnt Lektion 1 direkt mit einer Abfrage")

        while session.phase == .active, session.current != nil {
            session.record(AnswerOutcome(correct: true))
            session.advance(context: context)
        }
        XCTAssertEqual(session.summary.total, scored)
        XCTAssertEqual(session.summary.score, 1.0, accuracy: 0.001)
    }
}
