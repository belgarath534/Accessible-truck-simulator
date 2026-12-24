import Foundation

/// 1.5: what kind of vehicle it is. Trucks haul freight; the others run courier jobs and roam in Free Drive.
public enum PlayerVehicle: String, Codable, CaseIterable, Sendable {
    case truck, pickup, car, sportsCar, motorcycle, fourWheeler

    public var isTruck: Bool { self == .truck }

    /// "car", "motorcycle"... for spoken lines.
    public var noun: String {
        switch self {
        case .truck: return "truck"
        case .pickup: return "pickup"
        case .car, .sportsCar: return "car"
        case .motorcycle: return "motorcycle"
        case .fourWheeler: return "four-wheeler"
        }
    }

    /// Metres, front to back, for passing.
    public var length: Double {
        switch self {
        case .truck: return 16
        case .pickup: return 5.8
        case .car, .sportsCar: return 4.6
        case .motorcycle: return 2.2
        case .fourWheeler: return 2.1
        }
    }

    /// The horn sound file.
    public var hornFile: String? {
        switch self {
        case .truck: return nil
        case .motorcycle, .fourWheeler: return "horn_moto"
        default: return "horn_car"
        }
    }
}

public extension TruckSpec {
    /// A small car-sized vehicle built on the starter's settings.
    private static func light(_ name: String, id: String, kind: PlayerVehicle, price: Int, summary: String) -> TruckSpec {
        var t = TruckSpec.starter
        t.name = name
        t.id = id
        t.kind = kind
        t.price = price
        t.summary = summary
        t.trailers = 0
        t.engineStartSeconds = 0.9
        t.drivetrainEfficiency = 0.9
        t.shiftSeconds = 0.25
        t.wheelRadius = 0.32
        t.engineBrakeFraction = 0.15
        t.rollingResistance = 0.011
        t.maxSteerAngle = 0.6
        t.steerRate = 1.0
        return t
    }

    /// A family car: easy to drive, cheap to run.
    static let familyCar: TruckSpec = {
        var t = light("Family Car", id: "family_car", kind: .car, price: 5_000,
                      summary: "A dependable four-door car. Quick off the line, easy to stop, and it sips fuel. It runs courier jobs, not freight. A smooth, humming four-cylinder.")
        t.massKg = 1_400
        t.torqueCurve = [.init(rpm: 800, torque: 140), .init(rpm: 2_500, torque: 220), .init(rpm: 4_500, torque: 230),
                         .init(rpm: 6_000, torque: 190), .init(rpm: 6_500, torque: 160)]
        t.idleRPM = 800; t.maxRPM = 6_500; t.cylinders = 4
        t.gearRatios = [3.6, 2.1, 1.4, 1.0, 0.8, 0.65]; t.finalDrive = 3.9
        t.shiftUpRPM = 5_000; t.shiftDownRPM = 1_600
        t.maxBrakeDecel = 8.0; t.dragArea = 0.7; t.tractionLimitAccel = 6.5
        t.wheelbase = 2.7; t.steeringLatAccel = 6.5
        t.fuelCapacityLiters = 50; t.speedLimiter = 160 / 3.6
        t.sound = EngineSound(pitch: 1.5, roughness: 0.1, turbo: 0.1, bark: 0.1, lope: 0)
        return t
    }()

    /// A sports car: the fastest thing on the road.
    static let sportsCar: TruckSpec = {
        var t = light("Sports Car", id: "sports_car", kind: .sportsCar, price: 45_000,
                      summary: "A low, loud sports car with a big V8. The fastest thing on the road, with brakes and grip to match. Mind the speed limits: the police can't tell you're in a hurry. Courier jobs only.")
        t.massKg = 1_500
        t.torqueCurve = [.init(rpm: 900, torque: 350), .init(rpm: 3_000, torque: 560), .init(rpm: 5_000, torque: 600),
                         .init(rpm: 7_000, torque: 520), .init(rpm: 7_500, torque: 450)]
        t.idleRPM = 900; t.maxRPM = 7_500; t.cylinders = 8
        t.gearRatios = [3.1, 2.1, 1.5, 1.15, 0.92, 0.75, 0.62]; t.finalDrive = 3.5
        t.shiftUpRPM = 6_500; t.shiftDownRPM = 2_500
        t.maxBrakeDecel = 10.0; t.dragArea = 0.6; t.tractionLimitAccel = 9.0
        t.wheelbase = 2.6; t.steeringLatAccel = 9.0; t.steerRate = 1.2
        t.fuelCapacityLiters = 70; t.speedLimiter = 250 / 3.6
        t.sound = EngineSound(pitch: 1.25, roughness: 0.25, turbo: 0, bark: 0.9, lope: 0.3)
        return t
    }()

