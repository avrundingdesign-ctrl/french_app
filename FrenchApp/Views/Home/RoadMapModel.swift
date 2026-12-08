import CoreGraphics
import Foundation

/// Ein Halt auf der Straße: Lektion, Vertiefung oder Niveau-Prüfung.
struct RoadStop: Identifiable, Equatable {
    enum Kind {
        case lesson(CourseLesson)
        case challenge(ChallengeChapter)
        case exam(ExamDefinition)
    }

    enum State: Equatable {
        /// Erledigt (Lektion abgeschlossen, Prüfung bestanden, Vertiefung gespielt).
        case completed
        /// Die nächste Lektion — hier parkt das Auto.
        case current
        /// Offen, aber nicht der nächste Schritt (Prüfungen, Vertiefungen, `--unlock-all`).
        case open
        case locked
    }

    let id: String
    let kind: Kind
    let level: CEFRLevel
    /// Position auf der Straße in Halt-Abständen.
    let slot: Double
    let state: State
    /// 0–3 Sterne aus dem besten Ergebnis (nur erledigte Lektionen/Vertiefungen).
    let stars: Int
    /// Bei der ersten Lektion einer Einheit: die Einheit für den Wegweiser.
    let unitStart: CourseUnit?

    var isLesson: Bool {
        if case .lesson = kind { return true }
        return false
    }

    /// Bewusst ohne den Inhalt: Der hängt an der ID und ist teuer zu vergleichen.
    static func == (lhs: RoadStop, rhs: RoadStop) -> Bool {
        lhs.id == rhs.id && lhs.state == rhs.state && lhs.stars == rhs.stars && lhs.slot == rhs.slot
    }
}

/// Tor am Beginn eines Niveaus.
struct RoadGate: Identifiable, Equatable {
    let level: CEFRLevel
    let slot: Double
    var id: String { level.rawValue }
}

/// Die komplette Strecke — rein aus Inhalt und Fortschritt abgeleitet, ohne UI.
struct RoadMap: Equatable {
    let stops: [RoadStop]
    let gates: [RoadGate]
    /// Index der nächsten offenen Lektion; `nil`, wenn alles erledigt ist oder
    /// Filou am Ziel eines Niveaus auf die Grammatik wartet.
    let currentStopIndex: Int?
    /// Wartet Filou auf Praline: der Halt am Niveau-Ziel, vor dem er parkt.
    let waitingStopIndex: Int?

    /// Abstand des parkenden Autos vor seinem Halt (in Halt-Abständen).
    static let parkingOffset = 0.5

    init(
        content: ContentStore,
        snapshot: ProgressSnapshot,
        earnedLevels: Set<CEFRLevel>,
        lessonScores: [String: Double],
        challengeScores: [String: Double]
    ) {
        var stops: [RoadStop] = []
        var gates: [RoadGate] = []
        var slot = 0.0
        let nextLessonID = snapshot.nextLesson?.id

        func appendExam(_ exam: ExamDefinition) {
            let passed = earnedLevels.contains(exam.level)
            let unlocked = snapshot.isExamUnlocked(exam.level, earnedLevels: earnedLevels)
            stops.append(RoadStop(
                id: "exam:\(exam.id)",
                kind: .exam(exam),
                level: exam.level,
                slot: slot,
                state: passed ? .completed : (unlocked ? .open : .locked),
                stars: 0,
                unitStart: nil
            ))
            slot += 1
        }

        for level in content.levels {
            gates.append(RoadGate(level: level, slot: slot))
            slot += 1

            for unit in content.units where unit.level == level {
                for (index, lesson) in unit.lessons.enumerated() {
                    let state: RoadStop.State
                    if snapshot.isCompleted(lesson.id) {
                        state = .completed
                    } else if lesson.id == nextLessonID, snapshot.isUnlocked(lesson) {
                        state = .current
                    } else {
                        state = snapshot.isUnlocked(lesson) ? .open : .locked
                    }
                    stops.append(RoadStop(
                        id: "lesson:\(lesson.id)",
                        kind: .lesson(lesson),
                        level: level,
                        slot: slot,
                        state: state,
                        stars: state == .completed ? Self.stars(for: lessonScores[lesson.id]) : 0,
                        unitStart: index == 0 ? unit : nil
                    ))
                    slot += 1
                }
            }

            if let chapter = content.challengeByLevel[level] {
                let score = challengeScores[chapter.id]
                let unlocked = snapshot.isExamUnlocked(level, earnedLevels: earnedLevels)
                stops.append(RoadStop(
                    id: "challenge:\(chapter.id)",
                    kind: .challenge(chapter),
                    level: level,
                    slot: slot,
                    state: score != nil ? .completed : (unlocked ? .open : .locked),
                    stars: Self.stars(for: score),
                    unitStart: nil
                ))
                slot += 1
            }

            if let exam = content.examByLevel[level] {
                appendExam(exam)
            }
        }

        // Niveaus ohne Lektionen (C1): nur Tor und Prüfung, ganz am Ende.
        let examOnly = content.exams
            .filter { !content.levels.contains($0.level) }
            .sorted { $0.level < $1.level }
        for exam in examOnly {
            gates.append(RoadGate(level: exam.level, slot: slot))
            slot += 1
            appendExam(exam)
        }

        self.stops = stops
        self.gates = gates
        let current = stops.firstIndex { $0.state == .current }
        self.currentStopIndex = current
        if current == nil, let level = snapshot.waitingAtLevel {
            // Erster Halt nach den Lektionen des fertigen Niveaus (Vertiefung bzw. Prüfung),
            // sonst direkt vor der gesperrten nächsten Lektion.
            self.waitingStopIndex = stops.firstIndex { $0.level == level && !$0.isLesson }
                ?? stops.firstIndex { $0.id == "lesson:\(nextLessonID ?? "")" }
        } else {
            self.waitingStopIndex = nil
        }
    }

