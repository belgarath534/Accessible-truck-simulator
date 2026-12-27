import Foundation

/// 1.5: the recorded extras for cars, bikes and four-wheelers (made with ElevenLabs sound effects):
/// wind on a bike, tyres squealing in a fast curve, the sports car's exhaust popping when you lift off,
/// a tyre chirp on a hard upshift, and dirt under the tyres on a trail.
public struct VehicleSoundCues: Sendable {
    public let kind: PlayerVehicle
    private var lastThrottle = 0.0
    private var popCooldown = 0.0
    private var chirpCooldown = 0.0

    public static let wind = "wind_moto"
    public static let squeal = "loop_tire_squeal"
    public static let dirt = "road_dirt"
    public static let pops = "fx_exhaust_pops"
    public static let chirp = "fx_gear_chirp"
    public static let bump = "fx_atv_bump"
    public static let door = "fx_car_door"

    /// Loops that must follow the driving quickly (the others fade slowly, like town sounds).
    public static let quickLoops: Set<String> = [squeal, wind, dirt]

    public init(kind: PlayerVehicle) { self.kind = kind }

    /// How loud each loop should be now (0...1). `cornering`: share of the tyres' grip used in the curve.
    public func loops(speed: Double, cornering: Double, brake: Double, dirt: Bool) -> [String: Float] {
        var out: [String: Float] = [:]
        // Wind: loud on a bike or a four-wheeler (no windshield), a little on the sports car at high speed.
        let windStart = kind == .motorcycle || kind == .fourWheeler ? 6.0 : 25.0
        let windMax = kind == .motorcycle || kind == .fourWheeler ? 0.75 : 0.3
        if !kind.isTruck, speed > windStart {
            out[Self.wind] = Float(min(1, (speed - windStart) / 30) * windMax)
        }
        // Squeal: past three quarters of the grip in a curve, or a panic stop at speed.
        if !kind.isTruck, !dirt, speed > 6 {
            var level = 0.0
            if cornering > 0.75 { level = min(1, (cornering - 0.75) / 0.25) * 0.7 }
            if brake > 0.9, speed > 12 { level = max(level, 0.45) }
            if level > 0 { out[Self.squeal] = Float(level) }
        }
        if dirt, speed > 0.5 { out[Self.dirt] = Float(min(1, speed / 12) * 0.7) }
        return out
    }

    /// One-shot sounds to play this frame. `shifted`: a gear change this frame (gear, up).
    public mutating func update(dt: Double, rpmFraction: Double, throttle: Double, shifted: (gear: Int, up: Bool)?) -> [String] {
        var out: [String] = []
        popCooldown -= dt
        chirpCooldown -= dt
        // Lifting off the gas at high revs: the exhaust crackles and pops.
        if kind == .sportsCar || kind == .motorcycle, lastThrottle > 0.6, throttle < 0.1, rpmFraction > 0.55, popCooldown <= 0 {
            popCooldown = 5
            out.append(Self.pops)
        }
        // A hard shift into second or third: the tyres chirp.
        if kind == .car || kind == .sportsCar, let s = shifted, s.up, s.gear <= 3, throttle > 0.8, chirpCooldown <= 0 {
            chirpCooldown = 3
            out.append(Self.chirp)
        }
        lastThrottle = throttle
        return out
    }
}


/// 1.6: a recorded crash for each kind of crash (ElevenLabs sound effects). Idea from Mia.
public extension CrashReason {
    var soundFile: String {
        switch self {
        case .leftRoad: return "fx_crash_offroad"
        case let .collision(headOn, _): return headOn ? "fx_crash_headon" : "fx_crash_rear"
        case .animal: return "fx_crash_deer"
        }
    }

    static let soundFiles = ["fx_crash_offroad", "fx_crash_rear", "fx_crash_headon", "fx_crash_deer"]
}
