import XCTest
@testable import SimCore

final class FourWheelDriveTests: XCTestCase {
    private func pickup(dirt: Bool, fourWD: Bool) -> DrivingSession {
        var road = Road(segments: [.straight(5_000)], loops: false, speedLimit: 200 / 3.6)
        road.dirt = dirt
        let s = DrivingSession(spec: .pickup, road: road, seed: 1)
        s.fourWheelDrive = fourWD
        _ = s.perform(.toggleEngine)
        return s
    }

    private func speedAfter(_ s: DrivingSession, seconds: Double) -> Double {
        for _ in 0..<Int(seconds * 60) { _ = s.step(dt: 1.0 / 60, input: DrivingInput(throttle: 1)) }
        return s.truck.speed
    }

    func testOnlyPickupsAndFourWheelersHaveIt() {
        XCTAssertTrue(TruckSpec.pickup.hasFourWheelDrive)
        XCTAssertTrue(TruckSpec.fourWheeler.hasFourWheelDrive)
        XCTAssertFalse(TruckSpec.starter.hasFourWheelDrive)
        XCTAssertFalse(TruckSpec.motorcycle.hasFourWheelDrive)
        let truck = DrivingSession()
        XCTAssertEqual(truck.perform(.toggleFourWheelDrive), [.noFourWheelDrive])
        XCTAssertFalse(truck.fourWheelDrive)
    }

    func testToggle() {
        let s = pickup(dirt: false, fourWD: false)
        XCTAssertEqual(s.perform(.toggleFourWheelDrive), [.fourWheelDrive(true)])
        XCTAssertEqual(s.perform(.toggleFourWheelDrive), [.fourWheelDrive(false)])
    }

    func testFourWheelDrivePullsHarderOnDirt() {
        let two = speedAfter(pickup(dirt: true, fourWD: false), seconds: 4)
        let four = speedAfter(pickup(dirt: true, fourWD: true), seconds: 4)
        XCTAssertGreaterThan(four, two + 1)
        XCTAssertGreaterThan(pickup(dirt: true, fourWD: true).grip, pickup(dirt: true, fourWD: false).grip)
    }

    func testFourWheelDriveTopsOut() {
        let s = pickup(dirt: false, fourWD: true)
        XCTAssertLessThan(speedAfter(s, seconds: 60), DrivingSession.fourWDSpeed + 1)
        let two = pickup(dirt: false, fourWD: false)
        XCTAssertGreaterThan(speedAfter(two, seconds: 60), DrivingSession.fourWDSpeed + 3)
    }

    func testSavedDriveKeepsIt() {
        let s = pickup(dirt: false, fourWD: true)
        let snap = s.snapshot
        let t = pickup(dirt: false, fourWD: false)
        t.restore(snap)
        XCTAssertTrue(t.fourWheelDrive)
    }
}
