import XCTest
@testable import FrenchApp

/// Natürliche Stimme: Katalog aller vorlesbaren Texte, Export für
/// `tools/vertonen.sh`, Abdeckung der mitgelieferten Aufnahmen und der
/// Lookup in `SpeechClipLibrary`.
final class SpeechCatalogTests: XCTestCase {
    private func store(_ direction: CourseDirection) throws -> ContentStore {
        try ContentStore(bundle: Bundle(for: ContentStore.self), direction: direction)
    }

    private var bundledLibrary: SpeechClipLibrary {
        SpeechClipLibrary(bundle: Bundle(for: ContentStore.self))
    }

    // MARK: - Katalog

    func testCatalogCoversBothCourses() throws {
        for direction in CourseDirection.allCases {
            let texts = SpeechCatalog.texts(content: try store(direction))
            XCTAssertGreaterThan(texts.count, 500, "\(direction): Katalog verdächtig klein")
            for speech in texts {
                XCTAssertEqual(speech.language, direction.targetLocaleID)
                XCTAssertFalse(speech.text.isEmpty)
                XCTAssertFalse(speech.text.contains("___"), "Lückentext im Katalog: \(speech.text)")
            }
        }
    }

    /// Jede Quelle, die die App vorliest, steckt im Katalog.
    func testCatalogContainsEverySource() throws {
        for direction in CourseDirection.allCases {
            let content = try store(direction)
            let texts = SpeechCatalog.texts(content: content)
            let language = direction.targetLocaleID
            func assertContains(_ text: String?, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
                guard let text, !text.contains("___") else { return }
                XCTAssertTrue(
                    texts.contains(SpeechText(text: text, language: language)),
                    "\(direction): \(what) fehlt im Katalog: \(text)", file: file, line: line
                )
            }

            func assertContains(_ speech: SpeechText?, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
                guard let speech else { return }
                XCTAssertTrue(texts.contains(speech), "\(direction): \(what) fehlt im Katalog: \(speech)", file: file, line: line)
            }

            // Übungen aller Lektionen inkl. Matching-Paaren.
            let factory = ExerciseFactory(content: content)
            for lesson in content.orderedLessons {
                for exercise in factory.exercises(for: lesson) {
                    assertContains(exercise.kind.feedbackAudio, "Feedback-Audio \(exercise.id)")
                    if case .multipleChoice(let mc) = exercise.kind {
                        assertContains(mc.promptAudio, "Prompt-Audio \(exercise.id)")
                    }
                    if case .matching(let matching) = exercise.kind {
                        for pair in matching.pairs {
                            assertContains(matching.speech(for: pair), "Matching \(exercise.id)")
                        }
                    }
                }
            }
            for exam in content.exams {
                for task in exam.sections.flatMap(\.tasks) {
                    assertContains(task.audioScript, "Prüfungs-Hörtext \(exam.level)")
                }
            }
            for minimalPair in content.minimalPairs {
                assertContains(minimalPair.a, "Wortpaar")
                assertContains(minimalPair.b, "Wortpaar")
            }
            for sentence in ListeningTrainer(content: content).sentences {
                assertContains(sentence.target, "Hörtraining")
            }
            for rule in content.grammarRules {
                for example in rule.examples {
                    assertContains(content.pair.targetText(fr: example.fr, de: example.de), "Grammatik-Beispiel")
                }
            }
            for vocabID in content.vocabLevelByID.keys {
                guard let item = content.vocab(vocabID) else { continue }
                assertContains(content.pair.target(item), "Vokabel \(vocabID)")
            }
            assertContains(SpeechService.previewText(for: direction), "Stimm-Vorschau")
        }
    }

