import Foundation
import NaturalLanguage

// MARK: - Laufzeit-Übungen

struct MCExercise {
    let instruction: String
    let prompt: String
    /// Sekundärzeile unter dem Prompt (z. B. Wortart oder Übersetzung).
    let promptDetail: String?
    let options: [String]
    let correctIndex: Int
    /// Zusatzinfo fürs Feedback (z. B. Beispielsatz).
    let explanation: String?
    /// Vorlesbarer Prompt, falls er in der Lernsprache steht.
    var promptAudio: SpeechText?
    /// Vorlesbare Lösung fürs Feedback nach der Antwort.
    var solutionAudio: SpeechText?

    init(
        instruction: String,
        prompt: String,
        promptDetail: String?,
        options: [String],
        correctIndex: Int,
        explanation: String?,
        promptAudio: SpeechText? = nil,
        solutionAudio: SpeechText? = nil
    ) {
        self.instruction = instruction
        self.prompt = prompt
        self.promptDetail = promptDetail
        self.options = options
        self.correctIndex = correctIndex
        self.explanation = explanation
        self.promptAudio = promptAudio
        self.solutionAudio = solutionAudio
    }

    var correctAnswer: String { options[correctIndex] }
}

struct MatchingExercise {
    struct Pair: Identifiable, Hashable {
        let id: String
        let fr: String
        let de: String
    }

    let instruction: String
    let pairs: [Pair]
    /// Sprache der Lernseite — gesetzt, wenn gefundene Paare vorgelesen werden sollen.
    var audioLanguage: String?

    init(instruction: String, pairs: [Pair], audioLanguage: String? = nil) {
        self.instruction = instruction
        self.pairs = pairs
        self.audioLanguage = audioLanguage
    }

    /// Die vorlesbare (Lernsprachen-)Seite eines Paars.
    func speech(for pair: Pair) -> SpeechText? {
        guard let audioLanguage else { return nil }
        return SpeechText(
            text: audioLanguage.hasPrefix("de") ? pair.de : pair.fr,
            language: audioLanguage
        )
    }
}

struct TextInputExercise {
    let instruction: String
    /// Satzteil vor der Lücke (kann leer sein).
    let prefix: String
    /// Satzteil nach der Lücke (kann leer sein).
    let suffix: String
    let answer: String
    /// Ebenfalls akzeptierte Antworten (Angleichung, Varianten).
    let altAnswers: [String]
    let hint: String?
    let translation: String?
    /// Vollständige Lösung fürs Feedback.
    let fullSolution: String
    /// Vorlesbare Lösung fürs Feedback nach der Antwort (nicht vorher —
    /// bei Lücken- und Übersetzungsaufgaben würde Audio die Lösung verraten).
    var solutionAudio: SpeechText?
    /// Ersetzt die Zeile „prefix ___ suffix" in der Sprechblase (z. B. beim Diktat,
    /// wo es keinen sichtbaren Satz gibt).
    var promptText: String?
    /// Erklärung, die erst im Feedback erscheint (Diktat: die Übersetzung —
    /// vorher würde sie beim Hören helfen).
    var feedbackNote: String?
    /// Anrede im Gespräch („madame", „Thomas"): darf in der Antwort stehen, ohne
    /// dass jede Fassung („Oui, madame, …") einzeln hinterlegt ist.
    var addressWords: Set<String> = []

    init(
        instruction: String,
        prefix: String,
        suffix: String,
        answer: String,
        altAnswers: [String] = [],
        hint: String?,
        translation: String?,
        fullSolution: String,
        solutionAudio: SpeechText? = nil,
        promptText: String? = nil,
        feedbackNote: String? = nil
    ) {
        self.instruction = instruction
        self.prefix = prefix
        self.suffix = suffix
        self.answer = answer
        self.altAnswers = altAnswers
        self.hint = hint
        self.translation = translation
        self.fullSolution = fullSolution
        self.solutionAudio = solutionAudio
        self.promptText = promptText
        self.feedbackNote = feedbackNote
    }

    /// Prüft die Eingabe gegen Haupt- und Alternativantworten; bestes Ergebnis zählt.
    func check(_ input: String) -> AnswerChecker.Result {
        let result = compare(input)
        guard case .wrong = result, !addressWords.isEmpty else { return result }
        let words = AnswerChecker.normalize(input).split(separator: " ").map(String.init)
        let withoutAddress = words.filter { !addressWords.contains($0) }
        guard !withoutAddress.isEmpty, withoutAddress.count < words.count else { return result }
        return compare(withoutAddress.joined(separator: " "))
    }

    private func compare(_ input: String) -> AnswerChecker.Result {
        var best: AnswerChecker.Result = .wrong
        for candidate in [answer] + altAnswers {
            switch AnswerChecker.check(input: input, answer: candidate) {
            case .correct:
                return .correct
            case .correctWithAccentHint:
                best = .correctWithAccentHint
            case .wrong:
                break
            }
        }
        return best
    }
}

struct WordOrderExercise {
    let instruction: String
    /// Wörter in korrekter Reihenfolge.
    let tokens: [String]
    /// Deutsche Übersetzung — sagt, welcher Satz zu bilden ist.
    let de: String
    /// Vorlesbarer Zielsatz fürs Feedback nach der Antwort.
    var solutionAudio: SpeechText?
    /// Andere richtige Reihenfolgen derselben Wörter („Tu t'appelles comment“).
    let altAnswers: [String]

    init(
        instruction: String,
        tokens: [String],
        de: String,
        solutionAudio: SpeechText? = nil,
        altAnswers: [String] = []
    ) {
        self.instruction = instruction
        self.tokens = tokens
        self.de = de
        self.solutionAudio = solutionAudio
        self.altAnswers = altAnswers
    }

    func check(_ built: String) -> AnswerChecker.Result {
        let results = ([tokens.joined(separator: " ")] + altAnswers)
            .map { AnswerChecker.check(input: built, answer: $0) }
        return results.first { $0 == .correct } ?? results.first { $0 != .wrong } ?? .wrong
    }
}

/// Vorstellkarte für ein neues Lektionswort: zeigt Wort, Übersetzung und Beispiel,
/// bevor es zum ersten Mal abgefragt wird. Keine Aufgabe, keine Bewertung.
/// Als Tabellenkarte (`forms` nicht leer) zeigt sie die Formen eines Verbs in einer
/// Zeit, bevor sie zum ersten Mal konjugiert werden.
struct VocabCard {
    let instruction: String
    /// Das Wort in der Lernsprache (mit Artikel, wie in der Vokabelliste).
    let word: String
    let translation: String
    /// Wortart und Genus („Nomen · männlich“).
    let detail: String?
    let example: String?
    let exampleTranslation: String?
    /// Hinweis, wenn es keinen Beispielsatz gibt.
    let note: String?
    var wordAudio: SpeechText?
    var exampleAudio: SpeechText?
    /// Konjugationstabelle (Pronomen + Form), leer bei einer Wortkarte.
    var forms: [ConjugationRow] = []
}

