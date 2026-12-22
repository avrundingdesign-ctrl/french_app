import Foundation

// MARK: - Kursrichtung (Phase 5: Deutsch-Integration)

/// Welche Sprache gelernt wird. `.french` ist der Bestand (Deutschsprachige
/// lernen Französisch), `.german` die Gegenrichtung für Frankophone —
/// Voraussetzung dafür, dass die Tandem-Community auf beiden Seiten echte
/// Lernende hat.
enum CourseDirection: String, Codable, CaseIterable, Identifiable {
    case french = "fr"
    case german = "de"

    var id: String { rawValue }

    /// Präfix für persistierte IDs (ReviewState, Zertifikate …) dieser Richtung.
    /// Französisch bleibt unpräfixiert — Bestandsdaten bleiben unverändert gültig.
    var idPrefix: String { self == .german ? "de:" : "" }

    func storageID(_ raw: String) -> String { idPrefix + raw }

    func owns(storageID: String) -> Bool {
        self == .german ? storageID.hasPrefix("de:") : !storageID.contains(":")
    }

    func contentID(fromStorageID id: String) -> String {
        id.hasPrefix("de:") ? String(id.dropFirst(3)) : id
    }

    /// Dateisuffix der richtungseigenen Content-JSONs (course_de.json …).
    var contentSuffix: String { self == .german ? "_de" : "" }

    /// TTS-Stimme der Lernsprache.
    var targetLocaleID: String { self == .german ? "de-DE" : "fr-FR" }

    var certificateSerialPrefix: String { self == .german ? "DE" : "FR" }

    /// Offizielles Vorbild der Niveau-Prüfungen dieser Richtung.
    func examBrand(for level: CEFRLevel) -> String {
        switch self {
        case .german: return "Goethe-Zertifikat"
        case .french: return level >= .c1 ? "DALF" : "DELF"
        }
    }

    var flag: String { self == .german ? "🇩🇪" : "🇫🇷" }

    /// Name der Lernsprache, lokalisiert in der UI-Sprache.
    var targetLanguageName: String {
        self == .german
            ? String(localized: "Deutsch")
            : String(localized: "Französisch")
    }

    /// Name der Muttersprache der Lernenden dieser Richtung.
    var nativeLanguageName: String {
        self == .german
            ? String(localized: "Französisch")
            : String(localized: "Deutsch")
    }
}

/// Entscheidet pro Richtung, welche Seite eines Vokabel-/Satzpaars Lernziel
/// und welche Muttersprache ist. Die JSON-Feldnamen bleiben sprachbezogen
/// (`fr`/`de`) — die Richtung bestimmt, was Prompt und was Lösung ist.
struct LanguagePair {
    let direction: CourseDirection

    func target(_ item: VocabItem) -> String {
        direction == .german ? item.de : item.fr
    }

    func native(_ item: VocabItem) -> String {
        direction == .german ? item.fr : item.de
    }

    func targetExample(_ item: VocabItem) -> String? {
        direction == .german ? item.exampleDE : item.exampleFR
    }

    func nativeExample(_ item: VocabItem) -> String? {
        direction == .german ? item.exampleFR : item.exampleDE
    }

    func targetText(fr: String?, de: String?) -> String? {
        direction == .german ? de : fr
    }

    func nativeText(fr: String?, de: String?) -> String? {
        direction == .german ? fr : de
    }

    /// Lernhinweis in der Muttersprache. Im Deutschkurs nur aus `vocabulary_de.json`,
    /// die geteilte Liste erklärt Französisch.
    func note(_ item: VocabItem) -> String? {
        item.note
    }

    /// Genus-Anzeige nur im Französisch-Kurs; im Deutschen steckt der
    /// Artikel bereits im Wort ("der Herr").
    func genderDetail(_ item: VocabItem) -> String? {
        direction == .french ? item.genderLabel : nil
    }
}

// MARK: - CEFR

enum CEFRLevel: String, Codable, CaseIterable, Identifiable, Comparable {
    case a1 = "A1"
    case a2 = "A2"
    case b1 = "B1"
    case b2 = "B2"
    /// C1 hat (noch) keine Lektionen — nur die Niveau-Prüfung im DALF-Stil.
    case c1 = "C1"

