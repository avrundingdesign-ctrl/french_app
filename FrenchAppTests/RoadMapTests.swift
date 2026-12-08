import XCTest
@testable import FrenchApp

/// Straßen-Lernpfad: Reihenfolge und Zustand der Halte, Parkposition des Autos,
/// Verlauf der Straße und die synthetisierten Soundeffekte.
final class RoadMapTests: XCTestCase {
    private func makeMap(
        _ content: ContentStore,
        completed: [CourseLesson] = [],
        scores: [String: Double] = [:],
        earned: Set<CEFRLevel> = [],
        challengeScores: [String: Double] = [:],
        mastered: [GrammarRule] = []
    ) -> RoadMap {
        let progress = completed.map { LessonProgress(lessonID: $0.id, bestScore: scores[$0.id] ?? 1.0) }
        let grammar = mastered.map { GrammarProgress(ruleID: $0.id, bestScore: 1.0) }
        return RoadMap(
            content: content,
            snapshot: ProgressSnapshot(progress: progress, grammar: grammar, earnedLevels: earned, content: content),
            earnedLevels: earned,
            lessonScores: Dictionary(uniqueKeysWithValues: progress.map { ($0.lessonID, $0.bestScore) }),
            challengeScores: challengeScores
        )
    }

    private func lessonIDs(_ map: RoadMap) -> [String] {
        map.stops.compactMap { stop in
            if case .lesson(let lesson) = stop.kind { return lesson.id }
            return nil
        }
    }

    // MARK: - Aufbau

    func testStopsFollowCourseOrderInBothDirections() {
        for direction in CourseDirection.allCases {
            let content = ContentStore.store(for: direction)
            let map = makeMap(content)

            XCTAssertEqual(lessonIDs(map), content.orderedLessons.map(\.id), "\(direction): Lektionsreihenfolge")
            XCTAssertEqual(Set(map.stops.map(\.id)).count, map.stops.count, "\(direction): Halt-IDs eindeutig")

            // Jede Prüfung und jede Vertiefung hat genau einen Halt.
            let exams = map.stops.filter { if case .exam = $0.kind { return true } else { return false } }
            let challenges = map.stops.filter { if case .challenge = $0.kind { return true } else { return false } }
            XCTAssertEqual(exams.count, content.exams.count, "\(direction): Prüfungen")
            XCTAssertEqual(challenges.count, content.challengeByLevel.count, "\(direction): Vertiefungen")

            // Plätze steigen streng an — die Strecke läuft von links nach rechts.
            let slots = (map.stops.map(\.slot) + map.gates.map(\.slot)).sorted()
            XCTAssertEqual(Set(slots).count, slots.count, "\(direction): kein Platz doppelt belegt")
            XCTAssertEqual(map.stops.map(\.slot), map.stops.map(\.slot).sorted())
        }
    }

    func testEveryLevelStartsWithAGateAndEveryUnitWithASign() {
        let content = ContentStore.shared
        let map = makeMap(content)

        // Tore: alle Niveaus mit Lektionen, danach die reinen Prüfungs-Niveaus (C1).
        let examOnly = content.exams.map(\.level).filter { !content.levels.contains($0) }.sorted()
        XCTAssertEqual(map.gates.map(\.level), content.levels + examOnly)

        let signs = map.stops.compactMap(\.unitStart).map(\.id)
        XCTAssertEqual(signs, content.units.map(\.id))

        for gate in map.gates {
            let firstStop = map.stops.first { $0.slot > gate.slot }
            XCTAssertEqual(firstStop?.level, gate.level, "Hinter dem Tor \(gate.level.rawValue) beginnt dessen Niveau")
            XCTAssertEqual(map.level(atSlot: gate.slot), gate.level)
        }
    }

    // MARK: - Zustände und Auto

    func testFreshCourseParksCarBeforeFirstLesson() throws {
        let map = makeMap(.shared)
        let index = try XCTUnwrap(map.currentStopIndex)

        XCTAssertEqual(map.stops[index].id, "lesson:\(ContentStore.shared.orderedLessons[0].id)")
        XCTAssertEqual(map.carSlot, map.stops[index].slot - RoadMap.parkingOffset)
        XCTAssertEqual(map.stops.filter { $0.state == .current }.count, 1)
        XCTAssertTrue(map.stops.dropFirst().allSatisfy { $0.state == .locked }, "Alles hinter der ersten Lektion ist gesperrt")
    }

    func testCompletingALessonMovesTheCarForward() throws {
        let content = ContentStore.shared
        let lessons = content.orderedLessons
        let before = makeMap(content)
        let after = makeMap(content, completed: [lessons[0]])

        XCTAssertGreaterThan(after.carSlot, before.carSlot, "Das Auto fährt nach rechts")
        let index = try XCTUnwrap(after.currentStopIndex)
        XCTAssertEqual(after.stops[index].id, "lesson:\(lessons[1].id)")
        XCTAssertEqual(after.stops[0].state, .completed)
        XCTAssertEqual(after.stops[index + 1].state, .locked)
    }

