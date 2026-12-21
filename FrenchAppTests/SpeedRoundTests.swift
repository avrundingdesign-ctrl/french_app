import XCTest
import SwiftData
@testable import FrenchApp

/// Blitzrunde: nur Bekanntes, eindeutige Fragen, eigener Rekord — zählt nirgends mit.
final class SpeedRoundTests: XCTestCase {
    private var content: ContentStore!
    private var suite: String!
    private var defaults: UserDefaults!

    /// „bien“ und „bon“ heißen beide „gut“.
    private let lessonWords = [
        ["v_bonjour", "v_salut", "v_merci", "v_oui", "v_bien"],
        ["v_oui", "v_non", "v_bon_bonne", "v_pardon"],
        ["v_bonsoir"],
    ]

    override func setUpWithError() throws {
        content = try UnitFixtures.store(lessonWords.enumerated().map { index, words in
            UnitFixtures.lesson("t_l\(index + 1)", newVocab: words)
        })
        suite = "speed-round-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        defaults?.removePersistentDomain(forName: suite)
    }

    // MARK: - Hilfen

    private func snapshot(_ ids: [String]) -> ProgressSnapshot {
        ProgressSnapshot(progress: UnitFixtures.progress(ids), content: content)
    }

    private var known: ProgressSnapshot { snapshot(["t_l1", "t_l2"]) }

    /// Fester Zufall (SplitMix64).
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    // MARK: - Wörter

    func testWordsComeFromCompletedLessonsOnce() {
        XCTAssertEqual(
            SpeedRound.words(content: content, snapshot: known).map(\.id),
            ["v_bonjour", "v_salut", "v_merci", "v_oui", "v_bien", "v_non", "v_bon_bonne", "v_pardon"]
        )
        XCTAssertTrue(SpeedRound.words(content: content, snapshot: snapshot([])).isEmpty)
    }

    func testAvailableFromMinimumWords() {
        XCTAssertEqual(SpeedRound.minimumWords, 6)
        XCTAssertFalse(SpeedRound.isAvailable(content: content, snapshot: snapshot(["t_l1"])), "5 Wörter")
        XCTAssertTrue(SpeedRound.isAvailable(content: content, snapshot: snapshot(["t_l1", "t_l3"])), "6 Wörter")
    }

    // MARK: - Fragen

    func testQuestionsAreUnambiguous() throws {
        let words = SpeedRound.words(content: content, snapshot: known)
        let pair = content.pair
        XCTAssertEqual(pair.native(try XCTUnwrap(content.vocab("v_bien"))), pair.native(try XCTUnwrap(content.vocab("v_bon_bonne"))))

        for seed in 0..<50 {
            var generator = Seeded(state: UInt64(seed))
            let questions = SpeedRound.questions(from: words, content: content, using: &generator)
            XCTAssertEqual(questions.map(\.vocabID).sorted(), words.map(\.id).sorted(), "Seed \(seed)")

            for (index, question) in questions.enumerated() {
                let label = "Seed \(seed), Frage \(index): \(question.prompt) \(question.options)"
                let item = try XCTUnwrap(content.vocab(question.vocabID))
                let production = !index.isMultiple(of: 2)
                func prompt(_ item: VocabItem) -> String { production ? pair.native(item) : pair.target(item) }
                func answer(_ item: VocabItem) -> String { production ? pair.target(item) : pair.native(item) }

                XCTAssertEqual(question.prompt, prompt(item), label)
                XCTAssertEqual(Set(question.options).count, 3, label)
                XCTAssertEqual(question.options.count, 3, label)
                XCTAssertEqual(question.options[question.correctIndex], answer(item), label)
                XCTAssertTrue(Set(question.options).isSubset(of: Set(words.map(answer))), label)
                let right = Set(words.filter { prompt($0) == question.prompt }.map(answer))
                XCTAssertEqual(question.options.filter(right.contains).count, 1, "auch richtig: \(label)")
            }
        }
    }

