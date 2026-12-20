import XCTest
@testable import FlightCore

final class HangarTests: XCTestCase {
    func testBuyingAndSwitchingPlanes() {
        var c = PilotCareer()
        XCTAssertEqual(c.spec, .trainer)
        XCTAssertEqual(c.buy(.bush), .notEnoughMoney)
        c.money = 20_000
        XCTAssertEqual(c.buy(.bush), .bought)
        XCTAssertEqual(c.money, 14_000)
        XCTAssertEqual(c.spec, .bush)
        XCTAssertEqual(c.buy(.bush), .alreadyOwned)
        XCTAssertEqual(c.money, 14_000)
        // Each plane keeps its own condition.
        c.condition = 0.5
        c.select(.trainer)
        XCTAssertEqual(c.condition, 1)
        c.select(.bush)
        XCTAssertEqual(c.condition, 0.5)
        // You can't fly a plane you don't own.
        c.select(.turboprop)
        XCTAssertEqual(c.spec, .bush)
    }

    func testBiggerPlanesPayMore() {
        var c = PilotCareer()
        var rng = SeededRandom(seed: 7)
        c.refreshBoard(using: &rng)
        let small = c.board.map(\.pay).reduce(0, +)
        c.money = 100_000
        _ = c.buy(.turboprop)
        rng = SeededRandom(seed: 7)
        c.refreshBoard(using: &rng)
        let big = c.board.map(\.pay).reduce(0, +)
        XCTAssertEqual(Double(big), Double(small) * 2, accuracy: Double(small) * 0.05)
    }

    func testOldSavesStillLoad() throws {
        let old = #"{"money":1234,"flightsDone":5,"totalEarned":4000,"location":"pine","board":[],"condition":0.6,"bestComfort":80}"#
        let c = try JSONDecoder().decode(PilotCareer.self, from: Data(old.utf8))
        XCTAssertEqual(c.money, 1234)
        XCTAssertEqual(c.spec, .trainer)
        XCTAssertEqual(c.condition, 0.6, accuracy: 0.001)
        let again = try JSONDecoder().decode(PilotCareer.self, from: JSONEncoder().encode(c))
        XCTAssertEqual(again, c)
    }

    func testPlanesGetFasterAndCostMore() {
        let all = AircraftSpec.all
        XCTAssertEqual(all.first, .trainer)
        for (a, b) in zip(all.dropFirst(), all.dropFirst(2)) {
            XCTAssertLessThan(a.price, b.price)
            XCTAssertLessThan(a.cruiseSpeed, b.cruiseSpeed)
        }
        XCTAssertEqual(AircraftSpec.trainer.approachKnots, 64, accuracy: 2)
        // Flaps can come down at landing speed in every plane (the flap limit is 85 knots).
        for p in all { XCTAssertLessThan(p.approachKnots, 80, p.name) }
    }

    /// The robot pilot takes off and lands every plane, so none of them is unflyable.
    func testEveryPlaneTakesOffAndLands() {
        for spec in AircraftSpec.all {
            let t = FlightSession(spec: spec, start: Lesson.all[0].start, goal: Lesson.all[0].goal)
            _ = t.perform(.toggleEngine)
            _ = fly(t, seconds: 3) { _ in FlightInput() }
            _ = t.perform(.throttleFull)
            let pilot = RobotPilot(targetPitch: 8)
            let up = fly(t, seconds: 240) { pilot.input($0) }
            XCTAssertTrue(up.contains(.liftoff), "\(spec.name) lifted off")
            XCTAssertEqual(t.summary?.completed, true, "\(spec.name) climbed: \(String(describing: t.summary))")

            let lesson = Lesson.all[2]
            let s = FlightSession(spec: spec, start: lesson.start, goal: lesson.goal, assist: .standard)
            var events: [FlightEvent] = []
            var idle = false
            for _ in 0..<(60 * 400) {
                var input = FlightInput()
                if s.onGround {
                    if !idle { _ = s.perform(.throttleIdle); idle = true }
                    input = RobotPilot(targetPitch: 0, brake: true).input(s)
                } else if let ap = s.approach {
                    let wantedBank = max(-15, min(15, -ap.lateral / 12 - Units.turn(from: 90, to: s.heading) * 1.5))
                    var targetPitch = -1.4 - ap.aboveGlidePath / 4
                    if Units.feet(s.altitude) < 25 { targetPitch = 4; if !idle { _ = s.perform(.throttleIdle); idle = true } }
                    input = RobotPilot(targetPitch: max(-6, min(6, targetPitch)), targetBank: wantedBank).input(s)
                    if !idle {
                        if s.airspeed < spec.approachSpeed - 1 { _ = s.perform(.throttleUp) }
                        else if s.airspeed > spec.approachSpeed + 1, s.throttle > 0.05 { _ = s.perform(.throttleDown) }
                    }
                } else {
                    if !idle { _ = s.perform(.throttleIdle); idle = true }
                    input = RobotPilot(targetPitch: 4).input(s)
                }
                events += s.step(dt: 1.0 / 60, input: input)
                if s.summary != nil { break }
            }
            XCTAssertFalse(events.contains { if case .crashed = $0 { return true }; return false }, "\(spec.name): \(events)")
            XCTAssertEqual(s.summary?.completed, true, "\(spec.name) landed: \(String(describing: s.summary))")
        }
    }
}
