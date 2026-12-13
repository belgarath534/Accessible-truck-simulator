import XCTest
@testable import SimCore

final class FreeDriveDispatchTests: XCTestCase {
    private func run(_ d: FreeDriveDispatch, seconds: Double, town: String? = "Springfield", left: Double = 5_000,
                     last: String = "Home") -> [FreeDriveDispatch.Event] {
        var out: [FreeDriveDispatch.Event] = []
        var t = 0.0
        while t < seconds {
            if let e = d.update(dt: 0.5, moving: true, townAhead: town, metresLeft: left, lastTown: last) { out.append(e) }
            t += 0.5
        }
        return out
    }

    func testOffersAfterDrivingAndPaysOnArrival() {
        let d = FreeDriveDispatch()
        XCTAssertTrue(run(d, seconds: FreeDriveDispatch.firstOffer - 5).isEmpty)
        let events = run(d, seconds: 10)
        guard case let .offered(offer)? = events.first else { return XCTFail("no offer") }
        XCTAssertEqual(offer.town, "Springfield")
        XCTAssertEqual(offer.pay, 35)
        XCTAssertTrue(d.isOffering)
        XCTAssertEqual(d.accept(), .accepted(offer))
        XCTAssertNil(d.accept())
        XCTAssertTrue(run(d, seconds: 30).isEmpty)
        XCTAssertEqual(run(d, seconds: 1, last: "Springfield").first, .delivered(offer))
    }

    func testOfferExpiresWithoutHonk() {
        let d = FreeDriveDispatch()
        _ = run(d, seconds: FreeDriveDispatch.firstOffer + 1)
        let events = run(d, seconds: FreeDriveDispatch.answerTime + 1)
        guard case .expired? = events.last else { return XCTFail("didn't expire") }
        XCTAssertFalse(d.isOffering)
    }

    func testNoOfferWhenStoppedOrNoTownAhead() {
        let d = FreeDriveDispatch()
        for _ in 0..<1_000 {
            XCTAssertNil(d.update(dt: 0.5, moving: false, townAhead: "A", metresLeft: 5_000, lastTown: "B"))
        }
        XCTAssertTrue(run(d, seconds: 300, town: nil).isEmpty)
        XCTAssertTrue(run(d, seconds: 300, left: 300).isEmpty)
    }

    func testMissedTown() {
        let d = FreeDriveDispatch()
        _ = run(d, seconds: FreeDriveDispatch.firstOffer + 1)
        _ = d.accept()
        guard case .missed? = run(d, seconds: 1, town: "Elsewhere", last: "Home").first else { return XCTFail() }
    }

    func testPayLineInFreeDrive() {
        var stats = TripStats()
        stats.distance = 10_000
        stats.dispatchJobs = 2
        stats.dispatchPay = 80
        let p = Payout.freeDrive(stats)
        XCTAssertTrue(p.lines.contains(Payout.Line(label: "Dispatch deliveries, 2", amount: 80)))
    }

    func testOldStatsDecode() throws {
        var stats = TripStats()
        stats.dispatchPay = 40
        let data = try JSONEncoder().encode(stats)
        var obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        obj.removeValue(forKey: "dispatchPay"); obj.removeValue(forKey: "dispatchJobs")
        let old = try JSONDecoder().decode(TripStats.self, from: JSONSerialization.data(withJSONObject: obj))
        XCTAssertEqual(old.dispatchPay, 0)
    }
}
