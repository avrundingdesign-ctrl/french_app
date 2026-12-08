import CloudKit
import UIKit
import UserNotifications

/// Push für die Tandem-Community, komplett über CloudKit-Subscriptions —
/// ein eigener Push-Server ist nicht nötig:
/// - pro Tandem eine Subscription auf fremde `Message`-Records,
/// - eine auf neue `Like`-Records an mich („Jemand möchte ein Tandem"),
/// - eine auf neue `Friend`-Records an mich (Freundschaftsanfrage).
///
/// Schlägt die Einrichtung fehl (iCloud-Container nicht eingerichtet,
/// Mitteilungen abgelehnt), passiert nichts Schlimmes: im offenen Chat
/// bleibt das Polling aktiv.
@MainActor
enum CommunityPush {
    /// Verhindert, dass jeder Home-Aufruf erneut gegen CloudKit synct.
    private static var lastSynced: Set<String>?

    static func updateSubscriptions(for profile: CommunityProfile, matches: [TandemMatch]) async {
        let acceptedIDs = Set(matches.filter { $0.status == .accepted }.map(\.id))
        let wanted = acceptedIDs.union(["likes", "friends"])
        guard wanted != lastSynced else { return }

        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            // Erst fragen, wenn es überhaupt eine Beziehung gibt, die Push braucht.
            guard !matches.isEmpty else { return }
            guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true
            else { return }
        case .denied:
            return
        default:
            break
        }
        UIApplication.shared.registerForRemoteNotifications()

        let database = CKContainer(identifier: CloudKitCommunityService.containerID)
            .publicCloudDatabase
        guard let existing = try? await database.allSubscriptions() else { return }
        let existingIDs = Set(existing.map(\.subscriptionID))

        func save(_ subscription: CKQuerySubscription, body: String) async {
            let info = CKSubscription.NotificationInfo()
            info.alertBody = body
            info.soundName = "default"
            subscription.notificationInfo = info
            _ = try? await database.save(subscription)
        }

        for matchID in acceptedIDs where !existingIDs.contains(messageSubscriptionID(matchID)) {
            await save(
                CKQuerySubscription(
                    recordType: "Message",
                    predicate: NSPredicate(
                        format: "matchID == %@ AND senderProfileID != %@", matchID, profile.id
                    ),
                    subscriptionID: messageSubscriptionID(matchID),
                    options: .firesOnRecordCreation
                ),
                body: "Neue Tandem-Nachricht 💬"
            )
        }

        let likesID = "likes_\(safe(profile.id))"
        if !existingIDs.contains(likesID) {
            await save(
                CKQuerySubscription(
                    recordType: "Like",
                    predicate: NSPredicate(format: "likedID == %@", profile.id),
                    subscriptionID: likesID,
                    options: [.firesOnRecordCreation, .firesOnRecordUpdate]
                ),
                body: "Jemand möchte ein Tandem mit dir 💛"
            )
        }

        let friendsID = "friends_\(safe(profile.id))"
        if !existingIDs.contains(friendsID) {
            await save(
                CKQuerySubscription(
                    recordType: "Friend",
                    predicate: NSPredicate(format: "friendID == %@", profile.id),
                    subscriptionID: friendsID,
                    options: [.firesOnRecordCreation, .firesOnRecordUpdate]
                ),
                body: "Neue Freundschaftsanfrage 🤝"
            )
        }

        // Subscriptions beendeter Tandems aufräumen.
        let activeIDs = Set(acceptedIDs.map(messageSubscriptionID))
        for subscription in existing
        where subscription.subscriptionID.hasPrefix("message_")
            && !activeIDs.contains(subscription.subscriptionID) {
            _ = try? await database.deleteSubscription(withID: subscription.subscriptionID)
        }

        lastSynced = wanted
    }

    private static func messageSubscriptionID(_ matchID: String) -> String {
        "message_\(safe(matchID))"
    }

    private static func safe(_ raw: String) -> String {
        raw.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
    }
}
