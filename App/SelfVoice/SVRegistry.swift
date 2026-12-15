import SwiftUI
import SimCore
import UIKit

// Self-voiced menus, built in.
//
// With VoiceOver off, SwiftUI never builds its accessibility tree, so there's nothing for the self-voice to
// read (the simulator probe found zero items). Instead each screen and control says what it is with a small
// modifier: `.svScreen("Settings")` on the screen, then `.svButton`, `.svToggle`, `.svPicker`, `.svText`...
// on what's in it. They register with SVRegistry, which the self-voice reads. VoiceOver is untouched:
// these modifiers only add a hint to what VoiceOver already reads.

/// One registered control. Also works as an accessibility element, so the self-voice presses it the same
/// way it would press a VoiceOver element.
final class SVElement: NSObject {
    var label = ""
    var value = ""
    var hint = ""
    var role: String?
    var svTraits: UIAccessibilityTraits = []
    /// In window points.
    var frameInWindow: CGRect = .zero
    var onActivate: (() -> Void)?
    var onIncrement: (() -> Void)?
    var onDecrement: (() -> Void)?

    override func accessibilityActivate() -> Bool {
        guard let onActivate else { return false }
        onActivate()
        return true
    }
    override func accessibilityIncrement() { onIncrement?() }
    override func accessibilityDecrement() { onDecrement?() }

    var item: AXItem {
        AXItem(element: self, label: label, value: value, hint: hint, traits: svTraits, frame: frameInWindow, customRole: role)
    }
}

/// What's registered, screen by screen. The screen that appeared last (and is still showing) is the one read.
final class SVRegistry {
    static let shared = SVRegistry()

    private struct Screen { let id: UUID; let name: String }
    private var screens: [Screen] = []
    private var elements: [ObjectIdentifier: (element: SVElement, screen: UUID?)] = [:]

    func pushScreen(_ id: UUID, name: String) {
        screens.removeAll { $0.id == id }
        screens.append(Screen(id: id, name: name))
    }

    func popScreen(_ id: UUID) {
        screens.removeAll { $0.id == id }
    }

    func add(_ e: SVElement, screen: UUID?) { elements[ObjectIdentifier(e)] = (e, screen) }
    func remove(_ e: SVElement) { elements[ObjectIdentifier(e)] = nil }

    /// The showing screen: its id and name. Nil when no self-voiced screen is up.
    var top: (id: UUID, name: String)? { screens.last.map { ($0.id, $0.name) } }

    /// Everything registered, for the simulator test's log.
    func dump() -> String {
        let names = screens.map { "\($0.name)=\($0.id.uuidString.prefix(4))" }.joined(separator: ",")
        let els = elements.values.map { "\($0.element.label.prefix(20))@\($0.screen?.uuidString.prefix(4) ?? "nil") \($0.element.frameInWindow.integral)" }
        return "screens [\(names)] elements \(els.count): " + els.prefix(12).joined(separator: "; ")
    }

    /// The top screen's controls in reading order: top to bottom, then left to right on the same line.
    func items() -> [AXItem] {
        guard let top = screens.last else { return [] }
        let mine = elements.values.filter { $0.screen == top.id && $0.element.frameInWindow != .zero }.map(\.element)
        return mine.sorted { a, b in
            let fa = a.frameInWindow, fb = b.frameInWindow
            if abs(fa.midY - fb.midY) > 6 { return fa.midY < fb.midY }
            return fa.minX < fb.minX
        }.map(\.item)
    }
}

// MARK: SwiftUI modifiers

private struct SVScreenKey: EnvironmentKey { static let defaultValue: UUID? = nil }
extension EnvironmentValues {
    var svScreen: UUID? {
        get { self[SVScreenKey.self] }
        set { self[SVScreenKey.self] = newValue }
    }
}

/// Marks a whole screen: its name is said when it opens, and only its controls are read while it's on top.
private struct SVScreenModifier: ViewModifier {
    let name: String
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .environment(\.svScreen, id)
            .onAppear { SVRegistry.shared.pushScreen(id, name: tr(name)) }
            .onDisappear { SVRegistry.shared.popScreen(id) }
    }
}

/// Registers one control or line of text, and keeps its place on screen up to date.
struct SVItemModifier: ViewModifier {
    let label: String
    let value: String
    let hint: String
    let role: String?
    let traits: UIAccessibilityTraits
    let activate: (() -> Void)?
    let increment: (() -> Void)?
    let decrement: (() -> Void)?
    @Environment(\.svScreen) private var screen
    @Environment(\.isEnabled) private var isEnabled
    @State private var element = SVElement()

