import Foundation

// MARK: - Tandem-Community (v2 Online)

/// Die beiden Sprachseiten des Tandems. Jedes Profil hat eine Muttersprache —
/// gesucht wird immer die Gegenseite (Deutsch ↔ Französisch).
enum TandemLanguage: String, Codable, CaseIterable, Identifiable {
    case german = "de"
    case french = "fr"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .german: return "Deutsch"
        case .french: return "Französisch"
        }
    }

    var flag: String {
        switch self {
        case .german: return "🇩🇪"
        case .french: return "🇫🇷"
        }
    }

    /// Die jeweils andere Sprache — Muttersprache des Wunschpartners.
    var other: TandemLanguage {
        self == .german ? .french : .german
    }

    var localeIdentifier: String {
        switch self {
        case .german: return "de-DE"
        case .french: return "fr-FR"
        }
    }
}

/// Öffentliches Nutzerprofil — aufgebaut wie ein Profil bei Bumble:
/// bis zu sechs Fotos, Steckbrief, Prompts, Interessen und Tandem-Details.
///
/// `id` ist der CloudKit-Record-Name (bzw. eine Mock-ID im Demo-Modus) —
/// pro iCloud-Account genau ein Profil.
struct CommunityProfile: Identifiable, Equatable, Codable {
    var id: String
    var displayName: String
    /// „Über mich" — frei formuliert, max. `ProfileLimits.bioLength` Zeichen.
    var bio: String
    /// Interessen als Katalog-Schlüssel (`InterestCatalog`). Ältere Profile
    /// können hier noch freie Hobbys stehen haben — die werden als Text gezeigt.
    var interests: [String]
    var nativeLanguage: TandemLanguage
    /// Fotos in Anzeige-Reihenfolge; das erste ist das Hauptfoto. Listen
    /// laden nur das Hauptfoto — `photoCount` sagt, wie viele es insgesamt gibt.
    var photos: [Data]
    var photoCount: Int
    var createdAt: Date
    var lastActiveAt: Date?
    var details: ProfileDetails

    init(
        id: String,
        displayName: String,
        bio: String = "",
        interests: [String] = [],
        nativeLanguage: TandemLanguage,
        photoData: Data? = nil,
        createdAt: Date = .now,
        photos: [Data]? = nil,
        photoCount: Int? = nil,
        lastActiveAt: Date? = nil,
        details: ProfileDetails = ProfileDetails()
    ) {
        self.id = id
        self.displayName = displayName
        self.bio = bio
        self.interests = interests
        self.nativeLanguage = nativeLanguage
        let resolvedPhotos = photos ?? (photoData.map { [$0] } ?? [])
        self.photos = resolvedPhotos
        self.photoCount = max(photoCount ?? resolvedPhotos.count, resolvedPhotos.count)
        self.createdAt = createdAt
        self.lastActiveAt = lastActiveAt
        self.details = details
    }

    /// Die Sprache, die dieses Profil lernt und im Chat liest & schreibt.
    var learningLanguage: TandemLanguage { nativeLanguage.other }

    /// Hauptfoto (erstes Foto).
    var photoData: Data? { photos.first }

    /// Sind noch nicht alle Fotos geladen (Listenansicht)?
    var hasUnloadedPhotos: Bool { photoCount > photos.count }

    var initials: String {
        let parts = displayName.split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    var firstName: String {
        displayName.split(separator: " ").first.map(String.init) ?? displayName
    }

    var age: Int? {
        details.birthDate.map { ProfileAge.years(from: $0) }
    }

    /// „Camille, 24" — wie die Kopfzeile einer Bumble-Karte.
    var nameAndAge: String {
        if let age { return "\(firstName), \(age)" }
        return firstName
    }
}

/// Grenzen fürs Profil — orientiert an Bumble.
enum ProfileLimits {
    static let maxPhotos = 6
    static let bioLength = 300
    static let maxInterests = 5
    static let maxPrompts = 3
    static let promptAnswerLength = 160
    static let minimumAge = CommunityRules.minimumAge
    static let noteLength = 140
}

/// Entwurf beim Anlegen/Bearbeiten des Profils.
struct ProfileDraft: Equatable {
    var displayName = ""
    var bio = ""
    var interests: [String] = []
    var nativeLanguage: TandemLanguage = .german
    var photos: [Data] = []
    var details = ProfileDetails()

    init() {}

    init(profile: CommunityProfile) {
        displayName = profile.displayName
        bio = profile.bio
        interests = profile.interests
        nativeLanguage = profile.nativeLanguage
        photos = profile.photos
        details = profile.details
    }

