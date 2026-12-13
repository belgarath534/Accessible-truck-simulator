import Foundation

/// Free Drive dispatch (1.5): every few minutes the dispatcher radios a quick delivery to the town ahead:
/// pizza, takeout, groceries and the like. Honk to take it; it pays when you reach that town.
public final class FreeDriveDispatch {
    public struct Offer: Equatable, Sendable {
        public let errand: String
        /// The town's map id, and the name to say.
        public let town: String
        public let townName: String
        public let pay: Int
    }

    public enum Event: Equatable, Sendable {
        case offered(Offer)
        case accepted(Offer)
        case expired(Offer)
        case delivered(Offer)
        /// The truck drove past the town without stopping there (turned off toward another).
        case missed(Offer)
    }

    enum State: Equatable {
        case waiting(Double)
        case offering(Offer, Double)
        case carrying(Offer)
    }

    /// Seconds of driving before the first offer, and between offers.
    public static let firstOffer: Double = 90
    public static let between: Double = 240
    /// Seconds to honk and take an offer.
    public static let answerTime: Double = 20

    static let errands = [
        "a large pizza order", "a takeout order", "a bag of groceries", "a parcel", "a bunch of flowers",
        "medicine for the pharmacy", "a tray of tacos", "a birthday cake", "a box of donuts", "a hardware store order",
        "a burger and fries order", "auto parts for the garage",
    ]

    private(set) var state: State = .waiting(firstOffer)
    private var errandIndex: Int

    public init() {
        errandIndex = Int.random(in: 0..<Self.errands.count)
    }

    /// True while an offer is waiting for a honk.
    public var isOffering: Bool { if case .offering = state { return true }; return false }
    public var current: Offer? {
        switch state {
        case .waiting: return nil
        case let .offering(o, _), let .carrying(o): return o
        }
    }

    /// Pay for a run of `metres`: $20 plus about $3 a kilometre, in fives.
    public static func pay(metres: Double) -> Int {
        let raw = 20 + metres / 1_000 * 3
        return max(20, Int((raw / 5).rounded()) * 5)
    }

    /// Call every frame. `moving`: the truck is driving. `townAhead`: the town the current road ends in, if any,
    /// with `metresLeft` to it. `lastTown`: the last town the truck went through.
    public func update(dt: Double, moving: Bool, townAhead: String?, townName: String? = nil, metresLeft: Double,
                       lastTown: String) -> Event? {
        switch state {
        case let .waiting(t):
            guard moving else { return nil }
            let left = t - dt
            if left > 0 { state = .waiting(left); return nil }
            // Only with a town far enough ahead to be worth it.
            guard let townAhead, metresLeft > 800 else { state = .waiting(20); return nil }
            let offer = Offer(errand: Self.errands[errandIndex % Self.errands.count], town: townAhead,
                              townName: townName ?? townAhead, pay: Self.pay(metres: metresLeft))
            errandIndex += 1
            state = .offering(offer, Self.answerTime)
            return .offered(offer)
        case let .offering(offer, t):
            let left = t - dt
            if left > 0 { state = .offering(offer, left); return nil }
            state = .waiting(Self.between)
            return .expired(offer)
        case let .carrying(offer):
            if lastTown == offer.town {
                state = .waiting(Self.between)
                return .delivered(offer)
            }
            // Past a junction onto a road that doesn't lead to the town, and not in it.
            if townAhead != offer.town, lastTown != offer.town, townAhead != nil {
                state = .waiting(Self.between)
                return .missed(offer)
            }
            return nil
        }
    }

    /// The player honked. Takes the offer if one is waiting.
    public func accept() -> Event? {
        guard case let .offering(offer, _) = state else { return nil }
        state = .carrying(offer)
        return .accepted(offer)
    }

    public static func offerText(_ o: Offer) -> String {
        "Dispatch here. Got a quick one for you: \(o.errand) for \(o.townName), just up the road. Pays $\(o.pay). Honk to take it."
    }

    public static func text(for event: Event) -> String {
        switch event {
        case let .offered(o): return offerText(o)
        case let .accepted(o): return "Dispatch: thanks, driver. Drop \(o.errand) off in \(o.townName)."
        case .expired: return "Dispatch: no worries, I'll find someone else."
        case let .delivered(o): return "Delivered in \(o.townName)! Dispatch adds $\(o.pay) to your pay."
        case let .missed(o): return "You missed the turn for \(o.townName). Dispatch gave \(o.errand) to another driver."
        }
    }
}
