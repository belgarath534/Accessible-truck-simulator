import Foundation

/// A hired driver who runs deliveries in one of your trucks, even while the game is closed.
public struct Driver: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// 1 to 3 stars.
    public var skill: Int
    /// The truck they drive (truck id), or nil if they're waiting for one.
    public var truckID: String?
    /// When their work was last counted.
    public var lastUpdate: Date
    /// Seconds into the current job.
    public var progress: Double
    public var jobsDone: Int
    public var earned: Int
    /// A raise they're asking for (dollars), to move up a star; nil if they aren't asking.
    public var raiseRequest: Int?
    /// Deliveries left before they quit over an unanswered raise request.
    public var deliveriesUntilQuit: Int?
    /// After "not now", they don't ask again until this many deliveries.
    public var nextRaiseAt: Int?
    /// Broken down near this town (waiting for a tow or a repair), or nil.
    public var brokeDownIn: String?
    /// Waiting out a breakdown until then (after "let them wait").
    public var stuckUntil: Date?

    public init(id: UUID = UUID(), name: String, skill: Int, truckID: String? = nil, lastUpdate: Date = Date(),
                progress: Double = 0, jobsDone: Int = 0, earned: Int = 0) {
        self.id = id
        self.name = name
        self.skill = min(3, max(1, skill))
        self.truckID = truckID
        self.lastUpdate = lastUpdate
        self.progress = progress
        self.jobsDone = jobsDone
        self.earned = earned
    }

    /// Fee to hire.
    public var hireFee: Int { [1_500, 4_000, 9_000][skill - 1] }
    /// Minutes per delivery (better drivers are quicker).
    public var minutesPerJob: Double { [30, 25, 20][skill - 1] }
    /// Your company's take from each delivery, after the driver's wages.
    public var payPerJob: Int { [300, 375, 430][skill - 1] }
    /// Roughly what they bring in per hour.
    public var hourlyEarnings: Int { Int((Double(payPerJob) * 60 / minutesPerJob).rounded()) }

    public var stars: String { "\(skill) star\(skill == 1 ? "" : "s")" }

    /// Deliveries before a driver at this skill asks to move up (nil at the top).
    public static func deliveriesForRaise(skill: Int) -> Int? { skill == 1 ? 20 : (skill == 2 ? 50 : nil) }
    /// What moving up from this skill costs.
    public static func raiseCost(skill: Int) -> Int { skill == 1 ? 1_500 : 3_500 }
    /// How many deliveries they'll wait for an answer before quitting.
    public static let patience = 15
}

/// What a driver did since you last checked.
public struct DriverReport: Equatable, Sendable {
    public var name: String
    public var jobs: Int
    public var earned: Int
    /// They asked for a raise (dollars) during this time.
    public var askedForRaise: Int?
    /// They quit because their raise request went unanswered.
    public var quit = false
    /// Their truck broke down near this town.
    public var brokeDownIn: String?
    /// Tows paid for automatically (auto tow on).
    public var autoTows = 0

    public init(name: String, jobs: Int, earned: Int, askedForRaise: Int? = nil, quit: Bool = false, brokeDownIn: String? = nil) {
        self.name = name
        self.jobs = jobs
        self.earned = earned
        self.askedForRaise = askedForRaise
        self.quit = quit
        self.brokeDownIn = brokeDownIn
    }
}

public enum Company {
    /// Work done while away is counted for at most this long (seconds) at a time.
    public static let maxAwaySeconds = 8 * 3_600.0

    static let firstNames = ["Sam", "Maria", "Dale", "Priya", "Luis", "Tamika", "Gus", "Wendy", "Ray", "Keiko",
                             "Hank", "Rosa", "Earl", "Nadia", "Bo", "Ivy", "Otis", "June", "Frank", "Lena",
                             "Marcus", "Dolores", "Tyrone", "Hazel", "Abdul", "Bernice", "Cody", "Fatima", "Wes", "Opal",
                             "Rafael", "Gloria", "Jethro", "Mei", "Clint", "Yolanda", "Amos", "Tess", "Kofi", "Darlene"]
    static let lastNames = ["Hayes", "Ortiz", "Brooks", "Patel", "Nguyen", "Carter", "Wells", "Doyle", "Reyes",
                            "Price", "Lowe", "Kim", "Shaw", "Baker", "Grant", "Mendoza", "Okafor", "Lindqvist", "Fischer",
                            "Romano", "Haddad", "Becker", "Yamada", "Delgado", "Murphy", "Novak", "Abernathy", "Tran",
                            "Whitfield", "Castillo"]

