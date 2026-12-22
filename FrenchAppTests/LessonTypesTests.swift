import XCTest
@testable import FrenchApp

/// Die neuen Übungsarten: Szene, Hinweis, Sprechen und „Du bist Paul“ — vom Text bis
/// zur gebauten Übung.
final class LessonTypesTests: XCTestCase {

    // MARK: - Dialogzeilen

    func testSplitSeparatesSpeakerAndText() {
        let cases = [
            ("Paul : Bonjour !", "Paul", "Bonjour !"),
            ("Madame Martin : Ça va ?", "Madame Martin", "Ça va ?"),
            ("Lena: Hallo!", "Lena", "Hallo!"),
            ("Léa frappe à la porte.", "", "Léa frappe à la porte."),
            ("Il est 8:30.", "", "Il est 8:30."),
        ]
        for (line, speaker, text) in cases {
            let parts = DialogueLine.split(line)
            XCTAssertEqual(parts.speaker, speaker, line)
            XCTAssertEqual(parts.text, text, line)
        }
    }

    func testParsePairsTranslationsAndMarksLearner() {
        let lines = DialogueLine.parse(
            passage: "Léa : Salut !\n\nPaul : Bonjour !\n   \nPaul rit.\n",
            translation: "Hi!\nHallo!\n\nPaul lacht.",
            role: "Paul",
            language: "fr-FR"
        )

        XCTAssertEqual(lines.map(\.speaker), ["Léa", "Paul", ""])
        XCTAssertEqual(lines.map(\.text), ["Salut !", "Bonjour !", "Paul rit."])
        XCTAssertEqual(lines.map(\.translation), ["Hi!", "Hallo!", "Paul lacht."])
        XCTAssertEqual(lines.map(\.isLearner), [false, true, false])
    }

    // MARK: - Markierungen

    func testNeedlesStripArticlesAndVariants() {
        XCTAssertEqual(SceneExercise.needles(for: "le chat"), ["chat"])
        XCTAssertEqual(SceneExercise.needles(for: "fatigué(e)"), ["fatigué", "fatiguée"])
        XCTAssertEqual(SceneExercise.needles(for: "je m'appelle …"), ["je m'appelle"])
        XCTAssertEqual(SceneExercise.needles(for: "vieux / vieille"), ["vieux", "vieille"])
    }

    private func marked(_ text: String, _ marks: [String]) -> [String] {
        let scene = SceneExercise(instruction: "", title: nil, intro: nil, lines: [], marks: marks)
        return scene.markedRanges(in: text).map { String(text[$0]) }
    }

    func testMarkedRangesMatchWholeWordsWithoutOverlap() {
        XCTAssertEqual(marked("Jean a un an.", ["an"]), ["an"])
        XCTAssertEqual(marked("Jean danse.", ["an"]), [])
        XCTAssertEqual(marked("Je m'appelle Paul.", ["appelle", "je m'appelle"]), ["Je m'appelle"])
        XCTAssertEqual(marked("BONJOUR et bonjour", ["Bonjour"]), ["BONJOUR", "bonjour"])
        XCTAssertEqual(marked("Le chat et la porte.", ["porte", "chat"]), ["chat", "porte"], "in Textreihenfolge")
    }

    // MARK: - Szene und Hinweis

    private let scene = ExerciseSpec(type: .scene, translation: "Hallo!", passage: "Léa : Bonjour !")
    private let tip = ExerciseSpec(type: .tip, text: "So grüßt man.", fr: "Bonjour !", de: "Guten Tag!")

    private func build(_ specs: [ExerciseSpec], newVocab: [String] = []) throws -> (ExerciseFactory, CourseLesson) {
        let lesson = UnitFixtures.lesson("t_l1", newVocab: newVocab, exercises: specs)
        return (ExerciseFactory(content: try UnitFixtures.store([lesson])), lesson)
    }

    func testSceneAndTipAreUnscoredCards() throws {
        let (factory, lesson) = try build(
            [scene, tip, ExerciseSpec(type: .vocabIntro, vocab: ["v_bonjour"])],
            newVocab: ["v_bonjour", "v_salut", "v_merci", "v_oui"]
        )
        let all = factory.exercises(for: lesson)

        for exercise in all.prefix(2) {
            XCTAssertFalse(exercise.kind.isScored, exercise.id)
            XCTAssertGreaterThanOrEqual(exercise.ref.subIndex, 1000, exercise.id)
        }
        XCTAssertEqual(all.count, 4, "Szene, Hinweis, Vorstellkarte, Frage")

        let repeated = factory.exercises(for: lesson, presentingVocab: false)
        XCTAssertEqual(repeated.count, 2)
        guard case .scene = repeated.first?.kind else { return XCTFail("Die Szene bleibt") }
        guard case .multipleChoice = repeated.last?.kind else { return XCTFail("Die Frage bleibt") }
    }