    /// A pickup: tough and roomy.
    static let pickup: TruckSpec = {
        var t = light("Pickup", id: "pickup", kind: .pickup, price: 9_000,
                      summary: "A full-size pickup with a rumbling V8. Heavier than a car and softer in curves, but it carries bigger courier loads that pay more.")
        t.massKg = 2_500
        t.torqueCurve = [.init(rpm: 700, torque: 380), .init(rpm: 2_500, torque: 560), .init(rpm: 4_000, torque: 540),
                         .init(rpm: 5_500, torque: 420), .init(rpm: 6_000, torque: 360)]
        t.idleRPM = 700; t.maxRPM = 6_000; t.cylinders = 8
        t.gearRatios = [4.2, 2.6, 1.6, 1.2, 1.0, 0.8, 0.65]; t.finalDrive = 3.7
        t.shiftUpRPM = 4_500; t.shiftDownRPM = 1_500
        t.wheelRadius = 0.4; t.maxBrakeDecel = 7.0; t.dragArea = 1.2; t.tractionLimitAccel = 5.5
        t.wheelbase = 3.7; t.steeringLatAccel = 5.5
        t.fuelCapacityLiters = 100; t.speedLimiter = 150 / 3.6
        t.sound = EngineSound(pitch: 1.05, roughness: 0.35, turbo: 0, bark: 0.6, lope: 0.4)
        return t
    }()

    /// A motorcycle: light, fast and nimble.
    static let motorcycle: TruckSpec = {
        var t = light("Motorcycle", id: "motorcycle", kind: .motorcycle, price: 7_000,
                      summary: "A twin-cylinder road bike. Light, nimble and quick, and it slips through traffic. Small loads only: documents and parcels.")
        t.massKg = 300
        t.torqueCurve = [.init(rpm: 1_200, torque: 60), .init(rpm: 4_000, torque: 95), .init(rpm: 7_000, torque: 100),
                         .init(rpm: 9_000, torque: 85), .init(rpm: 10_000, torque: 70)]
        t.idleRPM = 1_200; t.maxRPM = 10_000; t.cylinders = 2
        t.gearRatios = [2.8, 2.0, 1.6, 1.3, 1.1, 0.95]; t.finalDrive = 6.0
        t.shiftUpRPM = 8_000; t.shiftDownRPM = 3_000
        t.wheelRadius = 0.31; t.maxBrakeDecel = 8.5; t.dragArea = 0.5; t.tractionLimitAccel = 7.5
        t.rollingResistance = 0.015
        t.wheelbase = 1.45; t.steeringLatAccel = 8.0; t.steerRate = 1.3
        t.fuelCapacityLiters = 17; t.speedLimiter = 180 / 3.6
        t.sound = EngineSound(pitch: 1.6, roughness: 0.5, turbo: 0, bark: 0.8, lope: 0.6)
        return t
    }()

    /// A four-wheeler: slow, loud, and fun.
    static let fourWheeler: TruckSpec = {
        var t = light("Four-Wheeler", id: "four_wheeler", kind: .fourWheeler, price: 4_000,
                      summary: "An all-terrain four-wheeler with a buzzing single-cylinder engine. Slow on the highway, but cheap, fun and grippy. Small loads only.")
        t.massKg = 400
        t.torqueCurve = [.init(rpm: 1_300, torque: 35), .init(rpm: 4_000, torque: 55), .init(rpm: 6_000, torque: 52),
                         .init(rpm: 7_500, torque: 40)]
        t.idleRPM = 1_300; t.maxRPM = 7_500; t.cylinders = 1
        t.gearRatios = [3.0, 2.0, 1.5, 1.2, 1.0]; t.finalDrive = 6.5
        t.shiftUpRPM = 6_500; t.shiftDownRPM = 2_500
        t.wheelRadius = 0.3; t.maxBrakeDecel = 7.0; t.dragArea = 0.9; t.tractionLimitAccel = 6.0
        t.rollingResistance = 0.02
        t.wheelbase = 1.3; t.steeringLatAccel = 6.0; t.steerRate = 1.2
        t.fuelCapacityLiters = 18; t.speedLimiter = 90 / 3.6
        t.sound = EngineSound(pitch: 2.4, roughness: 0.6, turbo: 0, bark: 0.5, lope: 0.5)
        return t
    }()

