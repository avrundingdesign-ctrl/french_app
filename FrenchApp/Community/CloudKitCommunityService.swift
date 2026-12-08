import CloudKit
import Foundation

/// Produktiv-Backend über CloudKit (Public Database).
///
/// „Login" läuft über die Apple-ID des Geräts: CloudKit liefert pro
/// iCloud-Account eine stabile Nutzer-ID — keine Passwörter, keine eigene
/// Server-Infrastruktur. Voraussetzung: iCloud-Capability mit Container
/// `iCloud.design.avrunding.frenchapp` im Apple-Developer-Konto
/// (siehe docs/V2_ONLINE.md).
///
/// In der Public DB darf nur der Ersteller einen Record ändern oder löschen.
/// Deshalb schreibt jede Seite ausschließlich eigene Records (`Like`,
/// `Friend`, `TandemEnd`, `Message`, `Block`) und der Beziehungsstand wird
/// mit `TandemResolver` aus beiden Seiten abgeleitet — kein Record muss je
/// von der Gegenseite angefasst werden.
final class CloudKitCommunityService: CommunityService {
    static let containerID = "iCloud.design.avrunding.frenchapp"

    private let container: CKContainer
    private var database: CKDatabase { container.publicCloudDatabase }

    /// Felder für Listen — ohne Galerie; die lädt erst die Profilansicht.
    private static let listKeys: [CKRecord.FieldKey] = [
        "displayName", "bio", "hobbies", "nativeLanguage", "photo", "photoCount",
        "details", "createdAt", "lastActiveAt",
    ]

    init() {
        container = CKContainer(identifier: Self.containerID)
    }

    // MARK: - Konto & Profil

    func accountAvailable() async -> Bool {
        (try? await container.accountStatus()) == .available
    }

    /// Stabile Profil-ID aus der CloudKit-Nutzer-ID.
    private func myProfileRecordID() async throws -> CKRecord.ID {
        let userID = try await container.userRecordID()
        return CKRecord.ID(recordName: "profile_\(userID.recordName)")
    }

    func loadMyProfile() async throws -> CommunityProfile? {
        let recordID = try await myProfileRecordID()
        do {
            let record = try await database.record(for: recordID)
            return Self.profile(from: record)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    func saveProfile(_ draft: ProfileDraft) async throws -> CommunityProfile {
        let recordID = try await myProfileRecordID()
        let record: CKRecord
        if let existing = try? await database.record(for: recordID) {
            record = existing
        } else {
            record = CKRecord(recordType: "Profile", recordID: recordID)
            record["createdAt"] = Date()
        }
        record["displayName"] = draft.displayName.trimmingCharacters(in: .whitespaces)
        record["bio"] = draft.bio
        // Feldname bleibt „hobbies" — ältere Records haben dort freie Hobbys.
        record["hobbies"] = draft.interests
        record["nativeLanguage"] = draft.nativeLanguage.rawValue
        record["details"] = draft.details.encodedJSON()
        record["lastActiveAt"] = Date()

        var temporaryFiles: [URL] = []
        defer { temporaryFiles.forEach { try? FileManager.default.removeItem(at: $0) } }
        func asset(_ data: Data) throws -> CKAsset {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + ".jpg")
            try (PhotoProcessing.prepareForUpload(data) ?? data).write(to: url)
            temporaryFiles.append(url)
            return CKAsset(fileURL: url)
        }
        let photos = Array(draft.photos.prefix(ProfileLimits.maxPhotos))
        record["photo"] = try photos.first.map(asset)
        let gallery = try photos.dropFirst().map(asset)
        record["gallery"] = gallery.isEmpty ? nil : gallery
        record["photoCount"] = photos.count

        let saved = try await database.save(record)
        guard let profile = Self.profile(from: saved) else {
            throw CommunityError.network("Profil konnte nicht gespeichert werden.")
        }
        return profile
    }

    private static let activityKey = "community.lastActivityPing"

    func markActive(_ profile: CommunityProfile) async {
        // Höchstens alle zehn Minuten ein Schreibzugriff.
        let last = UserDefaults.standard.object(forKey: Self.activityKey) as? Date ?? .distantPast
        guard Date.now.timeIntervalSince(last) > 600 else { return }
        UserDefaults.standard.set(Date.now, forKey: Self.activityKey)

        // Nur das eine Feld schreiben, ohne das Profil (samt Fotos) zu laden.
        let record = CKRecord(recordType: "Profile", recordID: CKRecord.ID(recordName: profile.id))
        record["lastActiveAt"] = Date()
        _ = try? await database.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys)
    }