    static func stars(for score: Double?) -> Int {
        guard let score else { return 0 }
        if score >= 0.95 { return 3 }
        if score >= 0.8 { return 2 }
        return 1
    }

    /// Letzter belegter Platz; dahinter steht die Zielflagge.
    var lastSlot: Double { stops.last?.slot ?? 0 }
    var finishSlot: Double { lastSlot + 1 }

    /// Wo das Auto stehen soll: vor dem aktuellen Halt bzw. am Niveau-Ziel, an dem
    /// Filou wartet, sonst an der Zielflagge.
    var carSlot: Double {
        if let index = currentStopIndex ?? waitingStopIndex {
            return stops[index].slot - Self.parkingOffset
        }
        return finishSlot - Self.parkingOffset
    }

    /// Niveau an einer Stelle der Strecke (bestimmt Kulisse und Farben).
    func level(atSlot slot: Double) -> CEFRLevel {
        var result = gates.first?.level ?? .a1
        for gate in gates where gate.slot - 0.5 <= slot {
            result = gate.level
        }
        return result
    }
}

/// Verlauf der Straße: stetige Abbildung Platz → Punkt, damit das Auto der
/// Kurve auch zwischen zwei Halten folgt.
struct RoadGeometry: Equatable {
    /// Abstand zweier Halte.
    var spacing: CGFloat = 150
    /// Höhe der Karte.
    var height: CGFloat
    /// Plätze pro gezeichnetem Abschnitt.
    static let slotsPerChunk = 4

    var chunkWidth: CGFloat { spacing * CGFloat(Self.slotsPerChunk) }

    /// Mittellinie der Straße und Ausschlag der Kurven.
    var midY: CGFloat { height * 0.6 }
    var amplitude: CGFloat { min(46, height * 0.075) }
    /// Oberkante der fernen Hügel und des Vordergrunds.
    var horizonY: CGFloat { height * 0.36 }
    var groundY: CGFloat { height * 0.43 }

    private static let waveLength = 0.85

    func x(_ slot: Double) -> CGFloat {
        CGFloat(slot + 0.5) * spacing
    }

    func point(_ slot: Double) -> CGPoint {
        CGPoint(x: x(slot), y: midY + amplitude * CGFloat(sin(slot * Self.waveLength)))
    }

    /// Steigung der Straße als Winkel (Radiant, positiv = bergab nach rechts).
    func angle(_ slot: Double) -> Double {
        let slope = Double(amplitude) * Self.waveLength * cos(slot * Self.waveLength)
        return atan2(slope, Double(spacing))
    }

    func chunkCount(finishSlot: Double) -> Int {
        Int((totalWidth(finishSlot: finishSlot) / chunkWidth).rounded(.up))
    }

    /// Die Karte endet kurz hinter der Zielflagge (nicht erst am Abschnittsende).
    func totalWidth(finishSlot: Double) -> CGFloat {
        x(finishSlot) + spacing * 0.8
    }

    /// Plätze, die ein Abschnitt abdeckt (halboffen).
    func slotRange(chunk: Int) -> Range<Double> {
        let first = Double(chunk * Self.slotsPerChunk) - 0.5
        return first..<(first + Double(Self.slotsPerChunk))
    }
}