/// Eine Zeile der Tabellenkarte: „je“ + „suis“, vorlesbar als „je suis“.
struct ConjugationRow {
    let pronoun: String
    let form: String
    var audio: SpeechText?
}

enum ExerciseKind {
    case multipleChoice(MCExercise)
    case matching(MatchingExercise)
    case textInput(TextInputExercise)
    case wordOrder(WordOrderExercise)
    case vocabCard(VocabCard)
    case scene(SceneExercise)
    case tip(TipCard)
    case speak(SpeakExercise)
    case roleplay(RoleplayExercise)

    /// Vorstellkarten, Szenen und Hinweise werden nur gezeigt, nicht beantwortet: Sie
    /// zählen nicht im Ergebnis und landen nie in „Fehler üben“.
    var isScored: Bool {
        switch self {
        case .vocabCard, .scene, .tip: return false
        case .multipleChoice, .matching, .textInput, .wordOrder, .speak, .roleplay: return true
        }
    }

    /// Karten, die beim Wiederholen einer Lektion auf Wunsch entfallen (Szenen bleiben).
    var isIntroduction: Bool {
        switch self {
        case .vocabCard, .tip: return true
        default: return false
        }
    }

    /// Was der Lautsprecher-Button im Feedback-Banner vorliest: die Lösung
    /// in der Lernsprache — beim Erkennen-MC ersatzweise der Prompt (dort ist
    /// die Lösung die Muttersprache, hörenswert ist das abgefragte Wort).
    var feedbackAudio: SpeechText? {
        switch self {
        case .multipleChoice(let mc): return mc.solutionAudio ?? mc.promptAudio
        case .textInput(let input): return input.solutionAudio
        case .wordOrder(let order): return order.solutionAudio
        case .matching: return nil
        case .vocabCard(let card): return card.wordAudio
        case .roleplay(let turn): return turn.correctLine.audio
        case .speak(let speak): return speak.isRole ? nil : speak.lines.first?.audio
        case .scene, .tip: return nil
        }
    }

    /// Kopie ohne Audio — für Prüfungen, wo Vorlesen die Aufgaben verfälschen würde.
    func strippingAudio() -> ExerciseKind {
        switch self {
        case .multipleChoice(var mc):
            mc.promptAudio = nil
            mc.solutionAudio = nil
            return .multipleChoice(mc)
        case .textInput(var input):
            input.solutionAudio = nil
            return .textInput(input)
        case .wordOrder(var order):
            order.solutionAudio = nil
            return .wordOrder(order)
        case .matching(var matching):
            matching.audioLanguage = nil
            return .matching(matching)
        case .vocabCard(var card):
            card.wordAudio = nil
            card.exampleAudio = nil
            for index in card.forms.indices { card.forms[index].audio = nil }
            return .vocabCard(card)
        case .scene, .tip, .speak, .roleplay:
            return self  // nur in Lektionen
        }
    }
}

/// Stabile Referenz auf einen Übungs-Spec, um Übungen für die
/// Fehlerwiederholung wieder aufbauen zu können.
struct ExerciseRef: Hashable {
    let lessonID: String
    let exerciseIndex: Int
    let subIndex: Int

    /// Vorstellkarten hängen an der Kartengruppe, vor der sie stehen, mit eigenem
    /// Nummernbereich — so verschieben sie keine `subIndex`-Werte der bewerteten
    /// Übungen, die „Fehler üben“ gespeichert hat.
    static let vocabCardSubIndexBase = 1000
}

/// Text oder Hörtext, der über den Fragen einer Lese-/Höraufgabe stehen bleibt.
/// Reist in jeder einzelnen Frage mit, damit „Fehler üben" sie einzeln und
/// gemischt wieder aufbauen kann.
struct ExerciseContext: Hashable {
    /// Gleich für alle Fragen desselben Textes — die Ansicht bleibt beim
    /// Fragenwechsel stehen (und der Hörtext startet nicht neu).
    let key: String
    /// Situation in der Muttersprache („Du hörst eine Nachricht …").
    let intro: String?
    let passageTitle: String?
    let passage: String?
    /// Lesetext zum Nachhören (Lautsprecher am Text).
    var passageSpeech: SpeechText? = nil
    /// Vorzulesender Text (Hörtext oder Diktatsatz).
    let listen: SpeechText?
    /// Bestimmt das Sprechtempo.
    let level: CEFRLevel
    /// „Du bist Paul“: das Gespräch bis zur laufenden Antwort.
    var conversation: [DialogueLine] = []
}

struct RuntimeExercise: Identifiable {
    let ref: ExerciseRef
    let kind: ExerciseKind
    /// Verknüpfte Vokabel (für SRS-Reset bei Fehlern).
    let vocabID: String?
    /// Kurzfassungen fürs Fehlerprotokoll.
    let promptSummary: String
    let answerSummary: String
    /// Lese-/Höraufgaben: Text bzw. Audio über der Frage.
    var context: ExerciseContext? = nil

    var id: String { "\(ref.lessonID)#\(ref.exerciseIndex)#\(ref.subIndex)" }

    /// Kopie ohne Vorlese-Audio (Prüfungen; Fragen in der Muttersprache).
    func withoutAudio() -> RuntimeExercise {
        RuntimeExercise(
            ref: ref,
            kind: kind.strippingAudio(),
            vocabID: vocabID,
            promptSummary: promptSummary,
            answerSummary: answerSummary,
            context: context
        )
    }
}

// MARK: - Factory

/// Baut aus den deklarativen Specs des Kursplans konkrete Übungen —
/// inklusive Distraktoren-Auswahl und Konjugator-Anbindung.
struct ExerciseFactory {
    let content: ContentStore

    /// Prompt-/Lösungsseite je Kursrichtung (Deutsch-Kurs: de ist Ziel).
    private var pair: LanguagePair { content.pair }

    /// Macht einen Lernsprachen-Text vorlesbar — nichts mit Lücke ("___"),
    /// das klingt vorgelesen falsch.
    private func speech(_ text: String?, speaker: String? = nil) -> SpeechText? {
        guard let text, !text.isEmpty, !text.contains("___") else { return nil }
        return SpeechText(text: text, language: content.direction.targetLocaleID, speaker: speaker)
    }

    /// Wie `speech`, aber nur, wenn der Text in der Lernsprache steht. Satz-MCs
    /// mischen beide Sprachen („Wie fragst du nach dem Alter?" → „Quel âge as-tu ?"),
    /// und eine Muttersprachen-Frage klingt mit der Lernsprachen-Stimme falsch.
    private func targetSpeech(_ text: String?) -> SpeechText? {
        guard let text, let speech = speech(text) else { return nil }
        return Self.isTargetLanguage(text, direction: content.direction) ? speech : nil
    }