    // MARK: - Partnersuche

    func candidates(for profile: CommunityProfile) async throws -> [CommunityProfile] {
        let predicate = NSPredicate(
            format: "nativeLanguage == %@", profile.learningLanguage.rawValue
        )
        let records = try await fetchAll(
            "Profile", predicate,
            sort: [NSSortDescriptor(key: "createdAt", ascending: false)],
            desiredKeys: Self.listKeys,
            maxPages: 1
        )
        let relations = try await matches(for: profile)
        // Ausgeblendet: bestehende Tandems und eigene offene Anfragen.
        // Eingehende Anfragen bleiben drin — Like zurück ist sofort ein Tandem.
        let hidden = Set(
            relations
                .filter { $0.status == .accepted || $0.isOutgoing(for: profile.id) }
                .map { $0.otherProfileID(for: profile.id) }
        )
        let blocked = try await blockedProfileIDs(for: profile)
        return records
            .compactMap(Self.profile(from:))
            .filter { $0.id != profile.id && !hidden.contains($0.id) && !blocked.contains($0.id) }
    }

    func profiles(ids: [String]) async throws -> [String: CommunityProfile] {
        guard !ids.isEmpty else { return [:] }
        let recordIDs = Array(Set(ids)).map { CKRecord.ID(recordName: $0) }
        let results = try await database.records(for: recordIDs, desiredKeys: Self.listKeys)
        var byID: [String: CommunityProfile] = [:]
        for (recordID, result) in results {
            if let record = try? result.get(), let profile = Self.profile(from: record) {
                byID[recordID.recordName] = profile
            }
        }
        return byID
    }

