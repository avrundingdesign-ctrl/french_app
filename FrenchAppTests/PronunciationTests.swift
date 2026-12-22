import XCTest
@testable import FrenchApp

/// Sprechtraining: Bewertungslogik (Scorer) und Übungspool (Trainer) —
/// beides pur, ohne Mikrofon oder Spracherkennung.
final class PronunciationTests: XCTestCase {
    private var content: ContentStore!

    override func setUpWithError() throws {
        content = try ContentStore(bundle: Bundle(for: ContentStore.self))
    }

    // MARK: - Levenshtein & Ähnlichkeit

    func testLevenshteinBasics() {
        XCTAssertEqual(PronunciationScorer.levenshtein("", ""), 0)
        XCTAssertEqual(PronunciationScorer.levenshtein("abc", ""), 3)
        XCTAssertEqual(PronunciationScorer.levenshtein("", "abc"), 3)
        XCTAssertEqual(PronunciationScorer.levenshtein("bonjour", "bonjour"), 0)
        XCTAssertEqual(PronunciationScorer.levenshtein("bonjour", "bonjours"), 1)
        XCTAssertEqual(PronunciationScorer.levenshtein("chat", "chien"), 3)
    }

    func testSimilarityRange() {
        XCTAssertEqual(PronunciationScorer.similarity("bonjour", "bonjour"), 1)
        XCTAssertEqual(PronunciationScorer.similarity("", ""), 1)
        XCTAssertEqual(PronunciationScorer.similarity("abc", "xyz"), 0)
        let close = PronunciationScorer.similarity("bonjour", "bonjours")
        XCTAssertGreaterThan(close, 0.8)
        XCTAssertLessThan(close, 1)
    }

    // MARK: - Bewertung

    func testPerfectMatchScoresFull() {
        let result = PronunciationScorer.assess(target: "le pain", transcript: "le pain")
        XCTAssertEqual(result.score, 1)
        XCTAssertTrue(result.isPass)
        XCTAssertEqual(result.verdict, .excellent)
        XCTAssertTrue(result.words.allSatisfy(\.matched))
    }

    func testCaseAndPunctuationDoNotCount() {
        let result = PronunciationScorer.assess(
            target: "Bonjour, ça va ?",
            transcript: "bonjour ça va"
        )
        XCTAssertEqual(result.score, 1, "Groß-/Kleinschreibung und Satzzeichen sind egal")
        XCTAssertTrue(result.words.allSatisfy(\.matched))
    }

    func testCurlyApostropheIsNormalized() {
        let result = PronunciationScorer.assess(target: "j'ai faim", transcript: "j’ai faim")
        XCTAssertEqual(result.score, 1)
    }

    func testEmptyTranscriptScoresZero() {
        let result = PronunciationScorer.assess(target: "le pain", transcript: "")
        XCTAssertEqual(result.score, 0)
        XCTAssertFalse(result.isPass)
        XCTAssertTrue(result.words.allSatisfy { !$0.matched })
    }

    func testWrongWordScoresLow() {
        let result = PronunciationScorer.assess(target: "la voiture", transcript: "le fromage")
        XCTAssertLessThan(result.score, 0.6)
        XCTAssertFalse(result.isPass)
    }

    func testPartialSentenceMarksMissingWords() {
        let result = PronunciationScorer.assess(
            target: "Je mange une pomme",
            transcript: "je mange"
        )
        XCTAssertEqual(result.words.count, 4)
        XCTAssertTrue(result.words[0].matched, "«Je» wurde gesprochen")
        XCTAssertTrue(result.words[1].matched, "«mange» wurde gesprochen")
        XCTAssertFalse(result.words[2].matched, "«une» fehlt")
        XCTAssertFalse(result.words[3].matched, "«pomme» fehlt")
        XCTAssertFalse(result.isPass, "Halber Satz reicht nicht")
    }

    func testTranscriptWordsAreConsumedOnlyOnce() {
        // "le le" darf nicht beide Zielwörter abdecken, wenn nur ein "le" kam.
        let result = PronunciationScorer.assess(target: "le le pain", transcript: "le pain")
        let matchedCount = result.words.filter(\.matched).count
        XCTAssertEqual(matchedCount, 2, "Ein gesprochenes Wort deckt nur ein Zielwort ab")
    }

    func testRepeatedWordsInTargetKeepStableIDs() {
        let result = PronunciationScorer.assess(target: "très très bien", transcript: "très bien")
        XCTAssertEqual(Set(result.words.map(\.id)).count, 3, "IDs müssen eindeutig sein")
    }

