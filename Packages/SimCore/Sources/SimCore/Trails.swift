import Foundation

/// 1.5: off-road trails for the four-wheeler. A dirt loop with tight turns, climbs and bumps. Finish under the
/// target time for the full prize; your best time on each trail is kept.
public struct Trail: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let summary: String
    /// Finish within this many seconds for the full prize.
    public let targetTime: Double
    public let prize: Int
    public let road: Road

    public static func == (a: Trail, b: Trail) -> Bool { a.id == b.id }

    public var goal: TripGoal { .destination(name: name, distance: road.totalLength) }

    /// Slower than a highway: the trail's speed limit, m/s (50 km/h).
    public static let speedLimit = 50 / 3.6

    static func make(_ id: String, _ name: String, _ summary: String, target: Double, prize: Int,
                     segments: [RoadSegment], hills: [(Double, Double, Double)]) -> Trail {
        var road = Road(segments: segments, loops: true, speedLimit: speedLimit)
        road.dirt = true
        road.laneWidth = 3.0
        road.transitionLength = 15
        road.hills = hills.map { Hill(start: $0.0, end: $0.1, grade: $0.2) }
        return Trail(id: id, name: name, summary: summary, targetTime: target, prize: prize, road: road)
    }

    public static let all: [Trail] = [
        make("pine_ridge", "Pine Ridge Trail",
             "An easy loop through the pines. Gentle turns and one short climb. About 3 kilometers.",
             target: 300, prize: 250,
             segments: [.straight(300), .right(radius: 120, length: 150), .straight(250), .left(radius: 90, length: 140),
                        .straight(400), .right(radius: 150, length: 200), .straight(350), .left(radius: 110, length: 160),
                        .straight(300), .right(radius: 80, length: 130), .straight(420)],
             hills: [(700, 1_000, 0.06), (1_000, 1_250, -0.06)]),
        make("muddy_creek", "Muddy Creek Run",
             "Down to the creek and back up. Tighter turns, a steep drop and a long climb. About 4 kilometers.",
             target: 420, prize: 400,
             segments: [.straight(250), .left(radius: 70, length: 120), .straight(200), .right(radius: 60, length: 110),
                        .straight(500), .left(radius: 100, length: 180), .straight(300), .right(radius: 50, length: 100),
                        .straight(450), .left(radius: 80, length: 140), .straight(350), .right(radius: 120, length: 220),
                        .straight(400), .left(radius: 60, length: 110), .straight(370)],
             hills: [(600, 1_000, -0.09), (1_700, 2_300, 0.08)]),
        make("rattlesnake", "Rattlesnake Ridge",
             "The hard one: hairpins along the ridge, big bumps and steep grades. About 5 kilometers.",
             target: 540, prize: 650,
             segments: [.straight(300), .right(radius: 40, length: 90), .straight(250), .left(radius: 35, length: 85),
                        .straight(400), .right(radius: 70, length: 140), .straight(300), .left(radius: 45, length: 100),
                        .straight(500), .right(radius: 30, length: 80), .straight(350), .left(radius: 90, length: 170),
                        .straight(450), .right(radius: 40, length: 95), .straight(300), .left(radius: 55, length: 120),
                        .straight(470)],
             hills: [(500, 900, 0.1), (900, 1_200, -0.08), (2_400, 3_000, 0.09), (3_600, 4_100, -0.1)]),
    ]

    public static func withID(_ id: String) -> Trail? { all.first { $0.id == id } }

    /// The prize: all of it under the target time, half otherwise, less repairs for crashes.
    public func payout(_ stats: TripStats) -> Payout {
        let fast = stats.drivingTime <= targetTime
        var lines = [Payout.Line(label: fast ? "\(name), under the target time" : "\(name), finished", amount: fast ? prize : prize / 2)]
        if stats.crashes > 0 {
            lines.append(.init(label: "Repairs for \(stats.crashes) crash\(stats.crashes == 1 ? "" : "es")",
                               amount: -min(lines[0].amount, Payout.repairCost * stats.crashes)))
        }
        return Payout(lines: lines + Payout.expenses(stats))
    }
}

public extension CareerState {
    /// Records a finished trail. Returns what to say about the time.
    @discardableResult
    mutating func recordTrail(_ trail: Trail, time: Double) -> String {
        let clock = Duel.clock(time)
        if let best = trailBest[trail.id] {
            if time < best {
                trailBest[trail.id] = time
                return "New best time on \(trail.name): \(clock), \(Duel.clock(best - time)) faster than before."
            }
            return "Your time: \(clock). Your best is \(Duel.clock(best))."
        }
        trailBest[trail.id] = time
        return "Your first time on \(trail.name): \(clock). Try to beat it!"
    }
}
