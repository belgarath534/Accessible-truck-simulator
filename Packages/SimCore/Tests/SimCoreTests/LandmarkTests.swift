import XCTest
@testable import SimCore

final class LandmarkTests: XCTestCase {
    func testEveryTownRoadHasASchool() {
        let map = WorldMap.standard
        for (i, edge) in map.edges.enumerated() {
            for forward in [true, false] {
                let e = DirectedEdge(index: i, forward: forward)
                let road = map.road(e)
                if map.node(map.to(e))?.isTown == true {
                    XCTAssertTrue(road.landmarks.contains { $0.kind == .school && $0.position > road.totalLength - townZoneLength },
                                  "\(edge.name) has no school")
                }
                for m in road.landmarks { XCTAssertTrue(m.position >= 0 && m.position <= road.totalLength) }
                XCTAssertEqual(road.landmarks.map(\.position), road.landmarks.map(\.position).sorted())
            }
        }
    }

    func testPassingALandmarkIsAnnouncedOnce() {
        var road = Road(segments: [.straight(3_000)], loops: false)
        road.landmarks = [Landmark(position: 800, name: "Lincoln Elementary School", kind: .school, side: .right)]
        let s = DrivingSession(road: road, seed: 1)
        _ = s.perform(.toggleEngine)
        for _ in 0..<180 { _ = s.step(dt: 1.0 / 60, input: .idle) }
        var seen = 0
        for _ in 0..<(60 * 90) {
            for e in s.step(dt: 1.0 / 60, input: DrivingInput(throttle: s.truck.speed < 15 ? 0.6 : 0)) {
                if case .passingLandmark = e { seen += 1 }
            }
        }
        XCTAssertGreaterThan(s.truck.position, 900)
        XCTAssertEqual(seen, 1)
        let text = Phrases(units: .imperial).passingLandmark(road.landmarks[0])
        XCTAssertEqual(text, "On your right: Lincoln Elementary School. School zone: watch for kids crossing.")
    }

    func testAroundMeHasTollsAndPlaces() {
        var road = Road(segments: [.straight(6_000)], loops: false)
        road.tollBooths = [2_000]
        road.landmarks = [Landmark(position: 1_000, name: "Clear Lake", kind: .lake, side: .left)]
        let s = DrivingSession(road: road, seed: 1)
        let text = Phrases(units: .imperial).surroundings(s.surroundings)
        XCTAssertTrue(text.contains("Toll booth in"), text)
        XCTAssertTrue(text.contains("Coming up on your left: Clear Lake"), text)
    }
}
