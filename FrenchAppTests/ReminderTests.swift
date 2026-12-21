import XCTest
import UserNotifications
@testable import FrenchApp

/// Tägliche Erinnerung: höchstens eine Mitteilung, aus bleibt aus.
final class ReminderTests: XCTestCase {
    /// Ersatz für das Mitteilungszentrum: merkt sich die geplanten Anfragen je ID.
    private final class Center: ReminderCenter {
        var granted = true
        var pending: [String: UNNotificationRequest] = [:]
        var added = 0

        func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool { granted }

        func add(_ request: UNNotificationRequest) async throws {
            added += 1
            pending[request.identifier] = request
        }

        func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
            for id in identifiers { pending[id] = nil }
        }
    }

    private let center = Center()
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suite = "reminder-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        defaults?.removePersistentDomain(forName: suite)
    }

    private var enabled: Bool { defaults.bool(forKey: Reminder.enabledKey) }

    private func scheduledTime() throws -> DateComponents {
        let request = try XCTUnwrap(center.pending[Reminder.requestID])
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertTrue(trigger.repeats, "Täglich")
        return trigger.dateComponents
    }

    func testTriggerUsesHourAndMinute() {
        XCTAssertEqual(Reminder.trigger(minutes: 0), DateComponents(hour: 0, minute: 0))
        XCTAssertEqual(Reminder.trigger(minutes: 1080), DateComponents(hour: 18, minute: 0))
        XCTAssertEqual(Reminder.trigger(minutes: 1439), DateComponents(hour: 23, minute: 59))
        XCTAssertEqual(Reminder.trigger(minutes: 1500), DateComponents(hour: 1, minute: 0))
    }

    func testEnableSchedulesExactlyOneDailyNotification() async throws {
        let first = await Reminder.enable(minutes: 1080, center: center, defaults: defaults)
        let second = await Reminder.enable(minutes: 450, center: center, defaults: defaults)

        XCTAssertTrue(first)
        XCTAssertTrue(second)
        XCTAssertTrue(enabled)
        XCTAssertEqual(Array(center.pending.keys), [Reminder.requestID])
        XCTAssertEqual(try scheduledTime(), DateComponents(hour: 7, minute: 30))
    }

    func testDeniedPermissionLeavesReminderOff() async {
        center.granted = false

        let result = await Reminder.enable(minutes: 1080, center: center, defaults: defaults)

        XCTAssertFalse(result)
        XCTAssertFalse(enabled)
        XCTAssertTrue(center.pending.isEmpty)
    }

    func testDisableRemovesTheNotification() async {
        await Reminder.enable(minutes: 1080, center: center, defaults: defaults)

        Reminder.disable(center: center, defaults: defaults)

        XCTAssertFalse(enabled)
        XCTAssertTrue(center.pending.isEmpty)
    }

    func testRescheduleDoesNothingWhileOff() async {
        await Reminder.reschedule(center: center, defaults: defaults)

        XCTAssertEqual(center.added, 0)
        XCTAssertTrue(center.pending.isEmpty)
    }
}
