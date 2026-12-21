import Foundation

/// Abgeleiteter Fortschritt: Freischaltung, Niveau-Statistik, Grammatik-Status.
/// Bewusst zustandslos — Quelle sind immer die aktuellen `LessonProgress`- und
/// `GrammarProgress`-Einträge plus die erworbenen Zertifikate.
///
/// Das „Rennen“: Filou (Lektionen) und das Schweinchen (Grammatik-Stationen) müssen
/// am Ende jedes Niveaus gemeinsam im Ziel sein. Erst dann öffnen sich die
/// Niveau-Prüfung und die erste Lektion des nächsten Niveaus.
struct ProgressSnapshot {
    /// Geschaffte Lektionen. Ein Treffpunkt zählt erst ab `Checkpoint.threshold` — oder
    /// wenn eine spätere Lektion schon geschafft ist (`skippedCheckpointIDs`).
    let completedLessonIDs: Set<String>
    /// Treffpunkte, an denen der Lernende vor ihrer Einführung schon vorbei war
    /// (Bestandsschutz): Sie halten nichts auf, sind aber weiter spielbar.
    let skippedCheckpointIDs: Set<String>
    /// Bester Score pro Grammatik-Station (Regel-ID).
    let grammarScores: [String: Double]
    /// Geschaffte Stationen, die sich gerade zum Auffrischen melden (Regel-IDs).
    let refreshRules: Set<String>
    /// Niveaus mit erworbenem Zertifikat (nur die aktive Kursrichtung).
    let earnedLevels: Set<CEFRLevel>
    private let content: ContentStore

    init(
        progress: [LessonProgress],
        grammar: [GrammarProgress] = [],
        earnedLevels: Set<CEFRLevel> = [],
        content: ContentStore,
        now: Date = .now
    ) {
        let passed = Set(progress.filter { entry in
            guard content.lessonByID[entry.lessonID]?.isCheckpoint == true else { return true }
            return Checkpoint.isPassed(entry.bestScore)
        }.map(\.lessonID))
        var skipped = Set<String>()
        if let last = content.orderedLessons.lastIndex(where: { passed.contains($0.id) }) {
            skipped = Set(content.orderedLessons[..<last].filter(\.isCheckpoint).map(\.id)).subtracting(passed)
        }
        self.completedLessonIDs = passed.union(skipped)
        self.skippedCheckpointIDs = skipped
        self.grammarScores = Dictionary(grammar.map { ($0.ruleID, $0.bestScore) }, uniquingKeysWith: max)
        self.refreshRules = Set(grammar.filter { $0.needsRefresh(at: now) }.map(\.ruleID))
        self.earnedLevels = earnedLevels
        self.content = content
    }

    func isCompleted(_ lessonID: String) -> Bool {
        completedLessonIDs.contains(lessonID)
    }

    /// Dev-Flag für Reviews/Screenshots: hebt die sequenzielle Freischaltung auf.
    static let unlockAllOverride = ProcessInfo.processInfo.arguments.contains("--unlock-all")
    /// Dev-Flag für Screenshots: alle Grammatik-Stationen gelten als gemeistert.
    static let grammarMasteredOverride = ProcessInfo.processInfo.arguments.contains("--grammar-mastered")

    // MARK: - Lektionen

    /// Sequenzielle Freischaltung (Spec §7): offen, wenn erste Lektion des Kurses
    /// oder die vorherige Lektion abgeschlossen ist. Abgeschlossene bleiben offen.
    /// Am Eingang eines neuen Niveaus wartet Filou zusätzlich, bis das vorherige
    /// Niveau komplett ist (Lektionen + Grammatik) — die Sperre greift nur dort,
    /// wer schon mitten im Niveau ist, wird nicht zurückgeworfen.
    func isUnlocked(_ lesson: CourseLesson) -> Bool {
        if Self.unlockAllOverride { return true }
        if isCompleted(lesson.id) { return true }
        guard let previous = content.lesson(before: lesson) else { return true }
        guard isCompleted(previous.id) else { return false }
        if !missingStations(for: lesson).isEmpty { return false }
        if let gate = levelGate(before: lesson) {
            return isLevelFinished(gate)
        }
        return true
    }

    /// Das Niveau, auf dessen Abschluss eine Lektion warten muss — nur bei der
    /// ersten Lektion eines Niveaus, sonst nil.
    func levelGate(before lesson: CourseLesson) -> CEFRLevel? {
        guard let previous = content.lesson(before: lesson),
              let previousLevel = content.unitByLessonID[previous.id]?.level,
              let level = content.unitByLessonID[lesson.id]?.level,
              previousLevel != level
        else { return nil }
        return previousLevel
    }

    /// Die nächste noch nicht abgeschlossene Lektion (kann hinter einem
    /// Niveau-Ziel noch gesperrt sein, siehe `waitingAtLevel`).
    var nextLesson: CourseLesson? {
        content.orderedLessons.first { !isCompleted($0.id) }
    }

