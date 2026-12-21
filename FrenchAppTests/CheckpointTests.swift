import XCTest
@testable import FrenchApp

/// Treffpunkt am Ende einer Einheit: öffnet mit den Stationen, gilt ab 70 %, hält
/// Bestandsnutzer nicht auf und bringt erst nach Bestehen die Postkarte.
final class CheckpointTests: XCTestCase {
    private var content: ContentStore!
    private var treff: CourseLesson!

    private let firstFour = ["a1_u1_l1", "a1_u1_l2", "a1_u1_l3", "a1_u1_l4"]

    override func setUpWithError() throws {
        content = try UnitFixtures.course()
        treff = try XCTUnwrap(content.lessonByID[UnitFixtures.treffID])
    }

    // MARK: - Hilfen

    private func snapshot(
        _ progress: [LessonProgress],
        _ grammar: [GrammarProgress] = []
    ) -> ProgressSnapshot {
        ProgressSnapshot(progress: progress, grammar: grammar, content: content)
    }

    private func lesson(_ id: String) throws -> CourseLesson {
        try XCTUnwrap(content.lessonByID[id])
    }

    /// l1–l4 und Stationen geschafft, Treffpunkt mit diesem Ergebnis gespielt.
    private func played(_ score: Double) -> ProgressSnapshot {
        snapshot(
            UnitFixtures.progress(firstFour) + UnitFixtures.progress([treff.id], score: score),
            UnitFixtures.stations()
        )
    }

    // MARK: - Freischaltung

    func testCheckpointLockedWhileLastLessonIsMissing() {
        let state = snapshot(UnitFixtures.progress(Array(firstFour.prefix(3))), UnitFixtures.stations())

        XCTAssertFalse(state.isUnlocked(treff))
        XCTAssertNil(state.waitingAtCheckpoint)
    }

    func testCheckpointWaitsForMissingOrWeakStation() {
        for (index, weak) in UnitFixtures.stationIDs.enumerated() {
            var others = UnitFixtures.stationIDs
            others.remove(at: index)
            let cases = [
                ("fehlt", UnitFixtures.stations(others)),
                ("0.85", UnitFixtures.stations(others) + UnitFixtures.stations([weak], score: 0.85)),
            ]
            for (label, grammar) in cases {
                let state = snapshot(UnitFixtures.progress(firstFour), grammar)

                XCTAssertFalse(state.isUnlocked(treff), "\(weak) \(label)")
                XCTAssertEqual(state.missingStations(for: treff).map(\.id), [weak], "\(weak) \(label)")
                XCTAssertEqual(state.waitingAtCheckpoint?.id, treff.id, "\(weak) \(label)")
                XCTAssertEqual(state.nextLesson?.id, treff.id, "\(weak) \(label)")
            }
        }
    }

    func testAllStationsOpenTheCheckpoint() {
        let state = snapshot(UnitFixtures.progress(firstFour), UnitFixtures.stations(score: 0.9))

        XCTAssertTrue(state.isUnlocked(treff))
        XCTAssertTrue(state.missingStations(for: treff).isEmpty)
        XCTAssertNil(state.waitingAtCheckpoint)
    }

    func testCheckpointCountsFromSeventyPercent() throws {
        let next = try lesson("a1_u2_l1")

        let failed = played(0.69)
        XCTAssertFalse(failed.isCompleted(treff.id))
        XCTAssertFalse(failed.isUnlocked(next))

        let passed = played(0.7)
        XCTAssertTrue(passed.isCompleted(treff.id))
        XCTAssertTrue(passed.isUnlocked(next))
    }

    // MARK: - Bestandsschutz und Postkarte

    func testExistingLearnersSkipTheCheckpoint() {
        let before = UnitFixtures.progress(firstFour + ["a1_u2_l1"])

        let skipped = snapshot(before)
        XCTAssertEqual(skipped.skippedCheckpointIDs, [treff.id])
        XCTAssertTrue(skipped.isCompleted(treff.id))
        XCTAssertEqual(skipped.nextLesson?.id, "a1_u2_l2")
        XCTAssertTrue(skipped.earnedPostcards.isEmpty)

        let passed = snapshot(before + UnitFixtures.progress([treff.id], score: 0.8))
        XCTAssertTrue(passed.skippedCheckpointIDs.isEmpty)
        XCTAssertEqual(passed.earnedPostcards.map(\.id), ["a1_u1"])

        let failed = snapshot(before + UnitFixtures.progress([treff.id], score: 0.5))
        XCTAssertEqual(failed.skippedCheckpointIDs, [treff.id])
        XCTAssertTrue(failed.earnedPostcards.isEmpty)
        XCTAssertEqual(failed.nextLesson?.id, "a1_u2_l2")
    }

