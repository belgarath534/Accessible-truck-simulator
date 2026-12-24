import XCTest
@testable import SimCore

final class EmergencyTurkishTests: XCTestCase {
    func testEmergencyCallsAreInTurkish() {
        let t = Translator()
        t.load(language: "tr", table: Translator.bundledTable("tr"))
        let p = Phrases(units: .metric)
        var rng = SeededRandom(seed: 11)
        for service in EmergencyCall.Service.allCases {
            for job in JobBoard.makeEmergencyBoard(using: &rng, from: "millbrook", service: service) {
                for english in [p.job(job), p.emergencyIntro(job), service.success, service.lateArrival] {
                    let out = t.translate(english)
                    XCTAssertNil(out.range(of: #"\b(the|you|your|and|to|is|of|with|for|a|call|pays|away)\b"#, options: [.regularExpression, .caseInsensitive]),
                                 "still English: \(out)")
                }
            }
        }
    }
}
