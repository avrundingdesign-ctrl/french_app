import XCTest
import SwiftData
@testable import FrenchApp

/// Ablauf einer Lektion: falsche Übungen kommen am Ende nochmal, davor wärmen
/// alte Wörter aus dem Vokabeltraining auf.
@MainActor
final class LessonFlowTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var content: ContentStore!
    /// Fester Zeitpunkt, mittags.
    private var day0: Date!

    override func setUpWithError() throws {
        let schema = Schema([
            ReviewState.self, ReviewLogEntry.self, LessonProgress.self,
            MistakeRecord.self, UserSettings.self,
            ExamAttempt.self, EarnedCertificate.self, ChallengeProgress.self, GrammarProgress.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: config)
        context = ModelContext(container)
        content = try ContentStore(bundle: Bundle(for: ContentStore.self))
        day0 = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 4, hour: 12)))
    }

    // MARK: - Hilfen

    private var firstLesson: CourseLesson { content.orderedLessons[0] }
    private var secondLesson: CourseLesson { content.orderedLessons[1] }

    private func day(_ offset: Int) throws -> Date {
        try XCTUnwrap(Calendar.current.date(byAdding: .day, value: offset, to: day0))
    }

    private func outcome(for exercise: RuntimeExercise, correct: Bool) -> AnswerOutcome {
        guard correct else { return AnswerOutcome(correct: false, userAnswer: "xxx") }
        switch exercise.kind {
        case .multipleChoice(let mc):
            return AnswerOutcome(correct: true, userAnswer: mc.correctAnswer)
        case .textInput(let input):
            return AnswerOutcome(correct: true, userAnswer: input.answer)
        case .matching, .wordOrder, .vocabCard, .scene, .tip, .speak, .roleplay:
            return AnswerOutcome(correct: true)
        }
    }

    /// Beantwortet den laufenden Schritt und geht weiter.
    private func answer(_ session: LessonSession, correct: Bool) {
        guard let exercise = session.current else { return XCTFail("Kein laufender Schritt") }
        session.record(outcome(for: exercise, correct: correct))
        session.advance(context: context, now: day0)
    }

    /// Spielt die Sitzung zu Ende. Die Schrittgrenze fängt endlose Wiederholungen ab.
    private func play(_ session: LessonSession, correct: (SessionStep) -> Bool) {
        var played = 0
        while session.phase == .active, let step = session.currentStep, played < 500 {
            answer(session, correct: correct(step))
            played += 1
        }
        XCTAssertEqual(session.phase, .finished, "Die Sitzung muss enden")
    }

    private func firstScored(_ session: LessonSession) throws -> RuntimeExercise {
        try XCTUnwrap(session.exercises.first { $0.kind.isScored })
    }

    private func mistakeRecords() throws -> [MistakeRecord] {
        try context.fetch(FetchDescriptor<MistakeRecord>())
    }

    /// Nimmt die neuen Wörter von Lektion 1 ins Training auf.
    private func enrollFirstLesson() -> [ReviewState] {
        SRSService.enroll(vocabIDs: firstLesson.newVocab, context: context, now: day0)
        return SRSService.fetchStates(context: context)
    }

    private func warmUp(
        for lesson: CourseLesson,
        states: [ReviewState],
        content store: ContentStore? = nil,
        now: Date? = nil
    ) -> [RuntimeExercise] {
        WarmUp.exercises(
            for: lesson,
            states: states,
            settings: UserSettings(),
            content: store ?? content,
            now: now ?? day0
        )
    }

    private func warmedUpSession() -> LessonSession {
        let states = enrollFirstLesson()
        return LessonSession(
            mode: .lesson(secondLesson),
            content: content,
            warmUp: warmUp(for: secondLesson, states: states)
        )
    }

    private func state(for exercise: RuntimeExercise) throws -> ReviewState {
        let vocabID = try XCTUnwrap(exercise.vocabID)
        return try XCTUnwrap(SRSService.fetchStates(context: context).first { $0.vocabID == vocabID })
    }

    // MARK: - Fehler nochmal

    func testWrongExerciseReturnsOnceAtTheEnd() throws {
        let session = LessonSession(mode: .lesson(firstLesson), content: content)
        let target = try firstScored(session)
        let scored = session.exercises.filter(\.kind.isScored).count
        var seen: [SessionStep.Role] = []

        play(session) { step in
            guard step.exercise.ref == target.ref else { return true }
            seen.append(step.role)
            return step.role != .lesson
        }

        XCTAssertEqual(seen, [.lesson, .retry(1)], "Genau eine Wiederholung derselben Übung")
        XCTAssertEqual(session.steps.last?.role, .retry(1), "Die Wiederholung steht am Ende")
        XCTAssertEqual(session.steps.last?.exercise.ref, target.ref)
        XCTAssertEqual(session.steps.count, session.exercises.count + 1)
        XCTAssertEqual(session.summary.total, scored)
        XCTAssertEqual(session.summary.mistakes, 1)
        XCTAssertEqual(session.summary.correctCount, scored - 1, "Die richtige Wiederholung zählt nicht")
        XCTAssertEqual(try mistakeRecords().count, 1)
    }

    func testAllWrongRepeatsEveryExerciseExactlyTwice() throws {
        let session = LessonSession(mode: .lesson(firstLesson), content: content)
        let scored = session.exercises.filter(\.kind.isScored)
        var appearances: [ExerciseRef: Int] = [:]

        play(session) { step in
            if step.exercise.kind.isScored { appearances[step.exercise.ref, default: 0] += 1 }
            return false
        }

        XCTAssertEqual(LessonSession.maxRetries, 2)
        for exercise in scored {
            XCTAssertEqual(appearances[exercise.ref], 3, "\(exercise.id): einmal plus zwei Wiederholungen")
        }
        XCTAssertEqual(session.steps.count, session.exercises.count + 2 * scored.count)
        XCTAssertEqual(session.summary.total, scored.count)
        XCTAssertEqual(session.summary.mistakes, scored.count)

        let records = try mistakeRecords()
        XCTAssertEqual(records.count, scored.count, "Je Übung genau ein Eintrag")
        let refs = records.map {
            ExerciseRef(lessonID: $0.lessonID, exerciseIndex: $0.exerciseIndex, subIndex: $0.subIndex)
        }
        XCTAssertEqual(Set(refs), Set(scored.map(\.ref)))
    }

    func testFeedbackAnnouncesRetryOnlyWhileRetriesRemain() throws {
        let session = LessonSession(mode: .lesson(firstLesson), content: content)
        let target = try firstScored(session)
        var wrong: [Bool] = []
        var played = 0

        while session.phase == .active, let step = session.currentStep, played < 500 {
            played += 1
            let isTarget = step.exercise.ref == target.ref
            session.record(outcome(for: step.exercise, correct: !isTarget))
            if let feedback = session.feedback {
                if isTarget {
                    wrong.append(feedback.comesBack)
                } else {
                    XCTAssertFalse(feedback.comesBack, "\(step.id): richtig kommt nicht wieder")
                }
            }
            session.advance(context: context, now: day0)
        }

        XCTAssertEqual(wrong, [true, true, false], "Nach der 2. Wiederholung ist Schluss")
    }

    func testWrongLastExerciseReturnsImmediatelyWithNewStepID() throws {
        let session = LessonSession(mode: .lesson(firstLesson), content: content)
        var played = 0
        while session.index < session.steps.count - 1, played < 500 {
            answer(session, correct: true)
            played += 1
        }
        let last = try XCTUnwrap(session.currentStep)
        XCTAssertTrue(last.exercise.kind.isScored, "Die letzte Übung wird bewertet")

        answer(session, correct: false)

        XCTAssertEqual(session.phase, .active)
        let again = try XCTUnwrap(session.currentStep)
        XCTAssertEqual(again.exercise.ref, last.exercise.ref)
        XCTAssertEqual(again.role, .retry(1))
        XCTAssertNotEqual(again.id, last.id, "Sonst behielte die Ansicht die alte Antwort")
    }

    func testMistakePracticeDoesNotRepeatWrongExercises() throws {
        play(LessonSession(mode: .lesson(firstLesson), content: content)) { _ in false }
        let practice = LessonSession(mode: .mistakes(try mistakeRecords()), content: content)
        XCTAssertFalse(practice.exercises.isEmpty)

        play(practice) { _ in false }

        XCTAssertEqual(practice.steps.count, practice.exercises.count)
    }

    func testCounterKeepsDenominatorAndRestartsForRetries() throws {
        let session = LessonSession(mode: .lesson(firstLesson), content: content)
        let target = try firstScored(session)
        let planned = session.steps.count
        XCTAssertEqual(session.counter, "1/\(planned)")
        var retries = 0
        var played = 0

        while session.phase == .active, let step = session.currentStep, played < 500 {
            played += 1
            if case .retry = step.role {
                retries += 1
                XCTAssertTrue(session.counter.hasPrefix("1/"), "Wiederholung zählt neu: \(session.counter)")
            } else {
                XCTAssertEqual(session.counter, "\(session.index + 1)/\(planned)")
            }
            answer(session, correct: !(step.exercise.ref == target.ref && step.role == .lesson))
        }

        XCTAssertEqual(retries, 1)
    }

    func testProgressGrowsWithEveryAdvance() {
        let session = LessonSession(mode: .lesson(firstLesson), content: content)
        var played = 0

        while session.phase == .active, session.current != nil, played < 500 {
            played += 1
            let before = session.progress
            answer(session, correct: played % 2 == 0)
            XCTAssertGreaterThan(
                session.progress, before,
                "Fortschritt wächst nicht nach Schritt \(played) (\(session.phase == .finished ? "letzter" : "laufend"))"
            )
        }

        XCTAssertEqual(session.phase, .finished)
    }

    // MARK: - Aufwärmen

    func testWarmUpBeforeSecondLessonAsksFourChoiceQuestionsFromFirstLesson() {
        let questions = warmUp(for: secondLesson, states: enrollFirstLesson())

        XCTAssertEqual(questions.count, 4)
        for question in questions {
            XCTAssertTrue(firstLesson.newVocab.contains(question.vocabID ?? ""), "\(question.id): nicht aus Lektion 1")
            guard case .multipleChoice = question.kind else {
                XCTFail("\(question.id): beim ersten Mal zum Auswählen")
                continue
            }
        }
    }

    func testWarmUpNeverAsksWordsTheLessonIntroduces() throws {
        for state in enrollFirstLesson() {
            SRSService.apply(grade: .good, to: state, context: context, now: day0)
        }
        let states = SRSService.fetchStates(context: context)
        let later = try day(2)
        XCTAssertTrue(states.allSatisfy { $0.isDue(at: later) })

        XCTAssertTrue(warmUp(for: firstLesson, states: states, now: later).isEmpty)
    }

    func testWarmUpAsksDueWordsBeforeNewOnes() throws {
        let states = enrollFirstLesson()
        let dueIDs = Set(firstLesson.newVocab.suffix(2))
        for state in states where dueIDs.contains(state.vocabID) {
            SRSService.apply(grade: .good, to: state, context: context, now: day0)
        }

        let questions = warmUp(for: secondLesson, states: states, now: try day(2))

        XCTAssertEqual(questions.count, 4)
        XCTAssertEqual(Set(questions.prefix(2).compactMap(\.vocabID)), dueIDs)
    }

    func testWarmUpTypesKnownWordsAndAcceptsSolution() throws {
        let states = enrollFirstLesson()
        let vocabID = firstLesson.newVocab[0]
        let trained = try XCTUnwrap(states.first { $0.vocabID == vocabID })
        SRSService.apply(grade: .good, to: trained, context: context, now: day0)
        XCTAssertGreaterThanOrEqual(trained.repetitions, 1)

        let questions = warmUp(for: secondLesson, states: states, now: try day(2))

        let question = try XCTUnwrap(questions.first { $0.vocabID == vocabID })
        guard case .textInput(let input) = question.kind else {
            return XCTFail("Ein bekanntes Wort wird getippt")
        }
        XCTAssertNotEqual(input.check(input.answer), .wrong, "Musterlösung «\(input.answer)» abgelehnt")
    }

    func testWarmUpDistractorsComeOnlyFromTrainedWords() {
        let states = enrollFirstLesson()
        XCTAssertEqual(states.count, firstLesson.newVocab.count)
        XCTAssertGreaterThanOrEqual(states.count, 8)
        let known = Set(firstLesson.newVocab.compactMap { content.vocab($0)?.de })

        // Mehrfach, weil die Auswahl gemischt wird.
        for _ in 0..<20 {
            for question in warmUp(for: secondLesson, states: states) {
                guard case .multipleChoice(let mc) = question.kind else {
                    XCTFail("\(question.id): keine Auswahlfrage")
                    continue
                }
                let foreign = mc.options.filter { !known.contains($0) }
                XCTAssertTrue(foreign.isEmpty, "\(question.id): fremde Antworten \(foreign)")
            }
        }
    }

    func testCorrectWarmUpAnswerCountsOnlyInTraining() throws {
        let session = warmedUpSession()
        let step = try XCTUnwrap(session.currentStep)
        XCTAssertEqual(step.role, .warmUp)
        XCTAssertEqual(try state(for: step.exercise).repetitions, 0)
        let scored = session.exercises.filter(\.kind.isScored).count

        answer(session, correct: true)

        XCTAssertEqual(try state(for: step.exercise).repetitions, 1)
        let log = try context.fetch(FetchDescriptor<ReviewLogEntry>())
        XCTAssertEqual(log.map(\.vocabID), [try XCTUnwrap(step.exercise.vocabID)])

        play(session) { _ in true }
        XCTAssertEqual(session.summary.total, scored)
        XCTAssertEqual(try mistakeRecords().count, 0)
    }

    func testWrongWarmUpAnswerGradesAgainAndDoesNotReturn() throws {
        let session = warmedUpSession()
        let step = try XCTUnwrap(session.currentStep)
        XCTAssertEqual(step.role, .warmUp)
        let scored = session.exercises.filter(\.kind.isScored).count
        let planned = session.steps.count

        answer(session, correct: false)

        let log = try context.fetch(FetchDescriptor<ReviewLogEntry>())
        XCTAssertEqual(log.map(\.grade), [2])
        XCTAssertEqual(session.steps.count, planned, "Aufwärmfragen kommen nicht wieder")

        play(session) { _ in true }
        XCTAssertEqual(session.steps.count, planned)
        XCTAssertEqual(session.summary.total, scored)
        XCTAssertEqual(session.summary.mistakes, 0)
        XCTAssertEqual(try mistakeRecords().count, 0)
    }

    func testEmptyTrainingPoolSkipsWarmUp() throws {
        let questions = warmUp(for: secondLesson, states: [])
        XCTAssertTrue(questions.isEmpty)

        let session = LessonSession(mode: .lesson(secondLesson), content: content, warmUp: questions)

        XCTAssertEqual(session.currentStep?.role, .lesson)
        XCTAssertEqual(session.current?.id, session.exercises.first?.id)
    }

    func testGermanCourseWarmUpIgnoresFrenchCards() throws {
        let german = try ContentStore(bundle: Bundle(for: ContentStore.self), direction: .german)
        let lesson = german.orderedLessons[1]
        let french = enrollFirstLesson()
        XCTAssertTrue(warmUp(for: lesson, states: french, content: german).isEmpty)

        // Eine eigene Karte daneben: Nur sie wird abgefragt.
        let own = german.orderedLessons[0].newVocab[0]
        SRSService.enroll(vocabIDs: [german.srsID(for: own)], context: context, now: day0)
        let mixed = SRSService.fetchStates(context: context)

        let questions = warmUp(for: lesson, states: mixed, content: german)

        XCTAssertEqual(questions.compactMap(\.vocabID), [own])
    }

    func testTypedFormsCoverVariantsAndSkipPatterns() {
        XCTAssertEqual(WarmUp.typedForms(of: "fatigué(e)"), ["fatigué", "fatiguée"])
        XCTAssertEqual(WarmUp.typedForms(of: "quel(le)"), ["quel", "quelle"])
        XCTAssertEqual(WarmUp.typedForms(of: "vieux / vieille"), ["vieux", "vieille"])
        XCTAssertEqual(WarmUp.typedForms(of: "rêver (de)"), ["rêver", "rêver de"])
        XCTAssertEqual(WarmUp.typedForms(of: "ne … pas"), [])
        XCTAssertEqual(WarmUp.typedForms(of: "venir de + Infinitiv"), [])
        XCTAssertEqual(WarmUp.typedForms(of: "le chien"), ["le chien"])
    }

    func testWarmUpGradeReflectsAnswerQuality() {
        XCTAssertEqual(WarmUp.grade(for: AnswerOutcome(correct: true)), .good)
        XCTAssertEqual(WarmUp.grade(for: AnswerOutcome(correct: true, accentHint: true)), .hard)
        XCTAssertEqual(WarmUp.grade(for: AnswerOutcome(correct: false)), .again)
    }

    func testEveryLessonWordBuildsATypedReviewThatAcceptsAllForms() throws {
        for direction in CourseDirection.allCases {
            let store = try ContentStore(bundle: Bundle(for: ContentStore.self), direction: direction)
            let factory = ExerciseFactory(content: store)
            let words = store.orderedLessons.flatMap(\.newVocab)
            XCTAssertFalse(words.isEmpty)

            for (index, vocabID) in words.enumerated() {
                let ref = ExerciseRef(lessonID: "test", exerciseIndex: index, subIndex: 0)
                guard let exercise = factory.reviewExercise(vocabID: vocabID, known: words, typed: true, ref: ref) else {
                    XCTFail("\(direction.rawValue) \(vocabID): keine Übung")
                    continue
                }
                guard case .textInput(let input) = exercise.kind else { continue }
                let item = try XCTUnwrap(store.vocab(vocabID))
                for form in WarmUp.typedForms(of: store.pair.target(item)) {
                    XCTAssertNotEqual(input.check(form), .wrong, "\(direction.rawValue) \(vocabID): «\(form)» abgelehnt")
                }
            }
        }
    }
}
