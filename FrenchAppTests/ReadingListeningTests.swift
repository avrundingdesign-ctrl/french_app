import XCTest
@testable import FrenchApp

/// Lese- und Höraufgaben in Lektionen (Spec-Typen reading/listening/dictation):
/// Sie werden zu normalen MC-/Freitext-Übungen mit mitreisendem Text bzw. Audio.
final class ReadingListeningTests: XCTestCase {
    private var french: ContentStore!
    private var german: ContentStore!

    override func setUpWithError() throws {
        french = try ContentStore(bundle: Bundle(for: ContentStore.self), direction: .french)
        german = try ContentStore(bundle: Bundle(for: ContentStore.self), direction: .german)
    }

    private func contextSpecs(in content: ContentStore) -> [(lesson: CourseLesson, index: Int, spec: ExerciseSpec)] {
        content.orderedLessons.flatMap { lesson in
            lesson.exercises.enumerated()
                .filter { [.reading, .listening, .dictation].contains($0.element.type) }
                .map { (lesson, $0.offset, $0.element) }
        }
    }

    private func built(_ content: ContentStore, lesson: CourseLesson, index: Int) -> [RuntimeExercise] {
        ExerciseFactory(content: content).exercises(for: lesson).filter { $0.ref.exerciseIndex == index }
    }

    func testBothCoursesContainReadingAndListening() {
        for content in [french!, german!] {
            let types = Set(contextSpecs(in: content).map(\.spec.type))
            XCTAssertTrue(types.contains(.reading), "\(content.direction): keine Leseaufgabe")
            XCTAssertTrue(types.contains(.listening), "\(content.direction): keine Höraufgabe")
        }
    }

    func testEveryQuestionBuildsWithItsContext() {
        for content in [french!, german!] {
            for (lesson, index, spec) in contextSpecs(in: content) {
                let exercises = built(content, lesson: lesson, index: index)
                let expected = spec.type == .dictation ? 1 : (spec.questions?.count ?? 0)
                XCTAssertEqual(exercises.count, expected, "\(lesson.id) ex\(index): nicht alle Fragen baubar")
                XCTAssertEqual(exercises.map(\.ref.subIndex), Array(0..<exercises.count), "\(lesson.id) ex\(index)")
                for exercise in exercises {
                    let context = exercise.context
                    XCTAssertNotNil(context, "\(exercise.id): Kontext fehlt")
                    if spec.type == .reading {
                        XCTAssertEqual(context?.passage, spec.passage, "\(exercise.id)")
                        XCTAssertNil(context?.listen, "\(exercise.id): Lesetext ohne Audio")
                    } else {
                        XCTAssertNil(context?.passage, "\(exercise.id): Hörtext darf nicht sichtbar sein")
                        XCTAssertEqual(context?.listen?.language, content.direction.targetLocaleID, "\(exercise.id)")
                    }
                }
            }
        }
    }

