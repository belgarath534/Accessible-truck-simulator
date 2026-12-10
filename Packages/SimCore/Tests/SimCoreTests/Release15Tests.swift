import XCTest
@testable import SimCore

/// 1.5: taxi fares, dirt trails, street races, the new sounds and achievements.
final class Release15Tests: XCTestCase {
    private let dt = 1.0 / 60

    private func run(_ s: DrivingSession, _ input: DrivingInput, seconds: Double) -> [SimEvent] {
        var events: [SimEvent] = []
        for _ in 0..<Int(seconds * 60) { events += s.step(dt: dt, input: input) }
        return events
    }

    private func started(_ spec: TruckSpec, road: Road = Road(segments: [.straight(200_000)])) -> DrivingSession {
        let s = DrivingSession(spec: spec, road: road, cargoMassKg: 0, seed: 3)
        _ = s.perform(.toggleEngine)
        _ = run(s, .idle, seconds: 3)
        return s
    }

    // MARK: Taxi

    func testTheFamilyCarGetsATaxiFareAndOtherVehiclesDont() {
        var c = CareerState(seed: 5)
        c.money = 100_000
        XCTAssertEqual(c.buy(.familyCar), .bought)
        let fares = c.jobBoard.filter { $0.cargo.kind == .passenger }
        XCTAssertEqual(fares.count, 1)
        XCTAssertNotNil(fares[0].cargo.passenger)
        XCTAssertGreaterThan(fares[0].pay, 0)
        XCTAssertEqual(c.buy(.motorcycle), .bought)
        XCTAssertFalse(c.jobBoard.contains { $0.cargo.kind == .passenger })
    }

    func testEveryPassengerHasSomethingToSay() {
        XCTAssertEqual(Set(Passenger.all.map(\.name)).count, Passenger.all.count)
        for p in Passenger.all {
            XCTAssertEqual(Passenger.named(p.cargoName), p)
            XCTAssertFalse(p.chat.isEmpty)
            XCTAssertFalse(p.complaints.isEmpty)
            XCTAssertTrue(p.greeting.contains(p.name))
        }
    }

    func testHardBrakingMakesThePassengerComplain() {
        let s = started(.familyCar)
        s.cargoKind = .passenger
        s.passenger = Passenger.all[0]
        _ = run(s, DrivingInput(throttle: 1), seconds: 8)
        _ = run(s, DrivingInput(brake: 0.3), seconds: 2)
        XCTAssertEqual(s.stats.passengerComplaints, 0)
        _ = run(s, DrivingInput(throttle: 1), seconds: 8)
        let events = run(s, DrivingInput(brake: 1), seconds: 2)
        XCTAssertEqual(s.stats.passengerComplaints, 1)
        XCTAssertTrue(events.contains(.passengerComplained(Passenger.all[0].complaints[0])))
    }

    func testThePassengerChatsOnALongRide() {
        let s = started(.familyCar)
        s.cargoKind = .passenger
        s.passenger = Passenger.all[1]
        let events = run(s, DrivingInput(throttle: s.truck.speed < 20 ? 0.6 : 0), seconds: 60)
        XCTAssertTrue(events.contains(.passengerSays(Passenger.all[1].chat[0])))
    }

    func testASmoothRideEarnsATipAndComplaintsCostPay() {
        var rng = SeededRandom(seed: 9)
        let job = JobBoard.makeTaxiFare(using: &rng, from: CareerState.homeTown)
        var stats = TripStats()
        let tip = Payout.specialCargoLines(job, stats: stats, late: false)
        XCTAssertEqual(tip.count, 1)
        XCTAssertGreaterThan(tip[0].amount, 0)
        XCTAssertTrue(tip[0].label.contains(job.cargo.passenger!.name))
        stats.passengerComplaints = 2
        let cut = Payout.specialCargoLines(job, stats: stats, late: false)
        XCTAssertLessThan(cut[0].amount, 0)
        stats.passengerComplaints = 0
        stats.crashes = 1
        XCTAssertTrue(Payout.specialCargoLines(job, stats: stats, late: false).isEmpty)
    }