    var id: String { rawValue }

    var sortIndex: Int {
        switch self {
        case .a1: return 0
        case .a2: return 1
        case .b1: return 2
        case .b2: return 3
        case .c1: return 4
        }
    }

    var subtitle: String {
        switch self {
        case .a1: return String(localized: "Einstieg")
        case .a2: return String(localized: "Grundlagen")
        case .b1: return String(localized: "Schwelle")
        case .b2: return String(localized: "Fortgeschritten")
        case .c1: return String(localized: "Fachkundig")
        }
    }

    static func < (lhs: CEFRLevel, rhs: CEFRLevel) -> Bool {
        lhs.sortIndex < rhs.sortIndex
    }
}

// MARK: - Vokabular

enum PartOfSpeech: String, Codable {
    case noun
    case verb
    case adjective
    case adverb
    case pronoun
    case preposition
    case number
    case phrase
    case interjection
    case conjunction

    var label: String {
        switch self {
        case .noun: return String(localized: "Nomen")
        case .verb: return String(localized: "Verb")
        case .adjective: return String(localized: "Adjektiv")
        case .adverb: return String(localized: "Adverb")
        case .pronoun: return String(localized: "Pronomen")
        case .preposition: return String(localized: "Präposition")
        case .number: return String(localized: "Zahl")
        case .phrase: return String(localized: "Wendung")
        case .interjection: return String(localized: "Ausruf")
        case .conjunction: return String(localized: "Konjunktion")
        }
    }
}

struct VocabItem: Codable, Identifiable, Hashable {
    let id: String
    /// Französische Form, bei Nomen inklusive Artikel (z. B. "le pain", "l'eau").
    let fr: String
    let de: String
    let pos: PartOfSpeech
    /// "m" oder "f" bei Nomen.
    let gender: String?
    /// Optionaler Lernhinweis (z. B. Aussprache-Falle, Registerhinweis).
    let note: String?
    let exampleFR: String?
    let exampleDE: String?

    var genderLabel: String? {
        switch gender {
        case "m": return String(localized: "maskulin")
        case "f": return String(localized: "feminin")
        default: return nil
        }
    }
}

struct VocabularyFile: Codable {
    let vocabulary: [VocabItem]
}

/// Kartentexte nur für den Deutschkurs (`vocabulary_de.json`): „ich“ statt
/// „ich (betont)“, eigene Beispielsätze. Fehlende Felder kommen aus der geteilten Liste.
struct VocabOverrideFile: Codable {
    let updates: [String: VocabOverride]
}

struct VocabOverride: Codable {
    let fr: String?
    let de: String?
    let note: String?
    let exampleFR: String?
    let exampleDE: String?
}

extension VocabItem {
    /// Die Fassung für den Deutschkurs. Lernhinweise der geteilten Liste erklären
    /// Französisch und fallen hier weg.
    func forGermanCourse(_ override: VocabOverride?) -> VocabItem {
        VocabItem(
            id: id, fr: override?.fr ?? fr, de: override?.de ?? de, pos: pos, gender: gender,
            note: override?.note,
            exampleFR: override?.exampleFR ?? exampleFR, exampleDE: override?.exampleDE ?? exampleDE
        )
    }
}

// MARK: - Verben

struct VerbEntry: Codable, Identifiable, Hashable {
    var id: String { infinitive }
    let infinitive: String
    let de: String
    /// 1 = -er, 2 = -ir (-issant), 3 = unregelmäßig (Formen aus Tabelle).
    let group: Int
    /// Sechs Präsensformen (je, tu, il/elle, nous, vous, ils/elles) — nur für Gruppe 3.
    let present: [String]?
    /// Participe passé — nur nötig, wenn unregelmäßig.
    let participle: String?
    /// "être", falls das Hilfsverb nicht "avoir" ist.
    let auxiliary: String?
    /// Unregelmäßiger Futur-simple-Stamm (être → "ser", avoir → "aur" …).
    let futurStem: String?
    /// Sechs Subjonctif-présent-Formen — nur für Verben mit eigenem
    /// Subjonctif-Stamm (être, avoir, aller, faire, pouvoir, vouloir, savoir).
    let subjonctif: [String]?
}