    /// Der Sammler findet `SpeechText` in beliebiger Verschachtelung —
    /// damit neue Übungsfelder mit Audio ohne Katalog-Änderung mitkommen.
    func testCollectorFindsNestedSpeechTexts() {
        struct Context { let title: String; let listen: SpeechText? }
        enum Kind { case plain(String), withContext(Context, [SpeechText]) }
        struct Wrapper { let kind: Kind; let extra: SpeechText?; let none: SpeechText? }

        let value = Wrapper(
            kind: .withContext(
                Context(title: "Titel", listen: SpeechText(text: "Écoute", language: "fr-FR")),
                [SpeechText(text: "un", language: "fr-FR"), SpeechText(text: "Il ___ là.", language: "fr-FR")]
            ),
            extra: SpeechText(text: "deux", language: "fr-FR"),
            none: nil
        )
        var collector = SpeechCatalog.Collector(language: "fr-FR")
        collector.collect(value, source: "Test")
        collector.collect(Kind.plain("kein Audio"), source: "Test")
        collector.collect(MatchingExercise(
            instruction: "",
            pairs: [.init(id: "p", fr: "le chat", de: "die Katze")],
            audioLanguage: "fr-FR"
        ), source: "Test")

        XCTAssertEqual(
            Set(collector.entries.keys.map(\.text)),
            ["Écoute", "un", "deux", "le chat"]
        )
    }

    // MARK: - Export (tools/vertonen.sh)

    /// Schreibt den Katalog als JSON — nur wenn `TEST_RUNNER_SPEECH_EXPORT`
    /// gesetzt ist (xcodebuild reicht ihn ohne Präfix an den Test weiter).
    func testExportCatalog() throws {
        guard let path = ProcessInfo.processInfo.environment["SPEECH_EXPORT"], !path.isEmpty else {
            throw XCTSkip("Nur für tools/vertonen.sh (TEST_RUNNER_SPEECH_EXPORT=<pfad>)")
        }
        let export = try SpeechCatalog.export(store: store)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(export)
        do {
            try data.write(to: URL(fileURLWithPath: path), options: .atomic)
            print("SPEECH_EXPORT_WRITTEN \(path)")
        } catch {
            // Kann der Simulator nicht auf den Host-Pfad schreiben, liest das
            // Skript den Katalog aus dem Log.
            print("SPEECH_EXPORT_BEGIN")
            print(String(decoding: data, as: UTF8.self))
            print("SPEECH_EXPORT_END")
        }
    }

    // MARK: - Mitgelieferte Aufnahmen

    func testBundledIndexIsPresent() {
        XCTAssertNotNil(
            Bundle(for: ContentStore.self).url(forResource: "index", withExtension: "json", subdirectory: "Audio"),
            "Audio/index.json fehlt im Bundle — Ordner-Referenz in project.yml prüfen"
        )
        XCTAssertNotNil(bundledLibrary.baseURL, "Audio/index.json lässt sich nicht lesen")
    }

    /// Sobald für eine Sprache Aufnahmen beiliegen, muss jeder vorlesbare Text
    /// eine haben oder bewusst übersprungen sein. Neue Inhalte → nachvertonen.
    func testEveryTextHasRecordingOnceVoiced() throws {
        let library = bundledLibrary
        guard library.clipCount > 0 else {
            throw XCTSkip("Noch nicht vertont — tools/vertonen.sh")
        }
        for direction in CourseDirection.allCases {
            let language = direction.targetLocaleID
            guard library.hasClips(for: language) else { continue }
            let missing = SpeechCatalog.texts(content: try store(direction))
                .filter { library.url(for: $0.clipKey, language: language) == nil && !library.isSkipped($0) }
                .map(\.clipKey)
                .sorted()
            XCTAssertTrue(
                missing.isEmpty,
                "\(language): \(missing.count) Texte ohne Aufnahme, z. B. \(missing.prefix(8)). "
                    + "Nachvertonen mit tools/vertonen.sh"
            )
        }
    }

