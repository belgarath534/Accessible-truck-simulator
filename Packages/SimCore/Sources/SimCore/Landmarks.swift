import Foundation

/// A place beside the road that the game points out as you drive past (1.5.1): schools, a college,
/// the hospital, parks, farms, a lake. Just for the feel of the world; they don't change the driving.
public struct Landmark: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case school, college, hospital, library, park, fireStation, church, farm, lake, diner, orchard, stadium
    }
    public var position: Double
    public var name: String
    public var kind: Kind
    public var side: Side

    public init(position: Double, name: String, kind: Kind, side: Side) {
        self.position = position
        self.name = name
        self.kind = kind
        self.side = side
    }

    /// Something to say about the place, if anything.
    public var note: String? {
        switch kind {
        case .school: return "School zone: watch for kids crossing."
        case .hospital: return "Keep it quiet past the hospital."
        case .fireStation: return "Fire trucks may pull out here."
        case .farm, .orchard: return "Watch for slow tractors."
        default: return nil
        }
    }
}

/// The places in and between the towns.
enum LandmarkCatalog {
    /// A stable number from a name, so each town always has the same places.
    static func seed(_ s: String) -> Int { s.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0x7fff_ffff } }

    /// Places inside a town's speed zone: always a school, then two more.
    static func town(_ name: String) -> [(String, Landmark.Kind)] {
        let n = seed(name)
        let school = ["Elementary School", "Middle School", "High School"][n % 3]
        let extras: [(String, Landmark.Kind)] = [
            ("\(name) Community College", .college), ("\(name) General Hospital", .hospital),
            ("\(name) Public Library", .library), ("\(name) City Park", .park),
            ("\(name) Fire Station", .fireStation), ("\(name) High School football stadium", .stadium),
            ("First Baptist Church", .church), ("State University, \(name) campus", .college),
        ]
        let a = extras[n % extras.count], b = extras[(n / 7 + 3) % extras.count]
        return [("\(name) \(school)", .school), a] + (b.0 == a.0 ? [] : [b])
    }

    static let country: [(String, Landmark.Kind)] = [
        ("a dairy farm, with cows by the fence", .farm), ("Miller's apple orchard", .orchard),
        ("a little white country church", .church), ("Clear Lake", .lake), ("a roadside diner", .diner),
        ("a horse farm", .farm), ("a pumpkin patch and farm stand", .farm), ("Pine Ridge State Park", .park),
    ]
}

extension WorldMap {
    /// Adds the places along a road as driven in one direction.
    func addLandmarks(to r: inout Road, from: MapNode?, to: MapNode?, edgeIndex: Int, style: RoadStyle) {
        var marks: [Landmark] = []
        let len = r.totalLength
        func busy(_ p: Double) -> Bool {
            (r.truckStops + r.tollBooths + r.weighStations).contains { abs($0 - p) < 400 }
        }
        // In each town at the ends of the road, spread through the town zone.
        if let from, from.isTown {
            for (i, place) in LandmarkCatalog.town(from.name).enumerated() {
                marks.append(Landmark(position: townZoneLength * (0.25 + 0.25 * Double(i)), name: place.0, kind: place.1,
                                      side: i % 2 == 0 ? .right : .left))
            }
        }
        if let to, to.isTown {
            for (i, place) in LandmarkCatalog.town(to.name).reversed().enumerated() {
                let p = len - townZoneLength + townZoneLength * (0.2 + 0.25 * Double(i))
                if p > 0 { marks.append(Landmark(position: p, name: place.0, kind: place.1, side: i % 2 == 0 ? .left : .right)) }
            }
        }
        // Country and mountain roads: a couple of places out in the open.
        if style != .interstate && len > townZoneLength * 2 + 2_000 {
            let n = LandmarkCatalog.seed((from?.name ?? "") + (to?.name ?? "")) + edgeIndex
            for (k, f) in [0.35, 0.7].enumerated() {
                var p = len * f
                if busy(p) { p += 600 }
                guard p > townZoneLength + 300, p < len - townZoneLength - 300, !busy(p) else { continue }
                let place = LandmarkCatalog.country[(n + k * 3) % LandmarkCatalog.country.count]
                marks.append(Landmark(position: p, name: place.0, kind: place.1, side: (n + k) % 2 == 0 ? .right : .left))
            }
        }
        r.landmarks = marks.sorted { $0.position < $1.position }
    }
}
