import Foundation

// MARK: - Rohdaten der Beziehungen

/// „Like" eines Profils — bei Bumble der Wisch nach rechts. Zwei Likes in
/// beide Richtungen ergeben ein Tandem.
///
/// Jeder Record gehört genau dem Profil, das ihn anlegt (in der CloudKit
/// Public DB darf nur der Ersteller einen Record ändern oder löschen). Alle
/// Beziehungszustände werden deshalb aus eigenen Records beider Seiten
/// *abgeleitet* statt in einem gemeinsamen, von beiden beschriebenen Record
/// gepflegt — siehe `TandemResolver`.
struct TandemLike: Codable, Equatable {
    var likerID: String
    var likedID: String
    var createdAt: Date
    var note: String?
}

/// Wunsch eines Profils, mit dem Tandem-Partner befreundet zu sein.
/// Beide Seiten = Freundschaft.
struct FriendIntent: Codable, Equatable {
    var ownerID: String
    var friendID: String
    var createdAt: Date
}

/// Grabstein: Ein Profil hat das Tandem beendet bzw. eine Anfrage abgelehnt
/// oder zurückgezogen. Alles, was vor `endedAt` zwischen den beiden lag
/// (Likes, Freundschaftswünsche), gilt für *beide* Seiten nicht mehr —
/// auch wenn die Gegenseite ihre eigenen Records noch nicht gelöscht hat.
struct TandemEnding: Codable, Equatable {
    var ownerID: String
    var otherID: String
    var endedAt: Date
}

// MARK: - Freundschaft

enum FriendshipState: Equatable {
    case none
    /// Ich habe gefragt, die Gegenseite noch nicht.
    case sent(Date)
    /// Die Gegenseite hat gefragt, ich noch nicht.
    case received(Date)
    case friends(since: Date)

    var isFriends: Bool {
        if case .friends = self { return true }
        return false
    }
}

extension TandemMatch {
    func friendship(for viewerID: String) -> FriendshipState {
        guard status == .accepted else { return .none }
        let otherID = otherProfileID(for: viewerID)
        switch (friendIntents[viewerID], friendIntents[otherID]) {
        case let (mine?, theirs?): return .friends(since: max(mine, theirs))
        case let (mine?, nil): return .sent(mine)
        case let (nil, theirs?): return .received(theirs)
        case (nil, nil): return .none
        }
    }

    var isFriends: Bool {
        status == .accepted && friendIntents[requesterID] != nil && friendIntents[partnerID] != nil
    }

    var friendsSince: Date? {
        guard isFriends,
              let first = friendIntents[requesterID],
              let second = friendIntents[partnerID]
        else { return nil }
        return max(first, second)
    }

    /// Wann kam zuletzt Bewegung in die Beziehung (für Sortierungen)?
    var relationshipDate: Date { matchedAt ?? createdAt }
}

// MARK: - Ableitung

/// Leitet Tandems, Anfragen und Freundschaften aus den Rohdaten ab.
/// Läuft identisch für CloudKit und den Demo-Modus — und ist rein, also
/// vollständig testbar.
enum TandemResolver {
    /// Reihenfolgeunabhängiger Schlüssel eines Paars.
    static func pairKey(_ a: String, _ b: String) -> String {
        [a, b].sorted().joined(separator: "~")
    }

    /// Chat-ID eines zustande gekommenen Tandems. Enthält den Zeitpunkt des
    /// Matches: Beenden zwei Menschen ihr Tandem und finden später wieder
    /// zusammen, beginnt ein frischer Verlauf — alte Nachrichten der
    /// Gegenseite (die nur sie selbst löschen kann) tauchen nicht wieder auf.
    static func matchID(_ a: String, _ b: String, matchedAt: Date) -> String {
        // Millisekunden: so genau speichert CloudKit Zeitstempel — beide
        // Seiten lesen denselben Serverwert und kommen auf dieselbe ID.
        "\(pairKey(a, b))@\(Int64((matchedAt.timeIntervalSince1970 * 1000).rounded(.down)))"
    }

    static func pendingID(_ a: String, _ b: String) -> String {
        "\(pairKey(a, b))@pending"
    }

    /// Spätester Grabstein zwischen zwei Profilen, egal von wem.
    static func cutoff(between a: String, and b: String, endings: [TandemEnding]) -> Date? {
        endings
            .filter { ($0.ownerID == a && $0.otherID == b) || ($0.ownerID == b && $0.otherID == a) }
            .map(\.endedAt)
            .max()
    }

