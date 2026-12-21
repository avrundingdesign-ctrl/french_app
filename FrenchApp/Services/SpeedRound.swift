import Foundation
import Observation

/// Blitzrunde: 45 Sekunden nur Bekanntes, eigener Rekord. Zählt nirgends mit — weder in
/// der Lektion noch im Vokabeltraining.
enum SpeedRound {
    static let duration = 45
    /// So viele bekannte Wörter braucht es, damit drei verschiedene Antworten dastehen.
    static let minimumWords = 6
    static let optionCount = 3

    struct Question: Equatable {
        let vocabID: String
        let prompt: String
        let options: [String]
        let correctIndex: Int
        /// Vorlesbar nur, wenn das Wort der Lernsprache gefragt ist.
        let audio: SpeechText?
    }

    /// Wörter aus geschafften Lektionen in Kursreihenfolge.
    static func words(content: ContentStore, snapshot: ProgressSnapshot) -> [VocabItem] {
        var seen = Set<String>()
        return content.orderedLessons
            .filter { snapshot.isCompleted($0.id) }
            .flatMap(\.newVocab)
            .filter { seen.insert($0).inserted }
            .compactMap { content.vocab($0) }
    }

    static func isAvailable(content: ContentStore, snapshot: ProgressSnapshot) -> Bool {
        words(content: content, snapshot: snapshot).count >= minimumWords
    }

    /// Eine Runde Fragen: jedes Wort einmal, abwechselnd in beide Richtungen. Falsche
    /// Antworten kommen ebenfalls nur aus Bekanntem.
    static func questions(
        from words: [VocabItem],
        content: ContentStore,
        using generator: inout some RandomNumberGenerator
    ) -> [Question] {
        let pair = content.pair
        return words.shuffled(using: &generator).enumerated().compactMap { index, item in
            let production = index.isMultiple(of: 2) == false
            func answer(_ item: VocabItem) -> String { production ? pair.target(item) : pair.native(item) }
            func prompt(_ item: VocabItem) -> String { production ? pair.native(item) : pair.target(item) }

            // Kein Wort, das auch richtig wäre (gleiche Frage oder gleiche Antwort).
            var others: [String] = []
            for candidate in words.shuffled(using: &generator) {
                guard candidate.id != item.id, prompt(candidate) != prompt(item),
                      answer(candidate) != answer(item), !others.contains(answer(candidate))
                else { continue }
                others.append(answer(candidate))
                if others.count == optionCount - 1 { break }
            }
            guard others.count == optionCount - 1 else { return nil }
            let options = ([answer(item)] + others).shuffled(using: &generator)
            guard let correct = options.firstIndex(of: answer(item)) else { return nil }
            return Question(
                vocabID: item.id,
                prompt: prompt(item),
                options: options,
                correctIndex: correct,
                audio: production ? nil : SpeechText(text: pair.target(item), language: content.direction.targetLocaleID)
            )
        }
    }

    // MARK: Rekord (je Kurs)

    static func recordKey(_ direction: CourseDirection) -> String { "speedRound.best.\(direction.rawValue)" }

    static func best(_ direction: CourseDirection, defaults: UserDefaults = .standard) -> Int {
        defaults.integer(forKey: recordKey(direction))
    }

    /// Speichert einen neuen Rekord; true, wenn es einer ist.
    @discardableResult
    static func saveBest(_ score: Int, direction: CourseDirection, defaults: UserDefaults = .standard) -> Bool {
        guard score > best(direction, defaults: defaults) else { return false }
        defaults.set(score, forKey: recordKey(direction))
        return true
    }
}

/// Ablauf einer Blitzrunde, ohne Uhr: Die Ansicht ruft `tick` jede Sekunde.
@Observable
final class SpeedRoundGame {
    enum Phase { case ready, running, finished }

    private let words: [VocabItem]
    private let content: ContentStore
    private var queue: [SpeedRound.Question] = []

    private(set) var phase: Phase = .ready
    private(set) var remaining = SpeedRound.duration
    private(set) var correct = 0
    private(set) var wrong = 0
    /// Zählt hoch, damit die Ansicht auch bei gleicher Frage neu zeichnet.
    private(set) var round = 0
    private(set) var current: SpeedRound.Question?

    init(content: ContentStore, snapshot: ProgressSnapshot) {
        self.content = content
        self.words = SpeedRound.words(content: content, snapshot: snapshot)
    }

    func start() {
        guard phase != .running else { return }
        remaining = SpeedRound.duration
        correct = 0
        wrong = 0
        queue = []
        phase = .running
        next()
    }

    func tick() {
        guard phase == .running else { return }
        remaining -= 1
        if remaining <= 0 { finish() }
    }

    /// Wertet die Antwort; die nächste Frage holt `next`, sobald die Ansicht so weit ist.
    @discardableResult
    func answer(_ index: Int) -> Bool {
        guard phase == .running, let current else { return false }
        let isCorrect = index == current.correctIndex
        if isCorrect { correct += 1 } else { wrong += 1 }
        return isCorrect
    }

    func next() {
        guard phase == .running else { return }
        if queue.isEmpty {
            var generator = SystemRandomNumberGenerator()
            queue = SpeedRound.questions(from: words, content: content, using: &generator)
            // Nach einem Durchlauf nicht sofort dasselbe Wort nochmal.
            if queue.count > 1, queue.first?.vocabID == current?.vocabID { queue.append(queue.removeFirst()) }
        }
        guard !queue.isEmpty else { return finish() }
        current = queue.removeFirst()
        round += 1
    }

    private func finish() {
        remaining = 0
        phase = .finished
    }
}
