import XCTest
@testable import SimCore

final class PaintShopTests: XCTestCase {
    func testPaintAndDesign() throws {
        var c = CareerState()
        c.money = 4_000
        let t = TruckSpec.starter
        XCTAssertEqual(c.paint(of: t).description, "factory paint")
        XCTAssertEqual(c.paint(t, color: .red), .bought)
        XCTAssertEqual(c.money, 3_600)
        XCTAssertEqual(c.paint(t, color: .red), .alreadyOwned)
        XCTAssertEqual(c.paint(t, design: .flames), .bought)
        XCTAssertEqual(c.paint(of: t).description, "red with flames")
        XCTAssertEqual(c.paint(t, design: .chrome), .bought)
        XCTAssertEqual(c.paint(t, color: .gold), .notEnoughMoney(short: 1_500 - c.money))
        XCTAssertEqual(c.paint(t, color: .factory), .bought)
        XCTAssertEqual(c.paint(of: t).description, "factory paint with chrome trim")
        XCTAssertEqual(c.paint(of: .pickup), PaintJob())
        // Saved and loaded.
        let loaded = try JSONDecoder().decode(CareerState.self, from: JSONEncoder().encode(c))
        XCTAssertEqual(loaded.paint(of: t), c.paint(of: t))
    }
}
