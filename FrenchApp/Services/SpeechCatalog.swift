import Foundation

/// Alles, was die App in einer Kursrichtung vorlesen kann — die Vorlage für
/// die mitgelieferten Sprachaufnahmen (`tools/vertonen.sh`).
///
/// Übungen werden generisch per `Mirror` durchsucht: Jeder `SpeechText`, der
/// irgendwo in einer gebauten Übung steckt, landet im Katalog. Neue Felder oder
/// Übungsarten mit Audio kommen dadurch ohne Änderung hier mit. Nur Texte, die
/// Ansichten direkt vorlesen (Vokabelkarten, Prüfungs-Hörtexte, Hörtraining …),
/// sind unten einzeln aufgeführt — wer eine neue solche Stelle baut, ergänzt
/// sie hier, sonst meldet der Abdeckungstest die Lücke nicht.
enum SpeechCatalog {
    /// Vorlesbare Texte mit der ersten Fundstelle (für Berichte des Generators).
    static func entries(content: ContentStore) -> [SpeechText: String] {
        var collector = Collector(language: content.direction.targetLocaleID)
        let factory = ExerciseFactory(content: content)
        let pair = content.pair

        // Lektionen (inkl. Fehler-Wiederholung — baut dieselben Übungen neu).
        for lesson in content.orderedLessons {
            collector.collect(factory.exercises(for: lesson), source: "Lektion \(lesson.id)")
        }

        // Grammatik: Stationen (Lektions-Übungen, Beispiele, Übungsbank) und Detailseite.
        let practice = GrammarPractice(content: content)
        for rule in content.grammarRules {
            collector.collect(practice.allExercises(for: rule), source: "Station \(rule.id)")
            for example in rule.examples {
                collector.add(pair.targetText(fr: example.fr, de: example.de), source: "Grammatik \(rule.id)")
            }
        }

        // Vertiefungen: Fragen behalten ihr Audio, dazu die Hörtexte.
        for chapter in content.challenges {
            for (taskIndex, task) in chapter.tasks.enumerated() {
                collector.add(task.audioScript, source: "Vertiefung \(chapter.id)")
                for (questionIndex, spec) in task.questions.enumerated() {
                    let ref = ExerciseRef(lessonID: chapter.id, exerciseIndex: taskIndex, subIndex: questionIndex)
                    collector.collect(factory.standaloneExercise(spec: spec, ref: ref), source: "Vertiefung \(chapter.id)")
                }
            }
        }

        // Prüfungen: Fragen laufen ohne Audio, vorgelesen werden nur die Hörtexte.
        for exam in content.exams {
            for section in exam.sections {
                for task in section.tasks {
                    collector.add(task.audioScript, source: "Prüfung \(exam.level.rawValue)")
                }
            }
        }

        // Hör- und Sprechtraining.
        for sentence in ListeningTrainer(content: content).sentences {
            collector.add(sentence.target, source: "Hörtraining")
        }
        for minimalPair in content.minimalPairs {
            collector.add(minimalPair.a, source: "Wortpaare")
            collector.add(minimalPair.b, source: "Wortpaare")
        }
        let highestLevel = CEFRLevel.allCases.max() ?? .c1
        for item in PronunciationTrainer(content: content).wordItems(upTo: highestLevel) {
            collector.add(item.text, source: "Sprechtraining")
        }

        // Vokabelkarten im Training: alles, was über Lektionen oder Pakete ins SRS kommt.
        for vocabID in content.vocabLevelByID.keys.sorted() {
            guard let item = content.vocab(vocabID) else { continue }
            collector.add(pair.target(item), source: "Vokabel \(vocabID)")
            // Die Karte zeigt das Beispiel nur, wenn es beide Sprachen gibt.
            if pair.nativeExample(item) != nil {
                collector.add(pair.targetExample(item), source: "Vokabel \(vocabID)")
            }
        }

        // Postkarten der Treffpunkte.
        for unit in content.units {
            collector.add(pair.targetText(fr: unit.postcard?.fr, de: unit.postcard?.de), source: "Postkarte \(unit.id)")
        }

        // Stimm-Vorschau in den Einstellungen.
        collector.add(SpeechService.previewText(for: content.direction), source: "Einstellungen")

        return collector.entries
    }

    static func texts(content: ContentStore) -> Set<SpeechText> {
        Set(entries(content: content).keys)
    }

    // MARK: - Export für tools/vertonen.sh

    struct Export: Codable {
        struct Entry: Codable {
            let text: String
            let source: String
            /// Nur bei einzelnen Zeilen einer Figur.
            var speaker: String?
        }
        /// Pro Sprache (BCP-47, "fr-FR") die Texte, sortiert.
        let languages: [String: [Entry]]
    }

    static func export(directions: [CourseDirection] = CourseDirection.allCases,
                       store: (CourseDirection) throws -> ContentStore) rethrows -> Export {
        var languages: [String: [Export.Entry]] = [:]
        for direction in directions {
            let entries = entries(content: try store(direction))
            languages[direction.targetLocaleID] = entries
                .map { Export.Entry(text: $0.key.text, source: $0.value, speaker: $0.key.speaker) }
                .sorted { ($0.text, $0.speaker ?? "") < ($1.text, $1.speaker ?? "") }
        }
        return Export(languages: languages)
    }

    // MARK: - Sammler

    struct Collector {
        let language: String
        private(set) var entries: [SpeechText: String] = [:]

        init(language: String) {
            self.language = language
        }

        /// Ein direkt vorgelesener Text der Lernsprache. Leeres und Lückentexte
        /// („___“) liest die App nie vor — wie `ExerciseFactory.speech(_:)`.
        mutating func add(_ text: String?, source: String) {
            guard let text, !text.isEmpty, !text.contains("___") else { return }
            insert(SpeechText(text: text, language: language), source: source)
        }

        /// Sammelt jeden `SpeechText` in beliebig verschachtelten Werten
        /// (Structs, Enum-Payloads, Optionals, Arrays). Klassen werden nicht
        /// betreten — Übungen sind Werttypen, so gibt es keine Zyklen.
        mutating func collect(_ value: Any?, source: String, depth: Int = 0) {
            guard let value, depth < 16 else { return }
            if let speech = value as? SpeechText {
                insert(speech, source: source)
                return
            }
            // Matching liest gefundene Paare über eine Funktion vor, nicht über ein Feld.
            if let matching = value as? MatchingExercise {
                for pair in matching.pairs {
                    if let speech = matching.speech(for: pair) { insert(speech, source: source) }
                }
            }
            let mirror = Mirror(reflecting: value)
            if mirror.displayStyle == .class { return }
            for child in mirror.children {
                collect(child.value, source: source, depth: depth + 1)
            }
        }

        private mutating func insert(_ speech: SpeechText, source: String) {
            guard !speech.text.isEmpty, !speech.text.contains("___") else { return }
            if entries[speech] == nil { entries[speech] = source }
        }
    }
}
