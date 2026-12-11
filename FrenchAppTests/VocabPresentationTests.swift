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

    private func cardVocab(_ exercise: RuntimeExercise) -> String? {
        guard case .vocabCard = exercise.kind else { return nil }
        return exercise.vocabID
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
                for exercise in exercises where !exercise.kind.isScored {
                    XCTAssertTrue(lesson.newVocab.contains(exercise.vocabID ?? ""), "\(exercise.id): kein Lektionswort")
                }
            }
        }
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
