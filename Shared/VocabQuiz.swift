import Foundation

// Vokabel-Quiz fürs Widget (Sperrbildschirm, Home-Bildschirm, StandBy).
//
// Diese Datei gehört zu App UND Widget-Erweiterung: Die App schreibt den
// Wort-Pool, das Widget stellt daraus Fragen und merkt sich die Antworten.
// Alles hier ist pur (kein WidgetKit, kein SwiftData) und damit testbar.

/// Ein Wort im Widget-Pool, schon in Abfragerichtung aufgelöst.
struct VocabQuizWord: Codable, Hashable {
    let id: String
    /// Lernsprache — wird abgefragt („le chien").
    let prompt: String
    /// Muttersprache — die richtige Antwort („der Hund").
    let answer: String
    /// Wortart (PartOfSpeech.rawValue), damit falsche Antworten zur richtigen passen.
    let pos: String
    /// In einer Lektion oder einem Paket schon gelernt → wird abgefragt.
    /// Die übrigen Wörter dienen nur als falsche Antwortmöglichkeiten.
    let learned: Bool
}

struct VocabQuizPool: Codable, Equatable {
    /// CourseDirection.rawValue: "fr" (Französisch lernen) oder "de".
    var direction: String
    var words: [VocabQuizWord]
}

struct VocabQuizQuestion: Codable, Hashable, Identifiable {
    let id: String
    let vocabID: String
    let direction: String
    let prompt: String
    let options: [String]
    let correctIndex: Int
}

enum VocabQuizOptionMark: Equatable {
    /// Noch nicht beantwortet — antippbar.
    case open
    /// Richtige Lösung (abgehakt).
    case correct
    /// Falsch gewählt.
    case wrongChoice
    /// Nicht gewählt und nicht richtig — wird ausgegraut.
    case faded
}

/// Was ein Widget-Eintrag zu einem Zeitpunkt zeigt.
struct VocabQuizSnapshot: Equatable {
    let date: Date
    let question: VocabQuizQuestion
    let chosenIndex: Int?
    /// Ab wann die nächste Vokabel kommt (nur nach einer Antwort).
    let nextQuestionDate: Date?
    let correctCount: Int
    let answeredCount: Int

    var isAnswered: Bool { chosenIndex != nil }
    var wasCorrect: Bool { chosenIndex == question.correctIndex }

    func mark(for index: Int) -> VocabQuizOptionMark {
        guard let chosenIndex else { return .open }
        if index == question.correctIndex { return .correct }
        return index == chosenIndex ? .wrongChoice : .faded
    }

    /// Platzhalter für die Widget-Galerie.
    static let placeholder = VocabQuizSnapshot(
        date: .now,
        question: VocabQuizQuestion(
            id: "placeholder",
            vocabID: "starter_chien",
            direction: "fr",
            prompt: "le chien",
            options: ["der Hund", "die Katze", "das Sofa"],
            correctIndex: 0
        ),
        chosenIndex: nil,
        nextQuestionDate: nil,
        correctCount: 0,
        answeredCount: 0
    )
}

enum VocabQuiz {
    /// Nach einer Antwort kommt die nächste Vokabel erst nach dieser Pause.
    static let newQuestionDelay: TimeInterval = 10 * 60

    /// Tipp aufs Widget, der nicht als Antwort ankommt — bei gesperrtem iPhone
    /// schaltet iOS die Knöpfe ab und öffnet stattdessen die App. Mit diesem
    /// Link zeigt die App dann sofort dieselbe Frage zum Beantworten.
    static let deepLink = URL(string: "frenchapp://vokabel-quiz")!

    static func isDeepLink(_ url: URL) -> Bool {
        url.scheme == deepLink.scheme && url.host == deepLink.host
    }
    static let optionCount = 3
    static let recentLimit = 30
    static let missedLimit = 20

