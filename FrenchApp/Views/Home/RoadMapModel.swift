import CoreGraphics
import Foundation

/// Die beiden Fahrbahnen des Rennens: oben Filou (Lektionen), unten Praline (Grammatik).
enum RoadLane: Equatable {
    case lessons
    case grammar
}

/// Ein Halt auf der Straße: Lektion, Vertiefung, Niveau-Prüfung oder Grammatik-Station.
struct RoadStop: Identifiable, Equatable {
    enum Kind {
        case lesson(CourseLesson)
        case challenge(ChallengeChapter)
        case exam(ExamDefinition)
        case grammar(GrammarRule)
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
    /// Lektion mindestens einmal zu 100 % gelöst — erst dann gibt es den Haken.
    var perfect = false
    /// Bestes Ergebnis einer gespielten Lektion als Punktzahl 0–100. Unter 100 steht
    /// sie statt des Hakens auf dem Button.
    var points: Int?
    /// Geschaffte Grammatik-Station, die sich zum Auffrischen meldet.
    var needsRefresh = false

    var isLesson: Bool {
        if case .lesson = kind { return true }
        return false
    }

    /// Treffpunkt am Ende einer Einheit: Hier kommen beide Straßen zusammen.
    var isCheckpoint: Bool {
        if case .lesson(let lesson) = kind { return lesson.isCheckpoint }
        return false
    }

    var lane: RoadLane {
        if case .grammar = kind { return .grammar }
        return .lessons
    }

    /// Bewusst ohne den Inhalt: Der hängt an der ID und ist teuer zu vergleichen.
    static func == (lhs: RoadStop, rhs: RoadStop) -> Bool {
        lhs.id == rhs.id && lhs.state == rhs.state && lhs.stars == rhs.stars && lhs.slot == rhs.slot
            && lhs.perfect == rhs.perfect && lhs.points == rhs.points && lhs.needsRefresh == rhs.needsRefresh
    }
}

/// Tor am Beginn eines Niveaus.
struct RoadGate: Identifiable, Equatable {
    let level: CEFRLevel
    let slot: Double
    var id: String { level.rawValue }
}

/// Ziellinie am Ende eines Niveaus — quer über beide Straßen. Erst wenn Filou und
/// Praline dort sind, geht es weiter (Prüfung, nächstes Niveau).
struct LevelGoal: Identifiable, Equatable {
    let level: CEFRLevel
    /// Position der Linie (ein halber Platz vor Vertiefung/Prüfung).
    let slot: Double
    /// Alle Lektionen des Niveaus geschafft.
    let foxArrived: Bool
    /// Alle Grammatik-Stationen des Niveaus gemeistert.
    let pigArrived: Bool
    /// Beide im Ziel (oder Zertifikat schon erworben).
    let finished: Bool
    var id: String { "goal:\(level.rawValue)" }
}

/// Die komplette Strecke — rein aus Inhalt und Fortschritt abgeleitet, ohne UI.
struct RoadMap: Equatable {
    /// Halte auf Filous Straße (Lektionen, Vertiefungen, Prüfungen).
    let stops: [RoadStop]
    /// Grammatik-Stationen auf Pralines Straße — jede unter der Lektion, die ihr Thema einführt.
    let grammarStops: [RoadStop]
    let gates: [RoadGate]
    let goals: [LevelGoal]
    /// Index der nächsten offenen Lektion; `nil`, wenn alles erledigt ist oder
    /// Filou am Ziel eines Niveaus auf die Grammatik wartet.
    let currentStopIndex: Int?
    /// Wartet Filou auf Praline: der Halt am Niveau-Ziel oder der Treffpunkt, vor dem er parkt.
    let waitingStopIndex: Int?
    /// Index der Station, vor der Praline parkt; `nil`, wenn sie an einem Ziel
    /// wartet oder alles geschafft ist.
    let pigStopIndex: Int?
    /// Wo Pralines Auto steht.
    let pigSlot: Double

