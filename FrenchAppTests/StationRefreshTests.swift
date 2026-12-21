import XCTest
import SwiftData
@testable import FrenchApp

/// Geschaffte Grammatik-Stationen melden sich nach 3, 10, 30 und 90 Tagen zum
/// Auffrischen — sie bleiben dabei geschafft und sperren nichts.
@MainActor
final class StationRefreshTests: XCTestCase {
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

    private var ruleID: String { content.grammarRules(for: .a1)[0].id }

    private func day(_ offset: Int, from start: Date? = nil) throws -> Date {
        try XCTUnwrap(Calendar.current.date(byAdding: .day, value: offset, to: start ?? day0))
    }

    /// Schafft die Station am Tag 0.
    private func master(score: Double = 1.0) -> GrammarProgress {
        GrammarProgress.record(ruleID: ruleID, score: score, in: context, now: day0)
    }

    @discardableResult
    private func refresh(score: Double, at date: Date) throws -> GrammarProgress {
        try XCTUnwrap(GrammarProgress.recordRefresh(ruleID: ruleID, score: score, in: context, now: date))
    }

    private func assertDue(
        _ progress: GrammarProgress,
        days: Int,
        after start: Date,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        XCTAssertFalse(
            progress.needsRefresh(at: try day(days - 1, from: start)),
            "Einen Tag vor Ablauf von \(days) Tagen noch nicht fällig", file: file, line: line
        )
        XCTAssertTrue(
            progress.needsRefresh(at: try day(days, from: start)),
            "Nach \(days) Tagen fällig", file: file, line: line
        )
    }

    // MARK: - Termine

    func testMasteredStationIsDueAfterThreeDays() throws {
        let progress = master()

        XCTAssertFalse(progress.needsRefresh(at: day0), "Am selben Tag nicht fällig")
        XCTAssertFalse(progress.needsRefresh(at: try day(2)), "Nach 2 Tagen nicht fällig")
        XCTAssertTrue(progress.needsRefresh(at: try day(3)), "Nach 3 Tagen fällig")
    }

    func testUnmasteredStationNeverBecomesDue() throws {
        let progress = master(score: 0.8)

        XCTAssertNil(progress.refreshDate)
        XCTAssertFalse(progress.needsRefresh(at: day0))
        XCTAssertFalse(progress.needsRefresh(at: try day(1000)))
    }

    func testPassedRefreshesStretchToTenThirtyNinetyDaysThenStop() throws {
        let progress = master()
        var date = try day(3)

        for interval in [10, 30, 90] {
            try refresh(score: 0.8, at: date)
            try assertDue(progress, days: interval, after: date)
            date = try day(interval, from: date)
        }
        try refresh(score: 0.8, at: date)

        XCTAssertNil(progress.refreshDate, "Nach der letzten Stufe sitzt das Thema")
        XCTAssertFalse(progress.needsRefresh(at: try day(1000, from: date)))
    }

    func testFailedRefreshStartsOverAfterThreeDays() throws {
        let progress = master()
        try refresh(score: 1.0, at: try day(3))
        try refresh(score: 1.0, at: try day(13))
        XCTAssertEqual(progress.reviewStage, 2)

        let failedAt = try day(43)
        try refresh(score: 0.6, at: failedAt)

        XCTAssertEqual(progress.reviewStage, 0)
        try assertDue(progress, days: 3, after: failedAt)
    }

    func testRefreshLeavesStationResultUntouched() throws {
        let progress = master()

        try refresh(score: 0.6, at: try day(3))

        XCTAssertEqual(progress.bestScore, 1.0)
        XCTAssertEqual(progress.completedAt, day0)
        XCTAssertEqual(progress.timesCompleted, 1)
    }

    func testRefreshOfUnknownRuleCreatesNothing() throws {
        XCTAssertNil(GrammarProgress.recordRefresh(ruleID: "g_gibt_es_nicht", score: 1.0, in: context, now: day0))
        XCTAssertTrue(try context.fetch(FetchDescriptor<GrammarProgress>()).isEmpty)
    }

    func testExistingProgressIsDueThreeDaysAfterCompletion() throws {
        let completed = try day(-40)
        let progress = GrammarProgress(ruleID: ruleID, completedAt: completed, bestScore: 1.0)
        context.insert(progress)
        XCTAssertNil(progress.nextReview)

        try assertDue(progress, days: 3, after: completed)
    }

    // MARK: - Freischaltung und Straße

    func testFailedRefreshKeepsStationMasteredAndNextLevelOpen() throws {
        let lessons = content.lessons(for: .a1).map { LessonProgress(lessonID: $0.id, completedAt: day0, bestScore: 1.0) }
        let grammar = content.grammarRules(for: .a1).map {
            GrammarProgress.record(ruleID: $0.id, score: 1.0, in: context, now: day0)
        }
        let firstA2 = try XCTUnwrap(content.lessons(for: .a2).first)
        let later = try day(3)
        let before = ProgressSnapshot(progress: lessons, grammar: grammar, content: content, now: later)
        let missingBefore = before.missingGrammar(.a1).map(\.id)
        XCTAssertTrue(before.isUnlocked(firstA2))

        try refresh(score: 0.6, at: later)
        let after = ProgressSnapshot(progress: lessons, grammar: grammar, content: content, now: later)

        XCTAssertTrue(after.isGrammarMastered(ruleID))
        XCTAssertEqual(after.missingGrammar(.a1).map(\.id), missingBefore)
        XCTAssertTrue(after.isUnlocked(firstA2), "Auffrischen sperrt nichts")
    }

    func testRoadMapMarksOnlyDueStations() throws {
        let rules = content.grammarRules(for: .a1)
        let now = try day(3)
        let grammar = [
            GrammarProgress(ruleID: rules[0].id, completedAt: day0, bestScore: 1.0),
            GrammarProgress(ruleID: rules[1].id, completedAt: now, bestScore: 1.0),
        ]
        let map = RoadMap(
            content: content,
            snapshot: ProgressSnapshot(progress: [], grammar: grammar, content: content, now: now),
            earnedLevels: [],
            lessonScores: [:],
            challengeScores: [:]
        )

        let due = try XCTUnwrap(map.stop(id: "grammar:\(rules[0].id)"))
        XCTAssertEqual(due.state, .completed)
        XCTAssertTrue(due.needsRefresh)

        let fresh = try XCTUnwrap(map.stop(id: "grammar:\(rules[1].id)"))
        XCTAssertEqual(fresh.state, .completed)
        XCTAssertFalse(fresh.needsRefresh, "Frisch geschafft meldet sich nicht")
    }
}