    /// Filou steht am Ziel dieses Niveaus und wartet auf die Grammatik.
    var waitingAtLevel: CEFRLevel? {
        guard let next = nextLesson, !isUnlocked(next) else { return nil }
        return levelGate(before: next)
    }

    // MARK: - Treffpunkt

    /// Stationen der Einheit, die für ihren Treffpunkt noch fehlen; leer bei allen
    /// anderen Lektionen.
    func missingStations(for lesson: CourseLesson) -> [GrammarRule] {
        guard lesson.isCheckpoint, let unit = content.unitByLessonID[lesson.id] else { return [] }
        return content.grammarRules(in: unit).filter { !isGrammarMastered($0.id) }
    }

    /// Filou steht vor diesem Treffpunkt und wartet auf Pralines Stationen.
    var waitingAtCheckpoint: CourseLesson? {
        guard let next = nextLesson, next.isCheckpoint, !isUnlocked(next) else { return nil }
        if let previous = content.lesson(before: next), !isCompleted(previous.id) { return nil }
        return next
    }

    /// Treffpunkt wirklich gespielt und geschafft (nicht nur übersprungen).
    func isCheckpointPassed(_ lesson: CourseLesson) -> Bool {
        lesson.isCheckpoint && isCompleted(lesson.id) && !skippedCheckpointIDs.contains(lesson.id)
    }

    /// Einheiten, deren Postkarte verdient ist.
    var earnedPostcards: [CourseUnit] {
        content.units.filter { unit in
            unit.postcard != nil && unit.lessons.contains(where: isCheckpointPassed)
        }
    }

    // MARK: - Niveau

    func levelProgress(_ level: CEFRLevel) -> (done: Int, total: Int) {
        let lessons = content.lessons(for: level)
        let done = lessons.filter { isCompleted($0.id) }.count
        return (done, lessons.count)
    }

    // MARK: - Grammatik

    /// Eine Grammatikregel gilt als behandelt — ihre Station ist offen —, sobald die
    /// Lektion geschafft ist, nach der sie sich öffnet (`opensAfter`, sonst eine
    /// verknüpfte Lektion).
    func isGrammarCovered(_ ruleID: String) -> Bool {
        if Self.unlockAllOverride { return true }
        if let opening = content.grammarByID[ruleID]?.opensAfter {
            return isCompleted(opening)
        }
        return content.lessons(covering: ruleID).contains { isCompleted($0.id) }
    }

    var coveredGrammarCount: Int {
        content.grammarRules.filter { isGrammarCovered($0.id) }.count
    }

    func grammarScore(_ ruleID: String) -> Double? {
        grammarScores[ruleID]
    }

    /// Station gemeistert: bester Lauf erreicht `GrammarMastery.threshold`.
    func isGrammarMastered(_ ruleID: String) -> Bool {
        if Self.grammarMasteredOverride { return true }
        return GrammarMastery.isMastered(grammarScores[ruleID])
    }

    /// Geschafft, aber eine Weile her: Die Station bietet eine kurze Runde an.
    func needsRefresh(_ ruleID: String) -> Bool {
        refreshRules.contains(ruleID)
    }

    var masteredGrammarCount: Int {
        content.grammarRules.filter { isGrammarMastered($0.id) }.count
    }

    func grammarProgress(_ level: CEFRLevel) -> (done: Int, total: Int) {
        let rules = content.grammarRules(for: level)
        return (rules.filter { isGrammarMastered($0.id) }.count, rules.count)
    }

    /// Noch nicht gemeisterte Stationen eines Niveaus (Kursreihenfolge).
    func missingGrammar(_ level: CEFRLevel) -> [GrammarRule] {
        content.grammarRules(for: level).filter { !isGrammarMastered($0.id) }
    }

    // MARK: - Niveau-Ziel & Prüfung

    /// Beide im Ziel: alle Lektionen und alle Grammatik-Stationen des Niveaus geschafft.
    /// Ein schon erworbenes Zertifikat zählt immer als fertig (Bestandsschutz).
    func isLevelFinished(_ level: CEFRLevel, earnedLevels extra: Set<CEFRLevel> = []) -> Bool {
        if earnedLevels.contains(level) || extra.contains(level) { return true }
        let (done, total) = levelProgress(level)
        guard total > 0, done == total else { return false }
        return missingGrammar(level).isEmpty
    }

    /// Die Niveau-Prüfung öffnet sich, sobald das Niveau fertig ist (Lektionen +
    /// Grammatik). Niveaus ohne Lektionen (C1) schaltet das Zertifikat des
    /// vorherigen Niveaus frei.
    func isExamUnlocked(_ level: CEFRLevel, earnedLevels extra: Set<CEFRLevel> = []) -> Bool {
        let earned = earnedLevels.union(extra)
        let (_, total) = levelProgress(level)
        if total > 0 { return isLevelFinished(level, earnedLevels: earned) }
        guard let previous = CEFRLevel.allCases.filter({ $0 < level }).max() else {
            return false
        }
        return earned.contains(previous)
    }
}