    func testCarPassesGateWhenLevelIsFinished() throws {
        let content = ContentStore.shared
        let a1 = content.lessons(for: .a1)
        let map = makeMap(content, completed: a1, mastered: content.grammarRules(for: .a1))

        // Nächster Halt ist die erste A2-Lektion; Vertiefung und Prüfung A1 sind offen.
        let index = try XCTUnwrap(map.currentStopIndex)
        XCTAssertEqual(map.stops[index].level, .a2)
        let exam = try XCTUnwrap(map.stops.first { $0.id.hasPrefix("exam:") && $0.level == .a1 })
        XCTAssertEqual(exam.state, .open)
        let challenge = try XCTUnwrap(map.stops.first { $0.id.hasPrefix("challenge:") && $0.level == .a1 })
        XCTAssertEqual(challenge.state, .open)

        let passed = makeMap(content, completed: a1, earned: [.a1], challengeScores: [challenge.id.replacingOccurrences(of: "challenge:", with: ""): 0.9])
        // Zertifikat vorhanden: Bestandsschutz — auch ohne Grammatik-Fortschritt kein Warten.
        XCTAssertEqual(passed.stops.first { $0.id == exam.id }?.state, .completed)
        XCTAssertEqual(passed.stops.first { $0.id == challenge.id }?.state, .completed)
        XCTAssertEqual(passed.stops.first { $0.id == challenge.id }?.stars, 2)
    }

    func testFoxWaitsAtLevelGoalForGrammar() throws {
        let content = ContentStore.shared
        let a1 = content.lessons(for: .a1)
        let map = makeMap(content, completed: a1)

        // Alle A1-Lektionen fertig, aber keine Grammatik: Filou parkt am A1-Ziel.
        XCTAssertNil(map.currentStopIndex)
        let waiting = try XCTUnwrap(map.waitingStopIndex)
        XCTAssertEqual(map.stops[waiting].level, .a1)
        XCTAssertFalse(map.stops[waiting].isLesson)
        XCTAssertEqual(map.carSlot, map.stops[waiting].slot - RoadMap.parkingOffset)

        let exam = try XCTUnwrap(map.stops.first { $0.id.hasPrefix("exam:") && $0.level == .a1 })
        XCTAssertEqual(exam.state, .locked)
        let firstA2 = try XCTUnwrap(map.stops.first { $0.isLesson && $0.level == .a2 })
        XCTAssertEqual(firstA2.state, .locked, "A2 wartet, bis Praline auch im Ziel ist")
    }

    func testFinishedCourseParksAtTheFlag() {
        let content = ContentStore.shared
        let map = makeMap(content, completed: content.orderedLessons, mastered: content.grammarRules)

        XCTAssertNil(map.currentStopIndex)
        XCTAssertEqual(map.carSlot, map.finishSlot - RoadMap.parkingOffset)
        XCTAssertGreaterThan(map.finishSlot, map.lastSlot)
    }

    func testStarsReflectBestScore() {
        XCTAssertEqual(RoadMap.stars(for: nil), 0)
        XCTAssertEqual(RoadMap.stars(for: 0.5), 1)
        XCTAssertEqual(RoadMap.stars(for: 0.8), 2)
        XCTAssertEqual(RoadMap.stars(for: 1.0), 3)

        let content = ContentStore.shared
        let first = content.orderedLessons[0]
        let map = makeMap(content, completed: [first], scores: [first.id: 0.85])
        XCTAssertEqual(map.stops[0].stars, 2)
        XCTAssertEqual(map.stops[1].stars, 0, "Offene Halte zeigen keine Sterne")
    }

    // MARK: - Geometrie

    func testRoadRunsLeftToRightAndIsContinuous() {
        let geometry = RoadGeometry(height: 640)
        var previous = geometry.point(-0.5)
        var slot = -0.5
        while slot < 120 {
            slot += 0.05
            let point = geometry.point(slot)
            XCTAssertGreaterThan(point.x, previous.x, "x wächst mit dem Platz")
            XCTAssertLessThan(abs(point.y - previous.y), 6, "keine Sprünge in der Kurve")
            XCTAssertLessThanOrEqual(abs(point.y - geometry.midY), geometry.amplitude + 0.001)
            previous = point
        }
    }

    func testChunksCoverTheWholeRoad() {
        let geometry = RoadGeometry(height: 640)
        let map = makeMap(.shared)
        let count = geometry.chunkCount(finishSlot: map.finishSlot)
        let width = geometry.totalWidth(finishSlot: map.finishSlot)

        XCTAssertGreaterThan(width, geometry.x(map.finishSlot), "Die Zielflagge liegt innerhalb der Karte")
        XCTAssertGreaterThanOrEqual(CGFloat(count) * geometry.chunkWidth, width)

        // Jeder Halt liegt in genau einem Abschnitt.
        for stop in map.stops {
            let owners = (0..<count).filter { geometry.slotRange(chunk: $0).contains(stop.slot) }
            XCTAssertEqual(owners.count, 1, "Halt \(stop.id)")
            let range = geometry.slotRange(chunk: owners[0])
            XCTAssertEqual(geometry.x(range.lowerBound), CGFloat(owners[0]) * geometry.chunkWidth, accuracy: 0.001)
        }
    }

    // MARK: - Sounds

    func testEverySoundIsAValidWavFile() {
        for sound in SoundFX.Sound.allCases {
            let data = SoundFX.wavData(for: sound)
            let samples = SoundFX.samples(for: sound)

            XCTAssertEqual(String(decoding: data.prefix(4), as: UTF8.self), "RIFF", "\(sound)")
            XCTAssertEqual(String(decoding: data[8..<12], as: UTF8.self), "WAVE", "\(sound)")
            XCTAssertEqual(data.count, 44 + samples.count * 2, "\(sound): Header + 16-Bit-Mono")

            let peak = samples.map { abs(Int($0)) }.max() ?? 0
            XCTAssertGreaterThan(peak, 2_000, "\(sound) ist hörbar")
            XCTAssertLessThan(peak, 32_001, "\(sound) übersteuert nicht")
            XCTAssertLessThan(Double(samples.count) / SoundFX.sampleRate, 2.0, "\(sound) bleibt kurz")
            // Kein Knackser am Ende: der letzte Wert liegt bei Null.
            XCTAssertLessThan(abs(Int(samples.last ?? 0)), 600, "\(sound) klingt sauber aus")
        }
    }
}
