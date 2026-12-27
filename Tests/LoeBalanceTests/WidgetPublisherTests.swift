import Foundation
import XCTest
@testable import LoeBalance

@MainActor
final class WidgetPublisherTests: XCTestCase {
    func testDisplayOnlyCacheAndLogout() async throws {
        let suite = "LoeBalanceTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var count = 0
        let publisher = WidgetPublisher(defaults: defaults) { count += 1 }
        let first = BalanceSnapshot(balance: .cents(1234), todaySpend: .cents(15),
                                    monthSpend: .cents(342), todayRequests: 27, updatedAt: .fixtureNow)
        publisher.publish(first, connection: .online, shake: .weak)
        let data = try XCTUnwrap(defaults.data(forKey: WidgetSnapshot.key))
        let display = try JSONDecoder().decode(WidgetSnapshot.self, from: data)
        XCTAssertEqual(display.balance, "$12.34")
        XCTAssertEqual(display.today, "$0.15")
        XCTAssertEqual(display.month, "$3.42")
        XCTAssertEqual(display.requests, "27")
        XCTAssertEqual(display.shake, 4)
        publisher.publish(first, connection: .online, shake: .weak)
        XCTAssertEqual(count, 1)
        publisher.publish(first, connection: .offline, shake: .weak)
        XCTAssertEqual(count, 2)
        publisher.publish(first, connection: .loginRequired, shake: .weak)
        XCTAssertNil(defaults.data(forKey: WidgetSnapshot.key))
        XCTAssertEqual(count, 3)
    }

    func testBalanceChangesReloadImmediatelyAndIdleClockThrottles() async throws {
        let suite = "LoeBalanceTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var count = 0
        let publisher = WidgetPublisher(defaults: defaults) { count += 1 }
        func send(_ cents: Int, _ seconds: Double) {
            publisher.publish(BalanceSnapshot(balance: .cents(cents), todaySpend: nil,
                todayRequests: nil, updatedAt: Date.fixtureNow.addingTimeInterval(seconds)),
                connection: .online, shake: .off)
        }
        send(100, 0)
        send(99, 1)
        send(199, 2)
        send(199, 61)
        XCTAssertEqual(count, 3)
        send(199, 62)
        XCTAssertEqual(count, 4)
        publisher.clear()
        XCTAssertNil(defaults.data(forKey: WidgetSnapshot.key))
    }
}
