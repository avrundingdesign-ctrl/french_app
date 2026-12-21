import XCTest
import SwiftData
@testable import FrenchApp

/// Die neuen Übungsarten und der Treffpunkt im Ablauf einer Sitzung.
@MainActor
final class LessonSessionTypesTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUpWithError() throws {
        container = try UnitFixtures.container()
        context = ModelContext(container)
    }

    // MARK: - Hilfen

    private func session(_ specs: [ExerciseSpec]) throws -> LessonSession {
        let lesson = UnitFixtures.lesson("t_l1", exercises: specs)
        return LessonSession(mode: .lesson(lesson), content: try UnitFixtures.store([lesson]))
    }

    private func correctOutcome(_ exercise: RuntimeExercise) -> AnswerOutcome {
        switch exercise.kind {
        case .multipleChoice(let mc): return AnswerOutcome(correct: true, userAnswer: mc.correctAnswer)
        case .textInput(let input): return AnswerOutcome(correct: true, userAnswer: input.answer)
        case .roleplay(let turn): return AnswerOutcome(correct: true, userAnswer: turn.correctLine.text)
        default: return AnswerOutcome(correct: true)
        }
    }

    private func answer(_ session: LessonSession, correct: Bool) {
        guard let exercise = session.current else { return XCTFail("Kein laufender Schritt") }
        if exercise.kind.isScored {
            session.record(correct ? correctOutcome(exercise) : AnswerOutcome(correct: false, userAnswer: "xxx"))
        }
        session.advance(context: context)
    }

    /// Spielt die Sitzung zu Ende. Die Schrittgrenze fängt endlose Wiederholungen ab.
    private func play(_ session: LessonSession, correct: (SessionStep) -> Bool = { _ in true }) {
        var played = 0
        while session.phase == .active, let step = session.currentStep, played < 500 {
            answer(session, correct: correct(step))
            played += 1
        }
        XCTAssertEqual(session.phase, .finished, "Die Sitzung muss enden")
    }

    private func mistakes() throws -> [MistakeRecord] {
        try context.fetch(FetchDescriptor<MistakeRecord>())
    }

    // MARK: - Du bist Paul

    /// Ein Fehler im Schritt `wrong`: Banner, weiteres Gespräch, Wiederholung, Protokoll, Üben.
    private func checkRoleplayMistake(at wrong: Int, answer wrongAnswer: String, solution: String) throws {
        let lesson = UnitFixtures.lesson("t_l1", exercises: [UnitFixtures.roleplay])
        let content = try UnitFixtures.store([lesson])
        let session = LessonSession(mode: .lesson(lesson), content: content)
        for _ in 0..<wrong { answer(session, correct: true) }

        session.record(AnswerOutcome(correct: false, userAnswer: wrongAnswer))
        XCTAssertEqual(session.feedback?.correct, false)
        XCTAssertEqual(session.feedback?.correctAnswer, solution)
        XCTAssertEqual(session.feedback?.comesBack, true)
        session.advance(context: context)

        let conversation = try XCTUnwrap(session.current?.context?.conversation).map(\.text)
        XCTAssertTrue(conversation.contains(solution), "\(conversation)")
        XCTAssertFalse(conversation.contains(wrongAnswer), "\(conversation)")

        var seen: [SessionStep.Role] = []
        play(session) { step in
            if step.exercise.ref.subIndex == wrong { seen.append(step.role) }
            return true
        }
        XCTAssertEqual(seen, [.retry(1)])
        XCTAssertEqual(session.steps.last?.exercise.ref.subIndex, wrong)
        XCTAssertEqual(session.summary.total, 3)
        XCTAssertEqual(session.summary.correctCount, 2)

        let records = try mistakes()
        XCTAssertEqual(records.map(\.subIndex), [wrong])
        XCTAssertEqual(records.map(\.correctAnswer), [solution])

        let practice = LessonSession(mode: .mistakes(records), content: content)
        XCTAssertEqual(practice.exercises.map(\.ref.subIndex), [wrong])
        play(practice)
        XCTAssertEqual(practice.summary.correctCount, 1)
        XCTAssertTrue(records.allSatisfy(\.isResolved))
    }

    func testWrongChoiceInRoleplay() throws {
        try checkRoleplayMistake(at: 0, answer: "Au revoir !", solution: "Bonjour, Madame.")
    }

    func testWrongTypedAnswerInRoleplay() throws {
        try checkRoleplayMistake(at: 1, answer: "xxx", solution: "Ça va bien, merci.")
    }

    // MARK: - Sprechen

    private let speak = ExerciseSpec(type: .speak, fr: "Bonjour !", de: "Guten Tag!")

    func testSkippedSpeakingDoesNotCount() throws {
        let session = try session([speak, UnitFixtures.mcSentence("Frage")])
        let planned = session.steps.count

        session.skip(context: context)
        play(session)

        XCTAssertEqual(session.summary.total, 1)
        XCTAssertEqual(session.summary.correctCount, 1)
        XCTAssertEqual(session.summary.mistakes, 0)
        XCTAssertEqual(session.steps.count, planned, "Keine Wiederholung")
        XCTAssertTrue(try mistakes().isEmpty)
    }

    func testPassedSpeakingCountsAsCorrect() throws {
        let session = try session([speak])

        play(session)

        XCTAssertEqual(session.summary.total, 1)
        XCTAssertEqual(session.summary.correctCount, 1)
    }

    func testLessonWithOnlySkippedSpeaking() throws {
        let session = try session([speak])

        session.skip(context: context)

        XCTAssertEqual(session.phase, .finished)
        XCTAssertEqual(session.summary.total, 0)
        XCTAssertEqual(session.summary.score, 0)
        XCTAssertTrue(try mistakes().isEmpty)
    }

    // MARK: - Karten

    func testSceneAndTipDoNotChangeTheTotal() throws {
        let session = try session([
            ExerciseSpec(type: .scene, passage: "Léa : Bonjour !"),
            ExerciseSpec(type: .tip, text: "So grüßt man."),
            UnitFixtures.mcSentence("Frage"),
        ])

        for index in 0..<2 {
            session.record(AnswerOutcome(correct: false, userAnswer: "xxx"))
            XCTAssertNil(session.feedback, "Karte \(index) nimmt keine Antwort an")
            XCTAssertEqual(session.index, index)
            session.advance(context: context)
        }
        play(session)

        XCTAssertEqual(session.summary.total, 1)
        XCTAssertEqual(session.summary.mistakes, 0)
        XCTAssertTrue(try mistakes().isEmpty)
    }

    // MARK: - Treffpunkt

    /// Spielt den Treffpunkt; die ersten `correct` von zehn Fragen stimmen auf Anhieb.
    private func playCheckpoint(correct: Int, content: ContentStore) throws -> LessonSession.Summary {
        let treff = try XCTUnwrap(content.lessonByID[UnitFixtures.treffID])
        let session = LessonSession(mode: .lesson(treff), content: content)
        XCTAssertEqual(session.exercises.count, 10)
        play(session) { step in step.role != .lesson || step.exercise.ref.exerciseIndex < correct }
        return session.summary
    }

    func testFailedCheckpointLeadsNowhere() throws {
        let summary = try playCheckpoint(correct: 6, content: try UnitFixtures.course())

        XCTAssertEqual(summary.checkpointPassed, false)
        XCTAssertNil(summary.nextLessonTitle)
        XCTAssertNil(summary.finishedUnit)
    }

    func testPassedCheckpointFinishesTheUnit() throws {
        let content = try UnitFixtures.course()
        let summary = try playCheckpoint(correct: 7, content: content)

        XCTAssertEqual(summary.checkpointPassed, true)
        XCTAssertEqual(summary.finishedUnit?.id, "a1_u1")
        XCTAssertEqual(summary.nextLessonTitle, content.lessonByID["a1_u2_l1"]?.title)
    }

    func testEarlierPassSurvivesWorseRun() throws {
        let content = try UnitFixtures.course()
        context.insert(LessonProgress(lessonID: UnitFixtures.treffID, bestScore: 0.7))

        let summary = try playCheckpoint(correct: 3, content: content)

        XCTAssertEqual(summary.checkpointPassed, true)
        XCTAssertEqual(summary.finishedUnit?.id, "a1_u1")
    }

    private func playFourthLesson(stations: [String], content: ContentStore) throws -> LessonSession.Summary {
        for progress in UnitFixtures.progress(["a1_u1_l1", "a1_u1_l2", "a1_u1_l3"]) { context.insert(progress) }
        for station in UnitFixtures.stations(stations) { context.insert(station) }
        let session = LessonSession(mode: .lesson(try XCTUnwrap(content.lessonByID["a1_u1_l4"])), content: content)
        play(session)
        return session.summary
    }

    func testFourthLessonNamesMissingStations() throws {
        let summary = try playFourthLesson(stations: ["g_pronouns"], content: try UnitFixtures.course())

        XCTAssertEqual(summary.missingStations.map(\.id).sorted(), ["g_avoir", "g_etre"])
        XCTAssertNil(summary.nextLessonTitle)
        XCTAssertNil(summary.checkpointPassed)
    }

    func testFourthLessonAnnouncesTheCheckpoint() throws {
        let summary = try playFourthLesson(stations: UnitFixtures.stationIDs, content: try UnitFixtures.course())

        XCTAssertTrue(summary.missingStations.isEmpty)
        XCTAssertEqual(summary.nextLessonTitle, "Treffpunkt")
    }
}
