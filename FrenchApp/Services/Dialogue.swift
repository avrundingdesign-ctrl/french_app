import Foundation

/// Die Figuren beider Geschichten (Paris und Berlin) und wer sie auf dem Bildschirm
/// spielt. Namen ohne Eintrag (die eigene Rolle, Nebenfiguren) bekommen einen Kreis
/// mit Anfangsbuchstaben.
enum StoryCast {
    static func member(named name: String) -> CastMember? {
        switch name {
        case "Léa", "Lena": return .mimi
        case "Thomas", "Tom": return .gaston
        case "Madame Martin", "Herr Meier": return .plume
        case "Filou": return .filou
        case "Praline": return .praline
        default: return nil
        }
    }
}

/// Eine gesprochene Zeile: Szene, „Rolle sprechen“ und „Du bist Paul“.
struct DialogueLine: Hashable {
    /// Leer = Erzähler.
    let speaker: String
    let text: String
    let translation: String?
    let audio: SpeechText?
    /// Zeile der Figur, die man selbst spielt.
    var isLearner = false
    var mood: FoxMood = .idle

    var member: CastMember? { StoryCast.member(named: speaker) }

    /// Zerlegt „Paul : Bonjour !“ in Name und Text; ohne Namen ist es der Erzähler.
    static func split(_ line: String) -> (speaker: String, text: String) {
        guard let match = line.firstMatch(of: /^\s*([^:\n]{1,40}?)\s*:\s+(\S.*)$/) else {
            return ("", line.trimmingCharacters(in: .whitespaces))
        }
        return (String(match.1), String(match.2).trimmingCharacters(in: .whitespaces))
    }

    /// Alle Zeilen eines Dialogs. Die Übersetzung hat dieselben Zeilen, ohne Namen.
    static func parse(passage: String, translation: String?, role: String?, language: String) -> [DialogueLine] {
        func lines(_ text: String) -> [String] {
            text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        }
        let translations = lines(translation ?? "")
        return lines(passage).enumerated().map { index, raw in
            let (speaker, text) = split(raw)
            return DialogueLine(
                speaker: speaker,
                text: text,
                translation: translations.indices.contains(index) ? translations[index] : nil,
                audio: SpeechText(text: text, language: language, speaker: speaker.isEmpty ? nil : speaker),
                isLearner: role != nil && speaker == role
            )
        }
    }

    /// Miene aus dem Inhalt („oops“); Unbekanntes bleibt neutral.
    static func mood(_ name: String?) -> FoxMood {
        switch name {
        case "happy": return .happy
        case "oops": return .oops
        case "thinking": return .thinking
        case "wave": return .wave
        case "cheer": return .cheer
        default: return .idle
        }
    }
}

/// Szene der Geschichte: hören und lesen, Zeile antippen für die Übersetzung.
struct SceneExercise {
    let instruction: String
    let title: String?
    /// Situation in der Muttersprache.
    let intro: String?
    let lines: [DialogueLine]
    /// Textstellen, die markiert werden: neue Wörter und Formen.
    let marks: [String]

    /// Stellen einer Zeile, die markiert werden — nur ganze Wörter, ohne Überlappung.
    func markedRanges(in text: String) -> [Range<String.Index>] {
        var result: [Range<String.Index>] = []
        for mark in marks.sorted(by: { $0.count > $1.count }) {
            var start = text.startIndex
            while let found = text.range(of: mark, options: .caseInsensitive, range: start..<text.endIndex) {
                start = found.upperBound
                let before = found.lowerBound == text.startIndex ? nil : text[text.index(before: found.lowerBound)]
                let after = found.upperBound == text.endIndex ? nil : text[found.upperBound]
                let isWord = !(before?.isLetter ?? false) && !(after?.isLetter ?? false)
                if isWord, !result.contains(where: { $0.overlaps(found) }) { result.append(found) }
            }
        }
        return result.sorted { $0.lowerBound < $1.lowerBound }
    }

    /// Suchtexte zu einem Vokabeleintrag: „le chat“ → chat, „fatigué(e)“ → fatigué,
    /// fatiguée, „je m'appelle …“ → je m'appelle.
    static func needles(for entry: String) -> [String] {
        let cleaned = entry.replacingOccurrences(of: "…", with: "").trimmingCharacters(in: .whitespaces)
        var forms: [String] = []
        for part in cleaned.components(separatedBy: " / ") {
            forms.append(part.replacingOccurrences(of: "\\s*\\([^)]*\\)", with: "", options: .regularExpression))
            forms.append(part.replacingOccurrences(of: "[()]", with: "", options: .regularExpression))
        }
        let articles = ["le ", "la ", "les ", "l'", "un ", "une ", "des ", "der ", "die ", "das ", "ein ", "eine "]
        return forms.map { form in
            articles.first { form.hasPrefix($0) }.map { String(form.dropFirst($0.count)) } ?? form
        }
        .filter { !$0.isEmpty }
        .reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}

/// Hinweiskarte: ein Satz, ein Beispiel, Verweis auf die Station.
struct TipCard {
    struct Example: Hashable {
        let text: String
        let translation: String
        let audio: SpeechText?
    }

    let title: String
    let text: String
    let examples: [Example]
    /// Titel der Station, die mehr erklärt; nil bei Karten ohne Station (Laut der Einheit).
    let stationTitle: String?
}

/// Laut sprechen: ein einzelner Satz oder alle Zeilen einer Rolle.
///
/// Gewertet wird nur, was gelingt: Wer überspringt, kein Mikrofon hat oder nicht
/// verstanden wird, verliert keine Punkte — die Spracherkennung irrt sich bei
/// Anfängern zu oft, um ihre Fehler anzurechnen.
struct SpeakExercise {
    let instruction: String
    let title: String?
    let intro: String?
    /// Bei einem Einzelsatz genau eine Zeile mit `isLearner`.
    let lines: [DialogueLine]

    var isRole: Bool { lines.count > 1 }
}

/// Eine Antwort in „Du bist Paul“. Der Verlauf davor steht im `ExerciseContext`.
struct RoleplayExercise {
    enum Question {
        case choice(MCExercise)
        case typed(TextInputExercise)
    }

    let question: Question
    /// Die richtige Antwort — mit ihr geht das Gespräch weiter, auch nach einem Fehler.
    let correctLine: DialogueLine
    /// Auswahl: die eigene Zeile und die Reaktion je Antworttext.
    let spokenLines: [String: DialogueLine]
    let reactions: [String: DialogueLine]
    /// Tippen: Reaktion auf eine richtige bzw. falsche Eingabe.
    let correctReaction: DialogueLine?
    let wrongReaction: DialogueLine?

    /// Was man selbst gesagt hat. Falsch Getipptes wird nicht als Sprechblase wiederholt.
    func spoken(for outcome: AnswerOutcome) -> DialogueLine? {
        switch question {
        case .choice: return outcome.userAnswer.flatMap { spokenLines[$0] }
        case .typed: return outcome.correct ? correctLine : nil
        }
    }

    func reaction(to outcome: AnswerOutcome) -> DialogueLine? {
        switch question {
        case .choice: return outcome.userAnswer.flatMap { reactions[$0] }
        case .typed: return outcome.correct ? correctReaction : wrongReaction
        }
    }
}
