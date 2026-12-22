import Foundation

/// Die mitgelieferten Sprachaufnahmen (KI-Stimme, offline abgespielt).
///
/// Erzeugt werden sie mit `tools/vertonen.sh`. Im Bundle liegt der Ordner
/// `Audio/` mit `index.json` und den Clips (`fr/…m4a`, `de/…m4a`). Der Index
/// ordnet jedem vorlesbaren Text seine Datei zu:
///
///     { "version": 1,
///       "clips":   { "fr-FR": { "le chien": "fr/3f2a….m4a" }, "de-DE": { … } },
///       "skipped": { "fr-FR": [ … ] } }
///
/// Zeilen einer Figur stehen unter „Paul|Bonjour !“ (`SpeechText.clipKey`).
///
/// `skipped` listet Texte, die bewusst nicht vertont sind (z. B. gemischte
/// Sprache) — sie liest weiter die iOS-Stimme vor. Fehlt eine Aufnahme, fällt
/// `SpeechService` ebenfalls auf die iOS-Stimme zurück.
final class SpeechClipLibrary: @unchecked Sendable {
    static let shared = SpeechClipLibrary(bundle: .main)

    struct Index: Codable {
        var version: Int = 1
        /// Sprache (BCP-47) → Text → Pfad relativ zum Audio-Ordner.
        var clips: [String: [String: String]] = [:]
        /// Sprache → Texte, die absichtlich ohne Aufnahme bleiben.
        var skipped: [String: [String]]?
    }

    /// Ordner mit `index.json` und den Clips; nil, wenn nichts mitgeliefert ist.
    let baseURL: URL?
    /// Nach Sprachkürzel ("fr"), dann nach `SpeechText.clipKey`.
    private let clipsByLanguage: [String: [String: String]]
    let skipped: [String: Set<String>]

    convenience init(bundle: Bundle, subdirectory: String = "Audio") {
        guard let url = bundle.url(forResource: "index", withExtension: "json", subdirectory: subdirectory),
              let data = try? Data(contentsOf: url),
              let index = try? JSONDecoder().decode(Index.self, from: data)
        else {
            self.init(index: Index(), baseURL: nil)
            return
        }
        self.init(index: index, baseURL: url.deletingLastPathComponent())
    }

    init(index: Index, baseURL: URL?) {
        self.baseURL = baseURL
        var byLanguage: [String: [String: String]] = [:]
        for (language, clips) in index.clips {
            byLanguage[Self.key(for: language), default: [:]].merge(clips) { first, _ in first }
        }
        self.clipsByLanguage = byLanguage
        var skipped: [String: Set<String>] = [:]
        for (language, texts) in index.skipped ?? [:] {
            skipped[Self.key(for: language), default: []].formUnion(texts)
        }
        self.skipped = skipped
    }

    /// Datei der Aufnahme. Der Lookup über `String`-Schlüssel ist
    /// Unicode-kanonisch: „é“ als ein Zeichen oder als e + Akzent ist gleich.
    func url(for text: String, language: String) -> URL? {
        guard let baseURL, let path = clipsByLanguage[Self.key(for: language)]?[text] else { return nil }
        return baseURL.appendingPathComponent(path)
    }

    /// Aufnahme mit der Stimme der Figur; fehlt sie, liest die Hauptstimme.
    func url(for speech: SpeechText) -> URL? {
        url(for: speech.clipKey, language: speech.language) ?? url(for: speech.text, language: speech.language)
    }

    func hasClips(for language: String) -> Bool {
        !(clipsByLanguage[Self.key(for: language)]?.isEmpty ?? true)
    }

    func isSkipped(_ text: String, language: String) -> Bool {
        skipped[Self.key(for: language)]?.contains(text) ?? false
    }

    func isSkipped(_ speech: SpeechText) -> Bool {
        isSkipped(speech.clipKey, language: speech.language)
    }

    var clipCount: Int {
        clipsByLanguage.values.reduce(0) { $0 + $1.count }
    }

    /// Alle Einträge (für Tests: liegt jede Datei wirklich im Bundle?).
    var allClips: [(language: String, text: String, url: URL)] {
        guard let baseURL else { return [] }
        return clipsByLanguage.flatMap { language, clips in
            clips.map { (language, $0.key, baseURL.appendingPathComponent($0.value)) }
        }
    }

    private static func key(for language: String) -> String {
        String(language.prefix(2)).lowercased()
    }
}
