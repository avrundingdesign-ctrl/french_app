import SwiftUI
import Observation

/// Gemeinsamer Zustand der Tandem-Community: Entdecken, Likes, Chats und
/// Freunde lesen alle aus diesem Store, damit eine Aktion an einer Stelle
/// (Annehmen, Freundschaft, Blockieren …) überall sofort sichtbar ist.
@MainActor
@Observable
final class CommunityStore {
    let service: CommunityService
    let isDemo: Bool

    private(set) var me: CommunityProfile
    private(set) var candidates: [CommunityProfile] = []
    private(set) var matches: [TandemMatch] = []
    private(set) var profiles: [String: CommunityProfile] = [:]
    private(set) var latestMessages: [String: ChatMessage] = [:]
    private(set) var blockedByMe: [String] = []
    private(set) var loading = true
    private(set) var hasLoaded = false
    var errorMessage: String?

    var filter: DiscoveryFilter {
        didSet { filter.save() }
    }
    private(set) var passedIDs: Set<String>
    private(set) var passHistory: [String] = []

    /// Gerade entstandenes Tandem → Match-Screen.
    var celebration: TandemMatch?
    /// Gerade entstandene Freundschaft → Konfetti.
    var friendCelebration: TandemMatch?
    /// Hochzählen, damit Ungelesen-Punkte neu berechnet werden.
    private(set) var readRevision = 0

    @ObservationIgnored let archive: ChatArchive
    @ObservationIgnored let readTracker = ChatReadTracker()
    @ObservationIgnored let friendshipPrefs = FriendshipPreferences()
    @ObservationIgnored private let passedStore: PassedProfilesStore
    @ObservationIgnored private var knownAcceptedIDs: Set<String> = []
    @ObservationIgnored private var knownFriendIDs: Set<String> = []
    @ObservationIgnored private var isReloading = false

    init(service: CommunityService, me: CommunityProfile, isDemo: Bool) {
        self.service = service
        self.me = me
        self.isDemo = isDemo
        archive = ChatArchive(ownerID: (isDemo ? "demo-" : "") + me.id)
        passedStore = PassedProfilesStore(ownerID: me.id)
        passedIDs = passedStore.ids
        filter = DiscoveryFilter.load()
    }

    // MARK: - Abgeleitete Listen

    /// Stapel fürs Entdecken: gefiltert, ohne Übersprungene, beste zuerst.
    var deck: [CommunityProfile] {
        DiscoveryRanking.deck(candidates: candidates, viewer: me, filter: filter, passed: passedIDs)
    }

    /// Wie viele Profile nur wegen Überspringen fehlen (für den Leerzustand).
    var passedCandidateCount: Int {
        candidates.filter { passedIDs.contains($0.id) }.count
    }

    func partner(for match: TandemMatch) -> CommunityProfile? {
        profiles[match.otherProfileID(for: me.id)]
    }

    func match(with profileID: String) -> TandemMatch? {
        matches.first { $0.involves(profileID) }
    }

    func match(id: String) -> TandemMatch? {
        matches.first { $0.id == id }
    }

    var incomingRequests: [TandemMatch] {
        matches.filter { $0.isIncoming(for: me.id) }.sorted { $0.createdAt > $1.createdAt }
    }

    var outgoingRequests: [TandemMatch] {
        matches.filter { $0.isOutgoing(for: me.id) }.sorted { $0.createdAt > $1.createdAt }
    }

    var tandems: [TandemMatch] {
        matches.filter { $0.status == .accepted }
    }

    /// Frische Tandems ohne Nachricht — die runde Leiste oben in den Chats.
    var newMatches: [TandemMatch] {
        tandems
            .filter { latestMessages[$0.id] == nil }
            .sorted { $0.relationshipDate > $1.relationshipDate }
    }

    /// Laufende Gespräche, zuletzt aktive zuerst.
    var conversations: [TandemMatch] {
        tandems
            .filter { latestMessages[$0.id] != nil }
            .sorted { activityDate($0) > activityDate($1) }
    }

    var friends: [TandemMatch] {
        tandems
            .filter(\.isFriends)
            .sorted { (partner(for: $0)?.displayName ?? "") < (partner(for: $1)?.displayName ?? "") }
    }

    /// Offene Freundschaftsanfragen an mich (ohne still abgelehnte).
    var incomingFriendRequests: [TandemMatch] {
        tandems.filter { match in
            guard case .received(let date) = match.friendship(for: me.id) else { return false }
            return !friendshipPrefs.isDeclined(matchID: match.id, requestDate: date)
        }
    }

    var sentFriendRequests: [TandemMatch] {
        tandems.filter {
            if case .sent = $0.friendship(for: me.id) { return true }
            return false
        }
    }

