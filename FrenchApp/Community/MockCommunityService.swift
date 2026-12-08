import Foundation

/// Demo-Backend mit simulierten Tandem-Partnern.
///
/// Aktiv per Button „Demo-Modus starten" (ohne iCloud) oder Launch-Argument
/// `--community-demo`. In der App wird der Zustand als JSON gespeichert —
/// Profil, Tandems, Freundschaften und Verläufe überstehen also einen
/// Neustart wie im echten Betrieb. In Tests bleibt alles im Speicher.
///
/// Beziehungen laufen über dieselben Rohdaten (Likes, Freundschaftswünsche,
/// Grabsteine) und denselben `TandemResolver` wie das CloudKit-Backend.
actor MockCommunityService: CommunityService {
    struct State: Codable {
        var me: CommunityProfile?
        var likes: [TandemLike] = []
        var friendIntents: [FriendIntent] = []
        var endings: [TandemEnding] = []
        var messages: [ChatMessage] = []
        var blocks: [Block] = []
    }

    struct Block: Codable, Equatable {
        var blockerID: String
        var blockedID: String
    }

    private var state: State
    private let others: [CommunityProfile]
    private let storageURL: URL?
    /// Simuliert eine lebendige Community: eingehende Likes nach dem
    /// Profil-Anlegen, Freundschaftsanfragen der Partner, verzögerte Antworten.
    private let isLively: Bool
    private(set) var reports: [(profileID: String, reason: ReportReason, details: String)] = []

    init(storageURL: URL? = nil, isLively: Bool = false) {
        self.storageURL = storageURL
        self.isLively = isLively
        others = DemoCommunityContent.profiles
        if let storageURL,
           let data = try? Data(contentsOf: storageURL),
           let stored = try? JSONDecoder().decode(State.self, from: data) {
            state = stored
        } else {
            state = State()
        }
    }

    /// Demo-Backend der App: gespeichert und lebendig.
    static func persistentDemo() -> MockCommunityService {
        let directory = (try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )) ?? FileManager.default.temporaryDirectory
        return MockCommunityService(
            storageURL: directory.appendingPathComponent("tandem-demo.json"),
            isLively: true
        )
    }

    private func persist() {
        guard let storageURL, let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }

    private func profile(_ id: String) -> CommunityProfile? {
        if let me = state.me, me.id == id { return me }
        return others.first { $0.id == id }
    }

    // MARK: - Profil

    func accountAvailable() async -> Bool { true }

    func loadMyProfile() async throws -> CommunityProfile? { state.me }

    func saveProfile(_ draft: ProfileDraft) async throws -> CommunityProfile {
        let isNew = state.me == nil
        let profile = CommunityProfile(
            id: state.me?.id ?? "demo_me",
            displayName: draft.displayName.trimmingCharacters(in: .whitespaces),
            bio: draft.bio,
            interests: draft.interests,
            nativeLanguage: draft.nativeLanguage,
            createdAt: state.me?.createdAt ?? .now,
            photos: Array(draft.photos.prefix(ProfileLimits.maxPhotos)),
            lastActiveAt: .now,
            details: draft.details
        )
        state.me = profile
        if isNew && isLively { seedIncomingLikes(for: profile) }
        persist()
        return profile
    }

    func markActive(_ profile: CommunityProfile) async {
        guard state.me?.id == profile.id else { return }
        state.me?.lastActiveAt = .now
        persist()
    }

    /// Nach dem Anlegen warten schon zwei Likes — wie bei Bumble, wo neue
    /// Profile gleich Aufmerksamkeit bekommen.
    private func seedIncomingLikes(for me: CommunityProfile) {
        let fitting = others.filter { $0.nativeLanguage == me.learningLanguage }
        guard fitting.count >= 3 else { return }
        let now = Date.now
        state.likes.append(TandemLike(
            likerID: fitting[2].id, likedID: me.id,
            createdAt: now.addingTimeInterval(-3600),
            note: fitting[2].learningLanguage == .german
                ? "Dein Profil ist super! Ich würde gern mit dir üben 😊"
                : "Ton profil m'a fait sourire — on s'écrit ?"
        ))
        state.likes.append(TandemLike(
            likerID: fitting[1].id, likedID: me.id,
            createdAt: now.addingTimeInterval(-600),
            note: nil
        ))
    }

    func candidates(for profile: CommunityProfile) async throws -> [CommunityProfile] {
        let relations = currentMatches(for: profile.id)
        let hidden = Set(
            relations
                .filter { $0.status == .accepted || $0.isOutgoing(for: profile.id) }
                .map { $0.otherProfileID(for: profile.id) }
        )
        let blocked = blockedIDs(for: profile.id)
        return others.filter {
            $0.nativeLanguage == profile.learningLanguage
                && !hidden.contains($0.id)
                && !blocked.contains($0.id)
        }
    }

    func profiles(ids: [String]) async throws -> [String: CommunityProfile] {
        var result: [String: CommunityProfile] = [:]
        for id in ids {
            if let found = profile(id) { result[id] = found }
        }
        return result
    }

    func fullProfile(id: String) async throws -> CommunityProfile? {
        profile(id)
    }

    // MARK: - Tandems

    private func currentMatches(for profileID: String) -> [TandemMatch] {
        TandemResolver.matches(
            for: profileID,
            likes: state.likes,
            friendIntents: state.friendIntents,
            endings: state.endings
        )
    }

    private func saveLike(from me: String, to other: String, note: String?, at date: Date = .now) {
        state.likes.removeAll { $0.likerID == me && $0.likedID == other }
        state.likes.append(TandemLike(
            likerID: me, likedID: other, createdAt: date,
            note: note?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        ))
    }

    func requestMatch(
        from me: CommunityProfile,
        to partner: CommunityProfile,
        note: String?
    ) async throws -> TandemMatch {
        let now = Date.now
        saveLike(from: me.id, to: partner.id, note: note, at: now)
        // Demo-Partner liken sofort zurück — so lässt sich der Chat direkt testen.
        let alreadyLikedMe = state.likes.contains { $0.likerID == partner.id && $0.likedID == me.id }
        if !alreadyLikedMe {
            saveLike(from: partner.id, to: me.id, note: nil, at: now.addingTimeInterval(0.5))
        }
        let match = currentMatches(for: me.id).first { $0.involves(partner.id) }
        if let match, match.status == .accepted {
            greet(in: match, from: partner, at: .now)
        }
        persist()
        return match ?? TandemMatch(
            id: TandemResolver.pendingID(me.id, partner.id),
            requesterID: me.id, partnerID: partner.id,
            status: .pending, createdAt: now, note: note
        )
    }

    private func greet(in match: TandemMatch, from partner: CommunityProfile, at date: Date) {
        let greeting = partner.learningLanguage == .german
            ? "Hallo! Danke für das Match — ich freue mich, mit dir zu üben. Lernst du schon lange Französisch?"
            : "Salut ! Merci pour le match — je suis ravi·e de pratiquer avec toi. Tu apprends l'allemand depuis longtemps ?"
        // Jeder schreibt in seiner Lernsprache: der französische Partner auf Deutsch.
        state.messages.append(ChatMessage(
            id: UUID().uuidString,
            matchID: match.id,
            senderProfileID: partner.id,
            text: greeting,
            language: partner.learningLanguage,
            sentAt: date
        ))
    }

    func matches(for profile: CommunityProfile) async throws -> [TandemMatch] {
        currentMatches(for: profile.id)
    }

    func accept(_ match: TandemMatch, by profile: CommunityProfile) async throws -> TandemMatch {
        let other = match.otherProfileID(for: profile.id)
        guard state.likes.contains(where: { $0.likerID == other && $0.likedID == profile.id }) else {
            return match
        }
        let now = Date.now
        saveLike(from: profile.id, to: other, note: nil, at: now)
        let accepted = currentMatches(for: profile.id).first { $0.involves(other) } ?? match
        if accepted.status == .accepted, let partner = self.profile(other) {
            greet(in: accepted, from: partner, at: .now)
        }
        persist()
        return accepted
    }

    func dismissRequest(_ match: TandemMatch, by profile: CommunityProfile) async throws {
        let other = match.otherProfileID(for: profile.id)
        state.endings.append(TandemEnding(ownerID: profile.id, otherID: other, endedAt: .now))
        state.likes.removeAll { $0.likerID == profile.id && $0.likedID == other }
        persist()
    }

    // MARK: - Nachrichten

    func messages(for match: TandemMatch, since: Date?) async throws -> [ChatMessage] {
        guard match.status == .accepted else { return [] }
        return state.messages
            .filter { $0.matchID == match.id && (since == nil || $0.sentAt > since!) }
            .sorted { $0.sentAt < $1.sentAt }
    }

    func latestMessage(for match: TandemMatch) async throws -> ChatMessage? {
        try await messages(for: match, since: nil).last
    }

    func send(
        text: String,
        language: TandemLanguage,
        in match: TandemMatch,
        from profile: CommunityProfile
    ) async throws -> ChatMessage {
        let message = ChatMessage(
            id: UUID().uuidString,
            matchID: match.id,
            senderProfileID: profile.id,
            text: text,
            language: language,
            sentAt: .now
        )
        state.messages.append(message)
        persist()
        scheduleDemoReply(in: match, to: profile)
        return message
    }

    /// Simulierte Antwort des Demo-Partners nach kurzer Verzögerung.
    private func scheduleDemoReply(in match: TandemMatch, to me: CommunityProfile) {
        let partnerID = match.otherProfileID(for: me.id)
        guard let partner = others.first(where: { $0.id == partnerID }) else { return }
        let replies = partner.learningLanguage == .german
            ? [
                "Das klingt super! Erzähl mir mehr davon.",
                "Interessant! Wie sagt man das auf Französisch?",
                "Ich verstehe. Bei mir ist es ähnlich!",
                "Haha, sehr gut! Dein Französisch wird immer besser.",
                "Oh, das wusste ich nicht. Was machst du am Wochenende?",
                "Danke für die Korrektur! Ich übe weiter.",
            ]
            : [
                "C'est génial ! Raconte-moi plus.",
                "Très intéressant ! Et toi, qu'est-ce que tu en penses ?",
                "Je comprends. Chez moi, c'est pareil !",
                "Ton allemand est déjà très bien, tu sais ?",
                "Ah bon ? Je ne savais pas. Tu fais quoi ce week-end ?",
            ]
        let reply = ChatMessage(
            id: UUID().uuidString,
            matchID: match.id,
            senderProfileID: partner.id,
            text: replies.randomElement() ?? "D'accord !",
            language: partner.learningLanguage,
            sentAt: .now.addingTimeInterval(2)
        )
        Task {
            try? await Task.sleep(for: .seconds(2))
            self.deliverReply(reply, in: match, me: me.id, partner: partner.id)
        }
    }

    private func deliverReply(_ message: ChatMessage, in match: TandemMatch, me: String, partner: String) {
        // Inzwischen beendet oder blockiert? Dann keine Antwort mehr.
        guard currentMatches(for: me).contains(where: { $0.id == match.id }) else { return }
        state.messages.append(message)
        // Nach einem richtigen Gespräch fragt der Demo-Partner selbst nach
        // einer Freundschaft — so lässt sich auch die Gegenrichtung erleben.
        if isLively {
            let mine = state.messages.filter { $0.matchID == match.id && $0.senderProfileID == me }.count
            let alreadyAsked = state.friendIntents.contains { $0.ownerID == partner && $0.friendID == me }
            if mine >= FriendshipSuggestion.minimumMessagesEach + 2 && !alreadyAsked {
                state.friendIntents.append(FriendIntent(ownerID: partner, friendID: me, createdAt: .now))
            }
        }
        persist()
    }

    // MARK: - Freundschaft

    func requestFriendship(in match: TandemMatch, from profile: CommunityProfile) async throws -> TandemMatch {
        guard match.status == .accepted else { return match }
        let other = match.otherProfileID(for: profile.id)
        let now = Date.now
        state.friendIntents.removeAll { $0.ownerID == profile.id && $0.friendID == other }
        state.friendIntents.append(FriendIntent(ownerID: profile.id, friendID: other, createdAt: now))

        let partnerAsked = state.friendIntents.contains { $0.ownerID == other && $0.friendID == profile.id }
        if !partnerAsked && others.contains(where: { $0.id == other }) {
            if isLively {
                // Demo-Partner sagt nach kurzer Bedenkzeit ja.
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    self.partnerAcceptsFriendship(partner: other, me: profile.id)
                }
            } else {
                state.friendIntents.append(FriendIntent(ownerID: other, friendID: profile.id, createdAt: now))
            }
        }
        persist()
        return currentMatches(for: profile.id).first { $0.involves(other) } ?? match
    }

    private func partnerAcceptsFriendship(partner: String, me: String) {
        guard state.friendIntents.contains(where: { $0.ownerID == me && $0.friendID == partner }),
              !state.friendIntents.contains(where: { $0.ownerID == partner && $0.friendID == me })
        else { return }
        state.friendIntents.append(FriendIntent(ownerID: partner, friendID: me, createdAt: .now))
        persist()
    }

    func removeFriendship(in match: TandemMatch, by profile: CommunityProfile) async throws -> TandemMatch {
        let other = match.otherProfileID(for: profile.id)
        state.friendIntents.removeAll { $0.ownerID == profile.id && $0.friendID == other }
        persist()
        return currentMatches(for: profile.id).first { $0.involves(other) } ?? match
    }

    // MARK: - Moderation

    private func blockedIDs(for profileID: String) -> Set<String> {
        var ids: Set<String> = []
        for block in state.blocks {
            if block.blockerID == profileID { ids.insert(block.blockedID) }
            if block.blockedID == profileID { ids.insert(block.blockerID) }
        }
        return ids
    }

    func blockedProfileIDs(for profile: CommunityProfile) async throws -> Set<String> {
        blockedIDs(for: profile.id)
    }

    func profilesBlocked(by profile: CommunityProfile) async throws -> [String] {
        state.blocks.filter { $0.blockerID == profile.id }.map(\.blockedID)
    }

    func block(profileID: String, by profile: CommunityProfile) async throws {
        state.blocks.append(Block(blockerID: profile.id, blockedID: profileID))
        endRelationship(me: profile.id, other: profileID)
        persist()
    }

    func unblock(profileID: String, by profile: CommunityProfile) async throws {
        state.blocks.removeAll { $0.blockerID == profile.id && $0.blockedID == profileID }
        persist()
    }

    func report(
        profileID: String,
        matchID: String?,
        reason: ReportReason,
        details: String,
        by profile: CommunityProfile
    ) async throws {
        reports.append((profileID: profileID, reason: reason, details: details))
    }

    func endMatch(_ match: TandemMatch, by profile: CommunityProfile) async throws {
        endRelationship(me: profile.id, other: match.otherProfileID(for: profile.id))
        persist()
    }

    /// Im Demo-Modus gehört der Mock beiden Seiten — er räumt deshalb gleich
    /// alles weg, was in CloudKit die Gegenseite selbst löschen würde.
    private func endRelationship(me: String, other: String) {
        let matchIDs = Set(
            currentMatches(for: me).filter { $0.involves(other) && $0.status == .accepted }.map(\.id)
        )
        state.endings.append(TandemEnding(ownerID: me, otherID: other, endedAt: .now))
        state.likes.removeAll {
            ($0.likerID == me && $0.likedID == other) || ($0.likerID == other && $0.likedID == me)
        }
        state.friendIntents.removeAll {
            ($0.ownerID == me && $0.friendID == other) || ($0.ownerID == other && $0.friendID == me)
        }
        state.messages.removeAll { matchIDs.contains($0.matchID) }
    }

    func deleteMyProfile(_ profile: CommunityProfile) async throws {
        for match in currentMatches(for: profile.id) {
            endRelationship(me: profile.id, other: match.otherProfileID(for: profile.id))
        }
        state = State()
        persist()
    }

    // MARK: - Showcase (Dev-Flag `--community-showcase`)

    /// Legt ein Beispielprofil mit lebendiger Vorgeschichte an: eine
    /// Freundschaft mit langem Verlauf, ein Tandem kurz vor dem
    /// Freundschaftsvorschlag, frische Matches, eingehende Likes — für
    /// Screenshots und zum Ausprobieren ohne Tippen.
    func seedShowcase() async throws -> CommunityProfile {
        state = State()
        let draft = DemoCommunityContent.showcaseDraft(native: .german)
        var me = try await saveProfile(draft)
        me.createdAt = .now.addingTimeInterval(-30 * 86_400)
        state.me = me
        state.likes.removeAll()

        let now = Date.now
        let day: TimeInterval = 86_400
        func at(_ daysAgo: Double, _ hour: Double) -> Date {
            Calendar.current.startOfDay(for: now).addingTimeInterval(-daysAgo * day + hour * 3600)
        }
        func connect(_ id: String, likedAt: Date, note: String? = nil) -> String {
            state.likes.append(TandemLike(likerID: me.id, likedID: id, createdAt: likedAt, note: note))
            let matchedAt = likedAt.addingTimeInterval(1800)
            state.likes.append(TandemLike(likerID: id, likedID: me.id, createdAt: matchedAt, note: nil))
            return TandemResolver.matchID(me.id, id, matchedAt: matchedAt)
        }
        func say(_ matchID: String, _ sender: String, _ text: String, _ date: Date) {
            state.messages.append(ChatMessage(
                id: UUID().uuidString, matchID: matchID, senderProfileID: sender,
                text: text, language: sender == me.id ? .french : .german, sentAt: date
            ))
        }

        // Freundschaft mit Camille — Gespräch über mehrere Tage.
        let camille = "demo_camille"
        let camilleMatch = connect(camille, likedAt: at(12, 18), note: "Salut ! J'adore cuisiner aussi 🍳")
        say(camilleMatch, camille, "Hallo Alex! Danke für deine Nachricht. Du kochst also auch gern?", at(12, 19.2))
        say(camilleMatch, me.id, "Oui ! Je cuisine presque tous les soirs. Ta spécialité, c'est quoi ?", at(12, 19.5))
        say(camilleMatch, camille, "Gratin dauphinois, natürlich! Ich komme aus den Alpen. Und deine?", at(12, 19.6))
        say(camilleMatch, me.id, "Les Käsespätzle… mais je veux apprendre la ratatouille.", at(12, 20.1))
        say(camilleMatch, camille, "Ich schicke dir das Rezept meiner Oma! Aber nur auf Deutsch, zum Üben 😄", at(12, 20.3))
        say(camilleMatch, me.id, "Marché conclu ! Et moi je t'envoie celui des Spätzle en français.", at(11, 9))
        say(camilleMatch, camille, "Abgemacht. Sag mal, warst du schon mal in Lyon?", at(11, 12.5))
        say(camilleMatch, me.id, "Pas encore, mais c'est sur ma liste pour cet été.", at(11, 13))
        say(camilleMatch, camille, "Dann zeige ich dir die Traboules! Das sind geheime Durchgänge in der Altstadt.", at(9, 18))
        say(camilleMatch, me.id, "Des passages secrets ? Trop bien. Merci, tu es super sympa.", at(9, 18.4))
        say(camilleMatch, camille, "Du auch! Ich glaube, wir sind jetzt offiziell Freunde 🙂", at(9, 18.6))
        say(camilleMatch, me.id, "Avec plaisir ! À bientôt pour la recette.", at(9, 19))
        say(camilleMatch, camille, "Hier ist das Rezept: Kartoffeln, Sahne, Knoblauch, Muskat — und Geduld!", at(1, 20))
        say(camilleMatch, me.id, "Je le fais ce week-end, je te dirai !", at(1, 20.5))
        say(camilleMatch, camille, "Ich bin gespannt! Schick mir ein Foto 📸", at(0, 9.3))
        state.friendIntents.append(FriendIntent(ownerID: me.id, friendID: camille, createdAt: at(9, 18.7)))
        state.friendIntents.append(FriendIntent(ownerID: camille, friendID: me.id, createdAt: at(9, 18.9)))

        // Tandem mit Théo — gutes Gespräch, Freundschaft liegt in der Luft.
        let theo = "demo_theo"
        let theoMatch = connect(theo, likedAt: at(4, 17))
        say(theoMatch, theo, "Hallo! Ich bin Théo. Spielst du ein Instrument?", at(4, 17.8))
        say(theoMatch, me.id, "Salut Théo ! Un peu de piano, mais très mal 😅", at(4, 18))
        say(theoMatch, theo, "Haha, das macht nichts. Ich spiele Gitarre seit 15 Jahren.", at(4, 18.1))
        say(theoMatch, me.id, "Impressionnant ! Tu joues quel style ?", at(4, 18.4))
        say(theoMatch, theo, "Jazz und ein bisschen Rock. Nächsten Sommer spiele ich in Berlin!", at(3, 12))
        say(theoMatch, me.id, "Génial, je viendrai peut-être au concert !", at(3, 12.3))
        say(theoMatch, theo, "Das wäre toll! Kannst du mir bei meiner Ansage auf Deutsch helfen?", at(2, 19))
        say(theoMatch, me.id, "Bien sûr, envoie-moi ton texte et je corrige.", at(2, 19.2))

        // Frisches Match mit Chloé — noch keine Nachricht (Match-Leiste).
        _ = connect("demo_chloe", likedAt: now.addingTimeInterval(-3 * 3600))

        // Eingehende Likes und eine eigene offene Anfrage.
        state.likes.append(TandemLike(
            likerID: "demo_margaux", likedID: me.id, createdAt: now.addingTimeInterval(-1800),
            note: "Hallo! Ich ziehe bald nach Heidelberg — magst du mir helfen? 😊"
        ))
        state.likes.append(TandemLike(likerID: "demo_ines", likedID: me.id, createdAt: now.addingTimeInterval(-7200), note: nil))
        state.likes.append(TandemLike(likerID: me.id, likedID: "demo_lea", createdAt: now.addingTimeInterval(-86_400), note: nil))

        persist()
        return me
    }
}