struct VerbsFile: Codable {
    let verbs: [VerbEntry]
}

/// Deutsches Verb für die Gegenrichtung (verbs_de.json). Regelmäßige
/// (schwache) Verben brauchen nur `infinitive`/`fr`/`type`; alles Weitere
/// sind Overrides für starke, gemischte und unregelmäßige Verben.
struct GermanVerbEntry: Codable, Identifiable, Hashable {
    var id: String { infinitive }
    let infinitive: String
    /// Übersetzung in die Sprache der Lernenden (Französisch).
    let fr: String
    /// "weak" | "strong" | "mixed" | "modal" | "irregular"
    let type: String
    /// Trennbares Präfix ("auf" bei aufstehen) — Präsens: "stehe … auf".
    let separablePrefix: String?
    /// Stamm der 2./3. Person Singular bei Vokalwechsel (fahren → "fähr").
    let presentStem23: String?
    /// Sechs Präsensformen (ich, du, er/sie/es, wir, ihr, sie/Sie) —
    /// nur für unregelmäßige Verben (sein, haben, werden, wissen, Modalverben).
    let present: [String]?
    /// Partizip II, falls nicht schwach regelbildbar (ge… t).
    let participle: String?
    /// "sein", falls das Perfekt-Hilfsverb nicht "haben" ist.
    let auxiliary: String?
    /// Sechs Präteritumformen (Tabellen-Override) — für sein/haben/werden/
    /// Modalverben/wissen. Alle anderen Verben werden regelbasiert gebildet:
    /// schwache aus dem Infinitivstamm, starke/gemischte aus `praeteritumStem`.
    let praeteritum: [String]?
    /// 3.-Person-Singular-Stamm des Präteritums für starke/gemischte Verben
    /// (z. B. "fuhr" bei fahren, "brach" bei bringen) — bei trennbaren Verben
    /// ohne Präfix, das kommt über `separablePrefix` dazu. Der Konjugator
    /// leitet daraus alle sechs Formen ab (Ablaut-Endungen bei starken,
    /// te-Endungen bei gemischten Verben).
    let praeteritumStem: String?
    /// Imperativ [du, ihr, Sie], falls unregelmäßig (sei!, iss!).
    let imperative: [String]?
    /// Sechs Konjunktiv-II-Formen (Tabellen-Override) — für sein/haben/
    /// werden/wissen/Modalverben und einige sehr häufige starke Verben.
    /// Fehlt der Override, wird die würde-Form (würde + Infinitiv) gebildet.
    let konjunktivII: [String]?
}

struct GermanVerbsFile: Codable {
    let verbs: [GermanVerbEntry]
}

// MARK: - Grammatik

struct ExamplePair: Codable, Hashable {
    let fr: String
    let de: String
}

/// Tabelle in einer gegliederten Grammatik-Erklärung (z. B. die Formen eines Verbs).
/// Zellen dürfen einfaches Markdown enthalten (fett via **…**).
struct GrammarTable: Codable, Hashable {
    let headers: [String]?
    let rows: [[String]]
}

/// Ein Abschnitt der ausführlichen Erklärung: Überschrift, Text, optional Tabelle
/// und Beispiele.
struct GrammarSection: Codable, Hashable {
    let title: String
    let text: String?
    let table: GrammarTable?
    let examples: [ExamplePair]?
}

struct GrammarRule: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let level: CEFRLevel
    /// Erklärung auf Deutsch, einfaches Markdown (fett via **…**). Mit `sections`
    /// ist das der kurze Einstieg („worum geht es, wozu brauche ich das“).
    let explanation: String
    let examples: [ExamplePair]
    /// Typischer Fehler deutschsprachiger Lernender.
    let typicalMistake: String?
    /// Infinitive, deren Konjugationstabellen auf der Detailseite gezeigt werden.
    let verbTables: [String]?
    /// Ausführliche Erklärung in Abschnitten (Formen, Gebrauch, Besonderheiten …).
    /// Fehlt sie, zeigt die Detailseite nur `explanation`.
    let sections: [GrammarSection]?
    /// Lektion, nach der sich die Station öffnet. Fehlt das Feld, öffnet sie nach der
    /// ersten verknüpften Lektion — reicht deren Stoff nicht für eine sinnvolle Runde,
    /// wandert der Öffnungspunkt hierüber nach hinten.
    let opensAfter: String?
}