    func body(content: Content) -> some View {
        let e = element
        // Read in the player's language (1.5.1: Turkish).
        e.label = tr(label)
        e.value = tr(value)
        e.hint = tr(hint)
        let role = role.map { tr($0) }
        e.role = isEnabled ? role : (role.map { $0 + tr(", dimmed") } ?? tr("dimmed"))
        e.svTraits = traits
        e.onActivate = isEnabled ? activate : nil
        e.onIncrement = isEnabled ? increment : nil
        e.onDecrement = isEnabled ? decrement : nil
        let screen = screen
        return content
            .accessibilityHint(tr(hint))
            // Called with the first frame too, and again whenever it moves (scrolling).
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { e.frameInWindow = $0 }
            .onAppear { SVRegistry.shared.add(e, screen: screen) }
            .onDisappear { SVRegistry.shared.remove(e) }
    }
}

extension View {
    /// The whole screen, named the way it's announced: "Settings".
    func svScreen(_ name: String) -> some View { modifier(SVScreenModifier(name: name)) }

    /// A button. `action` is what pressing it does (the same as the button's own action).
    func svButton(_ label: String, hint: String = "", action: @escaping () -> Void) -> some View {
        modifier(SVItemModifier(label: label, value: "", hint: hint, role: "button", traits: .button,
                                activate: action, increment: nil, decrement: nil))
    }

    /// A link to another screen: `open` goes there.
    func svLink(_ label: String, hint: String = "", open: @escaping () -> Void) -> some View {
        modifier(SVItemModifier(label: label, value: "", hint: hint, role: "button", traits: .button,
                                activate: open, increment: nil, decrement: nil))
    }

    /// A switch: double tap flips it.
    func svToggle(_ label: String, isOn: Binding<Bool>, hint: String = "") -> some View {
        modifier(SVItemModifier(label: label, value: isOn.wrappedValue ? "on" : "off", hint: hint, role: "switch button",
                                traits: .button, activate: { isOn.wrappedValue.toggle() }, increment: nil, decrement: nil))
    }

    /// A choice from a list (a picker): swipe up or down to change it, double tap for the next one.
    func svPicker<T: Hashable>(_ label: String, selection: Binding<T>, options: [(T, String)], hint: String = "") -> some View {
        let index = options.firstIndex { $0.0 == selection.wrappedValue } ?? 0
        let current = options.isEmpty ? "" : options[index].1
        func go(_ step: Int) {
            guard !options.isEmpty else { return }
            let next = min(options.count - 1, max(0, index + step))
            if next == index { UINotificationFeedbackGenerator().notificationOccurred(.warning); return }
            selection.wrappedValue = options[next].0
        }
        return modifier(SVItemModifier(label: label, value: current, hint: hint, role: "adjustable",
                                       traits: .adjustable,
                                       activate: { if !options.isEmpty { selection.wrappedValue = options[(index + 1) % options.count].0 } },
                                       increment: { go(1) }, decrement: { go(-1) }))
    }

    /// A number you step up and down (a slider or stepper).
    func svAdjustable(_ label: String, value: String, hint: String = "", up: @escaping () -> Void, down: @escaping () -> Void) -> some View {
        modifier(SVItemModifier(label: label, value: value, hint: hint, role: "adjustable", traits: .adjustable,
                                activate: nil, increment: up, decrement: down))
    }

    /// A line of text that's read but does nothing.
    func svText(_ text: String) -> some View {
        modifier(SVItemModifier(label: text, value: "", hint: "", role: nil, traits: .staticText,
                                activate: nil, increment: nil, decrement: nil))
    }

    /// A heading.
    func svHeader(_ text: String) -> some View {
        modifier(SVItemModifier(label: text, value: "", hint: "", role: "heading", traits: .header,
                                activate: nil, increment: nil, decrement: nil))
    }
}

// MARK: Alerts

/// SwiftUI alerts are UIKit alert controllers: read their title, message and buttons straight from them.
enum SVAlerts {
    static func items(_ alert: UIAlertController) -> [AXItem] {
        var out: [AXItem] = []
        func text(_ s: String?, header: Bool) {
            guard let s, !s.isEmpty else { return }
            let e = SVElement()
            e.label = s
            e.role = header ? "alert" : nil
            e.svTraits = header ? .header : .staticText
            out.append(e.item)
        }
        text(alert.title, header: true)
        text(alert.message, header: false)
        for action in alert.actions {
            let e = SVElement()
            e.label = action.title ?? "OK"
            e.role = "button"
            e.svTraits = .button
            e.onActivate = { [weak alert] in press(action, in: alert) }
            out.append(e.item)
        }
        return out
    }

    /// Presses an alert button the way a tap would: closes the alert, then runs what the button does.
    static func press(_ action: UIAlertAction, in alert: UIAlertController?) {
        typealias Handler = @convention(block) (UIAlertAction) -> Void
        var handler: Handler?
        if action.responds(to: NSSelectorFromString("handler")), let block = action.value(forKey: "handler") {
            handler = unsafeBitCast(block as AnyObject, to: Handler.self)
        }
        if let alert {
            alert.dismiss(animated: true) { handler?(action) }
        } else {
            handler?(action)
        }
    }
}
