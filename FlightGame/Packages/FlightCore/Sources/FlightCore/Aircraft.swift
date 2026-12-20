import Foundation

/// A plane's numbers. Speeds in m/s.
public struct AircraftSpec: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    /// What it costs in the hangar. The trainer is the one you start with.
    public let price: Int
    /// Jobs pay this much more in a bigger plane: it carries more.
    public let payMultiplier: Double
    /// For the hangar: what it's like to fly.
    public let about: String
    /// Stall speed with flaps up.
    public let stallSpeed: Double
    /// Lift the nose off the runway from here.
    public let rotateSpeed: Double
    public let cruiseSpeed: Double
    /// Never exceed.
    public let maxSpeed: Double
    /// Forward acceleration at full throttle and no drag, m/s².
    public let thrust: Double
    public let idleRPM: Double
    public let maxRPM: Double

    /// A friendly single-engine trainer, like the ones real pilots learn on.
    public static let trainer = AircraftSpec(id: "trainer", name: "Bluebird trainer", price: 0, payMultiplier: 1,
                                             about: "The friendly single-engine plane you learned on. Forgiving and easy to land.",
                                             stallSpeed: 25, rotateSpeed: 28,
                                             cruiseSpeed: 55, maxSpeed: 82, thrust: 3.2,
                                             idleRPM: 700, maxRPM: 2_600)

    /// Slow, but it leaps off the runway and floats down gently: the easiest plane to land.
    public static let bush = AircraftSpec(id: "bush", name: "Wren bush plane", price: 6_000, payMultiplier: 1.15,
                                          about: "A rugged high-wing plane with big tires. Slower than the trainer, but it lifts off in a short run and lands at only about 54 knots, the gentlest landing of all. Jobs pay 15 percent more.",
                                          stallSpeed: 21, rotateSpeed: 23, cruiseSpeed: 48, maxSpeed: 72, thrust: 3.6,
                                          idleRPM: 750, maxRPM: 2_700)

    public static let sport = AircraftSpec(id: "sport", name: "Kestrel sport plane", price: 14_000, payMultiplier: 1.25,
                                           about: "A sleek, fast single-engine plane with a high-revving engine. Gets you there sooner, but lands faster, at about 69 knots. Jobs pay 25 percent more.",
                                           stallSpeed: 27, rotateSpeed: 30, cruiseSpeed: 68, maxSpeed: 95, thrust: 4.0,
                                           idleRPM: 800, maxRPM: 2_800)

    public static let twin = AircraftSpec(id: "twin", name: "Ranger twin", price: 28_000, payMultiplier: 1.5,
                                          about: "Two engines and six seats. Heavier and steady, it carries more, so jobs pay 50 percent more. Lands at about 72 knots.",
                                          stallSpeed: 28, rotateSpeed: 32, cruiseSpeed: 72, maxSpeed: 100, thrust: 3.8,
                                          idleRPM: 650, maxRPM: 2_500)

    public static let turboprop = AircraftSpec(id: "turboprop", name: "Skyline turboprop", price: 55_000, payMultiplier: 2,
                                               about: "A turbine engine with a deep, smooth hum. The fastest plane in the hangar, and every job pays double. Lands at about 77 knots, so it takes a steady hand.",
                                               stallSpeed: 30, rotateSpeed: 34, cruiseSpeed: 85, maxSpeed: 115, thrust: 4.4,
                                               idleRPM: 1_000, maxRPM: 2_200)

    /// Every plane, cheapest first.
    public static let all: [AircraftSpec] = [.trainer, .bush, .sport, .twin, .turboprop]
    public static func spec(_ id: String) -> AircraftSpec? { all.first { $0.id == id } }

    /// Landing speed with full flaps; about 65 knots in the trainer.
    public var approachSpeed: Double { stallSpeed(flaps: 2) * 1.55 }
    public var approachKnots: Int { Units.knots(approachSpeed) }

    /// Stall speed with flaps: each notch lowers it.
    public func stallSpeed(flaps: Int) -> Double { stallSpeed * [1.0, 0.92, 0.85][max(0, min(2, flaps))] }

    /// Drag constant so full throttle in level flight tops out a bit above cruise.
    var dragK: Double { thrust / pow(cruiseSpeed * 1.15, 2) }
}