    /// Three drivers looking for work: one of each skill level. Nobody shares a first or last name with each
    /// other or with anyone in `taken` (your drivers), as long as there are names left.
    public static func candidates<R: RandomNumberGenerator>(using rng: inout R, now: Date = Date(),
                                                            avoiding taken: [String] = []) -> [Driver] {
        var used = taken
        return (1...3).map { skill in
            let name = uniqueName(using: &rng, avoiding: used)
            used.append(name)
            return Driver(name: name, skill: skill, lastUpdate: now)
        }
    }

    /// A "First Last" name whose first and last names are both new to `taken`.
    public static func uniqueName<R: RandomNumberGenerator>(using rng: inout R, avoiding taken: [String]) -> String {
        let words = Set(taken.flatMap { $0.split(separator: " ").map { $0.lowercased() } })
        let firsts = firstNames.filter { !words.contains($0.lowercased()) }
        let lasts = lastNames.filter { !words.contains($0.lowercased()) }
        let first = (firsts.isEmpty ? firstNames : firsts).randomElement(using: &rng)!
        let last = (lasts.isEmpty ? lastNames : lasts).randomElement(using: &rng)!
        return "\(first) \(last)"
    }
}

public extension CareerState {
    enum HireResult: Equatable, Sendable { case hired, notEnoughMoney(short: Int), notACandidate }

    /// Hires a candidate. They'll start once they have a truck.
    @discardableResult
    mutating func hire(_ candidate: Driver, now: Date = Date()) -> HireResult {
        guard let index = candidates.firstIndex(where: { $0.id == candidate.id }) else { return .notACandidate }
        guard money >= candidate.hireFee else { return .notEnoughMoney(short: candidate.hireFee - money) }
        money -= candidate.hireFee
        var driver = candidates.remove(at: index)
        driver.lastUpdate = now
        drivers.append(driver)
        // A new face takes their place on the list.
        seed = seed &* 6_364_136_223_846_793_005 &+ 1
        var rng = SeededRandom(seed: seed)
        var replacement = Company.candidates(using: &rng, now: now,
                                             avoiding: (drivers + candidates).map(\.name))[candidate.skill - 1]
        replacement.skill = candidate.skill
        candidates.insert(replacement, at: min(index, candidates.count))
        // A free truck goes to them right away.
        if let truck = freeTrucks.first { assign(driver.id, to: truck, now: now) }
        return .hired
    }

    /// 1.5: gives a driver a name of your choice. Empty or unchanged names are ignored. Returns true if renamed.
    @discardableResult
    mutating func renameDriver(_ id: UUID, to raw: String) -> Bool {
        guard let name = CareerState.cleanName(raw), let i = drivers.firstIndex(where: { $0.id == id }),
              drivers[i].name != name else { return false }
        drivers[i].name = name
        return true
    }

    /// Owned trucks that nobody is driving (not you, not a driver).
    var freeTrucks: [TruckSpec] {
        TruckSpec.catalog.filter { truck in
            owns(truck) && truck.id != selectedTruck && !drivers.contains { $0.truckID == truck.id }
        }
    }

    /// Gives a driver a truck (or takes it away with nil). Counts their work up to now first.
    @discardableResult
    mutating func assign(_ driverID: UUID, to truck: TruckSpec?, now: Date = Date()) -> Bool {
        guard let index = drivers.firstIndex(where: { $0.id == driverID }) else { return false }
        if let truck {
            guard owns(truck), truck.id != selectedTruck,
                  !drivers.contains(where: { $0.truckID == truck.id && $0.id != driverID }) else { return false }
        }
        _ = updateDrivers(now: now)
        drivers[index].truckID = truck?.id
        drivers[index].progress = 0
        drivers[index].lastUpdate = now
        return true
    }

    /// Lets a driver go (the hiring fee isn't refunded).
    mutating func fire(_ driverID: UUID, now: Date = Date()) {
        _ = updateDrivers(now: now)
        drivers.removeAll { $0.id == driverID }
    }

    enum RaiseResult: Equatable, Sendable { case promoted(stars: Int), notEnoughMoney(short: Int), noRequest }

    /// Gives a driver the raise they asked for: they move up a star (faster, and they earn more).
    @discardableResult
    mutating func giveRaise(_ driverID: UUID, now: Date = Date()) -> RaiseResult {
        _ = updateDrivers(now: now)
        guard let i = drivers.firstIndex(where: { $0.id == driverID }), let cost = drivers[i].raiseRequest else {
            return .noRequest
        }
        guard money >= cost else { return .notEnoughMoney(short: cost - money) }
        money -= cost
        drivers[i].skill = min(3, drivers[i].skill + 1)
        drivers[i].raiseRequest = nil
        drivers[i].deliveriesUntilQuit = nil
        drivers[i].nextRaiseAt = nil
        return .promoted(stars: drivers[i].skill)
    }