    /// Neue Frage aus dem Pool. Gelernte Wörter werden bevorzugt abgefragt,
    /// zuletzt gezeigte gemieden, falsch beantwortete kommen öfter wieder.
    static func makeQuestion(
        pool: VocabQuizPool,
        recent: [String] = [],
        missed: [String] = [],
        using rng: inout some RandomNumberGenerator
    ) -> VocabQuizQuestion? {
        let learned = pool.words.filter(\.learned)
        let candidates = learned.count >= 4 ? learned : pool.words
        guard !candidates.isEmpty else { return nil }

        // Abstand zu den letzten Fragen — aber nur so viel, wie der Pool hergibt.
        let blocked = Set(recent.suffix(min(recent.count, candidates.count / 2)))
        let fresh = candidates.filter { !blocked.contains($0.id) }

        // Falsch beantwortete Wörter: jede dritte Frage, sobald sie nicht
        // gerade erst dran waren.
        let lastFew = Set(recent.suffix(3))
        let missedSet = Set(missed)
        let retry = candidates.filter { missedSet.contains($0.id) && !lastFew.contains($0.id) }

        let word: VocabQuizWord?
        if !retry.isEmpty, Int.random(in: 0..<3, using: &rng) == 0 {
            word = retry.randomElement(using: &rng)
        } else {
            word = (fresh.isEmpty ? candidates : fresh).randomElement(using: &rng)
        }
        guard let word,
              let distractors = distractors(for: word, in: pool.words, using: &rng)
        else { return nil }

        var options = [word.answer] + distractors
        options.shuffle(using: &rng)
        guard let correctIndex = options.firstIndex(of: word.answer) else { return nil }
        return VocabQuizQuestion(
            id: UUID().uuidString,
            vocabID: word.id,
            direction: pool.direction,
            prompt: word.prompt,
            options: options,
            correctIndex: correctIndex
        )
    }

    /// Falsche Antwortmöglichkeiten: bevorzugt gleiche Wortart, nie die
    /// richtige Antwort und keine doppelten Texte.
    static func distractors(
        for word: VocabQuizWord,
        in words: [VocabQuizWord],
        using rng: inout some RandomNumberGenerator
    ) -> [String]? {
        let needed = optionCount - 1
        var seen: Set<String> = [normalized(word.answer)]
        let others = words.filter { $0.id != word.id && $0.prompt != word.prompt }
        let samePOS = others.filter { $0.pos == word.pos }
        var result: [String] = []
        for candidate in samePOS.shuffled(using: &rng) + others.shuffled(using: &rng) {
            let key = normalized(candidate.answer)
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(candidate.answer)
            if result.count == needed { return result }
        }
        return nil
    }

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - Zustand

/// Persistierter Widget-Zustand: aktuelle Frage, Antwort, vorbereitete
/// nächste Frage und eine kleine Statistik.
struct VocabQuizState: Codable, Equatable {
    var current: VocabQuizQuestion?
    var chosenIndex: Int?
    var answeredAt: Date?
    /// Wird nach einer Antwort vorbereitet und erscheint per Timeline-Eintrag
    /// genau `newQuestionDelay` später — ohne dass das Widget dafür neu laden muss.
    var next: VocabQuizQuestion?
    var recentVocabIDs: [String] = []
    var missedVocabIDs: [String] = []
    var correctCount = 0
    var answeredCount = 0

    var isAnswered: Bool { chosenIndex != nil }

    var nextQuestionDate: Date? {
        answeredAt?.addingTimeInterval(VocabQuiz.newQuestionDelay)
    }

    /// Bringt den Zustand auf `now`: Nach der Pause wird die vorbereitete Frage
    /// aktiv, fehlende Fragen werden erzeugt, Fragen einer anderen
    /// Kursrichtung verworfen.
    mutating func refresh(now: Date, pool: VocabQuizPool, using rng: inout some RandomNumberGenerator) {
        if let date = nextQuestionDate, now >= date { advance() }
        if let current, current.direction != pool.direction {
            self.current = nil
            chosenIndex = nil
            answeredAt = nil
        }
        if let next, next.direction != pool.direction { self.next = nil }
        if current == nil { current = makeQuestion(pool: pool, using: &rng) }
        if isAnswered, next == nil { next = makeQuestion(pool: pool, using: &rng) }
    }

