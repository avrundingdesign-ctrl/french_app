import Foundation

/// Gemeinsamer Speicher von App und Widget im App-Group-Container.
/// Pool (groß, selten geändert) liegt als Datei, der Zustand (klein, bei
/// jeder Antwort geändert) in den App-Group-UserDefaults.
final class VocabQuizStore {
    static let appGroupID = "group.design.avrunding.frenchapp"
    static let widgetKind = "VocabQuizWidget"
    static let shared = VocabQuizStore()

    private static let stateKey = "vocabQuiz.state"

    private let defaults: UserDefaults
    private let poolURL: URL
    private let lock = NSLock()

    init(defaults: UserDefaults? = nil, directory: URL? = nil) {
        self.defaults = defaults ?? UserDefaults(suiteName: Self.appGroupID) ?? .standard
        let base = directory
            ?? FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID)
            ?? FileManager.default.temporaryDirectory
        poolURL = base.appendingPathComponent("vocab-quiz-pool.json")
    }

    // MARK: Pool

    func loadPool() -> VocabQuizPool {
        guard let data = try? Data(contentsOf: poolURL),
              let pool = try? JSONDecoder().decode(VocabQuizPool.self, from: data)
        else { return .starter(direction: "fr") }
        return pool
    }

    /// Schreibt den Pool, falls er sich geändert hat. Gibt `true` zurück, wenn
    /// das Widget sofort neu laden sollte: beim ersten Abgleich und wenn die
    /// Kursrichtung gewechselt hat (sonst stünde die Frage in der falschen Sprache da).
    @discardableResult
    func savePool(_ pool: VocabQuizPool) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(pool) else { return false }
        let previousData = try? Data(contentsOf: poolURL)
        guard data != previousData else { return false }
        let previous = previousData.flatMap { try? JSONDecoder().decode(VocabQuizPool.self, from: $0) }
        try? data.write(to: poolURL, options: .atomic)
        return previous?.direction != pool.direction
    }

    // MARK: Zustand

    func loadState() -> VocabQuizState {
        guard let data = defaults.data(forKey: Self.stateKey),
              let state = try? JSONDecoder().decode(VocabQuizState.self, from: data)
        else { return VocabQuizState() }
        return state
    }

    /// Lesen–Ändern–Schreiben unter einer Sperre (Timeline und Antwort-Intent
    /// laufen im selben Prozess und dürfen sich nicht überschreiben).
    @discardableResult
    func update<T>(_ body: (inout VocabQuizState) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        var state = loadState()
        let result = body(&state)
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: Self.stateKey)
        }
        return result
    }

    /// Zustand auf jetzt bringen und die Timeline-Einträge dafür liefern.
    func refreshedTimeline(now: Date = .now) -> [VocabQuizSnapshot] {
        let pool = loadPool()
        return update { state in
            var rng = SystemRandomNumberGenerator()
            state.refresh(now: now, pool: pool, using: &rng)
            return state.timeline(now: now)
        }
    }
}
