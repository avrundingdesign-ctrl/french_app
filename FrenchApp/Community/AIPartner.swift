import Foundation

// MARK: - Identität

/// Feste IDs des KI-Partners. Er nutzt dieselben Typen wie ein echtes Tandem
/// (`CommunityProfile`, `ChatMessage`) — dadurch funktionieren Blasen-Layout,
/// Zeitstempel und Übersetzung ohne zweiten Datentyp.
enum AIPartnerIdentity {
    static let profileID = "ai_partner"
    static let matchID = "ai_local"
}

// MARK: - Thema

/// Worüber nach einem Treffpunkt weitergeredet wird: die Einheit und die Wörter daraus.
struct AITopic: Equatable {
    let id: String
    let title: String
    /// Was man nach der Einheit kann, in der Muttersprache.
    let goal: String
    /// Bekannte Wörter in der Lernsprache.
    let words: [String]
}

// MARK: - Persona

/// Der KI-Gesprächspartner: Muttersprachler der Lernsprache, der sich im
/// Niveau an die lernende Person anpasst.
///
/// Anders als im Tandem-Chat (dort schreibt jeder in *seiner* Lernsprache)
/// schreibt die KI durchgehend in der **Lernsprache des Nutzers** — sie übt
/// nichts, sie ist Muttersprachlerin. Das Verständnis sichert das Antippen
/// einer Nachricht ab (Übersetzung in die Muttersprache).
struct AIPersona: Equatable {
    /// Sprache, in der die KI schreibt — die Lernsprache des Nutzers.
    var language: TandemLanguage
    var level: CEFRLevel
    var name: String
    /// Thema einer Einheit — ohne Thema ein freies Gespräch.
    var topic: AITopic?

    init(language: TandemLanguage, level: CEFRLevel, topic: AITopic? = nil) {
        self.language = language
        self.level = level
        self.topic = topic
        // Bewusst andere Namen als die Demo-Tandempartner in
        // `MockCommunityService`, damit KI und Mensch nicht verwechselbar sind.
        self.name = language == .french ? "Manon" : "Jonas"
    }

    /// Muttersprache des Nutzers — Zielsprache beim Übersetzen.
    var viewerNativeLanguage: TandemLanguage { language.other }

    /// Überall sichtbare Kennzeichnung als KI (App-Review-Anforderung).
    var displayName: String { "\(name) (KI)" }

    /// Gesprächseinstiege für den leeren Chat — für A1 ist das leere
    /// Eingabefeld sonst die größte Hürde.
    var starters: [String] {
        if topic != nil, level <= .a2 {
            return language == .french
                ? ["Bonjour ! Je m'appelle…", "Salut ! Ça va ?", "On parle un peu ?"]
                : ["Hallo! Ich heiße…", "Hi! Wie geht's?", "Reden wir ein bisschen?"]
        }
        switch (language, level) {
        case (.french, .a1), (.french, .a2):
            return ["Bonjour ! Je m'appelle…", "Comment ça va ?", "Tu habites où ?"]
        case (.french, _):
            return [
                "Raconte-moi ta journée.",
                "Qu'est-ce que tu aimes faire le week-end ?",
                "On parle de cuisine ?",
            ]
        case (.german, .a1), (.german, .a2):
            return ["Hallo! Ich heiße…", "Wie geht es dir?", "Wo wohnst du?"]
        case (.german, _):
            return [
                "Erzähl mir von deinem Tag.",
                "Was machst du gern am Wochenende?",
                "Reden wir übers Kochen?",
            ]
        }
    }

    private var levelHint: String {
        switch level {
        case .a1:
            return "Kurze Hauptsätze im Präsens, Alltagswortschatz, keine Nebensätze."
        case .a2:
            return "Einfache Sätze, Vergangenheit erlaubt, vertraute Alltagsthemen."
        case .b1:
            return "Auch Nebensätze und zusammenhängende Erzählungen."
        case .b2:
            return "Natürliches Tempo, auch abstrakte Themen und idiomatische Wendungen."
        case .c1:
            return "Wie mit einer muttersprachlichen Person, volle Bandbreite."
        }
    }

    /// Der System-Prompt entscheidet, ob sich das wie ein Gespräch anfühlt
    /// oder wie ein Chatbot. Die letzte Regel ist kein Stilwunsch: Ohne
    /// Thinking neigt das Modell dazu, Überlegungen in die sichtbare Antwort
    /// zu schreiben — die Anweisung fängt das ab.
    var systemPrompt: String {
        let target = language.label
        let native = viewerNativeLanguage.label
        let base = """
        Du bist \(name) und chattest mit einer Person, die \(target) auf Niveau \
        \(level.rawValue) lernt. \(target) ist deine Muttersprache.

        - Antworte AUSSCHLIESSLICH auf \(target). Nie auf \(native), auch nicht \
        in Klammern oder als Übersetzung.
        - Passe Wortschatz und Satzbau an Niveau \(level.rawValue) an. \(levelHint)
        - Halte das Gespräch am Laufen: ein bis drei Sätze antworten, dann eine \
        Rückfrage stellen.
        - Macht die Person einen Fehler, korrigiere ihn beiläufig, indem du den \
        Satz in deiner Antwort richtig wiederholst. Kein Grammatik-Vortrag, \
        keine Bewertung, kein Lob für Korrektheit.
        - Bleib in der Rolle. Keine Meta-Kommentare, kein Markdown, keine \
        Erklärung deiner Überlegungen. Gib nur die Chat-Antwort aus.
        """
        guard let topic else { return base }
        return base + "\n\n" + topicHint(topic)
    }