    func testPresentsVocabForTipButNotForScene() throws {
        let (tipFactory, tipLesson) = try build([tip])
        XCTAssertTrue(tipFactory.presentsVocab(tipLesson))

        let (sceneFactory, sceneLesson) = try build([scene])
        XCTAssertFalse(sceneFactory.presentsVocab(sceneLesson))
    }

    private func tipCard(_ spec: ExerciseSpec) throws -> TipCard {
        let (factory, lesson) = try build([spec])
        guard case .tip(let card) = try XCTUnwrap(factory.exercises(for: lesson).first).kind else {
            throw XCTSkip("keine Hinweiskarte")
        }
        return card
    }

    func testTipSplitsExamplesAndNamesItsStation() throws {
        let card = try tipCard(ExerciseSpec(
            type: .tip, text: "être", fr: "Je suis Paul.\nTu es Léa.", de: "Ich bin Paul.\nDu bist Léa.",
            rule: "g_etre"
        ))

        XCTAssertEqual(card.examples.map(\.text), ["Je suis Paul.", "Tu es Léa."])
        XCTAssertEqual(card.examples.map(\.translation), ["Ich bin Paul.", "Du bist Léa."])
        XCTAssertEqual(card.stationTitle, "être — sein")
        XCTAssertNil(try tipCard(tip).stationTitle)
    }

    // MARK: - Sprechen

    private let passage = "Léa : Salut !\nPaul : Bonjour !\nLéa : Ça va ?\nPaul : Oui, merci."

    private func speak(_ spec: ExerciseSpec) throws -> SpeakExercise? {
        let (factory, lesson) = try build([spec])
        guard case .speak(let speak) = factory.exercises(for: lesson).first?.kind else { return nil }
        return speak
    }

    func testSpeakSingleSentence() throws {
        let single = try XCTUnwrap(speak(ExerciseSpec(type: .speak, fr: "Bonjour !", de: "Guten Tag!")))

        XCTAssertFalse(single.isRole)
        XCTAssertEqual(single.lines.map(\.text), ["Bonjour !"])
        XCTAssertEqual(single.lines.map(\.isLearner), [true])
    }

    func testSpeakRoleKeepsOwnLines() throws {
        let role = try XCTUnwrap(speak(ExerciseSpec(type: .speak, passage: passage, role: "Paul")))

        XCTAssertTrue(role.isRole)
        XCTAssertEqual(role.lines.count, 4)
        XCTAssertEqual(role.lines.filter(\.isLearner).map(\.text), ["Bonjour !", "Oui, merci."])
    }

    func testSpeakRoleWithoutOwnLineIsNotBuilt() throws {
        XCTAssertNil(try speak(ExerciseSpec(type: .speak, passage: passage, role: "Thomas")))
    }

    // MARK: - Du bist Paul

    private func turns() throws -> (ExerciseFactory, [RuntimeExercise]) {
        let (factory, lesson) = try build([UnitFixtures.roleplay])
        return (factory, factory.exercises(for: lesson))
    }

    private func roleplay(_ exercise: RuntimeExercise) throws -> RoleplayExercise {
        guard case .roleplay(let turn) = exercise.kind else {
            XCTFail("keine Gesprächsübung")
            throw XCTSkip()
        }
        return turn
    }

    func testRoleplayConversationGrowsWithCorrectAnswers() throws {
        let (factory, built) = try turns()
        XCTAssertEqual(built.map(\.ref.subIndex), [0, 1, 2])
        XCTAssertEqual(Set(built.compactMap { $0.context?.key }).count, 1)

        XCTAssertEqual(built.map { $0.context?.conversation.map(\.text) }, [
            ["Bonjour !"],
            ["Bonjour !", "Bonjour, Madame.", "Ça va ?"],
            ["Bonjour !", "Bonjour, Madame.", "Ça va ?", "Ça va bien, merci.", "Super !", "Tu t'appelles comment ?"],
        ])

        for exercise in built {
            let again = try XCTUnwrap(factory.exercise(for: exercise.ref), exercise.id)
            XCTAssertEqual(again.promptSummary, exercise.promptSummary)
            XCTAssertEqual(again.answerSummary, exercise.answerSummary)
            XCTAssertEqual(again.context?.conversation, exercise.context?.conversation, exercise.id)
        }
    }

