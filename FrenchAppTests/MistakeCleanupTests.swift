import XCTest
import SwiftData
@testable import FrenchApp

/// Fehlereinträge, deren Aufgabe es so nicht mehr gibt, werden beim Start erledigt.
@MainActor
final class MistakeCleanupTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var content: ContentStore!
    private let now = Date(timeIntervalSince1970: 2_000_000)

    override func setUpWithError() throws {
        container = try UnitFixtures.container()
        context = ModelContext(container)
        content = try UnitFixtures.store([UnitFixtures.lesson("t_l1", exercises: [
            ExerciseSpec(type: .translate, fr: "Je suis Paul.", de: "Ich bin Paul."),
        ])])
    }

    private func record(
        lesson: String = "t_l1",
        index: Int = 0,
        prompt: String = "Ich bin Paul.",
        answer: String = "Je suis Paul."
    ) -> MistakeRecord {
        let record = MistakeRecord(
            lessonID: lesson, exerciseIndex: index, subIndex: 0,
            vocabID: nil, prompt: prompt, correctAnswer: answer
        )
        context.insert(record)
        return record
    }

    func testOnlyOutdatedEntriesAreResolved() {
        let unchanged = record()
        let samePrompt = record(answer: "Moi, je suis Paul.")
        let sameAnswer = record(prompt: "I am Paul.")
        let rewritten = record(prompt: "Ich bin Léa.", answer: "Je suis Léa.")
        let outOfRange = record(index: 7)
        let otherCourse = record(lesson: "de_a1_u1_l1", prompt: "x", answer: "y")
        let resolved = record(prompt: "x", answer: "y")
        let earlier = Date(timeIntervalSince1970: 1_000_000)
        resolved.resolvedAt = earlier

        let count = MistakeCleanup.run(context: context, content: content, now: now)

        XCTAssertEqual(count, 2)
        XCTAssertNil(unchanged.resolvedAt)
        XCTAssertNil(samePrompt.resolvedAt, "Aufgabentext gleich")
        XCTAssertNil(sameAnswer.resolvedAt, "Lösung gleich")
        XCTAssertEqual(rewritten.resolvedAt, now)
        XCTAssertEqual(outOfRange.resolvedAt, now)
        XCTAssertNil(otherCourse.resolvedAt)
        XCTAssertEqual(resolved.resolvedAt, earlier)
        XCTAssertEqual(MistakeCleanup.run(context: context, content: content, now: now), 0)
    }
}