    func testAccentSlipStillScoresWell() {
        let result = PronunciationScorer.assess(target: "le café", transcript: "le cafe")
        XCTAssertGreaterThanOrEqual(result.score, 0.85, "Ein Akzent-Zeichen darf nicht durchfallen lassen")
    }

    // MARK: - Übungspool

    /// Die Spracherkennung schreibt Zahlen als Ziffern, der Zieltext als Wort.
    func testRecognizedDigitsCountAsNumberWords() {
        let french: [(target: String, transcript: String)] = [
            ("Soixante euros !", "60 €"),
            ("C'est soixante-quinze euros.", "C'est 75 euros"),
            ("Il est dix heures.", "Il est 10h"),
            ("Il est dix heures trente.", "il est 10 h 30"),
            ("Il est une heure.", "Il est 1h"),
            ("Il a soixante et onze ans.", "Il a 71 ans"),
            ("Elle a 19 ans.", "Elle a dix-neuf ans"),
            ("Zéro six, trente-neuf, quatre-vingt-dix-huit", "06 39 98"),
            ("Zéro six, trente-neuf, quatre-vingt-dix-huit", "063998"),
            ("Mille euros", "1.000 €"),
        ]
        for (target, transcript) in french {
            let result = PronunciationScorer.assess(target: target, transcript: transcript)
            XCTAssertEqual(result.score, 1, "\(target) ← \(transcript)")
            XCTAssertTrue(result.words.allSatisfy(\.matched), "\(target) ← \(transcript)")
        }
        for (target, transcript) in [("Es ist zehn Uhr.", "Es ist 10:00 Uhr"), ("Einundzwanzig Euro", "21 €")] {
            let result = PronunciationScorer.assess(target: target, transcript: transcript, language: "de-DE")
            XCTAssertEqual(result.score, 1, "\(target) ← \(transcript)")
        }
    }

    func testWrongNumberIsStillMarked() {
        let result = PronunciationScorer.assess(target: "Six croissants", transcript: "10 croissants")
        XCTAssertEqual(result.words.map(\.matched), [false, true])
    }

    func testWordPoolIsSubstantialAndLevelFiltered() {
        let trainer = PronunciationTrainer(content: content)
        let a1 = trainer.wordItems(upTo: .a1)
        XCTAssertGreaterThanOrEqual(a1.count, 50, "A1 braucht genug Wörter")
        for item in a1 {
            XCTAssertLessThanOrEqual(item.level, CEFRLevel.a1)
            XCTAssertFalse(item.text.isEmpty)
            XCTAssertFalse(item.translation.isEmpty)
        }
        XCTAssertGreaterThanOrEqual(trainer.wordItems(upTo: .b2).count, a1.count)
    }

    func testWordPoolHasNoDuplicates() {
        let items = PronunciationTrainer(content: content).wordItems(upTo: .b2)
        XCTAssertEqual(Set(items.map(\.text)).count, items.count)
    }

    func testSentencePoolMatchesListeningPool() {
        let trainer = PronunciationTrainer(content: content)
        let listening = ListeningTrainer(content: content)
        XCTAssertEqual(
            trainer.sentenceItems(upTo: .b1).count,
            listening.sentences(upTo: .b1).count,
            "Sprechtraining nutzt denselben Satz-Pool wie das Hörtraining"
        )
    }

    func testItemsRespectRequestedCount() {
        let trainer = PronunciationTrainer(content: content)
        XCTAssertEqual(trainer.items(mode: .words, upTo: .a1, count: 8).count, 8)
        XCTAssertEqual(trainer.items(mode: .sentences, upTo: .a1, count: 8).count, 8)
    }

    // MARK: - Nur Gelerntes

    private func trainer(completing lessons: [CourseLesson]) -> PronunciationTrainer {
        let progress = lessons.map { LessonProgress(lessonID: $0.id, bestScore: 1.0) }
        return PronunciationTrainer(
            content: content,
            snapshot: ProgressSnapshot(progress: progress, content: content)
        )
    }

    private func words(of lessons: [CourseLesson]) -> [String] {
        lessons.flatMap(\.newVocab).compactMap { content.vocab($0) }.map { content.pair.target($0) }
    }

