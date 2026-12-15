import Foundation

/// The store inside a truck stop (1.5): grab a drink or sit down for a meal while the tank fills.
/// Coffee and energy drinks keep you awake a while longer; a sit-down meal is as good as a nap.
public struct StoreItem: Identifiable, Hashable, Sendable {
    public enum Effect: Hashable, Sendable {
        /// Takes this many seconds off the time you've been at the wheel.
        case wakeUp(Double)
        /// A full rest, like a nap.
        case meal
        /// Just tasty.
        case none
    }

    public let id: String
    public let name: String
    public let price: Int
    public let effect: Effect
    /// What you hear when you buy it.
    public let line: String

    public static let menu: [StoreItem] = [
        StoreItem(id: "coffee", name: "Hot coffee", price: 3, effect: .wakeUp(8 * 60),
                  line: "A hot cup of coffee. You feel more awake."),
        StoreItem(id: "energy", name: "Energy drink", price: 4, effect: .wakeUp(12 * 60),
                  line: "An ice cold energy drink. You're wide awake now."),
        StoreItem(id: "soda", name: "Soda", price: 2, effect: .wakeUp(3 * 60),
                  line: "A cold soda. Fizzy and refreshing."),
        StoreItem(id: "water", name: "Bottle of water", price: 1, effect: .none,
                  line: "A bottle of water. Stay hydrated, driver."),
        StoreItem(id: "snacks", name: "Chips and a candy bar", price: 3, effect: .none,
                  line: "Chips and a candy bar for the road."),
        StoreItem(id: "hotdog", name: "Hot dog", price: 4, effect: .none,
                  line: "A hot dog from the roller grill. Not bad!"),
        StoreItem(id: "burger", name: "Sit-down meal: burger and fries", price: 12, effect: .meal,
                  line: "You sit down in the diner for a burger and fries. You feel rested and ready to go."),
        StoreItem(id: "breakfast", name: "Sit-down meal: big breakfast", price: 14, effect: .meal,
                  line: "Eggs, bacon, pancakes and coffee in the diner. You feel rested and ready to go."),
    ]
}

extension DrivingSession {
    /// Buys something inside the truck stop. Returns what to say.
    public func buy(_ item: StoreItem) -> String {
        guard canShop || isAtTruckStop else { return "You're not at a truck stop." }
        stats.storeCost += item.price
        var text = item.line
        switch item.effect {
        case let .wakeUp(seconds):
            awakeTime = max(0, awakeTime - seconds)
        case .meal:
            // As good as a nap, bonus included, if you'd been driving a while.
            if restEnabled && awakeTime >= Rest.napWorthwhile {
                stats.naps = (stats.naps ?? 0) + 1
                text += " Well-rested bonus on your next delivery."
            }
            awakeTime = 0
        case .none:
            break
        }
        return text + " \(Phrases.money(item.price))."
    }
}