struct GrammarFile: Codable {
    let rules: [GrammarRule]
}

/// Übungsbank der Grammatik-Stationen (`grammar_practice*.json`): zusätzliche
/// Übungen pro Regel-ID, getrennt von den Erklärungen in `grammar*.json`, damit
/// sich später beliebig viele Aufgaben ergänzen lassen, ohne Regeln oder Code
/// anzufassen. Erlaubt sind die Typen aus `GrammarPractice.grammarSpecTypes`.
struct GrammarPracticeFile: Codable {
    let exercises: [String: [ExerciseSpec]]
}

// MARK: - Wortschatz-Pakete

/// Thematisches Vokabelpaket außerhalb des Lektionspfads — wird auf Knopfdruck
/// komplett ins SRS-Training aufgenommen. So wächst der Wortschatz über die
/// Lektionsvokabeln hinaus, ohne dass neue Lektionen nötig sind.
struct VocabPack: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let level: CEFRLevel
    /// SF-Symbol.
    let icon: String?
    let subtitle: String?
    let vocab: [String]
}

struct PacksFile: Codable {
    let packs: [VocabPack]
}

// MARK: - Hörtraining

/// Wortpaar, das sich nur in einem Laut unterscheidet (rue/roue) —
/// Hörunterscheidung für Laute, die Deutschsprachigen schwerfallen.
struct MinimalPair: Codable, Hashable {
    let a: String
    let b: String
    let deA: String
    let deB: String
    /// Kurzbezeichnung des Lautkontrasts, z. B. "u – ou".
    let contrast: String
}

struct ListeningFile: Codable {
    let minimalPairs: [MinimalPair]
}

// MARK: - Kursplan

struct CourseFile: Codable {
    let units: [CourseUnit]
}

struct CourseUnit: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let level: CEFRLevel
    /// SF-Symbol für die Einheit.
    let icon: String?
    /// Was man danach kann, in der Muttersprache („Ich kann mich vorstellen“).
    var goal: String? = nil
    /// Belohnung für den bestandenen Treffpunkt.
    var postcard: PostcardSpec? = nil
    let lessons: [CourseLesson]
}

/// Postkarte einer Einheit: Bild aus den Kulissen der Straße und ein Satz.
struct PostcardSpec: Codable, Hashable {
    /// Name einer Kulisse (`SceneryProp`), z. B. „sacreCoeur“.
    let motif: String
    /// Wer schreibt („Léa“).
    let from: String
    let fr: String
    let de: String
}

/// Schwerpunkt einer Lektion im neuen Aufbau (KONZEPT: vier Lektionen + Treffpunkt je
/// Einheit). Fehlt er, ist es eine Lektion im alten Aufbau.
enum LessonKind: String, Codable {
    /// Neue Wörter.
    case words
    /// Neue Sätze.
    case sentences
    /// Hören & Lesen.
    case story
    /// Anwenden.
    case apply
    /// Treffpunkt am Ende der Einheit: öffnet erst mit den Stationen der Einheit und
    /// gilt ab `Checkpoint.threshold` als geschafft.
    case checkpoint
}

/// Stellschrauben des Treffpunkts.
enum Checkpoint {
    /// Anteil richtiger Antworten, ab dem der Treffpunkt geschafft ist.
    static let threshold = 0.7

    static func isPassed(_ score: Double) -> Bool { score + 1e-9 >= threshold }
}

struct CourseLesson: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    var kind: LessonKind? = nil
    /// IDs der verknüpften Grammatikregeln.
    let grammar: [String]?
    /// IDs der in dieser Lektion neu eingeführten Vokabeln (wandern in den SRS-Pool).
    let newVocab: [String]
    let exercises: [ExerciseSpec]

    var isCheckpoint: Bool { kind == .checkpoint }
}

