import Foundation

/// Cruise control: holds a speed so the driver only has to steer.
///
/// Set it with a one-finger tap (any steering mode) or the Faster and Slower driving buttons. While it's on,
/// the driver's own pedals need a firm push to count: the small up-and-down drift of a joystick finger
/// while steering is ignored, so the speed stays put. A firm push up speeds past it for a moment (the truck
/// settles back once you ease off); a firm push down brakes and turns cruise off.
public struct CruiseControl: Equatable, Sendable {
    /// The speed it holds, in m/s; nil when off.
    public var target: Double?
    /// Pedal pressure (0...1) that counts as the driver's own, while cruise is on.
    public static let firmPedal = 0.3
    /// Below this (m/s, about 5 mph) a tap doesn't set cruise: it would only hold the truck crawling.
    public static let minimumSpeed = 2.2

    public init(target: Double? = nil) { self.target = target }

    public var isOn: Bool { target != nil }

    public enum Toggle: Equatable, Sendable {
        /// Now holding this speed (m/s).
        case set(Double)
        case off
        /// Too slow to set; nothing changed.
        case tooSlow
    }

    /// The tap: hold the current speed, or turn it off if it's on.
    public mutating func toggle(speed: Double) -> Toggle {
        if target != nil {
            target = nil
            return .off
        }
        guard speed >= Self.minimumSpeed else { return .tooSlow }
        target = speed
        return .set(speed)
    }

    /// The pedals to use this frame, given the driver's own input and the truck's speed. Returns true in
    /// `cancelled` when a firm brake turned cruise off.
    public mutating func apply(to driver: DrivingInput, speed v: Double) -> (input: DrivingInput, cancelled: Bool) {
        guard let target else { return (driver, false) }
        if driver.brake >= Self.firmPedal {
            self.target = nil
            return (driver, true)
        }
        var out = driver
        out.brake = 0
        let pushing = driver.throttle >= Self.firmPedal
        out.throttle = pushing ? driver.throttle : 0
        if v < target - 0.4 { out.throttle = max(out.throttle, min(1, 0.35 + (target - v) * 0.2)) }
        // Above the set speed after a push, or going downhill: brake gently back to it.
        if !pushing && v > target + 0.8 { out.brake = min(1, 0.2 + (v - target) * 0.15) }
        if target == 0 && v < 0.3 { self.target = nil }
        return (out, false)
    }
}
