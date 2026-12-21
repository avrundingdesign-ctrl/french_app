import Foundation
import UserNotifications

/// Die Methoden von `UNUserNotificationCenter`, die die Erinnerung braucht —
/// damit Tests einen Ersatz einsetzen können.
protocol ReminderCenter {
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
}

extension UNUserNotificationCenter: ReminderCenter {}

/// Lokale tägliche Erinnerung: standardmäßig aus, ohne Druck und ohne Streak.
/// Es gibt immer höchstens eine geplante Mitteilung.
enum Reminder {
    static let enabledKey = "reminder.enabled"
    /// Uhrzeit als Minuten seit Mitternacht.
    static let minutesKey = "reminder.minutes"
    /// Wurde schon einmal nach der Erinnerung gefragt?
    static let askedKey = "reminder.asked"
    static let requestID = "daily-reminder"
    static let defaultMinutes = 18 * 60

    static func minutes(defaults: UserDefaults = .standard) -> Int {
        defaults.object(forKey: minutesKey) as? Int ?? defaultMinutes
    }

    /// Fragt die Berechtigung an und plant die Mitteilung. `false`, wenn abgelehnt
    /// (oder das Planen scheitert) — dann ist die Erinnerung aus.
    @discardableResult
    static func enable(
        minutes: Int,
        direction: CourseDirection = .french,
        center: ReminderCenter = UNUserNotificationCenter.current(),
        defaults: UserDefaults = .standard
    ) async -> Bool {
        defaults.set(minutes, forKey: minutesKey)
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted, await schedule(minutes: minutes, direction: direction, center: center) else {
            disable(center: center, defaults: defaults)
            return false
        }
        defaults.set(true, forKey: enabledKey)
        return true
    }

    static func disable(
        center: ReminderCenter = UNUserNotificationCenter.current(),
        defaults: UserDefaults = .standard
    ) {
        defaults.set(false, forKey: enabledKey)
        center.removePendingNotificationRequests(withIdentifiers: [requestID])
    }

    /// Plant neu (z. B. nach einem Kurswechsel). Tut nichts, solange die Erinnerung aus ist.
    static func reschedule(
        direction: CourseDirection = .french,
        center: ReminderCenter = UNUserNotificationCenter.current(),
        defaults: UserDefaults = .standard
    ) async {
        guard defaults.bool(forKey: enabledKey) else { return }
        _ = await schedule(minutes: minutes(defaults: defaults), direction: direction, center: center)
    }

    /// Auslösezeitpunkt: nur Stunde und Minute, damit sie sich täglich wiederholt.
    static func trigger(minutes: Int) -> DateComponents {
        let day = 24 * 60
        let wrapped = ((minutes % day) + day) % day
        return DateComponents(hour: wrapped / 60, minute: wrapped % 60)
    }

    /// Uhrzeit für den `DatePicker` (heutiges Datum).
    static func date(minutes: Int, calendar: Calendar = .current) -> Date {
        let time = trigger(minutes: minutes)
        return calendar.date(
            bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: .now
        ) ?? .now
    }

    static func minutes(from date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private static func schedule(
        minutes: Int, direction: CourseDirection, center: ReminderCenter
    ) async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Filou wartet auf dich")
        content.body = direction == .german
            ? String(localized: "Eine kurze Runde Deutsch?")
            : String(localized: "Eine kurze Runde Französisch?")
        content.sound = .default
        // Gleiche ID: eine neue Anfrage ersetzt die alte.
        let request = UNNotificationRequest(
            identifier: requestID,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: trigger(minutes: minutes), repeats: true)
        )
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }
}