// MARK: - Übungs-Specs (deklarativ im JSON)

enum ExerciseSpecType: String, Codable {
    /// Erkennen FR→DE als Multiple Choice; `vocab` = Liste von Vokabel-IDs (je eine Übung).
    case vocabIntro
    /// Produktion DE→FR als Multiple Choice; `vocab` = Liste von Vokabel-IDs.
    case vocabProd
    /// Wortpaare zuordnen; `vocab` = 4–6 Vokabel-IDs (fehlt es, nimmt die Factory die Lektionsvokabeln).
    case matching
    /// Lückentext. `text` enthält "___", `answer` die Lösung. Mit `choices` als Auswahl, sonst Freitext.
    case cloze
    /// Verbform eingeben. `verb` (Infinitiv), `person` (0–5), `tense` ("present" | "passeCompose" | "futurProche").
    case conjugation
    /// Wörter in die richtige Reihenfolge bringen. `fr` = Zielsatz, `de` = Übersetzung.
    case wordOrder
    /// Satzbezogenes Multiple Choice. `question`, `answer`, `distractors`, optional `translation`.
    case mcSentence
    /// Produktion DE→FR als Freitext. `de` = Aufgabe, `fr` = Lösung, optional `altAnswers`.
    case translate
    /// Fehlerkorrektur: `text` = fehlerhafter Satz, `answer` = korrigierte Version,
    /// `distractors` = weitere falsche Korrekturen, optional `translation`.
    case errorCorrection
    /// Leseverstehen: `passage` (+ optional `passageTitle`, `context`) bleibt sichtbar,
    /// `questions` = 2–4 Fragen (mcSentence, cloze, translate). Nur in Lektionen.
    case reading
    /// Hörverstehen: `audioScript` wird vorgelesen (+ optional `context`),
    /// `questions` = Fragen dazu (mcSentence, cloze, translate, dictation). Nur in Lektionen.
    case listening
    /// Diktat: der Satz (`fr`/`de`, Zielsprache je Kurs) wird vorgelesen und getippt;
    /// die Übersetzung erscheint erst im Feedback. Meist als Frage in `listening`.
    case dictation
    /// Szene der Geschichte, ohne Bewertung. `passage` = Dialog („Paul : Bonjour !“, eine
    /// Zeile je Satz), `translation` = dieselben Zeilen übersetzt, ohne Namen. Optional
    /// `passageTitle`, `context`, `vocab` (neue Wörter, werden markiert), `marks`. Nur in Lektionen.
    case scene
    /// Hinweiskarte, ohne Bewertung. `text` = ein Satz in der Muttersprache, `fr`/`de` =
    /// Beispiel (mehrere: eine Zeile je Beispiel), optional `passageTitle` als Überschrift
    /// und `rule` = Regel-ID der Station, die mehr dazu erklärt. Nur in Lektionen.
    case tip
    /// Laut sprechen. Ein Satz: `fr`/`de`. Eine Rolle: `passage` + `translation` wie bei
    /// `scene`, dazu `role` = wessen Zeilen man spricht. Überspringbar. Nur in Lektionen.
    case speak
    /// „Du bist Paul“: `role` + `turns`; jede Antwort ist eine eigene Frage mit Reaktion.
    /// Optional `passageTitle`, `context`. Nur in Lektionen.
    case roleplay

    /// Kartengruppen, die Lektionswörter abfragen. Vor der ersten Gruppe eines
    /// neuen Worts zeigt die Lektion seine Vorstellkarte.
    var introducesVocab: Bool {
        self == .vocabIntro || self == .vocabProd || self == .matching
    }
}