    /// Erster Grund, warum der Entwurf (noch) nicht gespeichert werden kann.
    var validationIssue: String? {
        if displayName.trimmingCharacters(in: .whitespaces).isEmpty {
            return "Gib deinen Vornamen ein."
        }
        if let birthDate = details.birthDate,
           ProfileAge.years(from: birthDate) < ProfileLimits.minimumAge {
            return "Das Tandem ist ab \(ProfileLimits.minimumAge) Jahren."
        }
        if bio.count > ProfileLimits.bioLength {
            return "„Über mich“ ist zu lang (max. \(ProfileLimits.bioLength) Zeichen)."
        }
        if photos.count > ProfileLimits.maxPhotos {
            return "Höchstens \(ProfileLimits.maxPhotos) Fotos."
        }
        return nil
    }

    var isValid: Bool { validationIssue == nil }

    /// Vorschau, wie andere das Profil sehen würden.
    func previewProfile(id: String = "preview", createdAt: Date = .now) -> CommunityProfile {
        CommunityProfile(
            id: id,
            displayName: displayName.trimmingCharacters(in: .whitespaces),
            bio: bio,
            interests: interests,
            nativeLanguage: nativeLanguage,
            createdAt: createdAt,
            photos: photos,
            lastActiveAt: .now,
            details: details
        )
    }
}

enum ProfileAge {
    static func years(from birthDate: Date, now: Date = .now, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.year], from: birthDate, to: now).year ?? 0
    }
}

enum MatchStatus: String, Codable {
    case pending
    case accepted
}

/// Tandem-Paar zweier Profile.
///
/// Entsteht wie bei Bumble aus zwei Likes: Der erste Like ist eine Anfrage
/// (`pending`), sobald die Gegenseite zurück-liked, ist es ein Tandem
/// (`accepted`) und der Chat ist offen. Wer nach einem schönen Gespräch
/// mehr will, macht daraus eine Freundschaft (`friendIntents` beider Seiten).
struct TandemMatch: Identifiable, Equatable, Codable {
    var id: String
    var requesterID: String
    var partnerID: String
    var status: MatchStatus
    /// Zeitpunkt der Anfrage (erster Like).
    var createdAt: Date
    /// Zeitpunkt, an dem das Tandem zustande kam (zweiter Like).
    var matchedAt: Date?
    /// Optionale Nachricht zur Anfrage („Kompliment" bei Bumble).
    var note: String?
    /// Freundschaftswunsch je Profil-ID — beide gesetzt = befreundet.
    var friendIntents: [String: Date] = [:]

    func otherProfileID(for profileID: String) -> String {
        requesterID == profileID ? partnerID : requesterID
    }

    /// Eingehende, noch unbeantwortete Anfrage an dieses Profil?
    func isIncoming(for profileID: String) -> Bool {
        partnerID == profileID && status == .pending
    }

    /// Selbst gestellte, noch offene Anfrage?
    func isOutgoing(for profileID: String) -> Bool {
        requesterID == profileID && status == .pending
    }

    func involves(_ profileID: String) -> Bool {
        requesterID == profileID || partnerID == profileID
    }
}

/// Chat-Nachricht. `language` ist die Sprache, in der der Absender
/// geschrieben hat (im Tandem immer seine Lernsprache) — die Gegenseite
/// bekommt den Text on-device in ihre Lernsprache übersetzt.
///
/// `Codable`, weil Verläufe lokal als JSON archiviert werden (KI-Chat in
/// `AIChatStore`, Tandem-Chats in `ChatArchive`).
struct ChatMessage: Identifiable, Equatable, Codable {
    var id: String
    var matchID: String
    var senderProfileID: String
    var text: String
    var language: TandemLanguage
    var sentAt: Date
}

// MARK: - Anzeige-Regeln

enum ChatDisplay {
    /// Der Betrachter liest den Chat in seiner Lernsprache. Übersetzt werden
    /// muss alles, was nicht schon in dieser Sprache geschrieben wurde —
    /// also die Nachrichten des Partners (der in der Gegensprache übt).
    static func needsTranslation(_ message: ChatMessage, for viewer: CommunityProfile) -> Bool {
        message.language != viewer.learningLanguage
    }

    /// Übersetzungsrichtung aus Sicht des Betrachters: von seiner
    /// Muttersprache (= Schreibsprache des Partners) in seine Lernsprache.
    static func translationDirection(for viewer: CommunityProfile) -> (source: TandemLanguage, target: TandemLanguage) {
        (viewer.nativeLanguage, viewer.learningLanguage)
    }

    /// Die jeweils *andere* Sprache einer Nachricht — Ziel beim Antippen.
    ///
    /// Damit gilt in beiden Chats dieselbe Regel: Tippen zeigt die Nachricht
    /// in der anderen Sprache. Für Partner-Nachrichten (in meiner
    /// Muttersprache) ist das meine Lernsprache; für alles in meiner
    /// Lernsprache Geschriebene — eigene Nachrichten wie KI-Antworten —
    /// meine Muttersprache.
    static func translationTarget(
        for message: ChatMessage,
        viewer: CommunityProfile
    ) -> TandemLanguage {
        message.language == viewer.learningLanguage
            ? viewer.nativeLanguage
            : viewer.learningLanguage
    }
}
