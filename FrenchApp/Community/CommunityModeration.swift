import Foundation

// MARK: - Melden (App-Review-Guideline 1.2: User-Generated Content)

/// Grund einer Meldung — landet als `Report`-Record in CloudKit und ist
/// dort im Dashboard einsehbar (zeitnahe Reaktion ist Apple-Pflicht).
enum ReportReason: String, CaseIterable, Identifiable {
    case inappropriate = "Unangemessene Inhalte"
    case harassment = "Belästigung"
    case spam = "Spam oder Werbung"
    case fakeProfile = "Gefälschtes Profil"
    case other = "Anderer Grund"

    var id: String { rawValue }
}

// MARK: - Wortfilter

/// Einfacher On-Device-Filter für anstößige Sprache (DE/FR/EN) —
/// Apple verlangt für Chats eine Filterung anstößiger Inhalte.
/// Geprüft wird pro Wort (keine Teilwort-Treffer), Groß-/Kleinschreibung
/// und Akzente werden ignoriert. Liste bewusst erweiterbar gehalten.
enum ContentFilter {
    private static let blockedWords: Set<String> = [
        // Deutsch
        "arschloch", "fotze", "hurensohn", "wichser", "schlampe",
        "missgeburt", "nutte", "fick", "ficken", "schwuchtel",
        "spast", "neger", "kanake",
        // Französisch (Akzente gefaltet: enculé → encule).
        // „nique" fehlt bewusst: „pique-nique" zerfällt beim Tokenisieren
        // in „pique" + „nique" und wäre sonst ein False Positive.
        "connard", "connasse", "salope", "pute", "encule",
        "ntm", "fdp", "pede", "negro", "bougnoule",
        // Englisch
        "fuck", "bitch", "asshole", "cunt", "nigger", "nigga", "faggot",
    ]

    /// Erstes blockiertes Wort im Text — nil, wenn der Text sauber ist.
    static func firstBlockedWord(in text: String) -> String? {
        let folded = text
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
        let words = folded.components(separatedBy: CharacterSet.alphanumerics.inverted)
        return words.first { blockedWords.contains($0) }
    }

    static func isAcceptable(_ text: String) -> Bool {
        firstBlockedWord(in: text) == nil
    }
}

// MARK: - Verhaltensregeln (Guideline 1.2)

/// Zustimmung zu den Verhaltensregeln plus Altersbestätigung, bevor jemand
/// die Community betreten kann. Apple verlangt bei nutzergenerierten Inhalten
/// neben Filter, Melden und Blockieren, dass Nutzer den Regeln zustimmen und
/// keine Toleranz gegenüber anstößigen Inhalten besteht.
///
/// Versioniert, damit spätere Änderungen erneut abgefragt werden können —
/// alte Zustimmungen greifen dann nicht mehr.
enum CommunityRules {
    static let currentVersion = 1
    static let storageKey = "community.rulesAcceptedVersion"
    /// Untergrenze der Alterserklärung. Deckt die DSGVO-Einwilligungsfähigkeit
    /// in Deutschland und Frankreich (jeweils 15/16) mit ab.
    static let minimumAge = 16

    /// Reine Entscheidung, damit sie ohne View testbar ist.
    static func mustAccept(acceptedVersion: Int) -> Bool {
        acceptedVersion < currentVersion
    }

    static let points: [(icon: String, text: String)] = [
        ("hand.raised.fill", "Keine Beleidigungen, keine Belästigung, keine Diskriminierung — hier lernen Menschen eine Sprache."),
        ("nosign", "Keine sexuellen, gewaltverherrlichenden oder werblichen Inhalte, weder im Chat noch im Profil."),
        ("person.fill.checkmark", "Gib dich nicht als jemand anderes aus und teile keine Kontaktdaten Fremder."),
        ("flag.fill", "Melde, was gegen diese Regeln verstößt. Wir prüfen Meldungen und sperren Profile, die auffallen."),
        ("hand.thumbsdown.fill", "Verstöße führen zur Entfernung von Inhalten und zur Sperrung des Kontos — ohne Toleranz."),
    ]
}

// MARK: - Gelesen-Status (lokal)

/// Merkt sich pro Match, bis zu welchem Zeitpunkt der Chat gelesen wurde —
/// rein lokal in UserDefaults (kein Server-Roundtrip, keine Lesebestätigung
/// an den Partner). Grundlage für die Ungelesen-Punkte in der Chat-Liste.
struct ChatReadTracker {
    private static let key = "community.lastRead"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func lastRead(matchID: String) -> Date {
        let stored = defaults.dictionary(forKey: Self.key) as? [String: Date]
        return stored?[matchID] ?? .distantPast
    }

    func markRead(matchID: String, at date: Date) {
        var stored = (defaults.dictionary(forKey: Self.key) as? [String: Date]) ?? [:]
        guard date > (stored[matchID] ?? .distantPast) else { return }
        stored[matchID] = date
        defaults.set(stored, forKey: Self.key)
    }

    func forget(matchID: String) {
        var stored = (defaults.dictionary(forKey: Self.key) as? [String: Date]) ?? [:]
        stored[matchID] = nil
        defaults.set(stored, forKey: Self.key)
    }

    /// Ungelesen, wenn die letzte Nachricht vom Partner stammt und nach dem
    /// letzten Lese-Zeitpunkt eingegangen ist.
    func isUnread(match: TandemMatch, latestMessage: ChatMessage?, viewerID: String) -> Bool {
        guard let latestMessage, latestMessage.senderProfileID != viewerID else { return false }
        return latestMessage.sentAt > lastRead(matchID: match.id)
    }
}