    /// 1.5.1: a light dirt bike.
    static let dirtBike: TruckSpec = {
        var t = light("Dirt Bike", id: "dirt_bike", kind: .motorcycle, price: 3_500,
                      summary: "A light 250 dirt bike with a buzzing single. Slow on the highway but the cheapest ride in the garage, and at home on dirt trails. Small loads only.")
        t.massKg = 140
        t.torqueCurve = [.init(rpm: 1_500, torque: 14), .init(rpm: 5_000, torque: 22), .init(rpm: 8_000, torque: 25),
                         .init(rpm: 10_000, torque: 21), .init(rpm: 11_000, torque: 18)]
        t.idleRPM = 1_500; t.maxRPM = 11_000; t.cylinders = 1
        t.gearRatios = [2.8, 2.0, 1.6, 1.35, 1.15]; t.finalDrive = 7.5
        t.shiftUpRPM = 9_500; t.shiftDownRPM = 4_000
        t.wheelRadius = 0.3; t.maxBrakeDecel = 7.5; t.dragArea = 0.6; t.tractionLimitAccel = 7.0
        t.rollingResistance = 0.018
        t.wheelbase = 1.45; t.steeringLatAccel = 7.0; t.steerRate = 1.4
        t.fuelCapacityLiters = 8; t.speedLimiter = 120 / 3.6
        t.sound = EngineSound(pitch: 2.8, roughness: 0.7, turbo: 0, bark: 0.4, lope: 0.2)
        return t
    }()

    /// 1.5.1: a big, slow-revving cruiser.
    static let cruiser: TruckSpec = {
        var t = light("Cruiser Motorcycle", id: "cruiser", kind: .motorcycle, price: 12_000,
                      summary: "A heavy cruiser with a big, lumpy V-twin that you feel in your chest. Relaxed and torquey rather than fast. Documents and parcels.")
        t.massKg = 380
        t.torqueCurve = [.init(rpm: 900, torque: 110), .init(rpm: 2_500, torque: 155), .init(rpm: 3_500, torque: 160),
                         .init(rpm: 5_000, torque: 130), .init(rpm: 5_500, torque: 115)]
        t.idleRPM = 900; t.maxRPM = 5_500; t.cylinders = 2
        t.gearRatios = [3.0, 2.0, 1.5, 1.25, 1.05, 0.9]; t.finalDrive = 3.2
        t.shiftUpRPM = 4_200; t.shiftDownRPM = 1_600
        t.wheelRadius = 0.33; t.maxBrakeDecel = 8.0; t.dragArea = 0.7; t.tractionLimitAccel = 7.0
        t.rollingResistance = 0.015
        t.wheelbase = 1.7; t.steeringLatAccel = 7.0; t.steerRate = 1.1
        t.fuelCapacityLiters = 19; t.speedLimiter = 170 / 3.6
        t.sound = EngineSound(pitch: 0.9, roughness: 0.55, turbo: 0, bark: 0.7, lope: 0.9)
        return t
    }()

    /// 1.5.1: a screaming four-cylinder sport bike.
    static let sportBike: TruckSpec = {
        var t = light("Sport Bike", id: "sport_bike", kind: .motorcycle, price: 18_000,
                      summary: "A race-bred sport bike with a four-cylinder that screams to 14,000. Brutally quick, with race brakes. Mind the police. Documents and parcels.")
        t.massKg = 260
        t.torqueCurve = [.init(rpm: 1_400, torque: 50), .init(rpm: 6_000, torque: 95), .init(rpm: 10_500, torque: 115),
                         .init(rpm: 13_000, torque: 105), .init(rpm: 14_000, torque: 95)]
        t.idleRPM = 1_400; t.maxRPM = 14_000; t.cylinders = 4
        t.gearRatios = [2.6, 1.95, 1.6, 1.35, 1.15, 0.95]; t.finalDrive = 5.9
        t.shiftUpRPM = 12_500; t.shiftDownRPM = 5_000
        t.wheelRadius = 0.31; t.maxBrakeDecel = 9.5; t.dragArea = 0.4; t.tractionLimitAccel = 8.0
        t.rollingResistance = 0.014
        t.wheelbase = 1.4; t.steeringLatAccel = 9.0; t.steerRate = 1.4
        t.fuelCapacityLiters = 17; t.speedLimiter = 270 / 3.6
        t.sound = EngineSound(pitch: 2.0, roughness: 0.3, turbo: 0, bark: 0.6, lope: 0)
        return t
    }()

