import Foundation

// MARK: - Backend-Schnittstelle

enum CommunityError: LocalizedError {
    case noAccount
    case profileMissing
    case network(String)

    var errorDescription: String? {
        switch self {
        case .noAccount:
            return "Kein iCloud-Konto gefunden. Melde dich in den Einstellungen bei iCloud an."
        case .profileMissing:
            return "Lege zuerst dein Profil an."
        case .network(let message):
            return message
        }
    }
}

/// Backend der Tandem-Community. Produktiv steht dahinter CloudKit
/// (Login über die Apple-ID, keine Passwörter); der Demo-Modus nutzt
/// einen lokal gespeicherten Store mit simulierten Partnern.
///
/// Beziehungen entstehen wie bei Bumble: Like → (Gegen-Like) → Tandem →
/// (beide wollen) → Freundschaft. Jede Seite schreibt nur eigene Records;
/// der Zustand wird mit `TandemResolver` abgeleitet.
protocol CommunityService {
    /// Ist ein Konto verfügbar (iCloud angemeldet)?
    func accountAvailable() async -> Bool

    // MARK: Profil

    /// Eigenes Profil laden — nil, wenn noch keins angelegt wurde.
    func loadMyProfile() async throws -> CommunityProfile?

    /// Profil anlegen oder aktualisieren.
    @discardableResult
    func saveProfile(_ draft: ProfileDraft) async throws -> CommunityProfile

    /// „Zuletzt aktiv" auffrischen.
    func markActive(_ profile: CommunityProfile) async

    /// Partnervorschläge: Profile mit der jeweils anderen Muttersprache,
    /// ohne bestehende Tandems, eigene offene Anfragen und Blockierte.
    /// Wer *mich* angefragt hat, darf drin sein — Like zurück = Tandem.
    func candidates(for profile: CommunityProfile) async throws -> [CommunityProfile]

    /// Profile zu IDs auflösen (Listen: nur Hauptfoto).
    func profiles(ids: [String]) async throws -> [String: CommunityProfile]

    /// Ein Profil vollständig, mit allen Fotos.
    func fullProfile(id: String) async throws -> CommunityProfile?

    // MARK: Tandems

    /// Like / Tandem-Anfrage, optional mit Nachricht. Liefert den neuen
    /// Stand — `accepted`, wenn die Gegenseite schon angefragt hatte.
    @discardableResult
    func requestMatch(
        from me: CommunityProfile,
        to partner: CommunityProfile,
        note: String?
    ) async throws -> TandemMatch

    /// Alle Beziehungen (Anfragen beider Richtungen + Tandems) des Profils.
    func matches(for profile: CommunityProfile) async throws -> [TandemMatch]

    /// Eingehende Anfrage annehmen (= Like zurück).
    @discardableResult
    func accept(_ match: TandemMatch, by profile: CommunityProfile) async throws -> TandemMatch

    /// Eingehende Anfrage ablehnen bzw. eigene zurückziehen — still, ohne
    /// Benachrichtigung.
    func dismissRequest(_ match: TandemMatch, by profile: CommunityProfile) async throws

    // MARK: Nachrichten

    /// Verlauf eines Tandems, optional nur Nachrichten nach `since`
    /// (für den Abgleich mit dem lokalen Archiv).
    func messages(for match: TandemMatch, since: Date?) async throws -> [ChatMessage]

    /// Neueste Nachricht eines Tandems — für Vorschau und Ungelesen-Status.
    func latestMessage(for match: TandemMatch) async throws -> ChatMessage?

    @discardableResult
    func send(
        text: String,
        language: TandemLanguage,
        in match: TandemMatch,
        from profile: CommunityProfile
    ) async throws -> ChatMessage

    // MARK: Freundschaft

    /// Freundschaft anfragen bzw. eine eingehende Anfrage annehmen.
    @discardableResult
    func requestFriendship(in match: TandemMatch, from profile: CommunityProfile) async throws -> TandemMatch

    /// Eigenen Freundschaftswunsch zurücknehmen (Anfrage zurückziehen oder
    /// Freundschaft beenden). Das Tandem und der Verlauf bleiben.
    @discardableResult
    func removeFriendship(in match: TandemMatch, by profile: CommunityProfile) async throws -> TandemMatch

    // MARK: Moderation (App-Review-Guideline 1.2)

    /// IDs aller Profile, die dieses Profil blockiert hat oder von denen es
    /// blockiert wurde — beide Richtungen verschwinden aus den Vorschlägen.
    func blockedProfileIDs(for profile: CommunityProfile) async throws -> Set<String>

    /// Nur die selbst blockierten Profile (für die Verwaltung).
    func profilesBlocked(by profile: CommunityProfile) async throws -> [String]

    /// Blockiert ein Profil und beendet ein gemeinsames Tandem.
    func block(profileID: String, by profile: CommunityProfile) async throws

    func unblock(profileID: String, by profile: CommunityProfile) async throws

    /// Meldet ein Profil (optional mit Tandem-Bezug) — landet als Report
    /// beim Betreiber, nicht beim gemeldeten Nutzer.
    func report(
        profileID: String,
        matchID: String?,
        reason: ReportReason,
        details: String,
        by profile: CommunityProfile
    ) async throws

    /// Beendet ein Tandem für beide Seiten (samt Freundschaft und Verlauf).
    func endMatch(_ match: TandemMatch, by profile: CommunityProfile) async throws

    /// Löscht das eigene Profil vollständig (Guideline 5.1.1(v)):
    /// Profil, Likes, Freundschaften, Nachrichten und Block-Einträge.
    func deleteMyProfile(_ profile: CommunityProfile) async throws
}

extension CommunityService {
    @discardableResult
    func requestMatch(from me: CommunityProfile, to partner: CommunityProfile) async throws -> TandemMatch {
        try await requestMatch(from: me, to: partner, note: nil)
    }

    func messages(for match: TandemMatch) async throws -> [ChatMessage] {
        try await messages(for: match, since: nil)
    }
}
