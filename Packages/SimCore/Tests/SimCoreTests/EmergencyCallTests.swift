import XCTest
@testable import SimCore

final class EmergencyCallTests: XCTestCase {
    func testEmergencyVehiclesGetTheirOwnCalls() {
        var c = CareerState(seed: 3)
        c.money = 500_000
        XCTAssertFalse(c.jobBoard.contains { $0.emergency != nil })
        for (truck, service) in [(TruckSpec.fireTruck, EmergencyCall.Service.fire), (.policeCar, .police), (.ambulance, .medical)] {
            _ = c.buy(truck)
            c.select(truck)
            XCTAssertEqual(c.jobBoard.count, JobBoard.size)
            XCTAssertTrue(c.jobBoard.allSatisfy { $0.emergency?.service == service }, "\(truck.name) answers \(service) calls")
            XCTAssertEqual(Set(c.jobBoard.compactMap(\.destination)).count, JobBoard.size, "each call in a different town")
            for job in c.jobBoard {
                XCTAssertNotEqual(job.destination, c.currentTown)
                let text = Phrases(units: .imperial).job(job)
                XCTAssertTrue(text.hasPrefix(service.title + ": "), text)
                XCTAssertTrue(text.contains(job.destinationName!), text)
                XCTAssertFalse(text.contains("{0}"), text)
            }
        }
        c.select(.starter)
        XCTAssertFalse(c.jobBoard.contains { $0.emergency != nil }, "back to freight")
    }

    func testFastResponsePaysABonus() {
        var c = CareerState(seed: 4)
        var rng = SeededRandom(seed: 9)
        let job = JobBoard.makeEmergencyBoard(using: &rng, from: "millbrook", service: .fire)[0]
        var stats = TripStats()
        stats.drivingTime = job.timeLimit * 0.5
        let fast = c.deliveryPayout(job, summary: TripSummary(goalName: "x", stats: stats, stopError: 0))
        XCTAssertTrue(fast.lines.contains { $0.label == "Fast response bonus" })
        stats.drivingTime = job.timeLimit * 0.9
        let slow = c.deliveryPayout(job, summary: TripSummary(goalName: "x", stats: stats, stopError: 0))
        XCTAssertFalse(slow.lines.contains { $0.label == "Fast response bonus" })
        XCTAssertGreaterThan(fast.total, slow.total)
        _ = c.jobsCompleted
    }

    func testCallsAreTighterThanCourierJobs() {
        var rng = SeededRandom(seed: 5)
        for job in JobBoard.makeEmergencyBoard(using: &rng, from: "millbrook", service: .medical) {
            let courierLimit = (job.distance / JobBoard.fairSpeed * 1.7 + 120)
            XCTAssertLessThan(job.timeLimit, courierLimit)
            XCTAssertGreaterThan(job.timeLimit, job.distance / (100 / 3.6), "possible with the siren on")
        }
    }

    func testOldSavedJobsStillLoad() throws {
        let old = DeliveryJob(cargo: Cargo.catalog[0], distance: 5_000, pay: 500, timeLimit: 600)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
        json.removeValue(forKey: "emergency")
        let job = try JSONDecoder().decode(DeliveryJob.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(job.emergency)
        var rng = SeededRandom(seed: 6)
        let call = JobBoard.makeEmergencyBoard(using: &rng, from: "ridgeport", service: .police)[1]
        XCTAssertEqual(try JSONDecoder().decode(DeliveryJob.self, from: JSONEncoder().encode(call)), call)
    }
}