    /// Mindestabstand zweier Grammatik-Stationen (in Halten).
    static let grammarSpacing = 0.55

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
                    if snapshot.skippedCheckpointIDs.contains(lesson.id) {
                        // Längst vorbei, aber für die Postkarte noch spielbar.
                        state = .open
                    } else if snapshot.isCompleted(lesson.id) {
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
                        unitStart: index == 0 ? unit : nil,
                        perfect: state == .completed && Self.isPerfect(lessonScores[lesson.id]),
                        points: state == .completed ? Self.points(for: lessonScores[lesson.id]) : nil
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
        // Ziellinien und Grammatik-Stationen pro Niveau mit Lektionen.
        var goals: [LevelGoal] = []
        var grammarStops: [RoadStop] = []
        let lessonSlots = Dictionary(
            stops.compactMap { stop -> (String, Double)? in
                if case .lesson(let lesson) = stop.kind { return (lesson.id, stop.slot) }
                return nil
            },
            uniquingKeysWith: min
        )
        for level in content.levels {
            let levelStops = stops.filter { $0.level == level }
            guard let lastLesson = levelStops.last(where: \.isLesson) else { continue }
            let goalSlot = (levelStops.first { !$0.isLesson }?.slot ?? lastLesson.slot + 1) - 0.5
            let (done, total) = snapshot.levelProgress(level)
            goals.append(LevelGoal(
                level: level,
                slot: goalSlot,
                foxArrived: done == total,
                pigArrived: snapshot.missingGrammar(level).isEmpty,
                finished: snapshot.isLevelFinished(level, earnedLevels: earnedLevels)
            ))

            let firstSlot = levelStops.first?.slot ?? goalSlot
            let placed = content.grammarRules(for: level).enumerated()
                .map { index, rule -> (rule: GrammarRule, slot: Double, order: Int) in
                    // Die Station steht dort, wo sie sich öffnet (`opensAfter` bzw. erste Lektion).
                    let slot = content.openingLesson(for: rule).flatMap { lessonSlots[$0.id] }
                    return (rule, slot ?? firstSlot, index)
                }
                .sorted { ($0.slot, $0.order) < ($1.slot, $1.order) }
            let slots = Self.spread(placed.map(\.slot), gap: Self.grammarSpacing, limit: goalSlot - 0.45)
            for (entry, slot) in zip(placed, slots) {
                let rule = entry.rule
                let state: RoadStop.State
                if snapshot.isGrammarMastered(rule.id) {
                    state = .completed
                } else if snapshot.isGrammarCovered(rule.id) {
                    state = .open
                } else {
                    state = .locked
                }
                grammarStops.append(RoadStop(
                    id: "grammar:\(rule.id)",
                    kind: .grammar(rule),
                    level: level,
                    slot: slot,
                    state: state,
                    stars: state == .completed ? Self.stars(for: snapshot.grammarScore(rule.id) ?? 1) : 0,
                    unitStart: nil,
                    needsRefresh: state == .completed && snapshot.needsRefresh(rule.id)
                ))
            }
        }

        // Praline parkt vor ihrer nächsten offenen Aufgabe — aber nie hinter einem
        // Ziel, an dem Filou noch fehlt: Ins nächste Niveau geht es nur gemeinsam.
        let finish = (stops.last?.slot ?? 0) + 1
        let nextStation = grammarStops.firstIndex { $0.state != .completed }
        var pig = nextStation.map { grammarStops[$0].slot - Self.parkingOffset } ?? finish - Self.parkingOffset
        var pigIndex = nextStation
        if let goal = goals.first(where: { !$0.finished }), goal.slot < pig {
            pig = goal.slot
            pigIndex = nil
        }
        if let index = pigIndex, grammarStops[index].state == .open {
            let stop = grammarStops[index]
            grammarStops[index] = RoadStop(
                id: stop.id, kind: stop.kind, level: stop.level, slot: stop.slot,
                state: .current, stars: 0, unitStart: nil
            )
        }
        self.grammarStops = grammarStops
        self.goals = goals
        self.pigSlot = pig
        self.pigStopIndex = pigIndex

        let current = stops.firstIndex { $0.state == .current }
        self.currentStopIndex = current
        if current == nil, let level = snapshot.waitingAtLevel {
            // Erster Halt nach den Lektionen des fertigen Niveaus (Vertiefung bzw. Prüfung),
            // sonst direkt vor der gesperrten nächsten Lektion.
            self.waitingStopIndex = stops.firstIndex { $0.level == level && !$0.isLesson }
                ?? stops.firstIndex { $0.id == "lesson:\(nextLessonID ?? "")" }
        } else if current == nil, let checkpoint = snapshot.waitingAtCheckpoint {
            self.waitingStopIndex = stops.firstIndex { $0.id == "lesson:\(checkpoint.id)" }
        } else {
            self.waitingStopIndex = nil
        }
    }

