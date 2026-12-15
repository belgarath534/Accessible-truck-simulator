import UIKit
import SimCore

/// One thing on screen the self-voiced navigator can land on: a button, a switch, a line of text...
/// It's the same accessibility element VoiceOver would use, so labels, values and actions match.
struct AXItem {
    let element: NSObject
    let label: String
    let value: String
    let hint: String
    let traits: UIAccessibilityTraits
    /// Where it is on the screen.
    let frame: CGRect
    /// Said instead of the role from the traits: "switch button".
    var customRole: String? = nil

    var isAdjustable: Bool { traits.contains(.adjustable) }
    var isHeader: Bool { traits.contains(.header) }

    /// What the game says when you land on it: "Turbo Mode, on, switch button", "Job Board, button".
    var spoken: String {
        var parts: [String] = []
        if !label.isEmpty { parts.append(label) }
        if !value.isEmpty, value != label { parts.append(value) }
        if let role { parts.append(role) }
        return parts.joined(separator: ", ")
    }

    var role: String? { englishRole.map { tr($0) } }

    private var englishRole: String? {
        if let customRole { return customRole }
        if traits.contains(.adjustable) { return "adjustable" }
        if traits.contains(.header) { return "heading" }
        if traits.contains(.link) { return "link" }
        if traits.contains(.button) {
            if traits.contains(.notEnabled) { return "button, dimmed" }
            return "button"
        }
        if traits.contains(.notEnabled) { return "dimmed" }
        return nil
    }

    /// A stable-ish name to find the same item again after the screen refreshes.
    /// (Not the value: flipping a switch keeps your place on it.)
    var key: String { label + "|" + String(traits.rawValue) }
}

/// Reads what's on the screen, in reading order, the way VoiceOver does: it follows each view's
/// accessibility elements (SwiftUI builds these for every Button, Toggle, Text...) down to the ones
/// that are meant to be read.
enum AXCollector {
    static let maxDepth = 80

    /// Everything readable in the top layer of the app: an alert, menu or full-screen cover on top
    /// hides what's under it, like it does for VoiceOver.
    static func items(in windows: [UIWindow]) -> [AXItem] {
        let visible = windows.filter { !$0.isHidden && $0.alpha > 0.01 }
            .sorted { $0.windowLevel.rawValue > $1.windowLevel.rawValue }
        for w in visible {
            let found = items(in: w)
            if !found.isEmpty { return found }
        }
        return []
    }

    static func items(in root: NSObject) -> [AXItem] {
        var out: [AXItem] = []
        var seen = Set<ObjectIdentifier>()
        walk(root, into: &out, seen: &seen, depth: 0)
        return out
    }

    private static func walk(_ obj: NSObject, into out: inout [AXItem], seen: inout Set<ObjectIdentifier>, depth: Int) {
        guard depth < maxDepth, seen.insert(ObjectIdentifier(obj)).inserted else { return }
        if let view = obj as? UIView {
            guard !view.isHidden, view.alpha > 0.01 else { return }
        }
        if obj.accessibilityElementsHidden { return }

        if obj.isAccessibilityElement {
            let label = (obj.accessibilityLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let value = (obj.accessibilityValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let traits = obj.accessibilityTraits
            let actionable = traits.contains(.button) || traits.contains(.adjustable) || traits.contains(.link)
            if !label.isEmpty || !value.isEmpty || actionable {
                out.append(AXItem(element: obj, label: label, value: value, hint: obj.accessibilityHint ?? "",
                                  traits: traits, frame: obj.accessibilityFrame))
            }
            return
        }

        // A container's own list of elements comes first: that's what SwiftUI provides.
        if let elements = obj.accessibilityElements, !elements.isEmpty {
            for case let child as NSObject in elements { walk(child, into: &out, seen: &seen, depth: depth + 1) }
            return
        }
        let count = obj.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for i in 0..<count {
                if let child = obj.accessibilityElement(at: i) as? NSObject { walk(child, into: &out, seen: &seen, depth: depth + 1) }
            }
            return
        }
        guard let view = obj as? UIView else { return }
        // A modal view among siblings (an alert, a sheet) hides its siblings.
        let subviews = view.subviews
        if let modal = subviews.last(where: { $0.accessibilityViewIsModal && !$0.isHidden }) {
            walk(modal, into: &out, seen: &seen, depth: depth + 1)
            return
        }
        for sub in subviews { walk(sub, into: &out, seen: &seen, depth: depth + 1) }
    }
}