    func fullProfile(id: String) async throws -> CommunityProfile? {
        do {
            let record = try await database.record(for: CKRecord.ID(recordName: id))
            return Self.profile(from: record)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    // MARK: - Tandems

    func requestMatch(
        from me: CommunityProfile,
        to partner: CommunityProfile,
        note: String?
    ) async throws -> TandemMatch {
        try await saveLike(from: me.id, to: partner.id, note: note)
        let relations = try await matches(for: me)
        return relations.first { $0.involves(partner.id) } ?? TandemMatch(
            id: TandemResolver.pendingID(me.id, partner.id),
            requesterID: me.id,
            partnerID: partner.id,
            status: .pending,
            createdAt: .now,
            note: note
        )
    }

    func matches(for profile: CommunityProfile) async throws -> [TandemMatch] {
        let me = profile.id
        async let likesByMe = fetchAll("Like", NSPredicate(format: "likerID == %@", me))
        async let likesToMe = fetchAll("Like", NSPredicate(format: "likedID == %@", me))
        async let friendsByMe = fetchAll("Friend", NSPredicate(format: "ownerID == %@", me))
        async let friendsToMe = fetchAll("Friend", NSPredicate(format: "friendID == %@", me))
        async let endsByMe = fetchAll("TandemEnd", NSPredicate(format: "ownerID == %@", me))
        async let endsAgainstMe = fetchAll("TandemEnd", NSPredicate(format: "otherID == %@", me))

        let likes = try await (likesByMe + likesToMe).compactMap(Self.like(from:))
        let intents = try await (friendsByMe + friendsToMe).compactMap(Self.friendIntent(from:))
        let endings = try await (endsByMe + endsAgainstMe).compactMap(Self.ending(from:))

        await removeOutdatedOwnRecords(me: me, likes: likes, intents: intents, endings: endings)
        return TandemResolver.matches(for: me, likes: likes, friendIntents: intents, endings: endings)
    }

    /// Hat die Gegenseite beendet oder abgelehnt, räumt dieser Client seine
    /// eigenen, nun ungültigen Likes und Freundschaftswünsche weg.
    private func removeOutdatedOwnRecords(
        me: String,
        likes: [TandemLike],
        intents: [FriendIntent],
        endings: [TandemEnding]
    ) async {
        var stale: [CKRecord.ID] = []
        for like in likes where like.likerID == me {
            if let cutoff = TandemResolver.cutoff(between: me, and: like.likedID, endings: endings),
               like.createdAt <= cutoff {
                stale.append(Self.likeID(me, like.likedID))
            }
        }
        for intent in intents where intent.ownerID == me {
            if let cutoff = TandemResolver.cutoff(between: me, and: intent.friendID, endings: endings),
               intent.createdAt <= cutoff {
                stale.append(Self.friendID(me, intent.friendID))
            }
        }
        guard !stale.isEmpty else { return }
        _ = try? await database.modifyRecords(saving: [], deleting: stale)
    }

    func accept(_ match: TandemMatch, by profile: CommunityProfile) async throws -> TandemMatch {
        let other = match.otherProfileID(for: profile.id)
        try await saveLike(from: profile.id, to: other, note: nil)
        let relations = try await matches(for: profile)
        return relations.first { $0.involves(other) } ?? match
    }

    func dismissRequest(_ match: TandemMatch, by profile: CommunityProfile) async throws {
        let other = match.otherProfileID(for: profile.id)
        try await saveEnding(from: profile.id, to: other)
        await deleteIfPresent([Self.likeID(profile.id, other)])
    }

    // MARK: - Nachrichten

    func messages(for match: TandemMatch, since: Date?) async throws -> [ChatMessage] {
        guard match.status == .accepted else { return [] }
        let predicate = since.map {
            NSPredicate(format: "matchID == %@ AND sentAt > %@", match.id, $0 as NSDate)
        } ?? NSPredicate(format: "matchID == %@", match.id)
        let records = try await fetchAll(
            "Message", predicate,
            sort: [NSSortDescriptor(key: "sentAt", ascending: true)],
            maxPages: 25
        )
        return records.compactMap(Self.message(from:))
    }

    func latestMessage(for match: TandemMatch) async throws -> ChatMessage? {
        guard match.status == .accepted else { return nil }
        let query = CKQuery(
            recordType: "Message",
            predicate: NSPredicate(format: "matchID == %@", match.id)
        )
        query.sortDescriptors = [NSSortDescriptor(key: "sentAt", ascending: false)]
        let (results, _) = try await database.records(matching: query, resultsLimit: 1)
        return results
            .compactMap { try? $0.1.get() }
            .compactMap(Self.message(from:))
            .first
    }

    func send(
        text: String,
        language: TandemLanguage,
        in match: TandemMatch,
        from profile: CommunityProfile
    ) async throws -> ChatMessage {
        guard match.status == .accepted else {
            throw CommunityError.network("Erst wenn ihr ein Tandem seid, ist der Chat offen.")
        }
        let record = CKRecord(recordType: "Message")
        record["matchID"] = match.id
        record["senderProfileID"] = profile.id
        record["text"] = text
        record["language"] = language.rawValue
        record["sentAt"] = Date()
        let saved = try await database.save(record)
        guard let message = Self.message(from: saved) else {
            throw CommunityError.network("Nachricht konnte nicht gesendet werden.")
        }
        return message
    }

    // MARK: - Freundschaft

    func requestFriendship(in match: TandemMatch, from profile: CommunityProfile) async throws -> TandemMatch {
        guard match.status == .accepted else { return match }
        let other = match.otherProfileID(for: profile.id)
        let recordID = Self.friendID(profile.id, other)
        let record = (try? await database.record(for: recordID))
            ?? CKRecord(recordType: "Friend", recordID: recordID)
        let now = Date()
        record["ownerID"] = profile.id
        record["friendID"] = other
        record["createdAt"] = now
        _ = try await database.save(record)
        var updated = match
        updated.friendIntents[profile.id] = now
        return updated
    }

    func removeFriendship(in match: TandemMatch, by profile: CommunityProfile) async throws -> TandemMatch {
        let other = match.otherProfileID(for: profile.id)
        await deleteIfPresent([Self.friendID(profile.id, other)])
        var updated = match
        updated.friendIntents[profile.id] = nil
        return updated
    }

    // MARK: - Moderation

    func blockedProfileIDs(for profile: CommunityProfile) async throws -> Set<String> {
        // CloudKit kann kein OR in einem Query — zwei Abfragen, beide Richtungen.
        async let byMe = fetchAll("Block", NSPredicate(format: "blockerID == %@", profile.id))
        async let againstMe = fetchAll("Block", NSPredicate(format: "blockedID == %@", profile.id))
        var ids: Set<String> = []
        for record in try await byMe {
            if let id = record["blockedID"] as? String { ids.insert(id) }
        }
        for record in try await againstMe {
            if let id = record["blockerID"] as? String { ids.insert(id) }
        }
        return ids
    }

    func profilesBlocked(by profile: CommunityProfile) async throws -> [String] {
        try await fetchAll("Block", NSPredicate(format: "blockerID == %@", profile.id))
            .compactMap { $0["blockedID"] as? String }
    }

    func block(profileID: String, by profile: CommunityProfile) async throws {
        let recordID = CKRecord.ID(recordName: Self.safeName("block-\(profile.id)-\(profileID)"))
        let record = (try? await database.record(for: recordID))
            ?? CKRecord(recordType: "Block", recordID: recordID)
        record["blockerID"] = profile.id
        record["blockedID"] = profileID
        record["createdAt"] = Date()
        _ = try await database.save(record)

        let shared = try await matches(for: profile).filter { $0.involves(profileID) }
        try await endRelationship(me: profile.id, other: profileID, matchIDs: shared.map(\.id))
    }

    func unblock(profileID: String, by profile: CommunityProfile) async throws {
        let records = try await fetchAll(
            "Block",
            NSPredicate(format: "blockerID == %@ AND blockedID == %@", profile.id, profileID)
        )
        guard !records.isEmpty else { return }
        _ = try await database.modifyRecords(saving: [], deleting: records.map(\.recordID))
    }

    func report(
        profileID: String,
        matchID: String?,
        reason: ReportReason,
        details: String,
        by profile: CommunityProfile
    ) async throws {
        let record = CKRecord(recordType: "Report")
        record["reporterID"] = profile.id
        record["reportedProfileID"] = profileID
        record["matchID"] = matchID
        record["reason"] = reason.rawValue
        record["details"] = details
        record["createdAt"] = Date()
        _ = try await database.save(record)
    }

    func endMatch(_ match: TandemMatch, by profile: CommunityProfile) async throws {
        try await endRelationship(
            me: profile.id,
            other: match.otherProfileID(for: profile.id),
            matchIDs: match.status == .accepted ? [match.id] : []
        )
    }

    /// Grabstein setzen (gilt sofort für beide Seiten), dann eigene Likes,
    /// Freundschaftswünsche und Nachrichten löschen. Die Nachrichten der
    /// Gegenseite löscht deren App — sichtbar sind sie ab jetzt ohnehin nicht
    /// mehr, weil das Tandem nicht mehr existiert.
    private func endRelationship(me: String, other: String, matchIDs: [String]) async throws {
        try await saveEnding(from: me, to: other)
        await deleteIfPresent([Self.likeID(me, other), Self.friendID(me, other)])
        for matchID in matchIDs {
            try await deleteOwnMessages(
                NSPredicate(format: "matchID == %@ AND senderProfileID == %@", matchID, me)
            )
        }
    }

    func deleteMyProfile(_ profile: CommunityProfile) async throws {
        let me = profile.id
        try await deleteOwnMessages(NSPredicate(format: "senderProfileID == %@", me))
        for (type, field) in [("Like", "likerID"), ("Friend", "ownerID"), ("TandemEnd", "ownerID"), ("Block", "blockerID")] {
            let records = try await fetchAll(type, NSPredicate(format: "%K == %@", field, me))
            if !records.isEmpty {
                _ = try await database.modifyRecords(saving: [], deleting: records.map(\.recordID))
            }
        }
        try await database.deleteRecord(withID: CKRecord.ID(recordName: me))
    }

    /// Obergrenze der Löschrunden à 200 Records.
    private static let maxDeletionRounds = 50

    private func deleteOwnMessages(_ predicate: NSPredicate) async throws {
        // Portionsweise mit echter Abbruchbedingung: Die Public DB ist
        // eventually consistent und liefert gerade Gelöschtes noch einmal;
        // `modifyRecords` meldet Fehler pro Record, statt zu werfen.
        var attempted = Set<CKRecord.ID>()
        for _ in 0..<Self.maxDeletionRounds {
            let query = CKQuery(recordType: "Message", predicate: predicate)
            var results: [(CKRecord.ID, Result<CKRecord, Error>)] = []
            do {
                results = try await database.records(
                    matching: query, desiredKeys: [], resultsLimit: 200
                ).matchResults
            } catch let error as CKError where error.code == .unknownItem {
                return
            }
            let pending = results.compactMap { try? $0.1.get().recordID }.filter { !attempted.contains($0) }
            guard !pending.isEmpty else { break }
            attempted.formUnion(pending)
            _ = try await database.modifyRecords(saving: [], deleting: pending)
        }
    }

    // MARK: - Eigene Beziehungs-Records

    private func saveLike(from me: String, to other: String, note: String?) async throws {
        let recordID = Self.likeID(me, other)
        let record = (try? await database.record(for: recordID))
            ?? CKRecord(recordType: "Like", recordID: recordID)
        record["likerID"] = me
        record["likedID"] = other
        // Bei einem erneuten Like nach Ende zählt der neue Zeitpunkt.
        record["createdAt"] = Date()
        record["note"] = note?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        _ = try await database.save(record)
    }

    private func saveEnding(from me: String, to other: String) async throws {
        let recordID = CKRecord.ID(recordName: Self.safeName("end-\(me)-\(other)"))
        let record = (try? await database.record(for: recordID))
            ?? CKRecord(recordType: "TandemEnd", recordID: recordID)
        record["ownerID"] = me
        record["otherID"] = other
        record["endedAt"] = Date()
        _ = try await database.save(record)
    }

    private func deleteIfPresent(_ ids: [CKRecord.ID]) async {
        _ = try? await database.modifyRecords(saving: [], deleting: ids)
    }

    private static func likeID(_ me: String, _ other: String) -> CKRecord.ID {
        CKRecord.ID(recordName: safeName("like-\(me)-\(other)"))
    }

    private static func friendID(_ me: String, _ other: String) -> CKRecord.ID {
        CKRecord.ID(recordName: safeName("friend-\(me)-\(other)"))
    }

    private static func safeName(_ raw: String) -> String {
        raw.replacingOccurrences(of: "[^A-Za-z0-9_.-]", with: "_", options: .regularExpression)
    }

    // MARK: - Abfragen

    /// Alle Treffer einer Abfrage, über mehrere Seiten. Ein Record-Typ, den
    /// es im Schema noch nicht gibt (frisch eingerichteter Container), gilt
    /// als leer statt als Fehler.
    private func fetchAll(
        _ type: String,
        _ predicate: NSPredicate,
        sort: [NSSortDescriptor]? = nil,
        desiredKeys: [CKRecord.FieldKey]? = nil,
        maxPages: Int = 5
    ) async throws -> [CKRecord] {
        let query = CKQuery(recordType: type, predicate: predicate)
        query.sortDescriptors = sort
        do {
            var page = try await database.records(matching: query, desiredKeys: desiredKeys, resultsLimit: 200)
            var records = page.matchResults.compactMap { try? $0.1.get() }
            var pages = 1
            while let cursor = page.queryCursor, pages < maxPages {
                page = try await database.records(continuingMatchFrom: cursor, desiredKeys: desiredKeys, resultsLimit: 200)
                records += page.matchResults.compactMap { try? $0.1.get() }
                pages += 1
            }
            return records
        } catch let error as CKError where error.code == .unknownItem {
            return []
        }
    }

    // MARK: - Record-Mapping

    private static func profile(from record: CKRecord) -> CommunityProfile? {
        guard let name = record["displayName"] as? String,
              let langRaw = record["nativeLanguage"] as? String,
              let language = TandemLanguage(rawValue: langRaw)
        else { return nil }

        var photos: [Data] = []
        if let asset = record["photo"] as? CKAsset, let url = asset.fileURL,
           let data = try? Data(contentsOf: url) {
            photos.append(data)
        }
        if let gallery = record["gallery"] as? [CKAsset] {
            for asset in gallery {
                if let url = asset.fileURL, let data = try? Data(contentsOf: url) {
                    photos.append(data)
                }
            }
        }
        return CommunityProfile(
            id: record.recordID.recordName,
            displayName: name,
            bio: record["bio"] as? String ?? "",
            interests: record["hobbies"] as? [String] ?? [],
            nativeLanguage: language,
            createdAt: record["createdAt"] as? Date ?? .now,
            photos: photos,
            photoCount: record["photoCount"] as? Int ?? photos.count,
            lastActiveAt: record["lastActiveAt"] as? Date,
            details: ProfileDetails.decode(json: record["details"] as? String)
        )
    }

    private static func like(from record: CKRecord) -> TandemLike? {
        guard let liker = record["likerID"] as? String,
              let liked = record["likedID"] as? String
        else { return nil }
        return TandemLike(
            likerID: liker,
            likedID: liked,
            createdAt: record["createdAt"] as? Date ?? record.creationDate ?? .now,
            note: record["note"] as? String
        )
    }

    private static func friendIntent(from record: CKRecord) -> FriendIntent? {
        guard let owner = record["ownerID"] as? String,
              let friend = record["friendID"] as? String
        else { return nil }
        return FriendIntent(
            ownerID: owner,
            friendID: friend,
            createdAt: record["createdAt"] as? Date ?? record.creationDate ?? .now
        )
    }

    private static func ending(from record: CKRecord) -> TandemEnding? {
        guard let owner = record["ownerID"] as? String,
              let other = record["otherID"] as? String
        else { return nil }
        return TandemEnding(
            ownerID: owner,
            otherID: other,
            endedAt: record["endedAt"] as? Date ?? record.creationDate ?? .now
        )
    }

    private static func message(from record: CKRecord) -> ChatMessage? {
        guard let matchID = record["matchID"] as? String,
              let senderID = record["senderProfileID"] as? String,
              let text = record["text"] as? String,
              let langRaw = record["language"] as? String,
              let language = TandemLanguage(rawValue: langRaw)
        else { return nil }
        return ChatMessage(
            id: record.recordID.recordName,
            matchID: matchID,
            senderProfileID: senderID,
            text: text,
            language: language,
            sentAt: record["sentAt"] as? Date ?? .now
        )
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
