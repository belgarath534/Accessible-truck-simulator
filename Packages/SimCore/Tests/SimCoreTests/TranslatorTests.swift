import XCTest
@testable import SimCore

final class TranslatorTests: XCTestCase {
    private func turkish() -> Translator {
        let t = Translator()
        t.use("tr")
        return t
    }

    func testEnglishIsUnchanged() {
        let t = Translator()
        XCTAssertEqual(t.translate("Engine running."), "Engine running.")
        t.use("en")
        XCTAssertFalse(t.isTranslating)
        XCTAssertEqual(t.translate("Engine running."), "Engine running.")
    }

    func testTurkishTableLoads() {
        let t = turkish()
        XCTAssertTrue(t.isTranslating)
        XCTAssertEqual(t.voiceLanguage, "tr-TR")
        XCTAssertGreaterThan(Translator.bundledTable("tr").count, 1_000)
        XCTAssertEqual(t.translate("Engine running."), "Motor çalışıyor.")
        XCTAssertEqual(t.translate("Settings"), "Ayarlar")
    }

    func testBlanksAreFilledAndTranslated() {
        let t = turkish()
        XCTAssertEqual(t.translate("Gear 3"), "Vites 3")
        // The unit in the blank is translated too, and the number is written the Turkish way.
        XCTAssertEqual(t.translate("Truck stop in 1.5 kilometers."), "Mola yeri 1,5 kilometre sonra.")
        XCTAssertEqual(t.translate("Bank: $1,250"), "Banka: 1250 dolar")
    }

    func testSentencesAreTranslatedOneByOne() {
        let t = turkish()
        XCTAssertEqual(t.translate("Engine running. Shift up!"), "Motor çalışıyor. Vites büyüt!")
        // Unknown sentences stay in English without breaking the rest.
        XCTAssertEqual(t.translate("Engine running. Zorp blat."), "Motor çalışıyor. Zorp blat.")
    }

    func testTablesBlanksMatch() {
        for (en, tr) in Translator.bundledTable("tr") {
            let re = try! NSRegularExpression(pattern: #"\{\d+\}"#)
            let blanks = { (s: String) in
                Set(re.matches(in: s, range: NSRange(location: 0, length: (s as NSString).length))
                    .map { (s as NSString).substring(with: $0.range) })
            }
            XCTAssertTrue(blanks(tr).isSubset(of: blanks(en)), "\(en) → \(tr)")
        }
    }

    /// Runs the most common driving phrases through Turkish and lists any sentence left in English.
    func testDrivingPhrasesAreTurkish() {
        let t = turkish()
        var lines: [String] = []
        for units in UnitSystem.allCases {
            let p = Phrases(units: units)
            for sev in [500.0, 200.0, 900.0] {
                for dir in [Side.left, .right] {
                    let c = UpcomingCurve(segmentIndex: 0, direction: dir, radius: sev, severity: CurveSeverity(radius: sev),
                                          distance: 350, advisorySpeed: 15)
                    lines.append(p.curve(c))
                    lines.append(p.roadAhead(c, remaining: 4_200, timeLeft: 300, truckStop: 2_000))
                }
            }
            lines += [p.roadAhead(nil), p.destinationAhead(300), p.atDestination, p.truckStopAhead(1_200),
                      p.pulledIntoTruckStop, p.atTruckStop, p.missedTruckStop(tooFast: true), p.refuelStarted,
                      p.refueled(liters: 300, cost: 420), p.leftTruckStop, p.deerAhead(150), p.deerGone(scared: true),
                      p.enteredConstruction(speedLimit: 14), p.leftConstruction(speedLimit: 22), p.tollBoothAhead(900),
                      p.tollBoothCountdown(250, tooFast: true), p.tollBoothCountdown(100, tooFast: false), p.tollPaid(5),
                      p.ranToll(150), p.weighStationAhead(800), p.blowout(.left), p.hillAhead(grade: 0.07, length: 2_000),
                      p.brakesHot, p.runawayRampAhead(600), p.changedLane(toLeft: true, oncoming: true),
                      p.wrongSideOfRoad, p.vehicleAhead(distance: 200, speed: 15, kind: .pickup), p.tooClose,
                      p.policeChase(speed: 30, limit: 22), p.speedingTicket(speed: 30, limit: 22, fine: 300),
                      p.policePursuit(900), p.pursuitFine(1_050), p.fledPolice(1_200), p.lostPolice,
                      p.fourWheelDrive(true), p.fourWheelDrive(false), p.noFourWheelDrive,
                      p.onShoulder(.right), p.enteredTown("Ridgeport", speedLimit: 14), p.leftTown("Ridgeport", speedLimit: 22),
                      p.duration(75), p.duration(3_700), p.timeLeft(90)]
            let s = DrivingSession()
            _ = s.perform(.toggleEngine)
            lines.append(p.dashboard(s.dashboard))
            for cargo in Cargo.catalog.prefix(6) {
                let job = DeliveryJob(cargo: cargo, distance: 12_000, pay: 1_250, timeLimit: 1_200)
                lines += [p.job(job), p.jobIntro(job)]
            }
            lines += TruckSpec.catalog.prefix(4).map { p.truck($0) }
            var st = TripStats()
            st.distance = 12_000; st.drivingTime = 700; st.crashes = 1; st.topSpeed = 25
            lines.append(p.tripResults(st))
        }
        var missing: [String] = []
        if ProcessInfo.processInfo.environment["SHOW_TR"] != nil { for line in lines { print(line, "\n  →", t.translate(line)) } }
        for line in lines {
            let out = t.translate(line)
            for sentence in Translator.sentences(out) where sentence == Translator.normalize(sentence) {
                let english = Translator.sentences(line).contains(sentence)
                if english && sentence.range(of: #"[a-z]{3,}"#, options: .regularExpression) != nil { missing.append(sentence) }
            }
        }
        if !missing.isEmpty { print("UNTRANSLATED:\n" + Set(missing).sorted().joined(separator: "\n")) }
        XCTAssertLessThan(Set(missing).count, 5, "untranslated: \(Set(missing).sorted())")
    }
}