    // MARK: - Spiel

    private func answer(_ game: SpeedRoundGame, correct: Bool) throws -> Bool {
        let question = try XCTUnwrap(game.current)
        return game.answer(correct ? question.correctIndex : (question.correctIndex + 1) % 3)
    }

    func testGameCountsUntilTimeIsUp() throws {
        let game = SpeedRoundGame(content: content, snapshot: known)
        XCTAssertEqual(game.phase, .ready)

        game.start()
        XCTAssertEqual(game.phase, .running)
        XCTAssertTrue(try answer(game, correct: true))
        game.next()
        XCTAssertFalse(try answer(game, correct: false))
        XCTAssertEqual(game.correct, 1)
        XCTAssertEqual(game.wrong, 1)

        for _ in 0..<SpeedRound.duration { game.tick() }
        XCTAssertEqual(game.phase, .finished)
        XCTAssertEqual(game.remaining, 0)
        XCTAssertFalse(try answer(game, correct: true))
        XCTAssertEqual(game.correct, 1)
        XCTAssertEqual(game.wrong, 1)

        game.start()
        XCTAssertEqual(game.phase, .running)
        XCTAssertEqual(game.remaining, SpeedRound.duration)
        XCTAssertEqual(game.correct, 0)
        XCTAssertEqual(game.wrong, 0)
    }

    func testNewRoundWhenQueueIsUsedUp() throws {
        let game = SpeedRoundGame(content: content, snapshot: known)
        game.start()
        var previous = try XCTUnwrap(game.current)
        let first = game.round

        for step in 1...30 {
            game.next()
            let question = try XCTUnwrap(game.current, "Schritt \(step)")
            XCTAssertNotEqual(question.vocabID, previous.vocabID, "Schritt \(step): dasselbe Wort direkt nochmal")
            previous = question
        }

        XCTAssertEqual(game.phase, .running)
        XCTAssertEqual(game.round, first + 30)
    }

    // MARK: - Rekord

    func testBestKeepsOnlyHigherScoresPerCourse() {
        XCTAssertEqual(SpeedRound.best(.french, defaults: defaults), 0)
        XCTAssertTrue(SpeedRound.saveBest(5, direction: .french, defaults: defaults))
        XCTAssertFalse(SpeedRound.saveBest(5, direction: .french, defaults: defaults))
        XCTAssertFalse(SpeedRound.saveBest(3, direction: .french, defaults: defaults))
        XCTAssertEqual(SpeedRound.best(.french, defaults: defaults), 5)
        XCTAssertEqual(SpeedRound.best(.german, defaults: defaults), 0)
        XCTAssertTrue(SpeedRound.saveBest(2, direction: .german, defaults: defaults))
        XCTAssertEqual(SpeedRound.best(.french, defaults: defaults), 5)
    }

    @MainActor
    func testRoundChangesNoProgress() throws {
        let container = try UnitFixtures.container()
        let context = ModelContext(container)
        SRSService.enroll(vocabIDs: lessonWords[0], context: context)
        for progress in UnitFixtures.progress(["t_l1", "t_l2"], score: 0.8) { context.insert(progress) }
        try context.save()
        func stored() throws -> [String] {
            let states = SRSService.fetchStates(context: context)
                .map { "\($0.vocabID) \($0.repetitions) \($0.totalReviews) \($0.nextReview)" }
            let lessons = try context.fetch(FetchDescriptor<LessonProgress>())
                .map { "\($0.lessonID) \($0.bestScore) \($0.timesCompleted) \($0.completedAt)" }
            return (states + lessons).sorted()
        }
        let before = try stored()

        let game = SpeedRoundGame(content: content, snapshot: known)
        game.start()
        for index in 0..<12 {
            _ = try answer(game, correct: index.isMultiple(of: 2))
            game.next()
        }
        for _ in 0..<SpeedRound.duration { game.tick() }

        XCTAssertEqual(try stored(), before)
        XCTAssertFalse(context.hasChanges)
    }
}