    func testWordPoolOnlyUsesWordsOfCompletedLessons() {
        let lessons = Array(content.orderedLessons.prefix(2))
        let items = trainer(completing: lessons).wordItems(upTo: .c1)
        XCTAssertFalse(items.isEmpty)
        let allowed = Set(words(of: lessons))
        for item in items {
            XCTAssertTrue(allowed.contains(item.text), "«\(item.text)» wurde noch nicht gelernt")
        }
    }

    func testWordPoolIsEmptyWithoutCompletedLesson() {
        XCTAssertTrue(trainer(completing: []).wordItems(upTo: .c1).isEmpty)
    }

    func testWordPoolContainsEveryShortWordAfterAllLessons() {
        let lessons = content.orderedLessons
        let pool = Set(trainer(completing: lessons).wordItems(upTo: .c1).map(\.text))
        for word in words(of: lessons) where word.split(separator: " ").count <= 3 {
            XCTAssertTrue(pool.contains(word), "«\(word)» fehlt im Wort-Pool")
        }
    }

    // MARK: - Übungs-Audio (Lautsprecher-Buttons)

    func testLessonExercisesCarrySpeechTexts() throws {
        let factory = ExerciseFactory(content: content)
        let lesson = try XCTUnwrap(content.units.first?.lessons.first)
        let exercises = factory.exercises(for: lesson)
        XCTAssertFalse(exercises.isEmpty)

        // Jede Übung macht ihr Lernsprachen-Material hörbar: als Prompt-Audio,
        // als Lösungs-Audio fürs Feedback oder (Matching) pro Paar.
        for exercise in exercises {
            switch exercise.kind {
            case .multipleChoice(let mc):
                // Verständnisfragen zu Lese-/Hörtexten: hörbar ist der Text selbst.
                let contextAudio = exercise.context?.listen ?? exercise.context?.passageSpeech
                XCTAssertTrue(
                    mc.promptAudio != nil || mc.solutionAudio != nil || contextAudio != nil,
                    "\(exercise.id): MC ohne jedes Audio"
                )
                if let audio = mc.promptAudio {
                    XCTAssertEqual(audio.language, "fr-FR")
                    XCTAssertFalse(audio.text.contains("___"), "Lückentexte nicht vorlesen")
                }
            case .textInput(let input):
                let audio = try XCTUnwrap(input.solutionAudio, "\(exercise.id): Lösung muss hörbar sein")
                XCTAssertEqual(audio.text, input.fullSolution)
            case .wordOrder(let order):
                let audio = try XCTUnwrap(order.solutionAudio)
                XCTAssertEqual(audio.text, order.tokens.joined(separator: " "))
            case .matching(let matching):
                XCTAssertEqual(matching.audioLanguage, "fr-FR")
                for pair in matching.pairs {
                    XCTAssertEqual(matching.speech(for: pair)?.text, pair.fr)
                }
            case .vocabCard(let card):
                let audio = try XCTUnwrap(card.wordAudio, "\(exercise.id): neues Wort muss hörbar sein")
                XCTAssertEqual(audio.text, card.word)
                XCTAssertEqual(audio.language, "fr-FR")
            case .scene(let scene):
                XCTAssertTrue(scene.lines.allSatisfy { $0.audio?.language == "fr-FR" }, exercise.id)
            case .speak(let speak):
                XCTAssertTrue(speak.lines.allSatisfy { $0.audio?.language == "fr-FR" }, exercise.id)
            case .roleplay(let turn):
                XCTAssertEqual(turn.correctLine.audio?.text, turn.correctLine.text, exercise.id)
            case .tip:
                continue
            }
        }
    }

    func testExamExercisesCarryNoAudio() throws {
        let factory = ExerciseFactory(content: content)
        let exam = try XCTUnwrap(content.exams.first)
        for (sectionIndex, section) in exam.sections.enumerated() {
            for (taskIndex, task) in section.tasks.enumerated() {
                for (questionIndex, spec) in task.questions.enumerated() {
                    let ref = ExerciseRef(
                        lessonID: exam.id,
                        exerciseIndex: sectionIndex * 100 + taskIndex,
                        subIndex: questionIndex
                    )
                    guard let exercise = factory.standaloneExercise(spec: spec, ref: ref, includeAudio: false) else { continue }
                    XCTAssertNil(exercise.kind.feedbackAudio, "\(exercise.id): Prüfung darf nicht vorlesen")
                    if case .multipleChoice(let mc) = exercise.kind {
                        XCTAssertNil(mc.promptAudio)
                    }
                }
            }
        }
    }
}
