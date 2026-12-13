import Foundation

/// What a drive is for.
public enum TripGoal: Equatable, Sendable {
    /// Drive as long as you like; there's no destination.
    case freeDrive
    /// Drive `distance` metres and stop at the drop-off.
    case destination(name: String, distance: Double)

    public var name: String {
        switch self {
        case .freeDrive: return "Free Drive"
        case let .destination(name, _): return name
        }
    }

    public var distance: Double? {
        if case let .destination(_, d) = self { return d }
        return nil
    }

    /// One lap of a road, ending where it started.
    public static func practice(on road: Road) -> TripGoal {
        .destination(name: "Practice Drive", distance: road.totalLength)
    }
}

/// Running totals for the current drive.
public struct TripStats: Codable, Equatable, Sendable {
    /// Seconds since the truck first started moving.
    public var drivingTime: Double = 0
    public var distance: Double = 0
    public var crashes = 0
    public var topSpeed: Double = 0
    public var tooFastWarnings = 0
    public var fuelUsedLiters: Double = 0
    /// Money spent during the drive: fuel at truck stops and tows.
    public var fuelBoughtLiters: Double = 0
    public var fuelCost: Int = 0
    public var tows: Int = 0
    /// Naps taken at truck stops (nil in old saves).
    public var naps: Int?
    public var towCost: Int = 0
    public var tickets: Int = 0
    public var ticketCost: Int = 0
    public var tollCost: Int = 0
    public var deerScared: Int = 0
    /// Unsafe load fines paid at weigh stations, dollars. (Skipping a station is a ticket, in `ticketCost`.)
    public var weighStationFines: Int = 0
    /// The drive was in Turbo Mode.
    public var turbo = false
    // Special cargo
    public var livestockScares = 0
    public var oversizeWarnings = 0
    public var hazmatSpilled = false
    /// A tow call's car was hooked up and brought in.
    public var towCompleted = false
    /// Roadside repairs (tire changes), dollars.
    public var repairCost = 0
    /// Taxi: times the passenger complained (1.5).
    public var passengerComplaints = 0
    /// Free Drive: quick deliveries taken from the dispatcher, and what they paid (1.5).
    public var dispatchJobs = 0
    public var dispatchPay = 0
    /// Food and drinks bought inside truck stops, dollars (1.5).
    public var storeCost = 0

    public init() {}

    enum CodingKeys: String, CodingKey {
        case drivingTime, distance, crashes, topSpeed, tooFastWarnings, fuelUsedLiters, fuelBoughtLiters, fuelCost
        case tows, towCost, tickets, ticketCost, tollCost, deerScared, weighStationFines, turbo
        case livestockScares, oversizeWarnings, hazmatSpilled, repairCost, towCompleted, passengerComplaints
        case dispatchJobs, dispatchPay, storeCost
    }

    /// Saved drives from before tolls existed load fine.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        drivingTime = try c.decode(Double.self, forKey: .drivingTime)
        distance = try c.decode(Double.self, forKey: .distance)
        crashes = try c.decode(Int.self, forKey: .crashes)
        topSpeed = try c.decode(Double.self, forKey: .topSpeed)
        tooFastWarnings = try c.decode(Int.self, forKey: .tooFastWarnings)
        fuelUsedLiters = try c.decode(Double.self, forKey: .fuelUsedLiters)
        fuelBoughtLiters = try c.decode(Double.self, forKey: .fuelBoughtLiters)
        fuelCost = try c.decode(Int.self, forKey: .fuelCost)
        tows = try c.decode(Int.self, forKey: .tows)
        towCost = try c.decode(Int.self, forKey: .towCost)
        tickets = try c.decode(Int.self, forKey: .tickets)
        ticketCost = try c.decode(Int.self, forKey: .ticketCost)
        tollCost = try c.decodeIfPresent(Int.self, forKey: .tollCost) ?? 0
        deerScared = try c.decodeIfPresent(Int.self, forKey: .deerScared) ?? 0
        weighStationFines = try c.decodeIfPresent(Int.self, forKey: .weighStationFines) ?? 0
        turbo = try c.decodeIfPresent(Bool.self, forKey: .turbo) ?? false
        livestockScares = try c.decodeIfPresent(Int.self, forKey: .livestockScares) ?? 0
        oversizeWarnings = try c.decodeIfPresent(Int.self, forKey: .oversizeWarnings) ?? 0
        hazmatSpilled = try c.decodeIfPresent(Bool.self, forKey: .hazmatSpilled) ?? false
        repairCost = try c.decodeIfPresent(Int.self, forKey: .repairCost) ?? 0
        towCompleted = try c.decodeIfPresent(Bool.self, forKey: .towCompleted) ?? false
        passengerComplaints = try c.decodeIfPresent(Int.self, forKey: .passengerComplaints) ?? 0
        dispatchJobs = try c.decodeIfPresent(Int.self, forKey: .dispatchJobs) ?? 0
        dispatchPay = try c.decodeIfPresent(Int.self, forKey: .dispatchPay) ?? 0
        storeCost = try c.decodeIfPresent(Int.self, forKey: .storeCost) ?? 0
    }

    public var averageSpeed: Double { drivingTime > 0 ? distance / drivingTime : 0 }
}

/// The result of a finished trip.
public struct TripSummary: Equatable, Sendable {
    public var goalName: String
    public var stats: TripStats
    /// Metres between where the truck stopped and the drop-off; positive means it stopped past it.
    public var stopError: Double
    /// How the trailer went into the loading dock (nil: no docking).
    public var dockRating: DockRating?

    public init(goalName: String, stats: TripStats, stopError: Double) {
        self.goalName = goalName
        self.stats = stats
        self.stopError = stopError
    }

    public enum StopRating: String, Sendable { case perfect, good, overshot }

    public var stopRating: StopRating {
        if abs(stopError) <= 15 { return .perfect }
        if stopError <= DrivingSession.arrivalTolerance { return .good }
        return .overshot
    }
}