    func activityDate(_ match: TandemMatch) -> Date {
        latestMessages[match.id]?.sentAt ?? match.relationshipDate
    }

    func isUnread(_ match: TandemMatch) -> Bool {
        _ = readRevision
        return readTracker.isUnread(match: match, latestMessage: latestMessages[match.id], viewerID: me.id)
    }

    var unreadCount: Int {
        tandems.filter(isUnread).count
    }

    func compatibility(with profile: CommunityProfile) -> Compatibility {
        Compatibility.between(me, profile)
    }

    // MARK: - Laden

    func reload() async {
        guard !isReloading else { return }
        isReloading = true
        defer { isReloading = false }
        if !hasLoaded { loading = true }
        do {
            let relations = try await service.matches(for: me)
            let found = try await service.candidates(for: me)
            let resolved = try await service.profiles(ids: relations.map { $0.otherProfileID(for: me.id) })

            var latest: [String: ChatMessage] = [:]
            for match in relations where match.status == .accepted {
                latest[match.id] = try? await service.latestMessage(for: match)
            }

            // Profile, die es nicht mehr gibt (gelöscht), nicht anzeigen.
            let visible = relations.filter { resolved[$0.otherProfileID(for: me.id)] != nil }
            announceChanges(in: visible)

            for (id, profile) in resolved {
                // Ein schon vollständig geladenes Profil nicht durch die
                // Listenfassung (nur Hauptfoto) ersetzen.
                if let existing = profiles[id], existing.photos.count > profile.photos.count,
                   existing.details == profile.details, existing.bio == profile.bio {
                    continue
                }
                profiles[id] = profile
            }
            for profile in found where profiles[profile.id] == nil {
                profiles[profile.id] = profile
            }
            candidates = found
            matches = visible
            latestMessages = latest
            blockedByMe = (try? await service.profilesBlocked(by: me)) ?? blockedByMe
            errorMessage = nil

            await archive.sync(matches: visible, partners: resolved, viewerID: me.id)
            if !isDemo {
                await CommunityPush.updateSubscriptions(for: me, matches: visible)
            }
            await service.markActive(me)
        } catch {
            errorMessage = error.localizedDescription
        }
        loading = false
        hasLoaded = true
    }

    /// Nur die Beziehungen neu laden (leichter als `reload`) — der Chat ruft
    /// das regelmäßig, um eine angenommene Freundschaft mitzubekommen.
    func refreshRelationships() async {
        guard let relations = try? await service.matches(for: me) else { return }
        let visible = relations.filter { profiles[$0.otherProfileID(for: me.id)] != nil || $0.status == .pending }
        announceChanges(in: visible)
        matches = visible
    }

    /// Neue Tandems (eigene Anfrage wurde angenommen) und neue Freundschaften
    /// seit dem letzten Laden feiern. Beim allerersten Laden wird nur gemerkt.
    private func announceChanges(in relations: [TandemMatch]) {
        let accepted = Set(relations.filter { $0.status == .accepted }.map(\.id))
        let friendIDs = Set(relations.filter(\.isFriends).map(\.id))
        if hasLoaded {
            if let fresh = relations.first(where: {
                $0.status == .accepted && !knownAcceptedIDs.contains($0.id) && $0.requesterID == me.id
            }), celebration == nil {
                celebration = fresh
            }
            if let newFriend = relations.first(where: { $0.isFriends && !knownFriendIDs.contains($0.id) }) {
                friendCelebration = newFriend
                Haptics.celebrate()
            }
        }
        knownAcceptedIDs = accepted
        knownFriendIDs = friendIDs
    }

    func loadFullProfile(id: String) async -> CommunityProfile? {
        guard let full = try? await service.fullProfile(id: id) else { return profiles[id] }
        profiles[id] = full
        if let index = candidates.firstIndex(where: { $0.id == id }) {
            candidates[index] = full
        }
        return full
    }

    private func replace(_ match: TandemMatch) {
        if let index = matches.firstIndex(where: { $0.id == match.id || ($0.involves(match.requesterID) && $0.involves(match.partnerID)) }) {
            matches[index] = match
        } else {
            matches.append(match)
        }
        knownAcceptedIDs = Set(matches.filter { $0.status == .accepted }.map(\.id))
        knownFriendIDs = Set(matches.filter(\.isFriends).map(\.id))
    }

    // MARK: - Entdecken