    /// Entscheidet zwischen Französisch und Deutsch. Zitate («…», „…") zählen nicht —
    /// „Jemand sagt: «Je m'appelle Léo.» Was bedeutet das?" ist eine deutsche Frage.
    /// Ohne erkennbare Sprache (z. B. „25") wird vorgelesen.
    static func isTargetLanguage(_ text: String, direction: CourseDirection) -> Bool {
        let unquoted = text.replacingOccurrences(
            of: "«[^»]*»|„[^“”]*[“”]|\"[^\"]*\"",
            with: " ",
            options: .regularExpression
        )
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.french, .german]
        recognizer.processString(unquoted)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 2)
        let french = hypotheses[.french] ?? 0
        let german = hypotheses[.german] ?? 0
        guard french + german > 0 else { return true }
        return direction == .german ? german >= french : french >= german
    }

    /// Alle Übungen einer Lektion in Reihenfolge. Vor der ersten Kartengruppe
    /// (vocabIntro/vocabProd/matching), in der ein neues Lektionswort steht, kommt
    /// seine Vorstellkarte: erst zeigen, dann abfragen, dann frei verwenden.
    /// Vor der ersten Konjugation eines Verbs in einer Zeit, die im Kurs noch nicht
    /// dran war, kommt seine Tabellenkarte (je suis, tu es, …).
    /// `presentingVocab: false` lässt alle Karten weg (Wiederholung einer geschafften
    /// Lektion) — die bewerteten Übungen und ihre Refs bleiben dieselben.
    func exercises(for lesson: CourseLesson, presentingVocab: Bool = true) -> [RuntimeExercise] {
        let newWords = Set(lesson.newVocab)
        var presented = Set<String>()
        var tabled = presentingVocab ? conjugatedBefore(lesson) : []
        return lesson.exercises.enumerated().flatMap { index, spec -> [RuntimeExercise] in
            let built = build(spec: spec, lesson: lesson, exerciseIndex: index)
            if spec.type == .tip, !presentingVocab { return [] }
            guard presentingVocab, !built.isEmpty else { return built }
            if let key = conjugationKey(spec), !tabled.contains(key) {
                tabled.insert(key)
                let ref = ExerciseRef(lessonID: lesson.id, exerciseIndex: index, subIndex: ExerciseRef.vocabCardSubIndexBase)
                return (conjugationCard(spec: spec, ref: ref).map { [$0] } ?? []) + built
            }
            guard spec.type.introducesVocab else { return built }
            let ids = (spec.vocab ?? Array(lesson.newVocab.prefix(6)))
                .filter { newWords.contains($0) && !presented.contains($0) }
            presented.formUnion(ids)
            let cards = ids.enumerated().compactMap { offset, vocabID in
                vocabCard(
                    vocabID: vocabID,
                    ref: ExerciseRef(
                        lessonID: lesson.id,
                        exerciseIndex: index,
                        subIndex: ExerciseRef.vocabCardSubIndexBase + offset
                    )
                )
            }
            return cards + built
        }
    }

    /// Hat die Lektion Vorstell- oder Hinweiskarten? Nur dann lohnt beim Wiederholen
    /// die Frage, ob sie nochmal kommen sollen.
    func presentsVocab(_ lesson: CourseLesson) -> Bool {
        exercises(for: lesson).contains(where: \.kind.isIntroduction)
    }

    /// Verb + Zeit einer Konjugationsübung („être|present“), nil bei anderen Übungen.
    /// Die Zeit wird aufgelöst, damit „present“ und „praesens“ im DE-Kurs zusammenfallen.
    func conjugationKey(_ spec: ExerciseSpec) -> String? {
        guard spec.type == .conjugation, let verb = spec.verb else { return nil }
        let tense = content.direction == .german
            ? (GermanConjugator.Tense(rawValue: spec.tense ?? "praesens") ?? .praesens).rawValue
            : (Conjugator.Tense(rawValue: spec.tense ?? "present") ?? .present).rawValue
        return verb + "|" + tense
    }

    /// Verb + Zeit, die schon in einer früheren Lektion konjugiert wurden — deren
    /// Tabelle kam dort.
    private func conjugatedBefore(_ lesson: CourseLesson) -> Set<String> {
        var keys = Set<String>()
        for other in content.orderedLessons {
            if other.id == lesson.id { break }
            keys.formUnion(other.exercises.compactMap(conjugationKey))
        }
        return keys
    }

    /// Baut eine einzelne Übung anhand ihrer Referenz wieder auf (Fehler üben).
    func exercise(for ref: ExerciseRef) -> RuntimeExercise? {
        guard let lesson = content.lessonByID[ref.lessonID],
              ref.exerciseIndex < lesson.exercises.count
        else { return nil }
        let spec = lesson.exercises[ref.exerciseIndex]
        return build(spec: spec, lesson: lesson, exerciseIndex: ref.exerciseIndex)
            .first { $0.ref.subIndex == ref.subIndex }
    }

    /// Baut eine Übung aus einem freistehenden Spec (Niveau-Prüfungen) — ohne
    /// Lektionskontext. Vokabel-Typen (vocabIntro/vocabProd/matching) brauchen
    /// eine Lektion und sind hier nicht erlaubt. `includeAudio: false` entfernt
    /// die Lautsprecher-Texte (Prüfungsmodus).
    func standaloneExercise(spec: ExerciseSpec, ref: ExerciseRef, includeAudio: Bool = true) -> RuntimeExercise? {
        let built: RuntimeExercise?
        switch spec.type {
        case .cloze:
            guard let text = spec.text, let answer = spec.answer else { return nil }
            built = clozeExercise(text: text, answer: answer, spec: spec, ref: ref)
        case .conjugation:
            built = conjugationExercise(spec: spec, ref: ref)
        case .wordOrder:
            built = wordOrderExercise(spec: spec, ref: ref)
        case .mcSentence:
            built = mcSentenceExercise(spec: spec, ref: ref)
        case .translate:
            built = translateExercise(spec: spec, ref: ref)
        case .errorCorrection:
            built = errorCorrectionExercise(spec: spec, ref: ref)
        case .vocabIntro, .vocabProd, .matching:
            return nil
        case .reading, .listening, .dictation, .scene, .tip, .speak, .roleplay:
            // Brauchen ihren Text, ihr Audio oder das Gespräch — nur in Lektionen.
            return nil
        }
        guard let built else { return nil }
        return includeAudio ? built : built.withoutAudio()
    }

    // MARK: Aufbau pro Spec-Typ

    private func build(spec: ExerciseSpec, lesson: CourseLesson, exerciseIndex: Int) -> [RuntimeExercise] {
        func ref(_ sub: Int) -> ExerciseRef {
            ExerciseRef(lessonID: lesson.id, exerciseIndex: exerciseIndex, subIndex: sub)
        }

        switch spec.type {
        case .vocabIntro:
            return (spec.vocab ?? []).enumerated().compactMap { sub, vocabID in
                vocabMC(vocabID: vocabID, pool: lesson.newVocab, ref: ref(sub), production: false)
            }

        case .vocabProd:
            return (spec.vocab ?? []).enumerated().compactMap { sub, vocabID in
                vocabMC(vocabID: vocabID, pool: lesson.newVocab, ref: ref(sub), production: true)
            }

        case .matching:
            let ids = spec.vocab ?? Array(lesson.newVocab.prefix(6))
            let pairs = ids.compactMap { id -> MatchingExercise.Pair? in
                guard let item = content.vocab(id) else { return nil }
                return MatchingExercise.Pair(id: item.id, fr: item.fr, de: item.de)
            }
            guard pairs.count >= 3 else { return [] }
            let exercise = MatchingExercise(
                instruction: String(localized: "Ordne die Paare zu"),
                pairs: pairs,
                audioLanguage: content.direction.targetLocaleID
            )
            return [RuntimeExercise(
                ref: ref(0),
                kind: .matching(exercise),
                vocabID: nil,
                promptSummary: "Wortpaare zuordnen",
                answerSummary: pairs.map { "\($0.fr) – \($0.de)" }.joined(separator: ", ")
            )]

        case .cloze:
            guard let text = spec.text, let answer = spec.answer else { return [] }
            return [clozeExercise(text: text, answer: answer, spec: spec, ref: ref(0))]

        case .conjugation:
            guard let exercise = conjugationExercise(spec: spec, ref: ref(0)) else { return [] }
            return [exercise]

        case .wordOrder:
            guard let exercise = wordOrderExercise(spec: spec, ref: ref(0)) else { return [] }
            return [exercise]

        case .mcSentence:
            guard let exercise = mcSentenceExercise(spec: spec, ref: ref(0)) else { return [] }
            return [exercise]

        case .translate:
            guard let exercise = translateExercise(spec: spec, ref: ref(0)) else { return [] }
            return [exercise]

        case .errorCorrection:
            guard let exercise = errorCorrectionExercise(spec: spec, ref: ref(0)) else { return [] }
            return [exercise]

        case .reading, .listening:
            return contextExercises(spec: spec, questions: spec.questions ?? [], lesson: lesson, exerciseIndex: exerciseIndex)

        case .dictation:
            return contextExercises(spec: spec, questions: [spec], lesson: lesson, exerciseIndex: exerciseIndex)

        // Ohne Bewertung, also im Nummernbereich der Vorstellkarten.
        case .scene:
            return sceneExercise(spec: spec, ref: ref(ExerciseRef.vocabCardSubIndexBase)).map { [$0] } ?? []

        case .tip:
            return tipExercise(spec: spec, ref: ref(ExerciseRef.vocabCardSubIndexBase)).map { [$0] } ?? []

        case .speak:
            return speakExercise(spec: spec, ref: ref(0)).map { [$0] } ?? []

        case .roleplay:
            return roleplayExercises(spec: spec, lesson: lesson, exerciseIndex: exerciseIndex)
        }
    }

    // MARK: Szene, Hinweis, Sprechen, Du bist Paul

    private func sceneExercise(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        let lines = DialogueLine.parse(
            passage: spec.passage ?? "", translation: spec.translation, role: nil,
            language: content.direction.targetLocaleID
        )
        guard !lines.isEmpty else { return nil }
        let words = (spec.vocab ?? []).compactMap { content.vocab($0) }
            .flatMap { SceneExercise.needles(for: pair.target($0)) }
        let scene = SceneExercise(
            instruction: String(localized: "Hör zu und lies mit"),
            title: spec.passageTitle,
            intro: spec.context,
            lines: lines,
            marks: words + (spec.marks ?? [])
        )
        return RuntimeExercise(
            ref: ref, kind: .scene(scene), vocabID: nil,
            promptSummary: spec.passageTitle ?? lines[0].text,
            answerSummary: ""
        )
    }

    private func tipExercise(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        guard let text = spec.text else { return nil }
        let targets = (pair.targetText(fr: spec.fr, de: spec.de) ?? "").components(separatedBy: "\n")
        let natives = (pair.nativeText(fr: spec.fr, de: spec.de) ?? "").components(separatedBy: "\n")
        let examples = zip(targets, natives).filter { !$0.0.isEmpty }.map {
            TipCard.Example(text: $0.0, translation: $0.1, audio: speech($0.0))
        }
        let card = TipCard(
            title: spec.passageTitle ?? String(localized: "Gut zu wissen"),
            text: text,
            examples: examples,
            stationTitle: spec.rule.flatMap { content.grammarByID[$0]?.title }
        )
        return RuntimeExercise(
            ref: ref, kind: .tip(card), vocabID: nil,
            promptSummary: card.title, answerSummary: text
        )
    }

    private func speakExercise(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        let language = content.direction.targetLocaleID
        let speak: SpeakExercise
        if let passage = spec.passage, let role = spec.role {
            speak = SpeakExercise(
                instruction: String(localized: "Du sprichst \(role)"),
                title: spec.passageTitle,
                intro: spec.context,
                lines: DialogueLine.parse(
                    passage: passage, translation: spec.translation, role: role, language: language
                )
            )
        } else if let target = pair.targetText(fr: spec.fr, de: spec.de) {
            speak = SpeakExercise(
                instruction: String(localized: "Sprich nach"),
                title: spec.passageTitle,
                intro: spec.context,
                lines: [DialogueLine(
                    speaker: "", text: target, translation: pair.nativeText(fr: spec.fr, de: spec.de),
                    audio: speech(target), isLearner: true
                )]
            )
        } else {
            return nil
        }
        let own = speak.lines.filter(\.isLearner)
        guard !own.isEmpty else { return nil }
        return RuntimeExercise(
            ref: ref, kind: .speak(speak), vocabID: nil,
            promptSummary: speak.title ?? speak.instruction,
            answerSummary: own.map(\.text).joined(separator: " ")
        )
    }

    /// Jede Antwort wird eine eigene Übung (`subIndex` = Schritt im Gespräch), die den
    /// Verlauf davor mitführt. So funktionieren Punktzahl, „Nochmal“ und „Fehler üben“
    /// wie bei Lesetexten. Im Verlauf steht immer die richtige Antwort.
    private func roleplayExercises(spec: ExerciseSpec, lesson: CourseLesson, exerciseIndex: Int) -> [RuntimeExercise] {
        let role = spec.role ?? "Paul"
        let title = spec.passageTitle ?? String(localized: "Du bist \(role)")
        let level = content.unitByLessonID[lesson.id]?.level ?? .a1
        var history: [DialogueLine] = []
        var result: [RuntimeExercise] = []

        func line(_ spec: DialogueLineSpec, speaker: String) -> DialogueLine? {
            guard let text = pair.targetText(fr: spec.fr, de: spec.de) else { return nil }
            return DialogueLine(
                speaker: speaker, text: text, translation: pair.nativeText(fr: spec.fr, de: spec.de),
                audio: speech(text, speaker: speaker), isLearner: speaker == role, mood: DialogueLine.mood(spec.mood)
            )
        }

        for (index, turn) in (spec.turns ?? []).enumerated() {
            if let said = turn.line.flatMap({ line($0, speaker: turn.speaker) }) { history.append(said) }
            guard let exercise = roleplayTurn(turn, role: role, line: line) else { continue }
            let ref = ExerciseRef(lessonID: lesson.id, exerciseIndex: exerciseIndex, subIndex: index)
            result.append(RuntimeExercise(
                ref: ref,
                kind: .roleplay(exercise),
                vocabID: nil,
                promptSummary: "\(title): \(turn.task)",
                answerSummary: exercise.correctLine.text,
                context: ExerciseContext(
                    // Gleich für das ganze Gespräch: Beim Weitergehen wächst der Verlauf.
                    key: "\(lesson.id)#\(exerciseIndex)#roleplay",
                    intro: spec.context,
                    passageTitle: title,
                    passage: nil,
                    listen: nil,
                    level: level,
                    conversation: history
                )
            ))
            history.append(exercise.correctLine)
            let answer = AnswerOutcome(correct: true, userAnswer: exercise.correctLine.text)
            if let reaction = exercise.reaction(to: answer) { history.append(reaction) }
        }
        return result
    }

    private func roleplayTurn(
        _ turn: RoleplayTurnSpec,
        role: String,
        line: (DialogueLineSpec, String) -> DialogueLine?
    ) -> RoleplayExercise? {
        if let typed = turn.typed {
            guard let own = line(DialogueLineSpec(fr: typed.fr, de: typed.de), role) else { return nil }
            var input = TextInputExercise(
                instruction: turn.task,
                prefix: "",
                suffix: "",
                answer: own.text,
                altAnswers: typed.altAnswers ?? [],
                hint: typed.hint,
                translation: nil,
                fullSolution: own.text,
                solutionAudio: own.audio,
                promptText: own.translation.map { "„\($0)“" },
                feedbackNote: own.translation
            )
            input.addressWords = AnswerChecker.addressWords(for: turn.speaker)
            return RoleplayExercise(
                question: .typed(input), correctLine: own, spokenLines: [:], reactions: [:],
                correctReaction: typed.reaction.flatMap { line($0, turn.speaker) },
                wrongReaction: typed.wrongReaction.flatMap { line($0, turn.speaker) }
            )
        }

        var spoken: [String: DialogueLine] = [:]
        var reactions: [String: DialogueLine] = [:]
        var correct: DialogueLine?
        for option in turn.options ?? [] {
            guard let own = line(DialogueLineSpec(fr: option.fr, de: option.de), role) else { continue }
            spoken[own.text] = own
            reactions[own.text] = option.reaction.flatMap { line($0, turn.speaker) }
            if option.correct == true, correct == nil { correct = own }
        }
        guard let correct, spoken.count >= 2 else { return nil }
        let options = spoken.keys.shuffled()
        guard let correctIndex = options.firstIndex(of: correct.text) else { return nil }
        let choice = MCExercise(
            instruction: turn.task, prompt: "", promptDetail: nil,
            options: options, correctIndex: correctIndex,
            explanation: correct.translation, solutionAudio: correct.audio
        )
        return RoleplayExercise(
            question: .choice(choice), correctLine: correct, spokenLines: spoken, reactions: reactions,
            correctReaction: nil, wrongReaction: nil
        )
    }

    // MARK: Lese- und Höraufgaben

    /// Baut die Fragen einer Lese-/Höraufgabe als normale Übungen, die den Text
    /// bzw. das Audio als `context` mitführen. `subIndex` = Position der Frage
    /// (auch wenn eine davor nicht baubar ist), damit „Fehler üben" sie findet.
    private func contextExercises(
        spec: ExerciseSpec,
        questions: [ExerciseSpec],
        lesson: CourseLesson,
        exerciseIndex: Int
    ) -> [RuntimeExercise] {
        let level = content.unitByLessonID[lesson.id]?.level ?? .a1
        let title: String
        switch spec.type {
        case .reading: title = spec.passageTitle ?? String(localized: "Lesetext")
        case .dictation: title = String(localized: "Diktat")
        default: title = spec.passageTitle ?? String(localized: "Hörtext")
        }

        return questions.enumerated().compactMap { sub, question in
            let ref = ExerciseRef(lessonID: lesson.id, exerciseIndex: exerciseIndex, subIndex: sub)
            guard let built = contextQuestion(question, ref: ref, hidesTranslation: Self.playsOwnSentence(question, in: spec))
            else { return nil }

            // Was der Abspielknopf vorliest: beim Diktat der Satz selbst, sonst der
            // Hörtext; ein Lückensatz ohne Hörtext wird vollständig vorgelesen.
            var listenText: String?
            if spec.type != .reading {
                if question.type == .dictation {
                    listenText = pair.targetText(fr: question.fr, de: question.de)
                } else if let script = spec.audioScript {
                    listenText = script
                } else if question.type == .cloze, let text = question.text, let answer = question.answer {
                    listenText = text.replacingOccurrences(of: "___", with: answer)
                }
            }
            let listen = listenText.map { SpeechText(text: $0, language: content.direction.targetLocaleID) }

            return RuntimeExercise(
                ref: built.ref,
                kind: built.kind,
                vocabID: built.vocabID,
                promptSummary: "\(title): \(built.promptSummary)",
                answerSummary: built.answerSummary,
                context: ExerciseContext(
                    key: "\(lesson.id)#\(exerciseIndex)#\(listenText ?? "")",
                    // Die Situation gehört zum Hörtext, nicht zu den Diktatsätzen.
                    intro: spec.type == .listening && question.type == .dictation ? nil : spec.context,
                    passageTitle: spec.type == .reading ? spec.passageTitle : nil,
                    passage: spec.type == .reading ? spec.passage : nil,
                    passageSpeech: spec.type == .reading ? speech(spec.passage) : nil,
                    listen: listen,
                    level: level
                )
            )
        }
    }

    /// Wird genau der Satz mit der Lücke vorgelesen? Dann verriete seine Übersetzung das
    /// gehörte Wort. Bei einem längeren Hörtext hilft sie, die richtige Stelle zu finden.
    static func playsOwnSentence(_ question: ExerciseSpec, in spec: ExerciseSpec) -> Bool {
        guard spec.type == .listening, question.type == .cloze,
              let text = question.text, let answer = question.answer else { return false }
        let sentence = text.replacingOccurrences(of: "___", with: answer)
        return (spec.audioScript ?? sentence) == sentence
    }

    /// Eine Frage zu einem Lese-/Hörtext.
    private func contextQuestion(_ question: ExerciseSpec, ref: ExerciseRef, hidesTranslation: Bool) -> RuntimeExercise? {
        switch question.type {
        case .mcSentence:
            // Fragen in der Muttersprache liest `targetSpeech` nicht vor.
            return mcSentenceExercise(spec: question, ref: ref)
        case .cloze:
            guard let text = question.text, let answer = question.answer else { return nil }
            return clozeExercise(
                text: text, answer: answer, spec: question, ref: ref, translationInFeedbackOnly: hidesTranslation
            )
        case .translate:
            return translateExercise(spec: question, ref: ref)
        case .errorCorrection:
            return errorCorrectionExercise(spec: question, ref: ref)
        case .dictation:
            return dictationExercise(spec: question, ref: ref)
        default:
            return nil
        }
    }

    /// Diktat: hören, dann tippen. Die Übersetzung kommt erst ins Feedback.
    private func dictationExercise(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        guard let target = pair.targetText(fr: spec.fr, de: spec.de) else { return nil }
        let native = pair.nativeText(fr: spec.fr, de: spec.de)
        let exercise = TextInputExercise(
            instruction: String(localized: "Diktat: Schreibe den Satz, den du hörst"),
            prefix: "",
            suffix: "",
            answer: target,
            altAnswers: spec.altAnswers ?? [],
            hint: spec.hint,
            translation: nil,
            fullSolution: target,
            solutionAudio: speech(target),
            promptText: String(localized: "Was hörst du?"),
            feedbackNote: native
        )
        return RuntimeExercise(
            ref: ref,
            kind: .textInput(exercise),
            vocabID: spec.vocab?.first,
            promptSummary: native ?? target,
            answerSummary: target
        )
    }

    private func wordOrderExercise(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        guard let target = pair.targetText(fr: spec.fr, de: spec.de),
              let native = pair.nativeText(fr: spec.fr, de: spec.de)
        else { return nil }
        let tokens = target.split(separator: " ").map(String.init)
        guard tokens.count >= 3 else { return nil }
        let exercise = WordOrderExercise(
            instruction: content.direction == .german
                ? String(localized: "Bilde den deutschen Satz")
                : String(localized: "Bilde den französischen Satz"),
            tokens: tokens,
            de: native,
            solutionAudio: speech(target),
            altAnswers: spec.altAnswers ?? []
        )
        return RuntimeExercise(
            ref: ref,
            kind: .wordOrder(exercise),
            vocabID: spec.vocab?.first,
            promptSummary: native,
            answerSummary: target
        )
    }

    private func mcSentenceExercise(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        guard let question = spec.question,
              let answer = spec.answer,
              let distractors = spec.distractors,
              !distractors.isEmpty
        else { return nil }
        var options = ([answer] + distractors).shuffled()
        options = dedupe(options)
        guard let correctIndex = options.firstIndex(of: answer) else { return nil }
        let exercise = MCExercise(
            instruction: String(localized: "Wähle die richtige Antwort"),
            prompt: question,
            promptDetail: nil,
            options: options,
            correctIndex: correctIndex,
            explanation: spec.translation,
            promptAudio: targetSpeech(question),
            solutionAudio: targetSpeech(answer)
        )
        return RuntimeExercise(
            ref: ref,
            kind: .multipleChoice(exercise),
            vocabID: spec.vocab?.first,
            promptSummary: question,
            answerSummary: answer
        )
    }

    private func translateExercise(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        guard let target = pair.targetText(fr: spec.fr, de: spec.de),
              let native = pair.nativeText(fr: spec.fr, de: spec.de)
        else { return nil }
        let exercise = TextInputExercise(
            instruction: content.direction == .german
                ? String(localized: "Übersetze ins Deutsche")
                : String(localized: "Übersetze ins Französische"),
            prefix: "",
            suffix: "",
            answer: target,
            altAnswers: spec.altAnswers ?? [],
            hint: spec.hint,
            translation: native,
            fullSolution: target,
            solutionAudio: speech(target)
        )
        return RuntimeExercise(
            ref: ref,
            kind: .textInput(exercise),
            vocabID: spec.vocab?.first,
            promptSummary: native,
            answerSummary: target
        )
    }

    private func errorCorrectionExercise(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        guard let faulty = spec.text,
              let answer = spec.answer,
              let distractors = spec.distractors,
              !distractors.isEmpty
        else { return nil }
        var options = ([answer] + distractors).shuffled()
        options = dedupe(options)
        guard let correctIndex = options.firstIndex(of: answer) else { return nil }
        let exercise = MCExercise(
            instruction: String(localized: "Dieser Satz enthält einen Fehler. Wähle die richtige Version:"),
            prompt: "✗ \(faulty)",
            promptDetail: spec.translation,
            options: options,
            correctIndex: correctIndex,
            explanation: spec.hint,
            // Den fehlerhaften Satz bewusst nicht vorlesen — nur die Korrektur.
            solutionAudio: speech(answer)
        )
        return RuntimeExercise(
            ref: ref,
            kind: .multipleChoice(exercise),
            vocabID: spec.vocab?.first,
            promptSummary: faulty,
            answerSummary: answer
        )
    }

    private func vocabCard(vocabID: String, ref: ExerciseRef) -> RuntimeExercise? {
        guard let item = content.vocab(vocabID) else { return nil }
        var detailParts: [String] = [item.pos.label]
        if let genderDetail = pair.genderDetail(item) { detailParts.append(genderDetail) }
        let example = pair.targetExample(item)
        let card = VocabCard(
            instruction: String(localized: "Neues Wort"),
            word: pair.target(item),
            translation: pair.native(item),
            detail: detailParts.joined(separator: " · "),
            example: example,
            exampleTranslation: example == nil ? nil : pair.nativeExample(item),
            note: pair.note(item),
            wordAudio: speech(pair.target(item)),
            exampleAudio: speech(example)
        )
        return RuntimeExercise(
            ref: ref,
            kind: .vocabCard(card),
            vocabID: item.id,
            promptSummary: card.word,
            answerSummary: card.translation
        )
    }

    /// Tabellenkarte: alle Formen eines Verbs in der Zeit der folgenden Konjugation.
    private func conjugationCard(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        guard let infinitive = spec.verb else { return nil }
        let translation: String
        let tenseLabel: String
        let rows: [(pronoun: String, form: String)]
        if content.direction == .german {
            guard let verb = content.germanConjugator.verb(infinitive) else { return nil }
            let tense = GermanConjugator.Tense(rawValue: spec.tense ?? "praesens") ?? .praesens
            translation = verb.fr
            tenseLabel = tense.label
            rows = content.germanConjugator.table(for: verb, tense: tense)
        } else {
            guard let verb = content.conjugator.verb(infinitive) else { return nil }
            let tense = Conjugator.Tense(rawValue: spec.tense ?? "present") ?? .present
            translation = verb.de
            tenseLabel = tense.label
            rows = content.conjugator.table(for: verb, tense: tense)
        }
        guard !rows.isEmpty else { return nil }
        let forms = rows.map { row in
            ConjugationRow(pronoun: row.pronoun, form: row.form, audio: speech(Self.spokenRow(row)))
        }
        let card = VocabCard(
            instruction: String(localized: "Neue Formen"),
            word: infinitive,
            translation: translation,
            detail: tenseLabel,
            example: nil,
            exampleTranslation: nil,
            note: nil,
            wordAudio: speech(infinitive),
            exampleAudio: nil,
            forms: forms
        )
        return RuntimeExercise(
            ref: ref,
            kind: .vocabCard(card),
            vocabID: nil,
            promptSummary: "\(infinitive) · \(tenseLabel)",
            answerSummary: rows.map { "\($0.pronoun) \($0.form)" }.joined(separator: ", ")
        )
    }

    /// Vorlesbare Zeile: „il/elle“ → „il“, „j'“ ohne Leerzeichen, „allé(e)“ → „allé“.
    static func spokenRow(_ row: (pronoun: String, form: String)) -> String {
        var pronoun = row.pronoun.components(separatedBy: "/").first ?? row.pronoun
        if pronoun.hasPrefix("(") { pronoun = "" }  // Imperativ: „(du)“ wird nicht gesprochen
        let form = row.form.replacingOccurrences(of: "\\([^)]*\\)", with: "", options: .regularExpression)
        if pronoun.isEmpty { return form }
        return pronoun.hasSuffix("'") ? pronoun + form : pronoun + " " + form
    }

    /// Wortabfrage zu einem schon eingeführten Wort (Aufwärmen, Blitzrunde): zum Tippen,
    /// wenn `typed` und der Eintrag sich dafür eignet, sonst zum Auswählen.
    /// `known`: Vokabeln, aus denen die falschen Antworten kommen dürfen.
    func reviewExercise(vocabID: String, known: [String], typed: Bool, ref: ExerciseRef) -> RuntimeExercise? {
        guard typed, let item = content.vocab(vocabID) else {
            return vocabMC(vocabID: vocabID, pool: known, ref: ref, production: typed)
        }
        let target = pair.target(item)
        let native = pair.native(item)
        let forms = WarmUp.typedForms(of: target)
        guard let answer = forms.first else {
            return vocabMC(vocabID: vocabID, pool: known, ref: ref, production: true)
        }
        // „gut“ heißt bien und bon: Jede Vokabel mit derselben Übersetzung zählt.
        let synonyms = content.vocabulary
            .filter { $0.id != item.id && pair.native($0) == native }
            .flatMap { WarmUp.typedForms(of: pair.target($0)) }
        let input = TextInputExercise(
            instruction: content.direction == .german
                ? String(localized: "Wie heißt das auf Deutsch?")
                : String(localized: "Wie heißt das auf Französisch?"),
            prefix: "",
            suffix: "",
            answer: answer,
            altAnswers: Array(forms.dropFirst()) + synonyms,
            hint: nil,
            translation: nil,
            fullSolution: target,
            solutionAudio: speech(target),
            promptText: native
        )
        return RuntimeExercise(
            ref: ref,
            kind: .textInput(input),
            vocabID: item.id,
            promptSummary: native,
            answerSummary: target
        )
    }

    private func vocabMC(
        vocabID: String,
        pool: [String],
        ref: ExerciseRef,
        production: Bool
    ) -> RuntimeExercise? {
        guard let item = content.vocab(vocabID) else { return nil }
        let distractors = content.distractors(for: item, count: 3, preferring: pool)
        guard distractors.count >= 2 else { return nil }

        let correct = production ? pair.target(item) : pair.native(item)
        var options = ([correct] + distractors.map { production ? pair.target($0) : pair.native($0) }).shuffled()
        options = dedupe(options)
        guard let correctIndex = options.firstIndex(of: correct) else { return nil }

        var detailParts: [String] = [item.pos.label]
        if let genderDetail = pair.genderDetail(item), !production { detailParts.append(genderDetail) }

        var explanation: String?
        if let targetExample = pair.targetExample(item), let nativeExample = pair.nativeExample(item) {
            explanation = "\(targetExample) — \(nativeExample)"
        } else if let note = pair.note(item) {
            explanation = note
        }

        let productionInstruction = content.direction == .german
            ? String(localized: "Wie heißt das auf Deutsch?")
            : String(localized: "Wie heißt das auf Französisch?")
        let exercise = MCExercise(
            instruction: production ? productionInstruction : String(localized: "Was bedeutet das?"),
            prompt: production ? pair.native(item) : pair.target(item),
            promptDetail: production ? nil : detailParts.joined(separator: " · "),
            options: options,
            correctIndex: correctIndex,
            explanation: explanation,
            // Erkennen: der Prompt ist das Lernsprachen-Wort. Produktion: der
            // Prompt ist Muttersprache, hörbar wird die Lösung im Feedback.
            promptAudio: production ? nil : speech(pair.target(item)),
            solutionAudio: production ? speech(correct) : nil
        )
        return RuntimeExercise(
            ref: ref,
            kind: .multipleChoice(exercise),
            vocabID: item.id,
            promptSummary: exercise.prompt,
            answerSummary: correct
        )
    }

    private func clozeExercise(
        text: String, answer: String, spec: ExerciseSpec, ref: ExerciseRef, translationInFeedbackOnly: Bool = false
    ) -> RuntimeExercise {
        let fullSolution = text.replacingOccurrences(of: "___", with: answer)

        if let choices = spec.choices, choices.count >= 2 {
            var options = choices
            if !options.contains(answer) { options.append(answer) }
            options = dedupe(options.shuffled())
            let correctIndex = options.firstIndex(of: answer) ?? 0
            let exercise = MCExercise(
                instruction: String(localized: "Was gehört in die Lücke?"),
                prompt: text,
                promptDetail: translationInFeedbackOnly ? nil : spec.translation,
                options: options,
                correctIndex: correctIndex,
                explanation: translationInFeedbackOnly ? spec.translation ?? spec.hint : spec.hint,
                solutionAudio: speech(fullSolution)
            )
            return RuntimeExercise(
                ref: ref,
                kind: .multipleChoice(exercise),
                vocabID: spec.vocab?.first,
                promptSummary: text,
                answerSummary: answer
            )
        }

        let parts = text.components(separatedBy: "___")
        let exercise = TextInputExercise(
            instruction: String(localized: "Setze das fehlende Wort ein"),
            prefix: parts.first ?? "",
            suffix: parts.count > 1 ? parts[1] : "",
            answer: answer,
            altAnswers: spec.altAnswers ?? [],
            hint: spec.hint,
            translation: translationInFeedbackOnly ? nil : spec.translation,
            fullSolution: fullSolution,
            solutionAudio: speech(fullSolution),
            feedbackNote: translationInFeedbackOnly ? spec.translation : nil
        )
        return RuntimeExercise(
            ref: ref,
            kind: .textInput(exercise),
            vocabID: spec.vocab?.first,
            promptSummary: text,
            answerSummary: answer
        )
    }

    private func conjugationExercise(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        if content.direction == .german {
            return germanConjugationExercise(spec: spec, ref: ref)
        }
        guard let infinitive = spec.verb,
              let verb = content.conjugator.verb(infinitive),
              let person = spec.person,
              (0...5).contains(person)
        else { return nil }

        let tense = Conjugator.Tense(rawValue: spec.tense ?? "present") ?? .present
        guard let answer = content.conjugator.form(of: verb, tense: tense, person: person) else {
            return nil
        }

        let pronoun: String
        let elided = person == 0 && Conjugator.elidesAfterJe(answer)
        switch person {
        case 0: pronoun = elided ? "j'" : "je"
        case 2: pronoun = "il"
        case 5: pronoun = "ils"
        default: pronoun = Conjugator.tablePronouns[person]
        }

        var prefix = elided ? pronoun : pronoun + " "
        if tense == .subjonctifPresent {
            prefix = (pronoun.hasPrefix("il") ? "qu'" : "que ") + prefix
        }
        let fullSolution = prefix + answer
        // Vokabel-IDs sind ASCII (v_ecouter), Infinitive tragen Akzente (écouter).
        let vocabKey = "v_" + AnswerChecker.stripDiacritics(infinitive)
            .replacingOccurrences(of: "se ", with: "se_")
            .replacingOccurrences(of: "s'", with: "s")
        let vocabID = content.vocabByID[vocabKey] != nil ? vocabKey : nil

        // Angleichung in zusammengesetzten être-Zeiten (inkl. Reflexive):
        // alle Partizip-Varianten akzeptieren.
        var altAnswers: [String] = []
        var hint = spec.hint
        if tense.isCompound, content.conjugator.usesEtreAuxiliary(verb) {
            let head = answer.components(separatedBy: " ").dropLast().joined(separator: " ")
            altAnswers = content.conjugator.participleVariants(of: verb, person: person)
                .map { head + " " + $0 }
                .filter { $0 != answer }
            if hint == nil {
                hint = "Mit être — das Partizip gleicht sich an (alle Formen zählen)."
            }
        }

        let exercise = TextInputExercise(
            instruction: String(localized: "Konjugiere «\(infinitive)» (\(verb.de)) — \(tense.label)"),
            prefix: prefix,
            suffix: "",
            answer: answer,
            altAnswers: altAnswers,
            hint: hint,
            translation: spec.translation,
            fullSolution: fullSolution,
            solutionAudio: speech(fullSolution)
        )
        return RuntimeExercise(
            ref: ref,
            kind: .textInput(exercise),
            vocabID: vocabID,
            promptSummary: "\(pronoun) … (\(infinitive), \(tense.label))",
            answerSummary: fullSolution
        )
    }

    /// Konjugationsübung des Deutsch-Kurses: Tempora und Pronomen aus dem
    /// GermanConjugator; Imperativ ohne Subjektpronomen (Personenhinweis in
    /// der Anweisung). Kein Vokabel-Link — die Vokabel-IDs sind FR-basiert.
    private func germanConjugationExercise(spec: ExerciseSpec, ref: ExerciseRef) -> RuntimeExercise? {
        guard let infinitive = spec.verb,
              let verb = content.germanConjugator.verb(infinitive),
              let person = spec.person,
              (0...5).contains(person)
        else { return nil }

        let tense = GermanConjugator.Tense(rawValue: spec.tense ?? "praesens") ?? .praesens
        guard let answer = content.germanConjugator.form(of: verb, tense: tense, person: person) else {
            return nil
        }

        let instruction: String
        let prefix: String
        let pronoun: String
        if tense == .imperativ {
            let personHint = person == 1 ? "du" : person == 4 ? "ihr" : "Sie"
            instruction = String(localized: "Imperativ von „\(infinitive)“ (\(verb.fr)) — \(personHint)-Form")
            prefix = ""
            pronoun = "(\(personHint))"
        } else {
            switch person {
            case 2: pronoun = "er"
            case 5: pronoun = "sie"
            default: pronoun = GermanConjugator.tablePronouns[person]
            }
            instruction = String(localized: "Konjugiere „\(infinitive)“ (\(verb.fr)) — \(tense.label)")
            prefix = pronoun + " "
        }

        let exercise = TextInputExercise(
            instruction: instruction,
            prefix: prefix,
            suffix: "",
            answer: answer,
            altAnswers: spec.altAnswers ?? [],
            hint: spec.hint,
            translation: spec.translation,
            fullSolution: prefix + answer,
            solutionAudio: speech(prefix + answer)
        )
        return RuntimeExercise(
            ref: ref,
            kind: .textInput(exercise),
            vocabID: nil,
            promptSummary: "\(pronoun) … (\(infinitive), \(tense.label))",
            answerSummary: prefix + answer
        )
    }

    private func dedupe(_ options: [String]) -> [String] {
        var seen = Set<String>()
        return options.filter { seen.insert($0).inserted }
    }
}

