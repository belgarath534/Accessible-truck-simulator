import Foundation

/// Horns from the horn shop. Raw values are saved: never change them.
public enum Horn: String, CaseIterable, Codable, Sendable {
    case air, train, ship, musical, twin

    public var title: String {
        switch self {
        case .air: return "Air horn"
        case .train: return "Train horn"
        case .ship: return "Ship horn"
        case .musical: return "Musical horn"
        case .twin: return "Twin trumpet horn"
        }
    }

    public var detail: String {
        switch self {
        case .air: return "The classic truck air horn. Comes with every truck."
        case .train: return "A deep, five-chime locomotive horn. Deer don't stand a chance."
        case .ship: return "A huge, low foghorn, like a cargo ship leaving Ridgeport."
        case .musical: return "Plays a cheerful little tune. Other drivers will smile. Probably."
        case .twin: return "Two loud, bright trumpets, like an old highway hauler."
        }
    }

    public var price: Int {
        switch self {
        case .air: return 0
        case .twin: return 800
        case .musical: return 1_200
        case .ship: return 2_000
        case .train: return 3_500
        }
    }

    /// The recording's file name.
    public var soundFile: String { self == .air ? "horn" : "horn_" + rawValue }
}

public extension CareerState {
    /// Longest name allowed for a truck or company.
    static let maxNameLength = 30

    /// Tidies a typed name: trims spaces, drops line breaks, limits the length. Empty means no name.
    static func cleanName(_ raw: String) -> String? {
        let one = raw.components(separatedBy: .newlines).joined(separator: " ")
        let trimmed = one.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxNameLength))
    }

    var horn: Horn { Horn(rawValue: selectedHorn) ?? .air }

    func ownsHorn(_ horn: Horn) -> Bool { horn == .air || ownedHorns.contains(horn.rawValue) }

    /// Buys a horn and puts it on (every truck shares it).
    @discardableResult
    mutating func buyHorn(_ horn: Horn) -> PurchaseResult {
        if ownsHorn(horn) { return .alreadyOwned }
        guard money >= horn.price else { return .notEnoughMoney(short: horn.price - money) }
        money -= horn.price
        ownedHorns.append(horn.rawValue)
        selectedHorn = horn.rawValue
        return .bought
    }

    @discardableResult
    mutating func selectHorn(_ horn: Horn) -> Bool {
        guard ownsHorn(horn) else { return false }
        selectedHorn = horn.rawValue
        return true
    }

    /// The name you gave a truck, if any.
    func nickname(for truck: TruckSpec) -> String? { truckNames[truck.id] }

    /// "Big Bertha, your Road King", or just "Road King".
    func displayName(for truck: TruckSpec) -> String {
        nickname(for: truck).map { "\($0), your \(truck.name)" } ?? truck.name
    }

    mutating func setNickname(_ name: String, for truck: TruckSpec) {
        truckNames[truck.id] = CareerState.cleanName(name)
    }

    mutating func setCompanyName(_ name: String) {
        companyName = CareerState.cleanName(name)
    }

    /// The company's name, or a default.
    var companyDisplayName: String { companyName ?? "Your Trucking Company" }
}

// MARK: - Paint shop (1.5.1)

/// Paint colors. Raw values are saved: never change them.
public enum PaintColor: String, CaseIterable, Codable, Sendable {
    case factory, white, black, silver, red, blue, green, yellow, orange, purple, pink, gold

    public var title: String {
        switch self {
        case .factory: return "Factory paint"
        case .gold: return "Metallic gold"
        default: return rawValue.capitalized
        }
    }

    /// For spoken lines: "red", "metallic gold". Nil for the factory paint.
    public var spoken: String? { self == .factory ? nil : (self == .gold ? "metallic gold" : rawValue) }

    public var price: Int {
        switch self {
        case .factory: return 0
        case .gold: return 1_500
        default: return 400
        }
    }

    /// Red, green, blue (0...1) for drawing the truck on screen. Nil keeps the default look.
    public var rgb: (Double, Double, Double)? {
        switch self {
        case .factory: return nil
        case .white: return (0.95, 0.95, 0.95)
        case .black: return (0.1, 0.1, 0.1)
        case .silver: return (0.7, 0.72, 0.75)
        case .red: return (0.85, 0.1, 0.1)
        case .blue: return (0.1, 0.3, 0.85)
        case .green: return (0.1, 0.6, 0.2)
        case .yellow: return (0.98, 0.85, 0.1)
        case .orange: return (0.98, 0.5, 0.05)
        case .purple: return (0.5, 0.15, 0.7)
        case .pink: return (0.98, 0.45, 0.7)
        case .gold: return (0.85, 0.68, 0.2)
        }
    }
}

/// Designs painted over the color. Raw values are saved: never change them.
public enum PaintDesign: String, CaseIterable, Codable, Sendable {
    case none, stripes, flames, checkered, camo, lightning, chrome

    public var title: String {
        switch self {
        case .none: return "No design"
        case .stripes: return "Racing stripes"
        case .flames: return "Flames"
        case .checkered: return "Checkered flag"
        case .camo: return "Camouflage"
        case .lightning: return "Lightning bolts"
        case .chrome: return "Chrome trim"
        }
    }

    public var detail: String {
        switch self {
        case .none: return "Just the paint."
        case .stripes: return "Two bold stripes from the front bumper over the roof to the back."
        case .flames: return "Hot-rod flames licking back from the front, along both sides."
        case .checkered: return "A black and white checkered flag pattern down the sides, like a race car."
        case .camo: return "Woodland camouflage in greens and browns. Great on dirt trails."
        case .lightning: return "Jagged lightning bolts down both sides."
        case .chrome: return "Shiny chrome bumpers, mirrors, wheels and trim."
        }
    }

    /// For spoken lines: "with flames".
    public var spoken: String? { self == .none ? nil : "with " + title.lowercased() }

    public var price: Int {
        switch self {
        case .none: return 0
        case .stripes: return 600
        case .flames: return 900
        case .checkered: return 900
        case .camo: return 700
        case .lightning: return 800
        case .chrome: return 2_000
        }
    }
}

/// A vehicle's paint job.
public struct PaintJob: Codable, Equatable, Sendable {
    public var color: PaintColor = .factory
    public var design: PaintDesign = .none

    public init(color: PaintColor = .factory, design: PaintDesign = .none) {
        self.color = color
        self.design = design
    }

    /// "red with flames", "factory paint with chrome trim", or "factory paint".
    public var description: String {
        let c = color.spoken ?? "factory paint"
        return design.spoken.map { "\(c) \($0)" } ?? c
    }
}

public extension CareerState {
    func paint(of truck: TruckSpec) -> PaintJob { paintJobs[truck.id] ?? PaintJob() }

    /// Paints a vehicle you own. Going back to the factory paint is free.
    @discardableResult
    mutating func paint(_ truck: TruckSpec, color: PaintColor) -> PurchaseResult {
        var job = paint(of: truck)
        if job.color == color { return .alreadyOwned }
        guard money >= color.price else { return .notEnoughMoney(short: color.price - money) }
        money -= color.price
        job.color = color
        paintJobs[truck.id] = job
        return .bought
    }

    /// Adds a design to a vehicle you own. Taking it off is free.
    @discardableResult
    mutating func paint(_ truck: TruckSpec, design: PaintDesign) -> PurchaseResult {
        var job = paint(of: truck)
        if job.design == design { return .alreadyOwned }
        guard money >= design.price else { return .notEnoughMoney(short: design.price - money) }
        money -= design.price
        job.design = design
        paintJobs[truck.id] = job
        return .bought
    }
}
