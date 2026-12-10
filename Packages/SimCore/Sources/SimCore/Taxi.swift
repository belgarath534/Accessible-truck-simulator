import Foundation

/// 1.5: taxi fares for the family car. A passenger gets in, chats on the way, complains about hard braking,
/// fast curves and crashes, and tips for a smooth ride.
public struct Passenger: Equatable, Sendable {
    public let name: String
    /// Said when they get in.
    public let greeting: String
    /// Small talk on the way, in order.
    public let chat: [String]
    /// Said when the ride gets rough, in turn.
    public let complaints: [String]
    /// Said at the drop-off: with a tip, and without.
    public let happy: String
    public let unhappy: String

    /// The cargo name a fare goes by on the job board.
    public var cargoName: String { "Taxi fare: \(name)" }

    public var cargo: Cargo { Cargo(name: cargoName, massKg: 80, ratePerKm: Passenger.ratePerKm, kind: .passenger) }

    /// Fares pay a little more than courier jobs, before the tip.
    public static let ratePerKm = 90.0
    /// A smooth ride (no complaints, no crashes) earns this share of the fare as a tip.
    public static let tipShare = 0.2
    /// Braking harder than this at speed bothers the passenger.
    public static let hardBrake = 0.75

    public static let all: [Passenger] = [
        Passenger(name: "Margaret",
                  greeting: "Margaret gets in. \"Hello, dear. Take your time, I'm in no hurry.\"",
                  chat: ["Margaret says: \"My grandson plays video games too. He says they're very educational.\"",
                         "Margaret says: \"I used to drive a truck, you know. A milk truck, in 1968.\"",
                         "Margaret says: \"Is it warm in here, or is it just me?\""],
                  complaints: ["Margaret says: \"Goodness! My knitting went everywhere.\"",
                               "Margaret says: \"Easy, dear. My heart isn't what it used to be.\"",
                               "Margaret says: \"I'll be telling my bridge club about this.\""],
                  happy: "Margaret says: \"What a lovely ride. Here's a little something extra.\"",
                  unhappy: "Margaret says: \"Well. We made it, I suppose.\""),
        Passenger(name: "Dev",
                  greeting: "Dev gets in. \"Hey! Airport rules: as fast as you like, but don't spill my coffee.\"",
                  chat: ["Dev says: \"I've got a meeting in twenty minutes. No pressure.\"",
                         "Dev says: \"Do you mind if I take a call? Actually, never mind, no signal out here.\"",
                         "Dev says: \"This is way better than the bus.\""],
                  complaints: ["Dev says: \"Whoa! That was my coffee. On my shirt.\"",
                               "Dev says: \"Dude! I'd like to arrive in one piece.\"",
                               "Dev says: \"That's going in the review.\""],
                  happy: "Dev says: \"Smooth! Five stars, and keep the change.\"",
                  unhappy: "Dev says: \"Thanks for the ride. I need a new shirt.\""),
        Passenger(name: "Coach Barb",
                  greeting: "Coach Barb gets in. \"To the game! And drive like a champion.\"",
                  chat: ["Coach Barb says: \"Big game tonight. We've got the best defense in the county.\"",
                         "Coach Barb says: \"You've got good hands on that wheel. Ever played point guard?\"",
                         "Coach Barb says: \"Hustle, hustle! Just kidding. Safety first.\""],
                  complaints: ["Coach Barb says: \"Foul! That's a foul on the driver!\"",
                               "Coach Barb says: \"Whoa, whoa! Eyes on the road!\"",
                               "Coach Barb says: \"That's a penalty lap for you.\""],
                  happy: "Coach Barb says: \"Now that's teamwork! Here's a bonus for the MVP.\"",
                  unhappy: "Coach Barb says: \"We'll work on that in practice.\""),
        Passenger(name: "Mr. Patel",
                  greeting: "Mr. Patel gets in with a big cake box. \"Please, gently. It's my daughter's wedding cake.\"",
                  chat: ["Mr. Patel says: \"Three layers. Mango and cardamom. She chose it herself.\"",
                         "Mr. Patel says: \"I'm nervous about my speech. Do you think jokes are allowed at weddings?\"",
                         "Mr. Patel says: \"You're a careful driver. The cake thanks you.\""],
                  complaints: ["Mr. Patel says: \"Oh no, the cake! Please, slowly!\"",
                               "Mr. Patel says: \"I think the top layer moved.\"",
                               "Mr. Patel says: \"My wife will never forgive me.\""],
                  happy: "Mr. Patel says: \"Not a crumb out of place! Thank you. Please, take this.\"",
                  unhappy: "Mr. Patel says: \"We'll call it a rustic cake.\""),
        Passenger(name: "Jojo",
                  greeting: "Jojo gets in. \"Hi! I'm seven. My mom said you'd take me to my grandma's.\"",
                  chat: ["Jojo says: \"Do you know any jokes? Why did the truck go to school? To get a little smarter!\"",
                         "Jojo says: \"Are we there yet?\"",
                         "Jojo says: \"My grandma makes the best pancakes in the whole world.\""],
                  complaints: ["Jojo says: \"Whee! Wait, was that supposed to happen?\"",
                               "Jojo says: \"I'm telling my mom!\"",
                               "Jojo says: \"My tummy feels funny.\""],
                  happy: "Jojo says: \"That was the best ride ever! Grandma gave me a dollar for you. Actually, more than a dollar.\"",
                  unhappy: "Jojo says: \"Bye! Next time, drive like my grandma.\""),
    ]

    /// The passenger for a taxi fare's cargo name.
    public static func named(_ cargoName: String) -> Passenger? { all.first { $0.cargoName == cargoName } }
}

public extension Cargo {
    /// The taxi fare's passenger, if this load is one.
    var passenger: Passenger? { kind == .passenger ? Passenger.named(name) : nil }
}

public extension JobBoard {
    /// A taxi fare from `origin` for a random passenger.
    static func makeTaxiFare<R: RandomNumberGenerator>(using rng: inout R, map: WorldMap = .standard,
                                                      from origin: String) -> DeliveryJob {
        makeJob(using: &rng, map: map, from: origin, cargo: Passenger.all.randomElement(using: &rng)!.cargo)
    }
}

public extension Payout {
    /// A taxi fare: a tip for a smooth ride, less for every complaint.
    static func taxiLines(_ job: DeliveryJob, stats: TripStats) -> [Line] {
        guard let passenger = job.cargo.passenger else { return [] }
        let base = Double(job.pay)
        if stats.passengerComplaints == 0 && stats.crashes == 0 {
            return [Line(label: "Tip from \(passenger.name), for a smooth ride", amount: Int((base * Passenger.tipShare).rounded()))]
        }
        guard stats.passengerComplaints > 0 else { return [] }
        let cut = min(specialCargoMaxCut, Double(stats.passengerComplaints) * specialCargoCutPerEvent)
        return [Line(label: "Unhappy passenger, \(stats.passengerComplaints) complaint\(stats.passengerComplaints == 1 ? "" : "s")",
                     amount: -Int((base * cut).rounded()))]
    }
}