    func testPostcardOnlyAfterPassedCheckpoint() {
        XCTAssertTrue(snapshot(UnitFixtures.progress(firstFour), UnitFixtures.stations()).earnedPostcards.isEmpty)
        XCTAssertTrue(played(0.69).earnedPostcards.isEmpty)
        XCTAssertEqual(played(0.7).earnedPostcards.map(\.id), ["a1_u1"])
    }

    func testUnitStationsAreTheThreeOfTheFirstUnit() throws {
        let unit = try XCTUnwrap(content.units.first { $0.id == "a1_u1" })

        XCTAssertEqual(content.grammarRules(in: unit).map(\.id).sorted(), UnitFixtures.stationIDs.sorted())
    }

    func testCourseWithoutCheckpointStaysSequential() throws {
        for direction in CourseDirection.allCases {
            let units = try UnitFixtures.real(direction).units.map { unit in
                CourseUnit(
                    id: unit.id, title: unit.title, level: unit.level, icon: unit.icon,
                    lessons: unit.lessons.filter { !$0.isCheckpoint }
                )
            }
            let course = try ContentStore(bundle: UnitFixtures.bundle, direction: direction, units: units)
            let lessons = course.orderedLessons
            // Alle Stationen gemeistert, damit die Niveau-Tore nicht mitreden.
            let grammar = UnitFixtures.stations(course.grammarRules.map(\.id))

            for done in [0, 1, 4, 5, lessons.count / 2] {
                let state = ProgressSnapshot(
                    progress: UnitFixtures.progress(lessons.prefix(done).map(\.id)),
                    grammar: grammar,
                    content: course
                )
                XCTAssertTrue(state.skippedCheckpointIDs.isEmpty, "\(direction) \(done)")
                XCTAssertNil(state.waitingAtCheckpoint, "\(direction) \(done)")
                XCTAssertEqual(
                    lessons.filter { state.isUnlocked($0) }.map(\.id),
                    lessons.prefix(done + 1).map(\.id),
                    "\(direction) \(done)"
                )
            }
        }
    }

    // MARK: - Straße

    private func map(_ progress: [LessonProgress], _ grammar: [GrammarProgress] = []) -> RoadMap {
        RoadMap(
            content: content,
            snapshot: snapshot(progress, grammar),
            earnedLevels: [],
            lessonScores: Dictionary(uniqueKeysWithValues: progress.map { ($0.lessonID, $0.bestScore) }),
            challengeScores: [:]
        )
    }

    private func treffStop(_ map: RoadMap) throws -> RoadStop {
        let stop = try XCTUnwrap(map.stop(id: "lesson:a1_u1_treff"))
        XCTAssertTrue(stop.isCheckpoint)
        return stop
    }

    func testRoadMapParksBeforeWaitingCheckpoint() throws {
        let road = map(UnitFixtures.progress(firstFour))
        let stop = try treffStop(road)

        let waiting = try XCTUnwrap(road.waitingStopIndex)
        XCTAssertEqual(road.stops[waiting].id, stop.id)
        XCTAssertNil(road.currentStopIndex)
        XCTAssertEqual(road.carSlot, stop.slot - RoadMap.parkingOffset)
        XCTAssertNotEqual(road.carSlot, road.finishSlot - RoadMap.parkingOffset)
    }

    func testRoadMapStatesOfTheCheckpoint() throws {
        let open = map(UnitFixtures.progress(firstFour), UnitFixtures.stations())
        XCTAssertEqual(try treffStop(open).state, .current)
        XCTAssertNil(open.waitingStopIndex)

        let skipped = map(UnitFixtures.progress(firstFour + ["a1_u2_l1"]))
        XCTAssertEqual(try treffStop(skipped).state, .open)

        let done = map(UnitFixtures.progress(firstFour + [treff.id]), UnitFixtures.stations())
        XCTAssertEqual(try treffStop(done).state, .completed)
    }
}
