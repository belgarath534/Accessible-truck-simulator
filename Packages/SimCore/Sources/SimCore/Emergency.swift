import Foundation

/// 1.6: emergency calls for the Fire Truck, the Police Car and the Ambulance. Dispatch sends you to a town
/// where something has happened. Lights and siren on, traffic pulls over, and the faster you get there, the more
/// it pays. Idea from Yara.
public struct EmergencyCall: Codable, Equatable, Hashable, Sendable {
    public enum Service: String, Codable, Sendable, CaseIterable {
        case fire, police, medical

        /// The service a vehicle answers calls for, if any.
        public static func of(_ vehicleID: String) -> Service? {
            switch vehicleID {
            case "fire_truck": return .fire
            case "police_car": return .police
            case "ambulance": return .medical
            default: return nil
            }
        }

        /// What the call is called on the job board: "Fire call".
        public var title: String {
            switch self {
            case .fire: return "Fire call"
            case .police: return "Police call"
            case .medical: return "Ambulance call"
            }
        }

        /// What's wrong, with {0} for the town.
        public var situations: [String] {
            switch self {
            case .fire: return [
                "A barn is on fire just outside {0}.",
                "Smoke is pouring out of a house in {0}.",
                "A grass fire is spreading along the road into {0}.",
                "The kitchen at the diner in {0} caught fire.",
                "A truck is burning at the gas station in {0}.",
            ]
            case .police: return [
                "A store alarm is going off in {0}.",
                "A crash is blocking the main street in {0}.",
                "Someone reported a break-in at a house in {0}.",
                "A herd of cows got loose on the road into {0}.",
                "A car was stolen from a parking lot in {0}.",
            ]
            case .medical: return [
                "A hiker hurt their ankle near {0}.",
                "Someone fainted at the market in {0}.",
                "A farmer fell off a ladder in {0}.",
                "A kid fell off their bike in {0}.",
                "A driver hurt their arm in a fender bender in {0}.",
            ]
            }
        }

        /// Said on arrival: in time, and late.
        public var success: String {
            switch self {
            case .fire: return "You made it! The crew gets the hoses on and the fire is out. Nice driving, firefighter."
            case .police: return "You made it! The scene is safe and everyone is okay. Good work, officer."
            case .medical: return "You made it! The patient is in good hands. Great work, paramedic."
            }
        }

        public var lateArrival: String {
            switch self {
            case .fire: return "You got there late, and the fire spread a little. The crew still puts it out."
            case .police: return "You got there late. Another patrol car got there first, but they're glad you came."
            case .medical: return "You got there late, but the patient is okay. Try to be quicker next time."
            }
        }
    }

    public var service: Service
    /// Which situation (index into `service.situations`).
    public var situation: Int

    /// "A barn is on fire just outside Millbrook."
    public func situationText(town: String) -> String {
        let all = service.situations
        return all[min(max(situation, 0), all.count - 1)].replacingOccurrences(of: "{0}", with: town)
    }

    /// Calls pay more per kilometre than courier jobs.
    public static let ratePerKm = 140.0
    /// Getting there with this share of the time limit still left earns the fast response bonus.
    public static let fastShare = 0.3
    /// The fast response bonus, as a share of the pay.
    public static let fastBonus = 0.25
    /// Calls assume you drive fast with the siren on, so the time limit is tight.
    static let callSpeed = 75 / 3.6

    public var cargo: Cargo { Cargo(name: service.title, massKg: 0, ratePerKm: EmergencyCall.ratePerKm, urgent: true) }
}

public extension JobBoard {
    /// Emergency calls from `origin` to other towns, for the vehicle's service.
    static func makeEmergencyBoard<R: RandomNumberGenerator>(using rng: inout R, map: WorldMap = .standard,
                                                            from origin: String, service: EmergencyCall.Service) -> [DeliveryJob] {
        var jobs: [DeliveryJob] = []
        var usedTowns: [String] = []
        var usedSituations: [Int] = []
        let towns = map.towns.filter { $0.id != origin }
        while jobs.count < size {
            let fresh = towns.filter { !usedTowns.contains($0.id) }
            let town = (fresh.isEmpty ? towns : fresh).randomElement(using: &rng)!
            let choices = service.situations.indices.filter { !usedSituations.contains($0) }
            let situation = choices.randomElement(using: &rng) ?? 0
            usedTowns.append(town.id)
            usedSituations.append(situation)
            let call = EmergencyCall(service: service, situation: situation)
            let distance = map.route(from: origin, to: town.id).map(map.length(of:)) ?? 10_000
            var job = DeliveryJob(cargo: call.cargo, distance: distance,
                                  pay: Int((distance / 1_000 * EmergencyCall.ratePerKm / 10).rounded()) * 10,
                                  timeLimit: ((distance / EmergencyCall.callSpeed * 1.3 + 60) / 60).rounded(.up) * 60,
                                  origin: origin, destination: town.id)
            job.emergency = call
            jobs.append(job)
        }
        return jobs
    }
}

public extension Payout {
    /// An emergency call: a bonus for a fast response.
    static func emergencyLines(_ job: DeliveryJob, stats: TripStats) -> [Line] {
        guard job.emergency != nil else { return [] }
        let left = job.timeLimit - stats.drivingTime
        guard left >= job.timeLimit * EmergencyCall.fastShare else { return [] }
        return [Line(label: "Fast response bonus", amount: Int((Double(job.pay) * EmergencyCall.fastBonus).rounded()))]
    }
}