// MARK: - Antwortbewertung für Freitext

enum AnswerChecker {
    enum Result {
        case correct
        /// Nur Akzente/Diakritika oder Bindestriche weichen ab — zählt als
        /// richtig, mit Hinweis auf die Schreibweise.
        case correctWithAccentHint
        case wrong
    }

    static func check(input: String, answer: String) -> Result {
        let a = normalize(input)
        let b = normalize(answer)
        if a == b { return .correct }
        if stripDiacritics(a) == stripDiacritics(b) { return .correctWithAccentHint }
        // „parles tu“ statt „parles-tu“, „vingt et un“ statt „vingt-et-un“: auf dem
        // Handy ein Tippdetail, kein Sprachfehler — richtig mit Hinweis.
        if unhyphenated(stripDiacritics(a)) == unhyphenated(stripDiacritics(b)) { return .correctWithAccentHint }
        // „fuenf“ statt „fünf“: die übliche Schreibung ohne deutsche Tastatur.
        if stripDiacritics(a) == stripDiacritics(spelledOutUmlauts(b)) { return .correctWithAccentHint }
        return .wrong
    }

    private static func spelledOutUmlauts(_ s: String) -> String {
        s.replacingOccurrences(of: "ä", with: "ae")
            .replacingOccurrences(of: "ö", with: "oe")
            .replacingOccurrences(of: "ü", with: "ue")
    }

