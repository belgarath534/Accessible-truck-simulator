import XCTest
@testable import SimCore

final class SpeechTextTests: XCTestCase {
    func testNumbersMoneyAndUnitsAreSaidInWords() {
        XCTAssertEqual(SpeechText.spellNumbers("Gear 3."), "Gear three.")
        XCTAssertEqual(SpeechText.spellNumbers("You earned $3,082."), "You earned three thousand eighty two dollars.")
        XCTAssertEqual(SpeechText.spellNumbers("Fuel -$50."), "Fuel minus fifty dollars.")
        XCTAssertEqual(SpeechText.spellNumbers("Speed 88 km/h."), "Speed eighty eight kilometers per hour.")
        XCTAssertEqual(SpeechText.spellNumbers("Top speed 140 mph!"), "Top speed one hundred forty miles per hour!")
        XCTAssertEqual(SpeechText.spellNumbers("40% fuel, the 2nd stop, 1.5 miles"),
                       "forty percent fuel, the second stop, one point five miles")
        XCTAssertEqual(SpeechText.spellNumbers("Floors 21-29"), "Floors twenty one to twenty nine")
        XCTAssertEqual(SpeechText.spellNumbers("Interstate 40, 12 km"), "Interstate forty, twelve kilometers")
    }

    func testEveryGameMoneyPhraseIsSpelledOut() {
        // The game writes money with Phrases.money; whatever it writes must come out in words.
        for amount in [0, 7, 95, 1_250, 60_000, -300] {
            let spoken = SpeechText.spellNumbers("Pay: \(Phrases.money(amount)).")
            XCTAssertFalse(spoken.contains("$"), spoken)
            XCTAssertFalse(spoken.contains { $0.isNumber }, spoken)
        }
    }
}