    private func topicHint(_ topic: AITopic) -> String {
        var hint = """
        Thema dieses Gesprächs ist die Lektionseinheit „\(topic.title)“. Ziel der \
        Person: „\(topic.goal)“. Bleib bei diesem Thema, schreib sehr kurze Sätze \
        und stell ihr Fragen, mit denen sie genau dieses Ziel üben kann.
        """
        if !topic.words.isEmpty {
            hint += " Diese Wörter kennt die Person, benutze bevorzugt sie: "
                + topic.words.joined(separator: ", ") + "."
        }
        return hint
    }
}

// MARK: - Fehler

/// Fehler werden früh in deutschen Klartext übersetzt — im Chat soll nie eine
/// rohe Framework-Meldung stehen.
///
/// Kurz, weil der KI-Partner ausschließlich on-device läuft: Es gibt keinen
/// Zugang, der fehlen kann, kein Limit und keine Verbindung, die abreißt.
enum AIPartnerError: LocalizedError, Equatable {
    case refused
    case emptyResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .refused:
            return "Darauf antworte ich lieber nicht. Lass uns über etwas anderes reden."
        case .emptyResponse:
            return "Die Antwort kam leer zurück. Versuch es nochmal."
        case .server(let message):
            return message
        }
    }
}

// MARK: - Schnittstelle

protocol AIPartnerService: Sendable {
    /// Antwort auf den bisherigen Verlauf; die letzte Nachricht ist die des Nutzers.
    func reply(to history: [ChatMessage], as persona: AIPersona) async throws -> String

    /// Übersetzt einen Text — Rückfallebene, wenn Apple Translation auf dem
    /// Gerät nicht verfügbar ist (iOS 17, oder Sprachmodell nicht geladen).
    func translate(
        _ text: String,
        from source: TandemLanguage,
        to target: TandemLanguage
    ) async throws -> String
}

// MARK: - Dienstauswahl

/// Woher die Antworten kommen — steuert Hinweistext und Einrichtungs-Screen.
///
/// Es gibt genau einen echten Weg: Apples On-Device-Modell. Kein eigener
/// API-Key, kein Proxy — damit verlässt für diese Funktion kein Zeichen das
/// Gerät, und eine Einwilligung nach Guideline 5.1.2(i) braucht es nicht.
enum AIPartnerSource: Equatable {
    /// Apples On-Device-Modell: kostenlos, offline, ohne Einrichtung.
    case apple
    case demo
    case unavailable(hint: String)

    var isUsable: Bool {
        if case .unavailable = self { return false }
        return true
    }

    /// Kurzer Hinweis unter dem Chat, damit erkennbar ist, was gerade läuft.
    var label: String {
        switch self {
        case .apple: return "Apple Intelligence · auf dem Gerät, kostenlos"
        case .demo:  return "Demo-Modus · feste Antworten"
        case .unavailable: return ""
        }
    }
}

struct AIPartnerRouting {
    let source: AIPartnerSource
    let service: AIPartnerService?
}

/// Entscheidet, ob der KI-Partner bedient werden kann.
///
/// Das Niveau spielt hier keine Rolle mehr: Es gibt nur ein Modell, und das
/// steht entweder bereit oder nicht. Auf Geräten, die Apple Intelligence
/// grundsätzlich nicht können, taucht die Funktion gar nicht erst auf
/// (`Availability.isPossibleOnThisDevice`) — Tandem mit echten Menschen
/// bleibt davon vollständig unberührt.
enum AIPartnerResolver {
    static func resolve(
        isDemo: Bool,
        appleAvailability: AppleAIPartnerService.Availability = AppleAIPartnerService.availability
    ) -> AIPartnerRouting {
        if isDemo {
            return AIPartnerRouting(source: .demo, service: MockAIPartnerService())
        }
        if appleAvailability.isAvailable {
            return AIPartnerRouting(source: .apple, service: AppleAIPartnerService())
        }
        return AIPartnerRouting(
            source: .unavailable(hint: appleAvailability.hint),
            service: nil
        )
    }
}

// MARK: - Demo & Tests

/// Feste Antworten ohne Netz und ohne Key — damit der Flow im Demo-Modus
/// (`--community-demo`) und für App-Review-Screenshots vollständig
/// durchspielbar ist.
struct MockAIPartnerService: AIPartnerService {
    func reply(to history: [ChatMessage], as persona: AIPersona) async throws -> String {
        let replies = persona.language == .french
            ? [
                "Ah, intéressant ! Et toi, tu fais ça souvent ?",
                "Je vois ! Raconte-moi un peu plus.",
                "C'est chouette. Qu'est-ce que tu aimes le plus ?",
                "D'accord ! Et le week-end, tu fais quoi ?",
            ]
            : [
                "Ach, interessant! Und machst du das oft?",
                "Verstehe! Erzähl mir ein bisschen mehr.",
                "Das ist schön. Was magst du am liebsten?",
                "Alles klar! Und am Wochenende, was machst du da?",
            ]
        // Bewusst zustandslos (aus dem Verlauf abgeleitet): Die View darf den
        // Service jederzeit neu erzeugen, ohne dass die Rotation zurückspringt.
        return replies[history.count % replies.count]
    }

    func translate(
        _ text: String,
        from source: TandemLanguage,
        to target: TandemLanguage
    ) async throws -> String {
        "(Demo-Übersetzung) \(text)"
    }
}
