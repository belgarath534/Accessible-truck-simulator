import Foundation

/// How the player flies the plane.
public enum ControlStyle: String, CaseIterable, Sendable {
    /// Hold the phone like a yoke and tilt it.
    case tilt
    /// A finger on the left half of the screen is the stick: slide up to climb, down to descend, sideways to turn.
    case touch
}
