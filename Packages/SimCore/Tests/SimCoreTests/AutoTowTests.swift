import XCTest
@testable import SimCore

final class AutoTowTests: XCTestCase {
    private func hiredCareer(autoTow: Bool, money: Int = 50_000) -> (CareerState, Date) {
        var c = CareerState(seed: 5)
        c.money = money
        c.autoTow = autoTow
        let start = Date(timeIntervalSince1970: 1_000_000)
        var d = Driver(name: "Nadia", skill: 3, truckID: TruckSpec.starter.id, lastUpdate: start)
        d.nextRaiseAt = 100_000
        c.drivers = [d]
        return (c, start)
    }

    func testAutoTowKeepsDriversWorking() {
        var (c, start) = hiredCareer(autoTow: true)
        var now = start
        var tows = 0
        var text = ""
        for _ in 0..<300 {
            now = now.addingTimeInterval(1_200)
            let reports = c.updateDrivers(now: now)
            XCTAssertFalse(reports.contains { $0.brokeDownIn != nil }, "never left broken down")
            tows += reports.reduce(0) { $0 + $1.autoTows }
            if reports.contains(where: { $0.autoTows > 0 }) { text = Phrases.driverReports(reports) ?? "" }
        }
        XCTAssertGreaterThan(tows, 0, "breakdowns still happen")
        XCTAssertNil(c.drivers[0].brokeDownIn)
        XCTAssertTrue(text.contains("auto tow paid"), text)
        XCTAssertEqual(c.money, 50_000 + c.drivers[0].earned - tows * Driver.towCost)
    }

    func testAutoTowNeedsTheMoney() {
        var (c, start) = hiredCareer(autoTow: true, money: 0)
        c.drivers[0].brokeDownIn = "Bayview"
        _ = c.updateDrivers(now: start.addingTimeInterval(3_600))
        XCTAssertEqual(c.drivers[0].brokeDownIn, "Bayview", "can't pay, so they wait for you")
        c.money = 1_000
        _ = c.updateDrivers(now: start.addingTimeInterval(7_200))
        XCTAssertNil(c.drivers[0].brokeDownIn, "towed once there's money")
        XCTAssertGreaterThanOrEqual(c.money, 700)
    }

    func testOffByDefaultAndSaved() throws {
        XCTAssertFalse(CareerState(seed: 1).autoTow)
        var c = CareerState(seed: 1)
        c.autoTow = true
        let loaded = try JSONDecoder().decode(CareerState.self, from: JSONEncoder().encode(c))
        XCTAssertTrue(loaded.autoTow)
    }
}
