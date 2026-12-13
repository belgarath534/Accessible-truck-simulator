import XCTest
@testable import SimCore

final class TruckStopStoreTests: XCTestCase {
    func testCantBuyOnTheRoad() {
        let s = DrivingSession()
        XCTAssertEqual(s.buy(StoreItem.menu[0]), "You're not at a truck stop.")
        XCTAssertEqual(s.stats.storeCost, 0)
    }

    func testMenuHasDrinksAndMeals() {
        XCTAssertTrue(StoreItem.menu.contains { $0.effect == .meal })
        XCTAssertTrue(StoreItem.menu.contains { if case .wakeUp = $0.effect { return true }; return false })
        XCTAssertEqual(Set(StoreItem.menu.map(\.id)).count, StoreItem.menu.count)
    }

    func testStoreCostIsAnExpense() {
        var stats = TripStats()
        stats.distance = 10_000
        stats.storeCost = 15
        XCTAssertTrue(Payout.freeDrive(stats).lines.contains(Payout.Line(label: "Food and drinks at truck stops", amount: -15)))
    }
}

final class TollWarningTests: XCTestCase {
    func testTollPhrasesSayTheUnits() {
        let p = Phrases(units: .imperial)
        XCTAssertTrue(p.tollBoothAhead(800).contains("19 miles per hour"))
        XCTAssertTrue(p.tollBoothCountdown(100, tooFast: true).contains("Slow down"))
        XCTAssertTrue(p.tollBoothCountdown(100, tooFast: false).contains("Good speed"))
    }
}