    func testTaxiStatsLoadFromOldSaves() throws {
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(TripStats())) as! [String: Any]
        json.removeValue(forKey: "passengerComplaints")
        let old = try JSONDecoder().decode(TripStats.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old.passengerComplaints, 0)
    }

    // MARK: Trails

    func testTrailsAreDirtLoopsWithHillsAndPrizes() {
        XCTAssertEqual(Trail.all.count, 3)
        XCTAssertEqual(Trail.all.map(\.prize), Trail.all.map(\.prize).sorted())
        for t in Trail.all {
            XCTAssertTrue(t.road.dirt, t.name)
            XCTAssertFalse(t.road.hills.isEmpty, t.name)
            XCTAssertGreaterThan(t.road.totalLength, 2_500, t.name)
            XCTAssertLessThan(t.road.totalLength, 6_000, t.name)
            XCTAssertEqual(Trail.withID(t.id), t)
            XCTAssertNotNil(t.road.nextCurve(after: 0, within: 2_000), t.name)
        }
    }

    func testDirtHasLessGripAndBumps() {
        let trail = Trail.all[0]
        let s = started(.fourWheeler, road: trail.road)
        let paved = started(.fourWheeler)
        XCTAssertLessThan(s.grip, paved.grip)
        let events = run(s, DrivingInput(throttle: s.truck.speed < 10 ? 1 : 0), seconds: 30)
        XCTAssertTrue(events.contains { if case .trailBump = $0 { return true }; return false })
        XCTAssertFalse(run(paved, DrivingInput(throttle: 1), seconds: 30).contains { if case .trailBump = $0 { return true }; return false })
    }

    func testTrailPrizeAndBestTimes() {
        let trail = Trail.all[1]
        var stats = TripStats()
        stats.drivingTime = trail.targetTime - 10
        XCTAssertEqual(trail.payout(stats).total, trail.prize)
        stats.drivingTime = trail.targetTime + 10
        XCTAssertEqual(trail.payout(stats).total, trail.prize / 2)
        var c = CareerState(seed: 1)
        XCTAssertTrue(c.recordTrail(trail, time: 400).contains("first time"))
        XCTAssertTrue(c.recordTrail(trail, time: 450).contains("best is"))
        XCTAssertTrue(c.recordTrail(trail, time: 380).contains("New best"))
        XCTAssertEqual(c.trailBest[trail.id], 380)
    }

    // MARK: Street race

    func testTheStreetRacerIsMuchFasterThanTheTruckBot() {
        var street = RaceBot(streetRace: 10_000, seed: 1)
        var hard = RaceBot(routeLength: 10_000, level: .hard, seed: 1)
        for _ in 0..<(60 * 200) {
            _ = street.update(dt: dt, started: true)
            _ = hard.update(dt: dt, started: true)
        }
        XCTAssertLessThan(street.state.remaining, hard.state.remaining - 1_500)
        XCTAssertEqual(street.state.crashes, 0)
    }

    // MARK: Sounds

    func testWindIsForBikesAndSquealIsForCarsInFastCurves() {
        let bike = VehicleSoundCues(kind: .motorcycle)
        XCTAssertGreaterThan(bike.loops(speed: 30, cornering: 0, brake: 0, dirt: false)[VehicleSoundCues.wind] ?? 0, 0.4)
        XCTAssertNil(bike.loops(speed: 2, cornering: 0, brake: 0, dirt: false)[VehicleSoundCues.wind])
        let truck = VehicleSoundCues(kind: .truck)
        XCTAssertTrue(truck.loops(speed: 30, cornering: 1, brake: 1, dirt: false).isEmpty)
        let car = VehicleSoundCues(kind: .car)
        XCTAssertNil(car.loops(speed: 20, cornering: 0.5, brake: 0, dirt: false)[VehicleSoundCues.squeal])
        XCTAssertGreaterThan(car.loops(speed: 20, cornering: 0.95, brake: 0, dirt: false)[VehicleSoundCues.squeal] ?? 0, 0.3)
        XCTAssertNotNil(car.loops(speed: 20, cornering: 0, brake: 1, dirt: false)[VehicleSoundCues.squeal])
        let atv = VehicleSoundCues(kind: .fourWheeler)
        XCTAssertNotNil(atv.loops(speed: 8, cornering: 0, brake: 0, dirt: true)[VehicleSoundCues.dirt])
    }

    func testExhaustPopsOnLiftOffAndChirpsOnHardShifts() {
        var sports = VehicleSoundCues(kind: .sportsCar)
        XCTAssertTrue(sports.update(dt: dt, rpmFraction: 0.8, throttle: 1, shifted: nil).isEmpty)
        XCTAssertEqual(sports.update(dt: dt, rpmFraction: 0.8, throttle: 0, shifted: nil), [VehicleSoundCues.pops])
        _ = sports.update(dt: dt, rpmFraction: 0.8, throttle: 1, shifted: nil)
        XCTAssertTrue(sports.update(dt: dt, rpmFraction: 0.8, throttle: 0, shifted: nil).isEmpty, "waits before popping again")
        XCTAssertEqual(sports.update(dt: dt, rpmFraction: 0.5, throttle: 1, shifted: (2, true)), [VehicleSoundCues.chirp])
        var family = VehicleSoundCues(kind: .car)
        _ = family.update(dt: dt, rpmFraction: 0.9, throttle: 1, shifted: nil)
        XCTAssertTrue(family.update(dt: dt, rpmFraction: 0.9, throttle: 0, shifted: nil).isEmpty, "no pops on the family car")
        var truck = VehicleSoundCues(kind: .truck)
        XCTAssertTrue(truck.update(dt: dt, rpmFraction: 0.5, throttle: 1, shifted: (2, true)).isEmpty)
    }

    // MARK: Achievements

    func testNewAchievementsAndTheSportsCarLeaderboard() {
        var c = CareerState(seed: 2)
        c.money = 1_000_000
        for v in TruckSpec.vehicles { XCTAssertEqual(c.buy(v), .bought) }
        XCTAssertTrue(c.checkAchievements().contains(.fullGarage))

        var rng = SeededRandom(seed: 4)
        let pizza = JobBoard.makeJob(using: &rng, from: c.currentTown, cargo: Cargo.courier.first { $0.name == "Pizza" }!)
        for _ in 0..<25 { c.completeJob(pizza) }
        XCTAssertEqual(c.pizzasDelivered, 25)
        XCTAssertTrue(c.checkAchievements().contains(.pizzaPro))

        let fare = JobBoard.makeTaxiFare(using: &rng, from: c.currentTown)
        var stats = TripStats()
        stats.topSpeed = 70
        let summary = TripSummary(goalName: "x", stats: stats, stopError: 0)
        let earned = c.checkAchievements(after: TripResult(job: fare, summary: summary, stats: stats, vehicle: .sportsCar))
        XCTAssertTrue(earned.contains(.fiveStars))
        XCTAssertFalse(earned.contains(.twoWheels))
        XCTAssertEqual(Leaderboard.sportsCarSpeed.score(c), Int((70 * 2.236_94).rounded()))

        XCTAssertTrue(c.checkAchievements(after: TripResult(job: pizza, summary: summary, stats: stats, vehicle: .motorcycle)).contains(.twoWheels))
        XCTAssertTrue(c.checkAchievements(after: TripResult(job: nil, summary: summary, stats: stats, vehicle: .fourWheeler,
                                                            trail: Trail.all[0])).contains(.trailBlazer))
        c.streetRacesWon = 1
        XCTAssertTrue(c.checkAchievements().contains(.streetKing))
    }

    func testNewCareerFieldsLoadFromOldSaves() throws {
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(CareerState(seed: 3))) as! [String: Any]
        for key in ["bestSportsSpeed", "pizzasDelivered", "streetRacesWon", "trailBest"] { json.removeValue(forKey: key) }
        let old = try JSONDecoder().decode(CareerState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old.pizzasDelivered, 0)
        XCTAssertEqual(old.trailBest, [:])
    }

    // MARK: Drivers (tester idea)

    private func words(_ names: [String]) -> [String] { names.flatMap { $0.split(separator: " ").map(String.init) } }

    func testHiredDriversNeverShareAFirstOrLastName() {
        var c = CareerState(seed: 11)
        c.money = 10_000_000
        for _ in 0..<12 {
            XCTAssertEqual(c.hire(c.candidates[0]), .hired)
            let all = words((c.drivers + c.candidates).map(\.name))
            XCTAssertEqual(all.count, Set(all).count, "\((c.drivers + c.candidates).map(\.name))")
        }
    }

    func testDriversCanBeRenamed() {
        var c = CareerState(seed: 12)
        c.money = 100_000
        XCTAssertEqual(c.hire(c.candidates[1]), .hired)
        let id = c.drivers[0].id
        XCTAssertTrue(c.renameDriver(id, to: "  Big   Al \n"))
        XCTAssertEqual(c.drivers[0].name, "Big   Al")
        XCTAssertFalse(c.renameDriver(id, to: "   "), "an empty name keeps the old one")
        XCTAssertEqual(c.drivers[0].name, "Big   Al")
        XCTAssertFalse(c.renameDriver(UUID(), to: "Nobody"))
        XCTAssertTrue(c.renameDriver(id, to: String(repeating: "x", count: 60)))
        XCTAssertEqual(c.drivers[0].name.count, CareerState.maxNameLength)
    }

    func testOldSavesWithRepeatedNamesGetFreshCandidates() throws {
        var c = CareerState(seed: 13)
        c.money = 100_000
        XCTAssertEqual(c.hire(c.candidates[0]), .hired)
        let taken = c.drivers[0].name
        c.candidates[2].name = taken.split(separator: " ")[0] + " Zed"
        let loaded = try JSONDecoder().decode(CareerState.self, from: JSONEncoder().encode(c))
        let all = words((loaded.drivers + loaded.candidates).map(\.name))
        XCTAssertEqual(all.count, Set(all).count)
        XCTAssertEqual(loaded.drivers[0].name, taken)
    }
}