struct ExerciseSpec: Codable, Hashable {
    let type: ExerciseSpecType
    let vocab: [String]?
    let text: String?
    let answer: String?
    let translation: String?
    let hint: String?
    let choices: [String]?
    let verb: String?
    let person: Int?
    let tense: String?
    let question: String?
    let distractors: [String]?
    let fr: String?
    let de: String?
    /// Zusätzlich akzeptierte Antworten (z. B. Angleichungsvarianten, Synonyme).
    let altAnswers: [String]?
    /// Lese-/Höraufgaben: Situation in der Muttersprache („Du hörst eine Nachricht …").
    let context: String?
    /// Leseaufgabe: der Text, der bei jeder Frage sichtbar bleibt.
    let passage: String?
    let passageTitle: String?
    /// Höraufgabe: der vorgelesene Text (Zielsprache).
    let audioScript: String?
    /// Lese-/Höraufgabe: die Fragen zum Text.
    let questions: [ExerciseSpec]?
    /// Nur Übungsbank: erscheint in der Station erst, wenn diese Lektion
    /// abgeschlossen ist (die Übung braucht deren Wortschatz).
    let afterLesson: String?
    /// Szene: weitere Textstellen zum Markieren (gebeugte Formen wie „suis“).
    let marks: [String]?
    /// Hinweiskarte: Regel-ID der Station, auf die sie verweist.
    let rule: String?
    /// Rolle sprechen / Du bist Paul: Name der Figur, die man selbst spielt.
    let role: String?
    /// Du bist Paul: die Stationen des Gesprächs.
    let turns: [RoleplayTurnSpec]?

    init(
        type: ExerciseSpecType,
        vocab: [String]? = nil,
        text: String? = nil,
        answer: String? = nil,
        translation: String? = nil,
        hint: String? = nil,
        choices: [String]? = nil,
        verb: String? = nil,
        person: Int? = nil,
        tense: String? = nil,
        question: String? = nil,
        distractors: [String]? = nil,
        fr: String? = nil,
        de: String? = nil,
        altAnswers: [String]? = nil,
        context: String? = nil,
        passage: String? = nil,
        passageTitle: String? = nil,
        audioScript: String? = nil,
        questions: [ExerciseSpec]? = nil,
        afterLesson: String? = nil,
        marks: [String]? = nil,
        rule: String? = nil,
        role: String? = nil,
        turns: [RoleplayTurnSpec]? = nil
    ) {
        self.type = type
        self.vocab = vocab
        self.text = text
        self.answer = answer
        self.translation = translation
        self.hint = hint
        self.choices = choices
        self.verb = verb
        self.person = person
        self.tense = tense
        self.question = question
        self.distractors = distractors
        self.fr = fr
        self.de = de
        self.altAnswers = altAnswers
        self.context = context
        self.passage = passage
        self.passageTitle = passageTitle
        self.audioScript = audioScript
        self.questions = questions
        self.afterLesson = afterLesson
        self.marks = marks
        self.rule = rule
        self.role = role
        self.turns = turns
    }
}

/// Eine gesprochene Zeile in beiden Sprachen.
struct DialogueLineSpec: Codable, Hashable {
    let fr: String
    let de: String
    /// Miene der Figur: „happy“, „oops“, „thinking“, „wave“, „cheer“ (Standard: neutral).
    var mood: String? = nil
}

/// Ein Schritt in „Du bist Paul“: Jemand sagt etwas, man antwortet, jemand reagiert.
/// Genau eins von `options` (auswählen) und `typed` (tippen) ist gesetzt.
struct RoleplayTurnSpec: Codable, Hashable {
    /// Gesprächspartner („Madame Martin“) — sagt `line` und die Reaktionen.
    let speaker: String
    /// Was der Partner sagt; fehlt, wenn man selbst anfängt.
    var line: DialogueLineSpec? = nil
    /// Auftrag in der Muttersprache („Es ist acht Uhr morgens. Grüße zurück.“).
    let task: String
    /// Antworten zur Auswahl, genau eine mit `correct: true`.
    var options: [Option]? = nil
    var typed: Typed? = nil

    struct Option: Codable, Hashable {
        let fr: String
        let de: String
        var correct: Bool? = nil
        /// Antwort des Partners auf genau diese Wahl.
        var reaction: DialogueLineSpec? = nil
    }

    struct Typed: Codable, Hashable {
        let fr: String
        let de: String
        var altAnswers: [String]? = nil
        var hint: String? = nil
        var reaction: DialogueLineSpec? = nil
        /// Reaktion, wenn die Antwort nicht stimmt („Pardon ?“).
        var wrongReaction: DialogueLineSpec? = nil
    }
}