    /// 1.5.1: an SUV with four-wheel drive.
    static let suv: TruckSpec = {
        var t = light("SUV", id: "suv", kind: .car, price: 15_000,
                      summary: "A roomy SUV with a smooth V6 and a four-wheel drive switch for dirt, rain and snow. Heavier than a car, so brake early. Courier jobs.")
        t.massKg = 2_100
        t.torqueCurve = [.init(rpm: 750, torque: 220), .init(rpm: 2_500, torque: 330), .init(rpm: 4_000, torque: 360),
                         .init(rpm: 5_800, torque: 310), .init(rpm: 6_500, torque: 260)]
        t.idleRPM = 750; t.maxRPM = 6_500; t.cylinders = 6
        t.gearRatios = [4.0, 2.4, 1.6, 1.2, 1.0, 0.8, 0.68]; t.finalDrive = 3.5
        t.shiftUpRPM = 5_000; t.shiftDownRPM = 1_500
        t.wheelRadius = 0.38; t.maxBrakeDecel = 7.5; t.dragArea = 0.95; t.tractionLimitAccel = 6.0
        t.wheelbase = 2.9; t.steeringLatAccel = 6.0
        t.fuelCapacityLiters = 75; t.speedLimiter = 180 / 3.6
        t.sound = EngineSound(pitch: 1.35, roughness: 0.15, turbo: 0.2, bark: 0.25, lope: 0.1)
        return t
    }()

    /// 1.5.1: emergency vehicles, with lights and a siren.
    static let ambulance: TruckSpec = {
        var t = light("Ambulance", id: "ambulance", kind: .car, price: 20_000,
                      summary: "A box ambulance on a heavy van chassis with a turbo diesel V8. Turn on the lights and siren and traffic pulls over. Ambulance calls: rush to people who need help.")
        t.massKg = 4_500
        t.torqueCurve = [.init(rpm: 700, torque: 600), .init(rpm: 1_800, torque: 1_000), .init(rpm: 2_800, torque: 950),
                         .init(rpm: 3_800, torque: 700), .init(rpm: 4_000, torque: 620)]
        t.idleRPM = 700; t.maxRPM = 4_000; t.cylinders = 8
        t.gearRatios = [3.4, 2.2, 1.5, 1.15, 1.0, 0.8]; t.finalDrive = 3.9
        t.shiftUpRPM = 3_200; t.shiftDownRPM = 1_300
        t.wheelRadius = 0.4; t.maxBrakeDecel = 7.0; t.dragArea = 2.2; t.tractionLimitAccel = 5.0
        t.wheelbase = 4.0; t.steeringLatAccel = 5.0
        t.fuelCapacityLiters = 150; t.speedLimiter = 150 / 3.6
        t.sound = EngineSound(pitch: 0.95, roughness: 0.4, turbo: 0.6, bark: 0.2, lope: 0.1)
        return t
    }()

    static let policeCar: TruckSpec = {
        var t = light("Police Car", id: "police_car", kind: .car, price: 25_000,
                      summary: "A police interceptor with a tuned V8, firm brakes and lights and a siren. Traffic pulls over when the siren is on. Police calls: alarms, crashes and break-ins.")
        t.massKg = 1_900
        t.torqueCurve = [.init(rpm: 800, torque: 300), .init(rpm: 3_000, torque: 480), .init(rpm: 4_500, torque: 520),
                         .init(rpm: 6_000, torque: 450), .init(rpm: 6_500, torque: 400)]
        t.idleRPM = 800; t.maxRPM = 6_500; t.cylinders = 8
        t.gearRatios = [3.2, 2.1, 1.5, 1.15, 0.9, 0.72]; t.finalDrive = 3.4
        t.shiftUpRPM = 5_800; t.shiftDownRPM = 2_000
        t.wheelRadius = 0.36; t.maxBrakeDecel = 9.0; t.dragArea = 0.75; t.tractionLimitAccel = 8.0
        t.wheelbase = 2.95; t.steeringLatAccel = 8.0; t.steerRate = 1.15
        t.fuelCapacityLiters = 72; t.speedLimiter = 220 / 3.6
        t.sound = EngineSound(pitch: 1.15, roughness: 0.2, turbo: 0, bark: 0.75, lope: 0.25)
        return t
    }()