    /// Like / Tandem-Anfrage. Passt es schon beidseitig, gibt's den Match-Screen.
    @discardableResult
    func like(_ profile: CommunityProfile, note: String? = nil) async -> TandemMatch? {
        do {
            let match = try await service.requestMatch(from: me, to: profile, note: note)
            profiles[profile.id] = profiles[profile.id] ?? profile
            candidates.removeAll { $0.id == profile.id }
            replace(match)
            if match.status == .accepted {
                celebration = match
                Haptics.celebrate()
                SoundFX.play(.unlock)
            } else {
                Haptics.correct()
            }
            Task { await reload() }
            return match
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func pass(_ profile: CommunityProfile) {
        passedStore.pass(profile.id)
        passedIDs.insert(profile.id)
        passHistory.append(profile.id)
        Haptics.tap()
    }

    var canUndoPass: Bool { !passHistory.isEmpty }

    func undoPass() {
        guard let last = passHistory.popLast() else { return }
        passedStore.undo(last)
        passedIDs.remove(last)
        Haptics.tap()
    }

    func resetPassed() {
        passedStore.reset()
        passedIDs = []
        passHistory = []
    }

    // MARK: - Anfragen

    func accept(_ match: TandemMatch) async {
        do {
            let accepted = try await service.accept(match, by: me)
            replace(accepted)
            if accepted.status == .accepted {
                celebration = accepted
                Haptics.celebrate()
                SoundFX.play(.unlock)
            }
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Ablehnen (eingehend) oder zurückziehen (ausgehend) — still.
    func dismiss(_ match: TandemMatch) async {
        do {
            try await service.dismissRequest(match, by: me)
            matches.removeAll { $0.id == match.id }
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Freundschaft

    func requestFriendship(_ match: TandemMatch) async {
        do {
            let updated = try await service.requestFriendship(in: match, from: me)
            let becameFriends = updated.isFriends && !match.isFriends
            replace(updated)
            if becameFriends {
                friendCelebration = updated
                Haptics.celebrate()
                SoundFX.play(.complete)
            } else {
                Haptics.correct()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Eigene Anfrage zurückziehen oder Freundschaft beenden.
    func removeFriendship(_ match: TandemMatch) async {
        do {
            // Bleibt der Wunsch der Gegenseite stehen, soll er nicht sofort
            // als neue Anfrage zurückkommen — still als abgelehnt merken.
            if let theirs = match.friendIntents[match.otherProfileID(for: me.id)] {
                friendshipPrefs.decline(matchID: match.id, requestDate: theirs)
            }
            let updated = try await service.removeFriendship(in: match, by: me)
            replace(updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Eingehende Freundschaftsanfrage still ablehnen.
    func declineFriendRequest(_ match: TandemMatch) {
        guard case .received(let date) = match.friendship(for: me.id) else { return }
        friendshipPrefs.decline(matchID: match.id, requestDate: date)
        readRevision += 1
    }

    // MARK: - Chat

    func markRead(_ match: TandemMatch, at date: Date) {
        readTracker.markRead(matchID: match.id, at: date)
        readRevision += 1
    }

    func noteLatest(_ message: ChatMessage) {
        if let current = latestMessages[message.matchID], current.sentAt > message.sentAt { return }
        latestMessages[message.matchID] = message
    }

    // MARK: - Moderation

    func endMatch(_ match: TandemMatch) async throws {
        try await service.endMatch(match, by: me)
        readTracker.forget(matchID: match.id)
        await archive.remove(matchID: match.id)
        matches.removeAll { $0.id == match.id }
        await reload()
    }

    func block(_ profileID: String) async throws {
        try await service.block(profileID: profileID, by: me)
        for match in matches where match.involves(profileID) {
            readTracker.forget(matchID: match.id)
            await archive.remove(matchID: match.id)
        }
        matches.removeAll { $0.involves(profileID) }
        candidates.removeAll { $0.id == profileID }
        await reload()
    }

    func unblock(_ profileID: String) async {
        do {
            try await service.unblock(profileID: profileID, by: me)
            blockedByMe.removeAll { $0 == profileID }
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func blockedProfiles() async -> [CommunityProfile] {
        let ids = blockedByMe
        let resolved = (try? await service.profiles(ids: ids)) ?? [:]
        return ids.compactMap { resolved[$0] }
    }

    // MARK: - Eigenes Profil

    func updateMe(_ profile: CommunityProfile) {
        me = profile
        Task { await reload() }
    }

    /// Gesendete Nachrichten über alle Tandems (für die Profil-Übersicht).
    func messageStats() async -> (sent: Int, received: Int) {
        let conversations = await archive.conversations()
        var sent = 0, received = 0
        for conversation in conversations {
            for message in conversation.messages {
                if message.senderProfileID == me.id { sent += 1 } else { received += 1 }
            }
        }
        return (sent, received)
    }
}