    func testRoleplayReactionFitsTheAnswer() throws {
        let (_, built) = try turns()
        let expected = [
            ["Bonjour, Madame.": "Ça va ?", "Au revoir !": "Déjà ?"],
            [:],
            ["Je m'appelle Paul.": "Enchantée !", "Merci beaucoup.": "De rien."],
        ]

        for (exercise, reactions) in zip(built, expected) {
            let turn = try roleplay(exercise)
            guard case .choice(let choice) = turn.question else { continue }
            XCTAssertEqual(Set(choice.options), Set(reactions.keys))
            XCTAssertEqual(choice.correctAnswer, turn.correctLine.text)
            for option in choice.options {
                let outcome = AnswerOutcome(correct: option == choice.correctAnswer, userAnswer: option)
                XCTAssertEqual(turn.spoken(for: outcome)?.text, option)
                XCTAssertEqual(turn.reaction(to: outcome)?.text, reactions[option], option)
            }
        }

        let typed = try roleplay(built[1])
        guard case .typed = typed.question else { return XCTFail("Schritt 2 wird getippt") }
        let right = AnswerOutcome(correct: true, userAnswer: "ça va bien merci")
        XCTAssertEqual(typed.spoken(for: right)?.text, "Ça va bien, merci.")
        XCTAssertEqual(typed.reaction(to: right)?.text, "Super !")
        let wrong = AnswerOutcome(correct: false, userAnswer: "xxx")
        XCTAssertNil(typed.spoken(for: wrong))
        XCTAssertEqual(typed.reaction(to: wrong)?.text, "Pardon ?")
    }

    // MARK: - Satz legen

    /// „Oui, madame, …" muss nicht als eigene Lösung hinterlegt sein.
    func testRoleplayAnswerMayAddressTheSpeaker() {
        var input = TextInputExercise(
            instruction: "", prefix: "", suffix: "", answer: "Oui, je m'appelle Paul.",
            hint: nil, translation: nil, fullSolution: "Oui, je m'appelle Paul."
        )
        func isCorrect(_ answer: String) -> Bool {
            if case .correct = input.check(answer) { return true }
            return false
        }
        XCTAssertFalse(isCorrect("Oui, madame, je m'appelle Paul."), "ohne Gespräch keine Anrede")

        input.addressWords = AnswerChecker.addressWords(for: "Madame Roux")
        XCTAssertTrue(isCorrect("Oui, madame, je m'appelle Paul."))
        XCTAssertTrue(isCorrect("Oui, je m'appelle Paul, madame Roux !"))
        XCTAssertFalse(isCorrect("Oui, monsieur, je m'appelle Paul."), "falsche Anrede")
        XCTAssertFalse(isCorrect("Madame !"))

        XCTAssertTrue(AnswerChecker.addressWords(for: "Junge Frau").contains("madame"))
        XCTAssertEqual(AnswerChecker.addressWords(for: "Thomas"), ["thomas"])
    }

    func testClockTimesMayBeTypedWithoutSpaces() {
        for input in ["Je pars à 7h30.", "Je pars à 7 h 30", "je pars à 7h 30", "Je pars à 7:30."] {
            XCTAssertEqual(AnswerChecker.check(input: input, answer: "Je pars à 7 h 30."), .correct, input)
        }
        XCTAssertEqual(AnswerChecker.check(input: "Je pars à 8h", answer: "Je pars à 8 h."), .correct)
        XCTAssertEqual(AnswerChecker.check(input: "Je pars à 8h", answer: "Je pars à 8 heures."), .correct)
        XCTAssertEqual(AnswerChecker.check(input: "Elle coûte 50€", answer: "Elle coûte 50 €."), .correct)
        XCTAssertEqual(AnswerChecker.addressWords(for: "Marktfrau"), ["marktfrau", "madame"])
        XCTAssertEqual(AnswerChecker.check(input: "Je pars à 8h30", answer: "Je pars à 7 h 30."), .wrong)
        XCTAssertEqual(AnswerChecker.normalize("8 hommes"), "8 hommes")
    }

    func testWordOrderAcceptsEveryCorrectOrder() throws {
        let lesson = UnitFixtures.lesson("t_l1", exercises: [
            ExerciseSpec(type: .wordOrder, fr: "Comment tu t'appelles", de: "Wie heißt du", altAnswers: ["Tu t'appelles comment"]),
        ])
        let exercise = try XCTUnwrap(ExerciseFactory(content: try UnitFixtures.store([lesson])).exercises(for: lesson).first)
        guard case .wordOrder(let order) = exercise.kind else { return XCTFail("kein Satzbau") }

        XCTAssertEqual(order.check("Comment tu t'appelles"), .correct)
        XCTAssertEqual(order.check("tu t'appelles Comment"), .correct)
        XCTAssertEqual(order.check("tu Comment t'appelles"), .wrong)
    }
}