    /// Verteilt Positionen aufsteigend mit Mindestabstand; was über `limit` hinaus
    /// rutschen würde, wird von hinten wieder zusammengeschoben.
    static func spread(_ wanted: [Double], gap: Double, limit: Double) -> [Double] {
        var result: [Double] = []
        for slot in wanted {
            result.append(max(slot, (result.last ?? -.infinity) + gap))
        }
        var ceiling = limit
        for index in result.indices.reversed() {
            result[index] = min(result[index], ceiling)
            ceiling = result[index] - gap
        }
        return result
    }

    /// Ein Halt auf einer der beiden Straßen.
    func stop(id: String) -> RoadStop? {
        stops.first { $0.id == id } ?? grammarStops.first { $0.id == id }
    }

    /// 100 % richtig (mit Toleranz gegen Rundungsfehler).
    static func isPerfect(_ score: Double?) -> Bool {
        guard let score else { return false }
        return score >= 1 - 1e-9
    }

    /// Punktzahl 0–100 aus dem besten Ergebnis. Abgerundet, damit nur ein fehlerfreier
    /// Lauf 100 ergibt (99,6 % → 99).
    static func points(for score: Double?) -> Int? {
        guard let score else { return nil }
        if isPerfect(score) { return 100 }
        return min(99, max(0, Int((score * 100).rounded(.down))))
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

    /// Mittellinie von Pralines Straße (unten) und ihr Ausschlag.
    var pigY: CGFloat { height - max(92, height * 0.15) }
    var pigAmplitude: CGFloat { min(22, height * 0.04) }
    /// Mittellinie von Filous Straße und Ausschlag der Kurven.
    var midY: CGFloat { min(height * 0.5, pigY - 178) }
    var amplitude: CGFloat { min(30, height * 0.05) }
    /// Oberkante der fernen Hügel und des Vordergrunds.
    var horizonY: CGFloat { midY - max(70, height * 0.2) }
    var groundY: CGFloat { horizonY + height * 0.07 }

    private static let waveLength = 0.85
    /// Pralines Straße schwingt versetzt — die beiden Bahnen kommen sich näher und
    /// gehen wieder auseinander.
    private static let pigPhase = 2.1

    func x(_ slot: Double) -> CGFloat {
        CGFloat(slot + 0.5) * spacing
    }

    func point(_ slot: Double, lane: RoadLane = .lessons) -> CGPoint {
        switch lane {
        case .lessons:
            return CGPoint(x: x(slot), y: midY + amplitude * CGFloat(sin(slot * Self.waveLength)))
        case .grammar:
            return CGPoint(x: x(slot), y: pigY + pigAmplitude * CGFloat(sin(slot * Self.waveLength + Self.pigPhase)))
        }
    }

    /// Steigung der Straße als Winkel (Radiant, positiv = bergab nach rechts).
    func angle(_ slot: Double, lane: RoadLane = .lessons) -> Double {
        let slope: Double
        switch lane {
        case .lessons:
            slope = Double(amplitude) * Self.waveLength * cos(slot * Self.waveLength)
        case .grammar:
            slope = Double(pigAmplitude) * Self.waveLength * cos(slot * Self.waveLength + Self.pigPhase)
        }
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
