import XCTest
@testable import SimCore

final class EmergencyVehicleTests: XCTestCase {
    func testOnlyEmergencyVehiclesHaveASiren() {
        XCTAssertTrue(TruckSpec.policeCar.isEmergency)
        XCTAssertTrue(TruckSpec.ambulance.isEmergency)
        XCTAssertTrue(TruckSpec.fireTruck.isEmergency)
        XCTAssertFalse(TruckSpec.familyCar.isEmergency)
        XCTAssertEqual(DrivingSession().perform(.toggleSiren), [.noSiren])
        let s = DrivingSession(spec: .policeCar)
        XCTAssertEqual(s.perform(.toggleSiren), [.emergencyLights(true)])
        XCTAssertTrue(s.sirenOn)
        XCTAssertEqual(s.perform(.toggleSiren), [.emergencyLights(false)])
        XCTAssertFalse(s.sirenOn)
    }

    func testPoliceLeaveYouAloneWithTheSirenOn() {
        var road = Road(segments: [.straight(5_000)], loops: false, speedLimit: 60 / 3.6)
        road.policeSpots = [2_000]
        let s = DrivingSession(spec: .policeCar, road: road, seed: 1)
        s.policePresenceChance = 1
        _ = s.perform(.toggleEngine)
        _ = s.perform(.toggleSiren)
        var events: [SimEvent] = []
        for _ in 0..<(60 * 150) { events += s.step(dt: 1.0 / 60, input: DrivingInput(throttle: s.truck.speed < 30 ? 1 : 0)) }
        XCTAssertGreaterThan(s.truck.position, 2_200)
        XCTAssertFalse(events.contains { if case .policeChase = $0 { return true }; return false })
    }

    func testTrafficPullsOver() {
        let s = DrivingSession(spec: .ambulance, road: Road(segments: [.straight(8_000)], loops: false, speedLimit: 25), seed: 1)
        s.trafficEnabled = true
        s.traffic = [TrafficVehicle(id: 7, kind: .car, oncoming: false, lane: 0, position: 150, speed: 10)]
        _ = s.perform(.toggleEngine)
        _ = s.perform(.toggleSiren)
        var events: [SimEvent] = []
        for _ in 0..<(60 * 60) { events += s.step(dt: 1.0 / 60, input: DrivingInput(throttle: 1)) }
        XCTAssertTrue(events.contains(.trafficPullsOver))
        XCTAssertFalse(events.contains { if case .crashed = $0 { return true }; return false }, "drove into the car")
        XCTAssertGreaterThan(s.truck.position, 300)
    }
}