    /// "Not now": they keep working as they are and ask again later.
    mutating func declineRaise(_ driverID: UUID, now: Date = Date()) {
        _ = updateDrivers(now: now)
        guard let i = drivers.firstIndex(where: { $0.id == driverID }), drivers[i].raiseRequest != nil else { return }
        drivers[i].raiseRequest = nil
        drivers[i].deliveriesUntilQuit = nil
        drivers[i].nextRaiseAt = drivers[i].jobsDone + Driver.patience
    }

    /// Counts the drivers' work since the last update: finished jobs pay into the bank.
    mutating func updateDrivers(now: Date = Date()) -> [DriverReport] {
        var reports: [DriverReport] = []
        var quitters: [UUID] = []
        for i in drivers.indices {
            let elapsed = min(Company.maxAwaySeconds, max(0, now.timeIntervalSince(drivers[i].lastUpdate)))
            drivers[i].lastUpdate = now
            guard drivers[i].truckID != nil, elapsed > 0 else { continue }
            var autoTows = 0
            // Auto tow: a driver already waiting for an answer gets their tow now.
            if drivers[i].brokeDownIn != nil, drivers[i].stuckUntil == nil, autoTow, money >= Driver.towCost {
                money -= Driver.towCost
                autoTows += 1
                drivers[i].brokeDownIn = nil
            }
            // Broken down: no work until a tow comes, or the wait is over.
            if drivers[i].brokeDownIn != nil {
                guard let until = drivers[i].stuckUntil, now >= until else { continue }
                drivers[i].brokeDownIn = nil
                drivers[i].stuckUntil = nil
                continue
            }
            let jobSeconds = drivers[i].minutesPerJob * 60
            let total = drivers[i].progress + elapsed
            var jobs = Int(total / jobSeconds)
            // Now and then a truck breaks down on the road: they call you on the radio.
            var breakdownTown: String?
            for n in 0..<jobs where driverBreakdowns {
                let idSeed = drivers[i].id.uuidString.utf8.reduce(UInt64(1_469_598_103)) { $0 &* 31 &+ UInt64($1) }
                // The time in the mix: the same delivery number after a tow rolls fresh.
                let when = UInt64(max(0, now.timeIntervalSince1970))
                var rng = SeededRandom(seed: idSeed &+ UInt64(drivers[i].jobsDone + n) &* 2_654_435_761 &+ when)
                if Double.random(in: 0...1, using: &rng) < Driver.breakdownChance {
                    // Auto tow: pay for it and keep going.
                    if autoTow && money >= Driver.towCost {
                        money -= Driver.towCost
                        autoTows += 1
                        continue
                    }
                    jobs = n
                    let towns = WorldMap.standard.towns
                    breakdownTown = towns.randomElement(using: &rng)?.name ?? "Millbrook"
                    break
                }
            }
            drivers[i].progress = breakdownTown == nil ? total - Double(jobs) * jobSeconds : 0
            if let town = breakdownTown {
                drivers[i].brokeDownIn = town
                if jobs == 0 {
                    var report = DriverReport(name: drivers[i].name, jobs: 0, earned: 0, brokeDownIn: town)
                    report.autoTows = autoTows
                    reports.append(report)
                    continue
                }
            }
            guard jobs > 0 else {
                if autoTows > 0 {
                    var report = DriverReport(name: drivers[i].name, jobs: 0, earned: 0)
                    report.autoTows = autoTows
                    reports.append(report)
                }
                continue
            }
            let pay = jobs * drivers[i].payPerJob
            drivers[i].jobsDone += jobs
            drivers[i].earned += pay
            money += pay
            totalEarned += pay
            var report = DriverReport(name: drivers[i].name, jobs: jobs, earned: pay, brokeDownIn: breakdownTown)
            report.autoTows = autoTows
            if drivers[i].raiseRequest != nil {
                // Still waiting for an answer: their patience runs out.
                let left = (drivers[i].deliveriesUntilQuit ?? Driver.patience) - jobs
                drivers[i].deliveriesUntilQuit = left
                if left <= 0 {
                    report.quit = true
                    quitters.append(drivers[i].id)
                }
            } else if let needed = Driver.deliveriesForRaise(skill: drivers[i].skill),
                      drivers[i].jobsDone >= max(needed, drivers[i].nextRaiseAt ?? 0) {
                // Experienced enough to move up a star: they ask for a raise.
                let cost = Driver.raiseCost(skill: drivers[i].skill)
                drivers[i].raiseRequest = cost
                drivers[i].deliveriesUntilQuit = Driver.patience
                report.askedForRaise = cost
            }
            reports.append(report)
        }
        drivers.removeAll { quitters.contains($0.id) }
        return reports
    }
}
