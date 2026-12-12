import SwiftUI
import UIKit
import XCTest
@testable import ProbeApp

final class ProbeTests: XCTestCase {
    func spin(_ seconds: Double = 0.6) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    func testReadsAndPressesSwiftUIControlsWithVoiceOverOff() throws {
        print("VoiceOver running: \(UIAccessibility.isVoiceOverRunning)")
        let model = ProbeModel()
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UIHostingController(rootView: ProbeMenu(model: model))
        window.makeKeyAndVisible()
        spin(1.5)

        var items = AXCollector.items(in: window)
        print("PROBE found \(items.count) items:")
        for it in items { print("PROBE  - \(it.spoken)   [\(it.frame.integral)]") }
        let labels = items.map(\.label)
        XCTAssertTrue(labels.contains("Main Menu"), "title")
        XCTAssertTrue(labels.contains("Job Board"))
        XCTAssertTrue(labels.contains("Turbo Mode"))
        XCTAssertTrue(labels.contains { $0.hasPrefix("Players") })
        XCTAssertTrue(labels.contains("Settings"))

        // Press a button.
        let job = try XCTUnwrap(items.first { $0.label == "Job Board" })
        XCTAssertTrue(job.element.accessibilityActivate(), "activate returned false")
        spin()
        XCTAssertEqual(model.pressed, ["Job Board"])

        // Flip the switch.
        let turbo = try XCTUnwrap(items.first { $0.label == "Turbo Mode" })
        print("PROBE turbo value before: \(turbo.value), traits \(turbo.traits.rawValue)")
        _ = turbo.element.accessibilityActivate()
        spin()
        XCTAssertTrue(model.turbo, "toggle didn't flip")

        // Step the stepper up.
        items = AXCollector.items(in: window)
        let stepper = try XCTUnwrap(items.first { $0.label.hasPrefix("Players") })
        print("PROBE stepper: \(stepper.spoken)")
        stepper.element.accessibilityIncrement()
        spin()
        XCTAssertEqual(model.players, 3, "increment didn't work")

        // Open the link, then see the new screen.
        items = AXCollector.items(in: window)
        let settings = try XCTUnwrap(items.first { $0.label == "Settings" })
        _ = settings.element.accessibilityActivate()
        spin(1.2)
        items = AXCollector.items(in: window)
        print("PROBE after Settings: \(items.map(\.spoken))")
        XCTAssertTrue(items.contains { $0.label == "Settings screen" }, "didn't navigate")

        // Back: the escape action, like VoiceOver's two-finger scrub.
        var escaped = false
        for it in items where !escaped { escaped = it.element.accessibilityPerformEscape() }
        if !escaped, let nav = findNav(window.rootViewController) { nav.popViewController(animated: false); escaped = true }
        spin(1.2)
        items = AXCollector.items(in: window)
        print("PROBE after back (escaped \(escaped)): \(items.prefix(6).map(\.spoken))")
        XCTAssertTrue(items.contains { $0.label == "Job Board" }, "didn't go back")

        // Lazy list: rows far down aren't there until scrolled.
        print("PROBE last row present: \(items.contains { $0.label == "Item 39" })")
    }

    func findNav(_ vc: UIViewController?) -> UINavigationController? {
        guard let vc else { return nil }
        if let nav = vc as? UINavigationController { return nav }
        for child in vc.children { if let n = findNav(child) { return n } }
        return findNav(vc.presentedViewController)
    }
}
