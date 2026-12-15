import Foundation

/// Continuous controls, merged from whichever input sources are active (touch, tilt, controller, keyboard).
public struct DrivingInput: Equatable, Sendable {
    /// 0...1
    public var throttle: Double
    /// 0...1
    public var brake: Double
    /// -1 (full left) ... 1 (full right)
    public var steer: Double

    public init(throttle: Double = 0, brake: Double = 0, steer: Double = 0) {
        self.throttle = throttle
        self.brake = brake
        self.steer = steer
    }

    public static let idle = DrivingInput()

    /// Combine two sources: strongest pedal wins, steering adds (clamped).
    public func merged(with other: DrivingInput) -> DrivingInput {
        DrivingInput(
            throttle: max(throttle, other.throttle),
            brake: max(brake, other.brake),
            steer: min(1, max(-1, steer + other.steer))
        )
    }
}

/// One-shot commands.
public enum DrivingAction: Equatable, Sendable {
    case toggleEngine
    case signal(Side)
    case cancelSignal
    case horn
    case speakDashboard
    case speakRoadAhead
    /// What's around me: traffic, deer, hills, weigh stations, weather.
    case speakAroundMe
    /// Manual gearbox.
    case shiftUp, shiftDown
    case pause
    /// Finish a delivery without backing into the dock.
    case skipDocking
    /// Cruise control on or off: hold the current speed (handled by the app, see CruiseControl).
    case toggleCruise
    /// Pickup and four-wheeler: switch between two- and four-wheel drive.
    case toggleFourWheelDrive
    /// Police car, ambulance and fire truck: lights and siren on or off.
    case toggleSiren
    // Radio (handled by the app, not the simulation).
    case toggleRadio
    case nextSong
    case previousSong
}

public enum SignalState: Equatable, Sendable {
    case off
    case on(Side)
}

public enum EngineState: Equatable, Sendable {
    case off
    case starting(remaining: Double)
    case running
}

public enum CrashReason: Equatable, Sendable {
    case leftRoad(Side)
    /// Hit another vehicle: head-on (oncoming) or from behind.
    case collision(headOn: Bool, vehicle: VehicleKind)
    /// Hit a deer.
    case animal
}

public enum VehicleKind: String, Equatable, Sendable { case car, pickup, truck }