    /// Womit man die Figur ansprechen darf: ihr Name, dazu „madame" oder „monsieur",
    /// wenn sie als Dame oder Herr auftritt.
    static func addressWords(for speaker: String) -> Set<String> {
        var words = Set(normalize(speaker).split(separator: " ").map(String.init))
        // Am Wortende: „Marktfrau“ ist auch eine Frau.
        func has(_ endings: [String]) -> Bool { words.contains { word in endings.contains { word.hasSuffix($0) } } }
        if has(["dame", "frau", "femme", "vendeuse"]) { words.insert("madame") }
        if has(["herr", "mann", "homme", "vendeur"]) { words.insert("monsieur") }
        return words
    }

    private static func unhyphenated(_ s: String) -> String {
        s.replacingOccurrences(of: "-", with: " ")
            .components(separatedBy: " ")
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func normalize(_ s: String) -> String {
        // Satzzeichen sind für die Bewertung egal (Apostroph und Bindestrich nicht —
        // die sind bedeutungstragend: j'ai, est-ce que).
        let punctuation = CharacterSet(charactersIn: ".,!?;:…«»\"„“”()")
        let cleaned = s.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            // Uhrzeiten: „7h30“, „7 h 30“, „7:30“ sowie „7 h“ und „7 heures“ sind dieselbe Antwort.
            .replacingOccurrences(of: "(?<=\\d)(\\s*(h|heures?)\\s*|:)(?=\\d|\\W|$)", with: " h ", options: .regularExpression)
            .replacingOccurrences(of: "€", with: " € ")
            .components(separatedBy: punctuation)
            .joined()
        return cleaned
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func stripDiacritics(_ s: String) -> String {
        // ß→ss vor dem Falten: Umlaut-/Eszett-Fehler zählen im Deutsch-Kurs
        // wie Akzentfehler im Französischen als „richtig mit Hinweis".
        s.replacingOccurrences(of: "ß", with: "ss")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
            .replacingOccurrences(of: "œ", with: "oe")
    }
}