    /// Antwort aus dem Widget. Zählt nur für die Frage, die gerade offen ist —
    /// ein Tipp auf ein veraltetes Widget wird ignoriert.
    @discardableResult
    mutating func answer(questionID: String, choice: Int, now: Date) -> Bool {
        if let date = nextQuestionDate, now >= date { advance() }
        // Das Widget zeigt die vorbereitete Frage schon an, der Zustand hängt nach.
        if isAnswered, current?.id != questionID, next?.id == questionID { advance() }
        guard let question = current,
              question.id == questionID,
              !isAnswered,
              question.options.indices.contains(choice)
        else { return false }

        chosenIndex = choice
        answeredAt = now
        answeredCount += 1
        missedVocabIDs.removeAll { $0 == question.vocabID }
        if choice == question.correctIndex {
            correctCount += 1
        } else {
            missedVocabIDs.append(question.vocabID)
            if missedVocabIDs.count > VocabQuiz.missedLimit { missedVocabIDs.removeFirst() }
        }
        return true
    }

    /// Einträge für die Widget-Timeline: jetzt, und nach einer Antwort die
    /// nächste Frage zum Ende der Pause.
    func timeline(now: Date) -> [VocabQuizSnapshot] {
        guard let current else { return [] }
        var result = [
            VocabQuizSnapshot(
                date: now,
                question: current,
                chosenIndex: chosenIndex,
                nextQuestionDate: nextQuestionDate,
                correctCount: correctCount,
                answeredCount: answeredCount
            ),
        ]
        if isAnswered, let next, let date = nextQuestionDate, date > now {
            result.append(
                VocabQuizSnapshot(
                    date: date,
                    question: next,
                    chosenIndex: nil,
                    nextQuestionDate: nil,
                    correctCount: correctCount,
                    answeredCount: answeredCount
                )
            )
        }
        return result
    }

    private mutating func advance() {
        current = next
        next = nil
        chosenIndex = nil
        answeredAt = nil
    }

    private mutating func makeQuestion(
        pool: VocabQuizPool,
        using rng: inout some RandomNumberGenerator
    ) -> VocabQuizQuestion? {
        let question = VocabQuiz.makeQuestion(pool: pool, recent: recentVocabIDs, missed: missedVocabIDs, using: &rng)
            ?? VocabQuiz.makeQuestion(pool: .starter(direction: pool.direction), using: &rng)
        if let question {
            recentVocabIDs.append(question.vocabID)
            if recentVocabIDs.count > VocabQuiz.recentLimit {
                recentVocabIDs.removeFirst(recentVocabIDs.count - VocabQuiz.recentLimit)
            }
        }
        return question
    }
}

// MARK: - Startwörter

extension VocabQuizPool {
    /// Notvorrat, solange die App noch keinen Pool geschrieben hat
    /// (Widget vor dem ersten App-Start hinzugefügt).
    static func starter(direction: String) -> VocabQuizPool {
        let pairs: [(fr: String, de: String, pos: String)] = [
            ("le chien", "der Hund", "noun"),
            ("le chat", "die Katze", "noun"),
            ("le canapé", "das Sofa", "noun"),
            ("la maison", "das Haus", "noun"),
            ("le pain", "das Brot", "noun"),
            ("l'eau", "das Wasser", "noun"),
            ("le livre", "das Buch", "noun"),
            ("la voiture", "das Auto", "noun"),
            ("la pomme", "der Apfel", "noun"),
            ("l'école", "die Schule", "noun"),
            ("la table", "der Tisch", "noun"),
            ("le lit", "das Bett", "noun"),
            ("la fenêtre", "das Fenster", "noun"),
            ("la porte", "die Tür", "noun"),
            ("le fromage", "der Käse", "noun"),
            ("manger", "essen", "verb"),
            ("boire", "trinken", "verb"),
            ("dormir", "schlafen", "verb"),
            ("parler", "sprechen", "verb"),
            ("grand", "groß", "adjective"),
            ("petit", "klein", "adjective"),
            ("beau", "schön", "adjective"),
        ]
        let german = direction == "de"
        return VocabQuizPool(
            direction: direction,
            words: pairs.map { pair in
                VocabQuizWord(
                    id: "starter_\(pair.fr)",
                    prompt: german ? pair.de : pair.fr,
                    answer: german ? pair.fr : pair.de,
                    pos: pair.pos,
                    learned: true
                )
            }
        )
    }
}