/// Things that happened during a simulation step. Audio, speech, haptics and visuals subscribe to these.
public enum SimEvent: Equatable, Sendable {
    case engineStarting
    case engineStarted
    case engineStopped
    case engineNotRunning
    case gearChanged(gear: Int, up: Bool)
    case signalChanged(SignalState)
    case horn
    case rumbleStrip(Side?) // nil = back in lane
    case curveAhead(UpcomingCurve)
    case tooFastForCurve
    /// Slow enough to roll onto the gravel shoulder instead of crashing; steer back to the other side.
    case onShoulder(Side)
    case crashed(CrashReason)
    case outOfFuel
    /// Fuel under a quarter (or under 10 percent when `urgent`), with the distance to the next truck stop.
    case fuelLow(fraction: Double, nextStop: Double?, urgent: Bool)
    case truckStopAhead(distance: Double)
    case pulledIntoTruckStop
    case missedTruckStop(tooFast: Bool)
    case refuelStarted
    case refueled(liters: Double, cost: Int)
    case leftTruckStop
    /// Out of fuel: towed to the next truck stop for a fee, with a little fuel put in.
    case towed(cost: Int, fuelCost: Int)
    // Map and GPS
    case enteredTown(name: String, speedLimit: Double)
    case leftTown(name: String, speedLimit: Double)
    /// "In 1 kilometer, turn right onto Highway 9 toward Cedar Falls."
    case navInstruction(NavInstruction)
    /// Free roaming: the ways you can go at the coming junction.
    case junctionAhead(choices: [JunctionChoice], distance: Double)
    /// Took a junction onto a new road.
    case tookRoad(roadName: String, toward: String, length: Double, turn: Turn)
    /// Close to a junction with a signal that doesn't match the route (or no signal where the route turns).
    case signalMismatch(NavInstruction, signal: SignalState)
    /// Left the planned route; the GPS found a new one.
    case rerouted(remaining: Double)
    case missedDropOff
    // Lanes and traffic
    /// Moved into the left lane (passing lane on interstates, oncoming lane elsewhere) or back.
    case changedLane(toLeft: Bool, oncoming: Bool)
    /// In the oncoming lane with traffic coming.
    case wrongSideOfRoad
    /// A slower vehicle ahead in your lane. Distance in metres, its speed in m/s.
    case vehicleAhead(distance: Double, speed: Double, kind: VehicleKind)
    case tooClose
    /// An oncoming driver honking at you for being over the center line.
    case oncomingHorn
    // Police
    /// Passed a parked police car (a radio crackle), whether or not you were speeding.
    case passedPolice
    /// Caught speeding: siren on, pull over. Speeds in m/s.
    case policeChase(speed: Double, limit: Double)
    case speedingTicket(speed: Double, limit: Double, fine: Int)
    /// Caught after running from the police (you stopped, or crashed).
    case fledPolice(fine: Int)
    /// You didn't pull over: the police are chasing you. Starting fine.
    case policePursuit(fine: Int)
    /// Still running: the fine just went up.
    case pursuitFine(fine: Int)
    /// You got away.
    case lostPolice
    /// Switched to four-wheel drive (true) or two-wheel drive (false).
    case fourWheelDrive(Bool)
    /// This vehicle has no four-wheel drive.
    case noFourWheelDrive
    /// Your lights and siren went on (true) or off.
    case emergencyLights(Bool)
    /// This vehicle has no siren.
    case noSiren
    /// Traffic ahead is pulling over for your siren.
    case trafficPullsOver
    /// A thunderclap (storms).
    case thunder
    // Living world
    /// A deer on the road ahead (metres). Honk to scare it off, or slow down.
    case deerAhead(distance: Double)
    /// The deer left the road (`scared`: because of the horn).
    case deerGone(scared: Bool)
    case enteredConstruction(speedLimit: Double)
    case leftConstruction(speedLimit: Double)
    case tollBoothAhead(distance: Double)
    case tollPaid(cost: Int)
    /// Drove through a toll booth too fast to pay.
    case ranToll(fine: Int)
    /// How far the toll booth is, and whether you're still too fast for it.
    case tollBoothCountdown(distance: Double, tooFast: Bool)
    /// Driving past a place beside the road (1.5.1).
    case passingLandmark(Landmark)
    /// A weigh station ahead (metres): signal right and slow down to pull in.
    case weighStationAhead(distance: Double)
    /// Pulled in and weighed. `fine` is 0 when the truck passes, or the unsafe load fine.
    case weighedIn(cargoKg: Double, fine: Int)
    /// Drove past a weigh station without pulling in (`tooFast`: signalled, but too fast to take the exit).
    case skippedWeighStation(fine: Int, tooFast: Bool)
    // Tow calls
    /// The stranded car is this many metres ahead.
    case towCarAhead(distance: Double)
    case towHookingUp
    case towHooked
    /// Drove past the stranded car: the call is canceled.
    case towMissedCar
    /// Stopped at a truck stop without pulling in: tells the player how.
    case atTruckStop
    /// A tire blew out on this side: the truck pulls that way until you stop.
    case blowout(Side)
    case tireChanged(cost: Int)
    // Hills
    /// A steep climb (positive grade) or descent ahead, and how long it is (metres).
    case hillAhead(grade: Double, length: Double)
    case brakesHot
    case brakesFading
    /// A runaway truck ramp ahead (when the brakes are hot): signal right to take it.
    case runawayRampAhead(distance: Double)
    case tookRunawayRamp(cost: Int)
    /// Another trucker on the CB radio (just for atmosphere).
    case cbChatter
    // Docking
    /// Stopped at the drop-off: now back into the dock, this many metres behind.
    case dockingStarted(distance: Double)
    /// Metres left, and how far right (+) or left (-) the trailer is.
    case dockingProgress(distance: Double, lateral: Double)
    case docked(DockRating)
    // Special cargo
    /// Livestock: hard braking or a fast curve scared the animals.
    case livestockScared
    /// The animals make a sound now and then (just for atmosphere).
    case livestockSound
    /// Oversize: over the wide-load limit.
    case oversizeTooFast(limit: Double)
    /// Refrigerated: past the deadline, the load is starting to spoil.
    case cargoSpoiling
    /// Hazmat: a crash spilled the load.
    case hazmatSpill(cost: Int)
    /// Taxi (1.5): the passenger chats, or complains about the driving.
    case passengerSays(String)
    case passengerComplained(String)
    /// Dirt trail (1.5): a bump, 0 (small) ... 1 (big).
    case trailBump(Double)
    /// Turbo Mode: a new speed milestone (every 25 mph from 75 mph), m/s.
    case turboSpeed(Double)
    case dashboard(DashboardReading)
    case aroundMe(Surroundings)
    /// Online Race: you bumped into the other player's truck.
    case bumpedRival
    /// Rest stops: getting tired after a long time at the wheel, nodding off, and a nap at a truck stop.
    /// Manual gearbox: the engine hit its limit (shift up), it's struggling (shift down), or that gear would over-rev.
    case revLimiter
    case lugging
    case gearRefused
    case gettingTired
    case drowsy
    case napped
    case roadAhead(UpcomingCurve?, remaining: Double?, timeLeft: Double?, truckStop: Double?)
    /// Delivery deadline reminders (5 minutes and 1 minute left).
    case timeLeft(seconds: Double)
    case lateForDelivery
    /// Distance left to the drop-off at milestones (10 km, 5 km, 2 km, 1 km).
    case tripProgress(remaining: Double)
    /// The drop-off is close: slow down.
    case destinationAhead(distance: Double)
    /// The truck is at the drop-off and still moving.
    case atDestination
    /// The truck stopped, but before the drop-off.
    case stoppedShort(remaining: Double)
    case arrived(TripSummary)
}

/// Snapshot of the instruments, used by the spoken dashboard.
public struct DashboardReading: Equatable, Sendable {
    public var speed: Double      // m/s
    public var gear: Int          // 1-based, 0 = neutral
    public var rpm: Double
    public var fuelFraction: Double
    public var engineTempC: Double
    public var signal: SignalState
    public var engine: EngineState
    public var speedLimit: Double // m/s
    /// Roughly how far the fuel left will go, metres.
    public var range: Double = 0
}