    static func matches(
        for me: String,
        likes: [TandemLike],
        friendIntents: [FriendIntent],
        endings: [TandemEnding]
    ) -> [TandemMatch] {
        var others: [String] = []
        for like in likes {
            let other: String?
            if like.likerID == me { other = like.likedID }
            else if like.likedID == me { other = like.likerID }
            else { other = nil }
            if let other, other != me, !others.contains(other) { others.append(other) }
        }

        var result: [TandemMatch] = []
        for other in others {
            let cutoff = cutoff(between: me, and: other, endings: endings)
            func isCurrent(_ date: Date) -> Bool {
                guard let cutoff else { return true }
                return date > cutoff
            }
            let mine = latest(likes.filter { $0.likerID == me && $0.likedID == other && isCurrent($0.createdAt) })
            let theirs = latest(likes.filter { $0.likerID == other && $0.likedID == me && isCurrent($0.createdAt) })

            switch (mine, theirs) {
            case let (mine?, theirs?):
                let first = mine.createdAt <= theirs.createdAt ? mine : theirs
                let second = first == mine ? theirs : mine
                let matchedAt = second.createdAt
                var intents: [String: Date] = [:]
                for intent in friendIntents where isCurrent(intent.createdAt) {
                    if intent.ownerID == me && intent.friendID == other {
                        intents[me] = max(intents[me] ?? .distantPast, intent.createdAt)
                    } else if intent.ownerID == other && intent.friendID == me {
                        intents[other] = max(intents[other] ?? .distantPast, intent.createdAt)
                    }
                }
                result.append(TandemMatch(
                    id: matchID(me, other, matchedAt: matchedAt),
                    requesterID: first.likerID,
                    partnerID: first.likedID,
                    status: .accepted,
                    createdAt: first.createdAt,
                    matchedAt: matchedAt,
                    note: first.note,
                    friendIntents: intents
                ))
            case let (single?, nil), let (nil, single?):
                result.append(TandemMatch(
                    id: pendingID(me, other),
                    requesterID: single.likerID,
                    partnerID: single.likedID,
                    status: .pending,
                    createdAt: single.createdAt,
                    note: single.note
                ))
            case (nil, nil):
                continue
            }
        }
        return result.sorted { $0.relationshipDate > $1.relationshipDate }
    }

    private static func latest(_ likes: [TandemLike]) -> TandemLike? {
        likes.max { $0.createdAt < $1.createdAt }
    }
}

// MARK: - „Schönes Gespräch" → Freundschaft vorschlagen

/// Wann die App vorschlägt, aus einem Tandem eine Freundschaft zu machen:
/// sobald beide sich wirklich unterhalten haben, nicht nach dem ersten Hallo.
enum FriendshipSuggestion {
    /// So viele Nachrichten muss *jede* Seite geschrieben haben.
    static let minimumMessagesEach = 4
    /// Nach „Später" erst wieder, wenn so viele neue Nachrichten dazukamen.
    static let messagesAfterDismissal = 20

    static func shouldSuggest(
        match: TandemMatch,
        messages: [ChatMessage],
        viewerID: String,
        dismissedAtCount: Int?
    ) -> Bool {
        guard match.status == .accepted, match.friendship(for: viewerID) == .none else { return false }
        let mine = messages.filter { $0.senderProfileID == viewerID }.count
        let theirs = messages.count - mine
        guard mine >= minimumMessagesEach, theirs >= minimumMessagesEach else { return false }
        if let dismissedAtCount {
            return messages.count >= dismissedAtCount + messagesAfterDismissal
        }
        return true
    }
}

// MARK: - Gesprächsstatistik

struct ConversationStats: Equatable {
    var total: Int
    var mine: Int
    var theirs: Int
    var firstMessageAt: Date?
    /// An wie vielen verschiedenen Tagen geschrieben wurde.
    var activeDays: Int

    static func compute(
        messages: [ChatMessage],
        viewerID: String,
        calendar: Calendar = .current
    ) -> ConversationStats {
        let mine = messages.filter { $0.senderProfileID == viewerID }.count
        let days = Set(messages.map { calendar.startOfDay(for: $0.sentAt) })
        return ConversationStats(
            total: messages.count,
            mine: mine,
            theirs: messages.count - mine,
            firstMessageAt: messages.map(\.sentAt).min(),
            activeDays: days.count
        )
    }
}

// MARK: - Lokale Merker

/// Lokal gemerkte Entscheidungen rund um Freundschaften — nichts davon
/// erfährt die Gegenseite (wie bei Bumble: eine abgelehnte Anfrage verläuft
/// still im Sand).
struct FriendshipPreferences {
    private static let dismissedSuggestionsKey = "community.friendSuggestionDismissed"
    private static let declinedRequestsKey = "community.friendRequestDeclined"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Nachrichtenzahl, bei der „Später" getippt wurde.
    func suggestionDismissedAtCount(matchID: String) -> Int? {
        (defaults.dictionary(forKey: Self.dismissedSuggestionsKey) as? [String: Int])?[matchID]
    }

    func dismissSuggestion(matchID: String, atCount count: Int) {
        var stored = (defaults.dictionary(forKey: Self.dismissedSuggestionsKey) as? [String: Int]) ?? [:]
        stored[matchID] = count
        defaults.set(stored, forKey: Self.dismissedSuggestionsKey)
    }

    /// Abgelehnte eingehende Anfrage — gilt nur für genau diesen Wunsch
    /// (Zeitstempel); fragt die Gegenseite später neu, erscheint sie wieder.
    func isDeclined(matchID: String, requestDate: Date) -> Bool {
        guard let stored = defaults.dictionary(forKey: Self.declinedRequestsKey) as? [String: Date],
              let declined = stored[matchID]
        else { return false }
        return requestDate <= declined
    }

    func decline(matchID: String, requestDate: Date) {
        var stored = (defaults.dictionary(forKey: Self.declinedRequestsKey) as? [String: Date]) ?? [:]
        stored[matchID] = requestDate
        defaults.set(stored, forKey: Self.declinedRequestsKey)
    }
}