    func testIndexedClipsExistInBundle() {
        for clip in bundledLibrary.allClips {
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: clip.url.path),
                "\(clip.language): Datei fehlt für „\(clip.text)“ (\(clip.url.lastPathComponent))"
            )
        }
    }

    // MARK: - Lookup

    func testLibraryLookupSeparatesLanguagesAndIgnoresUnicodeForm() {
        let composed = "un café"                        // é als ein Zeichen
        let decomposed = "un cafe\u{0301}"              // e + Akzent
        let library = SpeechClipLibrary(
            index: .init(
                clips: [
                    "fr-FR": [composed: "fr/a.m4a", "radio": "fr/b.m4a"],
                    "de-DE": ["Radio": "de/c.m4a"],
                ],
                skipped: ["de-DE": ["Wie sagt man « j'ai faim » ?"]]
            ),
            baseURL: URL(fileURLWithPath: "/tmp/Audio")
        )

        XCTAssertEqual(library.url(for: decomposed, language: "fr-FR")?.lastPathComponent, "a.m4a")
        XCTAssertEqual(library.url(for: "radio", language: "fr-FR")?.lastPathComponent, "b.m4a")
        XCTAssertNil(library.url(for: "radio", language: "de-DE"))
        XCTAssertEqual(library.url(for: "Radio", language: "de-DE")?.path, "/tmp/Audio/de/c.m4a")
        XCTAssertTrue(library.hasClips(for: "de-DE"))
        XCTAssertFalse(library.hasClips(for: "it-IT"))
        XCTAssertTrue(library.isSkipped("Wie sagt man « j'ai faim » ?", language: "de-DE"))
        XCTAssertEqual(library.clipCount, 3)
    }

    func testLinesOfACharacterUseTheirOwnClipFirst() {
        let library = SpeechClipLibrary(
            index: .init(
                clips: ["fr-FR": ["Oui !": "fr/haupt.m4a", "Paul|Oui !": "fr/paul.m4a"]],
                skipped: ["fr-FR": ["Léa|Euh…"]]
            ),
            baseURL: URL(fileURLWithPath: "/tmp/Audio")
        )
        func file(_ speaker: String?) -> String? {
            library.url(for: SpeechText(text: "Oui !", language: "fr-FR", speaker: speaker))?.lastPathComponent
        }
        XCTAssertEqual(file("Paul"), "paul.m4a")
        XCTAssertEqual(file("Julie"), "haupt.m4a", "ohne eigene Aufnahme liest die Hauptstimme")
        XCTAssertEqual(file(nil), "haupt.m4a")
        XCTAssertTrue(library.isSkipped(SpeechText(text: "Euh…", language: "fr-FR", speaker: "Léa")))
        XCTAssertFalse(library.isSkipped(SpeechText(text: "Euh…", language: "fr-FR")))
    }

    /// Szenen und Gespräche nennen im Katalog ihre Figur, sonst klänge alles gleich.
    func testCatalogNamesTheSpeakersOfScenes() throws {
        let content = try store(.french)
        let texts = SpeechCatalog.texts(content: content)
        let scenes = content.orderedLessons.flatMap(\.exercises).filter { $0.type == .scene }
        XCTAssertFalse(scenes.isEmpty)
        for line in scenes.compactMap(\.passage).flatMap({ $0.components(separatedBy: "\n") }) {
            let (speaker, text) = DialogueLine.split(line)
            guard !speaker.isEmpty else { continue }
            XCTAssertTrue(
                texts.contains(SpeechText(text: text, language: "fr-FR", speaker: speaker)),
                "fehlt im Katalog: \(line)"
            )
        }
    }

    func testEmptyLibraryFindsNothing() {
        let library = SpeechClipLibrary(index: .init(), baseURL: nil)
        XCTAssertNil(library.url(for: "le chien", language: "fr-FR"))
        XCTAssertFalse(library.hasClips(for: "fr-FR"))
        XCTAssertEqual(library.clipCount, 0)
    }

    // MARK: - Stimmenwahl

    func testRecordedVoiceIsDefaultUntilAppleVoiceChosen() {
        let key = SpeechService.voiceDefaultsKey(for: "fr-FR")
        let previous = UserDefaults.standard.string(forKey: key)
        defer { UserDefaults.standard.set(previous, forKey: key) }

        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertTrue(SpeechService.prefersRecordedVoice(for: "fr-FR"))
        XCTAssertNil(SpeechService.selectedVoiceID(for: "fr-FR"))

        UserDefaults.standard.set(SpeechService.appleVoiceSetting, forKey: key)
        XCTAssertFalse(SpeechService.prefersRecordedVoice(for: "fr-FR"))
        XCTAssertNil(SpeechService.selectedVoiceID(for: "fr-FR"), "„apple“ ist keine Stimmen-ID")

        UserDefaults.standard.set("com.apple.voice.premium.fr-FR.Audrey", forKey: key)
        XCTAssertFalse(SpeechService.prefersRecordedVoice(for: "fr-FR"))
        XCTAssertEqual(SpeechService.selectedVoiceID(for: "fr-FR"), "com.apple.voice.premium.fr-FR.Audrey")
    }
}
