import SwiftUI
import SimCore
import UIKit

// Ready-made self-voiced controls. Each looks and works exactly like the SwiftUI control it wraps (for touch,
// VoiceOver, Voice Control and keyboards), and also registers itself so the self-voice can read and press it.

/// A line of text.
struct SVText: View {
    let text: String
    var customFont: Font? = nil
    init(_ text: String, font: Font? = nil) { self.text = tr(text); self.customFont = font }
    var body: some View { Text(text).optionalFont(customFont).svText(text) }
}

/// A section heading (use in a Section's header).
struct SVHeader: View {
    let text: String
    init(_ text: String) { self.text = tr(text) }
    var body: some View { Text(text).accessibilityAddTraits(.isHeader).svHeader(text) }
}

/// A button.
struct SVButton: View {
    let title: String
    var role: ButtonRole? = nil
    var hint: String = ""
    var customFont: Font? = nil
    let action: () -> Void

    init(_ title: String, role: ButtonRole? = nil, hint: String = "", font: Font? = nil, action: @escaping () -> Void) {
        self.title = tr(title); self.role = role; self.hint = tr(hint); self.customFont = font; self.action = action
    }

    var body: some View {
        Button(title, role: role, action: action).optionalFont(customFont).svButton(title, hint: hint, action: action)
    }
}

/// A switch.
struct SVToggle: View {
    let title: String
    @Binding var isOn: Bool
    var hint: String = ""
    var customFont: Font? = nil

    init(_ title: String, isOn: Binding<Bool>, hint: String = "", font: Font? = nil) {
        self.title = tr(title); _isOn = isOn; self.hint = tr(hint); self.customFont = font
    }

    var body: some View {
        Toggle(title, isOn: $isOn).optionalFont(customFont).svToggle(title, isOn: $isOn, hint: hint)
    }
}

/// A choice from a short list.
struct SVPicker<T: Hashable>: View {
    let title: String
    @Binding var selection: T
    let options: [(T, String)]
    var hint: String = ""

    init(_ title: String, selection: Binding<T>, options: [(T, String)], hint: String = "") {
        self.title = tr(title); _selection = selection; self.options = options.map { ($0.0, tr($0.1)) }; self.hint = tr(hint)
    }

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(options.indices, id: \.self) { i in Text(options[i].1).tag(options[i].0) }
        }
        .svPicker(title, selection: $selection, options: options, hint: hint)
    }
}

/// A 0 to 1 volume-style slider, read as a percentage.
struct SVSlider: View {
    let title: String
    @Binding var value: Double
    var hint: String = ""

    init(_ title: String, value: Binding<Double>, hint: String = "") {
        self.title = tr(title); _value = value; self.hint = tr(hint)
    }

    var body: some View {
        VStack(alignment: .leading) {
            Text(title).accessibilityHidden(true)
            Slider(value: $value, in: 0...1).accessibilityLabel(title).accessibilityHint(hint)
        }
        .svAdjustable(title, value: "\(Int((value * 100).rounded())) percent", hint: hint,
                      up: { value = min(1, ((value * 10).rounded() + 1) / 10) },
                      down: { value = max(0, ((value * 10).rounded() - 1) / 10) })
    }
}

/// A number stepped up and down; `label` is the whole line, like "Tilt for full lock: 30 degrees".
struct SVStepper: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var hint: String = ""

    var body: some View {
        Stepper(tr(label), value: $value, in: range, step: step)
            .svAdjustable(label, value: "", hint: hint,
                          up: { value = min(range.upperBound, value + step) },
                          down: { value = max(range.lowerBound, value - step) })
    }
}

/// A text field. Double tap to type: the keyboard works by touch (or dictation), and each letter you type is
/// said back. Two-finger swipe left closes the keyboard.
struct SVTextField: View {
    let title: String
    @Binding var text: String
    var prompt: String = ""
    var axis: Axis = .horizontal
    @FocusState private var focused: Bool