    /// „Du hörst einen Satz“: Die Übersetzung verriete das Wort und kommt erst im Feedback.
    func testSingleSentenceListeningHidesItsTranslation() throws {
        var checked = 0
        for content in [french!, german!] {
            for (lesson, index, spec) in contextSpecs(in: content) where spec.type == .listening {
                for exercise in built(content, lesson: lesson, index: index) {
                    let question = try XCTUnwrap(spec.questions?[exercise.ref.subIndex])
                    guard ExerciseFactory.playsOwnSentence(question, in: spec) else { continue }
                    switch exercise.kind {
                    case .textInput(let input):
                        XCTAssertNil(input.translation, exercise.id)
                        XCTAssertEqual(input.feedbackNote, question.translation, exercise.id)
                    case .multipleChoice(let choice):
                        XCTAssertNil(choice.promptDetail, exercise.id)
                    default: XCTFail("\(exercise.id): unerwartete Übungsart")
                    }
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testReadingQuestionsShareOneStableContext() throws {
        let (lesson, index, _) = try XCTUnwrap(contextSpecs(in: french).first { $0.spec.type == .reading })
        let keys = Set(built(french, lesson: lesson, index: index).compactMap { $0.context?.key })
        XCTAssertEqual(keys.count, 1, "Der Text soll beim Fragenwechsel stehen bleiben")
    }

    func testDictationHidesSentenceUntilAnswered() {
        for content in [french!, german!] {
            for (lesson, index, _) in contextSpecs(in: content) {
                for exercise in built(content, lesson: lesson, index: index) {
                    guard case .textInput(let input) = exercise.kind, input.promptText != nil else { continue }
                    XCTAssertEqual(exercise.context?.listen?.text, input.answer, "\(exercise.id): Audio ≠ Lösung")
                    XCTAssertFalse(input.instruction.contains(input.answer), "\(exercise.id)")
                    XCTAssertFalse(input.promptText?.contains(input.answer) ?? false, "\(exercise.id)")
                    XCTAssertNil(input.translation, "\(exercise.id): Übersetzung erst im Feedback")
                    XCTAssertNotNil(input.feedbackNote, "\(exercise.id): Übersetzung fehlt im Feedback")
                    XCTAssertEqual(input.check(input.answer), .correct, "\(exercise.id)")
                }
            }
        }
    }

    func testDictationAnswersAreTypeable() {
        let punctuation = CharacterSet(charactersIn: ".,!?;:…«»\"„“”()")
        for content in [french!, german!] {
            for (lesson, index, _) in contextSpecs(in: content) {
                for exercise in built(content, lesson: lesson, index: index) {
                    guard case .textInput(let input) = exercise.kind, input.promptText != nil else { continue }
                    let cleaned = input.answer.lowercased()
                        .replacingOccurrences(of: "’", with: "'")
                        .unicodeScalars.filter { !punctuation.contains($0) }
                    let odd = cleaned.filter { !ListeningTrainer.typeable.contains($0) }
                    XCTAssertTrue(odd.isEmpty, "\(exercise.id): nicht tippbar: \(String(String.UnicodeScalarView(odd)))")
                }
            }
        }
    }

    func testMistakeRebuildKeepsContextOfSubQuestion() throws {
        let factory = ExerciseFactory(content: french)
        let (lesson, index, _) = try XCTUnwrap(contextSpecs(in: french).first { $0.spec.type == .reading })
        let target = try XCTUnwrap(built(french, lesson: lesson, index: index).last)
        XCTAssertGreaterThan(target.ref.subIndex, 0)
        let rebuilt = try XCTUnwrap(factory.exercise(for: target.ref))
        XCTAssertEqual(rebuilt.ref, target.ref)
        XCTAssertEqual(rebuilt.context, target.context)
        XCTAssertEqual(rebuilt.promptSummary, target.promptSummary)
    }

    func testContextTypesStayOutOfStandaloneUse() {
        let factory = ExerciseFactory(content: french)
        let ref = ExerciseRef(lessonID: "x", exerciseIndex: 0, subIndex: 0)
        for type in [ExerciseSpecType.reading, .listening, .dictation] {
            let spec = ExerciseSpec(type: type, fr: "Bonjour, madame.", de: "Guten Tag.", passage: "Texte", audioScript: "Texte")
            XCTAssertNil(factory.standaloneExercise(spec: spec, ref: ref), "\(type) gehört nur in Lektionen")
        }
    }

    // MARK: - Vorlesen nur in der Lernsprache

    func testLanguageDetectionForMCAudio() {
        XCTAssertFalse(ExerciseFactory.isTargetLanguage("Jemand sagt: «Je m'appelle Léo.» Was bedeutet das?", direction: .french))
        XCTAssertFalse(ExerciseFactory.isTargetLanguage("Wie fragst du nach dem Alter?", direction: .french))
        XCTAssertTrue(ExerciseFactory.isTargetLanguage("Quel âge as-tu ?", direction: .french))
        XCTAssertTrue(ExerciseFactory.isTargetLanguage("Qu'est-ce que tu manges ?", direction: .french))
        XCTAssertFalse(ExerciseFactory.isTargetLanguage("Comment le serveur salue-t-il Lena ?", direction: .german))
        XCTAssertTrue(ExerciseFactory.isTargetLanguage("Ich wohne in Berlin.", direction: .german))
        XCTAssertTrue(ExerciseFactory.isTargetLanguage("25", direction: .french), "Ohne erkennbare Sprache wird vorgelesen")
    }

    func testNativeLanguageQuestionsAreNotReadAloud() throws {
        let (lesson, index, _) = try XCTUnwrap(contextSpecs(in: french).first { $0.spec.type == .reading })
        let first = try XCTUnwrap(built(french, lesson: lesson, index: index).first)
        guard case .multipleChoice(let mc) = first.kind else { return XCTFail("MC erwartet") }
        XCTAssertNil(mc.promptAudio, "Deutsche Frage darf nicht mit fr-FR-Stimme gelesen werden")
    }
}
