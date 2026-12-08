import XCTest
@testable import FrenchApp

/// Vokabel-Quiz-Widget: Fragen bauen, Antworten zählen, 10-Minuten-Pause,
/// Timeline-Einträge und der Pool, den die App schreibt.
final class VocabQuizTests: XCTestCase {
    /// Deterministischer Zufall (SplitMix64), damit Tests reproduzierbar sind.
    private struct SeededRNG: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func word(_ id: String, _ answer: String, pos: String = "noun", learned: Bool = true) -> VocabQuizWord {
        VocabQuizWord(id: id, prompt: "fr_\(id)", answer: answer, pos: pos, learned: learned)
    }

    private var pool: VocabQuizPool {
        VocabQuizPool(direction: "fr", words: [
            word("chien", "der Hund"),
            word("chat", "die Katze"),
            word("canape", "das Sofa"),
            word("maison", "das Haus"),
            word("pain", "das Brot"),
            word("manger", "essen", pos: "verb"),
            word("boire", "trinken", pos: "verb", learned: false),
            word("dormir", "schlafen", pos: "verb", learned: false),
        ])
    }

    // MARK: Fragen

    func testQuestionHasThreeDistinctOptionsIncludingAnswer() {
        var rng = SeededRNG(state: 1)
        for _ in 0..<200 {
            let question = VocabQuiz.makeQuestion(pool: pool, using: &rng)!
            XCTAssertEqual(question.options.count, 3)
            XCTAssertEqual(Set(question.options.map(VocabQuiz.normalized)).count, 3)
            let item = pool.words.first { $0.id == question.vocabID }!
            XCTAssertEqual(question.options[question.correctIndex], item.answer)
            XCTAssertEqual(question.prompt, item.prompt)
            XCTAssertTrue(item.learned, "Abgefragt werden nur gelernte Wörter")
        }
    }

    func testDistractorsPreferSamePartOfSpeech() {
        var rng = SeededRNG(state: 2)
        let distractors = VocabQuiz.distractors(for: pool.words[5], in: pool.words, using: &rng)!
        XCTAssertEqual(Set(distractors), ["trinken", "schlafen"])
    }

    func testDistractorsSkipDuplicateAnswerTexts() {
        var rng = SeededRNG(state: 3)
        let words = [word("a", "der Hund"), word("b", "Der Hund"), word("c", "die Katze"), word("d", "die Katze")]
        XCTAssertNil(VocabQuiz.distractors(for: words[0], in: words, using: &rng), "Nur eine andere Antwort vorhanden")
    }

    func testFallsBackToAllWordsWhenTooFewLearned() {
        var rng = SeededRNG(state: 4)
        let fresh = VocabQuizPool(direction: "fr", words: pool.words.map {
            VocabQuizWord(id: $0.id, prompt: $0.prompt, answer: $0.answer, pos: $0.pos, learned: $0.id == "chien")
        })
        let asked = Set((0..<100).compactMap { _ in VocabQuiz.makeQuestion(pool: fresh, using: &rng)?.vocabID })
        XCTAssertGreaterThan(asked.count, 1)
    }

    func testRecentWordsAreAvoided() {
        var rng = SeededRNG(state: 5)
        let recent = ["chien", "chat"]
        for _ in 0..<100 {
            let question = VocabQuiz.makeQuestion(pool: pool, recent: recent, using: &rng)!
            XCTAssertFalse(recent.contains(question.vocabID))
        }
    }

    func testMissedWordsComeBackMoreOften() {
        var rng = SeededRNG(state: 6)
        let asked = (0..<600).map { _ in VocabQuiz.makeQuestion(pool: pool, missed: ["pain"], using: &rng)!.vocabID }
        let share = Double(asked.filter { $0 == "pain" }.count) / Double(asked.count)
        // Ohne Bonus 1/6 — mit Bonus 1/3 + 2/3 · 1/6 ≈ 0,44.
        XCTAssertGreaterThan(share, 0.35)
    }

    func testStarterPoolWorksInBothDirections() {
        var rng = SeededRNG(state: 7)
        let fr = VocabQuiz.makeQuestion(pool: .starter(direction: "fr"), using: &rng)!
        let de = VocabQuiz.makeQuestion(pool: .starter(direction: "de"), using: &rng)!
        XCTAssertTrue(["le ", "la ", "l'"].contains { fr.prompt.hasPrefix($0) } || !fr.prompt.contains(" "))
        XCTAssertEqual(de.direction, "de")
        XCTAssertTrue(de.options.allSatisfy { !$0.hasPrefix("der ") && !$0.hasPrefix("die ") && !$0.hasPrefix("das ") })
    }

