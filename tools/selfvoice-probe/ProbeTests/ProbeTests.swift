import SwiftUI
import UIKit
import XCTest
@testable import ProbeApp

/// With VoiceOver off (as in the simulator), the self-voiced controls register themselves and can be pressed.
final class ProbeTests: XCTestCase {
    func spin(_ seconds: Double = 0.6) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    func testSelfVoicedControlsWithVoiceOverOff() throws {
        print("VoiceOver running: \(UIAccessibility.isVoiceOverRunning)")
        let model = ProbeModel()
        // On the app's own screen (a window with no scene is never drawn, so a list never makes its rows).
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first, "no scene")
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: ProbeMenu(model: model))
        window.makeKeyAndVisible()
        spin(1.5)
        window.layoutIfNeeded()
        spin(0.5)

        func items() -> [AXItem] { SVRegistry.shared.items() }
        var list = items()
        print("PROBE registry: \(SVRegistry.shared.dump())")
        print("PROBE screen \(SVRegistry.shared.top?.name ?? "none"), \(list.count) items:")
        for it in list.prefix(12) { print("PROBE  - \(it.spoken)   [\(it.frame.integral)]") }
        XCTAssertEqual(SVRegistry.shared.top?.name, "Main menu")
        XCTAssertEqual(list.first?.label, "Bank balance: $1,250", "reading order starts at the top")
        let labels = list.map(\.label)
        for want in ["Job Board", "Turbo Mode", "Speed units", "Settings", "Ask"] { XCTAssertTrue(labels.contains(want), want) }

        // Press a button.
        let job = try XCTUnwrap(list.first { $0.label == "Job Board" })
        XCTAssertEqual(job.spoken, "Job Board, button")
        XCTAssertTrue(job.element.accessibilityActivate())
        spin()
        XCTAssertEqual(model.pressed, ["Job Board"])

        // Flip the switch, and it says its new value.
        let turbo = try XCTUnwrap(items().first { $0.label == "Turbo Mode" })
        XCTAssertEqual(turbo.spoken, "Turbo Mode, off, switch button")
        _ = turbo.element.accessibilityActivate()
        spin()
        XCTAssertTrue(model.turbo)
        XCTAssertEqual(items().first { $0.label == "Turbo Mode" }?.value, "on")

        // Picker: swipe up for the next choice.
        let units = try XCTUnwrap(items().first { $0.label == "Speed units" })
        units.element.accessibilityIncrement()
        spin()
        XCTAssertEqual(model.units, 1)
        XCTAssertEqual(items().first { $0.label == "Speed units" }?.value, "Kilometers per hour")

        // Open the link: the new screen takes over.
        _ = try XCTUnwrap(items().first { $0.label == "Settings" }).element.accessibilityActivate()
        spin(1.2)
        list = items()
        print("PROBE after Settings: \(SVRegistry.shared.top?.name ?? "none") \(list.map(\.spoken))")
        XCTAssertEqual(SVRegistry.shared.top?.name, "Settings")
        XCTAssertEqual(list.map(\.label), ["Settings screen"])

        // Back, the way the self-voice does it: pop the navigation controller.
        let nav = try XCTUnwrap(findNav(window.rootViewController))
        nav.popViewController(animated: false)
        spin(1.2)
        print("PROBE after back: \(SVRegistry.shared.top?.name ?? "none"), path \(model.path.count)")
        XCTAssertEqual(SVRegistry.shared.top?.name, "Main menu")
        XCTAssertTrue(model.path.isEmpty)

        // An alert: read from UIKit, and its button pressed.
        _ = try XCTUnwrap(items().first { $0.label == "Ask" }).element.accessibilityActivate()
        spin(1.2)
        let alert = try XCTUnwrap(window.rootViewController?.presentedViewController as? UIAlertController, "no alert")
        let alertItems = SVAlerts.items(alert)
        print("PROBE alert: \(alertItems.map(\.spoken))")
        XCTAssertEqual(alertItems.map(\.label), ["Start a new drive?", "Your saved drive will be lost.", "Start New Drive", "Keep"])
        _ = alertItems[2].element.accessibilityActivate()
        spin(1.5)
        XCTAssertEqual(model.pressed.last, "New", "alert button didn't run")
        XCTAssertFalse(model.asking, "alert didn't close")

        // Far rows of a long list come in as it scrolls.
        print("PROBE last row registered: \(items().contains { $0.label == "Item 39" })")
    }

    func findNav(_ vc: UIViewController?) -> UINavigationController? {
        guard let vc else { return nil }
        if let nav = vc as? UINavigationController { return nav }
        for child in vc.children { if let n = findNav(child) { return n } }
        return nil
    }
}
