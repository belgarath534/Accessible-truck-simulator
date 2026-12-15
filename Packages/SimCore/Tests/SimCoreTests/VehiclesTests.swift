import XCTest
@testable import SimCore

/// 1.5: cars, a pickup, a motorcycle and a four-wheeler.
final class VehiclesTests: XCTestCase {
    private let dt = 1.0 / 60

    private func session(_ spec: TruckSpec) -> DrivingSession {
        let s = DrivingSession(spec: spec, road: Road(segments: [.straight(200_000)]), cargoMassKg: 0, seed: 1)
        _ = s.perform(.toggleEngine)
        for _ in 0..<(60 * 3) { _ = s.step(dt: dt, input: .idle) }
        return s
    }

    private func zeroTo(_ kmh: Double, _ spec: TruckSpec) -> Double {
        let s = session(spec)
        var t = 0.0
        while s.truck.speed < kmh / 3.6 && t < 120 { _ = s.step(dt: dt, input: DrivingInput(throttle: 1)); t += dt }
        return t
    }

    private func topSpeed(_ spec: TruckSpec) -> Double {
        let s = session(spec)
        for _ in 0..<(60 * 120) { _ = s.step(dt: dt, input: DrivingInput(throttle: 1)) }
        return s.truck.speed * 3.6
    }

    func testVehiclesAreDistinctBuyableAndNotTrucks() {
        let v = TruckSpec.vehicles
        XCTAssertEqual(v.count, 12)
        XCTAssertEqual(Set(v.map(\.id)).count, 12)
        XCTAssertEqual(v.map(\.price), v.map(\.price).sorted())
        for t in v {
            XCTAssertFalse(t.kind.isTruck, t.name)
            XCTAssertEqual(t.trailers, 0)
            XCTAssertLessThan(t.length, 7)
            XCTAssertEqual(TruckSpec.withID(t.id), t)
            XCTAssertNotNil(t.kind.hornFile)
            for u in TruckSpec.allTrucks where u.id != t.id { XCTAssertNotEqual(t.sound, u.sound, "\(t.name) and \(u.name)") }
        }
        XCTAssertTrue(TruckSpec.catalog.allSatisfy { $0.kind.isTruck })
    }

    func testEveryVehicleIsQuickerThanATruckAndReachesARealTopSpeed() {
        let truck = zeroTo(60, TruckSpec.catalog[0])
        for t in TruckSpec.vehicles {
            let t60 = zeroTo(60, t)
            XCTAssertLessThan(t60, min(truck, 15), t.name)
            let top = topSpeed(t)
            XCTAssertGreaterThan(top, t.speedLimiter * 3.6 * 0.85, t.name)
            XCTAssertLessThanOrEqual(top, t.speedLimiter * 3.6 + 2, t.name)
        }
        XCTAssertLessThan(zeroTo(100, .sportsCar), zeroTo(100, .familyCar))
        XCTAssertGreaterThan(topSpeed(.sportsCar), 230)
    }

    func testVehiclesStopShorterThanTrucks() {
        for t in TruckSpec.vehicles { XCTAssertGreaterThan(t.maxBrakeDecel, TruckSpec.titan.maxBrakeDecel, t.name) }
    }

    func testCarsRunCourierJobsAndTheBoardFollowsTheVehicle() {
        var c = CareerState()
        c.money = 100_000
        XCTAssertEqual(c.buy(.familyCar), .bought)
        let courier = Set(Cargo.courier.map(\.name))
        XCTAssertFalse(c.jobBoard.isEmpty)
        XCTAssertTrue(c.jobBoard.allSatisfy { courier.contains($0.cargo.name) || $0.cargo.kind == .passenger })
        XCTAssertEqual(c.buy(.pickup), .bought)
        let pickupLoads = courier.union(Cargo.pickupLoads.map(\.name))
        XCTAssertTrue(c.jobBoard.allSatisfy { pickupLoads.contains($0.cargo.name) })
        XCTAssertTrue(c.select(.starter))
        XCTAssertTrue(c.jobBoard.allSatisfy { !courier.contains($0.cargo.name) })
    }

    func testCarsSkipWeighStationsAndDocks() {
        var road = Road(segments: [.straight(5_000)])
        road.weighStations = [1_000]
        let s = DrivingSession(spec: .familyCar, road: road, cargoMassKg: 0, seed: 1)
        _ = s.perform(.toggleEngine)
        var events: [SimEvent] = []
        for _ in 0..<(60 * 120) { events += s.step(dt: dt, input: DrivingInput(throttle: s.truck.speed < 25 ? 1 : 0)) }
        XCTAssertGreaterThan(s.truck.position, 1_100)
        XCTAssertFalse(events.contains { if case .skippedWeighStation = $0 { return true }; return false })
        XCTAssertEqual(s.stats.ticketCost, 0)
    }
}