    static let fireTruck: TruckSpec = {
        var t = light("Fire Truck", id: "fire_truck", kind: .car, price: 35_000,
                      summary: "A fire engine with a big, roaring diesel, a full water tank and lights and a siren. Heavy and slow to stop, so give yourself room. Fire calls: race to fires in every town.")
        t.massKg = 14_000
        t.torqueCurve = [.init(rpm: 650, torque: 1_400), .init(rpm: 1_200, torque: 2_100), .init(rpm: 1_600, torque: 2_100),
                         .init(rpm: 2_100, torque: 1_700), .init(rpm: 2_300, torque: 1_500)]
        t.idleRPM = 650; t.maxRPM = 2_300; t.cylinders = 6
        t.gearRatios = [3.5, 2.4, 1.7, 1.3, 1.0, 0.8]; t.finalDrive = 5.0
        t.shiftUpRPM = 1_900; t.shiftDownRPM = 1_000
        t.wheelRadius = 0.5; t.maxBrakeDecel = 6.5; t.dragArea = 6.5; t.tractionLimitAccel = 3.5
        t.wheelbase = 5.5; t.steeringLatAccel = 4.0; t.steerRate = 0.8
        t.fuelCapacityLiters = 250; t.speedLimiter = 110 / 3.6
        t.sound = EngineSound(pitch: 0.7, roughness: 0.6, turbo: 0.5, bark: 0.3, lope: 0.3)
        return t
    }()

    /// 1.5.1: a made-up make and model for each car and bike (no real brands).
    var makeAndModel: String? {
        [
            "dirt_bike": "Kestrel MX250", "four_wheeler": "Burrow Scrub 450", "family_car": "Halden Meridian",
            "motorcycle": "Kestrel Twin 900", "pickup": "Brannock Stockman V8", "cruiser": "Blackrock Drifter 1800",
            "suv": "Halden Summit 4x4", "sport_bike": "Kestrel RR1000", "ambulance": "Brannock Medic One",
            "police_car": "Vortessa Pursuit V8", "fire_truck": "Ironworks Pumper 3000", "sports_car": "Vortessa GT8",
        ][id]
    }

    /// The vehicles that aren't trucks, cheapest first.
    static let vehicles: [TruckSpec] = [.dirtBike, .fourWheeler, .familyCar, .motorcycle, .pickup, .cruiser, .suv, .sportBike,
                                        .ambulance, .policeCar, .fireTruck, .sportsCar]

    /// What a truck runs: tow calls, freight, or courier jobs (each vehicle its own: taxi fares, pickup loads).
    var jobClass: String {
        if let service = EmergencyCall.Service.of(id) { return "emergency-" + service.rawValue }
        return isTowTruck ? "tow" : kind.isTruck ? "freight" : "courier-" + kind.rawValue
    }
}

public extension Cargo {
    /// Courier loads for cars, bikes and four-wheelers. Pickups also carry the heavier ones.
    static let courier: [Cargo] = [
        Cargo(name: "Parcels", massKg: 60, ratePerKm: 70),
        Cargo(name: "Documents", massKg: 5, ratePerKm: 75, urgent: true),
        Cargo(name: "Pizza", massKg: 10, ratePerKm: 60, urgent: true),
        Cargo(name: "Flowers", massKg: 15, ratePerKm: 70, fragile: true),
        Cargo(name: "Medicine", massKg: 8, ratePerKm: 85, fragile: true, urgent: true),
    ]
    static let pickupLoads: [Cargo] = [
        Cargo(name: "Hay bales", massKg: 700, ratePerKm: 90),
        Cargo(name: "Moving boxes", massKg: 500, ratePerKm: 85),
        Cargo(name: "Firewood", massKg: 800, ratePerKm: 90),
    ]
}

public extension JobBoard {
    /// Courier jobs from `origin` for a car, bike, four-wheeler or pickup.
    static func makeCourierBoard<R: RandomNumberGenerator>(using rng: inout R, map: WorldMap = .standard,
                                                          from origin: String, kind: PlayerVehicle) -> [DeliveryJob] {
        let loads = Cargo.courier + (kind == .pickup ? Cargo.pickupLoads : [])
        var jobs: [DeliveryJob] = []
        var tries = 0
        while jobs.count < size {
            let job = makeJob(using: &rng, map: map, from: origin, cargo: loads.randomElement(using: &rng)!)
            tries += 1
            if !jobs.contains(where: { $0.cargo == job.cargo }) || tries > 30 { jobs.append(job) }
        }
        // The family car also picks up a taxi fare.
        if kind == .car { jobs[jobs.count - 1] = makeTaxiFare(using: &rng, map: map, from: origin) }
        return jobs
    }
}