    // MARK: Ablauf

    func testAnswerChecksOffAndNextQuestionComesAfterTenMinutes() {
        var rng = SeededRNG(state: 8)
        var state = VocabQuizState()
        state.refresh(now: start, pool: pool, using: &rng)
        let first = state.current!
        XCTAssertEqual(state.timeline(now: start).count, 1, "Offene Frage: genau ein Eintrag")

        let wrong = (first.correctIndex + 1) % 3
        XCTAssertTrue(state.answer(questionID: first.id, choice: wrong, now: start))
        XCTAssertFalse(state.answer(questionID: first.id, choice: first.correctIndex, now: start), "Nur eine Antwort pro Frage")
        XCTAssertEqual(state.answeredCount, 1)
        XCTAssertEqual(state.correctCount, 0)
        XCTAssertEqual(state.missedVocabIDs, [first.vocabID])

        // Reload nach dem Tipp: abgehakte Frage jetzt, neue Frage nach 10 Minuten.
        state.refresh(now: start.addingTimeInterval(1), pool: pool, using: &rng)
        let entries = state.timeline(now: start.addingTimeInterval(1))
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].question, first)
        XCTAssertEqual(entries[0].mark(for: wrong), .wrongChoice)
        XCTAssertEqual(entries[0].mark(for: first.correctIndex), .correct)
        XCTAssertEqual(entries[1].date, start.addingTimeInterval(VocabQuiz.newQuestionDelay))
        XCTAssertFalse(entries[1].isAnswered)
        XCTAssertNotEqual(entries[1].question.vocabID, first.vocabID)

        // Vor Ablauf bleibt alles beim Alten.
        state.refresh(now: start.addingTimeInterval(9 * 60), pool: pool, using: &rng)
        XCTAssertEqual(state.current, first)

        // Danach ist die vorbereitete Frage dran.
        let next = state.next!
        state.refresh(now: start.addingTimeInterval(10 * 60), pool: pool, using: &rng)
        XCTAssertEqual(state.current, next)
        XCTAssertFalse(state.isAnswered)
        XCTAssertNil(state.next)
    }

    func testTappingPreparedQuestionAdvancesWithoutReload() {
        var rng = SeededRNG(state: 9)
        var state = VocabQuizState()
        state.refresh(now: start, pool: pool, using: &rng)
        let first = state.current!
        state.answer(questionID: first.id, choice: first.correctIndex, now: start)
        state.refresh(now: start, pool: pool, using: &rng)
        let next = state.next!

        // Das Widget zeigt nach 10 Minuten den zweiten Timeline-Eintrag; der
        // Tipp darauf kommt an, bevor die Timeline neu berechnet wurde.
        let later = start.addingTimeInterval(11 * 60)
        XCTAssertTrue(state.answer(questionID: next.id, choice: next.correctIndex, now: later))
        XCTAssertEqual(state.current, next)
        XCTAssertEqual(state.correctCount, 2)
        XCTAssertEqual(state.answeredAt, later)
    }

    func testStaleTapIsIgnored() {
        var rng = SeededRNG(state: 10)
        var state = VocabQuizState()
        state.refresh(now: start, pool: pool, using: &rng)
        XCTAssertFalse(state.answer(questionID: "veraltet", choice: 0, now: start))
        XCTAssertFalse(state.answer(questionID: state.current!.id, choice: 7, now: start))
        XCTAssertEqual(state.answeredCount, 0)
    }

    func testCorrectAnswerClearsMissedWord() {
        var rng = SeededRNG(state: 11)
        var state = VocabQuizState()
        state.refresh(now: start, pool: pool, using: &rng)
        let question = state.current!
        state.missedVocabIDs = [question.vocabID, "andere"]
        state.answer(questionID: question.id, choice: question.correctIndex, now: start)
        XCTAssertEqual(state.missedVocabIDs, ["andere"])
    }

    func testDirectionChangeReplacesQuestion() {
        var rng = SeededRNG(state: 12)
        var state = VocabQuizState()
        state.refresh(now: start, pool: pool, using: &rng)
        XCTAssertEqual(state.current?.direction, "fr")
        state.refresh(now: start, pool: .starter(direction: "de"), using: &rng)
        XCTAssertEqual(state.current?.direction, "de")
        XCTAssertFalse(state.isAnswered)
    }

    func testRecentListIsBounded() {
        var rng = SeededRNG(state: 13)
        var state = VocabQuizState()
        var now = start
        for _ in 0..<80 {
            state.refresh(now: now, pool: pool, using: &rng)
            state.answer(questionID: state.current!.id, choice: 0, now: now)
            now = now.addingTimeInterval(VocabQuiz.newQuestionDelay)
        }
        XCTAssertLessThanOrEqual(state.recentVocabIDs.count, VocabQuiz.recentLimit)
        XCTAssertLessThanOrEqual(state.missedVocabIDs.count, VocabQuiz.missedLimit)
        XCTAssertEqual(state.answeredCount, 80)
    }

    func testDeepLinkFromWidgetIsRecognized() {
        XCTAssertTrue(VocabQuiz.isDeepLink(VocabQuiz.deepLink))
        XCTAssertTrue(VocabQuiz.isDeepLink(URL(string: "frenchapp://vokabel-quiz?x=1")!))
        XCTAssertFalse(VocabQuiz.isDeepLink(URL(string: "frenchapp://anderes")!))
        XCTAssertFalse(VocabQuiz.isDeepLink(URL(string: "https://vokabel-quiz")!))
    }

    // MARK: Speicher

    func testStorePersistsStateAndDetectsDirectionChange() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = "VocabQuizTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = VocabQuizStore(defaults: defaults, directory: directory)

        XCTAssertEqual(store.loadPool().direction, "fr", "Ohne App-Abgleich: Startwörter")
        XCTAssertTrue(store.savePool(pool), "Erster Abgleich lädt das Widget neu")
        XCTAssertFalse(store.savePool(pool), "Unverändert: nichts tun")
        var more = pool
        more.words.append(word("pomme", "der Apfel"))
        XCTAssertFalse(store.savePool(more), "Neue Wörter: kein sofortiger Reload nötig")
        XCTAssertEqual(store.loadPool(), more)
        XCTAssertTrue(store.savePool(.starter(direction: "de")), "Richtungswechsel lädt neu")
        XCTAssertTrue(store.savePool(more))

        let entries = store.refreshedTimeline(now: start)
        XCTAssertEqual(entries.count, 1)
        let question = entries[0].question
        store.update { $0.answer(questionID: question.id, choice: question.correctIndex, now: start) }
        let after = store.refreshedTimeline(now: start)
        XCTAssertEqual(after.count, 2)
        XCTAssertEqual(after[0].question, question)
        XCTAssertTrue(after[0].wasCorrect)
    }

    // MARK: Pool aus den App-Inhalten

    func testPoolMarksLearnedWordsAndMapsDirection() {
        let french = ContentStore.store(for: .french)
        let learnedID = french.orderedLessons[0].newVocab[0]
        let frPool = VocabQuizSync.makePool(content: french, learnedIDs: [learnedID])
        XCTAssertEqual(frPool.direction, "fr")
        let frWord = frPool.words.first { $0.id == learnedID }!
        XCTAssertTrue(frWord.learned)
        XCTAssertEqual(frWord.prompt, french.vocab(learnedID)!.fr)
        XCTAssertEqual(frWord.answer, french.vocab(learnedID)!.de)
        XCTAssertEqual(frPool.words.filter(\.learned).count, 1)
        // Ohne höheres Niveau nur A1-Wörter als Ablenker.
        XCTAssertTrue(frPool.words.allSatisfy { french.vocabLevelByID[$0.id] == .a1 })

        let german = ContentStore.store(for: .german)
        let deID = german.orderedLessons[0].newVocab[0]
        let dePool = VocabQuizSync.makePool(content: german, learnedIDs: [deID])
        let deWord = dePool.words.first { $0.id == deID }!
        XCTAssertEqual(dePool.direction, "de")
        XCTAssertEqual(deWord.prompt, german.vocab(deID)!.de)
        XCTAssertEqual(deWord.answer, german.vocab(deID)!.fr)
    }

    func testPoolFromRealContentAlwaysYieldsQuestions() {
        var rng = SeededRNG(state: 14)
        let content = ContentStore.store(for: .french)
        let learned = Set(content.orderedLessons.prefix(5).flatMap(\.newVocab))
        let pool = VocabQuizSync.makePool(content: content, learnedIDs: learned)
        for _ in 0..<300 {
            let question = VocabQuiz.makeQuestion(pool: pool, using: &rng)
            XCTAssertNotNil(question)
            XCTAssertTrue(learned.contains(question!.vocabID))
        }
    }
}