    init(_ title: String, text: Binding<String>, prompt: String = "", axis: Axis = .horizontal) {
        self.title = title; _text = text; self.prompt = prompt; self.axis = axis
    }

    var body: some View {
        TextField(tr(title), text: $text, prompt: prompt.isEmpty ? nil : Text(tr(prompt)), axis: axis)
            .focused($focused)
            .modifier(SVItemModifier(label: title, value: text.isEmpty ? "empty" : text, hint: "Double tap to type.",
                                           role: "text field", traits: [],
                                           activate: { focused = true; SelfVoice.shared.startedTyping() }, increment: nil, decrement: nil))
            .onChange(of: text) { old, new in SelfVoice.shared.echoTyping(old: old, new: new, editing: focused) }
    }
}

/// A link to another screen. Opens through the navigation stack's self-voice route, so the self-voice can
/// open it too. The screen it opens is built fresh each time, like a NavigationLink's.
struct SVNavLink<Destination: View>: View {
    let title: String
    var hint: String = ""
    var customFont: Font? = nil
    /// Tells apart links with the same title (each truck's "Upgrades").
    var id: String? = nil
    let destination: () -> Destination
    @Environment(\.svPush) private var push

    init(_ title: String, hint: String = "", font: Font? = nil, id: String? = nil, @ViewBuilder destination: @escaping () -> Destination) {
        self.title = title; self.hint = hint; self.customFont = font; self.id = id; self.destination = destination
    }

    private var route: SVRoute {
        SVRoutes.shared.register(id.map { title + "#" + $0 } ?? title) { AnyView(destination()) }
    }

    var body: some View {
        let route = route
        NavigationLink(value: route) { Text(tr(title)).optionalFont(customFont) }
            .svLink(title, hint: hint) { push?(route) }
    }
}

/// Where an SVNavLink goes.
struct SVRoute: Hashable { let id: String }

/// The screens SVNavLinks open, by name. Rebuilt every time the link is drawn, so it always opens with fresh state.
final class SVRoutes {
    static let shared = SVRoutes()
    private var builders: [String: () -> AnyView] = [:]

    func register(_ id: String, _ build: @escaping () -> AnyView) -> SVRoute {
        builders[id] = build
        return SVRoute(id: id)
    }

    @ViewBuilder func view(_ route: SVRoute) -> some View {
        if let b = builders[route.id] { b() } else { Text("This page isn't available.") }
    }
}

private struct SVPushKey: EnvironmentKey { static let defaultValue: ((SVRoute) -> Void)? = nil }
extension EnvironmentValues {
    /// Opens an SVNavLink's screen; set by the navigation stack that shows it.
    var svPush: ((SVRoute) -> Void)? {
        get { self[SVPushKey.self] }
        set { self[SVPushKey.self] = newValue }
    }
}

/// A NavigationStack that can open SVNavLinks (for screens that have their own stack: setup, sheets...).
struct SVNavigationStack<Root: View>: View {
    @State private var path = NavigationPath()
    let root: () -> Root

    init(@ViewBuilder root: @escaping () -> Root) { self.root = root }

    var body: some View {
        NavigationStack(path: $path) {
            root().svNavigationRoutes()
        }
        .environment(\.svPush, { path.append($0) })
    }
}

extension View {
    /// Put on the root of a NavigationStack so SVNavLinks inside it can open their screens.
    func svNavigationRoutes() -> some View {
        navigationDestination(for: SVRoute.self) { SVRoutes.shared.view($0) }
    }
}

/// A list section with a heading that's read.
struct SVSection<Content: View>: View {
    let title: String
    let content: () -> Content

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.content = content
    }

    var body: some View {
        Section { content() } header: { SVHeader(title) }
    }
}

extension View {
    /// Sets the font only when one is given, so a font set from outside (`SVText(...).font(.headline)`) still applies.
    @ViewBuilder func optionalFont(_ font: Font?) -> some View {
        if let font { self.font(font) } else { self }
    }
}
